# Al-Hamra High road joins

Branch `chatgpt/hamra-high-roads`, based on `fb7ced00`.

## Cause and change

Every visual street segment used to extend by half a road width past both endpoints. Consecutive
segments therefore laid coplanar triangles over each other at every bend. From the recorded
230-m straight-down High view, those depth ties read as the known saw-tooth pattern.

High and Ultra now use one capped miter shared by both pieces at an internal street point. Low and
Medium still execute the original rectangular-cap path. No material, texture, quality preset,
physics, soldier or store file changed.

## Measured geometry

Command:

```sh
godot --headless --path . --script res://tools/road_join_probe.gd
```

Godot 4.7.2, the real `jeddah_hamra` OSM data:

| Metric | Before | After High | Low after |
| --- | ---: | ---: | ---: |
| Internal joins measured | 1,396 | 1,396 | unchanged path |
| Joins with coplanar overlap | 1,396 | 4 | 1,396 |
| Coplanar overlap area | 63,122.470 m² | 1.548 m² | unchanged |
| Shared edge joins | 0 | 1,396 | 0 |
| Street draw surfaces | 10 | 10 | 10 |
| Street primitives | 14,252 | 14,252 | 14,252 |

The four remaining intersections are nearly reversing OSM bends. Their combined overlap is
0.0025% of the former area and the miter remains capped at twice the road half-width to avoid a
long spike.

## Tests

- `915 tests, 0 failed assertions`
- `71 checks, 0 failed`, `OP TEST PASS`
- `test_street_geometry`: 2 tests, 0 failed assertions
- Android phone: `NOT VERIFIED`

The first full unit run used a stale local Godot global-class cache after pulling the new
`ArmSleeves` class from main and reported eight false failures. Running the headless editor scan
registered the new class; the complete rerun above passed.

## Visual-review blocker

The current executor has neither X11/Wayland nor Xvfb. The full-match shot command fails before
project startup with `Unable to create DisplayServer`, and the headless display driver is dummy and
cannot return a viewport texture. No before/after gameplay image or FPS claim is made.

Before merge, run the same full-match view on a graphical executor:

```sh
WOW_SPOT_ONLY=fight_top godot --path . --resolution 1280x720 -- \
  --wow-host --wow-bots=0 --wow-map=jeddah_hamra --wow-time=noon --wow-gfx=2 \
  --wow-spot-shots=<dir>,after
```

Compare it with the same command on `fb7ced00`. Do not merge if the miter creates a gap or a spike.
