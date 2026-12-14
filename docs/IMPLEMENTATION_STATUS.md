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
