# Assets

Everything visible in the world today is **placeholder geometry built in code**. No 3D models,
textures, animations or sounds have been bought or downloaded yet.

| Placeholder | Replace with | Code contract |
|---|---|---|
| Primitive humanoid (`scenes/player/character_model.gd`) | Rigged realistic character + animation set (walk/run/sprint/crouch/jump/sit/strike) | `apply_appearance(dict)`, `animate(phase, move, crouch, sit, strike)`, head meshes on visual layer 2 |
| Box houses, prism tents, cone mountains, sphere dunes | Scanned/PBR models and a real terrain heightmap | `scenes/world/test_world.gd` builders |
| Noise sand texture | PBR material sets (albedo, normal, roughness) per surface | materials in `test_world.gd` |
| Procedural sky | HDRI skies for day/dusk/night | `_build_environment()` |

Licensed in the repo: IBM Plex Sans Arabic (SIL OFL 1.1, `assets/fonts/OFL-IBMPlexSansArabic.txt`); DejaVu Sans, the fallback for the symbols IBM Plex lacks (arrows, ✕, ⚠: they showed as boxes on phones; Bitstream Vera / DejaVu licence, `assets/fonts/LICENSE-DejaVu.txt`).

## Temporary CC0 assets (owner-approved 2026-10-20)

Downloaded 2026-10-20 from Poly Haven. Licence: **CC0 1.0** (public domain, no attribution
required; credited anyway). Stored with Git LFS. Used by the online range (`scenes/range/range.gd`).

| File(s) | Asset | Author | Source |
|---|---|---|---|
| `assets/hdri/goegap_2k.hdr` | Goegap HDRI, 2K (sky and ambient light; sun measured at 46.8° elevation) | Greg Zaal | https://polyhaven.com/a/goegap |
| `assets/hdri/qwantani_noon_puresky_{1k,2k}.hdr` | Clear noon sky with no land in it, the cities' noon (2026-10-29) | Poly Haven, "Qwantani Noon (Pure Sky)", Greg Zaal and Jarod Guest, CC0, https://polyhaven.com/a/qwantani_noon_puresky |
| `assets/hdri/kloppenheim_06_puresky_2k.hdr` | Morning sky (CC0; sun at 8.1° elevation, measured with tools/hdri_sun.gd) | Greg Zaal, Jarod Guest | https://polyhaven.com/a/kloppenheim_06_puresky |
| `assets/hdri/industrial_sunset_puresky_2k.hdr` | Sunset sky (CC0; sun at 4.6°) | Sergej Majboroda, Jarod Guest | https://polyhaven.com/a/industrial_sunset_puresky |
| `assets/hdri/rogland_clear_night_2k.hdr` | Clear desert night sky with the Milky Way (CC0) | Greg Zaal | https://polyhaven.com/a/rogland_clear_night |
| `assets/hdri/overcast_soil_puresky_{1k,2k}.hdr` | Overcast sky, the rain preset's (2026-11-23; CC0; its brightest part, the sun behind the cloud, at 34.8° measured with tools/hdri_sun.gd; md5 of the 2K 877caf06...) | Sergej Majboroda (original), Jarod Guest (sky edits) | https://polyhaven.com/a/overcast_soil_puresky |
| `assets/hdri/kloppenheim_07_puresky_{1k,2k}.hdr` | Overcast night sky lit from under by a town, the rainy night's (2026-11-23; CC0; its brightest part at 38.3°) | Greg Zaal (original), Jarod Guest (sky edits) | https://polyhaven.com/a/kloppenheim_07_puresky |
| `assets/textures/gravelly_sand/gravelly_sand_{diff,nor_gl,rough}_2k.jpg` | Gravelly Sand, 2K PBR (ground, 2.5 m tile) | Dario Barresi | https://polyhaven.com/a/gravelly_sand |
| `assets/textures/concrete_wall_008/concrete_wall_008_{diff,nor_gl,rough}_2k.jpg` | Concrete Wall 008, 2K PBR (walls and cover, 3 m tile) | Dario Barresi (processing), Charlotte Baglioni (photography) | https://polyhaven.com/a/concrete_wall_008 |

Import: textures VRAM-compressed (S3TC) with mipmaps, normal maps flagged as normal maps; the HDRI is
imported lossless without mipmaps. Licence page: https://polyhaven.com/license

## Poly Haven models (CC0 1.0), downloaded 2026-10-21

Fetched with `tools/assets/fetch_polyhaven.py` (MD5-checked); the same credits are kept in
`assets/models/polyhaven_credits.json`. Textures are imported VRAM-compressed with mipmaps.
Used by `scenes/range/range_map.gd`.

| Folder | Asset | Authors | Source |
|---|---|---|---|
| `assets/models/Barrel_01/` | Barrel_01 (2,682 tris, 1k textures) | Jorge Camacho | https://polyhaven.com/a/Barrel_01 |
| `assets/models/ammo_box/` | Ammo Box (4,382 tris, 1k textures) | DanKit | https://polyhaven.com/a/ammo_box |
| `assets/models/barrel_03/` | Barrel 03 (1,473 tris, 1k textures) | Serhii Khromov | https://polyhaven.com/a/barrel_03 |
| `assets/models/concrete_road_barrier/` | Concrete Road Barrier (80,776 tris, 1k textures) | Amal Kumar | https://polyhaven.com/a/concrete_road_barrier |
| `assets/models/concrete_road_barrier_02/` | Concrete Road Barrier 02 (42,578 tris, 1k textures) | Amal Kumar | https://polyhaven.com/a/concrete_road_barrier_02 |
| `assets/models/dead_quiver_trunk/` | Dead Quiver Trunk (33,706 tris, 1k textures) | Dario Barresi, James Ray Cock, Rico Cilliers | https://polyhaven.com/a/dead_quiver_trunk |
| `assets/models/dry_branches_medium_01/` | Dry Branches Medium 01 (16,803 tris, 1k textures) | Rico Cilliers | https://polyhaven.com/a/dry_branches_medium_01 |
| `assets/models/metal_jerrycan/` | Metal Jerrycan (20,022 tris, 1k textures) | Sean Buckley | https://polyhaven.com/a/metal_jerrycan |
| `assets/models/modular_fort_01/` | Modular Fort 01 (28,218 tris, 1k textures) | Rico Cilliers | https://polyhaven.com/a/modular_fort_01 |
| `assets/models/plastic_crate_02/`, `metal_trash_can/` | By the walls (`CityMap.CLUTTER`): an orange vegetable crate (5,840 triangles) and a rusty bin (the file's clean twin left out by `CLUTTER_SKIP`, the rusty one centred by `MapKit.merged_mesh(..., centre)`) | Fabi_G; GurJas Studios | https://polyhaven.com/a/plastic_crate_02, https://polyhaven.com/a/metal_trash_can |
| `assets/models/rollershutter_door/`, `rollershutter_window_01/` | Roller shutters (552 triangles each, 1k textures) down over the modern districts' shut shops (`CityMap.SHUTTERS`); the files' graffiti copies (English tags), their meshes and textures removed from the glTF; `_lite.res` by `tools/models/lite_mesh.gd` (whole, its LODs) | MP | https://polyhaven.com/a/rollershutter_door, https://polyhaven.com/a/rollershutter_window_01 |
| `assets/models/namaqualand_boulder_02/` | Namaqualand Boulder 02 (183,681 tris, 1k textures) | Greg Zaal, Rico Cilliers | https://polyhaven.com/a/namaqualand_boulder_02 |
| `assets/models/namaqualand_boulder_04/` | Namaqualand Boulder 04 (110,746 tris, 1k textures) | Jenelle van Heerden | https://polyhaven.com/a/namaqualand_boulder_04 |
| `assets/models/namaqualand_boulder_05/` | Namaqualand Boulder 05 (117,622 tris, 1k textures) | Dario Barresi, Jenelle van Heerden | https://polyhaven.com/a/namaqualand_boulder_05 |
| `assets/models/namaqualand_stones_01/` | Namaqualand Stones 01 (106,602 tris, 1k textures) | Greg Zaal, Jenelle van Heerden | https://polyhaven.com/a/namaqualand_stones_01 |
| `assets/models/quiver_tree_01/` | Quiver Tree 01 (269,522 tris, 1k textures) | Dario Barresi, James Ray Cock, Rico Cilliers | https://polyhaven.com/a/quiver_tree_01 |
| `assets/models/shrub_02/` | Shrub 02 (52,317 tris, 1k textures) | Rico Cilliers | https://polyhaven.com/a/shrub_02 |
| `assets/models/wild_rooibos_bush/` | Wild Rooibos Bush (76,521 tris, 1k textures) | James Ray Cock, Jenelle van Heerden | https://polyhaven.com/a/wild_rooibos_bush |

## Microsoft Rocketbox (MIT), downloaded 2026-10-21

Source: https://github.com/microsoft/Microsoft-Rocketbox (MIT licence, copy in
`assets/characters/LICENSE-Microsoft-Rocketbox.txt`; the licence requires keeping that notice).

| File(s) | Asset | Changes |
|---|---|---|
| `assets/characters/military_male_01/military_male_01.fbx` | Avatar `Professions/Military_Male_01` | none |
| `assets/characters/military_male_01/*_albedo.jpg, *_normal.png, *_rough.jpg` | Its textures (`sm002_*`) | TGA converted; albedo/normal 2K (body, head) and 1K (helmet, equipment); roughness = inverted specular at half size; **the national-flag shoulder patch was painted out** (no real flags or insignia) |
| `assets/characters/military_male_01/{body,helmet,equipment}_albedo_team0.jpg, *_team1.jpg` | Team uniforms made from the albedo textures above | recoloured by `tools/team_camo.py` (our script): the grey cloth through a desert (team 0) and woodland (team 1) gradient map |
| `assets/characters/military_male_01/{body,helmet,equipment}_albedo_team2.jpg` | The story's mercenaries' dark uniform, made from the albedo textures above | ffmpeg `hue=s=0.08,eq=brightness=-0.22:contrast=1.15:gamma=0.85` (2026-10-28) |
| `assets/characters/animations/m_walk_neutral_01.fbx, m_run_neutral_01.fbx, m_run_fast_01.fbx` | Locomotion clips (`all_animations_max_motextr_xy`) | forward root motion removed at load time |
| `assets/characters/animations/m_idle_neutral_01.fbx, m_crouch_idle.fbx` | Idle clips (`all_animations_max_motextr_static`) | none |

## Our own generated assets (2026-10-21)

| What | Source |
|---|---|
| Dry grass tuft texture and mesh | Generated in code (`RangeMap._tuft_texture`, `_tuft_mesh`) |
| `assets/textures/plants/desert_plants.png` | Drawn by `tools/textures/make_desert_plants.py` (2026-12-25; numpy, no pictures read): the open ground's dry grass, saltbush, thorn and rush, our own work |
| Unreal: `Content/Cities/Desert/{Tuwaiq,Heap_*,MudWall,MudLump,Grass_*}` | Made by `unreal/Tools/make_desert.py` (2026-12-29; plain Python, nothing read): the escarpment and dunes, the heaps, the mud walls, the dry grass, our own work. `Boulder_*`, `Stone_*` and `Bush_*` beside them are the Namaqualand and Wild Rooibos Bush scans listed here, each stone by itself |
| Unreal: `Content/Cities/Desert/{PalmTrunk_*,PalmCrown_*,PalmPit}` | Made by `unreal/Tools/make_palms.py` (2026-12-29; plain Python, nothing read): the date palms' trunks with their cut frond stubs, the fronds leaflet by leaflet, the dates; our own work. Their bark is `assets/textures/palm_trunk_bark` |
| Unreal: `Content/Cities/Desert/{TownDunes,TownFar}` | Made by `unreal/Tools/make_town_desert.py` (2026-12-29; plain Python): the dunes round Najd's walled town, our own work; it reads only the heights at the town's own edge |
| Unreal: `Content/Cities/Textures/T_street_names` | Drawn by `unreal/Tools/godot/export_city_raw.gd`: the streets' names (OpenStreetMap, ODbL) set in IBM Plex Sans Arabic (OFL) |
| `assets/audio/world/{glass_out,power_off,power_on}.wav`, `assets/ui/icons*/hud_power.png` | Made by `tools/audio/make_light_sounds.py` and drawn here (2026-12-25), our own work |
| `assets/textures/haven/{door,band}.png` | Drawn from nothing by `tools/textures/make_haven.py` (2026-12-25): the guest houses' carved door and woven band, our own work |
| `assets/audio/world/{knock,haven_door}.wav`, `assets/ui/icons*/{hud_haven,hud_haven_out}.png` | Made by `tools/audio/make_haven_sounds.py` and drawn here (2026-12-25), our own work |
| `assets/audio/ambience/radio_{1,2}.wav` | Written and played note by note by `tools/audio/make_radio_tunes.py` (2026-12-25), our own melodies and work; the radio is modelled in code (`RadioView.mesh`) |
| `assets/audio/world/{flock_rise,coo}.wav` | Made by `tools/audio/make_bird_sounds.py` (2026-12-25), our own work; the pigeon itself is modelled in code (`FlockView.bird`) |
| `assets/textures/trail/prints.png` | Drawn from nothing by `tools/textures/make_prints.py` (2026-12-25): boots and a tyre in sand, our own work |
| `assets/textures/neon/neon_signs.png` | Drawn by `tools/textures/make_neon.py` (2026-12-25; words set in the game's own IBM Plex Sans Arabic, OFL): the cities' neon, our own work |
| `assets/textures/fx/{smoke_puffs,smoke_screen,dust_puffs,fireball,muzzle_flash,chips,scorch}.png` | Drawn by `tools/textures/make_burst_sheets.py` (2026-12-25; numpy, no pictures read): the fight's smoke, dust, fire, muzzle flashes, broken stone and burn marks, our own work |
| Desert terrain heightmap | Generated from fixed-seed noise (`RangeMap.height_at`) |
| `assets/audio/weapons/explosion_*.wav`, `grenade_bounce_*.wav`, `pin_pull.wav`, `pump.wav`, `shell_in.wav` | Synthesised by `tools/audio/make_explosion_sounds.py` (2026-10-23; the two explosions made again 2026-12-24) |
| `assets/audio/weapons/mortar_whistle.wav` | Synthesised by `tools/audio/make_mortar_sounds.py` (2026-10-24) |
| `assets/audio/world/door_open.wav`, `door_shut.wav` | Synthesised by `tools/audio/make_door_sounds.py` (2026-10-23) |
| `assets/audio/world/case_tinkle_*.wav`, `shell_drop_*.wav`, `case_hit_{hard,soft}_*.wav`, `shell_hit_{hard,soft}_*.wav` | Synthesised by `tools/audio/make_case_sounds.py` (2026-10-23; one strike per surface 2026-11-01) |
| `assets/audio/world/engine_loop.wav` | Synthesised by `tools/audio/make_engine_sound.py` (2026-10-27) |
| `assets/audio/world/car_start.wav`, `car_skid.wav`, `car_crash_1..3.wav`, `assets/audio/weapons/punch_swish_1..3.wav`, `punch_hit_1..4.wav` | Synthesised by `tools/audio/make_vehicle_sounds.py` (2026-12-13): the starter and the engine catching, tyres squealing (a loop), a car into a wall; a fist's swish and its thump on a body |
| `assets/audio/weapons/shot_body_light.wav`, `shot_body.wav`, `shot_body_heavy.wav` | Synthesised by `tools/audio/make_shot_body.py` (2026-12-13): the weight under the player's own shot (a falling thump, a short mid punch, the action's clack) |
| `assets/audio/world/radio_in.wav`, `radio_out.wav` | Synthesised by `tools/audio/make_radio_sounds.py` (2026-10-28) |
| `data/maps/*.json` (real districts: Riyadh Al-Dirah, Cairo Al-Muizz, Damascus Old City, Dubai Al Fahidi, Abu Dhabi Qasr Al Hosn) | Made by `tools/maps/import_city.py` from OpenStreetMap (c) OpenStreetMap contributors and Microsoft Global ML Building Footprints, both ODbL 1.0 (2026-10-24); attribution in CREDITS.md |
| `data/maps/jeddah.json` (Jeddah Al-Balad) | OpenStreetMap (c) OpenStreetMap contributors, ODbL 1.0: cut from the owner's Geofabrik extract `gcc-states-261024.osm.pbf` by `tools/maps/pbf_extract.py` (2026-10-28); no footprint tile; attribution in CREDITS.md |
| `assets/audio/ambience/wind.wav`, `crowd.wav`, `traffic.wav` | Synthesised loops by `tools/audio/make_ambience.py` (2026-10-23) |
| `assets/audio/ambience/birds.wav`, `night.wav`, `dogs.wav` | Synthesised loops by `tools/audio/make_ambience.py birds night dogs` (2026-12-24): sparrows and a dove by day, crickets and a far dog by night, our own work, no samples |
| `data/audio/trims.json` | Levels measured by `tools/audio/level_sounds.py` (2026-12-24): run it again after adding or changing a sound. `tools/audio/trim_lead.py` cut the silence before the metal and two water impacts and one landing (same sources and licences) |
| `assets/audio/ambience/rain.wav` | Synthesised loop by `tools/audio/make_ambience.py rain` (2026-11-23): rain on a street, our own work |

## Unreal: what the version in `unreal/` is made of (2026-12-30)

Nothing was bought and nothing with an unclear licence was taken. The shapes, sheets and sounds below are made by our
own scripts; the scripts are in the repository, what they write into `unreal/Import/` is not.

| What | Made by | From |
|---|---|---|
| `/Game/Cities/Textures/T_shop_rooms_2k`, `T_shop_bare`, `T_shop_depth` (`unreal/Tools/streets/pictures/`): the sixteen shops behind the glass | `indoors.sh` (`streets/indoors.py`, `streets/wares.py`, `streets/goods_sheet.swift`, `make_indoors.py`, `import_indoors.py`) | our own shapes, lit and photographed in Unreal; labels and brands made up, set in the fonts named below, with the CC0 photos of `streets/photos/SOURCES.csv` |
| `/Game/Streets` (shops, stalls, carts, cables, name boards, street plates) | `make_streets.py`, `import_streets.py` | our own work; the names are made up, set in IBM Plex Sans Arabic (OFL) |
| `/Game/People` (the people of the streets, their clothes and moves, pigeons) | `make_people.sh`, `import_people.py` | Microsoft Rocketbox avatars and clips (MIT, above); robes, scarves and pigeons are our own work |
| `/Game/Kit` (dressings, what lies about to be taken, their sounds) | `make_kit.sh`, `import_kit.py` | our own work |
| `/Game/Op` (the transport, its hold, the parachute, the gear) | `make_plane.py`, `make_chute.py`, `make_gear.py`, `import_plane.py` | our own shapes; the measures of the transport are those of `assets/vehicles/transport_plane` (Dave Love, CC BY 4.0, above) |
| `/Game/Modes` (flags, masts, posts, the supply drop, the storm) | `make_modes.py`, `import_modes.py` | our own work, with Poly Haven scans (CC0) already in `assets/models` |
| `/Game/Streets` `M_StreetBurnt`, `M_StreetBare`, `loose_*` (a burnt car, an emptied stall, loose fruit, and what a shop's goods fall apart into) | `Tools/streets/loose.py`, `street_materials.py`, `Shaders/WowStreets.ush` | our own work, drawn from numbers |
| `/Game/Audio/World/goods_*` (24 sounds: brass, plastic, crates, cartons, sacks and cloth falling) | `Tools/sound/goods.py`, `make_sounds.py`, `import_ambience.py` | our own work, computed; nothing recorded |
| `/Game/Streets/Meshes/arm_lamp` (the lamp on a wall), the houses' plaster in `M_Street` | `Tools/streets/above.py`, `street_materials.py`, `Shaders/WowStreets.ush` | our own work, drawn from numbers; the plaster's grain is a CC0 scan already in `assets/textures` |
| `/Game/Streets/Meshes/sold_*` (what the shops set out before their doors: crates of fruit, sacks of spice, brass and copper, basins, rolls and piles of cloth, bread, cartons, robes on rails) | `Tools/streets/sold.py`, `make_sold_places.py`, `import_sold.py` | our own work, drawn from numbers; the cards and the cartons' labels are the streets' own printed sheet |
| `/Game/Streets/Rooms`, `Floors_<city>` (what stands in the open houses: cushions, rugs, coffee, chests, floors, lanterns, ceiling fans, curtained windows) | `Tools/streets/home.py`, `import_rooms.py`, `Shaders/WowRooms.ush` | our own work, drawn from numbers; the carpets are the streets' own sheet |
| `/Game/Cities/{dubai_downtown,dubai_marina,doha_westbay,riyadh_kafd,capital_cbd}` and their levels (towers, halls of shops, streets, water, lawns, trees, yachts, raised lines and their trains) | `Tools/modern/*.py`, `import_modern.py`, `modern_materials.py`, `Shaders/WowModern.ush`, `WowJets.ush` | what stands where: OpenStreetMap, asked on 31 December 2026 (© OpenStreetMap contributors, ODbL 1.0; what was kept of it is in `Tools/modern/places/`, under the same licence); shapes and surfaces are our own work, drawn from numbers, with CC0 asphalt and sand scans already in `assets/textures`; names of shops, adverts and packets are made up |
| `/Game/Fx` `T_FxFire`, `T_FxFlash`, `T_FxBlast`, `T_FxBlastHeat` and their looks (a flame that stands and burns, a muzzle's flash, a fireball) | `Tools/fx/smoke_sim.cpp`, `make_fx.py`, `import_fx.py`, `Shaders/WowFx.ush` | our own work: a simulation of gas and of thrown particles, computed; no film and no photograph |
| `/Game/Cities/<a district of today>` the plots' things (containers, pipes, blocks, heaps, boulders, a site's cabin, shrubs, scrub) | `Tools/modern/plots.py`, `build.py` | our own shapes, drawn from numbers |
| `/Game/Audio/Ambience/City/car_fire_*` (a car burning) | `Tools/sound/fire.py`, `make_sounds.py`, `import_ambience.py` | our own work, computed; nothing recorded |
| `/Game/Fx/Sounds/train` (a train rolling by on a raised line) | `make_fx.py`, `import_fx.py` | our own work, computed; nothing recorded |
| `/Game/UI` (icons, weapons' outlines, small maps) | `draw_ui.py`, `draw_guns.py`, `import_ui.py` | the owner's icons in `assets/ui`; the rest our own work; the maps from OpenStreetMap data (ODbL) |
| `/Game/Audio/Ambience` (the cities' sounds, the radio) | `make_sounds.py`, `import_ambience.py` | our own work, synthesised; no recording |
| Roofs, fronts, horizon | `make_roofs.py`, `make_front_textures.py`, `make_horizon.py` | our own shapes; surfaces from the CC0 scans already in `assets/textures` |
| `unreal/Tools/data/heights/{amman,algiers}.gz` (the lie of the land) | `cut_heights.py` | SRTM 1 arc-second (NASA/USGS, public domain), from the AWS open data terrain tiles, `https://s3.amazonaws.com/elevation-tiles-prod/skadi/` |

**On the owner's machine only, never in this repository** (git ignores them): `/Game/Epic` (moves from Epic's own
sample content) and `/Game/MetaHumans` (the soldiers' heads, made with MetaHuman). Both come under Epic's licence:
they may be used in this Unreal game and given to players inside the packed game, not handed on as files. A copy of
the repository without them runs with the Rocketbox soldier and its own moves.

## Our own cars, shops and street pieces (2026-12-25)

Modelled and pictured from code by `tools/assets/blender/own/*.py` (Blender 5.3, numpy, PIL). No outside model,
photograph, brand, badge or sign: the names on packs and the kiosk are made up. Free to use as the project's own.

| Files | What |
|---|---|
| `assets/vehicles/own/{sedan,classic,pickup,minibus}/` | Cars: a .glb (near and far) and their picture sheets |
| `assets/models/own/shops/` | Sixteen shop rooms (2K and 1K) and how deep everything in them stands |
| `assets/models/own/wares/` | `wares.glb` (goods), `street.glb` (street pieces), their shared sheet |
| `assets/models/own/details/` | Air conditioners and awnings |
| `assets/models/own/signs/` | 24 shop boards, names made up, set in IBM Plex Sans Arabic (OFL) |
| `assets/models/own/trees/` | Two ficus, a neem and a shrub, their leaves and bark on one picture |
| `assets/models/own/fronts/` | Doors, balcony railings, washing and pots of plants, one sheet |

## Our own generated assets (2026-10-20)

| File(s) | What | Source |
|---|---|---|
| `assets/audio/weapons/rifle_*.wav`, `pistol_*.wav`, `shotgun_*`, `smg_*`, `sniper_*`, `dmr_*` | Recorded gunshots, close and far takes (5.56 rifle, 9 mm pistol; from 2026-10-29 also a 12-gauge pump shotgun, a 9 mm sub-machine gun, a .30-06 bolt-action rifle, a 7.62x39 carbine), trimmed, mono, 48 kHz by `tools/audio/import_firearm_sounds.py` | "The Free Firearm Sound Library" by Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney, CC0, https://opengameart.org/content/the-free-firearm-sound-library (no firearm brand names in the game) |
| `assets/audio/weapons/ak_*`, `mp_*`, `pistol45_*`, `revolver_*`, `lmg_*`, `battle_*` and every `*_sup.wav` | More recorded gunshots by `tools/audio/import_firearm_sounds.py` (2026-12-12): a 7.62x39 rifle, a sub-machine gun, a .45 pistol, a .38 revolver, the 7.62 rifle played lower for the machine gun, a 7.62x54 battle rifle; `_sup` a suppressed take made from each close take (low-passed body, short high tick) | Same library, CC0 (no brand names in the game) |
| `assets/audio/footsteps/footstep_grass_*`, `footstep_metal_*`, `footstep_water_*` | Steps on grass, a metal floor and wading, cut by `tools/audio/import_cc0_foley.py` (2026-12-12) | Fantozzi's Footsteps (Fantozzi/qubodup), Metal footsteps on concrete (Thimras), 40 CC0 water/splash/slime SFX (rubberduck); all CC0, OpenGameArt |
| `assets/audio/world/land_*`, `land_hard_*`, `jump_kit_*` | Landing thuds (soft, and heavy low-passed) and the kit's rustle on a jump, by `tools/audio/import_cc0_foley.py` | Jump Landing Sound (qubodup), Jump Landing (Macro), Fabric Rustling (Iochi Glaucus); all CC0, OpenGameArt |
| `assets/audio/world/car_door_open.wav`, `car_door_close.wav` | A car's door opening and shutting, trimmed by `tools/audio/import_cc0_foley.py cars` (2026-12-13) | Car door SFX (looneybits), CC0, OpenGameArt |
| `assets/audio/world/sky_wind.wav`, `chute_open.wav`, `chute_flap.wav`, `plane_drone.wav` | The free fall's wind loop (seamed), the parachute's opening (whoosh + rustle + a synthesised snap), the canopy's flutter (synthesised loop), the plane's four-engine drone (synthesised loop), by `tools/audio/import_cc0_foley.py` | wind whoosh loop (SketchMan3), Air whoosh (pyranostudios), Fabric Rustling (Iochi Glaucus), CC0, OpenGameArt; the synthesised parts our own work |
| `assets/audio/weapons/impact_water_1..3.wav`, `ricochet_1..4.wav` | A round into water (the shortest splashes cut short, low end thinned) and a glancing round's tick and falling whine (synthesised), by `tools/audio/import_cc0_foley.py ... impacts` (2026-12-13) | 40 CC0 water/splash/slime SFX (rubberduck), CC0, OpenGameArt; the ricochets our own work |
| `assets/audio/weapons/impact_wood_1..3.wav` | A round into wood: the three driest knocks, first 0.28 s, under 180 Hz thinned, a 4 ms noise crack added on the front, by `tools/audio/import_cc0_foley.py ... wood` (2026-12-14) | 100 CC0 metal and wood SFX (rubberduck), CC0, OpenGameArt |
| `assets/audio/footsteps/*.ogg` | Recorded footsteps: concrete, snow (used for sand, pitched down), wood | Kenney "Impact Sounds" 1.0, CC0, https://kenney.nl/assets/impact-sounds (licence file in the folder) |
| `assets/audio/footsteps/footstep_boots_*.ogg` | Boots on stone (used on every hard surface), from "Footsteps on different surfaces" (OpenGameArt), downloaded by the owner 2026-10-29 | congusbongus, derived from "footstep-concrete.wav" by swuing (freesound 38873); CC-BY 3.0 (LICENSE-boots.txt) |
| `assets/audio/footsteps/footstep_gravel_*.ogg` | Gravel (used on sand and earth), same pack | congusbongus, derived from Ali_6868's "Gravel Footsteps" pack (freesound); CC0 (LICENSE-gravel.txt) |
| `assets/audio/footsteps/footstep_tile_*.ogg` | Boots on tile (inside the houses), same pack, 2026-10-29 | congusbongus, derived from "footstep-concrete.wav" by swuing and "Squeaky footstep.wav" by ceberation (freesound 235524); CC-BY 3.0 (LICENSE-tile.txt) |
| `assets/audio/weapons/*.wav` (the rest) | Dry fire, magazine out/in, bolt, hit markers, kill confirm, impacts, near-miss cracks | Synthesised by `tools/audio/make_weapon_sounds.py` (numpy), our own; to be replaced by recordings |
| First-person rifle, hands, practice targets, tracers, muzzle flash, bullet holes | Built in code (`scenes/range/viewmodel.gd`, `range_fx.gd`, `range.gd`) | Placeholder geometry; replace with a rigged first-person rifle and arms. |

Rule: every added asset records its source and licence in this file.

## Town (2026-10-21)

- Poly Haven CC0 textures (fetched with `tools/assets/fetch_polyhaven.py --textures`, credits in
  `assets/models/polyhaven_credits.json`): clay_plaster (2K), grey_plaster_03, beige_wall_002,
  large_sandstone_blocks_01, old_planks_02, dirt, cobblestone_square, hessian_230 (1K).
- 2026-11-09, the 2K maps (diffuse, normal GL, roughness, AO) of beige_wall_002, grey_plaster_03,
  large_sandstone_blocks_01, cobblestone_square, old_planks_02, dirt, rusty_metal_02, brown_mud_dry,
  corrugated_iron, dry_riverbed_rock and hessian_230, Poly Haven, CC0 (fetched from api.polyhaven.com,
  dl.polyhaven.org), for computers at the High and Ultra levels (`MapKit.sharpest`); phone builds
  leave every `*_2k.*` out.
- 2026-12-12, brown_brick_02 (Rob Tuytel) and brick_wall_12 (Dimitrios Savva), 1K and 2K maps
  (diffuse, normal GL, roughness, AO), Poly Haven, CC0 (api.polyhaven.com, dl.polyhaven.org): Baghdad's
  old yellow brick and its newer buff brick (`scenes/maps/styles/baghdadi.gd`).
- Poly Haven CC0 models for the market: ceramic_pot, ceramic_vase_01, ceramic_vase_03,
  brass_pot_01, jug_01, WoodenTable_02, painted_wooden_bench, folding_wooden_stool,
  old_military_crate, cement_bag, compost_bags, Lantern_01 (authors in the credits file).
- Houses, town wall, towers, stalls and well are generated in code (our own work).
- Microsoft Rocketbox (MIT) townspeople: Adults/Male_Adult_01, 02, 03, 04, 05, 08 and
  Female_Adult_01, 02, 04 (01, 04 and the two women 01, 02 added 2026-10-21 for the dressed crowd),
  fetched with `tools/assets/fetch_rocketbox.py` (textures at 1K; roughness = inverted specular;
  hair from the opacity map). Clips (MIT): m/f walk variants, idles, look-around, waiting, talk,
  listen, thoughtful and chair-sitting clips listed in `scenes/range/soldier_model.gd`.

## Traditional dress (2026-10-21)

- Thobe, abaya, ghutra, shemagh, agal, tarha and bisht (with its gold braid, 2026-10-22) are
  generated in code over the Rocketbox avatars (`scenes/range/garment.gd`, our own work); the
  red-and-white shemagh weave is drawn in code.
- Cloth detail: Poly Haven "Terlenka" texture set (CC0 1.0, Rico Cilliers and colormass, 1K normal
  and roughness; https://polyhaven.com/a/terlenka), credited in `CREDITS.md`.
- Art direction from the Wikimedia Commons references in `refs/` (sources and licences in
  `refs/SOURCES.md`); nothing from those images is copied into the game.

## Reference images (art direction only, not game assets)

`refs/` holds Wikimedia Commons photos fetched by `tools/refs/fetch_commons.py`, each with author,
licence and source in `refs/SOURCES.md`. Godot ignores the folder (`refs/.gdignore`).

## Weapon and first-person arms (Sketchfab, CC-BY 4.0) — 2026-10-21

Downloaded with `tools/assets/fetch_sketchfab.py` (licence checked before download, CC0/CC-BY only).
Full credits, links and our changes are in `CREDITS.md` (generated by `tools/assets/make_credits.py`).

| Folder | Asset | Author | Changes |
|---|---|---|---|
| `assets/weapons/rifle_carbine/` | Assault rifle M4A1 (2026-10-28; replaces the Adaptive Combat Rifle) | bobeer | CC-BY-4.0. Textures 4K → 2K (base and normal as JPEG); the sight maker's logo painted out with the housing below it (the colour map, 2026-10-28; its relief flattened out of the normal map too on 2026-11-27, `tools/textures/flatten_sight_mark.py`: it still showed in the light on the sight's back plate); in game the magazine is cut out of the mesh by `Viewmodel.MAG_BOX`, the top-rail laser box (`LASER_PARTS`) is hidden, the sight's two panes are cut out and drawn as clear glass (`Viewmodel.LENS_UV`) and its own reticle plate is left out (`RETICLE_UV`). Credited in `CREDITS.md` since 2026-11-27 (the record still named the rifle it replaced) |
| `assets/characters/nimr/` | Soldier Full Tactical Gear (LowPolyGameReady), downloaded by the owner 2026-10-28 | DanlyVostok (Sketchfab) | CC-BY-4.0. Textures to 2K/1K/512 JPEG (the shirt, trousers, plates and head also as `*_2k.jpg`, the original 2K, desktop only; the team camouflage prints `*_team0/1` made by tools/nimr_camo.py); on the helmet map a real country's flag patch (front and back) and a round skull badge painted out; AO maps renamed lower-case (case-sensitive exports) |
| `assets/weapons/classic/` | Classic Weapons Pack v1.1 (AK47, MP5, M14, M700, 1911, Mac10, Tec9; the lever-action left out), from the owner's download 2026-10-28 | Stein Games | CC0 1.0 (license.txt kept). Colour/normal 2K JPEG, RMAO 1K; the FBX files do not carry their textures, `ClassicGun.material` dresses them. No maker names shown in game |
| `assets/ui/weapons/` | The weapons' icons: our own models photographed side-on by `tools/weapon_icons.gd` (`color/`), and their light-grey shaded copies for the HUD slots (PUBG-like, made by a grey-scale map) | from the models above (rifle: bobeer, CC-BY-4.0, credit kept in the game's credits; dmr and pistol: Stein Games, CC0) and our procedural shotgun | Derived renders, no maker marks |
| `assets/ui/items/item_pills.png` | The pills' picture (the owner sent pictures of the other things; none of pills): our own bottle and capsules (GearModel) photographed by `tools/item_pictures.gd` | our own | Derived render, no maker marks |
| `assets/ui/items/item_laser.png` | The laser sight's picture (no picture of one was sent): our own laser module (AttachmentModel.laser) photographed by `tools/item_pictures.gd` | our own | Derived render, no maker marks |
| `assets/audio/world/syringe_cap.wav`, `syringe_inject.wav`, `pills_shake.wav`, `pills_swallow.wav` | Synthesised by `tools/audio/make_med_sounds.py` (2026-11-01) | our own | numpy |
| `assets/audio/world/breath_heavy_1.wav`, `breath_heavy_2.wav` | Synthesised by `tools/audio/make_breath_sounds.py` (2026-11-01) | our own | numpy |
| `assets/audio/world/splash_in.wav`, `splash_out.wav`, `swim_stroke_1.wav`, `swim_stroke_2.wav`, `bubbles.wav`, `heartbeat.wav` | Synthesised by `tools/audio/make_water_sounds.py` (2026-12-04): noise, bubble blips and sine thumps, procedural (water and a heartbeat, not recordings of anything) | our own | numpy |
| `assets/weapons/fp_arms/` | FP arms (CC-BY version, 2024) | DJMaesen (bumstrum) | Textures downscaled to 2K; posed by IK in game; colour map recoloured (our multicam, `tools/textures/make_fp_arms_camo.py`) and the bare finger tips covered with the gloves' own leather (`tools/textures/make_fp_arms_fingertips.py`) |

Rejected: "Animated FPS hands (rifle animation pack)" by Cransh. Its arms mesh matches, triangle for
triangle (14,852), bumstrum's earlier "FP Arms" that is licensed CC-BY-NC (non-commercial), so the
pack's CC-BY label cannot be relied on. It was not added to the repository.

## Poly Haven, the dressed street (CC0 1.0), downloaded 2026-10-27

The owner approved CC0 downloads from Poly Haven for one Riyadh street at the best quality reachable. Fetched with the API (`api.polyhaven.com/files`), glTF with 1k textures; the models' credits are also in `assets/models/polyhaven_credits.json`. Used by `CityMap._clutter` (scenes/maps/city_map.gd) and the wall shader (scenes/maps/building.gdshader).

| Folder | Asset | Authors | Source |
|---|---|---|---|
| `assets/textures/clay_block_wall/` | Clay Block Wall, 1K/2K PBR (the mud bricks where old plaster has fallen off) | Amal Kumar | https://polyhaven.com/a/clay_block_wall |
| `assets/textures/dry_ground_rocks/` | Dry Ground Rocks, 1K/2K PBR | Rob Tuytel | https://polyhaven.com/a/dry_ground_rocks |
| `assets/models/wooden_crate_01/` | Wooden Crate 01 (6,576 tris, 1k textures) | James Ray Cock | https://polyhaven.com/a/wooden_crate_01 |
| `assets/models/wooden_crate_02/` | Wooden Crate 02 (5,176 tris, 1k textures) | James Ray Cock, Jurita Burger | https://polyhaven.com/a/wooden_crate_02 |
| `assets/models/ceramic_vase_02/` | Ceramic Vase 02 (11,128 tris, 1k textures) | James Ray Cock | https://polyhaven.com/a/ceramic_vase_02 |
| `assets/models/planter_pot_clay/` | Planter Pot Clay (3,080 tris, 1k textures) | Amal Kumar | https://polyhaven.com/a/planter_pot_clay |
| `assets/models/plastic_monobloc_chair_01/` | Plastic Monobloc Chair 01 (3,356 tris, 1k textures) | Kuutti Siitonen | https://polyhaven.com/a/plastic_monobloc_chair_01 |
| `assets/models/exterior_aircon_unit/` | Exterior Aircon Unit (18,986 tris, 1k textures) | Monsta3D | https://polyhaven.com/a/exterior_aircon_unit |
| `assets/models/utility_box_01/` | Utility Box 01 (4,404 tris, 1k textures) | James Ray Cock | https://polyhaven.com/a/utility_box_01 |
| `assets/models/old_tyre/` | Old Tyre (2,880 tris, 1k textures) | MP | https://polyhaven.com/a/old_tyre |
| `assets/models/trashbag/` | Trashbag (4,482 tris, 1k textures) | Benny Weimer | https://polyhaven.com/a/trashbag |
| `assets/models/cardboard_box_01/` | Cardboard Box 01 (16,952 tris, 1k textures) | Rahul Chaudhary | https://polyhaven.com/a/cardboard_box_01 |

## Poly Haven, Historic Jeddah's walls (CC0 1.0), downloaded 2026-10-28

Under the owner's CC0 approval for Poly Haven. Used by the "hijazi" style in `CityMap._style_materials`: white plaster fallen off in patches over the coral stone.

| Folder | Asset | Authors | Source |
|---|---|---|---|
| `assets/textures/white_rough_plaster/` | White Rough Plaster, 1K/2K PBR (Jeddah's white plaster) | Rob Tuytel | https://polyhaven.com/a/white_rough_plaster |
| `assets/textures/plaster_stone_wall_02/` | Plaster Stone Wall 02, 1K/2K PBR (the coral stone, manqabi, under it) | Charlotte Baglioni | https://polyhaven.com/a/plaster_stone_wall_02 |
| `assets/textures/red_brick_plaster_patch_02/` | Red Brick Plaster Patch 02, 1K/2K PBR (the red brick under Cairo's fallen plaster; downloaded 2026-10-28) | Rob Tuytel | https://polyhaven.com/a/red_brick_plaster_patch_02 |

| `assets/vehicles/transport_plane/*` | The combat operation's plane: glTF, 25,500 triangles, six 1024 px textures (JPEG); the tail's emblem and serial, the roundels and a texture credit line painted out; the original texture bytes removed from the .bin | Dave Love, "Lockheed C-130 Hercules", Sketchfab, CC BY 4.0 (the real name stays in the credits only) |
| `assets/ui/icons/btn_*`, `veh_*`, `map_*`, `wpn_*`, `ammo_*`, `hud_*` | The owner's icons (his Gemini pictures, white on clear), 256 px | the owner's own |
| `assets/ui/items/*` | The owner's realistic pictures of the items and weapons (clear-backed .png, grey-backed .jpg), 256 px | the owner's own |
| `assets/ui/intro/tdm/`, `assets/ui/intro/story/` | The owner's opening videos for the team modes and the story, as pictures and sound | the owner's own |
| `assets/gear/backpack/*` | The backpack on every soldier's back (2,730 triangles); its textures as Godot extracted them, dressed in code (its file's specular-glossiness materials drew black) | DanlyVostok, Sketchfab, CC BY 4.0 (the owner's chosen link) |
| `assets/gear/kneepad/*` | Knee pads on every soldier (1,682 triangles); `kneepad_olive.jpg` and `straps_dark.jpg` re-coloured from the blue and orange originals | RivierKlee, Sketchfab, CC BY 4.0 (the owner's chosen link) |
| `assets/weapons/lmg/*` | The light machine guns' model (glTF, 1.01 m); its parts' places set by hand from its measured profile (`ClassicGun.GLB`) | DJMaesen, Sketchfab, CC BY 4.0 (the owner's chosen link; his first choice, a WWII MG 42, had a broken hierarchy: every part scaled ×68.7 and out of place) |
| `assets/audio/weapons/mag_in, mag_out, bolt, pump, shell_in, pin_pull, dry_fire, weapon_draw, impact_metal_1..5` | Recordings (Oct 29) in place of our synthesised handling sounds, cut and levelled (-18 LUFS): SpringySpringo's, BMacZero's and zer0_sol's reloads; BMacZero's metal impacts; qubodup's metal interactions (OpenGameArt, all CC0; the owner's download, woww_audio_cc0) | CC0 |
| `assets/audio/music/lobby_1..7.mp3, loading.ogg, plane.ogg` | The lobby's playlist (seven tracks, 11 min, MP3 80 kbps: this ffmpeg's vorbis encoder ignores bitrates), the loading screen's loop and the plane's music, levelled (-20/-22 LUFS) | yd "War on Water" (menu theme, chapters 1-3), Alexander Ehlers "Free Music Pack" (Great mission, Flags, Waking the devil), HaelDB "loading screen loop", cynicmusic "Battle Theme A" (OpenGameArt, CC0; the owner's download) |
| `assets/audio/ui/click, confirm, back, toggle` | Buttons' sounds | Kenney "Interface Sounds" (CC0; LICENSE-kenney.txt) |
| `assets/ui/match_maps/*.png` (riyadh, riyadh_olaya, jeddah, jeddah_hamra, cairo, cairo_downtown, damascus, dubai, abudhabi) | The minimap and the whole map: the owner's match maps, 2048 px, the map in a frame with a title, an A-J / 1-10 grid, a north arrow and a 200 m scale | Rendered by the owner (woww_match_maps.zip, 2026-10-29) from OpenStreetMap data, (c) OpenStreetMap contributors, ODbL 1.0; the credit "Map data © OpenStreetMap contributors" is shown on the whole map |
| `assets/characters/animations/ual/*.res` (crouch_walk, crouch_idle, sit_idle, drive; jump_start, jump_loop, jump_land, hit_chest, hit_head, roll from UAL1 and hit_knockback, lay_to_idle from UAL2, baked 2026-12-12 from CC0 mirrors of the same packs) | Clips for the soldiers' Rocketbox skeleton, baked by `tools/bake_ual.gd` | Quaternius, Universal Animation Library [Standard] (CC0 1.0; the owner's download, 2026-10-29) |
| `assets/characters/animations/style100/*.res` (swat_idle; swat_walk, swat_run, each ahead, _back, _left, _right) | The armed soldier's tactical gait: one looping gait cycle from each motion-capture take, cut by `tools/animation/bvh_loops.py` and baked onto the Rocketbox skeleton by `tools/animation/bake_bvh.gd` (`tools/animation/style100.sh` runs both). Only the BVH files used and Frame_Cuts.csv were fetched out of the 1.5 GB zip (HTTP range requests); the takes themselves are not in the repository | The 100STYLE Dataset - Ian Mason (Zenodo record 8127870, CC BY 4.0: credited in CREDITS.md) |

## The Unreal project's sounds (2026-10-30)

The Unreal project brings in no sound of its own. `unreal/Tools/import_sounds.py`, run once in the
editor, imports the same files listed above from `assets/audio/{weapons,footsteps,world}` (same
licences; the CC-BY 3.0 footsteps keep their credit in CREDITS.md) into `/Game/Audio/` and fills
`/Game/Audio/WowSoundSet`.

## The Unreal project's city, soldier and weapons (2026-12-29)

Nothing new was downloaded. `/Game/Cities` and `/Game/Soldier` are made from the files listed in this document, under
the same licences and credits (CREDITS.md): the city's textures and props, the NIMR body, the FP arms, the carbine and
the classic weapons, and the recorded motion. `/Engine` content is used where it is and not copied. No template or
marketplace content is in the repository.

## The Unreal project's wardrobe and store (2027-01-01)

Made from our own work only; nothing was downloaded.

| File(s) | What it is |
|---|---|
| `unreal/Content/Wardrobe/T_Cloth_*`, `T_Blobs`, `T_Gun_*` | The cloths' prints and the cities' weapon patterns: cut out of `assets/textures/city` and `assets/characters/nimr/textures/print_blobs.png` by `unreal/Tools/wardrobe_cards.py` |
| `unreal/Content/Wardrobe/Cards/C_*` | The store's cards: photographed in the game on its own soldier, weapon and parachute (`unreal/Tools/store_test.sh Cards`, then `wardrobe_cards.py photos`); the soldier's and the weapons' makers are named above |

## Poly Haven textures (CC0 1.0), downloaded 2026-10-31 (owner-approved)

Fetched with `tools/assets/fetch_polyhaven.py --textures 2k` (MD5-checked; credits in
`assets/models/polyhaven_credits.json` and CREDITS.md). Import settings set by
`tools/assets/fix_texture_imports.py` (VRAM-compressed, mipmaps, normal maps flagged), which also
fixed earlier sets that had been imported lossless without mipmaps.

| Folder | Asset | Authors | Source | Used by |
|---|---|---|---|---|
| `assets/textures/aerial_asphalt_01` | Aerial Asphalt 01 (30 m scan) | Rob Tuytel | https://polyhaven.com/a/aerial_asphalt_01 | city roads (`city_map.gd` `_streets`) |
| `assets/textures/cracked_concrete_wall` | Cracked Concrete Wall | Dimitrios Savva, Rico Cilliers | https://polyhaven.com/a/cracked_concrete_wall | not yet (war damage) |
| `assets/textures/broken_wall` | Broken Wall | Rob Tuytel | https://polyhaven.com/a/broken_wall | not yet (war damage) |
| `assets/textures/rock_face_03` | Rock Face 03 | Dario Barresi, Rico Cilliers | https://polyhaven.com/a/rock_face_03 | Tuwaiq's cliffs in Unreal (`unreal/Tools/import_desert.py`) |
| `assets/textures/weathered_brown_planks` | Weathered Brown Planks | Dimitrios Savva, Rico Cilliers | https://polyhaven.com/a/weathered_brown_planks | not yet (doors, shacks) |

The phones' 1K copies of these five sets are the 2K files halved (Lanczos, JPEG quality 90), made here
2026-10-31 (CC0 allows it); the unit test `test_every_2k_file_has_a_phone_copy` needs them.

The same files serve the Unreal project later (CC0 imports into any engine).

## Photographs on the Unreal project's signs and bills (CC0 1.0 and public domain), downloaded 2026-12-30

From Wikimedia Commons, each one's licence read there on that day (the ones marked "Unsplash" were given to Commons while Unsplash
itself was CC0, before June 2017). Each was looked at by eye: no legible brand, no face to be known, no place of prayer. Cut and
scaled to 900 px in `unreal/Tools/streets/photos/` (`SOURCES.csv` there says the same as this table), printed into
`/Game/Streets/Textures/T_StreetPrint` by `print_sheet.swift`. The shops, brands and films on the signs are made up.

| File | Used on | Title on Commons | Author | Licence | Source |
|---|---|---|---|---|---|
| `fruit.jpg` | greengrocer's board, newspaper | Fresh Oranges (Unsplash).jpg | Erol Ahmed erol | CC0 | https://commons.wikimedia.org/wiki/File:Fresh_Oranges_%28Unsplash%29.jpg |
| `juice.jpg` | juice shop's board | Orange Fruit (Unsplash).jpg | Keilidh Ewan keilidhewan | CC0 | https://commons.wikimedia.org/wiki/File:Orange_Fruit_%28Unsplash%29.jpg |
| `coffee.jpg` | kiosk's board, coffee poster | Coffee beans (Unsplash).jpg | Mark  Daynes markdaynes | CC0 | https://commons.wikimedia.org/wiki/File:Coffee_beans_%28Unsplash%29.jpg |
| `candy.jpg` | kiosk's board | Easter candy (Unsplash).jpg | Tim Gouw punttim | CC0 | https://commons.wikimedia.org/wiki/File:Easter_candy_%28Unsplash%29.jpg |
| `phone.jpg` | telephone shop's board | Hand holding iphone with a setting sun (Unsplash).jpg | Jordan McQueen jordanfmcqueen | CC0 | https://commons.wikimedia.org/wiki/File:Hand_holding_iphone_with_a_setting_sun_%28Unsplash%29.jpg |
| `shawarma.jpg` | shawarma shop's board | BBQ Skewers (Unsplash).jpg | Jessie Beck beatnomad | CC0 | https://commons.wikimedia.org/wiki/File:BBQ_Skewers_%28Unsplash%29.jpg |
| `fish.jpg` | fishmonger's board | Fish at the Market (Unsplash).jpg | Jakub Kapusnak foodiesfeed | CC0 | https://commons.wikimedia.org/wiki/File:Fish_at_the_Market_%28Unsplash%29.jpg |
| `bulb.jpg` | electrician's board | Glowing bulbs (Unsplash).jpg | Patrick Tomasso impatrickt | CC0 | https://commons.wikimedia.org/wiki/File:Glowing_bulbs_%28Unsplash%29.jpg |
| `keys.jpg` | locksmith's board | Greece padlocked fence (Unsplash).jpg | Jason Blackeye jeisblack | CC0 | https://commons.wikimedia.org/wiki/File:Greece_padlocked_fence_%28Unsplash%29.jpg |
| `toys.jpg` | toy shop's board | Yellow toy train (Unsplash).jpg | Dan Paul idantero | CC0 | https://commons.wikimedia.org/wiki/File:Yellow_toy_train_%28Unsplash%29.jpg |
| `tools.jpg` | workshop's board | Car Restoration Workshop (Unsplash).jpg | Igor Ovsyannykov igorovsyannykov | CC0 | https://commons.wikimedia.org/wiki/File:Car_Restoration_Workshop_%28Unsplash%29.jpg |
| `travel.jpg` | travel agent's board | A wing tip of an airplane (40118125441).jpg | U.S. Department of Agriculture | Public domain | https://commons.wikimedia.org/wiki/File:A_wing_tip_of_an_airplane_%2840118125441%29.jpg |
| `bike.jpg` | bicycle shop's board | Green bicycle leaning on the wall.jpg | www.Pixel.la Free Stock Photos | CC0 | https://commons.wikimedia.org/wiki/File:Green_bicycle_leaning_on_the_wall.jpg |
| `thread.jpg` | haberdasher's board | Pile of thread (Unsplash).jpg | Terri Bleeker terri_bleeker | CC0 | https://commons.wikimedia.org/wiki/File:Pile_of_thread_%28Unsplash%29.jpg |
| `plants.jpg` | seed shop's board | Weathered Pots (Unsplash).jpg | Igor Ovsyannykov igorovsyannykov | CC0 | https://commons.wikimedia.org/wiki/File:Weathered_Pots_%28Unsplash%29.jpg |
| `grocery.jpg` | grocer's board | Fresh Vegetable Produce (Unsplash).jpg | Sven Scheuermeier sveninho | CC0 | https://commons.wikimedia.org/wiki/File:Fresh_Vegetable_Produce_%28Unsplash%29.jpg |
| `barber.jpg` | barber's board | Head shaved by barber (Unsplash).jpg | Phùng Hải pminhai | CC0 | https://commons.wikimedia.org/wiki/File:Head_shaved_by_barber_%28Unsplash%29.jpg |
| `meat.jpg` | butcher's board | Steak and Herbs (Unsplash).jpg | Jez Timms jeztimms | CC0 | https://commons.wikimedia.org/wiki/File:Steak_and_Herbs_%28Unsplash%29.jpg |
| `glasses.jpg` | optician's board | Tortoise glasses (Unsplash).jpg | Keilidh Ewan keilidhewan | CC0 | https://commons.wikimedia.org/wiki/File:Tortoise_glasses_%28Unsplash%29.jpg |
| `oud.jpg` | concert poster (two inks) | Ūd MET DP340079.jpg | Manol (Emmanuel Venios) | CC0 | https://commons.wikimedia.org/wiki/File:%C5%AAd_MET_DP340079.jpg |
| `oldcity.jpg` | film poster, newspaper | 'Friendship alleys' in Yazd, Iran. (Unsplash).jpg | Sander van Dijk sandervd | CC0 | https://commons.wikimedia.org/wiki/File:%27Friendship_alleys%27_in_Yazd,_Iran._%28Unsplash%29.jpg |
| `ball.jpg` | match poster | Goalkeeper through the soccer goal net (Unsplash).jpg | Dan Gold danielcgold | CC0 | https://commons.wikimedia.org/wiki/File:Goalkeeper_through_the_soccer_goal_net_%28Unsplash%29.jpg |
| `tea.jpg` | tea poster, tin | GlassTeaPot(withYellowRoses).jpg | Vee-O | CC0 | https://commons.wikimedia.org/wiki/File:GlassTeaPot%28withYellowRoses%29.jpg |
| `kettle.jpg` | housewares' board, tea painted on a wall | Copper tea kettles (Unsplash).jpg | Athena Lam thecupandtheroad | CC0 | https://commons.wikimedia.org/wiki/File:Copper_tea_kettles_%28Unsplash%29.jpg |
| `dates.jpg` | date festival's poster | Dates 10-8-09-101309 copy.jpg | Loorie Cooper | Public domain | https://commons.wikimedia.org/wiki/File:Dates_10-8-09-101309_copy.jpg |
| `soap.jpg` | soap poster | Hand crafted soap (Unsplash).jpg | Kristina Balić daisyk9 | CC0 | https://commons.wikimedia.org/wiki/File:Hand_crafted_soap_%28Unsplash%29.jpg |
| `calligraphy.jpg` | exhibition's poster | Fountain pen nib (Unsplash).jpg | MJ S seikco | CC0 | https://commons.wikimedia.org/wiki/File:Fountain_pen_nib_%28Unsplash%29.jpg |
| `fair.jpg` | fair's poster | Ferris wheel at a fairground (Unsplash).jpg | 301+ Kim 301px | CC0 | https://commons.wikimedia.org/wiki/File:Ferris_wheel_at_a_fairground_%28Unsplash%29.jpg |
| `chess.jpg` | chess poster | Gold-Silver Chess Set.jpg | The People's Internet | CC0 | https://commons.wikimedia.org/wiki/File:Gold-Silver_Chess_Set.jpg |
| `lantern.jpg` | puppet theatre's poster | Lanterns at a bazaar (Unsplash).jpg | Wei Pan weipanux | CC0 | https://commons.wikimedia.org/wiki/File:Lanterns_at_a_bazaar_%28Unsplash%29.jpg |
| `race.jpg` | bicycle race's poster | Men cycling in Turin city (Unsplash).jpg | paolo candelo paolocandelo | CC0 | https://commons.wikimedia.org/wiki/File:Men_cycling_in_Turin_city_%28Unsplash%29.jpg |
| `heritage.jpg` | heritage week's poster | Camel Pit Stop (Unsplash).jpg | José Martín Ramírez C martinirc | CC0 | https://commons.wikimedia.org/wiki/File:Camel_Pit_Stop_%28Unsplash%29.jpg |
| `berries.jpg` | juice painted on a wall | Basket of raspberry (Unsplash).jpg | Ashim D’Silva randomlies | CC0 | https://commons.wikimedia.org/wiki/File:Basket_of_raspberry_%28Unsplash%29.jpg |
| `paint.jpg` | paints on a wall | Paint brushes (Unsplash).jpg | RhondaK Native Florida Folk Artist rhondak | CC0 | https://commons.wikimedia.org/wiki/File:Paint_brushes_%28Unsplash%29.jpg |
| `olives.jpg` | tin, soap painted on a wall | Olive Oil (Unsplash).jpg | Roberta Sorge robertina | CC0 | https://commons.wikimedia.org/wiki/File:Olive_Oil_%28Unsplash%29.jpg |
| `olives2.jpg` | tin | Bucket with olives and a ladle.jpg | Clem Onojeghuo clemono2 | CC0 | https://commons.wikimedia.org/wiki/File:Bucket_with_olives_and_a_ladle.jpg |
| `desert.jpg` | tin, newspaper | Camel train sunset. (Unsplash).jpg | Ron Fung oriz | CC0 | https://commons.wikimedia.org/wiki/File:Camel_train_sunset._%28Unsplash%29.jpg |
| `tomato.jpg` | tin | Tomatoes For Sale (Unsplash).jpg | Thomas Martinsen faceline | CC0 | https://commons.wikimedia.org/wiki/File:Tomatoes_For_Sale_%28Unsplash%29.jpg |
| `cheese.jpg` | tin | Greek feta.jpg | Jon Sullivan | Public domain | https://commons.wikimedia.org/wiki/File:Greek_feta.jpg |
| `almonds.jpg` | tin | Healthy Almond Snack (Unsplash).jpg | Juan José Valencia Antía juanantia | CC0 | https://commons.wikimedia.org/wiki/File:Healthy_Almond_Snack_%28Unsplash%29.jpg |
| `sea.jpg` | tin | Green Cliff Calm Sea (Unsplash).jpg | Blair Fraser mrblairfraser | CC0 | https://commons.wikimedia.org/wiki/File:Green_Cliff_Calm_Sea_%28Unsplash%29.jpg |
| `stadium.jpg` | newspaper | Cape Town Stadium, Cape Town, South Africa (Unsplash).jpg | Deklerk Basson dkbasson | CC0 | https://commons.wikimedia.org/wiki/File:Cape_Town_Stadium,_Cape_Town,_South_Africa_%28Unsplash%29.jpg |

Under the paint of the wooden and iron boards: Poly Haven's `weathered_brown_planks` and `rusty_metal_02` (CC0, already above).

## The cloth on the Unreal project's people (CC0 1.0), downloaded 2026-12-30

Poly Haven's scans, licence https://polyhaven.com/license (CC0). Photography: colormass; processing: Rico Cilliers. Colour, relief and
roughness at 1k, packed into one picture each by `unreal/Tools/people/cloth/pack.py`; the scans themselves are not in the repository.

| File in `unreal/Tools/people/cloth/` | Scan | Page | Used on |
| --- | --- | --- | --- |
| `cloth_cotton.png` | Rough Linen (`rough_linen`) | https://polyhaven.com/a/rough_linen | robes, shirts, headcloths |
| `cloth_wool.png` | Poly Wool Herringbone (`poly_wool_herringbone`) | https://polyhaven.com/a/poly_wool_herringbone | coats, cloaks, jackets |
| `cloth_crepe.png` | Crepe Georgette (`crepe_georgette`) | https://polyhaven.com/a/crepe_georgette | abayas, veils, scarves |

### The sign writers' fonts (SIL Open Font License 1.1), downloaded 2026-12-30

From https://github.com/google/fonts (`ofl/`), unchanged, each with its licence, in `unreal/Tools/streets/fonts/`. Only the pictures
of their letters are in the game, not the fonts.

| File | Family | Copyright |
|---|---|---|
| `ArefRuqaa-Bold.ttf` | Aref Ruqaa | The Aref Ruqaa Project Authors; Reserved Font Name EURM10 |
| `Rakkas-Regular.ttf` | Rakkas | Zeynep Akay |
| `Lalezar-Regular.ttf` | Lalezar | The Lalezar Project Authors |
| `Amiri-Bold.ttf` | Amiri | The Amiri Project Authors |
| `ReemKufi.ttf` | Reem Kufi | The Reem Kufi Project Authors; Reserved Font Name "Josefin Sans" |
| `Katibeh-Regular.ttf` | Katibeh | KB-Studio, Lasse Fister, Eduardo Tunni |
| `Jomhuria-Regular.ttf` | Jomhuria | KB-Studio, Lasse Fister, Sorkin Type Co, Khaled Hosny |
| `Gulzar-Regular.ttf` | Gulzar | The Gulzar Project Authors |

## Generated with Google Gemini (owner's Gemini Pro account), 2026-11-28

Owner-approved ("ابداء", 2026-11-28 09:55): Riyadh's surfaces and a soldier concept sheet made with Gemini's
image model in the owner's own account, conversation "Najdi Mud Wall Texture Generation". Google's terms: Google
does not claim ownership of what a user generates; using it is the user's responsibility, and Google gives no
indemnity for it. Every picture still carries Google's invisible SynthID mark; the small visible Gemini mark in
the bottom-right corner was cut away (tiling sets: the kept part is the top-left 86 %) or covered with wood cloned
from beside it (door and shutter), and the pictures' origin is recorded here, not hidden. Each prompt asked for an
original picture with no text, logos, flags or insignia; none shows any.

Turned into game texture sets by `tools/assets/make_pbr_set.py` (seamless by seam carving, normal/roughness/AO
estimated from the picture's fine detail, the colour map scaled in linear light to the mean brightness of the
scanned set named below, because a generated "photo" is exposed for the eye: the mud plaster came out four times
brighter than the scan). Layout as the Poly Haven sets: `<set>_{diff,nor_gl,rough,ao}_{2k,1k}.jpg`.

| Folder | Source picture (sha256 of the PNG Gemini gave, 2048 x 2048) | Prompt | Made with | Used by |
|---|---|---|---|---|
| `assets/textures/najdi_mud_plaster/` | `Gemini_Generated_Image_g2mi21g2mi21g2mi.png` (`9843c07d...`) | "a seamless tileable texture, orthographic straight-on flat view, of a traditional Najdi mud plaster wall from old Riyadh: sun-dried clay rendering with visible straw fibres, fine hairline cracks, small chips, gentle warm ochre and beige colour variation. Even, flat, shadowless lighting, no perspective, no objects, no text, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture." | `--tile --normal 2.2 --rough 0.92 --match clay_plaster` | Old Riyadh's walls (`CityMap._style_materials`, najdi) |
| `assets/textures/riyadh_old_paving/` | `Gemini_Generated_Image_gvt483gvt483gvt4.png` (`c8414ba5...`) | "...old worn limestone paving stones in a historic Riyadh square: irregular rectangular sandy-beige stones of slightly different sizes and tones, some cracked or chipped, one or two missing with packed dirt in the gap, fine wind-blown sand settled in the joints..." (same framing as above, top-down) | `--tile --normal 2.6 --rough 0.86 --match cobblestone_square` | Riyadh's paved lanes and pavements (`CityMap.paving_set`) |
| `assets/textures/desert_sand_ripples/` | `Gemini_Generated_Image_jb1acojb1acojb1a.png` (`7fdcd947...`) | "...fine desert sand from the outskirts of Riyadh: warm pale golden sand with soft wind ripples, a few small pebbles and grit, subtle colour variation... no footprints..." | `--tile --normal 1.6 --rough 0.95 --match gravelly_sand` | The open desert's sand (`MapKit.terrain_material` with no settled `town_set`: the towns' and the range's apron, the test world); the settled terrain keeps gravelly_sand |
| `assets/textures/palm_trunk_bark/` | `Gemini_Generated_Image_rma7pbrma7pbrma7.png` (`dad46d3a...`) | "a seamless tileable texture, straight-on orthographic flat view, of the rough fibrous bark of a date palm trunk: overlapping diamond-shaped stubs of cut old frond bases in rows, dry brown and grey fibres between them, natural colour variation. Even, flat, shadowless lighting, no perspective, no sky, no leaves, no text. Photorealistic, square 1:1, high detail, game PBR albedo texture." | `--tile --normal 3.0 --rough 0.9 --match old_planks_02` | Every city's palm trunks (`CityMap._palm_mesh`) |
| `assets/textures/najdi_door_planks/` | `Gemini_Generated_Image_dsgngadsgngadsgn.png` (`97ab267b...`) | "...weathered old wooden planks from a traditional Najdi house door in Riyadh: vertical acacia or tamarisk boards, sun-bleached grey-brown wood with dry cracks, faded hand-painted geometric triangle and line patterns in ochre, white and dark red, iron nail heads... no frame, no handles, no text..." | `--panel --normal 2.4 --rough 0.8 --match old_planks_02` | The Najdi towns' house doors (`CityMap._door_leaf_panel`, `openings.gdshader` part PART_DOOR); the leaf's UV rides in the vertex colour, so the facade mesh keeps none |
| `assets/textures/najdi_shutter/` | `Gemini_Generated_Image_blys7dblys7dblys.png` (`9e99f00a...`) | "a straight-on orthographic flat view of a small traditional Najdi window shutter from old Riyadh, filling the whole square image edge to edge: two narrow weathered wooden leaves with simple carved and painted geometric triangles in faded ochre and white, iron studs, dry cracks. Even, flat, shadowless lighting, no wall around it, no perspective, no text. Photorealistic, square 1:1, high detail, game albedo texture." | `--panel --normal 2.4 --rough 0.8 --match old_planks_02` | The Najdi towns' window shutters (`CityMap._shutter_leaf_panel`, `openings.gdshader` part PART_SHUTTER); the scan laid once across the two leaves, its UV in the vertex colour |
| `docs/art/soldier_turnaround_gemini.jpg` | `Gemini_Generated_Image_n7kanfn7kanfn7ka.png` (`b4578579...`, 2752 x 1536; kept at 2048 wide) | "a character turnaround sheet for a 3D modeller, an original fictional soldier for a realistic desert shooter game set in a Gulf city: front view, side view and back view side by side, full body, standing in a relaxed A-pose, orthographic, on a plain neutral light grey background. Outfit: generic tan and sand desert camouflage combat uniform (an invented pattern, not any real country's), tan plate carrier with magazine pouches, helmet with goggles, shemagh scarf around the neck, knee pads, desert boots, gloves. No flags, no national insignia, no unit patches, no brand logos, no text, no weapon. Realistic, photoreal concept art, even studio lighting, wide 16:9." | (as given) | Art direction only, not a game asset: the soldiers' look (finish item 3). Its pixel camouflage resembles the common desert digital patterns, so a modelled uniform gets its own pattern drawn, not this one copied. |

## Generated at run time (not in the repository)

| What | Made by | Terms |
| --- | --- | --- |
| The game's own spoken lines in Arabic: the story's radio lines and briefings, the soldiers' shouts (`assets/audio/voice/ar/<speaker>/<key>.wav`, `core/voice_lines.gd`) | `tools/audio/bake_voice.py` with the owner's text-to-speech service account (`WOW_TTS_PROVIDER`, `WOW_TTS_KEY`), each speaker's voice in `data/voice/voices.json`; or the owner's own recordings under the same names | The service's terms for the owner's account. Not made yet: no key on this Mac (2026-11-23). Not usable: macOS's own voices (Apple's licence: personal, non-commercial use only) and Piper's Arabic voice (fine-tuned from its English "lessac" voice, whose Blizzard 2013 data is licensed for research only, commercial voice products excluded). |
| The Living World's spoken lines (`living_voice`, schema 16) | The owner's text-to-speech service account (Google Cloud Text-to-Speech or ElevenLabs), from the people's own lines | The service's terms for the owner's account. ElevenLabs voices from its library: check each voice's commercial-use terms before choosing it. |
