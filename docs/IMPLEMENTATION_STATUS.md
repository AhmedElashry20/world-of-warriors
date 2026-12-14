# Implementation status

## Damascene district: Damascus, Beirut, Amman (district/damascene-5)

State on Dec 14. Numbers are from tools/spot_shots.gd at Medium, gl_compatibility, 1280x720, cloud software renderer.

- **Built from OSM (ODbL):** the three old towns and their landmarks.
  - Damascus: the covered souqs (Hamidiyya, Midhat Pasha), shops with their shutters, the Roman and Ayyubid gates, and ablaq stone courses.
  - Beirut: tiled roofs, the Egg, and street-level shop signs.
  - Amman: sandstone blocks and street-level shops.
- **Shared Levant dressing:**
  - Lanes with cables, plus lanterns in Damascus.
  - AC units and roof slabs.
  - Cars parked along the 7–12 m streets. They are also cover.
  - Churches are closed like the mosques (`DamasceneStyle.close_worship`).
- **Looks (Dec 13):**
  - Walls have fewer bare patches and less colour in shade.
  - Stone has deeper relief (`ao_strength` 0.75) and darker rain streaks under sills and roof edges (`_aged`).
- **Draw cost (Dec 13–14):**
  - Facade openings are drawn to 200 m from street level, the same as Gulf and Najdi. This cut 20–58 draw calls per street view.
  - Souq shop cells and landmark meshes now have mesh LODs (`DamasceneStyle._with_lods`, Godot's simplifier). Primitives per street view, before → after:
    - Damascus: hamidiyya 843k → 803k, asronieh 687k → 634k, roofs 886k → 802k.
    - Amman: hashem_khair 895k → 847k.
  - The Damascus build takes about 0.5 s longer, under the loading screen.
- **Cover along the streets (Dec 14):** a fruit stand (Damascus and Amman souqs and lanes) or a pair of concrete road barriers (other streets, and Beirut's downtown lanes) wherever a street ran more than 24 m with nothing solid near (`DamasceneStyle.street_cover`). Solid on the server too, and the same pieces in the same places on every machine.
  - Longest open run: Damascus 128 → 28 m, Amman 112 → 28 m, Beirut 200 → 28 m (`tools/maps/levant_cover_audit.gd`, test `test_levant_cover`).
  - Pieces: Damascus 92 stands and 9 barrier pairs, Amman 8 stands and 74 pairs, Beirut 168 pairs.
  - Cost: 0 to +21 draw calls per street view, primitives within about 2%.
- **Street views now (draw calls / primitives):**
  - Damascus: max 287 (bein_assourain) / 814k.
  - Amman: max 278 (faisal) / 1.02M; hashem_khair 266.
  - Beirut: max 314 (banques) / 1.21M (emir_bechir).
  - All are under the 380 draw-call target.
- **Frame time:** frames are flat on the cloud software renderer, about 133 ms in Beirut, GPU-bound, with no spikes. The damascene script cost per frame is about 0 ms.

### Damascene checklist (Dec 14)

| Item | Status |
|---|---|
| Old towns built from OSM: Damascus, Amman, Beirut, with their landmarks | IMPLEMENTED, TESTING |
| Mosques and churches closed to fighting | VERIFIED (city tests) |
| Covered souqs: vaults, shops, shutters, signs | IMPLEMENTED, TESTING |
| Lane cables and lanterns, AC units, roof slabs | IMPLEMENTED, TESTING |
| Cars along the 7–12 m streets | IMPLEMENTED, TESTING |
| Aged walls and stone | IMPLEMENTED, TESTING |
| Far facade openings end at 200 m from street level | IMPLEMENTED, TESTING |
| Mesh LODs for souq shops and landmarks | IMPLEMENTED, TESTING |
| Cover along open streets (longest run 28 m) | IMPLEMENTED, TESTING |
| Souq vaults with a visibility range or HLOD | NOT STARTED |
| Overexposed ground in full sun | BLOCKED (city_map ground and exposure: the lead's files) |
| Look and FPS on a phone | NOT VERIFIED (no APK until the checklist is done) |

#### Damascene checklist update (Dec 14, parts 3 and 4 of phase 3)

| Item | Status |
|---|---|
| Facade openings (windows, doors, shutters, mashrabiyas) end at 120 m from street level (`DamasceneStyle.facade_reach`), was 200 m | IMPLEMENTED, TESTING |
| Souq vaults split into cells (60 m and 120 m) | Tried and rejected: primitives -1 to -6%, draw calls +6 to +60 (report damascene-phase3-part3) |

- Facade reach 120 m, street views (draw calls / primitives), 200 m → 120 m:
  - Damascus: hamidiyya 231/810k → 220/682k; asronieh 148/635k → 130/449k; via_recta 168/651k → 153/535k.
  - Beirut: capucins 303/807k → 289/622k; banques 314/837k → 302/710k; emir_bechir 282/1225k → 268/1131k; foch unchanged (1.2M).
  - Amman: faisal 278/1019k → 267/898k; king_ghazi 217/948k → 202/774k; roofs 242/843k → 232/647k.
  - From the plane: within 2%. Street-view maximum now 302 draw calls (Beirut banques).
| Facade openings cast shadows only near: a shadows-only copy of each facade chunk to 90 m (`DamasceneStyle.near_facade_shadows`) | IMPLEMENTED, TESTING |

- Near-only facade shadows, street views (draw calls / primitives), before → after:
  - Beirut: foch 272/1190k → 274/868k; capucins 305/643k → 283/496k; banques 315/729k → 301/649k; emir_bechir 266/1112k → 265/1044k.
  - Damascus: via_recta 153/535k → 151/484k; roofs 223/739k → 224/653k; hamidiyya 220/682k → 219/641k.
  - Turning the openings' shadows off entirely saved 27-38% but lost the balconies' shadows on sunlit walls: rejected.
| Cover on open ground (squares, lots, wide crossings): a pair of concrete barriers wherever nothing solid stood within 10 m (`DamasceneStyle._open_ground_cover`) | IMPLEMENTED, TESTING |

- Open ground with nothing solid within 10 m (`tools/maps/levant_open_ground_audit.gd`, test `test_levant_open_ground`):
  - Damascus 23,344 → 2,336 m2, largest patch 1,568 → 112 m2.
  - Amman 67,408 → 6,240 m2, largest 40,976 → 304 m2.
  - Beirut 86,800 → 14,736 m2, largest 14,880 → 736 m2.
- About 590 barrier pairs in Amman and 630 in Beirut, drawn with the street cover's barriers: -19 to +17 draw calls a view, street-view maximum 302. Mixed groups (sandbags, crates, barrels) cost up to +45 draw calls and were not used.
- Facade shadow reach 60 m and 75 m were measured (emir_bechir 1.04M → 0.70M and 0.89M) and rejected: a building just across a chunk corner loses its shadows. 90 m stays.

### Levant ground tint (district/damascene-5, 2026-12-14)
- Status: IMPLEMENTED (tests below). DamasceneStyle.materials returns ground_tint Color(0.74,0.69,0.61) and ground_sand 0.2 for damascus, amman, beirut.
- Bottom-of-frame ground luminance: Amman open_lot 208→186, cover_plaza 205→202; Beirut cover_parlement 175→162, open_downtown 209→186. Draw calls and primitives unchanged.
- Report: world-of-warriors-docs/reports/damascene-phase3-part7.md

### Levant facades in 50 m squares (district/damascene-5, 2026-12-14)
- Status: IMPLEMENTED, tests run_tests 714/0, city tests 549/0. DamasceneStyle.FACADE_CHUNK 50 m (city CHUNK 100 m) via a one-line hook at city_map key_w.
- Street views, primitives before→after: Beirut emir_bechir 1044k→712k, foch 876k→743k, banques 644k→573k, capucins 470k→459k; Damascus midhat 680k→508k, hamidiyya 642k→557k; Amman king_ghazi 781k→662k, souq 669k→595k. Draw calls -7 to +29 (max 319). Shots identical.
- Rejected: balcony iron out of the shadow copies (-12%, needs a second vertex buffer per chunk; reading the mesh back cost 1.4 s), single-sided balcony bars (-6%), 60 m and 70 m squares.
- Report: world-of-warriors-docs/reports/damascene-phase3-part8.md

### Amman limestone walls (district/damascene-5, 2026-12-14)
- Status: IMPLEMENTED, run_tests 714/0. Amman's walls and monuments in dressed limestone ashlar (assets/textures/damascene_amman_ashlar, ambientCG Bricks008, CC0), tinted cream (DamasceneStyle.AMMAN_TINT). Same draw calls and primitives (king_ghazi 225/662k, faisal 282/656k).
- Rejected: rough "tubzeh" stone (ambientCG Bricks084): its outlines read as crazy paving up close.
- Report: world-of-warriors-docs/reports/damascene-phase3-part9.md
