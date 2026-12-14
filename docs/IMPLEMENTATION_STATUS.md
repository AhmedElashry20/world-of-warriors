# Implementation status

Each area appends its own section; don't rewrite the others'.

## Cairene district: Old Cairo, Downtown Cairo, Khartoum (phase 3, 2026-12-14)

Branch `district/cairene`. Status: **IMPLEMENTED, NOT VERIFIED on a phone** (no phone frame times yet).

What changed:
- Downtown Cairo and Khartoum parked cars: the far shape (about 1,600 triangles a car) now goes at 110 m, as in the modern Gulf cities, not 160 m (`city_map.gd` `_parked_cars`, gated on `CaireneStyle.modern_streets`).
- Street life chunks (goods, bins, taxis, rakshas): drawn to 32 m on low and 42 m on medium, was 40 m and 50 m (`styles/cairene.gd` `LIFE_FAR`). High and ultra unchanged.
- Old Cairo walls: its own wall material in `styles/cairene.gd` `materials()`: fewer, smaller fallen-plaster patches (patch shift 0.16, was 0.025) and the brick under them nearer the dust's colour. Its open lots a little darker and less sanded.
- `tools/spot_shots.gd`: eight views for Old Cairo (plane drop, al-Muizz, Gamaliya, Beit al-Qadi, al-Mashhad al-Husseini, al-Azhar, Port Said, Zuwayla) so it can be measured like the others.

Measured (gl_compatibility, low graphics, 1280x720, `--wow-spot-shots`, primitives and draw calls per view, before → after):

| City | View | Primitives | Draw calls |
|---|---|---|---|
| Khartoum | baladiya | 728k → 707k | 197 → 187 |
| Khartoum | mak_nimr | 658k → 645k | 212 → 204 |
| Khartoum | nugumi | 528k → 502k | 183 → 162 |
| Downtown | champollion | 539k → 520k | 170 → 157 |
| Downtown | kasr_el_nil | 574k → 565k | 191 → 189 |
| Downtown | talaat_harb | 632k → 628k | 144 → 143 |
| Old Cairo | beit_al_qady | 602k → 592k | 132 → 124 |

Most views moved 0–4%; a few went up by a few percent between runs (the same build gives slightly different counts run to run). The big drop this week was the lead's `MapKit.lighten` on main: the same Khartoum views were 0.98–1.2 million primitives before it.

Frame time: this machine renders in software (llvmpipe) and every city, Riyadh too, runs at a flat 133 ms a frame (7.5 fps) at any resolution, so it cannot show a phone's frame time. Numbers from a real phone are still needed.

Tests: `run_tests.gd` 710 tests, 0 failed; `run_city_tests.gd` for Old Cairo 35 checks, 0 failed ; all cities 549 checks, 0 failed.

### Cairene phase 3, part 2 (2026-12-14): Old Cairo lane cover, worn paving, dusty roads

Status: **IMPLEMENTED, NOT VERIFIED on a phone**.

- Old Cairo cover (`styles/cairene.gd` `lane_cover`): 661 groups of the market's own pieces (foul cart with a heap of bags, fruit stand with a trader's table, two staggered tables) in the lanes and squares that open 4.2 m clear on every side. Each stands along the nearest street, at least 2.2 m off its centre line, with room to walk round it. Solid boxes, the same on the server (picked by hashes). Merged into one mesh per 64 m square, drawn to 55/70/100/120 m by graphics level. Build time about +0.9 s (7.1–7.5 s → 8.2 s).
- Old Cairo paved lanes (`CaireneStyle.paving`, one gated hook in `city_map._streets`): worn darker stone with more dark stains (the shader's own, no decal meshes).
- Downtown roads: more oil stains; Khartoum roads: sand blown over the asphalt (`CaireneStyle.road`). Same scan, same draw calls.

Cost, Old Cairo (gl_compatibility, low, 1280x720, before → after): muizz 564k → 591k primitives / 148 → 161 draw calls; mashhad 546k → 557k / 154 → 156; beit_al_qady 593k → 618k / 125 → 130; azhar 533k → 558k / 217 → 220; others unchanged. Khartoum and Downtown moved only within run-to-run noise.
