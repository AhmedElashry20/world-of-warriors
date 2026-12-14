# Implementation status

Each area appends its own section; nothing here is rewritten by another area.

## Gulf modern districts (Abu Dhabi, Riyadh Al-Olaya, Jeddah Al-Hamra) — branch district/gulf_modern

Status as of 2026-12-14, measured with `tools/spot_shots.gd` at the low tier (`--wow-gfx=0`, gl_compatibility, 1280x720).

Done and tested:
- Maps grown from OSM (ODbL, © OpenStreetMap contributors) and Microsoft footprints, 2.2 x 2.2 km each; mosques closed to fighting; no brand names.
- Landmarks drawn by hand to real sizes, nameless: Abu Dhabi's corniche tower (324 m, stepped slanted crown), the Cultural Foundation, Al-Olaya's 302 m tower with its open top (`styles/gulf_landmarks.gd`).
- Glass towers (look "glass", 6+ storeys: 157 in Abu Dhabi, 20 Olaya, 5 Hamra) drawn as a shader curtain wall, no window geometry (`styles/gulf_glass.gdshader`): mullions, spandrels, sky and ground reflection by view angle, sun glint, lit rooms at night, far mean colour for the proxies. Views with them: about 22-25% fewer primitives.
- Low tier only: windows from `CityMap.PLAIN_FROM` (15 m) up are a flat surround and sill (10 triangles instead of about 30; `_plain_high`, `_window_frame_flat`). Medium and up unchanged. Abu Dhabi street views 14-25% fewer primitives (street_0 508k -> 415k, street_2 638k -> 524k); Olaya and Al-Hamra 0-9% (fewer tall blocks near the streets). Draw calls unchanged (±15 noise from facade loading).
- Tests: `tests/unit/test_gulf_modern_style.gd` (grown maps, corniche, plaza, landmarks, glass curtain towers, plain high windows).

Not done yet:
- Frame times on a real phone: this cloud box renders in software GL at a flat ~133 ms a frame, so only the load (primitives, draw calls) is measured here.
- PBR concrete / metal / asphalt materials with normal maps for the non-glass looks; cover and sightline review of the landing spots.
