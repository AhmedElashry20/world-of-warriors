# Gemini prompts for the cities' own surfaces (2026-12-04)

Why: only Riyadh (style `najdi`) has surfaces made for it (`docs/ASSETS.md`, "Generated with Google Gemini").
Every other city draws a generic scanned set (`CityMap._style_materials`, `CityMap.paving_set`). The maps carry
eight styles (`data/maps/*.json`, key `style`); one wall set and one paving set per style covers every city:

| Style | Cities (district) | Wall now | Paving now |
|---|---|---|---|
| `cairene` | Cairo (Al-Muizz Street), Cairo downtown, Khartoum (Arab Souq) | grey_plaster_03 over red_brick_plaster_patch_02 | cobblestone_square |
| `damascene` | Damascus (Old City), Beirut (Downtown), Amman (Al-Balad) | grey_plaster_03 tinted beige (was beige_wall_002, grainless; 2026-12-04) | cobblestone_square |
| `gulf` | Dubai (Al Fahidi), Deira | grey_plaster_03 tinted cream (2026-12-04) | gravelly_sand ground, cobblestone_square pavements |
| `gulf_modern` | Abu Dhabi (Qasr Al Hosn) | concrete_wall_008 | concrete_wall_008 |
| `hijazi` | Jeddah (Al-Balad, Hamra) | white_rough_plaster over plaster_stone_wall_02 | cobblestone_square |
| `baghdadi` | Baghdad (Al-Mutanabbi) | large_sandstone_blocks_01 tinted buff (the tinted red-brick scan looked like camouflage; 2026-12-04) | cobblestone_square |
| `maghrebi` | Algiers (Casbah), Tripoli (Old City) | grey_plaster_03 + whitewash in the shader (2026-12-04) | cobblestone_square |

## How to use (the owner, or the next run)

1. In Gemini (the owner's account) make each picture with its prompt below. One picture per prompt, square 1:1.
2. Save the PNG anywhere, for example `~/Downloads/gemini/<folder>.png` (the folder name below).
3. From the repository root run the `make_pbr_set.py` line of that row. It crops away Gemini's corner mark
   (keeps the top-left 86 %), makes the picture seamless, writes `assets/textures/<folder>/<folder>_{diff,nor_gl,rough,ao}_{2k,1k}.jpg`
   and scales the brightness to the scanned set named by `--match`.
4. Make the phones' copies if the unit test asks (`test_every_2k_file_has_a_phone_copy`): the script already writes the 1k files.
5. Paste the code line of the row (see "Code" below), run the unit and city suites, take pictures with
   `tools/look_shot.gd` (`--wow-map=<city>`), then add a row to `docs/ASSETS.md` (folder, sha256 of the PNG,
   the prompt, the make_pbr_set arguments, what uses it) as the Riyadh rows do. Do not commit the source PNG.
6. A wall set's mean colour is also needed by the far proxies: measure it and add it to `CityMap.WALL_MEANS`
   (command under "Code").

Every prompt ends with the same clause so none shows text, flags or logos. Gemini keeps an invisible SynthID mark; note it in ASSETS.md as for Riyadh.

Common frame (put at the start of each prompt): "a seamless tileable texture, orthographic straight-on flat view, of ..."
Common ending: "Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."

## Walls

All use `--tile`. Command shape: `python3 -I tools/assets/make_pbr_set.py <png> <folder> --tile --normal N --rough R --match <scanned>`.

### cairene: `assets/textures/cairo_limestone_wall/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of the weathered wall of an old Mamluk-era building in Islamic Cairo: soft honey-yellow and pale grey limestone courses of unequal height with worn edges, patches where old cream lime plaster has flaked off, fine cracks, dust and soot staining in the joints, gentle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/cairo_limestone_wall.png cairo_limestone_wall --tile --normal 2.4 --rough 0.9 --match grey_plaster_03`
Code (`_style_materials`, "cairene"): `"wall": MapKit.building("cairo_limestone_wall", 2.0, "2k", Color(0.97, 0.92, 0.84), "red_brick_plaster_patch_02"),` (keep the brick patches or pass `""` if the picture already shows flaked plaster).
Also add `"cairo_limestone_wall": Color(r, g, b)` to `WALL_MEANS`.

### damascene: `assets/textures/damascus_ablaq_stone/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of an old Damascus house wall: alternating courses of creamy white limestone and dark grey basalt (ablaq banding), each course about one hand high, lime mortar joints, light wear, fine dust, small chips, gentle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/damascus_ablaq_stone.png damascus_ablaq_stone --tile --normal 2.6 --rough 0.88 --match beige_wall_002`
Code ("damascene"): `"wall": MapKit.building("damascus_ablaq_stone", 2.0, "2k", Color(0.95, 0.9, 0.82)),` (replaces the grey_plaster_03 line)
Beirut and Amman share it. If the owner wants Beirut and Amman lighter, a second set `levant_limestone_wall` (prompt: same, "pale honey-coloured Levantine limestone ashlar blocks, no dark courses") can be selected by `data["city"]`.

### gulf: `assets/textures/gulf_coral_plaster/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of the wall of an old Dubai house at Al Fahidi: sea-coral stone and gypsum lime plaster in warm sandy cream, fine pits and shell fragments visible in the render, hairline cracks, sun-bleached, a little salt staining, gentle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/gulf_coral_plaster.png gulf_coral_plaster --tile --normal 2.0 --rough 0.9 --match beige_wall_002`
Code ("gulf"): `"wall": MapKit.building("gulf_coral_plaster", 2.0, "2k", Color(0.98, 0.94, 0.86)),`

### gulf_modern: `assets/textures/gulf_precast_render/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of a modern Gulf city building facade finish: pale sand-coloured cement render over precast concrete panels with fine panel joints every two metres, light dust, faint rain-free streaks, tiny pits, subtle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/gulf_precast_render.png gulf_precast_render --tile --normal 1.6 --rough 0.85 --match concrete_wall_008`
Code ("gulf_modern"): `"wall": MapKit.building("gulf_precast_render", 3.0, "2k", Color(0.95, 0.93, 0.88)),`

### hijazi: `assets/textures/hijazi_coral_manqabi/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of an old Jeddah Al-Balad house wall: manqabi fossil coral stone blocks, pale grey-cream with visible pores and fossil texture, partly covered by thin white lime plaster that has flaked in patches, grey lime mortar, salt weathering, gentle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/hijazi_coral_manqabi.png hijazi_coral_manqabi --tile --normal 2.6 --rough 0.9 --match plaster_stone_wall_02`
Code ("hijazi"): `"wall": MapKit.building("hijazi_coral_manqabi", 1.8, "2k", Color(0.97, 0.94, 0.9)),` (the second `plaster_stone_wall_02` overlay argument can then be dropped).

### baghdadi: `assets/textures/baghdad_fired_brick/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of an old Baghdad wall of buff yellow fired-clay bricks (Abbasid-era style): small flat bricks in neat running bond, warm straw-yellow to light brown, thin pale mortar, slightly eroded edges, a few darker burnt bricks, fine dust, gentle colour variation. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/baghdad_fired_brick.png baghdad_fired_brick --tile --normal 2.8 --rough 0.9 --match red_brick_plaster_patch_02`
Code ("baghdadi"): `"wall": MapKit.building("baghdad_fired_brick", 1.2, "2k", Color.WHITE),` (replace the current `large_sandstone_blocks_01` line with its buff tint).

### maghrebi: `assets/textures/maghrebi_lime_whitewash/`
Prompt: "a seamless tileable texture, orthographic straight-on flat view, of a whitewashed lime-plaster wall in an old North African medina (Algiers Casbah): bright chalky white with a very slight blue-grey and cream tint, hand-trowelled uneven surface, hairline cracks, small chips showing grey stone beneath, faint dust. Even, flat, shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags, no borders. Photorealistic, square 1:1, high detail, suitable as a game PBR albedo texture."
Command: `python3 -I tools/assets/make_pbr_set.py ~/Downloads/gemini/maghrebi_lime_whitewash.png maghrebi_lime_whitewash --tile --normal 1.8 --rough 0.9 --match white_rough_plaster`
Code ("maghrebi"): `"wall": MapKit.building("maghrebi_lime_whitewash", 2.0, "2k", Color.WHITE),` (leave the shader `whitewash` at 0: the picture is already white).

## Paving (lanes and pavements)

All `--tile`, `--match cobblestone_square` unless stated. The code line is the same shape for all: make
`CityMap.paving_set()` return the folder by style and add the folder to `PAVING_SCALE` (1.3 if about seven stones
across, 1.0 if twelve):

```
const PAVING_BY_STYLE := {"najdi": "riyadh_old_paving", "cairene": "cairo_basalt_paving", "damascene": "damascus_old_paving",
	"gulf": "gulf_sand_pavers", "gulf_modern": "gulf_interlock_pavers", "hijazi": "hijazi_coral_paving",
	"baghdadi": "baghdad_brick_paving", "maghrebi": "maghrebi_stone_paving"}
func paving_set() -> String:
	return PAVING_BY_STYLE.get(String(data.get("style", "najdi")), "cobblestone_square")
```
(Only add an entry once its folder exists: `MapKit.ground` skips a missing map silently.)

Common ending for paving prompts: "Top-down orthographic flat view, even shadowless lighting, no perspective, no objects, no people, no text, no logos, no flags. Photorealistic, square 1:1, high detail, game PBR albedo texture."

| Folder | Prompt (start with "a seamless tileable texture, ") | make_pbr_set arguments |
|---|---|---|
| `cairo_basalt_paving` | "of the street paving of Al-Muizz Street in old Cairo: large irregular dark grey basalt and pale limestone slabs, worn smooth and slightly polished in the middle, thin joints packed with dust, a few cracked slabs." | `--tile --normal 2.4 --rough 0.8 --match cobblestone_square` |
| `damascus_old_paving` | "of old Damascus lane paving: large irregular black basalt flagstones (ablaq cobbles) with pale limestone inserts, polished by centuries of feet, small gaps with dry earth." | `--tile --normal 2.4 --rough 0.78 --match cobblestone_square` |
| `gulf_sand_pavers` | "of a heritage-district path in old Dubai: sand-coloured coral-stone slabs and rough cream paving blocks, wind-blown sand settled in every joint, slightly uneven." | `--tile --normal 2.0 --rough 0.9 --match cobblestone_square` |
| `gulf_interlock_pavers` | "of a modern Gulf city pavement: interlocking rectangular concrete pavers in a herringbone pattern, sand-beige and grey, light dust, a few oil stains and small chips." | `--tile --normal 1.8 --rough 0.88 --match cobblestone_square` |
| `hijazi_coral_paving` | "of an old Jeddah Al-Balad alley: rough pale coral-stone flags and packed sandy earth between them, salt-whitened, worn." | `--tile --normal 2.4 --rough 0.9 --match cobblestone_square` |
| `baghdad_brick_paving` | "of an old Baghdad street near Al-Mutanabbi: flat buff fired-clay brick paving in herringbone, worn and dusty, some bricks broken, mortar gaps with sand." | `--tile --normal 2.4 --rough 0.9 --match cobblestone_square` |
| `maghrebi_stone_paving` | "of a Casbah stepped alley in an old North African medina: irregular grey-white limestone flags, smoothed by feet, joints with lime and dust." | `--tile --normal 2.4 --rough 0.8 --match cobblestone_square` |

## Other surfaces worth a prompt later (not needed for the table above)

- Water (all cities): not a Gemini job: done as shader work in stage 3 (`scenes/world/city_water.gdshader`).
- Roofs and parapets per style: `a seamless tileable top-down flat view of <flat roof of tar and dust / terracotta-free Gulf roof: bare concrete with sand drifts>`; used by `CityMap._extrude` roof material (one set shared by all).
- Doors and shutters per style, as `najdi_door_planks` / `najdi_shutter` (`--panel`): Cairo (carved dark wood mashrabiya panel), Damascus (studded double door), Jeddah (green-painted roshan shutter), Maghrebi (blue-studded door). Prompts follow the Najdi ones in ASSETS.md with the style's wood and paint; the code hook is `CityMap._door_leaf_panel` and `_shutter_leaf_panel`, now keyed to Najdi only.

## Measuring a new wall's mean colour (for `WALL_MEANS`)

```
python3 -I -c "from PIL import Image; import numpy as np; a=np.asarray(Image.open('assets/textures/<folder>/<folder>_diff_1k.jpg').convert('RGB').resize((64,64)),dtype=np.float32)/255; l=np.where(a<=0.04045,a/12.92,((a+0.055)/1.055)**2.4); print(l.reshape(-1,3).mean(0).round(3))"
```
