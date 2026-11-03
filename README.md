# ski3000

Live readout of a Wii Balance Board on a Raspberry Pi: the four corner load
sensors, the total weight, and the center of mass, updated on a single line.

```
     TL     TR     BL     BR |   Total |   X cm   Y cm
   18.2   19.5   16.9   17.3 |    71.9 |   +0.5   +0.9
```

## Requirements

- A Raspberry Pi with Bluetooth (Pi 3, 4, 5, Zero W / 2 W, or a USB dongle)
- Raspberry Pi OS (Lite is fine)
- A Wii Balance Board with fresh AA batteries

The Linux kernel already includes the `hid-wiimote` driver, so no extra driver
is needed.

## 1. Install dependencies on the Pi

```bash
sudo apt update
sudo apt install git python3-evdev evtest
sudo modprobe hid-wiimote
```

Use the apt package rather than pip: pip is not installed on Raspberry Pi OS
Lite, and the system package avoids conflicts with the system Python.

## 2. Pair the board

Open the battery cover under the board to reach the red **sync** button, then:

```bash
bluetoothctl
```

```
power on
agent on
default-agent
scan on
```

Press the red sync button (the front LED blinks). When `Nintendo RVL-WBC-01`
appears, using its MAC address:

```
pair XX:XX:XX:XX:XX:XX
trust XX:XX:XX:XX:XX:XX
connect XX:XX:XX:XX:XX:XX
scan off
exit
```

The LED stays solid once connected. The board is only discoverable for about
20 seconds, so press sync again if pairing fails.

To check it works, run `sudo evtest`, pick "Nintendo Wii Remote Balance
Board" and step on it: `ABS_HAT0X`, `ABS_HAT0Y`, `ABS_HAT1X` and `ABS_HAT1Y`
should change.

## 3. Get the code onto the Pi

Either clone from wherever you push this repo:

```bash
git clone <your-remote-url> ski3000
```

or copy it from your computer:

```bash
scp -r ski3000 pi@<pi-address>:~/
```

## 4. Run

**Keep the board empty when starting**: the script spends 2 seconds measuring
each corner and subtracts that offset (tare) from every later reading.

```bash
cd ski3000
python3 balance.py
```

Stop with `Ctrl+C`.

## Reading the output

| Column | Meaning |
| --- | --- |
| TL, TR, BL, BR | Load on each corner sensor, in kg (top-left, top-right, bottom-left, bottom-right) |
| Total | Sum of the four corners, in kg |
| X cm | Center of mass from the middle of the board; positive = leaning right |
| Y cm | Center of mass from the middle of the board; positive = leaning toward the top edge |

Below 2 kg the center of mass shows `--`, since the ratio is only noise with
nobody on the board.

## Troubleshooting

- **Board not found**: it fell asleep or disconnected. Press the front button
  to reconnect; if that does not work, press the red sync button.
- **One corner reads a few kg when empty**: handled by the tare at startup.
  Large drift usually comes from weak batteries or carpet / an uneven floor.
- **X or Y go the wrong way**: the board is oriented differently from the
  driver's idea of "top" and "left". Flip the sign in the `x =` / `y =` lines,
  or swap the labels in `CODES`.
- **`python: command not found`**: use `python3`.
