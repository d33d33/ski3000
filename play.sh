#!/bin/sh
# Start the board bridge, run the game, and stop the bridge when the game exits.
cd "$(dirname "$0")"
python3 balance_bridge.py &
BRIDGE=$!
trap 'kill $BRIDGE 2>/dev/null' EXIT
./build/ski3000.arm64 "$@"
