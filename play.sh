#!/bin/sh
# Start the board bridge, run the game, and when the game exits stop the
# bridge and switch the boards off.
cd "$(dirname "$0")"

boards_off() {
	# A Wii board powers down when the Pi drops its connection.
	for mac in $(bluetoothctl devices Connected 2>/dev/null |
		awk '/Nintendo RVL-WBC-01/ { print $2 }'); do
		bluetoothctl disconnect "$mac" >/dev/null 2>&1
	done
}

python3 balance_bridge.py &
BRIDGE=$!
trap 'kill $BRIDGE 2>/dev/null; wait $BRIDGE 2>/dev/null; boards_off' EXIT
./build/ski3000.arm64 "$@"
