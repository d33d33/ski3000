#!/usr/bin/env bash
# Pair a new Wii Balance Board with this Pi: run it, then press the red sync
# button under the board's battery cover when asked.
#
# Why not just bluetoothctl's "pair": a Wii board's PIN is the Pi's own
# Bluetooth address as raw bytes, which can't be typed. BlueZ fills it in
# by itself, but only for a device it already knows by its Nintendo name;
# pairing before the name has come in asks for a PIN and fails. This script
# waits for the name, then pairs, trusts and connects the board.
#
# Boards that are already connected are left alone, so you can add a second
# board while the first one is in use.

set -u

NAME="Nintendo RVL-WBC-01"
SCAN_S=40                      # how long to look for the board

info() { bluetoothctl info "$1" 2>/dev/null; }

# Prints the address of a board seen in this scan, by name, that is not
# connected yet.
find_board() {
	local mac details
	for mac in $(bluetoothctl devices | awk '$1 == "Device" { print $2 }'); do
		details=$(info "$mac")
		grep -q "Name: $NAME\$" <<<"$details" || continue
		grep -q "Connected: yes" <<<"$details" && continue
		grep -q "RSSI:" <<<"$details" || continue        # seen just now
		echo "$mac"
		return 0
	done
	return 1
}

# "Connected: yes" only means a radio link, which pairing leaves up for a
# few seconds; the board is usable once the kernel has made an input device
# for it, a HID device carrying its address.
hid_up() { grep -qis "^HID_UNIQ=$1\$" /sys/bus/hid/devices/*/uevent; }

wait_hid() {
	local t
	for ((t = 0; t < 6; t++)); do
		hid_up "$1" && return 0
		sleep 0.5
	done
	return 1
}

if ! command -v bluetoothctl >/dev/null; then
	echo "bluetoothctl is missing: sudo apt install bluez" >&2
	exit 1
fi
if pgrep -f balance_bridge.py >/dev/null; then
	# The bridge keeps calling paired boards, with their old pairing, which
	# gets in the way of pairing a board afresh.
	echo "Stop the game and balance_bridge.py first, then rerun this script." >&2
	exit 1
fi
if ! lsmod | grep -q '^hid_wiimote'; then
	sudo modprobe hid-wiimote
fi
bluetoothctl power on >/dev/null
bluetoothctl pairable on >/dev/null

# Classic Bluetooth only: the boards don't use Bluetooth LE, and leaving it
# out keeps the search for them running back to back.
SCAN=""
stop_scan() {
	[ -n "$SCAN" ] || return 0
	kill "$SCAN" 2>/dev/null
	wait "$SCAN" 2>/dev/null
	SCAN=""
}
start_scan() {
	stop_scan
	bluetoothctl --timeout 300 scan bredr >/dev/null 2>&1 &
	SCAN=$!
}
trap stop_scan EXIT
start_scan

echo "Press the red sync button under the board's battery cover now"
echo "(the front LED blinks). Looking for the board for $SCAN_S s..."
board=""
deadline=$((SECONDS + SCAN_S))
while ((SECONDS < deadline)); do
	sleep 1
	board=$(find_board) || continue
	if info "$board" | grep -q "Paired: yes"; then
		# Synced before: pressing sync made the board forget that pairing, and
		# the Pi only fills in the PIN when pairing from scratch, so forget it
		# here too and find the board again with a fresh scan.
		echo "Forgetting the old pairing of $board; finding it again..."
		echo "(if the LED stops blinking, press sync again)"
		bluetoothctl remove "$board" >/dev/null
		board=""
		start_scan
		deadline=$((SECONDS + SCAN_S))
		continue
	fi
	break
done
stop_scan

if [ -z "$board" ]; then
	echo "No board found. Check its batteries, press sync again and rerun this script." >&2
	exit 1
fi

echo "Found $board, pairing..."
if timeout 20 bluetoothctl pair "$board" </dev/null | grep -q "Pairing successful"; then
	paired=1
	echo "Paired."
else
	paired=0
	echo "Pairing failed: connecting without it, which works until the board turns off."
fi
bluetoothctl trust "$board" >/dev/null

# Connect right away: a freshly synced board waits only a few seconds for the
# Pi to open its input channels, then turns itself off.
echo "Connecting..."
for ((i = 0; i < 10; i++)); do
	timeout 10 bluetoothctl connect "$board" </dev/null >/dev/null 2>&1
	wait_hid "$board" && break
	sleep 1
done

if ! hid_up "$board"; then
	echo "Could not connect to $board. Press sync again and rerun this script." >&2
	exit 1
fi

echo "Connected: the front LED stays on. Keep the board empty for a few"
echo "seconds while the bridge (if it is running) tares it."
if [ "$paired" = 1 ]; then
	echo "Next time, press the front button while the bridge or the game runs."
else
	echo "Next time, press sync and run this script again."
fi
