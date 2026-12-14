# Performance report — baseline from existing records (2026-12-14)

**No measurement was taken for this report** (Godot was not run; another test run is using the
machine). Every number below is quoted from an existing doc, log or commit, with its source and
conditions. Numbers from different builds, maps, tiers and phone temperatures are not comparable with
each other; they show order of magnitude and history, not a current baseline.

Cloud measurements use software rendering (llvmpipe / lavapipe under xvfb): their FPS and frame times
are **not** performance figures (`docs/PERFORMANCE_AUDIT.md` Stage 1; `reports/gulf_modern-part12.md`
"a flat ~133 ms a frame at any load"). Only draw calls, primitives, objects, nodes and CPU timings from
there are usable.

## 1. Owner's phone (TECNO KJ6 / Spark 20 Pro, MediaTek mt6789, Mali GPU, 2460x1080)

| Date | Scene | Settings | Result | Source |
|---|---|---|---|---|
| 2026-10-25 | Life mode and Riyadh | 3D at full 2460 px | 25 fps | `docs/PROGRESS.md` ~line 2488 |
| 2026-10-25 | Riyadh | 3D at ~1280 px (`Quality.screen_factor`), auto had gone to Low | 30-36 fps | same |
| 2026-10-27/29 | Riyadh team match 4v4 bots | Ultra (3) / Medium (1) | 13.8 fps / 22-24 fps | `docs/HANDOFF_GRAPHICS.md` lines 154-157 |
| 2026-10-29 | same | Mobile (Vulkan) renderer vs Compatibility | 13.6 vs 13.8 fps (no gain) | `docs/HANDOFF_GRAPHICS.md` line 38 |
| 2026-10-29 | Riyadh team match, High, parts switched off in turn | 85% battery, 24-34 °C | 16.0 fps baseline (13.4-16.0 as it warms, ±1.5) | `docs/PROGRESS.md` ~line 3401 |
| 2026-11-01 | Riyadh 10v10 | — | 14-17 fps; 1,000-1,300 draw calls; 1.8-2.8 M primitives a frame | `docs/HANDOFF_GRAPHICS.md` line 286 |
| (Nov) | Riyadh team match, Medium (entry names "the owner's Infinix") | 29-30 °C | 4v4 23.8 fps; 10v10 15.1 fps | `docs/PROGRESS.md` ~line 5033 |
| (Nov) | measuring APK, 10v10, rounds back to back | thermal | 16 → 8 fps as the phone heated (frame 36 → 67 ms) | `docs/PROGRESS.md` ~lines 7685-7689 |
| 2026-11-08 | Dubai operation 4v4, air / ground | Ultra / Medium / Low | 27/14, 23/25, 38/24 fps; a 1.8 s freeze on the ground each run; loading 24-25 s | `docs/PROGRESS.md` ~line 9444 |
| 2026-11-08 | Joined a 100-player server (Baghdad) | — | phone held 2.2 GB PSS, 4-6 fps on a grey screen after the drop | same |
| 2026-11 | Abu Dhabi operation 4v4 | graphics 3, render 0.85, no shadows | 12-16 fps, 67 ms frames; loading 36 s | `docs/LAUNCH.md` |
| 2026-11-16 | Riyadh team match hosted on the phone | — | 18.0/18.7 → 24.3/23.1 fps after far-soldier pose throttling; NIMR off entirely: 26.4 | `docs/PROGRESS.md` ~line 10318 |
| 2026-11-16 | same, frame split at 25 fps / 39.8 ms | — | scripts ~5.5 ms (players' drawing 3.2 for 8 in sight); **server ticks on the phone ~6.8 ms/frame**; CPU drawing 9.7 ms; ~18 ms unattributed (skeletons + GPU) | `docs/PROGRESS.md` ~lines 10330-10337 |
| (various) | Tier 3 vs Medium | — | ~10 fps vs ~24 fps | `docs/DECISIONS.md` line 316 |
| 2026-12-13/14 | Dubai and most cities (owner's report) | — | stutter; graphics rated 2/10. **No numbers recorded** | owner, relayed |

No phone FPS, frame-time or memory figure exists for any build after 2026-12-11 (v12-v14).

## 2. Desktop (owner's 2015 MacBook Pro, i7-4870HQ, Radeon R9 M370X, Compatibility renderer)

| Scene | Result | Source |
|---|---|---|
| Town square (after Oct 22 work) | 48-60 fps (noisy), render CPU 11-12.8 ms, 154 draw calls | `docs/PERFORMANCE_AUDIT.md` |
| Town street | 76-88 fps, 3 ms, 98-102 draw calls | same |
| Range, 5 bots | 75.8 fps, 165 draw calls | same |
| Town fight, 3 bots, 14 townspeople | static mem 67 MB, video mem 336 MB (textures 276 MB), 119 draw calls, 432k primitives | same, baseline run |
| Cairo team match | Low ~57 fps, Medium ~41 fps (other programs running) | comment in `scenes/range/auto_quality.gd` |
| Riyadh main street, Ultra | 28 fps (owner's figure); each part switched off in turn: sun shadows 29 → 51 fps, view distance → 43 fps, the rest 1-3 fps each | `docs/HANDOFF_GRAPHICS.md` lines 150-152 |
| 100-player client, Baghdad, `FarCrowd` | 32 fps; with the 99 others hidden 33 fps / 344 draw calls | `docs/LAUNCH.md` |

## 3. Cloud CPU/draw-call measurements (software rendering; FPS not valid)

| Item | Before → after | Source |
|---|---|---|
| Riyadh street view draw calls / objects / triangles | 558/1,137/541k → 400/979/527k | `docs/PERFORMANCE_AUDIT.md` Stage 1 (2026-12-04) |
| Team match Riyadh 8v8 hosted, draw calls | 876-964 → 482-641 | same |
| Range/NetPlayers script ms per game frame | 1.18/3.29 → ~0.30/~2.4 | same |
| Footstep cost (`RangeFx.step`) | 407 µs → 4.3 µs | same |
| Dedicated server, Baghdad op, 100 players | physics step 7.94-9.76 ms, range tick 4.17-4.82 ms | same |
| Dedicated server, process frame cap | Riyadh TDM 16 bots: 145 → 60 process fps, CPU ~116 → ~105 ms/s | `docs/PROGRESS.md` (server frame cap entry) |
| 60 bodies, Riyadh battle, posing/animation | 11-13 ms → 3.7-6.2 ms a frame | commit `30de25ed` (2026-12-13) |
| 20 soldiers 4-194 m, clips + bone copy | 0.60 → 0.47 ms a frame | `docs/PROGRESS.md` 2026-12-12 night |
| Abu Dhabi low tier, primitives per view | e.g. street_0 508k → 415k; glass_near 376k → 282k | `reports/gulf_modern-part12.md` |
| Abu Dhabi window geometry | 10.5 M triangles at full detail in 638 chunk meshes; coarsest LODs 466k | same |

## 4. Network and server (from docs)

| Item | Value | Source |
|---|---|---|
| Snapshot size per client at 8 players | 5.7 KB → 1.1 KB | `docs/LAUNCH.md` |
| 100-player match, per client | 13 KB/s down, 5.6 KB/s up (~22 MB per 20 min) | same |
| Server tick, 48 players mid-fight (2015 Mac) | ~55 ms → ~13 ms | same |
| 100 players on one process | ~20 ms of each 16.7 ms tick (2015 Mac) | `docs/SERVER.md` |
| Server process memory | 176-213 MB (Linux container) | same |
| Server map build | Cairo 30.8 → 7.7 s; Amman 31.4 → 4.7 s; Damascus 5.0 → 2.7 s | `docs/LAUNCH.md` |
| Voice | 8 KB/s per speaker (G.711, 8 kHz) | `core/net/voice_codec.gd` header |

## 5. Package sizes

APK 404 MB (`docs/ANDROID.md`); AAB 504 MB debug, base 28 MB + 475 MB asset pack (`docs/BUILD_STORES.md`,
2026-11-07); iOS pck 566 MB (same); Linux server pack 78 MB (`docs/SERVER.md`, 2026-12-12).

## 6. Known bottlenecks named in the records
1. **Skinned soldiers** (NIMR via `RigCopy`, AnimationTree, IK): the largest single cost on the phone
   (18 → 26.4 fps with NIMR off, Nov 16); partly addressed by throttling.
2. **Draw calls and primitives of the districts**: flat ground pieces (104 of ~400 draw calls in
   Riyadh street view), facades in four shaders (111), shop shutters, windows (10.5 M tris in Abu Dhabi);
   one LOD per 100 m chunk.
3. **Sun shadows and view distance** (desktop Ultra: 28 → 51 fps with shadows off).
4. **The phone hosting the server** in bot matches (~6.8 ms/frame at 8 players; battles allow 60 bodies
   on a device, `OP_DEVICE_BODIES`).
5. **Thermal throttling** on the phone (16 → 8 fps over successive rounds).
6. **Memory**: 2.2 GB PSS in a 100-player match; textures partly compressed since (LAUNCH.md, Dec 11 entry).
7. **First-sight shader compiles** (fixed by warming under the loading screen, Oct 30; current status on
   new cities NOT VERIFIED) and townspeople judder (15.8% irregular steps, Nov 16).
8. Software/hardware: Mali GPU on Compatibility; Mobile renderer gave no gain.

## 7. Still to be measured (nothing current exists)
- Phone (owner's device), current build v14+: FPS, frame time (avg + 1% low), memory (PSS), loading
  time, per map (Dubai first: owner's stutter) and per tier; thermal curve over 20 minutes.
- Stutter: hitch log (`tools/hitch_log.gd`, `--wow-hitch`) on the phone in Dubai: what is new before each
  long frame (shader compile, streaming, GC, facades finishing).
- GPU time on the phone (Mali tooling or Godot's GPU timers), CPU/GPU split.
- Desktop Forward+ on a real GPU (Windows): FPS per tier, VRAM.
- Draw calls/objects/primitives per city at a fixed view set (all 16 cities, all tiers).
- Physics time with 60 bodies on a device; network traffic on mobile data; battery drain per match.
- iOS: everything (no device run yet).
- A built-in monitor exists to help: `hud_perf.gd` (FPS, frame time, slowest frame, draw calls; off by
  default), `core/frame_cost.gd`, `tools/hitch_log.gd`, `tools/cost_probe.gd`, `tools/draw_cost.gd`.
