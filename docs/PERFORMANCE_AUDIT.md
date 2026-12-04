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

## Stage 1 of the cloud run (2026-12-04, 01:50-04:35 Riyadh)

Measured in the cloud (Linux, 2 cores, Godot 4.7.2, `gl_compatibility` on software OpenGL
(llvmpipe) under `xvfb-run`), Medium tier fixed for every run (the probes now set it and stop the
automatic lowering), 1280x720. Software GL frame rates and `TIME_PROCESS` there are not costs (a
frame takes 0.4-0.8 s and the game clock is held to 7.5 frames a second): draw calls, objects,
primitives and nodes are the measures; CPU is measured headless or by timing the scripts
themselves. Tools: `tools/town_showcase.gd --wow-town-profile`, `tools/look_shot.gd` (Riyadh's six
fixed views), new `tools/draw_cost.gd` (each kind of thing in the view hidden in turn: what it
costs), `tools/cost_probe.gd` (a hosted match, 10 s averaged; the server's tick by parts).

### Before and after (the same runs, the same tools)

| Scene | Measure | Before | After |
|---|---|---|---|
| Town square ("all") | draw calls / objects / primitives / nodes | 343 / 917 / 834k / 4,163 | 323 / 897 / 837k / 3,894 |
| Riyadh, street view | draw calls / objects / triangles | 558 / 1,137 / 541k | 400 / 979 / 527k |
| Riyadh, back view | same | 256 / 833 / 465k | 234 / 813 / 467k |
| Riyadh, lane | same | 178 / 759 / 253k | 158 / 739 / 256k |
| Riyadh, house wall | same | 449 / 1,031 / 533k | 398 / 980 / 547k |
| Riyadh, shut door | same | 397 / 962 / 546k | 323 / 888 / 540k |
| Riyadh, cover group | same | 565 / 1,146 / 563k | 403 / 984 / 557k |
| Riyadh, nodes | | 4,886 | 4,547 |
| Team match, Riyadh 8 v 8 bots, hosted (2 runs before, 3 after; the view is wherever the match puts the player) | draw calls | 876, 964 | 605, 482, 641 |
| | objects | 1,580, 1,668 | 1,258, 1,145, 1,310 |
| | nodes | 8,286, 8,296 | 6,922, 6,916, 6,916 |
| | scripts, ms a game frame (7.5 a s): Range / NetPlayers | 1.18, 1.04 / 3.29, 2.59 | 0.30, 0.32, 0.28 / 2.41, 2.42, 2.30 |
| Footstep, `RangeFx.step` (headless, 400 steps) | per step | 407 us | 4.3 us |
| Soldier, `SoldierModel.animate` (headless, 8 x 200 x 3, two runs) | per call | 21.8-29.2 us | 16.8-18.0 us |
| Dedicated server, Riyadh TDM, 16 bots | physics step / the range's tick | 3.84 / 1.30 ms | 3.64 / 1.14 ms (no server change: noise) |
| Dedicated server, Baghdad operation, 100 | physics step / the range's tick | 9.76 / 4.82 ms | 7.94 / 4.17 ms (no server change: noise) |

The match's triangles follow the view (1,157k and 1,512k before, 1,332k, 722k and 1,280k after) and are not
compared; the fixed views' are within 3 % (townspeople and smoke move).

### What cost most (Riyadh street view, draw_cost, before)

| Kind | Draw calls |
|---|---|
| The district's buildings and ground (CityMap meshes) | 191 |
| Parked cars past 45 m (7 surfaces a car cell) | 98 |
| Technicals' gun mounts (about 20 shapes each) | 30-36 |
| The first-person carbine (30 pieces) | 30 |
| Palms / lamps / vehicles' bodies | 14 / 12 / 16 |

In a match each soldier added about 30 draw calls of carbine pieces (in the hands and on the back)
on top of NIMR's 10 surfaces, the backpack's 2 and the knee pads' 4.

### Fixed (one commit each)

1. The carbine joined into one mesh a material (`Viewmodel.build_rifle`): 30 -> 7 draw calls a
   third-person or ground carbine, 30 -> 12 in first person, 79 -> 10 nodes; levels of detail kept
   exactly.
2. The technicals' gun mount one mesh a material: two technicals 206 -> 77 draw calls (shadows on).
3. The far parked cars one surface each (`CarModel.one_surface`, `parked_car.gdshader`): 98 -> 14
   draw calls in the street view.
4. Footsteps played from WAVs decoded once: `AudioStreamPlayer3D.play()` of an Ogg sets up its
   decoder each time (0.44 ms); `RangeFx.step` 407 -> 4.3 us, Range's frame 1.1 -> 0.3 ms.
5. The soldier's aim pivot set twice a frame instead of about 15 times (bit-identical result).
6. No new arrays or formatted paths each frame in the soldier's tactical clips (bit-identical):
   with 5, animate() 21.8-29.2 -> 16.8-18.0 us a call.

### Side effects

- Video memory in the match 514 -> 519 MB: the joined carbine's levels of detail are all its pieces'
  levels together (about 0.3 -> 2.7 MB of LOD indices, worked out from the import's levels) and the
  joined meshes stand beside the imported ones (kept for building). Static memory 190 -> 188 MB.
- The footsteps as WAVs: about 1.4 MB of RAM, and 59 ms once when RangeFx is made.
- A joined carbine picks its level of detail from its nearest point: the same or a finer level than
  each piece did, never a coarser one.

### Still slow (next)

- **The district's flat ground** (streets, pavements, lines: 170 meshes, each its own visibility
  range): 104 of the street view's ~400 draw calls; joining them per cell would need the ranges and
  the order of overlapping pieces kept.
- **The facades**: openings (with and without shadow), lit windows and walls per chunk: 111 draw calls
  in the street view; four shaders, so not joined without a shader change.
- **Soldiers' animation in the engine**: 8 soldiers' AnimationTrees, skeletons and IK took about 1.8
  ms a frame headless (0.2 ms a soldier) against 0.02-0.03 ms of script each; far or unseen
  soldiers could be stepped less often (a look change to be agreed).
- **A dedicated server's frame rate**: headless it runs `_process` at 145 frames a second (Godot's
  low-processor sleep) for a 60 Hz tick (0.53 ms each); capping it at 60 would save about 45 ms of CPU a second but
  changes when inputs are read (needs the net suite and a latency check).
- **The 100-player server**: the physics step is about twice the range's own tick (7.9-9.8 against
  4.2-4.8 ms); the rest is the engine's (100 bodies against the city), not yet split.
- Not measured: any phone (the cloud has none); the GPU side of every number above.
