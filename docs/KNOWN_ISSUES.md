# Known issues (2026-12-14)

Sources: the owner's reports from his phone (Dec 13-14, relayed), the code (HEAD `6084f260` + uncommitted
plane-hold work), `docs/*.md`, `reports/gulf_modern-part12.md`. A grep for `TODO|FIXME|HACK|XXX` in
`autoload/ core/ scenes/ env/ ui/` found **none**: open items live in the docs, not in code comments.
Note: a `docs/KNOWN_ISSUES.md` with a Gulf-modern section exists on branch `district/gulf_modern` only
(`reports/gulf_modern-part12.md`); it is not on this branch.

Status words: OPEN, FIX IN PROGRESS, FIX COMMITTED (code changed; result NOT VERIFIED on the phone).

## A. Reported by the owner on his phone (Dec 13-14)

| # | Issue | Status | What the code/docs show |
|---|---|---|---|
| A1 | **Stutter in Dubai and most cities** | OPEN (partial fixes committed) | Dec 13 commits: Dubai/Deira shop shutters were one multimesh over the whole district (540k tris a night frame in Deira, 240k in Bur Dubai) → drawn per 128 m square to 150 m (`22:10`), then per 48 m cell to 80 m (`2b2c1593`); far/behind-camera bodies posed less (60 bodies 11-13 → 3.7-6.2 ms, cloud CPU, `30de25ed`). No phone measurement since; causes of hitches on the phone not measured (see PERFORMANCE_REPORT.md §7). NOT VERIFIED |
| A2 | **Some houses visible from inside** | FIX COMMITTED, NOT VERIFIED on phone | Third-person camera stopped short of house footprints (`NetPlayer.tpp_reach`, `HOUSE_MARGIN`; comment cites the owner's Dec 13 report and `tools/tpp_wall_check.gd`: Damascus 17 of 5,616 views); first-person eye kept out of walls (`2b2c1593`: eyes inside a house Dubai 1,415 → 0, Cairo 1,914 → 0, Riyadh 2,005 → 0 in the tool). Open-house wall faces may still show from some angles (DECISIONS 2026-11-27 entries) |
| A3 | **Loot not appearing in battle mode** | FIX IN PROGRESS, NOT VERIFIED on phone | v14 started in a team match where nothing lies on the ground → battle made the lobby default (`30de25ed`); street loot spread over the whole area; last-out plane point moved inside the area (the player landed 120 m from the nearest loot); street places 320 → 600; gold minimap dots (`2b2c1593`) |
| A4 | **Loot button missing on killed players** (death crates) | FIX IN PROGRESS, NOT VERIFIED on phone | Crate items are taken via use/nearby list, not walk-over (`range.gd` `_by_a_crate`, `use_context`, `pickups_in_reach` — reach 2 m, height ±1.5 m, crate itself excluded). The fix is not in HEAD; the uncommitted diff in this copy concerns the plane hold, not the crate |
| A5 | **Lobby screen looks primitive** | OPEN | Many PUBG-style UI commits Dec 12-14 (`scenes/main_menu/main_menu.gd`, `lobby_stage.gd`, `ui/*`); all UI built in code, no art-directed layout files |
| A6 | **Graphics rated 2/10** (Dec 14; 4/10 on Dec 13 per code comments) | OPEN | Phones run Compatibility (no engine GI/SSAO/SSR/volumetrics); default tier Medium with no AO on phones; 10 low-detail weapon models; low-poly soldier; procedural buildings; Forward+ never seen on a real GPU (GRAPHICS_PIPELINE.md) |

## B. Licences and credits (release blocker)

| # | Issue | Evidence |
|---|---|---|
| B1 | FIXED 2026-12-14 (NOT VERIFIED in a build): NIMR moved out of the Rocketbox/MIT row into a new "Soldier and gear (Sketchfab)" section as DanlyVostok, CC BY 4.0; the generator skips `nimr`; `assets/characters/nimr/license.txt` added. Its exact Sketchfab page link is still unknown (the FBX carries no metadata): the owner can send it | `CREDITS.md`, `tools/assets/make_credits.py` |
| B2 | FIXED 2026-12-14: LMG (DJMaesen), backpack (DanlyVostok), knee pads (RivierKlee) and the transport plane (Dave Love) added to `CREDITS.md` from each glb's own embedded author/licence/source; `license.txt` beside each | `CREDITS.md`; glb `asset.extras` |
| B3 | CC0 sources not recorded in `CREDITS.md` (not legally required, but provenance): Classic Weapons Pack (Stein Games), grenade models ("Guns & Explosives", 3dmodelscc0; no licence file in `assets/weapons/grenades/`); the catalog's `pack` field names "Ultimate Gun Pack - Quaternius", which does not match the models on disk | `docs/ASSETS.md` line 162; `scenes/range/grenade_model.gd` line 10; `data/weapons/catalog.json` |
| B4 | OpenStreetMap/Microsoft footprints data under ODbL: attribution present; share-alike obligations for derived databases (`data/maps/*.json`) not reviewed | `CREDITS.md` |
| B5 | No in-game credits screen exists: CC BY 4.0 asks for attribution where users see the work, and `CREDITS.md` itself says "and in the in-game credits screen". Only the map's ODbL line shows (pause panel). IMPLEMENTED 2026-12-14: Settings → General → Credits (`ui/credits_view.gd`, `data/credits.json`); NOT VERIFIED on phone | grep of `scenes/`, `ui/` for a credits screen: none |
| B6 | War mode: Dubai (Al Fahidi), Riyadh Al-Olaya and Jeddah Al-Hamra have 3 distinct chapter places, Deira 4; the later chapters there are fought at the last place again | `tools/war_landmarks_probe.gd` |
| B7 | Paved districts: tufts now grow only along the walls and in mapped parks, but the footsteps' grass patches (RoadGrid noise) still cover the open paving, so a step in a bare square can sound like grass | `scenes/range/road_grid.gd` |

## C. Security and fairness

| # | Issue | Where |
|---|---|---|
| C1 | Client-declared `NetInput.TOUCH` gives 35% less kick and 20% less spread (`TOUCH_KICK 0.65`, `TOUCH_SPREAD 0.8`); a modified PC client can claim it | `core/net/net_input.gd`, `net_player.gd` ~584, ~2063 |
| C2 | No authentication, accounts or transport encryption (ENet, no DTLS); identity = peer id | `range.gd` `_start_server`, `_start_client` |
| C3 | Progression, XP totals and challenge state stored on the device (checksum ≠ tamper-proof); challenge file editable (known gap Dec 11) | `core/save_service.gd`, `GameState._challenge_data`, `PROGRESS.md` 2026-12-11 |
| C4 | Lag-compensation rewind chosen by the client within 30 ticks; no aim turn-rate check; aim assist client-side | `range.gd` `MAX_REWIND_TICKS`, `_aim_assist` |
| C5 | No official server running (`servers.json` `"host": ""`): every match is the device's own listen server with bots | `data/online/servers.json`, `core/net/official_servers.gd` |

## D. Platforms and builds

| # | Issue |
|---|---|
| D1 | No Windows/macOS export preset; PC client never exported (PLATFORM_COMPATIBILITY.md) |
| D2 | iOS never run on a device; needs macOS + Xcode + Apple Developer account (owner); not buildable from the Linux cloud machine |
| D3 | `export_presets.cfg` is git-ignored: the iOS / Android Play / emulator presets exist only on the owner's Mac (not reproducible from the repo) |
| D4 | Leaving the app mid-match (calls, backgrounding) handled since Dec 24 (`scenes/range/app_pause.gd`): alone with bots the match waits, online the player stands still with the mic off. Checked on the build machine only; on a phone, with a real call, NOT VERIFIED |
| D5 | Forward+ desktop path only seen on software Vulkan (lavapipe); colour/haze tuning may be wrong on real GPUs |
| D6 | Package size: APK 404 MB / AAB 504 MB / iOS pck 566 MB (docs) |

## E. Performance (see PERFORMANCE_REPORT.md)

| # | Issue |
|---|---|
| E1 | Phone well under 30 fps in larger matches (e.g. 10v10 14-17 fps, Nov 1); no figure for v12-v14 builds |
| E2 | Phone hosts the server in bot matches (6.8 ms/frame at 8 players, Nov 16); battles allow 60 bodies on a device |
| E3 | Memory 2.2 GB PSS in a 100-player match (Nov 8) |
| E4 | Thermal slowdown 16 → 8 fps over successive rounds (Nov) |
| E5 | One LOD per 100 m chunk: the player's own chunk always full detail; Abu Dhabi windows 10.5 M tris at full detail (gulf report) |
| E6 | Townspeople judder (15.8% irregular steps on a host, Nov 16) — current status NOT VERIFIED |
| E7 | Heat haze disabled on every tier (white patch with glow under Compatibility); SDFGI off (black shade) |

## F. Gameplay and content

| # | Issue | Source |
|---|---|---|
| F1 | 100 catalog weapons on 10 models; LMG on the rifle template; launchers/melee/throwables rows not playable; catalog stats repeat in 5-row cycles | `core/weapons/weapon_catalog.gd`, `data/weapons/catalog.json` |
| F2 | Other players' suppressed shots: the Dec 13 note says the shot message must carry attachments (protocol change); `_rpc_shot_fx` now has a `loud` flag — whether that closes it is NOT VERIFIED. Attachment loot (`KIND_ATTACH`) now exists in code, superseding the Dec 13 "no loot gives attachments" note (NOT VERIFIED in play) | `PROGRESS.md` 2026-12-13; `range.gd` |
| F3 | Bots have no navigation mesh (street routes, straight lines) | `docs/GAMEPLAY_AUDIT.md`, `bot_brain.gd` |
| F4 | Players do not physically collide with each other (mask 1 only) — intended or not NOT VERIFIED | `net_player.gd:503-504` |
| F5 | Story screen does not show the finished line | `PROGRESS.md` 2026-12-11 |
| F6 | No key remapping; several context double bindings (E, H, Tab, Q, pad X/Y/LB); minimal gamepad menu navigation | `core/input_setup.gd`, `ui/*` |
| F7 | Synthesised sounds remain (explosions, grenade bounce, pin, pump, shell); listening checks by a person not done | `docs/ASSETS.md` line 82; `TEST_REPORT.md` |

## G. Engineering and tests

| # | Issue | Source |
|---|---|---|
| G1 | Three unit tests fail in the cloud checkout on missing audio imports (`test_fire_feel`, `test_vehicle_sounds`, `test_footstep_wavs`) | `reports/gulf_modern-part12.md` |
| G2 | Intermittent failures noted before: bot smoke checks (2 of 28 once), net timing check (1 of 93 once) | `PROGRESS.md` 2026-11-07/08 |
| G3 | `range.gd` 8,607 lines (session + every mode + effects): change risk and merge conflicts | code |
| G4 | Stale docs: root project-memory file says Compatibility-only; `GAME_AUDIT.md`, `GRAPHICS_AUDIT.md`, `TEST_REPORT.md`, `ARCHITECTURE.md` (October), `MODES.md` (operation flow) contradict the code | docs vs code |
| G5 | Repo weight: `docs/` 642 MB, `assets/` 866 MB in this copy | `du` |
| G6 | Parallel `unreal/` and `unity/` rule ports must be kept in step by hand | repo |


Each area appends its own section; don't rewrite the others'.

## Cairene district: Old Cairo, Downtown Cairo, Khartoum (2026-12-14)

- No phone frame times yet. This machine draws in software at a flat 133 ms a frame, so only triangles and draw calls were measured. NOT VERIFIED.
- What is left in a street view on low (Downtown, al-Maamari, counted to each item's draw range): far skyline proxies about 132k triangles and the skyline 66k (shared city code), buildings about 112k, other plain meshes about 94k, my street life about 116k, roof props about 43k. The street life is merged into one mesh per 40 m square, so it is cheap in draw calls but whole squares are drawn; a far, lighter version of each square would cut it further but cost about 1.3 s more build time in Khartoum (tried and reverted).
- Old Cairo's lanes and squares (al-Muizz, al-Mashhad) were wide open cobbles with little cover and long sightlines: part 2 added cover groups there, part 3 Downtown's and Khartoum's open lots (see IMPLEMENTATION_STATUS). Downtown's wide streets (Talaat Harb, Kasr el-Nil) are still open end to end: cover stays 3 m off the asphalt.
- Khartoum's big ground plane stays pale/grey whatever its tint (tried brown dry mud); kept on gravel sand. Possibly the lighting of the one 2-triangle plane.
- Downtown's date palms are drawn to 250 m (shared city code, about 0.5 million triangles of trunks within that range before frustum culling).
- Old Cairo lane cover (part 2): the spot-shot cameras stand on the street lines, which cover keeps off, so the nearest groups show 10–25 m away in the pictures. Part 3 checked the bots: a unit test keeps every cover box off their ways, and a 120 s soak with 16 bots saw no replanning by the cover. A real phone match is still NOT VERIFIED.



## Damascene district: Damascus, Beirut, Amman

- **Where the triangles go in a street view** (`WOW_SPOT_ABLATE`, Dec 14). The leading costs are not damascene code:
  - Facade openings (city_map facades): about 280k primitives in Damascus hamidiyya and 470k in Beirut emir_bechir, shadow passes included.
  - Soldiers' NimrBody: about 80k.
  - Skyline proxies: about 60k.
- **Damascene's own leading costs:**
  - Souq shops: about 64k in Damascus after the LODs.
  - The covered souqs' vaults: about 30k. One multimesh with 137 bays over 1.5 km and no visibility range, so it is still drawn from the plane.
- **Overexposed ground (addressed by the lead, 2026-12-14, ground.gdshader KNEE; TEST_REPORT):** the district ground plane and the cobbled streets are blown out to near-white in full sun in all three cities. A concrete ground looked pure white. This is city_map `MapKit.ground`, tint WHITE with sand 0.4, or exposure.
- **Cover along the streets (Dec 14, part 2 of phase 3):** the longest open run along a street, with nothing solid within 5 m (or the half width and 1.5 m on wide streets), was 128 m in Damascus, 112 m in Amman and 200 m in Beirut. It is now 28 m in all three (`tools/maps/levant_cover_audit.gd`). Syria Street and King Faisal Street were already covered by parked cars.
  - The fruit stand's solid box (1.6 x 1.0 x 0.8 m) is a little bigger than what you see under its table: a bullet aimed through its legs stops.
  - The souq stall (souq_stall_01) has seven surfaces and cost 40–80 draw calls more in a street view, so it is not used for cover.
  - Bots walk the streets' middle lines; the pieces stand at least 1.2 m off any line and leave 2.6 m to pass. Not checked in a full match with bots yet (NOT VERIFIED).
- **Frame-time spikes on phones can't be measured here.** The cloud renderer is software and evenly slow. Hitch logs show no damascene script cost per frame.


## Gulf district: Bur Dubai and Deira

- Frame time hasn't been measured on a real phone. This server renders in software (about 133 ms a frame), so only relative spikes mean anything. The owner's phone FPS is still needed.
- Deira lane view is at 386 draw calls, over the 380 street-view target. Possibly noise (±10).
- One OSM "house" in Bur Dubai, about 6,170 m² and 4 levels, near (-30,-100), is hollow seen from inside. It can't be entered (over 1,200 m²), but a camera inside it sees its rooftop tanks float.
- Still heavy, but drawn only nearby: road barriers (1,488 tris each, to 220 m) and palm trunks (1,596 tris, to 250 m, chunked).
- Wall paint and colour variety was tried and parked: walls came out grey, not cream.
- Loot and enterable houses are the lead's code. The owner reports no loot on his phone (Dec 13).


Each area appends its own section; nothing here is rewritten by another area.

## Gulf modern districts (Abu Dhabi, Riyadh Al-Olaya, Jeddah Al-Hamra)

- Window geometry is still most of a street view's triangles: Abu Dhabi has about 10.5 million triangles of windows at full detail. Godot's mesh LODs pick one level per 100 m chunk, so the chunk a player stands in is drawn in full. The low tier now simplifies windows above 15 m; a per-building or finer-chunk LOD would do more but costs draw calls.
- Ending the windows at 200 m (as the old towns do via `_near_facades`) was tried and reverted for this style: the far rows of apartment blocks became bare walls.
- Glass towers read pale grey-blue at 200 m and more, from the city's haze; nearer they read as glass.
- No phone frame-time numbers from this side (software GL in the cloud); the owner's device numbers are needed for the real before/after.

## Hijazi district (Jeddah), 2026-12-14

- (Lead, 2026-12-14: one cause found and fixed, the first point light, a burning wreck's glow, on the city's materials: 1153 → 352 ms, TEST_REPORT.) First-sight hitches of about 0.6–1.3 s remain on a cold run (no shader cache) at three or four spots: (19,84), (76,-52), (75,-67), (-29,-107). The pre-match warm-up does not cover whatever compiles there; cause not found yet. Cloud only, NOT VERIFIED on a phone.
- Draw-call counts in spot views swing by about 120 between runs because of an unnamed `@Node3D@/@MeshInstance3D@` group (~22k primitives) that appears in some runs and not others (time-dependent spawn, possibly loot). Not Hijazi code; compare like for like.
- All numbers above come from the cloud software renderer; phone FPS still needed.

## Baghdad (baghdadi district) (2026-12-14)

- From the plane every city reads as one pale beige: the shared haze (env/time_of_day.gd, density
  0.0042) hides ~88% of the ground 500 m away. Shared setting, not changed here; a haze that thins
  with the camera's height would fix every city at once.
- The plane views are Baghdad's slowest on the low tier (548-614k primitives). Most of it is shared:
  the far proxies (SkyProxy, up to 122k in a street view) and the roof props.
- 61 m of street line still lies inside buildings: OpenStreetMap's own buildings ("osm") and the
  generated Al-Rasheed frontage are not moved.
- Re-running tools/maps/import_city.py for Baghdad needs baghdad_rasheed.py and then
  baghdad_lanes.py after it, or the lanes close again.
- Render ms from the cloud renderer is noise-level (±20% between identical runs); the phone's own
  frame time is still unmeasured.

- Low tier only: from 160 m (instead of the tier's 260 m) these districts show the buildings' proxies, one painted mesh a chunk, in place of their facades. The proxies share the buildings' footprints and heights, so cover and sightlines keep their shapes, but small facade relief (balconies, frames) past 160 m isn't drawn on the low tier.
- The godot-demo-projects `3d/visibility_ranges` approach (visibility_parent, MIT) was looked at for this and not integrated: the city already builds its own far level (the proxies, faded in by the skyline shader past `detail_distance`), so the same effect came from moving that distance; a second HLOD tree would duplicate meshes and draw calls.
- Cover in the modern districts is measured on the ground plan (tools/cover_exposure.gd: distance from each open point to the nearest wall, parked car or cover group), not by line-of-sight rays; long straight boulevards still give long sightlines along them, as the real streets do. Not yet checked in a played match with bots.

| B5 | No in-game credits screen exists: CC BY 4.0 asks for attribution where users see the work, and `CREDITS.md` itself says "and in the in-game credits screen". Only the map's ODbL line shows (pause panel). Release blocker; owner: UI | grep of `scenes/`, `ui/` for a credits screen: none |

- Old Cairo's lanes and squares (al-Muizz, al-Mashhad) are wide open cobbles with little cover and long sightlines. More cover means more props (more triangles), so it waits for phone numbers.

- **Long sightlines with no cover yet:** wide boulevards such as Beirut's Syria Street and Amman's King Faisal Street. Their cover is parked cars and barriers only.

## Maghrebi district: Tripoli and Algiers (2026-12-14)

| # | Issue | Status | Evidence |
| M1 | Phone frame time in Tripoli and Algiers never measured | OPEN | only cloud software-GL numbers (IMPLEMENTATION_STATUS, maghrebi section) |
| M2 | Shared building openings (`openings.gdshader`: shutters, grilles, balconies) are the largest kind in the old cities on low: 60-170k triangles a view | OPEN (shared code, lead) | `WOW_SPOT_ABLATE=1` on `tripoli` plane_high, daruj, roofs |
| M3 | Interiors (`furniture.gdshader`) cost 43-49k triangles in old-city street views where no interior is visible | OPEN (shared code, lead) | ablation, Tripoli arch, arch_up, decumanus |
| M4 | `SkyProxy` far city costs up to 128k triangles in street views (castle, arch_up) | OPEN (shared code, lead) | ablation |
| M5 | An unnamed dynamic node (`@Node3D@` with about 120 mesh children, 22k triangles, ~120 draw calls) shows in some views and not others | OPEN, cause not identified | ablation, Tripoli shatt and arch_up (after run) |
| M6 | The street-tree crowns had no leaf texture (plain colour, smooth shading). Part 10: a three-way projected leaf texture (project-made, tools/assets/hijazi_leaf_texture.py) over the crowns' own colour, no extra draw | FIXED (part 10), NOT VERIFIED on phone | `tripoli_phase3_tree_leaves_before_after.jpg`, part 10 |
| M7 | Boulevard pavements in front of shop rows still run up to 54 m (Tripoli) and 93 m (Algiers) with no cover but doorways: planters are kept off doors. Part 5: the rest is a 1 to 1.5 m ramp pavement and a 2 m shop-row pavement with a footway on it, where any piece closes the way | OPEN (design: left) | `blvd_gap_max_m` in `SPOT seafront`, part 2 |
| M8 | Boulevards were long straight views above 1 m: kiosks and poster columns now break them (longest standing view along a pavement 246 → 66 m Tripoli, 246 → 126 m Algiers; part 5 with slim columns on narrow pavements 63 m and 96 m); the rest is M7 | PARTLY FIXED (parts 4, 5) | `blvd_sight_max_m` in `SPOT seafront`, `test_maghrebi_cover` |
| M9 | Algiers' Casbah stepped lanes (about 2 m wide, doors every few metres) still run up to 52 m with no cover piece (3 runs over 40 m): no stand or barrier fits between the doors | OPEN (design: left; any piece would close a lane 2.5 to 4 m wide to the bots) | `test_maghrebi_cover`, part 3 |
| M10 | Parked cars in the car parks cost up to +275k primitives and +84 draw calls in the worst Tripoli view (standing in the big car park); a shared lower-detail step for the real car models would cut it | OPEN (shared code, lead; see maghrebi-proposal-shared-render-cost) | `SPOT square_open`, part 6 |
| M11 | Tripoli's Martyrs' Square lies mostly outside the play box, and Algiers' car parks are small and irregular (2 to 11 bays inside the box); squares keep the district's setts, no paving of their own | OPEN (look) | `data/maps/*_plazas.json`, part 6 |
| M12 | On the low tier, car park cars past 50 m were not drawn but still blocked shots and movement (past 110 m on every tier). Part 7b: drawn as two painted boxes to 160 m, like the street cars. The heaviest low view is still +30 draw calls and +71k primitives over no car parks | FIXED (visibility, part 7b); cost OPEN until M10 | `SPOT square_open` at `--wow-gfx=0`, parts 7, 7b |
| M13 | A paved square met the sett lanes in a straight cut with no kerb or border stone. Part 9: a low border stone round each square (+6 to +14 draw calls in Place des Martyrs, within noise of 16) | FIXED (part 9), NOT VERIFIED on phone | `algiers_phase3_square_kerbs_before_after.jpg`, parts 8, 9 |
| M14 | The seafront material's scanned sets (paving, stone, rock, wood) compared each pixel with a linear mean colour, but this software GL hands their compressed textures back undecoded (measured: most pixels 2 to 4 times the mean), so in the cloud they drew 2.3 to 2.5 times their colour and flat, while a GPU that decodes them would draw them at about 1x (an offline model of the shader: 1.00 to 1.04). Part 11: each set takes its mean from its own 1x1 mip and a gain (`tone`) keeps the brightness of the cloud pictures; the cloud pictures are unchanged (mean pixel difference under 0.4 of 255) | FIXED (part 11), NOT VERIFIED on phone. Other shaders that compare a texture with a fixed mean may have the same gap (scenes/range/terrain, gulf_glass, openings: not checked) | parts 10, 11 |
| M15 | The young palms in the corniche's planters read as black silhouettes against the bright sky (seven flat drawn fronds). Part 13: they are the street palms' date palm models at 0.36-0.42 scale, drawn in the street palms' own multimeshes | FIXED (part 13), NOT VERIFIED on phone; +16 dc in the Tripoli car park view (mean of two runs) | `tripoli_phase3_square_palms_before_after.jpg`, parts 12, 13 |
| M16 | Small round buildings OpenStreetMap tags only building=yes were drawn as blank white houses 7.6 m high; in Place des Martyrs one stood as a windowless tower. Part 14: a round one under 16 m2 standing alone is a round poster kiosk (2 in Algiers, none in Tripoli). 21 round ones packed together by the Casbah (domes of one roof, by their layout) stay houses at their neighbours' height | FIXED (part 14) for the lone ones, NOT VERIFIED on phone | `algiers_phase3_round_kiosk_before_after.jpg`, part 14 |
| M17 | Tripoli's and Algiers' window shutters were two flat painted planks with three lines down them, always shut, on two in three windows, each window a different colour from its neighbour. Part 15: louvred wooden shutters (persiennes) from a project-made atlas, in the house's own paint (its door's); four in ten shut, three with both leaves folded back against the wall, two half open, one with the iron bars. Two quads a window where there were ten: up to 18k fewer primitives a street view | FIXED (part 15), NOT VERIFIED on phone | `tripoli_phase3_shutters_before_after.jpg`, `test_maghrebi_shutters`, part 15 |
| M14b | Correction to M14 (part 15, measured in a small test scene): this compatibility renderer reads textures as stored, compressed or not (a 97/159/130 sRGB texel comes out 97/159/130 on an unshaded quad), and writes colours out as they are, the same as it reads vertex colours (scenes/maps/vcol.gdshaderinc). The phone runs the same renderer, so it should read textures the same way: the cloud pictures are likely what the phone shows, and M14's "a decoding GPU would draw them at 1x" most likely does not apply to the game's phones (it would to Forward+). The part 11 fix stays right either way (each texture's mean from itself). The lead was told the other way after part 11 | OPEN (to confirm on the owner's phone) | part 15 report |
| M18 | The boulevards' street trees (Tripoli 83, Algiers 239) read as toys: three big eight-sided lumps on a black stick. Part 16: a crown of twelve smaller clumps lit as one mass (lighter on top, darker under, a broken edge), three limbs to it, a grey-brown trunk lit round. Still low-poly from close by (no leaf cards) | PARTLY FIXED (part 16), NOT VERIFIED on phone | `algiers_phase3_street_trees_before_after.jpg`, part 16 |
| M19 | Houses drawn by OpenStreetMap across car roads stood in the street in-game, a wall a player, a bot's route and a car could not pass: Algiers' Ahmed Bouzrima Street (a 7 m two-lane road) ran into three houses for 34 m, 9 houses in Algiers and 15 houses and sheds in Tripoli in all (2.5-18 m of a road's middle inside each). Part 17: an unnamed house or commercial block with more than 3 m of a car road's middle inside it is not built (`MaghrebiStyle.clear_roads`, at load, on the server and the players alike); gates, mosques, public and named buildings stay. Footways, steps and service lanes through passages are not counted. The map files are unchanged (`WOW_OLD_ROADS=1` builds them all) | FIXED (part 17), NOT VERIFIED on phone; the other districts' maps not checked (their agents/lead) | `algiers_phase3_roads_clear_before_after.jpg`, `test_maghrebi_roads`, part 17 |
| M20 | The Casbah's and the medina's lanes were flat-walled: their houses' upper floors did not stand out over the lane on timber logs (the kbou), the look Algiers' Casbah is known for. Part 18: on whitewashed houses of two floors or more in the fighting area, about 60 in 100 walls facing a lane 2.4-6 m across stand out 0.45-0.7 m (at most a fifth of the lane) from the first floor up, solid (they stop shots), with their windows on them, a row of round logs under each (whitewashed, one house in three bare thuya) and a second short course; the logs drawn with the facade, near only. Algiers 460 walls, Tripoli 239. A house one can go up into stands out on its door's wall only. From below the whitewashed logs could read as steps: part 19 puts a board ceiling over them and packs them closer at uneven gaps and lengths ; the drainpipes, cable and lanterns on such a wall ran up inside the overhang: part 20 takes them round it (the pipe bends out and climbs its face, the cable runs under the logs, the lantern hangs on its face) | FIXED (parts 18-20), NOT VERIFIED on phone | `algiers_phase3_casbah_overhangs_before_after.jpg`, `algiers_phase3_kbou_ceiling_before_after.jpg`, `algiers_tripoli_phase3_overhang_pipes_before_after.jpg`, `test_maghrebi_juts`, parts 18-20 |
| M21 | Algiers' Place des Martyrs read as a yellow desert: its slabs were the sandstone set tinted warm with drifted sand, and the footpaths across it cut strips and three-metre patches of bare sand out of it. Part 21: a warm light grey limestone tint with less sand; only car roads cut a square, and a holed cell is laid whole. The sand strips left along and between its pieces were OpenStreetMap's lawns, which no code drew: part 22 lays every mapped lawn as a green planted bed with a low stone edge, cut by the streets, pavements and promenade | FIXED (parts 21-22), NOT VERIFIED on phone | `algiers_phase3_square_paving_before_after.jpg`, `algiers_tripoli_phase3_grass_beds_before_after.jpg`, `test_maghrebi_squares`, parts 21-22 |

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

- Sound mixing and particle costs are measured on the build machine, not on a phone yet.
- In a firefight, bullet impacts are cut or skipped on purpose (at most 4 at once) so shots and
  grenades keep their sound.
- The fire-mode switch works from the keyboard (L) and the network; the touch button and the HUD
  icon that shows the mode (icon only, no names) are not drawn yet.
- Bots fire in their weapon's first mode; they do not switch modes.

## UI (feature/ui)
- Lobby soldier stands in the default pose (knee bent, rifle low) until the soldiers agent's lobby idle lands.
- assets/ui/intro (58 MB of video) is no longer played but still in the export; leaving it out needs Ahmed's yes.
- Phone checks NOT VERIFIED for parts 38–40 (no APK built since).
- test_fire_feel and test_vehicle_sounds fail in this checkout (audio imports, weapons/sound area).

- Al-Rasheed in the fighting area is mostly its 5-6 m pedestrian stretches; there only the vendors'
  goods stand (at the side). 65% of its ground still has nothing solid within 4 m: the open stretch
  is shorter (27 m), not gone.
- The vendors' goods are the Cairene district's own Blender models (fruit stand, seller's table);
  a Baghdad-only model would set the city apart more.
- Inside a Baghdad room the view still draws 97-134 batches and 0.42-0.69 M triangles: the 100 m
  ground and wall chunks are not hidden by the room's walls (their boxes reach past them). Smaller
  chunks, or an occluder for the room's ceiling, would cut more; shared code, not done.
- Open-house occluders are Baghdad's only (a style check in CityMap); every city's open houses
  could take them. Proposed to the lead.
- Every city's furniture (_furniture_meshes) is drawn to 45 m in 100 m squares, measured to the
  square's middle: a house near a square's edge can show bare rooms from inside. Baghdad's now
  uses 20 m squares; the others are unchanged.

- **Levant facade openings end at 120 m (Dec 14):** walking down a long street, windows may appear at 120 m. Not visible in the shots at 1280x720 (far walls keep their painted proxy windows), not checked on a phone (NOT VERIFIED). Rollback: `DamasceneStyle.FACADE_REACH` back to 200.
- **Beirut foch and emir_bechir are still over a million primitives** at street level; foch did not change with the facade reach, so its cost is elsewhere (next to measure).
- **Levant balcony and window shadows are drawn only near (Dec 14):** within 90 m of each 100 m facade chunk's middle. Moving down a street, a far balcony's shadow may appear; not visible in the shots, not checked on a phone (NOT VERIFIED). Beirut emir_bechir is still about 1.0M primitives (dense near facades, parked cars about 144k).

## Soldiers (feature/soldiers)

- The team uniform (team 0, used by the squad line-up and team matches) reads pale and high-contrast in the lobby's warm light next to the city camo (render `soldiers/lobby_squad.jpg`). Fixed 2026-12-14: toned to a sand camo (`soldiers/team0_before_after.png`); NOT VERIFIED on phone.
- Lobby close-up detail: the soldier body is the same NIMR mesh as in matches (about 80k triangles); no separate high-detail lobby body yet.
- The relaxed lobby stance is the plain idle under the ready stance's arm IK, with the chest turned -0.45 rad so the rifle lies across the body. Only for the lobby (`relaxed` is 0 in matches).
- No phone frame times for any of this: cloud renders only.

- A grenade thrown in the first few seconds after spawning draws its smoke tiny: the warm-up's
  small particles are still alive when it goes off (`RangeFx._restore_blasts` waits for them).

- (Fixed in part 41: the sandbags moved clear of the third squad "+".)
- Phone checks NOT VERIFIED for parts 38–44 (no APK built since). The lobby lens (part 43) adds a full-screen pass; its phone cost is not measured.
- (Fixed: the audio test failures were LFS files not pulled locally.)

- B8 (2026-12-14): tools/assets/make_credits.py rebuilds CREDITS.md 138 lines shorter than the file in git: entries
  added by hand on the merged branches are not in its records. Not run; new credits are added by hand until
  its records are brought up to date.
- B9 (2026-12-14): seen from behind on the ground, the transport's hold shows a few pale fins on its left wall
  (the model's own inner panels); the opening's edge itself is clean.
- Baghdad rooms: the inside walls above the paint now get lime plaster (BaghdadiHome._plaster, both
  floors, round the doorway and windows, no extra draws); other cities' open houses still show the
  facade's texture inside (the shared CityMap inside face).
- Baghdad upstairs: the stair's opening has a solid railing on its open side and low end; its
  top 1.2 m is left open (where a body steps off the flight), so a player can still step into the
  opening there.
- Baghdad roofs: the roofs pass costs 0.5-0.7 s of map build (it marks every roof place and way);
  the washing is two-sided quads with no wind; a single view can spike to 230-540 draw calls on the
  first frame after a camera jump (seen twice in five runs, not repeatable: occlusion not yet updated).
- Baghdad shops: the goods behind the shop glass are the openings shader's flat blocks of colour
  (shared with Bur Dubai and Deira), seen through a pane; the shops cannot be entered. The half-up
  shutters are drawn when the map loads and do not change with a quarter's mood (a hostile quarter's
  full shutter comes down in front of them).
- Soldiers (2026-12-14): the third-person carried rifle is 57,319 triangles in 5 meshes per soldier (the soldier's whole body is 81,886). A lighter third-person copy would save the most with soldiers near (weapons agent's model).
- Soldiers (2026-12-14): owner's animation sources — no military belly crawl or rifle mocap in the CMU (RancidMilk) pack; Rokoko (has rifle moves) not reachable from the cloud session. Prone is still the tilted body with procedural knees.
- Baghdad's far proxies (lean_proxies): most of Baghdad's footprints stand apart, so only 4% of the
  proxies' walls are back to back; the plane views read 4 to 8 more draw calls in the runs after the
  change (the proxies are the same 8 meshes with the same bounds: not explained, NOT VERIFIED as
  theirs). Other cities' proxies are unchanged (proposal to the lead).
- Palms on the low tier are the second dearest thing in a modern street view after the windows (Abu Dhabi light_0: about 63k triangles for the date palms with dates). The cause is the sun's shadow: each 100 m square of palms is drawn whole, near its full detail, into both shadow splits. Two fixes were tried and dropped in part 16: drawing every palm from its model's first coarser level (the renderer already picks that level for most of them, so the frame barely changed), and giving the palm a coarse `ArrayMesh.shadow_mesh` (Godot 4.7.2's compatibility renderer crashed, signal 11). Smaller palm squares, or no palm shadows past the nearest square, remain to try; both cost draw calls.
- tools/spot_shots.gd's `WOW_SPOT_TRIS` counts each mesh's full-detail triangles, not the level the renderer picked; use `WOW_SPOT_ABLATE` (hide each kind and re-measure the frame) for real costs.
- Soldiers (2026-12-14): the crouched kneel sets down the right knee only (the crouch clip has the right leg behind); no mirror for a left-shoulder stance. NOT VERIFIED on phone.
- The towers' lobbies (part 18) are bare: plain walls lit as an interior, a ground-coloured floor, two columns and a desk. No glass front or doors, no furniture yet. A few lobbies (2 in Al-Olaya, 1 each in Abu Dhabi and Al-Hamra) have no bot place or loot because the street graph has no clear line to their front; players can still go in.
- An air conditioner on the first floor can hang just inside the top of a lobby's opening where it stands off the window's middle (seen once in Abu Dhabi).
- Al-Hamra's fighting area is 4.2% built (the corniche roundabout and empty lots); the lobbies add 6 rooms there but it stays the emptiest of the three. Proposal: reports/gulf_modern-part18-proposal-hamra-area.md.
- At the high tier, seen straight down from about 230 m, Al-Hamra's roads show a saw-tooth pattern of missing triangles; not seen at the low tier or from the plane's drop view. Not yet looked into.
- **Open-ground barriers (Dec 14):** about 590 pairs in Amman and 630 in Beirut; the white barriers read faint on the overexposed ground, and a wide lot full of the same barrier can look repetitive. Not checked in a full match with bots (NOT VERIFIED); every pair stands at least the street's half width plus 3.2 m off its middle line.

- Levant street paving and pavements stay bright in full sun: their tint is in city_map `_streets` (Baghdadi-only hook). Damascene hook proposed to the lead (2026-12-14). Phone look NOT VERIFIED.

- Levant walls show long thin diagonal dark lines across a wall face in close views (Amman souq lane; visible on the old sandstone and the new limestone alike): they follow the wall mesh's triangle edges, so they come from the wall's mesh or building.gdshader (lead's files), not the texture. NOT VERIFIED which (2026-12-14).

- **Colour space (lead, 2026-12-14):** the cloud pictures are not brighter than the phone's renderer.
  Both run gl_compatibility; a texture's value inside a shader is its stored (sRGB-coded) value,
  compressed or lossless, and shader colours go to the screen as they are (TEST_REPORT.md, "colour
  space"). A shader that compares a texture with a linear-light constant is off on the phone too:
  take means from the texture itself. Phone screenshot NOT VERIFIED.
