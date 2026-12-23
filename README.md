# ski3000

A ski jump game played on a Wii Balance Board, in the spirit of the Wii Fit
mini game, running on a Raspberry Pi. One board per player, up to four.

The repo has these parts:

| Part | What it does |
| --- | --- |
| [balance.py](balance.py) | Live readout of the board in the terminal: four corners, total weight, center of mass. Use it to check the board works. |
| [pair_board.sh](pair_board.sh) | Pairs a new board with the Pi. |
| [balance_bridge.py](balance_bridge.py) | Reads every connected board and streams it to the game over UDP (port 4242), and connects paired boards when their front button is pressed. |
| [game/](game/) | The game, a [Godot 4.7](https://godotengine.org) project, in 3D with a 2D side view as a fallback. |

```
[Balance Board] --Bluetooth--> balance_bridge.py --UDP :4242--> Godot game
```

The game never talks to the board directly, so you can run the game on your
computer while the bridge runs on the Pi, or play with the keyboard and no
board at all.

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

## 2. Get the code onto the Pi

Either clone from wherever you push this repo:

```bash
git clone <your-remote-url> ski3000
```

or copy it from your computer:

```bash
scp -r ski3000 pi@<pi-address>:~/
```

## 3. Pair the board

Run, on the Pi:

```bash
cd ski3000
./pair_board.sh
```

When it asks, open the battery cover under the board and press the red
**sync** button (the front LED blinks). The script finds the board, pairs,
trusts and connects it; the LED then stays on. Do it once per board, one
board at a time: boards that are already connected are left alone, and
the bridge (or the game) must not be running.

After that, press the front button to switch a board on while the bridge is
running (on its own or through `play.sh`). A board doesn't call the Pi by
itself: it blinks for a few seconds waiting to be called, and the bridge
keeps calling every paired board that isn't connected until all the
players' seats are taken.

Pressing sync makes a board forget its pairing, so syncing a board the Pi
already knows makes the script forget it on the Pi too and pair it afresh.
The board is only discoverable for about 20 seconds after pressing sync:
if the LED stops blinking before staying on, press sync again.

Pairing by hand in `bluetoothctl` often stops at "Enter PIN code": a Wii
board's PIN is the Pi's Bluetooth address as raw bytes, which can't be
typed. BlueZ fills it in by itself, but only during a `pair`, and only once
the board's name, `Nintendo RVL-WBC-01`, has shown up in the scan; pairing
before that asks for the PIN and fails. The script waits for the name. By
hand: `remove` the board's address if the Pi knew it before, wait for the
name, then `pair`, `trust` and `connect` it straight away, since a freshly
synced board turns itself off after a few seconds if nothing connects to
it.

To check it works, run `sudo evtest`, pick "Nintendo Wii Remote Balance
Board" and step on it: `ABS_HAT0X`, `ABS_HAT0Y`, `ABS_HAT1X` and `ABS_HAT1Y`
should change.

## 4. Check the board

**Keep the board empty when starting**: the script spends 2 seconds measuring
each corner and subtracts that offset (tare) from every later reading.

```bash
python3 balance.py
```

Stop with `Ctrl+C`.

```
     TL     TR     BL     BR |   Total |   X cm   Y cm
   18.2   19.5   16.9   17.3 |    71.9 |   +0.5   +0.9
```

## Reading the output

| Column | Meaning |
| --- | --- |
| TL, TR, BL, BR | Load on each corner sensor, in kg (top-left, top-right, bottom-left, bottom-right) |
| Total | Sum of the four corners, in kg |
| X cm | Center of mass from the middle of the board; positive = leaning right |
| Y cm | Center of mass from the middle of the board; positive = leaning toward the top edge |

Below 2 kg the center of mass shows `--`, since the ratio is only noise with
nobody on the board.

## The game

### How to play

Everything on screen is in French, for the players; this README stays in
English.

1. **Step on the board** and hold still while it weighs you. Your jumper waits
   on the start bar and cheers when you step on. Once the first player is
   weighed, a 5 s countdown ("Départ dans 5") gives the others time to step
   on; then the camera turns round the jumpers and cuts to the view down
   the in-run.
2. **Crouch** during the countdown and **keep your balance centered** (the
   marker inside the green band on the right) all the way down the in-run.
   Leaning forward or back slows you down.
3. **Stand up quickly at the end of the ramp.** Standing up pushes the load
   on the board well above your body weight, and that spike is the jump. A
   push in the last 4 m is a perfect take-off and pops you high off the lip;
   too early or too late and you still fly, just not as far.
4. **Lean forward in the air**, onto your toes, like a real ski jumper over
   their skis: the green band on the gauge moves up to show where. Holding
   the marker in it makes you glide furthest, and the closer to the dark
   line in its middle, the further still; staying centered or leaning too
   far costs distance. Touching down outside a zone twice as wide as the
   green band, back or forward, is a fall, and so is an empty board.
5. **Slide down to the finish.** After landing everyone races down the rest
   of the hill and stops at the bottom, in front of the crowd. The results
   show once the last jumper has stopped, and the winner celebrates: the
   camera swings round in front of them as they hop on their skis, arms in
   the air, under a shower of confetti (unless they fell).
6. **Step off the board** to jump again.

The flight is arcade, tuned for kids rather than for physics: an average
jump goes about 170 m, and a perfect one past the gold line at 340 m: about
342 m with the marker at the edge of the green band, up to about 360 m held
dead centre. The red line at 240 m is the K-point.

The weigh-in also sets each player's difficulty, shown next to their name
(as Facile, Moyen and Difficile). The weight itself is never shown on
screen, since the game runs at public events:

| Level | Weight | What changes |
| --- | --- | --- |
| Easy | under 22 kg | Twice the balance tolerance, a perfect take-off anywhere in the last 7 m, a gentler stand-up counts as a push, leaning costs less in the air, and a wider band means a wider safe landing. |
| Medium | 22 to 50 kg | The base tuning. |
| Hard | over 50 kg | Tighter balance, a perfect take-off only in the last 2.5 m, leaning costs more, and the narrow band means a narrow safe landing. |

A perfect jump flies just as far at every level; the easier ones forgive
more mistakes. Keyboard players count as 40 kg, so Medium.

A run lasts about 20 s from the go to the finish: about 6.5 s on the in-run,
then the flight and the slide share the rest. A long flight leaves less hill
to slide down, so everyone finishes at about the same time (18 to 22 s).

![The four jumpers on the start bar, seen from the front: player 2 in red, 4 in orange, 3 in green and 1 in blue](docs/players_closeup.png)

The four jumpers on the start bar, seen from the front (the whole screen is
in [docs/players.png](docs/players.png)).

Up to four players race side by side, one board each: player 1 in blue,
player 2 in red, player 3 in green and player 4 in orange. Seen from behind,
players 1 and 3 are on the left of the ramp and 2 and 4 on the right, like
their panels and balance gauges on screen (1 and 2 at the top and on the
outside, 3 and 4 at the bottom and on the inside). The run starts 5 s
after the first player is weighed (`START_WAIT_S` in
[race.gd](game/scripts/race.gd)), or as soon as every connected board has a
weighed player; someone still being weighed then is waited for. A board
left empty sits the run out ("Attends le prochain départ"), and so does
anyone who steps on during a run: they join the next one. In the air
the camera keeps everyone still flying in the frame, pulling back when they
spread out; once the last jumper has landed it follows the winner down to
the finish. The longest jump without a fall wins; equal jumps share the
win.

The longest jump of the day without a fall is the **record of the day**,
shown at the bottom of the screen ("Record") for everyone who plays
that day, since players change all day long. Beating it shows "Nouveau
record !". It is saved in `record.cfg`, in the game's data folder (on the
Pi, `~/.local/share/godot/app_userdata/Ski 3000/`), so restarting the game
keeps it; it starts again from zero the next day. Delete that file to clear
it sooner. Even a perfect jump can be beaten by one held closer to the
middle of the green band, and nobody stays dead centre on a real board, so
the record keeps creeping up during the day.

The keyboard is for test runs without a board: a player joins by pressing
one of their keys (the lean drifts on its own, so keep correcting it). The
keys aren't shown on screen, and keyboard runs don't count for the record.

| Player | Balance | Push off |
| --- | --- | --- |
| 1 | Up / Down | Space |
| 2 | W / S | E |
| 3 | T / G | Y |
| 4 | I / K | O |

After a run, step off the boards to go again, or press Enter. Escape quits.

### Develop on your computer

Install [Godot 4.7](https://godotengine.org/download), open
`game/project.godot`, and press Play (F5). It runs with the keyboard.

To use the real board while developing, run the bridge on the Pi and point it
at your computer (both on the same network):

```bash
python3 balance_bridge.py --host <your-computer-ip>
```

### How the game is organised

The jump itself is computed on the hill's 2D profile (the hill is symmetric,
so the physics never needs the third dimension). Two views draw it:

| File | What it is |
| --- | --- |
| [race.gd](game/scripts/race.gd) | The race: one jump per player, starting their countdowns together, who the camera follows, results. |
| [jump.gd](game/scripts/jump.gd) | One player's game: states, push-off detection, in-run and flight physics. No drawing. |
| [hill_profile.gd](game/scripts/hill_profile.gd) | The hill's shape: in-run, take-off table, landing slope, distances. |
| [main_3d.gd](game/scripts/main_3d.gd) | The 3D view (default): chase camera, sky, sun. Uses [hill_3d.gd](game/scripts/hill_3d.gd) and [jumper_3d.gd](game/scripts/jumper_3d.gd). |
| [hill_details.gd](game/scripts/hill_details.gd) | The venue around the 3D hill: start bar, start house and stairs, banners, judges' tower, finish fence and crowd. |
| [main_2d.gd](game/scripts/main_2d.gd) | The 2D side view. Uses [hill_2d.gd](game/scripts/hill_2d.gd) and [jumper_2d.gd](game/scripts/jumper_2d.gd). |
| [hud.gd](game/scripts/hud.gd) | Text and balance gauge, shared by both views. |

The whole 3D world is generated from the profile in code, with no imported
models, so changing the hill in `hill_profile.gd` reshapes everything.

To play the 2D view, open `game/scenes/main_2d.tscn` in the editor and press
F6 (Run Current Scene), or make it the main scene in **Project > Project
Settings > Application > Run** before exporting.

### Run it on the Pi

The game needs a graphical session (X11 or Wayland). A Pi 4 or 5 is
recommended.

1. In Godot, open **Editor > Manage Export Templates** and download the
   templates for 4.7.2 (once).
2. **Project > Export**, select the **Raspberry Pi** preset (Linux, arm64),
   and click **Export Project**. It writes `build/ski3000.arm64`.
3. Copy the repo with the `build/` folder to the Pi.

**On Raspberry Pi OS with desktop**, with the boards empty, run from a
terminal on the desktop:

```bash
./play.sh
```

`play.sh` starts the bridge (which tares each board) and runs the game.
When the game exits, it stops the bridge and switches the boards off.

**On Raspberry Pi OS Lite**, the game can run as the only thing on screen,
with no desktop. Install Xorg once:

```bash
sudo apt install xorg
```

On a Pi 5, also tell Xorg which graphics device drives the screen: the Pi
5 has two, and without this `startx` stops with "Cannot run in framebuffer
mode". Create `/etc/X11/xorg.conf.d/99-vc4.conf` with:

```
Section "OutputClass"
    Identifier "vc4"
    MatchDriver "vc4"
    Driver "modesetting"
    Option "PrimaryGPU" "true"
EndSection
```

Then, logged in on the Pi's own screen and keyboard (not over SSH), with
the boards empty:

```bash
./kiosk.sh
```

`kiosk.sh` starts X with no mouse pointer, switches the screen to
1920x1080 (a 4K screen is more than the Pi can draw smoothly), keeps it
from blanking and runs `play.sh` full screen. Escape quits the game, which
ends the session. For another resolution, set `KIOSK_MODE`, e.g.
`KIOSK_MODE=1280x720 ./kiosk.sh`.

### Tuning

The gameplay constants are at the top of
[game/scripts/jump.gd](game/scripts/jump.gd). `LEVELS` holds what differs
between Easy, Medium and Hard: how much lean is tolerated (`dead_zone`), the
perfect take-off zone (`perfect_m`), push-off sensitivity (`push_ratio`),
and how much balance matters in the air (`sink`); `EASY_BELOW_KG` and `HARD_ABOVE_KG` set the weights. The rest is
shared: the take-off window, how far forward to lean in the air
(`FLIGHT_LEAN`), how far from it a landing is a fall (`CRASH_BANDS`, in
green band half-widths), and the flight: `POP_SPEED` for how high a good push sends
you, `GLIDE_GRAVITY` for how long you glide, `CENTRE_GLIDE` and
`CENTRE_DRAG` for how much staying in the middle of the green band adds
(up to about 19 m), and the slide down:
`SLIDE_BOOST` and `SLIDE_DRAG` for how fast, `FINISH_X` for where it stops.
The hill's size and the K-point / gold line are in
[game/scripts/hill_profile.gd](game/scripts/hill_profile.gd).
Board-specific settings are in
[game/scripts/board_input.gd](game/scripts/board_input.gd):

- `LEAN_RANGE_CM`: how far you have to shift your weight for a full lean.
- `LEAN_SIGN`: set to `-1.0` if leaning on your toes shows as leaning back
  (it depends on which way you face the board).

If the 3D view is slow on the Pi, set `SHADOWS` to `false` in
[game/scripts/main_3d.gd](game/scripts/main_3d.gd), lower `TREES` in
[hill_3d.gd](game/scripts/hill_3d.gd) or `CROWD` in
[hill_details.gd](game/scripts/hill_details.gd), or fall back to the 2D
view.

Jump results are printed to the console, which helps when tuning on the Pi.

### Multiplayer

The bridge handles up to four boards: each new board gets the lowest free
player number, and its datagrams carry that number, so the game's four
players match the bridge's default `--players 4`. The player count and colors
are in [race.gd](game/scripts/race.gd), the lanes and the in-run's width
(`LANES`, `INRUN_HALF`) in [hill_3d.gd](game/scripts/hill_3d.gd), and the
keys in [board_input.gd](game/scripts/board_input.gd).

## Troubleshooting

- **Board not found**: it fell asleep or disconnected. Press the front button
  with the bridge running; if that does not work, stop the bridge, run
  `./pair_board.sh` and press the red sync button. Right after a board
  switches off, the Pi takes about 20 seconds to notice, and the front
  button doesn't reconnect it until then.
- **One corner reads a few kg when empty**: handled by the tare at startup.
  Large drift usually comes from weak batteries or carpet / an uneven floor.
- **X or Y go the wrong way**: the board is oriented differently from the
  driver's idea of "top" and "left". Flip the sign in the `x =` / `y =` lines,
  or swap the labels in `CODES`.
- **`python: command not found`**: use `python3`.
- **The game ignores the board**: check the bridge prints `Player 1: ready`,
  and that `--host` points at the machine running the game. A firewall on
  that machine can block UDP port 4242.
- **Jumps trigger by themselves, or not at all**: lower or raise
  `push_ratio` for that player's level in `LEVELS`, in `jump.gd`.
