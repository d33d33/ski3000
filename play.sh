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

# Without the bridge the game sees no boards at all, so if it ever stops,
# start it again. Told to stop, the loop stops the bridge it is running and
# starts no other.
(
	trap 'kill $child 2>/dev/null; exit 0' TERM
	while :; do
		python3 balance_bridge.py &
		child=$!
		wait $child
		echo "The bridge stopped; restarting it."
		sleep 1 &
		child=$!
		wait $child
	done
) &
BRIDGE=$!
trap 'kill $BRIDGE 2>/dev/null; wait $BRIDGE 2>/dev/null; boards_off' EXIT
./build/ski3000.arm64 "$@"
