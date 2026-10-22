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

## Baseline run (Stage 0, 15:00, `tools/fight_showcase.gd`)

| Run | Result |
|---|---|
| Town, 3 bots, 14 townspeople, scripted fight | 0 errors, 0 warnings in the log; static memory 67 MB, video memory 336 MB (textures 276 MB), 4,774 objects, 1,506 nodes; 119 draw calls, 432k primitives |
| Range, 5 bots | did not finish in 240 s twice (10 of 16 screenshots): the Mac was swapping (13.8 of 14.3 GB swap used, load average 29–39; training script 2.4 GB, VM 2.3 GB). Not a game fault; the same run took about 30 s this morning |

Rule for later measurements: note load and swap; repeat when the machine is quiet.

Pending: the cost of each quality tier at the square (`--wow-gfx=0..3`) once the machine is quiet;
the last attempt (15:38) had load average 40–52 and 13.8 GB of swap in use.

## Not yet measured

Memory use, load times, the town with bots, and any phone. These need the Android build.
