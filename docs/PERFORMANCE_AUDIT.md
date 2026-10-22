# Performance audit (2026-10-22)

All numbers measured on this Mac (i7-4870HQ, R9 M370X) at 1280x720 on Medium, while a
training script used up to 270% CPU, plus a VM and ZenDashboard (load average 15–20 on 8
threads). Identical runs differ by about ±7 fps, so render time and draw calls are the steadier
measures. Tools: `tools/town_showcase.gd` (`--wow-town-profile`), `tools/range_showcase.gd`,
`tools/town_mesh_stats.gd`, macOS `sample`.

| Scene | fps | Render CPU | Draw calls | Note |
|---|---|---|---|---|
| Town square, before 2026-10-22 work | 41 | 18.4 ms | 370 | |
| Town square, after | 48–60 (noisy) | 11–12.8 ms | 154 | one surface per dressed person, indexed buildings, chunk shadow casters, MultiMesh goods |
| Town street | 76–88 | 3 ms | 98–102 | |
| Range with 5 bots, dust | 75.8 | | 165 | |
| Heat haze cost (High) | 89 → 82 | | | about 0.9 ms |

## Findings

- On this AMD GL driver every skinned surface ends a transform-feedback pass with a GPU
  submission (`glEndTransformFeedback`, about a fifth of the frame before the fix). People must
  stay one surface each.
- The separate render thread crashes at start (Godot marks it experimental).
- A real OmniLight3D for muzzle flashes stalls about 145 ms on first use; faked instead.
- Townspeople animate every frame within 20 m (the owner saw choppiness otherwise).

## Not yet measured

Memory use, load times, the town with bots, and any phone. These need the Android build.
