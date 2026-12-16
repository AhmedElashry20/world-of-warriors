# Handoff: buildings, lighting and materials

For a second Claude working on the look of the cities (in a cloud session) while this one carries
on with the rest. Written 2026-10-29, brought up to date 2026-10-30 with the owner's division of
the work.

## Who does what (the owner, 2026-10-30)

- **You (the second Claude), on the branch `graphics-pass`**, a Pull Request into `main` at the end of each stage:
  - the light and the sky;
  - the buildings (the code that builds them from OSM);
  - the materials;
  - the ground's detail and the things in the streets;
  - drawing speed;
  - the screen (HUD) and the minimap.
- **This side, on `main`** (pushed at least daily and after anything big, so you build on the latest): everything else.
  - The sounds and music; movement and animation; the tutorial; the bots; online play; Firebase.
- **Neither side edits the other's files.** A small change needed in the other's part is asked of the owner first.
  - Yours: `env/`, `scenes/maps/`, `tools/maps/`, `assets/textures/`, `assets/hdri/`, `assets/ui/match_maps/`.
  - Also yours: `scenes/range/range_hud.gd` and the `hud_*.gd` beside it (`hud_minimap.gd`, `hud_weapon_bar.gd`, `hud_compass.gd`, `hud_backpack.gd`).
  - Also yours: the lighting part of `scenes/range/range.gd` (`_build_world`, `sky_preset`, `_apply_graphics`).
  - The rest of `range.gd` is this side's.
- **Reviewing your Pull Requests is this side's job.** You cannot measure real frame rates or try a phone. Each PR is checked out here:
  - the full tests run;
  - the game played on the Mac;
  - the fps measured before and after at the same places (`tools/look_shot.gd`).
  - Then merged, or the problems written as comments on the PR for you to fix.

Read first: `PROJECT_NOTES.md` (project rules), `docs/DECISIONS.md`, the last entries of
`docs/PROGRESS.md`, `docs/GRAPHICS_AUDIT.md`, `docs/PERFORMANCE_AUDIT.md`, `docs/CHANGELOG_GRAPHICS.md`.

## Engine

- **Godot 4.7.2.stable.official (ed1daf0bf)**, at `/Applications/Godot.app/Contents/MacOS/Godot`.
- Renderer: **`gl_compatibility`** for desktop and mobile (`project.godot`, `[rendering]`).
  - Forward+ crashes on the owner's Mac: Vulkan/MoltenVK rejects its Metal 2 GPU. Re-tested 2026-10-20.
  - So no SSAO, SSIL, SDFGI or volumetric fog here: those are Forward+ only.
  - Vulkan "Mobile" was tried on the owner's phone 2026-10-29 and gave no gain: 13.6 against 13.8 fps (PROGRESS.md). Not kept.
  - A Forward+ path for Windows/Apple-Silicon desktops would have to be guarded per platform, and cannot be tested on this Mac.
- Targets: Mac, Windows, iPhone, Android: anything built must work on all four (touch and keyboard).

## Where things are

### Buildings from OpenStreetMap
- **`tools/maps/import_city.py`**: OSM → `data/maps/<city>.json`.
  - Contents: footprints with height, levels and kind; streets; walls; gates; water.
  - Also: public names only (shops, digits and currency dropped), credits.
  - The maps: riyadh, jeddah, cairo, damascus, amman, deira, baghdad…; see `docs/CITIES.md`.
- **`scenes/maps/city_map.gd`** (`class_name CityMap`) builds a district from that JSON. In it:
  - `build()`: the order of everything.
  - `_buildings()`: every footprint.
    - Walls and a flat roof: `_extrude()`.
    - Enterable houses (a door, inside walls lit as an interior by vertex alpha 0, a ceiling, stairs): `_extrude_open()`.
    - Shut houses are single-sided boxes.
  - `_style_materials()`: wall, stone and ground material per style: najdi, hijazi, cairene, damascene, gulf, gulf_modern.
  - Details:
    - Najdi battlements: `_crenellate()`. Wind towers: `_wind_tower()`. Mosques: `_mosque_top()`, `_great_mosque()`. Forts: `_fort()`, `_walled_fort()`.
    - Windows, doors, mashrabiyas and wood beam ends: `_facade()`, `_najdi_wood()`, `_mashrabiya()`, `_window_frame()`, `_opening()`.
    - These are drawn on worker threads after the map is built: `_start_facades()`, `_facades_for()`.
  - Chunking: per `CHUNK` grid cell and material, one mesh each.
  - Collision: one trimesh with `backface_collision`.
  - Ground and streets: `_ground()`, `_streets()`. Props: `_street_props()`, `_grass()`.
- **`scenes/maps/mesh_batch.gd`**: merging into chunk meshes, plus shadow-caster copies.
- **`scenes/maps/najdi_house.gd`, `scenes/maps/town_map.gd`**: the older hand-made Najdi town map ("town").
- **`scenes/maps/map_kit.gd`** (`MapKit`): shared helpers.

### Light and sky
- **`env/time_of_day.gd`** (`TimeOfDay`): the presets.
  - Each preset sets the HDRI, the sun placed on the HDRI's sun (`sun_uv`), the energies, exposure, fog and sky haze.
  - Presets: `morning`, `noon`, `noon_city` (the city maps' noon), `sunset`, `night`.
  - Also the weak shadowless bounce light, and `environment(preset, sun)`.
- **`env/main_env.tres`**: the base Environment.
  - Tonemap AgX, exposure 0.95, AgX contrast 1.3.
  - Fog with aerial perspective, height fog. An adjustment curve.
- **`env/hazy_sky.gdshader`**: the panorama drawn paler and dustier low down (`saturation`, `haze_amount`).
- **`env/quality.gd`** (`Quality.TIERS`): what each graphics tier turns on.
  - Render scale, sun shadow distance, cascades and atlas, MSAA, glow, heat haze, LOD bias, far distance.
  - `apply()` puts it on the viewport, sun, environment and camera.
- **`scenes/range/range.gd`**: where the scene is put together.
  - `_build_world()` (around line 3821) makes the `DirectionalLight3D` (`_sun`), the bounce light and the `WorldEnvironment`.
  - `sky_preset()` picks the preset per map. `_apply_graphics()` calls `Quality.apply`.
  - The time of day comes from the server (`--wow-time=`).
- HDRIs (Poly Haven, CC0), 1k and 2k each in `assets/hdri/`: kloppenheim_06_puresky, qwantani_noon_puresky, goegap, industrial_sunset_puresky, rogland_clear_night.
  - `MobileRes.pick()` takes the 1k on phones.

### Materials
- **`scenes/maps/building.gdshader`**: plastered walls.
  - Triplanar-like projection along the face's main axis.
  - Albedo, normal, roughness and AO from Poly Haven sets.
  - Plaster fallen off over bricks in patches (`worn`), grime at the foot, sand on faces looking up.
  - Interior bounce for open houses.
- **`MapKit.building(set, metres, res, tint, bricks)`** in `scenes/maps/map_kit.gd`: builds and caches those materials.
- Other shaders in `scenes/maps/`: `furniture.gdshader`, `cloth.gdshader`, `lit_windows.gdshader` (night windows).
- **Textures in `assets/textures/<set>/`** (Poly Haven CC0, plus a few ambientCG CC0: `ambientcg_credits.json`):
  - Walls: clay_plaster, clay_block_wall, beige_wall_002, grey_plaster_03, white_rough_plaster, plaster_stone_wall_02, red_brick_plaster_patch_02, concrete_wall_008, large_sandstone_blocks_01.
  - Ground: gravelly_sand, cobblestone_square, dirt, dry_ground_rocks, brown_mud_dry, dry_riverbed_rock.
  - Other: old_planks_02, rusty_metal_02, corrugated_iron, hessian_230, terlenka, ThatchedRoof001A.
  - Each set has `_diff`, `_nor_gl`, `_rough`, `_ao`, at 1k and/or 2k.
- Every asset's source and licence: `docs/ASSETS.md`, `CREDITS.md`, `docs/ASSET_INVENTORY.md`.

## Running the tests

macOS has no `timeout`, so wrap long runs in `perl -e 'alarm 1800; exec @ARGV' …`. **Never run two suites at once**: they share port 7777.

```
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --headless --path . --import                                   # after adding assets or a new class_name
$G --headless --path . --script res://tests/run_tests.gd           # unit: 165 tests
for t in net op match city fire_mode bot movement killcam streak hp dom kc cp story; do
  $G --headless --path . --script res://tests/run_${t}_tests.gd | grep -E "checks|FAIL "
done
$G --path . --resolution 1280x720 -- --wow-autoplay --wow-touch --wow-save-dir=/tmp/x --wow-shots=/tmp/xs --wow-lang=ar
$G --path . --resolution 1280x720 -- --wow-autoplay --wow-save-dir=/tmp/y --wow-shots=/tmp/ys --wow-lang=ar
```

- Results at the last full run: unit 165/0, CITY 258/0, NET 67/0, OP 48/0, MATCH 30/0, the rest 0 failed; autoplay PASS.
  - Known flaky: NET (the passenger's seat), DOM (bots taking a flag), OP (revive), CP. Rerun alone before believing a failure.
  - `run_city_tests.gd` is the one that checks the buildings: doors reachable, stairs, nothing blocking the streets.
- A new `class_name` script must be imported (`--import`) before others refer to it by name.
  - Load it by path (`load("res://…")`) when a test may already be running.

### Screenshots

There is **no headless screenshot**: `--headless` uses a dummy renderer that draws nothing. The tools open a window, place the camera, save the viewport with `get_viewport().get_texture().get_image().save_png()`, and quit. On a Linux machine with no display, run them under `xvfb-run`.

- **Before/after of the look, same views every time:**
  `$G --path . --resolution 1280x720 --disable-vsync -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-no-music --wow-look-shots=<dir>,<name>`
  - Saves `look_<name>_street|back|lane|wall|door|cover.png` and the whole map open (`look_<name>_map.png`), and prints the fps, draw calls and triangles at each (`tools/look_shot.gd`).
  - The graphics tier comes from the user settings file `~/Library/Application Support/Godot/app_userdata/World of Warriors/settings.cfg`, `[video] graphics=0..3`. Set `auto_graphics=false` or a slow run lowers it by itself. Back the file up and put it back.
  - Today's pictures at the highest tier: `docs/shots/graphics_before_street.png`, `…_back.png`, `…_lane.png`.
- Other views:
  - `--wow-city-shots=<dir>` (`tools/city_showcase.gd`): from the air, straight down, and at each landmark.
  - `--wow-house-shots=<dir>` (`tools/house_shot.gd`): open houses from outside, and from inside open and shut houses.
  - `--wow-scene-cost` (`tools/scene_cost.gd`): the scene's nodes, draw calls, triangles and shadow casters by kind.
  - `--wow-scope-shots=<dir>,<name>` (`tools/scope_shot.gd`): the weapons at the hip and aimed.
  - `--wow-town-shots=<dir>`: the old town map.
- Debug switches to measure what a feature costs: settings `[debug] perf_off="haze,glow,msaa,shadows,grass,far,lod,scale,atlas,soft,clutter,worn,…"`.

## Performance now

**This Mac** is a MacBook Pro 11,5 (2015): i7-4870HQ 2.5 GHz, 16 GB, AMD Radeon R9 M370X 2 GB, Metal 2. Measured at Riyadh at 1280x720 with vsync off and no bots, each view held 3 s (`tools/look_shot.gd`):

| When, tier | Main street (`street`) | Turned round (`back`) | Lane (`lane`) | Close wall (`wall`) | Shut door (`door`) | Cover group (`cover`) |
|---|---|---|---|---|---|---|
| 2026-10-29, Medium (1) | 56.7 fps | 71.7 | 121.7 | | | |
| 2026-10-29, Highest (3) | 27.0 fps | 41.0 | 67.7 | | | |
| **2026-10-30, Medium (1)** | **54.0 fps** (364 draw calls, 727 k triangles) | 69.7 | 127.3 | 69.3 | 51.0 | 44.7 |
| **2026-10-30, Highest (3)** | **33.0 fps** (553 draw calls, 1,443 k triangles) | 53.7 | 86.3 | 52.0 | 31.7 | 31.3 |

The owner's "28 fps on the computer" was the highest tier on the main street. With `auto_graphics` on (the default), a slow match lowers the tier by itself.

What it costs at the highest tier, each part switched off in turn (PROGRESS.md, Oct 29, "speed"): the sun's shadows first (29 → 51 fps), then the view distance (→ 43); the rest 1-3 fps each. Occlusion culling was tried and gave nothing (the city is 100 m chunk meshes).

**The owner's phone** is a TECNO KJ6 (MediaTek mt6789, Mali GPU), at 2460x1080. A Riyadh 4v4 team match with bots, measured over 20 s:
- 13.8 fps at his tier (3);
- about 22-24 fps at Medium (1).

The phone's measuring script and its rules (check the phone is free, back up and restore his settings by MD5) are in PROGRESS.md, Oct 27-29.

Earlier profiling: `docs/PERFORMANCE_AUDIT.md`. Skinned people are costly on this AMD GL driver, and so are draw calls. Per-chunk meshes and MultiMesh grass are already in.

## The owner's reference clip (2026-10-30): S.T.A.L.K.E.R. 2's look

The owner sent a 27 s phone recording of a top-end Unreal 5 shooter: an abandoned overcast town. He wants "the same graphics and smoothness". The clip stays out of the repository (art direction only). What it shows, measured on two frames rotated upright (854×480):

- **Light:** an overcast sky. Soft light with no hard sun shadows; the shade is in the ambient (contact darkening under kerbs, trees and cars), not cast shadows.
- **Colour:**

  | Area | Mean colour |
  | --- | --- |
  | sky | `#6e7988` (grey-blue) |
  | facades | `#665a4e` (warm grey) |
  | ground and asphalt | `#4c3a2e` (brown, wet) |
  | the far tree line | `#686560` (grey, washed by haze) |

- **Tone:**
  - mean luminance 0.30-0.33;
  - darkest twentieth 0.09, brightest twentieth 0.55-0.59;
  - mean saturation 0.30-0.37.
  - For comparison, our range at noon (same measure): luminance 0.41, 0.22 to 0.63, saturation 0.43. The clip is darker, with deeper shadows and fewer saturated colours: a desaturated, warm-brown grade with a cool sky.
- **Depth:** a thick haze. Trees 100 m off are flat grey shapes, and the view ends in mist rather than a horizon.
- **Detail:** wet, broken asphalt with fallen leaves and puddles; worn kerbs; five-storey panel blocks with balconies; tall bare trees with thin branches; overgrown verges; rusty fences.
- **Smoothness:**
  - a steady frame rate;
  - slow turns, with the weapon trailing the view (done on this side, `Viewmodel.sway_*`, branch `unreal-prep`);
  - slight motion blur on fast turns;
  - a calm step bob.
- **For your side:**
  - a "grey day" sky preset with soft light and the haze above;
  - the colour grade (lower saturation, a warmer mid-tone, a darker low end);
  - wet ground with leaf decals.
  - Motion blur needs a screen shader under gl_compatibility; it is cheap enough only on High and above. Measure the fps first.
  - Our cities are Saudi and Egyptian, so take the light, grade, haze and wear from it, not the Soviet blocks.

## Known problems in your area

- **"The houses look like glass: you see inside"** (the owner, several times).
  - **Seen on his phone 2026-10-29:** the camera stood under a house's roof, with walls on three sides and the fourth not drawn.
  - **What has been ruled out** (with `tools/house_shot.gd` and `tools/inside_watch.gd`):
    - From outside, 7 m in front of each wall of four open houses, every wall is drawn. Where that spot fell inside a neighbour, the shot is dark.
    - Two bot matches of 90 s each: no player was ever inside a shut building.
  - **Not yet found:** how the camera gets in. Shut houses are single-sided boxes. From inside one, their walls and roof are not drawn, and you see the neighbours through them.
- **The owner's ordered wish list for the look, his words, and what this side did of it on Oct 29-30** before the work was divided. Details, numbers and before/after pictures are in PROGRESS.md and `docs/shots/`.
  1. **Light:**
     - an HDRI sky per time of day, AgX or Filmic, a sensible exposure, light glow;
     - a clear sun angle with shadows;
     - SSAO on computers only;
     - much less fog: far walls must show, and the sky must not be the colour of the buildings.
     - **Done:** skies nearly their own colour, haze cut to about a third (`light_noon_before_after.png`).
     - **Done:** the heat haze turned off on every tier (with glow its screen copy drew a white patch over the sight).
     - **Not done:** SSAO is Forward+ only.
  2. **Speed:** profile why 28 fps on the computer. Occlusion culling, LOD for buildings, MultiMesh for grass and repeated things, a draw distance.
     - **Done:** the cost table; two shadow cascades instead of four, and a 700 m view on the highest tier (27 → 36 fps).
     - **Done:** merged props one surface per material (a parked car 20 → 7 draw calls).
     - **Tried, no gain:** occlusion culling.
     - **Not done:** LOD for buildings.
  3. **Buildings:** prefab pieces instead of extruded footprints:
     - a wall with a Najdi parapet, a recessed window, a wooden door, rain spouts, AC units;
     - each building a little different in colour and height;
     - materials with normal and roughness maps.
     - **Done:** recessed windows (`CityMap._window_frame`, `WINDOW_DEPTH`); wooden doors with Najdi lintels (`_wood_door`, `_door_frame`); each house −0.5..+0.7 m (`_vary_heights`) and a wider tint.
     - **Already there before:** the parapets, rain spouts and AC units.
     - **Not done:** real prefab pieces. The walls are still extruded footprints.
  4. **Ground:** decals (stains, cracks, sand on the paving), a less repetitive paving, props (cars, barrels, sandbags, lamp posts) spread over the streets and squares.
     - **Done:** `scenes/maps/ground.gdshader` (the repeat broken by a turned second sample, broad colour patches, sand, stains).
     - **Done:** cover groups over the open squares (`_square_cover`; our own sandbag and road-barrier meshes, the Poly Haven ones being 61 k triangles or carrying a maker's print).
     - **Not done:** cracks.
  5. **Screen:** the help line only for the first minute, and the minimap drawn from his match-map pictures (`woww_match_maps.zip`, OpenStreetMap, credit "Map data © OpenStreetMap contributors").
     - **Done:** both. `RangeHud._place_hint`; `CityMap.MATCH_MAPS` and `HudMinimap._make_from_picture`, north up with the picture, the credit on the whole map.
     - Cairo's picture stops about 55 m short of the district's north edge; Amman and Deira have none.
- Also done on the weapon (this side's part now): a round tube sight, the weapon larger in the hands, the marksman's scope rim and tint.
- He wants **a before/after picture from the same place after every step.**

## Project rules to keep

- **Process:**
  - Read `PROJECT_NOTES.md` first.
  - Every step: real test output, before/after screenshots, an entry at the end of `docs/PROGRESS.md`, and a commit.
  - Never claim a result you did not see.
- **Branches:**
  - This side works on `main` and pushes it regularly.
  - Yours is `graphics-pass`, off `main`, with a Pull Request into `main` at the end of each stage.
  - This side reviews and merges it after measuring it here (see "Who does what").
- **Language:**
  - The owner writes Egyptian Arabic; answer him in Egyptian Arabic.
  - Code, identifiers, comments, commits and docs in English.
  - Player-facing text only through `localization/strings.csv` keys (Arabic and English).
- **Assets:**
  - Licensed only (CC0 or CC-BY with credit), every one recorded in `docs/ASSETS.md` and `CREDITS.md`.
  - No real brands, logos, flags or army insignia.
  - Reference images (the owner's screenshots of other games, `refs/`) are for art direction only, never in game assets.
  - Downloads need the owner's approval. Approved so far: Poly Haven, ambientCG, Quaternius, and his Sketchfab CC0/CC-BY list.
- **Code style (GDScript):**
  - Tabs. Static types. `##` doc comments that say why, not what.
  - The surrounding code's density and naming.
  - Small focused changes; don't rewrite a stable system for a small fix.
  - `class_name` scripts need `--import`; load by path in code that tests may already be running.
- **Game:**
  - Server-authoritative: the server decides movement, hits and damage.
  - Collision is built in the same calls as the look (the `faces` arrays), so a visual change to walls can change where players and bullets go. `run_city_tests.gd` catches most of that.
  - No combat in mosques, churches, schools, hospitals, ministries, councils, embassies or police (`CityMap.in_no_combat`).
- **Platforms:** everything must run on a phone. Check the cost of anything new, ideally on the owner's phone, and only with his say-so: he may be using it.
- **Files:** new tools go in `tools/`, tests in `tests/`, maps' data in `data/maps/`, textures in `assets/textures/<set>/`.

## What is in the repository

Everything, including the large files through Git LFS (about 1.0 GB of LFS objects over the whole history, 0.93 GB at the tip). Nothing was left out. The exceptions:
- the owner's untracked downloads in `assets/weapons/explosives/` and `assets/weapons/launcher/` (not yet checked or credited);
- `builds/` (exports);
- `export_presets.cfg`;
- and secrets (`google-services.json`, keystores, `.env`, tokens), never committed.

GitHub Free gives 10 GiB of LFS storage and 10 GiB of download a month: a full clone takes about 1 GB of that.

## Oct 31 — changed in your file, at the owner's word: `CityMap._extrude`'s winding

Every wall `_extrude` made faced inwards, so from outside a building's near walls were not drawn. The owner saw it on his phone, mosques and a 41-floor tower in Abu Dhabi, as "the houses seen from inside".

- The walls are now wound from b to a, and the parapet's inner face from a to b.
- Nothing else in the file changed.
- Measured with `tools/house_shot.gd --wow-house-faces=<kind>` (which way each wall's triangles face), and looked at with `--wow-house-kind=<kind or #index>`.
- If you build walls with `_quad` elsewhere, they may face inwards the same way.

## Nov 1 — The phone's frame: likely the drawing (for the buildings' side)

- On the owner's Tecno phone, 10 against 10 in Riyadh: 14-17 fps, 1,000-1,300 draw calls and 1.8-2.8 million primitives a frame.
- Halving the physics ticks gained nothing, and the soldiers' bodies are already merged (PROGRESS, Nov 1). So the buildings' and props' draw calls are the next place to look for the phone, e.g. fewer chunks or materials per chunk far off, or lower-detail far facades.
