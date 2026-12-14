# Riyadh district: phase 3 (environment and distance)

Sections for docs/IMPLEMENTATION_STATUS.md and docs/KNOWN_ISSUES.md (those files were not on main
when this was written; the lead appends or links these).

## Implementation status (Dec 14)

| Item | Status | Where |
|---|---|---|
| Roof dressing (far tanks, stair heads, roof AC units) in 200 m meshes drawn to 400 m; roof coats stay in 400 m meshes to the horizon | TESTING | scenes/maps/styles/riyadh_city.gd `_roof_tops` |
| Riyadh cover groups in the open squares: fallen mud-wall stub (old heart round Al-Masmak), half-built cement-block wall with its stacked blocks, gravel heap; city_map's groups one time in two outside the old heart | TESTING | riyadh_city.gd `cover_group`, `cover_mesh`; hooks in city_map.gd `_square_cover` and the cover instancing loop |
| Vacant-lot tyre tracks lighter and sanded (read as dark painted stripes) | TESTING | riyadh_city.gd `_lots` |
| Near roof props with regenerated LODs, near-only ranges (Dec 13) | IMPLEMENTED, merged | riyadh_city.gd `_lodded`, TANKS/DISHES/ACS_FAR |
| Real buildings outside the old heart painted (cream/white/stone) and weathered (Dec 13) | IMPLEMENTED, merged | riyadh_city.gd `_modern_walls`, `look` |

Measured at 640x360, low tier, gl_compatibility (llvmpipe in the cloud, not a phone), primitives
and draw calls from Godot's monitors, ms averaged over 30 frames with vsync off.
Before: main at 6084f26. After: this change.

| Spot | Prims before | Prims after | Draws before | Draws after | ms before | ms after |
|---|---|---|---|---|---|---|
| batha_s | 634,439 | 582,207 | 350 | 363 | 271.0 | 220.2 |
| batha_m | 589,683 | 536,763 | 332 | 345 | 231.8 | 205.5 |
| turki_e | 466,028 | 406,634 | 248 | 251 | 168.5 | 151.6 |
| turki_w | 485,615 | 380,184 | 305 | 281 | 176.1 | 157.7 |
| thahira | 469,763 | 396,963 | 242 | 230 | 157.4 | 139.2 |
| soweilem | 499,177 | 442,565 | 247 | 248 | 162.2 | 153.0 |
| drop | 328,137 | 274,797 | 184 | 193 | 173.4 | 152.0 |
| lane_real | 332,366 | 308,378 | 220 | 223 | 182.6 | 153.9 |
| wide_real | 487,519 | 436,873 | 258 | 253 | 192.0 | 154.6 |
| souq_w | 383,868 | 322,598 | 247 | 240 | 154.4 | 131.4 |
| souq_m | 471,670 | 421,024 | 247 | 242 | 158.9 | 136.2 |

Primitives fell 7% to 22% at every spot. The ms figures are software rendering on a shared
machine and move by ±15 ms run to run: NOT VERIFIED on a phone. Draw calls are within noise.

Tests: tests/run_tests.gd and WOW_CITY=riyadh tests/run_city_tests.gd, 0 failed; the mosque
probe: 33 mosques no-combat, no spots or waypoints inside.

## Known issues (Riyadh, Dec 14)

- What is left costs outside the Riyadh files (breakdown at batha_s, primitives in view):
  building facades about 283k (1,146 meshes, no LODs, so the low tier's LOD threshold does
  nothing for them); date_palm_02 about 104k (its 250 m cells hold the camera, so LOD 0); the sky
  proxies about 72k; parked pickups 8.3k triangles each at LOD 0 (56k within 45 m at Al-Batha).
- Cover groups are drawn per 80 m cell to COVER_FAR (70 m on low) measured to the cell's middle:
  a group can vanish 14 m off or show 126 m off, and a player far off can be stopped by cover that
  is not drawn.
- The vacant lots' rubble heaps (211 inside the fighting area, 30-45 cm high) and the lots' block
  walls (none inside it) have no collision: they are built on the client only.
- No shader warm-up for the map's 53 or so material variants: the first sight of each still
  compiles on the phone.
