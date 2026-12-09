#!/bin/sh
# Run the game as the whole X session, with no desktop (Raspberry Pi OS Lite
# with Xorg). From the Pi's own console, not over SSH:
#
#   ./kiosk.sh
#
# Starts X with no mouse pointer, switches the screen to 1920x1080 (4K is
# more than the Pi can draw smoothly), keeps it from blanking, and runs
# play.sh full screen. Quitting the game ends the X session. Set KIOSK_MODE
# to use another resolution, e.g. KIOSK_MODE=1280x720.
cd "$(dirname "$0")"
MODE=${KIOSK_MODE:-1920x1080}

if [ -z "${DISPLAY:-}" ]; then
	# Not in X yet: start it, with this script as its only program.
	exec startx "$PWD/kiosk.sh" -- -nocursor
fi

output=$(xrandr --query | awk '$2 == "connected" { print $1; exit }')
if [ -z "$output" ] || ! xrandr --output "$output" --mode "$MODE"; then
	echo "Could not switch ${output:-the screen} to $MODE: keeping its current mode." >&2
	MODE=$(xrandr --query | awk '$2 == "connected" {
		for (i = 3; i <= NF; i++) if ($i ~ /^[0-9]+x[0-9]+\+/) { sub(/\+.*/, "", $i); print $i; exit }
	}')
fi
xset s off
xset -dpms 2>/dev/null  # not there when DPMS is already turned off in Xorg

# No window manager runs here to make the window full screen, so also give
# it the screen's size and place it in the corner.
exec ./play.sh --fullscreen --resolution "$MODE" --position 0,0
