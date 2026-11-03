#!/usr/bin/env python3
"""Live readout of a Wii Balance Board: four corners, total weight, center of mass."""
import select
import time

from evdev import InputDevice, list_devices, ecodes

# Distance between the sensors on a Wii Balance Board, in cm
SPAN_X = 43.3   # left <-> right
SPAN_Y = 23.8   # top <-> bottom
MIN_KG = 2.0    # below this, the center of mass is meaningless

CODES = {
    ecodes.ABS_HAT0X: "TR",  # top-right
    ecodes.ABS_HAT0Y: "BR",  # bottom-right
    ecodes.ABS_HAT1X: "TL",  # top-left
    ecodes.ABS_HAT1Y: "BL",  # bottom-left
}


def find_board():
    for path in list_devices():
        dev = InputDevice(path)
        if "Balance Board" in dev.name:
            return dev
    raise SystemExit("Balance Board not found - is it connected?")


def tare(dev, seconds=2.0):
    """Average each corner over a few seconds with the board empty."""
    cur = {name: dev.absinfo(code).value / 100 for code, name in CODES.items()}
    sums = dict.fromkeys(cur, 0.0)
    n = 0
    end = time.time() + seconds
    while time.time() < end:
        ready, _, _ = select.select([dev], [], [], 0.02)
        if ready:
            for e in dev.read():
                if e.type == ecodes.EV_ABS and e.code in CODES:
                    cur[CODES[e.code]] = e.value / 100
        for k in cur:
            sums[k] += cur[k]
        n += 1
    return {k: sums[k] / n for k in sums}


def center_of_mass(c):
    """(x, y) in cm from the middle of the board, or None with nobody on it."""
    total = sum(c.values())
    if total < MIN_KG:
        return None
    right = c["TR"] + c["BR"]
    left = c["TL"] + c["BL"]
    top = c["TL"] + c["TR"]
    bottom = c["BL"] + c["BR"]
    x = (right - left) / total * SPAN_X / 2
    y = (top - bottom) / total * SPAN_Y / 2
    return x, y


def main():
    dev = find_board()
    c = {"TL": 0.0, "TR": 0.0, "BL": 0.0, "BR": 0.0}

    print("Taring - keep the board empty...")
    offset = tare(dev)
    print("Offsets: " + "  ".join(f"{k} {v:+.1f}" for k, v in offset.items()) + "\n")

    print(f"{'TL':>7}{'TR':>7}{'BL':>7}{'BR':>7} |{'Total':>8} |{'X cm':>7}{'Y cm':>7}")

    for event in dev.read_loop():
        if event.type == ecodes.EV_ABS and event.code in CODES:
            name = CODES[event.code]
            c[name] = event.value / 100 - offset[name]  # driver reports 10 g steps
        elif event.type == ecodes.EV_SYN:
            total = sum(c.values())
            xy = center_of_mass(c)
            if xy:
                com = f"{xy[0]:+7.1f}{xy[1]:+7.1f}"
            else:
                com = f"{'--':>7}{'--':>7}"

            print(
                f"\r{c['TL']:7.1f}{c['TR']:7.1f}{c['BL']:7.1f}{c['BR']:7.1f} |"
                f"{total:8.1f} |{com}",
                end="", flush=True,
            )


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print()
