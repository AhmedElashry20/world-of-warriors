# Implementation status

Master checklist (owner's governance rules, 2026-12-14). Statuses: NOT STARTED / IN PROGRESS /
IMPLEMENTED / TESTING / VERIFIED / BLOCKED / AWAITING OWNER APPROVAL. VERIFIED means seen working
on the owner's phone or a real device; cloud-only results stay TESTING and are marked NOT VERIFIED.
District and specialist agents add their own sections below the master list.

## Release gate (v21 APK)

No APK is built until every row here is at least TESTING with real evidence (owner, 2026-12-14 05:42).

| # | Item | Owner | Status | Evidence / note |
|---|---|---|---|---|
| 1 | Plane intro: seated in the hold away from the city, rear doors open on screen, run down the ramp and jump near the city | lead | TESTING (NOT VERIFIED on phone) | e58251d1; op tests 70/0; renders `world-of-warriors-renders/plane-hold-2026-12-14/` |
| 2 | Death box with a loot button on every killed player | lead | TESTING (NOT VERIFIED on phone) | e58251d1: crates kept (not pruned at 20, no expiry), placed on the ground under an airborne victim; op tests |
| 3 | Loading screens: full pictures, thin bar, no loading text | UI | IMPLEMENTED (not merged when written) | feature/ui |
| 4 | Cut-out logo, Arabic and English, on start | UI | IMPLEMENTED (not merged when written) | feature/ui |
| 5 | Outfits in each city's camo + wardrobe (tactical / civilian, helmet, armour) | soldiers | IN PROGRESS | feature/soldiers |
| 6 | "Coming soon" modes built, with stories (war mode: two armies, district by district, chapters) | lead + districts | NOT STARTED | |
| 7 | Lobby rebuilt: lit stage, idle poses, slow camera, squad, wardrobe outfit, ambient effects | UI + soldiers | IN PROGRESS | feature/ui phase 1 |
| 8 | Professional polish: no placeholders or debug overlays, consistent fonts and icons, smooth transitions | all | IN PROGRESS | keyboard-help overlay still shows on touch in renders |
| 9 | Third person by default, first person toggle, ADS stays first person, choice saved | lead | TESTING (NOT VERIFIED on phone) | e58251d1; `Settings.third_person` |
| 10 | Ground graphics and stutter | districts + lead | IN PROGRESS | district reports in `world-of-warriors-docs/reports/` |
| 11 | In-game credits screen (CC BY attribution) | UI | NOT STARTED | KNOWN_ISSUES B5 |
| 12 | Phone FPS measured on the owner's phone | owner | BLOCKED | needs a number from his phone; cloud numbers only so far |

## AAA brief phases (owner, 2026-12-14 05:47)

| Phase | Status | Note |
|---|---|---|
| 1 Audit | IMPLEMENTED | PROJECT_AUDIT.md, ARCHITECTURE.md, GRAPHICS_PIPELINE.md, PLATFORM_COMPATIBILITY.md, PERFORMANCE_REPORT.md, GAMEPLAY_SYSTEMS.md, KNOWN_ISSUES.md written from code, not from a running phone build |
| 2 Graphics profiles LOW/MEDIUM/HIGH/ULTRA | IN PROGRESS | tiers exist; no hardware detection yet (every device starts MEDIUM) |
| 3 Environment / districts | IN PROGRESS | 8 district agents, LOD and cover work |
| 4 Characters and outfits | IN PROGRESS | soldiers agent |
| 5 Weapons and sound | IN PROGRESS | weapons agent; 100 catalog weapons on 10 models |
| 6 Movement and camera | TESTING | third person default |
| 7 AI bots | IN PROGRESS | match the player's strength (owner rule); navmesh proposal in INTEGRATION_REPORT.md |
| 8 UI / lobby | IN PROGRESS | UI agent |
| 9 Performance | IN PROGRESS | cloud numbers only; PERFORMANCE_REPORT.md |
| 10 Platforms | BLOCKED (iOS) | iOS needs a Mac, Xcode and an Apple account; Windows/macOS presets not added yet |
| 11 Networking | AWAITING OWNER APPROVAL | server hookup parked by the owner; any replacement needs his approval |
| 12 Security / fairness | AWAITING OWNER APPROVAL | client-declared touch aim help (KNOWN_ISSUES C1) changes gameplay: proposal pending |
| 13 Licences and credits | IN PROGRESS | B1/B2 fixed 2026-12-14; B5 credits screen open |
| 14 Tests | IN PROGRESS | unit 710/0, op 70/0 on cloud (TEST_REPORT.md) |
| 15 Release | NOT STARTED | gated by the table above |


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
- **Street views now (draw calls / primitives):**
  - Damascus: max 287 (bein_assourain) / 814k.
  - Amman: max 278 (faisal) / 1.02M.
  - Beirut: max 307 (banques) / 1.2M (emir_bechir).
  - All are under the 380 draw-call target.
- **Frame time:** frames are flat on the cloud software renderer, about 133 ms in Beirut, GPU-bound, with no spikes. The damascene script cost per frame is about 0 ms.


## Gulf district: Bur Dubai (Al Fahidi) and Deira (branch district/gulf)

- Map: OSM footprints and streets (ODbL, credited), with the creek, abras and their wakes, dhows at the wharves, the Gold Souk roof and gateways, wind towers, coral and lime walls, and sikkas paved between the houses (about 70k m² in each city).
- Mosques and churches are closed in both cities.
- Performance, Dec 13:
  - Roller shutters are drawn in 128 m squares out to 150 m. Before, the whole district's shutters were drawn at once: 540k tris a frame in Deira, 240k in Bur Dubai. Now a street view gets about +2k tris and +6 to 8 draw calls.
  - Every map material is warmed under the loading screen (Dubai: 115 looks).
  - A hitch walk in Dubai on gl_compatibility showed no spikes over 2× the median and no new nodes after loading. Draw calls: median 178, p95 259.
- Street views (LOOK): Dubai 342/358 draw calls, Deira 289/386, about 0.8 to 1.2M tris on the high preset.
- See-through shops: the shop glass draws a stocked shop (openings.gdshader `shop_goods`, set for gulf) at inside_light 0.32. Before, it showed empty white rooms.
- Tests: unit tests, plus `WOW_CITY=dubai` and `WOW_CITY=deira` city tests, all pass.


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

## Soldiers: outfits, wardrobe, lobby idle — branch feature/soldiers

Status as of 2026-12-14. Renders from the running game, gl_compatibility (opengl3), 1280x720, cloud software GL: load measured (draw calls, primitives), no phone frame times.

| Item | Status | Evidence |
|---|---|---|
| City camo by default (desert: Riyadh, Olaya, Jeddah, Al-Hamra, Dubai, Deira, Abu Dhabi, Khartoum, Tripoli, Baghdad; urban: Cairo, Downtown, Beirut, Damascus, Amman, Algiers) | TESTING (NOT VERIFIED on phone) | 2cafd64a; `Outfits.CITY_CAMO`, `Outfits.worn`; test_city_camo_and_whole_outfits |
| Wardrobe: whole sets (military, tactical, urban ops, jacket + jeans, street, shemagh) + a face slot (red / white shemagh, woven pattern) | TESTING (NOT VERIFIED on phone) | 2cafd64a; `main_menu._fill_sets`; test_shemagh_woven; render `world-of-warriors-renders/soldiers/outfits_city_tactical_civilian.jpg` |
| Helmet and vest on top when looted | TESTING | existing `NimrModel.set_kit` (helmet 0 shows the face mask, vest 0 the shirt) |
| Bots in matching variety (40% city military, the rest a random set) | TESTING | `Outfits.for_seed` |
| Lobby soldier alive: upright easy stance, rifle across the body; 30 s idle (weight shift, glances, rifle check, rifle on the back with arms folded, talking) | TESTING (NOT VERIFIED on phone) | 13e61a92, 47a81a84; `SoldierModel.lobby_idle(t, variant)`; tests/unit/test_lobby_idle.gd; renders `soldiers/lobby_idle.jpg`, `soldiers/lobby_squad.jpg` |
| Squad of four side by side, each out of step | TESTING | `lobby_idle` variant 0..3 (phases 0 / 11 / 4.5 / 19 s, own sway, own manner) |
| Squad boarding the plane: walk up the ramp with the rifle carried, 1–4 soldiers dressed in the player's and the mates' outfits | IMPLEMENTED (lead's plane scene to call it) | 6fb4a5d0; `SoldierModel.board_walk(speed, slope)`, `SoldierModel.dress_squad(squad, own, mates)`; tools/board_shot.gd; render `soldiers/board_ramp_12deg.jpg` |
| Fewer draws per soldier: eyes/lenses and knee pads cast no shadow | TESTING | board scene 610 → 551 frame draw calls; report `reports/soldiers-part18-draws-boots.md` |
| Issued boots coyote-brown and matt (were pale grey, read as trainers) | TESTING (NOT VERIFIED on phone) | `NimrModel.BOOT_TONE`; render `soldiers/boots_before_after.png` |
| Lobby: rifle slung across the body, muzzle down-left (was held out level at the side) | TESTING (NOT VERIFIED on phone) | `SoldierModel.slung`, `lobby_slung`; test_lobby_idle; render `soldiers/lobby_slung_before_after.jpg` |
| Team 0 uniform a readable sand camo in the lobby (was washed out, near white) | TESTING (NOT VERIFIED on phone) | `NimrModel.TEAM_TINT`, `TEAM_CAMO_TONE`; render `soldiers/team0_before_after.png`; report `reports/soldiers-part20-team0-prone-kneel.md` |
| Prone still: legs a little apart and turned out (were together and straight) | TESTING (NOT VERIFIED on phone) | `ProneCrawl.rest`; render `soldiers/prone_rest_before_after.png` |
| Crouched still: on one knee, back knee on the ground (the clip's squat held it 0.38 m up); hips and head unchanged | TESTING (NOT VERIFIED on phone) | `SoldierModel._crouch_kneel`, `kneel_targets`; test_crouch_kneel; render `soldiers/crouch_kneel_before_after.png` |
| Backpack canvas toned coyote (read as a white bag in the lobby sun) | TESTING (NOT VERIFIED on phone) | `Gear.GEAR_TONE`; render `soldiers/backpack_tone_before_after.png`; report `reports/soldiers-part21-closeup.md` |

Numbers: soldier close-up in Riyadh 241-257 draw calls (249 before the outfits); lobby stage with one soldier 297 draw calls, 335,519 primitives. Outfit wire format is now 5 ints (was 4).
