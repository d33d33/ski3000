#!/usr/bin/env python3
"""Stream every connected Wii Balance Board to the game over UDP.

Each board update becomes one JSON datagram:

    {"player": 1, "total": 71.9, "x": 0.5, "y": 0.9}

total is in kg, x / y are the center of mass in cm from the middle of the
board (0 with nobody on it). Boards are picked up as they connect, and each
one gets the lowest free player number.

A paired board whose front button is pressed doesn't call the Pi: it blinks
for a few seconds waiting to be called. So while seats are free, the bridge
keeps calling every paired board that isn't connected, one at a time.

Linux only reports a board when its reading changes, so an empty, still
board can go quiet for seconds. Every board's last reading is therefore
re-sent at least every HEARTBEAT_S, so the game knows it is still there.
"""
import argparse
import glob
import json
import select
import socket
import subprocess
import threading
import time

from evdev import InputDevice, list_devices, ecodes

from balance import CODES, center_of_mass, tare

RESCAN_S = 2.0      # how often to look for newly connected boards
HEARTBEAT_S = 0.1   # longest time between two datagrams for a connected board
BOARD_NAME = "Nintendo RVL-WBC-01"
CALL_PAUSE_S = 1.0  # pause between two calls, leaving the radio to the boards


class Board:
    def __init__(self, dev, player):
        self.dev = dev
        self.player = player
        self.offset = tare(dev)
        self.c = dict.fromkeys(self.offset, 0.0)
        self.sent = 0.0     # time.monotonic() of the last datagram


def event_number(path):
    return int(path.rsplit("event", 1)[1])


def scan(boards, max_players):
    """Open boards that are not open yet, taring each one."""
    open_paths = {b.dev.path for b in boards.values()}
    for path in sorted(list_devices(), key=event_number):
        if path in open_paths:
            continue
        # A device can vanish at any moment (a board connecting or switching
        # off): skip it, the next scan sees what is there by then.
        try:
            dev = InputDevice(path)
        except OSError:
            continue
        if "Balance Board" not in dev.name:
            dev.close()
            continue
        free = set(range(1, max_players + 1)) - {b.player for b in boards.values()}
        if not free:
            dev.close()
            return
        player = min(free)
        print(f"Player {player}: board found on {path}, taring - keep it empty...")
        try:
            board = Board(dev, player)
        except OSError:
            print(f"Player {player}: board gone before it was tared")
            dev.close()
            continue
        boards[dev.fd] = board
        print(f"Player {player}: ready")


def connected_addresses():
    """Bluetooth addresses the kernel has an input device for."""
    found = set()
    for path in glob.glob("/sys/bus/hid/devices/*/uevent"):
        try:
            with open(path) as f:
                for line in f:
                    if line.startswith("HID_UNIQ="):
                        found.add(line[len("HID_UNIQ="):].strip().upper())
        except OSError:
            pass
    return found


def bluetoothctl(*args):
    try:
        return subprocess.run(["bluetoothctl", *args], stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=15).stdout
    except subprocess.TimeoutExpired:
        return ""


def paired_boards():
    return [line.split()[1] for line in bluetoothctl("devices", "Paired").splitlines()
            if line.startswith("Device ") and BOARD_NAME in line]


def keep_calling_boards(seats_free):
    """Call every paired board that isn't connected, for as long as the bridge
    runs. A call to a board that is off takes about 5 s to give up; a board
    blinking after its front button was pressed answers and connects."""
    try:
        while True:
            called = False
            if seats_free():
                for mac in paired_boards():
                    if mac.upper() in connected_addresses() or not seats_free():
                        continue
                    bluetoothctl("connect", mac)
                    called = True
                    time.sleep(CALL_PAUSE_S)
            if not called:
                time.sleep(RESCAN_S)
    except OSError as e:
        print(f"Not calling paired boards ({e}): press sync and run pair_board.sh to connect one.")


def send(sock, target, board):
    xy = center_of_mass(board.c) or (0.0, 0.0)
    msg = {
        "player": board.player,
        "total": round(sum(board.c.values()), 2),
        "x": round(xy[0], 2),
        "y": round(xy[1], 2),
    }
    sock.sendto(json.dumps(msg).encode(), target)
    board.sent = time.monotonic()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--host", default="127.0.0.1",
                        help="machine running the game (default: this one)")
    parser.add_argument("--port", type=int, default=4242)
    parser.add_argument("--players", type=int, default=4,
                        help="maximum number of boards (default: 4)")
    args = parser.parse_args()

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    target = (args.host, args.port)
    boards = {}  # fd -> Board
    next_scan = 0.0
    threading.Thread(target=keep_calling_boards,
                     args=(lambda: len(boards) < args.players,), daemon=True).start()

    print(f"Sending to {args.host}:{args.port}. Waiting for Balance Boards...")
    while True:
        if time.monotonic() >= next_scan and len(boards) < args.players:
            scan(boards, args.players)
            next_scan = time.monotonic() + RESCAN_S

        ready, _, _ = select.select([b.dev for b in boards.values()], [], [], HEARTBEAT_S)
        for dev in ready:
            board = boards[dev.fd]
            try:
                events = list(dev.read())
            except OSError:
                print(f"Player {board.player}: board disconnected")
                del boards[dev.fd]
                dev.close()
                continue
            for e in events:
                if e.type == ecodes.EV_ABS and e.code in CODES:
                    name = CODES[e.code]
                    board.c[name] = e.value / 100 - board.offset[name]
                elif e.type == ecodes.EV_SYN:
                    send(sock, target, board)

        now = time.monotonic()
        for board in boards.values():
            if now - board.sent >= HEARTBEAT_S:
                send(sock, target, board)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print()
