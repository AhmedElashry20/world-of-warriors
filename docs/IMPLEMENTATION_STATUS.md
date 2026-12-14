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
| 1b | Squad boarding the plane before the loading screen (owner, Dec 14) | lead + UI | TESTING (NOT VERIFIED on phone) | `scenes/range/boarding_scene.gd`, `GameState.go_boarding`, Settings toggle; unit test_boarding_scene; renders `2026-12-14-day/boarding/` |
| 2 | Death box with a loot button on every killed player | lead | TESTING (NOT VERIFIED on phone) | e58251d1: crates kept (not pruned at 20, no expiry), placed on the ground under an airborne victim; op tests |
| 3 | Loading screens: full pictures, thin bar, no loading text | UI | IMPLEMENTED | merged to main 2026-12-14 |
| 4 | Cut-out logo, Arabic and English, on start | UI | IMPLEMENTED | merged to main 2026-12-14 |
| 5 | Outfits in each city's camo + wardrobe (tactical / civilian, helmet, armour) | soldiers | IN PROGRESS | feature/soldiers |
| 6 | "Coming soon" modes built, with stories (war mode: two armies, district by district, chapters) | lead + districts | IMPLEMENTED | 2026-12-14: war mode open in the lobby; 5 chapters per city, each at a different landmark (`core/match/war_campaign.gd`, `CityMap.landmark_index`); progress saved; story text per chapter. Other "coming soon" modes still locked. NOT VERIFIED on phone |
| 7 | Lobby rebuilt: lit stage, idle poses, slow camera, squad, wardrobe outfit, ambient effects | UI + soldiers | IN PROGRESS | feature/ui phase 1 |
| 8 | Professional polish: no placeholders or debug overlays, consistent fonts and icons, smooth transitions | all | IN PROGRESS | keyboard-help line is hidden on touch (`range_hud.gd`, `TouchControls.wanted()`); the cloud renders are desktop runs, so it shows there only |
| 9 | Third person by default, first person toggle, ADS stays first person, choice saved | lead | TESTING (NOT VERIFIED on phone) | e58251d1; `Settings.third_person` |
| 10 | Ground graphics and stutter | districts + lead | IN PROGRESS | district reports in `world-of-warriors-docs/reports/`; lead 2026-12-14: ground in full sun (near-white 31% → 0.8% on Beirut's square, 13 views), first wreck light no longer freezes (Jeddah cold 1153 → 352 ms), hitch log times frames by the clock (TEST_REPORT) |
| 11 | In-game credits screen (CC BY attribution) | UI | IMPLEMENTED | Settings → General → Credits, from `data/credits.json` (98 entries); render menu_credits.png. NOT VERIFIED on phone |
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
| 13 Licences and credits | IN PROGRESS | B1/B2 fixed 2026-12-14; B5 credits screen implemented 2026-12-14 |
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

### Cairene phase 3, part 2 (2026-12-14): Old Cairo lane cover, worn paving, dusty roads

Status: **IMPLEMENTED, NOT VERIFIED on a phone**.

- Old Cairo cover (`styles/cairene.gd` `lane_cover`): 661 groups of the market's own pieces (foul cart with a heap of bags, fruit stand with a trader's table, two staggered tables) in the lanes and squares that open 4.2 m clear on every side. Each stands along the nearest street, at least 2.2 m off its centre line, with room to walk round it. Solid boxes, the same on the server (picked by hashes). Merged into one mesh per 64 m square, drawn to 55/70/100/120 m by graphics level. Build time about +0.9 s (7.1–7.5 s → 8.2 s).
- Old Cairo paved lanes (`CaireneStyle.paving`, one gated hook in `city_map._streets`): worn darker stone with more dark stains (the shader's own, no decal meshes).
- Downtown roads: more oil stains; Khartoum roads: sand blown over the asphalt (`CaireneStyle.road`). Same scan, same draw calls.

Cost, Old Cairo (gl_compatibility, low, 1280x720, before → after): muizz 564k → 591k primitives / 148 → 161 draw calls; mashhad 546k → 557k / 154 → 156; beit_al_qady 593k → 618k / 125 → 130; azhar 533k → 558k / 217 → 220; others unchanged. Khartoum and Downtown moved only within run-to-run noise.

### Cairene phase 3, part 3 (2026-12-14): cover in Downtown and Khartoum's open lots, the bots' ways, weathered walls

Status: **IMPLEMENTED, NOT VERIFIED on a phone**. Report: world-of-warriors-docs/reports/cairene-phase3-part3.md (Arabic).

- `lane_cover` per district (`LANE_SETS`): Downtown 299 groups (kiosk + table, bin + heap, foul cart + table), Khartoum 227 (rakuba + heap, water-jar stand + tea stall, bin + heap), Old Cairo 651. Keeps 3 m off an asphalt road's edge (was 2.2 m off any centre line: it could stand on Al-Azhar and Port Said).
- Kept off the bots' ways: the dead-end joins `_join_streets` makes later, the open lattice's points, and every solid piece held at its corners so the lattice's clear-line tests see it. New `tests/unit/test_cairene_style.gd`: no cover box on a street point, a bot's way (streets or open lattice), a house way, a spawn or before a doorway; it found 6 in Old Cairo from part 2 and 3 in Khartoum, now 0.
- Weathered walls (`WEATHER`, same shader, a copy with its own settings): rain runs and a dust band per district.
- Soak, 16 bots, 120 s: Old Cairo replans 94 → 72, Khartoum 0 → 1, none within 2.5 m of cover.
- Cost: +5 to +10 draw calls and +10k to +30k primitives in views over open ground (run-to-run noise up to 20 calls from the drivable cars). FPS not measured here.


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

Reports: `world-of-warriors-docs/reports/gulf-phase3-part*.md`. Cloud numbers only, so nothing here is VERIFIED. Frame times need the owner's phone.

| Item | Status | Evidence |
|---|---|---|
| OSM map: footprints, streets, creek, abras, dhows, Gold Souk roof and gates, wind towers, coral and lime walls, paved sikkas | TESTING (NOT VERIFIED on phone) | city tests pass; renders in `world-of-warriors-renders/dubai/` and `deira/` |
| Mosques and churches closed | TESTING (NOT VERIFIED on phone) | `test_city.test_mosques_are_out_of_the_fight` |
| Stutter: no first-time shader compiles in play (115 looks warmed under the loading screen) | TESTING (NOT VERIFIED on phone) | hitch walk on gl_compatibility: no frame over 2× the median, no new nodes after loading |
| Stutter: roller shutters drawn by 128 m squares to 150 m (all cities) | TESTING (NOT VERIFIED on phone) | about 540k → 2k tris at night in Deira, 240k → 2k in Bur Dubai |
| See-through shops: the glass shows a stocked shop, not an empty white room | TESTING (NOT VERIFIED on phone) | `gulf-shops_before_after.jpg`, `gulf-compat-2026-12-14/deira-shop-street.png` |
| No shadows from flush frames, shutters and window glass | TESTING (NOT VERIFIED on phone) | Deira lane 346 → 334 dc, 1,193k → 964k primitives |
| Cover on open ground | IMPLEMENTED (bots' use NOT VERIFIED) | Bur Dubai 20 → 67 groups (no cover within 8 m: 9.2% → 4.0%); Deira 6 → 24 (4.1% → 1.9%) |
| Roof props drawn nearer (220 m on medium) | TESTING (NOT VERIFIED on phone) | Deira lane roof props 22 → 8 dc |
| All street and lane views under 380 dc | TESTING | LOOK tier 1: Dubai 325/332, Deira 297/352 |
| Far buildings (HLOD) | IMPLEMENTED | from the street the houses end at 250 m and the existing SkyProxy proxies take over (no second HLOD system). City meshes -1 to -9 draw calls a view on gl_compatibility; small because occlusion culling already hides most far chunks. Phone frame time NOT VERIFIED (reports/gulf-phase3-part2.md) |
| Loot and enterable houses (owner's Dec 13 report) | not this area | the lead's code |
| Wall paint variety | IMPLEMENTED (look NOT VERIFIED on phone) | each concrete block painted off-white, cream, beige, pale yellow, light grey or peach instead of mud brown; no extra draw call (reports/gulf-phase3-part3.md) |
| Shop signs of their own (Dubai, Deira) | IMPLEMENTED (look NOT VERIFIED on phone) | 24 made-up bilingual lit sign boxes, no brands, one picture, replacing the 10 signs shared with Jeddah and Riyadh; 1-2 draw calls a view as before (reports/gulf-phase3-part4.md) |
| Creek quay edge (Dubai, Deira) | IMPLEMENTED (look NOT VERIFIED on phone) | grey concrete wharf with a straight 1.1 m apron over the shallows, 10 cm lip (low enough to walk up out of the water), waterline weed band, bollards at the edge; also along roads that run beside the bank (not across: bridges); apron solid on the server; the quay wall casts no shadow: the quays cost 4 draw calls a view (were 6 before the wall had its own instance) (reports/gulf-phase3-part5.md) |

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

## Hijazi district: Jeddah, Al-Balad (phase 3, 2026-12-14)

Branch `district/hijazi`. Code in `scenes/maps/styles/hijazi.gd`. Numbers are cloud measurements (llvmpipe, gl_compatibility, graphics level 0); NOT VERIFIED on a phone.

| Item | Status |
|---|---|
| Wall materials (lime plaster, coral stone, warmer cream), one shared shader for facades and roof props (part 14) | TESTING (NOT VERIFIED on phone) |
| Roof props split into 120 m cells, view range by graphics level 140/200/280/380 m (part 15) | TESTING (NOT VERIFIED on phone) |
| Roshan latticework in 40 m cells, view range by graphics level 55/85/130/180 m (part 15) | TESTING (NOT VERIFIED on phone) |
| Cover on long lanes: a water jar or bench at least every 26 m outside the souq, through the existing door/clear-way checks, with collision (part 15) | TESTING (NOT VERIFIED on phone) |
| Shader warm-up before the match (lead's `warm_looks` in range.gd) measured on Jeddah | TESTING (NOT VERIFIED on phone) |

Part 15, same build, before → after (primitives / draw calls on screen):
qabil 743k/348 → 392k/208, baeshen 586k/166 → 348k/159, roofs_a 587k/142 → 392k/150, res_a 567k/172 → 394k/179, plane_drop 283k/145 → 188k/158.
Roshan work at qabil 254k → 58k primitives, roof props 128k → 20k, same or fewer draw calls.

Cold walk through Jeddah with the lead's warm-up (part 14 build): median 245 ms, p99 333 ms, worst frame 1.7 s (was 11.7 s without warm-up).

- **Cover along the streets (Dec 14):** a fruit stand (Damascus and Amman souqs and lanes) or a pair of concrete road barriers (other streets, and Beirut's downtown lanes) wherever a street ran more than 24 m with nothing solid near (`DamasceneStyle.street_cover`). Solid on the server too, and the same pieces in the same places on every machine.
  - Longest open run: Damascus 128 → 28 m, Amman 112 → 28 m, Beirut 200 → 28 m (`tools/maps/levant_cover_audit.gd`, test `test_levant_cover`).
  - Pieces: Damascus 92 stands and 9 barrier pairs, Amman 8 stands and 74 pairs, Beirut 168 pairs.
  - Cost: 0 to +21 draw calls per street view, primitives within about 2%.
  - Amman: max 278 (faisal) / 1.02M; hashem_khair 266.
  - Beirut: max 314 (banques) / 1.21M (emir_bechir).

### Damascene checklist (Dec 14)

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
| Overexposed ground in full sun | TESTING (NOT VERIFIED on phone): lead, ground.gdshader soft limit on the lightest texels (KNEE 0.3), 2026-12-14; see TEST_REPORT |
| Look and FPS on a phone | NOT VERIFIED (no APK until the checklist is done) |

## Baghdad (baghdadi district): phase 3, realistic environment (2026-12-14)

Measured on the low tier (`--wow-gfx=0`), gl_compatibility under xvfb, 23 fixed views (tools/spot_shots.gd).
Draw calls and primitives are the renderer's own counts. Render ms (`WOW_SPOT_MS=1`) comes from a
software renderer in the cloud: it moves ±20% between identical runs, so it is no phone figure.

| Item | Status | Evidence |
| Lanes kept open: Microsoft's house footprints moved off OSM lanes (tools/maps/baghdad_lanes.py) | IMPLEMENTED | street line inside houses 5,065 m → 61 m; 2,680 footprints moved back, 347 small ones on a lane removed; Baghdad city tests 37/37 |
| Quay and bridges' steel cut into 250 m pieces (culled from view and shadow on their own) | IMPLEMENTED | primitives 2-12% lower in every view (Mutanabbi 897k → 834k, Al-Rasheed 455k → 402k, Shuhada bridge 587k → 525k); draw calls within ±5 in most views |
| Qishla and Mustansiriya arches: brick surround 0.3 m out of the wall, shade lighter at the foot | IMPLEMENTED | renders qishla / mustansiriya; the Qishla view 420k → 464k primitives with them (still under its 487k before this phase) |
| Buildings give way to their far proxies at 150 m instead of 260 m on the low tier (BaghdadiStyle.detail_reach; HLOD by the existing proxies) | IMPLEMENTED | 26 views: 153 → 144 draw calls on average, primitives -1%; renders unchanged by eye; single views vary ±15 draw calls between identical runs |
| Render ms per view in spot shots (`WOW_SPOT_MS=1`) | IMPLEMENTED | shared tool, prints `SPOT <view> render_ms cpu= gpu=` |
| On the owner's phone (Tecno, low tier) | NOT VERIFIED | needs an APK from the lead |

Tests: unit 708/710 (the 2 failures, test_fire_feel and test_settings_panel, fail on main 6084f26
without these changes); Baghdad city tests 37/37.

Checklist (statuses as the owner's governance rules, 2026-12-14):

| Maps grown from OSM (ODbL) + Microsoft footprints, 2.2 x 2.2 km, mosques closed, no brand names | VERIFIED | test_gulf_modern_style, city tests; owner played v14/v15 |
| Landmarks to real size, nameless (corniche tower 324 m, Cultural Foundation, Al-Olaya 302 m tower) | TESTING | tests ok, renders; not seen by the owner on his phone yet |
| Glass towers as shader curtain wall (gulf_glass.gdshader), no window geometry | TESTING | test_glass_curtain_towers; renders; low tier glass_near 611k -> 474k primitives; phone NOT VERIFIED |
| Low tier: windows from the second storey (7 m) up drawn flat (_plain_high; 15 m until part 16) | TESTING | test_plain_high_windows; part 12 Abu Dhabi streets -14..-25% primitives, part 16 a further -2..-6% (Al-Olaya up to -13%); phone NOT VERIFIED |
| Frame time on the owner's phone, before/after | NOT STARTED | cloud box is software GL (flat ~133 ms); needs his device |
| HLOD for tower facades (low tier: full buildings to 160 m, the map's own proxies past it) | TESTING | part 13: Abu Dhabi street views -6% to -11% triangles, -5% to -17% draw calls; Al-Olaya -4% to -17% triangles; not yet seen on the owner's phone |
| PBR concrete/metal finishes (grey concrete, silver cladding; walls' yellow cast cut) | TESTING | part 14: Abu Dhabi 65 buildings concrete, 39 cladding in place of sandstone/cream; same draw calls; not yet seen on the phone |
| Cover and sightlines (open ground near cover; barriers on wide pavements, more square cover) | TESTING | part 15: open ground over 12 m from cover, Abu Dhabi 31.5% to 17.2%, Al-Olaya 19.7% to 14.4%, Al-Hamra 25.4% to 13.8% (old Riyadh 16.5%); not yet played on the phone |
| Long sightlines on wide streets (roadblocks/wrecks in one lane) | AWAITING OWNER APPROVAL | part 17: median look Abu Dhabi 263 m, Al-Olaya 155 m, Al-Hamra 98 m (old Riyadh 160 m); proposal reports/gulf_modern-part17-proposal-roadblocks.md |
| Buildings to go into: open ground-floor lobbies in the modern towers | TESTING | part 18: open rooms in the fighting area Abu Dhabi 16 -> 22, Al-Olaya 2 -> 15, Al-Hamra 0 -> 6; loot places indoors 54 -> 72, 8 -> 45, 0 -> 15 (old Riyadh 1,103); test_modern_lobbies; not yet played on the phone |
| Al-Hamra's fighting area almost empty (4.2% built; Al-Olaya 34.9%, old Riyadh 34.5%) | AWAITING OWNER APPROVAL | part 18 proposal reports/gulf_modern-part18-proposal-hamra-area.md |

Reports: /mnt/project-files/world-of-warriors-docs/reports/gulf_modern-*.md. Numbers: `tools/spot_shots.gd` at `--wow-gfx=0`, gl_compatibility, 1280x720.


| 13 Licences and credits | IN PROGRESS | B1/B2 fixed 2026-12-14; B5 credits screen open |

## Maghrebi district: Tripoli and Algiers (phase 3, 2026-12-14)

Branch `district/maghrebi`. Status: **IMPLEMENTED, TESTING — NOT VERIFIED on a phone** (cloud software-GL numbers only).
Khartoum belongs to the cairene district, not this one.

What changed (one file, `scenes/maps/styles/maghrebi.gd`):
- The seafront and the boulevards (Tripoli's corniche, sea wall, rocks, old harbour quay and boats; both cities' paved,
  tree-lined boulevards) were committed in `CityMap.FLAT_CHUNK` squares of 600 m. Godot measures a visibility range
  from the mesh's centre, so a 600 m square was either drawn whole, far end included, or not at all: 140-190k
  triangles on the corniche views, 143k seen from inside Tripoli's old streets behind the houses. Now in
  `SEA_CHUNK` squares of 120 m.
- Each square is two meshes: the ground (paving, sea wall, quay, boats, street trees) to the tier's detail distance
  as before (260 m on low), and the small furniture (benches, lamps, bins, kiosks with their tables, rocks, crates
  and nets) in `SeafrontProps_*` to half that, 160 m at most (130 m on low), with a 10 m margin.
- Nothing else touched: same models, same materials, same collision (the colliders stay in the one `Seafront` body).

Measured: `godot --rendering-method gl_compatibility ... -- --wow-host --wow-bots=0 --wow-gfx=0 --wow-map=<city>
--wow-spot-shots=<dir>,<tag>` with `WOW_SPOT_ABLATE=1`, 1280x720, llvmpipe (4 cores). Before = `6084f26`,
after = this branch. Primitives per frame (the whole frame), and the seafront's own share from the ablation:

| City | View | Primitives before → after | Seafront's share before → after | Render ms (software GL, relative) |
| Tripoli | corniche | 604k → 437k | 189k → 31k | 201 → 173 |
| Tripoli | corniche2 | 601k → 467k | 142k → 33k | 195 → 188 |
| Tripoli | corniche_side | 532k → 416k | 165k → 46k | 153 → 144 |
| Tripoli | corniche_sea | 583k → 478k | 157k → 27k | 188 → 185 |
| Tripoli | decumanus (old city) | 558k → 457k | 143k → 29k | 183 → 199 (noise) |
| Algiers | ketchaoua | 697k → 566k | 99k → 0 | 207 → 180 |
| Algiers | hamidouche | 683k → 551k | 38k → 0 | 199 → 164 |
| Algiers | arbadji | 742k → 618k | 51k → 0 | 207 → 183 |
| Algiers | hahad | 480k → 451k | 72k → 15k | 290 → 194 |

All views: Tripoli 19 views 8,374k → 7,828k primitives (−6.5%), mean render 187 → 179 ms; Algiers 14 views
7,195k → 6,515k (−9.5%), mean 212 → 197 ms. Views away from the sea are unchanged, as expected. Draw calls per view
move by ±20 between runs because of moving vehicles and an unnamed dynamic node (KNOWN_ISSUES, maghrebi section),
so they are not compared here. Software GL timings are relative, not phone FPS.

Screenshots (real game renders, before above, after below): `world-of-warriors-renders/tripoli/tripoli_phase3_lod_{corniche,corniche2,decumanus}_before_after.jpg`,
`world-of-warriors-renders/algiers/algiers_phase3_lod_{ketchaoua,hamidouche,victory}_before_after.jpg`. No visible loss up close.

| Seafront/boulevard chunking and furniture distance | TESTING (cloud), NOT VERIFIED on phone |
| Terrain, interiors, cover and sightlines review for Tripoli and Algiers | NOT STARTED (next part, after the owner's review) |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

Audit and measurements: `docs/WEAPONS_AUDIO_AUDIT.md`.

- **Done:** weapon numbers in data (`data/weapons/*.tres`, the owner's 100-row catalog), recoil
  pattern, pellets, ADS, reload, switching, sprint-out, attachments, armour levels, server-side
  damage, bots with the player's exact damage, rate and recoil; pooled muzzle flashes, tracers,
  impacts by surface, 64 bullet holes, spent cases, grenade blasts; shot sounds close and far,
  suppressed, echoes, the player's own shot on a compressed bus, footsteps by 7 surfaces, indoor
  and outdoor reverb, shots behind walls muffled, ambience.
- **Today:** world sounds ranked so shots and grenades are no longer cut in a firefight (0 cut,
  was 140 of 166 shots and every grenade); grenade marks and flashes pooled and compiled at spawn
  (the first grenade's 27 ms hitch gone); `tools/fx_cost_probe.gd` measures draw calls, particles,
  voices and mixing per scene.
- **Then, same day:** attachment numbers in `data/weapons/attachments.json` (one Resource file each since part 12); armour piercing per
  weapon kind in `data/weapons/armour_piercing.json` (sniper 40%, marksman 25%, machine gun 15%,
  rifle 10%, the rest 0), applied on the server; fire modes per kind in
  `data/weapons/fire_modes.json` (rifles auto, burst, single; burst rifles burst, single; SMGs and
  machine pistols auto, single; machine guns auto; the rest single), a 3-round burst 25% faster
  than auto, a switch on the network input (`NetInput.FIRE_MODE`, key L) with a selector click.
- **Next:** the touch button and HUD icon for the mode (UI), phone numbers for mixing and
  particles.
- **Tests:** `tests/unit/test_fx_budget.gd` (9), `test_weapon_data_files.gd` (5),
  `test_fire_modes_switch.gd` (5).

## UI (feature/ui)
| Item | Status | Note |
|---|---|---|
| Loading screens: city picture + thin line, no "loading" text | IMPLEMENTED, TESTING | part 38; phone NOT VERIFIED |
| No videos at start or before a match | IMPLEMENTED, TESTING | part 38 |
| Cut-out logo AR/EN on splash, loading, lobby; app icon | IMPLEMENTED, TESTING | part 38 replaced the icon and 7 city pictures; owner kept the new ones (Dec 14, 06:48: "سيب الجديد") |
| Lobby: lit stage, camera drift, squad places, flag, smoke | IMPLEMENTED, TESTING | part 39; part 41 cut it from 370 to 174 draw calls (cloud) |
| Lobby soldier idle pose | IMPLEMENTED, TESTING | soldiers agent 13e61a92 merged into feature/ui 71faa6b9 |
| Settings: match view (third / first person) | IMPLEMENTED, TESTING | part 40 |
| War city cards: chapter bars | IMPLEMENTED, TESTING | part 42 |
| Lobby look: closer framing, distance haze, lens (fake depth of field), vignette, Start plate | IMPLEMENTED, TESTING | part 43; 171 draw calls (cloud); phone NOT VERIFIED |
| War chapter briefing on the loading screen; arrival card with the objective | IMPLEMENTED, TESTING | part 44 |
| Performance box on by default (match and lobby) | IMPLEMENTED, TESTING | part 45; for the owner's phone numbers |
| Lobby → boarding → loading → jump: the way through, Skip, fade | IMPLEMENTED, TESTING | part 45; the lead's boarding scene merged 2026-12-14 and checked end to end in a cloud run (full screen, Skip shown, on to the loading screen); phone NOT VERIFIED |
| Scoreboard and win/lose screens (phase 11) | IMPLEMENTED, TESTING | part 46; phone NOT VERIFIED |
| End screen and play HUD draw calls (world off behind the end picture; HUD drawn in layers) | IMPLEMENTED, TESTING | part 46b; end 1,024 → 355, HUD 2D 85 → 73 (cloud); phone NOT VERIFIED |
| Boarding: the lead's scene API (start(squad), finished) and the "مشهد ركوب الطيارة" setting | IMPLEMENTED, TESTING | part 46b; the scene itself is the lead's |
| Kill notice and kill feed (phase 11) | IMPLEMENTED, TESTING | part 47; phone NOT VERIFIED |
| Scoreboard rows drawn as one list (draw calls) | IMPLEMENTED, TESTING | part 49: board open 2D ~151 to 97, results 134 to 93; phone NOT VERIFIED |
| HUD icon atlas and weapon bar draw calls | IMPLEMENTED, TESTING | part 50: weapon bar 26 to 15, play HUD 2D 76 to 64-66; phone NOT VERIFIED |
| HUD words grouped by glyph sheet (top bar, compass) | IMPLEMENTED, TESTING | part 51: op HUD 2D 71-76 to 67, tdm board 89 to 75; phone NOT VERIFIED |
| Minimap dots and icons on the shared sheet | IMPLEMENTED, TESTING | part 52: ground HUD 2D 126 to 88, minimap 51 to 19; phone NOT VERIFIED |
| Nearby list cards from the sheet; notes clear of the list | IMPLEMENTED, TESTING | part 53: nearby 13 to 10 (2 rows); red zone warning no longer over the list; phone NOT VERIFIED |
| Weapon bar chips and health bar from the sheet | IMPLEMENTED, TESTING | part 54: weapon bar on the ground 28-31 to 18; phone NOT VERIFIED |
| Op top panels, tabs and stopwatch from the sheet | IMPLEMENTED, TESTING | part 55: op top 22 to 12, UI 2D 62 to 52; phone NOT VERIFIED |
| Weapon pictures on the HUD sheet (wide cells) | IMPLEMENTED, TESTING | part 56: weapon bar 5 to 3 on the ground; phone NOT VERIFIED |
| Compass heading marker from the sheet; ticks as rects | IMPLEMENTED, TESTING | part 57: compass 6 to 5 (op plane); phone NOT VERIFIED |
| Map pin (minimap and compass) as a sheet picture | IMPLEMENTED, TESTING | part 58: waypoint cost about 2 to 0 (median of 8, noisy on the ground); phone NOT VERIFIED |
| Teammate name markers drawn in batches (chevrons, outlines, fills, dots from the sheet) | IMPLEMENTED, TESTING | part 59: mates' names about 8 to 3 (median of 8, noisy); phone NOT VERIFIED |
| Phone: whole map closes (bigger X, tap beside, Back button); jump button shown in the plane while the door is shut, with a countdown | IMPLEMENTED, TESTING | part 60 (from v21 on the phone): touch sim before close/beside/back = closed/open/open, after = all closed; phone NOT VERIFIED |
| Screen sizes 16:9 and 4:3 (touch editor, weapon bar, goal line, buttons under the scoreboard) | IMPLEMENTED, TESTING | part 48; cloud shots at 1600x720, 1280x720, 1024x768; phone and tablet NOT VERIFIED |
| Touch layout editor polish, all aspect ratios (phase 11) | IMPLEMENTED, TESTING | part 48: bar and tune panel clear at 20:9, 16:9, 4:3; numbers box at the foot; tablet NOT VERIFIED |

| Cover down Al-Rasheed: checkpoint barriers across one lane (a chicane), vendors' goods at the kerb (our fruit stand and seller's table models), a neighbourhood generator; all solid on the server too (BaghdadiStyle.street_cover) | IMPLEMENTED | physics probe at crouch height (tools/tmp, not committed): longest stretch with nothing to hide behind 50 m → 27 m, stretches over 30 m 5 → 0, ground with nothing solid within 4 m 73% → 65%; standing sightline median 107 → 121 m (not cut) |
| Mutanabbi's stalls solid (tables, piles, new bookcases 1.3 m high); sheets only by doorways | IMPLEMENTED | longest open stretch 67 m → 22 m; 123 stalls as before, 70 of them solid; doorway test 708/708 |
| Cost of the cover | IMPLEMENTED | 15 views: 160.7 → 159.8 draw calls, primitives -0.3%, render ms +0.6% (noise) |
| Bots using the new cover in a match | NOT VERIFIED | the bots' cover search reads the physics, so it should find them; not watched in a match |

| Open houses' outer walls as occluders, the doorway left open (CityMap._occluder_open; Baghdad only for now) | IMPLEMENTED | 5 views from inside rooms: 155 → 111 draw calls on average (122-179 → 97-134), primitives 658k → 561k, render ms 172 → 139; Mutanabbi 190 → 158, its books 197 → 138; street views 157.5 → 148.4 draw calls on average, primitives -4% |
| Baghdad rooms (styles/baghdadi_home.gd): cement tiles, oil paint to 1.1 m, ceiling fan, wardrobe / TV stand and set / fridge / glass cabinet (solid, server too), doshak on the walls left, a red carpet | IMPLEMENTED | 708 houses, 2,655 pieces (2 dropped where two outlines overlap); one mesh of two surfaces a 20 m square, drawn to 34 m, no shadows; render interiors_before_after.jpg |
| Furniture clear of every bot place, loot place and way in | IMPLEMENTED | new city test: 0 of 11,266 points within a player's width of a piece |
| Bots fighting round the indoor furniture | NOT VERIFIED | not watched in a match |
| Rasheed's shops inside | IN PROGRESS | seen, not enterable: shelves of goods behind every Baghdad shop's glass (the openings shader's shop_goods), 46 bays with the shutter half up; entering them is AWAITING OWNER APPROVAL (proposal with the lead) |
| Baghdad upper floors (two-storey open houses): a bedroom (double bed, wardrobe, dressing table with mirror; solid, server too), tiles round the stair's opening, paint under the window sills, a fan | IMPLEMENTED | 569 pieces upstairs; none in front of a window, on the stairs or their landings, or on the bots' places and ways on that floor; 5 upstairs views 115.6 → 118.6 draw calls, primitives 569k → 596k; render upstairs_roofs_before_after.jpg |
| Baghdad roofs (BaghdadiHome.roofs): washing lines with clothes, the air cooler on most houses (solid), a bed to sleep out on now and then | IMPLEMENTED | 826 lines (6,236 pieces of washing), 1,112 coolers, 117 beds; none on a roof place, way, stair head or opening; 87 meshes (one a 100 m square, no shadows, 200 m on the low tier); street views 139.7 → ~145 draw calls, roof views +5 to +10, plane views unchanged (121 → 121); build +0.5-0.7 s |
| Bots using the coolers and roof washing as cover | NOT VERIFIED | in 4-minute matches of 30 bots (tools, not committed) their cover picks never chose one of Baghdad's pieces (0 of 8-16 picks) |
| Bots round Baghdad's furniture | TESTING | 30 bots x 4 min, five runs: a bot pressed against a piece unsticks within about 4 s (longest 15 samples of 0.25 s); pieces on the straight walk to a pickup, or with a corner outside every building, are now dropped (3 more pieces); the longest stuck bots (25-56 s) stood on open ground with nothing near (shared bot logic, reported to the lead) |
| Baghdad shops half open (BaghdadiStyle.raised_shutters): roller shutter half up (slats, bottom bar, guides, box) over 46 shop bays on Al-Rasheed and Mutanabbi; goods on shelves behind every shop pane | IMPLEMENTED | only bays whose shutter comes down in a hostile quarter alone (so no shut shutter stands in front of one); one mesh, ~2k triangles, no collision, no shadow; 13 Rasheed/Mutanabbi/shop views: draw calls +0 to +1, primitives +2k; render shops_half_open_before_after.jpg |
| Baghdad's far city leaner (BaghdadiStyle.lean_proxies): the proxies' outlines without corners under 0.3 m off a straight wall, and walls back to back with a neighbour as tall left out | IMPLEMENTED | proxy triangles 288,860 -> 240,840 (-17%), corners 68,720 -> 57,820, 2,201 walls hidden; same 8 meshes; 54 spot views on the low tier: primitives 573.8k -> 543.8k on average (-5.2%; Mutanabbi -5 to -6%), draw calls 137.7 -> 137.3; the picture the same from the street and the plane; map build +0.1 to +0.6 s |


#### Damascene checklist update (Dec 14, parts 3 and 4 of phase 3)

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

- Map: OSM footprints and streets (ODbL, credited), with the creek, abras and their wakes, dhows at the wharves, the Gold Souk roof and gateways, wind towers, coral and lime walls, and sikkas paved between the houses (about 70k m² in each city).
- Mosques and churches are closed in both cities.
- Performance, Dec 13:
  - Roller shutters are drawn in 128 m squares out to 150 m. Before, the whole district's shutters were drawn at once: 540k tris a frame in Deira, 240k in Bur Dubai. Now a street view gets about +2k tris and +6 to 8 draw calls.
  - Every map material is warmed under the loading screen (Dubai: 115 looks).
  - A hitch walk in Dubai on gl_compatibility showed no spikes over 2× the median and no new nodes after loading. Draw calls: median 178, p95 259.
- Street views (LOOK): Dubai 342/358 draw calls, Deira 289/386, about 0.8 to 1.2M tris on the high preset.
- See-through shops: the shop glass draws a stocked shop (openings.gdshader `shop_goods`, set for gulf) at inside_light 0.32. Before, it showed empty white rooms.
- Tests: unit tests, plus `WOW_CITY=dubai` and `WOW_CITY=deira` city tests, all pass.

## Soldiers: outfits, wardrobe, lobby idle — branch feature/soldiers

Status as of 2026-12-14. Renders from the running game, gl_compatibility (opengl3), 1280x720, cloud software GL: load measured (draw calls, primitives), no phone frame times.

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

- **Then:** recoil patterns per kind and model in `data/weapons/recoil_patterns.json` (straight
  shots, swing width and pace, randomness, climb); reload sounds pitched by kind and another
  soldier's reload heard within 22 m and marked round the crosshair
  (`data/weapons/handling_sounds.json`); a grenade in the first seconds after spawn now draws its
  smoke at full size.
- **Then:** steps on a house's rug are soft (-9 dB, lower) and marked round the crosshair from
  under half as far (`CityMap.on_rug`, `Range.RUG_HEARD`). Checked: real weapon names never show
  in the game (names in `localization/strings.csv` are invented; the catalog's "like" words and
  model file names are internal only).
  `test_fire_modes_switch.gd` (5), `test_recoil_patterns.gd` (4), `test_rug_steps.gd` (1); city test: rugs found under the feet; net test: B hears A reload.
- **Then (part 12, the owner's five weapon repositories):** none copied (licences and
  verdicts in world-of-warriors-docs/github/GITHUB_REPOSITORY_INVENTORY.md 20-24). From his two
  mobile notes: each attachment is its own Resource file (`core/net/attachment_data.gd`,
  `data/weapons/attachments/<id>.tres`, replacing `attachments.json`), fitted on Marker3D sockets
  on the gun (`AttachmentModel.sockets`: muzzle, fore, side, mag); a new laser sight (0.7 of the
  hip spread) on the handguard's left side, in loot, the bag and Arabic/English names. Scopes were
  already FOV zoom with a 2D overlay, no SubViewport.
- **Then (part 13, weapon feel):** wood is a surface (`RangeFx.Surface.WOOD`, 6): a round into
  a door throws pale splinters and a little fibre dust, leaves a torn-wood hole and knocks
  (rubberduck's CC0 wood hits); steps on planks use Kenney's wood steps. The swinging doors of the
  cities and the Najdi town are tagged wood (they took a round as plaster before). Far fights: past
  380 m a shot or a blast goes on 3 voices of its own out to its weapon's reach (pistol 550 m,
  rifle 850 m, sniper 1150 m, blast 1200 m) instead of going silent at the world voices' 400 m.
  A grenade knocks on what it bounced off (stone as before, a clink on steel, a hollow knock on
  wood, a dull thud and a puff of dust on sand), louder for a harder hit.
- **Next:** the touch button and HUD icon for the mode (UI), phone numbers for mixing and
  particles; per-weapon sway numbers in the weapon's Resource (idea from Jeh3no's MIT repo).
- **Tests:** `tests/unit/test_fx_budget.gd` (9), `test_weapon_data_files.gd` (5),
  `test_fire_modes_switch.gd` (5), `test_recoil_patterns.gd` (4), `test_rug_steps.gd` (1),
  `test_attachment_sockets.gd` (5), `test_wood_surface.gd` (4), `test_distant_gunfire.gd` (5), `test_grenade_bounce.gd` (2); city test: rugs found under the feet; net test: B hears A reload.

### Weapons and sound checklist (statuses per docs/GOVERNANCE; reports in world-of-warriors-docs/reports/weapons-audio-part8..13.md)

| Weapon numbers, attachments, armour piercing, fire modes, recoil patterns in data | IMPLEMENTED (tests pass; NOT VERIFIED in a played match) |
| Fire-mode switch: keyboard and network | IMPLEMENTED |
| Fire-mode touch button and HUD icon | NOT STARTED (UI) |
| World voices ranked, shots and grenades never cut | IMPLEMENTED (probe: 0 cut; NOT VERIFIED on a phone) |
| Grenade marks and flashes pooled, first-grenade hitch | IMPLEMENTED (21 ms frame on cloud; NOT VERIFIED on a phone) |
| Grenade after spawn full-size smoke | IMPLEMENTED (engine render) |
| Reload sounds by kind; enemy reload heard within 22 m | IMPLEMENTED (net test) |
| Footsteps by surface, rugs soft | IMPLEMENTED (city test) |
| Indoor/outdoor acoustics | IMPLEMENTED (earlier parts) |
| Attachments as Resource files on Marker3D sockets; laser sight | IMPLEMENTED (unit tests, renders; NOT VERIFIED in a played match) |
| Wood surface: doors take rounds as wood (splinters, hole, knock), plank steps | IMPLEMENTED (unit tests, render; NOT VERIFIED in a played match) |
| Far fights heard past 400 m, by weapon reach, on their own voices | IMPLEMENTED (unit tests, probe; NOT VERIFIED on a phone) |
| Grenade bounce sound by surface, by hit speed | IMPLEMENTED (unit tests; NOT VERIFIED in a played match) |
| Scopes by FOV zoom + overlay, no second SubViewport | VERIFIED (code check: no SubViewport in any scope path) |
| Phone numbers for mixing and particles | BLOCKED (needs the next APK, which waits for the full checklist) |
Tests: unit 708/710 (the 2 failures, test_fire_feel and test_settings_panel, fail on main 6084f26
without these changes); Baghdad city tests 38/38 (one new: the rooms).
Part 5 (upper floors, roofs): Baghdad city tests 39/39 (the rooms check now on both floors; one new:
the roofs); unit tests below in the part-5 report.
Part 7 (shops half open): Baghdad city tests 40/40 (one new: the half-open shops' rule and the
goods behind the glass; headless it checks the rule only, the 46 bays were counted in a client run).
## Maghrebi district part 2: cover on the walks (2026-12-14)

Status: **IMPLEMENTED, TESTING — NOT VERIFIED on a phone or in a played match.**

Why: CityMap's shared cover groups go only on open ground away from streets and water, so Tripoli's corniche and both
cities' boulevards had no cover but benches (0.9 m), kiosks and tree trunks (0.4 m wide, which hide no one).
`seafront()` now reports how far one walks along them with nothing to crouch behind (`open_run_*` on the sea
promenade, `blvd_gap_*` along each boulevard pavement; a gap ends at cover, a side street, a house or the paving's
end).

What changed (`scenes/maps/styles/maghrebi.gd`, plus two broken views fixed and three added in `tools/spot_shots.gd`):
- A cast-concrete planter (1.4 × 0.95 × 1.2 m, shrub on top, solid) toward the land halfway between two promenade
  benches, so the walk never runs more than about 9 m open and the view down it is broken.
- A sandbag nest (a 2.8 m wall 1.05 m high facing the sea, two 1.4 m wings back to the land, solid) across a wide
  promenade about every 150 m.
- A square planter (1.2 × 0.9 m, solid) in the boulevard tree row halfway between every other pair of trees (about
  18 m apart); where a pavement has gone 24 m with none (by doors, on a narrow pavement), a smaller one at the next
  piece with room, not before a door or on a car.
- Cover is drawn with the ground (to the tier's detail distance), not with the small furniture (half that), so a player
  crouched behind it is never seen hiding behind nothing.
- `tools/spot_shots.gd`: Tripoli's five sea-wall/harbour `point` views were in an older 5-number form the shared
  `point` view no longer reads (they failed with "Out of bounds get index 5"); converted. Added `seawall_nest` (Tripoli)
  and `blvd_a`, `blvd_b` (Algiers). `WOW_OLD_COVER=1` builds the map without the new cover, for before/after runs.

Measured (same command as part 1, `WOW_SPOT_MS=1`, before = `WOW_OLD_COVER=1` on the same build):

| City | Longest open walk before → after | Mean open stretch before → after | New cover |
|---|---|---|---|
| Tripoli corniche (sea promenade) | 21 m → 9 m | 17.6 m → 8.6 m | 23 planters, 4 sandbag nests |
| Tripoli boulevards | 246 m → 54 m | 71.8 m → 14.9 m | 39 planters |
| Algiers boulevards (no sea promenade in the play area) | 246 m → 96 m | 41.4 m → 13.6 m | 134 planters |

The shared exposure audit (`godot --headless --path . --script res://tools/cover_exposure.gd -- tripoli algiers`, share
of the open ground farther than 8 / 12 / 20 m from any cover; the new planters and nests are now in `cover_spots`):

| City | Cover spots | > 8 m | > 12 m | > 20 m | Worst point |
|---|---|---|---|---|---|
| Tripoli before → after | 111 → 177 | 25.2% → 21.7% | 13.3% → 10.1% | 3.4% → 2.4% | 41 m → 41 m (now at 350, −506) |
| Algiers before → after | 40 → 174 | 19.0% → 12.7% | 8.0% → 3.7% | 0.8% → 0.3% | 30 m → 28 m |

Cost: Tripoli 19 views 7,615k → 7,636k primitives (+0.3%), mean draw calls 163 → 162, mean render 175.5 → 172.6 ms;
Algiers 14 views 6,406k → 6,439k (+0.5%), draw calls 164 → 164, 186.7 → 187.5 ms (software GL, relative; ±10 ms and
±25 draw calls are run-to-run noise, see M5). The longest gaps left (54 m, 96 m) run along shop rows, where doors line
the pavement and a planter would block one; the doorways are the cover there.

Screenshots (real renders, before above, after below): `world-of-warriors-renders/tripoli/tripoli_phase3_cover_{nest,promenade}_before_after.jpg`,
`world-of-warriors-renders/algiers/algiers_phase3_cover_boulevard_before_after.jpg`.

| Item | Status |
|---|---|
| Cover on the corniche and boulevards | TESTING (cloud), NOT VERIFIED in play or on phone |
| Sightlines: long views down the corniche broken by planters; boulevards still long open views above 1 m | IMPLEMENTED for the corniche; boulevards OPEN |
| Interiors | NOT STARTED here: shared `furniture.gdshader` code (KNOWN_ISSUES M3) |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

## Maghrebi district part 3: cover in the streets and squares (2026-12-14)

Status: **IMPLEMENTED, TESTING — NOT VERIFIED on a phone or in a played match.**

Why: after part 2 the worst ground left was the old towns' lanes (Tripoli 300 m and Algiers 146 m of street with no
car, prop or cover piece in reach, measured as `tools/maps/levant_cover_audit.gd` measures the Levant) and the big
paved squares: Tripoli's Martyrs' Square by the castle was an empty plaza 41 m from any cover at its worst.

What changed:
- `scenes/maps/styles/maghrebi.gd` `street_cover()` (new, called from `CityMap.build` right after `seafront()`): the
  Levant's street cover rule (`DamasceneStyle.street_cover`, its helpers reused, not copied) for Tripoli and Algiers. A
  fruit stand then a pair of road barriers along pedestrian lanes, living streets and souqs, barriers only on other
  streets, every 24 m of open run, off doors, cars and the street's middle line. Batched in 80 m squares (the Levant's
  40 m added 31 draw calls to an Algiers lane view; 80 m, 19).
- `_open_ground()` (in `seafront()`): an 8 m grid over the play area; a point more than 12 m from any cover and any
  wall gets a square planter (2.2 m, a young palm in two of three) or a sandbag nest, alternately, solid, in
  `cover_spots`. Not on a street's middle line, before a door, on a prop or a car; moved up to 4 m off the point where
  a footpath crosses the square there.
- Build time: the boulevards asked every street for each half metre of each pavement's depth, and the new pass did the
  same; both now look streets up by 16 m grid cell (`_seg_cells`, `_near_seg`) and a wall by the building grid
  (`_wall_within`). Same boulevard result (Tripoli 39 planters, mean gap 14.9 m; Algiers 134, 13.6 m).
- `city_map.gd`: one call (`MaghrebiStyle.street_cover`) after the seafront, lap `maghrebi_street_cover`.
- `tools/spot_shots.gd`: Tripoli `square_open`, `square_air`, `street_fruit`; Algiers `street_lane`, `square_open`.
  `WOW_OLD_STREETS=1` builds without this part's cover, for before/after runs.
- `tests/unit/test_maghrebi_cover.gd` (new): longest open street run at most 40 m (Tripoli) and 60 m (Algiers); no piece
  in a house, a closed place or on a street's middle line; corniche and boulevard limits; cover on the squares.

Measured (before = `WOW_OLD_STREETS=1` on the same build):

| | Tripoli before → after | Algiers before → after |
|---|---|---|
| Longest open street run | 300 m → 34 m | 146 m → 52 m |
| Street runs over 40 m | 25 → 0 | 31 → 3 |
| New pieces | 38 fruit stands, 32 barrier pairs, 66 square planters, 65 nests | 53 fruit stands, 51 barrier pairs, 21 square planters, 21 nests |
| Open ground > 8 m from cover | 21.7% → 8.1% | 12.7% → 7.7% |
| > 12 m | 10.1% → 0.5% | 3.7% → 0.4% |
| > 20 m | 2.4% → 0% | 0.3% → 0% |
| Worst point | 41 m → 19 m | 28 m → 15 m |

(`tools/cover_exposure.gd -- tripoli algiers`. The three Algiers runs over 40 m are Casbah stepped lanes about 2 m
wide, where doors stand too close for any piece: KNOWN_ISSUES M9.)

Build time (full graphics build, `SPOT build total_ms`, software GL box): Tripoli 5,899 → 6,053 ms; Algiers
6,950 → 5,901 ms (the boulevard pass, 1.7 s of it, now 53 ms). `maghrebi_seafront` left the six slowest steps.

Render cost (`WOW_SPOT_MS=1`, every view both runs share): Tripoli 27 views 10,198–10,284k → 10,569k primitives
(+2.8 to +3.6%), mean draw calls 153–160 → 154; Algiers 16 views 7,330k → 7,396k (+0.9%), draw calls 169 → 172. Mean
render time Tripoli 163.7 / 167.7 ms (two before runs) → 177.3 ms, Algiers 187.0 → 195.9 ms; in the same after run
views whose geometry did not change at all (Tripoli `arch`: 391k primitives, 146 draw calls in all three runs) took
153 → 183 ms, so most of that is this software-GL box, not the cover (M5). Phone frame time not measured.

Screenshots (real renders, before left, after right): `world-of-warriors-renders/tripoli/tripoli_phase3_streetcover_before_after.jpg`
(Martyrs' Square at eye level and from above, a lane near it), `world-of-warriors-renders/algiers/algiers_phase3_streetcover_before_after.jpg`
(a lane with its new fruit stand, an open square of the lower town).

Tests: `run_tests.gd` 762 tests, 0 failed (with the new `test_maghrebi_cover`); `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Cover in Tripoli's and Algiers' streets and squares | TESTING (cloud), NOT VERIFIED in play or on phone |
| Faster seafront/boulevard build | IMPLEMENTED, measured on the cloud box only |
| Casbah stepped lanes (M9), shop-row pavements (M7), boulevard standing sightlines (M8) | OPEN |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

## Maghrebi district part 4: standing sightlines on the boulevards (2026-12-14)

Status: **IMPLEMENTED, TESTING — NOT VERIFIED on a phone or in a played match.**

Why (KNOWN_ISSUES M8): part 2's planters hide a crouching player only; standing, a boulevard pavement was one long
open view (246 m in both cities). `seafront()` now also reports `blvd_sight_*`: how far along a pavement one sees,
standing, before a kiosk, a poster column, a house or the paving's end (a side street ends it too, as it ends the
paving: the count is per pavement stretch, not a ray cast).

What changed (`scenes/maps/styles/maghrebi.gd`, `_side_piece`):
- Where a pavement has gone 60 m with nothing a standing man hides behind: a kiosk at the kerb (2.6 m square, 2.7 m
  high, solid, hatch toward the road; the corniche's kiosk drawn with the ground), the walk kept 1.6 m wide behind it.
- Where the pavement is too narrow for that: a poster column (1.2 m across, 2.9 m high, solid; green base and cornice,
  plain colour posters with no words or names).
- Not in a house, before a door, on a car or a prop, and a metre off every street's and footway's middle line (Algiers
  draws footways along its boulevard pavements: the first try stood 10 kiosks on them, and the test caught it); moved
  across the pavement, half a metre at a time, until clear. Both kept on the map as `maghrebi_tall` (tests, views).
  `WOW_OLD_SIGHT=1` builds without them. New views: Tripoli `blvd_kiosk`, `blvd_column`.
- Algiers' Casbah stepped lanes (M9) looked at and left: 2.5 to 4 m wall to wall with a door every 2 to 4 m, so any
  piece would close the lane to the bots (the Levant's rule keeps 2.6 m clear). The doorways and the lanes' turns are
  the cover there.

Measured (before = `WOW_OLD_SIGHT=1`):

| | Tripoli before → after | Algiers before → after |
|---|---|---|
| Longest standing view along a boulevard pavement | 246 m → 66 m | 246 m → 126 m |
| Mean | 71.8 m → 46.7 m | 41.4 m → 32.5 m |
| New pieces | 6 kiosks, 1 poster column | 12 kiosks, 6 poster columns |
| Crouching gaps (part 2) mean | 14.9 m → 13.4 m | 13.6 m → 12.8 m |

Algiers' 126 m is a shop row where doors line the pavement (M7). Open-ground exposure is unchanged in effect (Tripoli
>12 m 0.5%, Algiers 0.5%). Render cost in the boulevard views (second before/after run, after the footway fix): Tripoli `blvd_kiosk` 502k →
522k primitives, 229 → 249 draw calls; `blvd_column` 464k → 447k, 195 → 179; Algiers `blvd_a` 481k → 481k, 188 → 188;
`blvd_b` 393k → 392k, 207 → 207. The first run gave `blvd_kiosk` 512k → 511k and 241 → 235, so the Tripoli swings
both ways are the run-to-run noise of the moving objects (M5). The pieces are drawn in the ground mesh: no new draw calls.

Screenshots (before left, after right): `world-of-warriors-renders/tripoli/tripoli_phase3_sightlines_before_after.jpg`,
`world-of-warriors-renders/algiers/algiers_phase3_sightlines_before_after.jpg`.

Tests: `run_tests.gd` 762 tests, 0 failed (`test_maghrebi_cover` now also checks the standing view and that no kiosk
or column stands in a house, before a door or on a street's line); `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Kiosks and poster columns on the boulevards | TESTING (cloud), NOT VERIFIED in play or on phone |
| Algiers shop-row pavements (M7) and Casbah stepped lanes (M9) | OPEN (design) |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

## Maghrebi district part 5: the narrow pavements (2026-12-14)

The two longest standing views left after part 4 were in Algiers: the Rampe Louni Arezki (10 m road, pavements
1 to 2.5 m deep) and a shop row whose pavement carries an OpenStreetMap footway. A kiosk needs 3.2 m of pavement
and a poster column 3.2 m too (1.6 m walk kept behind it), so neither fitted there.

Changes (`scenes/maps/styles/maghrebi.gd`):
- A slim poster column (radius 0.42 m, 0.15 m from the kerb, 1 m of pavement kept behind it: a man is 0.64 m
  across) where neither a kiosk nor a column fits. `WOW_OLD_NARROW=1` leaves them out.
- Where a tall piece is due, it is tried before the planter of that spot, and takes its place (a kiosk hides a
  crouching man too); before, the planter took the spot and the kiosk waited for the next.
- Every tall piece's middle keeps 1.5 m from any street's centre line (two slim columns at 1.0 to 1.5 m were
  caught by the test).
- `tools/spot_shots.gd`: Algiers view `ramp_slim`.

Tried and dropped: parking cars along 10 to 12 m streets as well (`CAR_STREET` 12 → 10) changes nothing on these
two stretches (no cars on the ramp's side either way) and adds 378 cars in Tripoli (744 → 1122) and 503 in
Algiers (560 → 1063): too heavy for the phone for no gain.

| | Tripoli before (part 4) | Tripoli after | Algiers before (part 4) | Algiers after |
|---|---|---|---|---|
| Longest standing view along a pavement | 66 m | 63 m | 126 m | 96 m |
| Mean standing view | 46.7 m | 44.1 m | 32.5 m | 31.7 m |
| Longest crouch gap (M7) | 54 m | 54 m | 96 m | 93 m |
| Kiosks / columns / slim columns | 6 / 1 / 0 | 7 / 1 / 0 | 12 / 6 / 0 | 14 / 4 / 2 |

What is left (96 m, Algiers): the ramp's pavement of 1 to 1.5 m beside a wall (from x 206 to 121), where any
piece closes the pavement (one walks the road there), and the shop row (x 46 to 82) with doors every 0.3 to 2.6 m
and a footway on its 2 m pavement. Left by design (M7).

Render cost, `ramp_slim` view (1280x720, llvmpipe): before 219 draw calls, 565.6k primitives; after 218, 563.9k;
185.7 → 196.9 ms, within the box's run-to-run noise (M5). The column is drawn in the ground mesh.

Screenshot (before left, after right): `world-of-warriors-renders/algiers/algiers_phase3_narrow_pavement_before_after.jpg`.

Tests: `run_tests.gd` 762 tests, 0 failed (`test_maghrebi_cover` standing-view limits now 70 m / 110 m); `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Slim poster columns on narrow pavements | TESTING (cloud), NOT VERIFIED in play or on phone |
| Algiers ramp pavement and shop row, 96 m (M7) | OPEN (design: left) |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |
Part 8 (far city leaner): Baghdad city tests 40/40, unit 708/710 (the same 2).

## Maghrebi district part 6: car parks and squares from OpenStreetMap (2026-12-14)

Before this part, OpenStreetMap car parks and squares in Tripoli and Algiers were drawn as the district's sett
ground, with grass tufts and planters on them: the big car park by the Tripoli seafront read as an empty square.

Changes:
- `tools/maps/maghrebi_plazas.py` (new, Python, offline): reads the closed ways and multipolygon outers of the
  city's OpenStreetMap extract (ODbL credit kept) and writes `data/maps/<city>_plazas.json`: car parks
  (`amenity=parking`, surface or untagged, not grass or gravel) and squares (`place=square`,
  `amenity=marketplace`, pedestrian areas with `area=yes`), over 150 m², within 60 m past the play box.
  Tripoli: 2 car parks (9285 and 1653 m²) and Martyrs' Square; Algiers: 16 car parks and 31 squares.
- `scenes/maps/styles/maghrebi.gd`, new section "Squares and car parks": car parks get the shared road asphalt
  in 3 m cells clipped to the lot (street strips cut out, the lot's own aisles kept), white bay lines along
  the mapped service aisles (or in 16 m rows along the longest edge where none is mapped), and about 45% of the
  bays filled with parked cars. Squares keep the setts. Both are kept free of grass. `WOW_OLD_PLAZAS=1` turns
  the part off for before and after shots.
- `scenes/maps/city_map.gd` (shared code, small, gated on the maghrebi style): a `paved_areas` list that the
  grass scatter skips, and the parked-car code moved into one helper so lot bays use the same cars, paint and
  collision as street parking. Lot cars use real models to 12 m, light shapes with shadows to 40 m and light
  shapes without shadows to 110 m.
- `tests/unit/test_maghrebi_cover.gd`: plazas load, at least 250 bays in Tripoli and 50 in Algiers, no bay
  outside its lot, in a building or on a street, and at least a quarter of the bays have a car.
- `tools/spot_shots.gd`: Algiers view `car_park`.

Tried and dropped: two-tone slab paving with a brown band every 12 m on the squares looked worse than the setts
(salmon bands, washed-out patches in Algiers' Place des Martyrs); a plain flat asphalt colour looked fake; oil
stains came out as black squares; lot cars at 70% with real models to 45 m cost 1.63M primitives in one Tripoli
view; drawing light shapes to 160 m cost +190k primitives over 110 m from the air.

Measurements (cloud, 1280x720, software GL, ms noisy; before = `WOW_OLD_PLAZAS=1`):

| View | Draw calls | Primitives | CPU ms |
|---|---|---|---|
| Tripoli square_open (in the car park) | 140 → 224 | 371.1k → 648.5k | 172 → 161.5 |
| Tripoli square_air | 153 → 198 | 366.5k → 433.8k | 258 → 211 |
| Algiers car_park (air) | 151 → 157 | 375.9k → 379.9k | 211 → 209 |
| Algiers martyrs | 254 → 255 | 539.5k → 546.6k | noise |

Server build: Tripoli 316 bays, Algiers 91 bays, about 10,340 m² of car park asphalt in each city.
Cover audit (`tools/cover_exposure.gd`): Tripoli points over 8 m from cover 8.1% → 7.3% (worst 19 → 18 m),
Algiers 7.7% → 7.5% (worst 15 m both); over 12 m and over 20 m unchanged.

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.
Pictures: `world-of-warriors-renders/tripoli/tripoli_phase3_car_park_before_after.jpg`.

| Item | Status |
|---|---|
| Car parks: asphalt, bay lines, parked cars | TESTING (cloud), NOT VERIFIED in play or on phone |
| Squares kept free of grass | TESTING (cloud), NOT VERIFIED in play or on phone |
| Square paving of its own | NOT STARTED (slabs dropped; setts kept) |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

## Maghrebi district part 7: lighter car parks on the low tier (2026-12-14)

Part 6's car parks cost +84 draw calls and +277k primitives in the heaviest Tripoli view (standing in the big
car park). The owner's rule is performance first, so until a shared lower-detail step for the car models lands
(KNOWN_ISSUES M10), the car parks are made lighter:
- All tiers: a car in 30 bays of a hundred (was 45), so server and clients keep the same cars and cover.
- Low tier only (`CityMap._gfx_level() == 0`, `scenes/maps/city_map.gd`, maghrebi lot cars only): real models to
  12 m as before, no lot car shadows, and no lot cars drawn past 50 m (`MaghrebiStyle.LOT_FAR_LOW`; medium and up
  keep 110 m). Street parking is unchanged.

Tried: real models to 6 or 8 m (the nearest car, 4 to 5 m off, was drawn as the light shape: its 10 m square is
measured to its middle) and lot car squares of 20 m on low (same, and saves only 12 draw calls); 70 m on low
(483k primitives); real models off entirely on low (no saving: more light shapes instead).

Measurements (cloud, 1280x720, low tier, software GL; before = no car parks, part 6 = 45% and full range):

| View | Before | Part 6 | Now |
|---|---|---|---|
| Tripoli square_open | 140 dc / 371.1k | 224 dc / 648.5k | 164 dc / 441.2k |
| Tripoli square_air | 153 dc / 366.5k | 198 dc / 433.8k | 166 dc / 370.8k |
| Algiers car_park | 151 dc / 375.9k | 157 dc / 379.9k | 155 dc / 376.6k |
| Algiers martyrs | 254 dc / 539.5k | 255 dc / 546.6k | 243 dc / 530.6k |

Cover audit: Tripoli points over 8 m from cover 7.4% (part 6 7.3%, before 8.1%), worst 18 m; Algiers 7.7%
(same as before), worst 15 m.

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Lighter lot cars on low | TESTING (cloud), NOT VERIFIED on phone |
| Lot cars drawn only to 50 m on low (their collision stays) | OPEN trade-off, see M12 |
| Phone frame time in Tripoli and Algiers | BLOCKED (needs the owner's phone) |

## Maghrebi district part 7b: far car park cars drawn as boxes (2026-12-14)

Part 7 left lot cars on the low tier undrawn past 50 m while they still stopped shots and men (M12), and on
every tier past 110 m. Now each lot car past its light shape's range is drawn to the streets' `car_far` (160 m)
as two boxes, body and cabin, painted by its instance colour (`MaghrebiStyle.far_car`: 20 triangles against the
light shape's 1600, no shadow), in 60 m squares (in 20 m squares they cost 40 more draw calls from inside
Tripoli's car park).

Measurements (cloud, 1280x720, software GL; before = no car parks, `WOW_OLD_PLAZAS=1`):

| View | Low: before | Low: part 7 | Low: now | Medium: before | Medium: now |
|---|---|---|---|---|---|
| Tripoli square_open | 140 dc / 371.1k | 164 dc / 441.2k | 170 dc / 442.4k | 212 dc / 530.4k | 245 dc / 667.2k |
| Tripoli square_air | 153 dc / 366.5k | 166 dc / 370.8k | 169 dc / 364.0k | 233 dc / 489.9k | 241 dc / 506.2k |

All views stay under the 380 draw-call street-view target.

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Far car park cars drawn as boxes | TESTING (cloud), NOT VERIFIED on phone |

## Maghrebi district part 8: the squares' own paving (2026-12-14)

The OpenStreetMap squares (part 6: Algiers' Place des Martyrs, its markets and the Casbah's little paved places,
Tripoli's Martyrs' Square where it reaches the play box) were the same small setts as every lane. They are now
laid in large worn stone slabs (`large_sandstone_blocks_01`, already in the project, 3 m tile, light tint), cut
to each square the way the car parks are (streets cut out, the square's own footways kept under it), at the car
parks' height. `WOW_OLD_SQUARES=1` leaves the setts. Part 6's hand-drawn two-tone slabs were worse than the
setts; the scanned stone is not.

The car parks' and squares' flat ground no longer casts a shadow (never seen, a draw call in each shadow pass).

Measurements (cloud, 1280x720, low tier, software GL; draw calls varied by up to 16 between two runs of the
same build, so each side is the mean of two runs):

| View | Before (setts) | After (slabs) |
|---|---|---|
| Algiers martyrs | 234 dc / 521k | 233 dc / 517k |
| Algiers martyrs2 | 185 dc / 437k | 192 dc / 441k |
| Algiers martyrs3 | 222 dc / 468k | 226 dc / 471k |

Seen: the slabs read as a paved square from standing height; where a square meets a sett lane the edge is a
straight line with no kerb (M13).

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Square paving (slabs) | TESTING (cloud), NOT VERIFIED in play or on phone |
| Square edges (M13) | OPEN (look) |
| Phone frame time | BLOCKED (needs the owner's phone) |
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

## Maghrebi district part 9: border stones round the squares (2026-12-14)

Part 8's paved squares met the sett lanes in a bare straight cut (M13). Each square now has a low border stone
(0.32 m wide, 4 cm over its paving, grey stone, in runs of up to 4 m with a joint between) just inside its edge.
It is broken where a street or footway crosses the edge, and left out where the square meets another square or a
car park. A first try kerbed every edge: two squares side by side in Place des Martyrs got two parallel kerbs in
the middle of the paving, which read as planks lying on the ground. Drawn with the district's furniture (no
collision; a man steps over 10 cm).

Measurements (cloud, 1280x720, low tier, software GL; mean of two runs; noise up to 16 dc):

| View | Slabs (part 8) | With border stones |
|---|---|---|
| Algiers martyrs | 233 dc / 517k | 247 dc / 530k |
| Algiers martyrs2 | 192 dc / 441k | 198 dc / 444k |
| Algiers martyrs3 | 226 dc / 471k | 237 dc / 479k |

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Border stones round the squares | TESTING (cloud), NOT VERIFIED in play or on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 10: leaves on the street trees' crowns (2026-12-14)

The street trees along Tripoli's and Algiers' boulevards had crowns of plain smooth green (M6). The crowns now
carry a leaf texture (assets/textures/neem_leaves, made by the project's own tools/assets/hijazi_leaf_texture.py,
no licence question) in the seafront material they were already drawn with: vertex alpha 0.3 marks a crown, and the
shader projects the leaves three ways blended by the crown's smooth normal (one plane smeared them across a
triangle). The crown keeps its own colour; the texture brightens and darkens it about the texture's mean, which the
shader reads from the texture's own 1x1 mip. A first try used a mean measured from the file in linear colour: the
software GL here returns these textures undecoded, so every pixel came out 2-4x the mean and the crowns turned flat
bright green (M14 records the same mismatch on the older sets). No relief map on the leaves. The small palms in the
open planters use the same colours, so they take the texture too (not looked at closely). No new meshes or draws.

Measurements (cloud, 1280x720, low tier, software GL; noise up to 16 dc):

| View | Before | After |
|---|---|---|
| Tripoli blvd_kiosk | 248 dc / 520k | 236 dc / 504k |
| Tripoli blvd_column | 187 dc / 456k | 195 dc / 465k |
| Algiers blvd_a | 202 dc / 493k | 202 dc / 493k |
| Algiers blvd_b | 208 dc / 393k | 208 dc / 393k |

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Leaf texture on the boulevard trees' crowns | TESTING (cloud), NOT VERIFIED in play or on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 11: the same seafront on any GPU (2026-12-14)

Part 10 found that this software GL returns the seafront's compressed textures undecoded (M14). The seafront
shader set each set's detail against a mean measured in linear colour, so in the cloud every set came out 2.3 to
2.5 times its colour and nearly flat (the paving's detail clamped away), while a phone whose GPU decodes the
textures would draw the same streets at about 1x: darker than every cloud picture the owner chose from. An offline
model of the shader over the four textures gives: cloud 2.50 / 2.30 / 2.48 / 2.50, decoding GPU 1.00 / 1.04 /
1.02 / 1.02 (paving, stone, rock, wood). Now each set takes its mean from its own 1x1 mip (as the leaves in part 10),
and a per-set gain (`tone`, 2.5 / 2.3 / 2.45 / 2.5) keeps the cloud pictures' brightness. On the cloud renderer
nothing visible changes (mean pixel difference 0.03 to 0.31 of 255 over six views); on a GPU that decodes, the
seafront should now match the pictures. Not verifiable here: NOT VERIFIED on phone.

Measurements (cloud, 1280x720, low tier, software GL; noise up to 16 dc): no geometry change.

| View | Before | After |
|---|---|---|
| Tripoli corniche | 250 dc / 470k | 269 dc / 500k |
| Tripoli corniche_sea | 257 dc / 486k | 244 dc / 481k |
| Tripoli blvd_kiosk | 252 dc / 521k | 232 dc / 502k |
| Algiers blvd_a | 201 dc / 499k | 194 dc / 485k |
| Algiers martyrs | 245 dc / 529k | 257 dc / 539k |

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Seafront sets' own mean and brightness gain | TESTING (cloud), NOT VERIFIED on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 12: leaves on the planters' shrubs (2026-12-14)

The clipped shrubs in the concrete planters on the corniche, the boulevards and the open ground (cover pieces,
part of phase 3's cover work) were smooth plain green, the largest flat surface a player crouching behind one sees.
They now take the same leaf texture as the street trees (part 10): `SHRUB` carries the leaves' vertex alpha 0.3.
One constant; no new meshes or draws.

Measurements (cloud, 1280x720, low tier, software GL; noise up to 16 dc):

| View | Before | After |
|---|---|---|
| Tripoli blvd_kiosk | 232 dc / 502k | 244 dc / 513k |
| Tripoli blvd_column | 195 dc / 465k | 179 dc / 447k |
| Tripoli corniche | 269 dc / 500k | 249 dc / 470k |
| Tripoli corniche_sea | 244 dc / 481k | 249 dc / 477k |

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Leaf texture on the planters' shrubs | TESTING (cloud), NOT VERIFIED in play or on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 13: the squares' young palms as real palms (2026-12-14)

Two in three planters on Tripoli's and Algiers' open squares and corniche grew a young palm drawn as seven flat
fronds on a dark pole; against the bright sky it read as a black star (M15). Where the street palms' date palm
models are present, each is now one of those models at 0.36 to 0.42 of its size (about 4 to 4.7 m), turned by its
place (38 in Tripoli). The street palms are no longer drawn in `CityMap._street_props` for the maghrebi style: they
wait (meta `palms_pending`) and `MaghrebiStyle.seafront` draws them with the young palms in the same multimeshes.
A first try gave the young palms multimeshes of their own: +40 draw calls on the corniche, dropped.
`WOW_OLD_PALMS=1` draws the old palm, for before and after. Shared file touched: `scenes/maps/city_map.gd`, one
branch for the maghrebi style only.

Measurements (cloud, 1280x720, low tier, software GL; noise up to 16 dc):

| View | Before | After |
|---|---|---|
| Tripoli corniche_sea | 249 dc / 478k | 252 dc / 482k |
| Tripoli corniche | 250 dc / 470k | 250 dc / 473k |
| Tripoli corniche_side | 214 dc / 445k | 218 dc / 452k |
| Tripoli blvd_kiosk | 244 dc / 513k | 247 dc / 518k |
| Tripoli square_open (mean of two) | 175 dc / 447k | 191 dc / 454k |
| Tripoli square_air (mean of two) | 176 dc / 371k | 181 dc / 373k |
| Algiers martyrs (8 young palms) | 257 dc / 539k | 261 dc / 550k |
| Algiers blvd_a | 202 dc / 493k | 202 dc / 495k |

Tests: `run_tests.gd` 762 tests, 0 failed; `run_city_tests.gd` 549 checks, 0 failed.

| Item | Status |
|---|---|
| Young palms as the date palm models | TESTING (cloud), NOT VERIFIED in play or on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 14: round kiosks in the squares (2026-12-14)

OpenStreetMap has a few small round buildings standing alone in Algiers' squares, tagged only `building=yes`
(checked in the owner's extract). Drawn as houses they were blank white towers 7.6 m high with a painted base, the
biggest one in Place des Martyrs where players land. `MaghrebiStyle.landmark` now takes any round footprint (12 or
more corners, every corner within 15% of the mean radius) under 16 m2 with no other building within 1.2 m and
draws it as a round poster kiosk of the French-era squares: a stone plinth, a drum in dark green paint with two
rows of faded posters (one side in four bare paper), a cornice and a shallow green dome, 3.6 m high. It stays solid
(a 16-sided drum to 2.6 m, its height 3.6 m to the game). It is drawn into the seafront's ground chunks: no draws
of its own. Two in Algiers, none in Tripoli (its round footprints have 8 to 10 corners and are bigger). The 21
round footprints packed together by the Casbah touch one another (a roof's domes, by their layout) and stay as
they were. `WOW_OLD_KIOSKS=1` draws the old house. New spot view `round_shaft` (Algiers).

Measurements (cloud, 1280x720, low tier, software GL; noise up to 16 dc):

| View | Before | After |
|---|---|---|
| Algiers round_shaft | 210 dc / 415k | 210 dc / 416k |
| Algiers martyrs | 257 dc / 539k | 249 dc / 536k |
| Algiers martyrs2 | 210 dc / 458k | 211 dc / 463k |
| Algiers martyrs3 | 249 dc / 491k | 237 dc / 482k |

Tests: unit 762, 0 failed; city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Round kiosks for small lone round buildings | TESTING (cloud), NOT VERIFIED in play or on phone |
| Phone frame time | BLOCKED (needs the owner's phone) |

## Maghrebi district part 15: louvred window shutters (2026-12-14)

Tripoli's and Algiers' windows had two flat painted planks with three lines down them as shutters, always
shut, on two windows in three, each window a different colour from the next. The houses of both cities have
wooden persiennes: fixed slanted slats in a frame, in one paint for the house, often folded back open
against the wall. Now (`MaghrebiStyle.shutters`, from `CityMap._window_dress`, maghrebi only):

- One project-made 1k atlas (`tools/assets/maghrebi_shutter_texture.py` →
  `assets/textures/maghrebi_shutter/`, diffuse and roughness): the style's four shutter paints, each a pair of
  louvred leaves (stiles, rails, slats lit on top and dark in their slits), sun-worn at the edges and foot.
  Drawn through the openings shader's existing shutter panel (its UV in the vertex colour), no shader change.
- A house's shutters take its door's paint (the same pick as `_door_leaf`), so a house reads as one.
- Of ten windows: 4 shut, 3 with both leaves folded back flat against the wall beside the surround, 2 with
  one leaf open, 1 with the old iron bars. Lit windows at night keep none, as before.
- Two quads a window where the planks were ten.
- `WOW_OLD_SHUTTERS=1` draws the old planks.

The texture's paints are the vertex colours' numbers byte for byte: this compatibility renderer (the phone's
too) reads textures as stored, as it reads vertex colours (measured in a small test scene, see M14b); a first
atlas converted to sRGB came out pale mint, three times too light.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16):

| View | Before (WOW_OLD_SHUTTERS) | After |
|---|---|---|
| Tripoli decumanus | 144 dc / 464k | 140 dc / 447k |
| Tripoli shatt | 195 dc / 300k | 195 dc / 300k |
| Tripoli corniche_side | 221 dc / 460k | 218 dc / 452k |
| Tripoli blvd_kiosk | 259 dc / 534k | 247 dc / 516k |
| Algiers blvd_a | 202 dc / 496k | 194 dc / 480k |
| Algiers street_lane | 180 dc / 506k | 180 dc / 499k |
| Algiers martyrs3 | 241 dc / 485k | 241 dc / 481k |
| Algiers rampe | 229 dc / 585k | 229 dc / 569k |

Tests: unit 764 tests, 0 failed assertions, EXIT 0 (with the new `test_maghrebi_shutters`); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Louvred shutters in the house's paint, some open | TESTING (cloud), NOT VERIFIED on phone |
| M14b: the phone reads textures as the cloud does | NOT VERIFIED (needs the owner's phone) |

## Maghrebi district part 16: street trees (2026-12-14)

The trees along the boulevards and the corniche (`MaghrebiStyle._street_tree`, drawn into the seafront's ground
chunks, no collision) were three big eight-sided lumps of leaves on a trunk drawn nearly black (flat-shaded,
dark bark): from the street they read as toy trees. Now a crown of twelve smaller six-sided clumps in a squat
dome (an outer ring low, an inner ring higher, one on top) with their normals out from the crown's middle so it
is lit as one mass, lighter high in the crown and darker low; three limbs from the fork to its underside; the
trunk and limbs a weathered grey-brown, each corner's normal out from its axis (lit round). Drawn only, as
before; no new draws. `WOW_OLD_TREES=1` draws the old tree. The planters' shrubs and the young palms keep theirs.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16):

| View | Before (WOW_OLD_TREES) | After |
|---|---|---|
| Algiers victory | 188 dc / 369k | 188 dc / 372k |
| Algiers blvd_a | 194 dc / 480k | 194-198 dc / 490-497k |
| Algiers martyrs | 257 dc / 547k | 237-241 dc / 535-536k |
| Algiers martyrs3 | 237 dc / 479k | 229-241 dc / 475-487k |
| Tripoli corniche | 257 dc / 487k | 253 dc / 485k |
| Tripoli corniche_sea | 259 dc / 495k | 252 dc / 483k |
| Tripoli blvd_kiosk | 251 dc / 523k | 254 dc / 530k |
| Tripoli blvd_column | 196 dc / 459k | 211 dc / 484k |

About 200 triangles a tree where there were 130.

Tests: unit 764, 0 failed; city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Street tree crowns and bark | TESTING (cloud), NOT VERIFIED on phone |


## Maghrebi district part 17: car roads kept clear (2026-12-14)

The Algiers spot view on Ahmed Bouzrima Street (a 7 m two-lane road with pavements in OpenStreetMap) showed
only a white wall: three OpenStreetMap houses are drawn across the road for 34 m of it. The same in the rest of
both maps: 9 houses in Algiers and 15 houses and sheds in Tripoli have 3-18 m of a car road's middle inside
them, so the road is blocked in-game for a player, a bot's route and a car. Now `MaghrebiStyle.clear_roads`
drops them from the map's buildings at load (first thing in `prepare`, on the server and the players alike):
an unnamed house or commercial block with more than `ROAD_THROUGH` (3 m) of a car road's middle inside. A gate
(Bab Jdid), a mosque, a public or a named building stays; footways, steps, service lanes and walks are not
counted (OpenStreetMap draws them through passages). The map files are unchanged; `WOW_OLD_ROADS=1` builds every
building as before. Costs about 90-115 ms of the map's build.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16):

| View | Before | After |
|---|---|---|
| Algiers bouzrima | 146 dc / 533k (a wall) | 199 dc / 589k (the street open) |
| Algiers martyrs | 249 dc / 545k | 241 dc / 536k |
| Algiers victory | 188 dc / 372k | 188 dc / 372k |
| Tripoli road_a (new view) | 202 dc / 546k | 189 dc / 537k |
| Tripoli decumanus | 140 dc / 451k | 144 dc / 457k |
| Tripoli blvd_kiosk | 239 dc / 512k | 239 dc / 512k |

The bouzrima view's rise is the street seen at last (it looked at one wall before).

A file-level count of the other districts' maps with the same rule (their styles may already handle it at load):
Cairo 308, Damascus 81, Riyadh 33, Beirut 25, Amman 9, Dubai 3; Baghdad, Jeddah, Khartoum, Deira, Abu Dhabi 0.

| Item | Status |
|---|---|
| Car roads clear of houses (Tripoli, Algiers) | TESTING (cloud), NOT VERIFIED on phone |
| Same check in the other districts | NOT STARTED (their agents / the lead) |

Tests: unit 766, 0 failed (new `test_maghrebi_roads`, 2 tests); city 549 checks, 0 failed.

## Maghrebi district part 18: the Casbah's overhangs on timber logs (2026-12-14)

Algiers' Casbah and Tripoli's medina were flat-walled lanes: in both the floors over the ground floor stand out
over the lane on rows of round timber logs (thuya, the Casbah's kbou), so a lane's houses lean in toward each
other. Now `MaghrebiStyle.plan_juts` (end of `prepare`, once, before the buildings and facades) picks the walls:
a whitewashed house of two floors or more in the fighting area, a wall 3-16 m long facing a lane 2.4-6 m
across (another house's wall that near, at three points along it), nothing standing against it; about 60 in
100 of those stand out 0.45-0.7 m (never more than a fifth of the lane). `MaghrebiStyle.juts` draws each as a
solid box with the house's own walls (its plaster, collision: it stops shots) from the first floor's foot to
the roof, 0.3 m in from each corner; `CityMap._facade` puts that wall's upper windows on its face
(`jut_at`) and `MaghrebiStyle.kbou` draws the logs with the facade (near only): one every 0.36 m, out a
little past the face, every third one a shorter second course; whitewashed on two houses in three, bare thuya on
the third. A house one can go up into stands out on its door's wall only (the others' upstairs windows are
open through them). Algiers 460 walls, Tripoli 239. `WOW_OLD_JUT=1`: none. New views: Algiers `casbah_lane`,
Tripoli `medina_lane`.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16):

| View | Before | After |
|---|---|---|
| Algiers casbah_lane (new) | 139 dc / 523k | 127-139 dc / 549-552k |
| Algiers bouzrima | 192 dc / 580k | 192 dc / 596k |
| Algiers martyrs | 265 dc / 562k | 257 dc / 554k |
| Algiers victory | 188 dc / 372k | 188 dc / 374k |
| Tripoli medina_lane (new) | 179 dc / 458k | 164 dc / 450k |
| Tripoli road_a | 206 dc / 553k | 202 dc / 558k |
| Tripoli decumanus | 156 dc / 468k | 140 dc / 460k |

(With the logs in the houses' own meshes, drawn at every distance, the Casbah lane was 670k: they are with
the facades, near only.)

Tests: unit 768, 0 failed (new `test_maghrebi_juts`, 2 tests); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Casbah and medina overhangs with timber logs | TESTING (cloud), NOT VERIFIED on phone |

## Maghrebi district part 19: the Casbah's logs read as a ceiling, not a stair (2026-12-14)

Part 18's logs under the standing-out floors were an even row of pale round logs with the pale underside of the
floor between them, so from the lane a whitewashed overhang read as a stair going up the wall (KNOWN_ISSUES
M20). `MaghrebiStyle.kbou` now draws a board ceiling under the floor (`_board`, one quad, 12 mm under it:
dark wood on the bare-thuya houses, a shadowed grey on the whitewashed ones), and under it the logs packed
closer (every 0.22-0.31 m, uneven) each its own thickness (r 0.062-0.086 m), length (0.04-0.14 m past the
face), a few mm of sag and of turn at its end; one in seven has a shorter second-course log under it. Each
log is drawn as its lower half only (the boards hide the rest; `_half_log`, a lid `_lid` on the bit past the
face, a half end `_half_cap`), so the denser row costs about what part 18's did. `WOW_OLD_KBOU=1`: part 18's
logs (no boards).

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16, primitives about 10k):

| View | Before (part 18 logs) | After |
|---|---|---|
| Algiers casbah_lane | 135 dc / 558k | 128-147 dc / 548-558k |
| Algiers bouzrima | 191 dc / 596k | 176-196 dc / 577-603k |
| Algiers martyrs | 249 dc / 545k | 249-261 dc / 545-561k |
| Algiers victory | 188 dc / 374k | 188 dc / 374k |
| Tripoli medina_lane | 172 dc / 459k | 164-168 dc / 449-456k |
| Tripoli road_a | 210 dc / 561k | 194-202 dc / 543-552k |
| Tripoli decumanus | 148 dc / 469k | 140-148 dc / 459-468k |
| Tripoli blvd_kiosk | 262 dc / 540k | 247-255 dc / 523-531k |

Render: `renders/algiers/algiers_phase3_kbou_ceiling_before_after.jpg` (the Casbah lane, before left).

Tests: unit 769, 0 failed (new `test_logs_uneven_under_dark_boards`); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Casbah logs under a board ceiling, uneven | TESTING (cloud), NOT VERIFIED on phone |

## Maghrebi district part 20: what hangs on a wall goes round its overhang (2026-12-14)

On a wall that stands out from the first floor up (parts 18-19), the street dressing on it (`MaghrebiStyle.wall_extra`)
was still placed on the old wall line, so it ran up inside the overhang: a drainpipe from the ground to the
roof, the electricity cable along the wall at up to 3.3 m and the iron lanterns at up to 3.4 m disappeared into
it, and a wire across the lane started inside it. `CityMap._facade` now passes the wall's jut and floor height
to `wall_extra`. On such a wall, under the overhang's span (`_under_jut`):
- the cable along the wall runs under the logs (at most 0.35 m under the first floor's foot);
- a drainpipe goes up the wall to under the logs, bends out past them (the swan neck) and up the overhang's
  face to the roof's edge (`_pipe_jut`);
- a lantern hangs on the overhang's face, 0.45 m above its foot, and its wire across the lane starts there.
`WOW_OLD_PIPES=1`: as part 19.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16, primitives about 10k):

| View | Before | After |
|---|---|---|
| Algiers casbah_lane | 142 dc / 569k | 137 dc / 560k |
| Algiers bouzrima | 192 dc / 596k | 192 dc / 596k |
| Algiers martyrs | 245 dc / 544k | 249 dc / 545k |
| Algiers victory | 188 dc / 374k | 188 dc / 374k |
| Tripoli medina_lane | 168 dc / 456k | 180 dc / 467k |
| Tripoli road_a | 214 dc / 568k | 210 dc / 561k |
| Tripoli decumanus | 146 dc / 473k | 164 dc / 486k |
| Tripoli blvd_kiosk | 251 dc / 529k | 257 dc / 543k |

(Only a few pipes and lanterns change place; the differences are the run-to-run noise.)

Render: `renders/algiers/algiers_tripoli_phase3_overhang_pipes_before_after.jpg` (top: Casbah lane, the pipe
up the overhang's face and the cable under the logs; bottom: Tripoli medina lane, the lantern on the overhang;
before left).

Tests: unit 770, 0 failed (new `test_a_drainpipe_goes_round_it`); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Pipes, cable and lanterns go round the overhangs | TESTING (cloud), NOT VERIFIED on phone |

## Maghrebi district part 21: the squares paved in grey stone, not sand (2026-12-14)

Algiers' Place des Martyrs read as a yellow desert: part 8's large slabs (the sandstone set, tinted warm, with drifted
sand over it) are yellow-brown, and the footpaths OpenStreetMap draws across the square cut strips out of it
down to the bare sand, with whole three-metre cells left out where a strip would have left a hole. Now:
- the slabs are tinted to a warm light grey limestone (`SQUARE_GREY`; the set's mean colour's blue 0.79 of its
  red, was 0.44), a little darker so it is not blown out in the sun, with less sand (`SQUARE_SAND` 0.05, was 0.15);
- a square is cut by its car roads only (`_car_segments`: not THROUGH_KINDS), and a cell a strip would hole is
  laid whole. Car parks are as before.
`WOW_OLD_SQUARE_TONE=1`: part 8's squares.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16, primitives about 10k):

| View | Before | After |
|---|---|---|
| Algiers martyrs | 253 dc / 553k | 261 dc / 561k |
| Algiers martyrs2 | 212 dc / 488k | 204 dc / 479k |
| Algiers martyrs3 | 237 dc / 486k | 241 dc / 493k |
| Algiers bouzrima | 184 dc / 587k | 172 dc / 577k |
| Algiers casbah_lane | 131 dc / 559k | 139 dc / 562k |
| Algiers victory | 188 dc / 374k | 188 dc / 374k |
| Tripoli square_open | 186 dc / 469k | 179 dc / 455k |
| Tripoli decumanus | 144 dc / 466k | 148 dc / 468k |
| Tripoli blvd_kiosk | 243 dc / 521k | 223 dc / 496k |
| Tripoli road_a | 214 dc / 568k | 194 dc / 543k |
| Tripoli medina_lane | 175 dc / 465k | 180 dc / 467k |

Render: `renders/algiers/algiers_phase3_square_paving_before_after.jpg` (Place des Martyrs from two sides, before
left).

Tests: unit 772, 0 failed (new `test_maghrebi_squares`, 2 tests); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Squares in grey stone, not cut by footpaths | TESTING (cloud), NOT VERIFIED on phone |


## Maghrebi district part 22: the mapped lawns drawn as green beds (2026-12-14)

After part 21, Place des Martyrs still had strips of bare sand along and between its five pieces. They were not
footpaths (paving the footpaths by the big squares in their slabs, tried first, changed no pixel in any view and was
taken back): they are OpenStreetMap's lawns (`grounds` of kind `grass`), which no code drew, so they showed the
district's sand with a few tufts.

- `MaghrebiStyle._grass_beds` (called from `seafront`, after the boulevards and the promenade): every mapped lawn of
  6 m² or more in reach is laid on a 1.5 m grid as dark planted earth (`dirt` set tinted green, `BED_TINT`,
  `BED_Y` 0.055 m: over the pavements 0.045 and promenade 0.05, under the squares 0.065), cut by every street's
  strip (an asphalt street's with its pavements) and by the promenade and boulevard paving (`_paved`, recorded
  as they are laid), and left out under a square, a building or the water;
- a low stone edge round each bed (`_bed_edge`: 0.13 m high, 0.22 m wide, runs of up to 4 m, broken where a
  street, a pavement or a square meets it), drawn in the dressing's own meshes;
- the earth in 480 m pieces (`BED_CHUNK`): 8 meshes in all of Algiers, 2 in Tripoli (in 120 m pieces a view
  had 10-19 more draw calls). Visual only: no collision (a man's feet are 5 cm into the grass), the footstep
  sound there was already grass.
`WOW_OLD_BEDS=1`: not drawn. Algiers 76,570 m² of beds and 8.1 km of edge; Tripoli 11,930 m² and 590 m.

Measurements (cloud, 1280x720, low tier, software GL; draw-call noise up to 16, primitives about 10-25k):

| View | Before | After |
|---|---|---|
| Algiers martyrs | 253 dc / 552k | 250-258 dc / 560-568k |
| Algiers martyrs2 | 204 dc / 479k | 208-216 dc / 495-504k |
| Algiers martyrs3 | 241 dc / 494k | 247-259 dc / 508-524k |
| Algiers martyrs_air (new view) | 185 dc / 433k | 201-208 dc / 471-473k |
| Algiers victory | 188 dc / 374k | 198 dc / 391k |
| Algiers bouzrima | 176 dc / 578k | 195 dc / 603k |
| Algiers casbah_lane | 132 dc / 553k | 147 dc / 571k |
| Tripoli blvd_kiosk | 246 dc / 523k | 259 dc / 533k |
| Tripoli square_open | 179 dc / 455k | 179 dc / 455k |
| Tripoli decumanus | 140 dc / 459k | 143 dc / 461k |
| Tripoli road_a | 214 dc / 567k | 204 dc / 553k |
| Tripoli medina_lane | 172 dc / 458k | 151 dc / 433k |

The beds' earth is at most 8 draw calls anywhere (usually 2-4 in a view); the rest of the spread is the noise.
All views stay under the 380 street-view target.

Render: `renders/algiers/algiers_tripoli_phase3_grass_beds_before_after.jpg` (before left).
New spot view `martyrs_air` (tools/spot_shots.gd): Place des Martyrs from 60 m up.

Tests: unit 773, 0 failed (new `test_maghrebi_squares.test_the_mapped_lawns_are_beds`); city 549 checks, 0 failed.

| Item | Status |
|---|---|
| Mapped lawns drawn as green beds with a stone edge | TESTING (cloud), NOT VERIFIED on phone |
