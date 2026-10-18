# World of Warriors

Open-world action game built with **Godot 4.7** (GDScript). The player creates a character who
starts at age 18 with 50% combat proficiency and grows through training, missions and time.

Status: **Milestone B (playable character)**. See `docs/ARCHITECTURE.md` for structure and the
roadmap, and `docs/ASSETS.md` for what still has to be replaced by real art.

## Run

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
$GODOT --path .                       # play
$GODOT --path . -e                    # open the editor
```

## Test

```sh
$GODOT --headless --path . --import                                 # first run / after asset changes
$GODOT --headless --path . --script res://tests/run_tests.gd        # unit tests (exit 1 on failure)
$GODOT --path . -- --wow-autoplay --wow-save-dir=/tmp/wow --wow-shots=/tmp/wow/shots --wow-lang=ar
```

The autoplay run uses the real renderer: it creates a character, moves, sprints, jumps, strikes a
training dummy, switches camera, saves, reloads and checks the result, then prints
`AUTOPLAY PASS` or the failing checks.

Developer flags (after `--`): `--wow-lang=ar|en`, `--wow-save-dir=PATH`, `--wow-timescale=N`
(speed up in-game time, e.g. to test aging), `--wow-no-capture`, `--wow-autoplay`, `--wow-shots=DIR`.

## Controls

WASD move · mouse look · Shift sprint · Space jump · C crouch · left click strike · E interact ·
V first/third person · H help · Esc pause. Controllers are mapped too (left stick, right stick, A, B, X, Y, RB, Start).

## Known limits on the current development Mac

- The GPU (AMD R9 M370X, Metal 2) cannot run Godot's Vulkan renderers, so the project uses the
  **Compatibility (OpenGL)** renderer. It also runs on the widest range of phones.
- `git-lfs` is not installed yet; install it before adding large art files.
