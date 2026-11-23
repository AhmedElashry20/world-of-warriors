# Real Arab city districts

Six real districts, each under its real name, built from open map data:

| Map key    | City      | District        | Style       |
|------------|-----------|-----------------|-------------|
| `riyadh`   | الرياض     | الديرة (Al-Dirah, Al Masmak) | Najdi |
| `jeddah`   | جدة        | البلد (Al-Balad, Historic Jeddah) | Hijazi |
| `cairo`    | القاهرة    | شارع المعز (Al-Muizz Street) | Cairene |
| `damascus` | دمشق       | دمشق القديمة (Old City)     | Damascene |
| `dubai`    | دبي        | الفهيدي (Al Fahidi)         | Gulf |
| `abudhabi` | أبوظبي     | قصر الحصن (Qasr Al Hosn)    | Gulf, modern |
| `riyadh_olaya` | الرياض | العليا (Al-Olaya)            | Gulf, modern |
| `jeddah_hamra` | جدة    | الحمراء (Al-Hamra)           | Gulf, modern |
| `cairo_downtown` | القاهرة | وسط البلد (Downtown)     | Cairene |
| `amman`    | عمّان      | وسط البلد (Al-Balad)        | Damascene |
| `deira`    | دبي        | ديرة (Deira)                | Gulf |
| `baghdad`  | بغداد      | المتنبي (Al-Mutanabbi, Al-Qishla) | Baghdadi |
| `tripoli`  | طرابلس     | المدينة القديمة (Old City, the Red Castle) | Maghrebi |
| `algiers`  | الجزائر    | القصبة (the Casbah)          | Maghrebi |
| `beirut`   | بيروت      | وسط البلد (Downtown, Nejmeh Square) | Damascene |
| `khartoum` | الخرطوم    | السوق العربي (the Arab Souq) | Cairene |

## Playing

- Main menu → online range → "Arab cities": a 4 v 4 team match with bots in the chosen district.
- From the command line: `godot --path . -- --wow-host --wow-map=cairo --wow-match=tdm`
  (add `--wow-time=night` for the night lights). Clients join as usual.
- The fight takes a 360 m square of the district (the densest part, the district's fort inside
  it when there is one); concrete barriers close the streets at its edge; the rest of the district
  stands round it.

## What is in a district

Every building on its real footprint at its height; streets at their widths with their names;
city walls and gates; water; forts with round towers; mosques with a dome on a drum and a
balconied minaret (closed: no fighting in mosques); windows and doors by style (Najdi triangles and
crenellations, Gulf wind towers, Cairo and Damascus mashrabiyas, Damascus ablaq); palms and street
lamps; asphalt main roads; per-building tints; night lights. In the fighting area three houses in
four can be entered (14-1200 m², up to 14 corners, a door onto open ground), each with things lying
in it in a combat operation (one, and one more per 60 m² up to four), two-storey ones with a stair to an upper floor whose windows are
real openings, and where the house is low enough (Riyadh, Damascus, Dubai) a second flight up
onto the flat roof behind its parapet; bots patrol the streets and hold places inside those houses. Townspeople walk the
streets, dressed as in that city; crowds and distant traffic are heard.

## Streets and roofs (2026-11-02)

These are in the fighting area only, each drawn in CityMap. City checks are in
`tests/run_city_tests.gd`.

- **Pavements** (`_sidewalks`):
  - along the asphalt streets (not motorways or trunk roads), a kerb 0.14 m high and a paved walk up
    to 2 m wide, narrower where a building stands closer;
  - the kerbs of primary and secondary streets are painted black and yellow;
  - walked onto over short ramps, with the collision on the server too.
- **Zebra crossings and stop lines** (`_crossings`): on each asphalt way where three or more meet,
  with a stop line across the lanes coming in.
- **Road lines** (`_lane_lines`): a solid edge line inside each kerb on streets 7 m or wider, and
  dashed lane lines on streets 14 m or wider.
- **Shops on modern ground floors** (`_shopfront`, `_shopfront_signs`; Olaya, Abu Dhabi, Jeddah
  Al-Hamra): glass bays with a coloured sign band, the owner's Arabic sign pictures on about half.
- **Air conditioners** (`_ac_unit`): split units under about one upper window in three, in the Gulf
  and Cairo styles.
- **Roofs** (`_roof_props`, not the old Najdi and Hijazi mud houses):
  - water tanks, which are cover with collision;
  - satellite dishes;
  - kept clear of roof stairs and the bots' roof places.
- **Over the roof's parapet:** a running jump vaults it (`NetPlayer._vault_over`, 0.75 s).
- **Pictures:** `docs/shots/sidewalks_before_after.png`, `shopfronts_before_after.png`,
  `shop_signs_before_after.png`, `lane_lines_before_after.png`, `stop_lines_before_after.png`,
  `roof_tanks_cairo.png`; `tools/sidewalk_shot.gd` takes the street ones.

## The Arab world map

All 22 countries with their cities, towns and main roads, as one map: see `docs/WORLD_MAP.md`.

## Data and licence

- OpenStreetMap (streets, names, landmarks, named buildings): (c) OpenStreetMap contributors,
  ODbL 1.0.
- Microsoft Global ML Building Footprints (the buildings OSM lacks): ODbL 1.0.
- The district files in `data/maps/*.json` are derived from these (ODbL 1.0). The credits are in
  `CREDITS.md`, shown in the pause panel in a district, and must stay with any release.
- No satellite imagery or commercial map data is used (their terms forbid it).

## Adding or refreshing a district

1. Add the district to `CITIES` in `tools/maps/import_city.py` (names in English and Arabic, the
   bounds as south, west, north, east, the style, the usual number of floors) and its country's
   region name to `REGION` in `tools/maps/fetch_city.py`; add the key to `CityMap.CITIES` and
   `MAPS` in `scenes/range/range.gd`.
2. Fetch its data into a new folder (downloads ask first: the footprint tile is 15-100 MB):
   `python3 -I tools/maps/fetch_city.py <key> <folder>`
3. Import it (the fetch prints this line): `python3 -I tools/maps/import_city.py <key>
   <folder>/osm.json <folder>/tile.csv.gz data/maps/<key>.json <folder>/relations.json`
   Then `python3 -I tools/maps/districts_index.py` (the district's place on the Arab world's map,
   `data/world/districts.json`) and `godot --headless --path . --script res://tools/world_fixture.gd`
   (the Unreal rules' fixture).
4. The city round it (2026-11-22): `python3 -I tools/maps/skyline.py <country file.osm.pbf> <key> [<key> ...]`
   writes `data/maps/<key>_skyline.json` from the owner's extract (no download): how much of each 50 m
   square within 1.5 km of the district is built on and how high, and the buildings of 30 m and more
   within 12 km on their own footprints (`CityMap._skyline` draws them past the district's edge, client only;
   add the key's height default to `SURROUND_LEVELS`). A minute for a small country, about ten for the Gulf's.
5. Check it: `godot --headless --path . --script res://tests/run_city_tests.gd` and
   `godot --headless --path . --script res://tests/run_match_tests.gd -- <key>`; look at it with
   `godot --path . -- --wow-host --wow-map=<key> --wow-city-shots=<dir>`.

## Jeddah (from a local extract, no download)

Historic Jeddah was cut from the owner's own Geofabrik file (`gcc-states-261024.osm.pbf`) with
`tools/maps/pbf_extract.py <file.osm.pbf> 21.4815 39.1825 21.4895 39.1915 <dir>`. It is a pure-Python
PBF reader: no library, no network. Then `import_city.py jeddah <dir>/osm.json <empty.csv.gz>
<out.json> <dir>/relations.json`.
- OpenStreetMap buildings only: no Microsoft footprint tile was downloaded. 254 buildings (fewer
  than stand there) and 170 streets, of which 15 are named.
- Named points (museums, attractions) name the unnamed building they stand in. `KNOWN_MOSQUES`
  marks the Al-Shafi'i Mosque, which the data tags only as an attraction.
- Its landmark is the Matbouli House Museum: historic houses rank after forts, palaces, khans and
  souqs, so the other cities keep theirs.
- "Hijazi" style: white plaster fallen off in patches over the coral stone, and the rawasheen, wide
  wooden bays up two floors at a time, each house's painted its own colour.

## Baghdad (2026-11-06, from a local extract, no download)

Old Baghdad's Al-Rusafa was cut from the owner's Iraq file (`iraq-261024.osm.pbf`, 91 MB, a minute) with
`tools/maps/pbf_extract.py <file> 33.3370 44.3840 33.3450 44.3950 <dir>`, then imported with an empty
footprint file: 1,238 OpenStreetMap buildings, 299 streets and the Tigris.
- Al-Mutanabbi Street, Al-Rasheed Street, Al-Saray Market, Al-Shorja; Al-Mustansiriya Madrasah, Khan
  Marjan, Bayt Al-Hikma, the Haydar Khana and Al-Khafafin mosques; Al-Shuhada bridge across the river.
- The river: OpenStreetMap maps the Tigris as a multipolygon whose two banks were cut at the box's edge;
  `chain_pieces` in `import_city.py` joins them end to nearest end into one shape (`water`).
- The fighting area is centred on the district's own "focus" (`CityMap._focus_square`), Al-Mutanabbi
  Street and Al-Qishla, instead of the densest square, which left both at its edge; set 60 m east of
  the first try so no water lies in it (water is drawn, not swum). Al-Qishla (the Ottoman barracks
  and clock tower) is the landmark: "قشلة" and "سراي" count as landmarks now.
- "Baghdadi" style: bare yellow brick (the red-brick scan tinted to fired clay's buff), the
  shanasheel (every other upper-floor window a wooden bay, dark varnished or painted turquoise or
  blue), balconies, split air conditioners, date palms. Townspeople in everyday clothes ("levant").
- City suite: `33 checks, 0 failed` (325 open houses in the fighting area); match suite on it
  `31 checks, 0 failed`.

## Tripoli (2026-11-15, from a local extract, no download)

Tripoli's old city (Libya) was cut from the owner's Libya file (`libya-261024.osm.pbf`, 77 MB) with
`tools/maps/pbf_extract.py <file> 32.8930 13.1740 32.9010 13.1840 <dir>`, then imported with an empty
footprint file: 1,681 OpenStreetMap buildings, 181 streets, the city wall and two gates.
- Chosen by counting: of ten old cities cut from the owner's files the same way, it has the most buildings
  mapped (Tripoli 1,685, Algiers' Casbah 1,320, Khartoum 947, Beirut 321, Doha 275, Muscat 230, Manama 200,
  Kuwait 167, Fes 122, Tunis 53; Old Sana'a 27: not enough for a district without a footprint download).
- The Red Castle (As-Saraya Al-Hamra) and its lake, the clock tower's square, Souq Al-Mushir, the Gurgi,
  Qaramanli and Shayeb Al-Ain mosques, the Arch of Marcus Aurelius, Bab Darghouth.
- The sea: OpenStreetMap maps a coast as a line (`natural=coastline`, land on the left hand), not a
  shape. `sea_polygons` in `import_city.py` closes it round the box's edge on the sea's side (`water`, with
  `"sea": true`): the harbour in the north-east corner.
- The lanes: a medina's lanes are two or three metres wide, drawn as lines between houses drawn to their
  walls; a corner drawn a metre across a lane's line stopped everyone there (the route to an upstairs room
  ended 12 m short). `clear_lanes` (the district's `"clear_lanes": 1.4`) moves each such corner back to
  1.4 m from the line on its building's side: 497 corners. Only districts that ask for it.
- The fighting area is centred on the clock tower's square and Souq Al-Mushir (`focus`), with the Red
  Castle inside it; the lake's west edge lies in it (someone in the water is put on the bank, as elsewhere).
- "Maghrebi" style: whitewashed walls, small windows set high, doors and shutters painted green or blue,
  paved lanes, a few palms. Townspeople in everyday clothes ("levant"). Unpictured so far (no game windows
  on the Mac without the owner's yes).
- Its lanes are mostly unnamed in the data (8 of 58 street points near the fighting): the place-name check
  expects a tenth there, as a quarter in Jeddah; no names made up.
- The Arch of Marcus Aurelius is a stone public building (`kind_of`: a monument or ruin mapped as a building is
  not a house to walk into); a Roman arch's own shape is not made. No official
  server for it in `data/online/servers.json` (it is played on the mode's first server's rules, or hosted).
- City suite: `397 checks, 0 failed` (13 districts; 208 open houses, 121 with a stair, 112 shelters in
  Tripoli); match suite on it `31 checks, 0 failed`.

## Algiers (2026-11-15, from a local extract, no download)

The Casbah of Algiers was cut from the owner's Algeria file (`algeria-261024.osm.pbf`, 301 MB) with
`tools/maps/pbf_extract.py <file> 36.7820 3.0560 36.7900 3.0660 <dir>`, then imported with an empty footprint
file: 1,671 OpenStreetMap buildings and 1,026 streets (582 of them footways, 112 flights of steps: the Casbah
climbs a hill; the ground here is flat).
- The Ketchaoua Mosque, the Great Mosque and the New Mosque, Ali Betchine's and Sidi Ramadan's; Dar Hassan
  Pacha and the Raïs' palace (forts in the data); Dar Es-Souff; Martyrs' Square; Bab El Oued and Bab El Bhar.
- The fighting area is centred on the lower Casbah by Dar Es-Souff (`focus`). No sea in the box (the harbour's
  quays fill its east side); four small pools.
- "Maghrebi" style, as Tripoli; the way to Mecca is the district's own (`"qibla": 105`, read by `CityMap`
  before the style's). Houses of two floors, so their roof terraces are reached from inside (a taller open
  house has no flight to its roof yet, as in Cairo).
- `clear_lanes` moved 2,905 corners here (lanes on every side of most houses). A house whose shape the moves
  would spoil (its sides crossing, or most of it gone) is left as drawn (`simple`): the first import without
  this broke a footprint's triangles.
- Found by the suite here: a roof flight starting at a sharp corner could not be stepped onto (the wall beside
  its foot leans over it). `CityMap._stair_for` gives no roof flight from such a corner, in every district.
- Its lanes are well named in the data: 122 of 142 street points near the fighting.
- City suite: `430 checks, 0 failed` (14 districts; 305 open houses, 14 flights to a roof, 299 shelters in
  Algiers); match suite on it `31 checks, 0 failed`. Unpictured (no game windows on the Mac without the
  owner's yes).

## Beirut (2026-11-15, from a local extract, no download)

Beirut's centre was cut from the owner's Lebanon file (`lebanon-261024.osm.pbf`, 53 MB) with
`tools/maps/pbf_extract.py <file> 33.8930 35.4990 33.9010 35.5100 <dir>`, then imported with an empty footprint
file: 328 OpenStreetMap buildings (big blocks of four to seven floors) and 358 streets; the sea in the
north-east corner (`sea_polygons`).
- Nejmeh Square (the fighting area's centre), the Council of Deputies, the Grand Serail's hill, Martyrs' Square,
  the Roman baths, the souks; Al-Omari and Muhammad al-Amin mosques, the cathedrals and churches and the
  synagogue: fifteen places of worship, none ever fought in.
- A tomb or a mausoleum counts as a place of worship now (`kind_of`): the one by Martyrs' Square came in as a
  plain building one metre high. A height under a floor's is taken as one floor's (`levels_for`); four small
  buildings of Algiers came up from 1.0 m to 3.4 m by it.
- Drawn in Damascus's stone ("damascene": the same limestone, bays and balconies); the way to Mecca is the
  district's own (`"qibla": 164`). Its own look (the French mandate's arcades, red tile roofs) is not made.
- 21 open houses only (the blocks are tall and few): a district of streets and squares more than of rooms.
- City suite: `459 checks, 0 failed` (15 districts); match suite on it `31 checks, 0 failed`. Unpictured.

## Khartoum (2026-11-15, from a local extract, no download)

Khartoum's centre was cut from the owner's Sudan file (`sudan-261024.osm.pbf`, 205 MB) with
`tools/maps/pbf_extract.py <file> 15.5980 32.5260 15.6060 32.5360 <dir>`, then imported with an empty footprint
file: 953 OpenStreetMap buildings on a grid of 97 streets, the Arab Souq south of the Blue Nile (the river is
north of the box).
- Few landmarks in the data: clinics and hospitals keep their names (public places); the Great Mosque is at the
  box's west edge. No landmark in the fighting area, which is centred on the densest square.
- Drawn in Cairo's plaster over brick ("cairene": the Nile valley's), three floors; the way to Mecca is the
  district's own (`"qibla": 49`). Townspeople in Cairo's clothes for now. Its own look is not made.
- 212 open houses, none with a flight to its roof (three floors, as Cairo's).
- City suite on it `29 checks, 0 failed`; match suite `31 checks, 0 failed` twice (a first run: 1 failed, "a
  team's UAV sends its bot to see its nearest enemy (state 0, 0 UAV reports)", not seen again in two runs);
  combat operation `62 checks, 0 failed`. Unpictured.

## Into Unreal: the districts as glTF tiles (2026-10-31)

As in the reference videos, the real neighbourhood is laid out first (the blockout) and dressed with art after:

1. `python3 unreal/Tools/district_to_gltf.py <name>` (or `--all`): `data/maps/<name>.json` becomes `unreal/Import/Districts/<name>/`:
   - `tile_<i>_<j>.glb`: buildings with walls and flat roofs on their real footprints and heights, streets at their real widths cut at the district's edge, and the ground. One tile per World Partition cell, 256 m.
   - `district.json`: street names (en/ar) with their middle and direction, named buildings, the box, and the credits.
   - The output is generated, not kept in the repository.
2. In the Unreal Editor, `unreal/Tools/import_district.py <name>`:
   - imports the tiles and places them in the open level;
   - checks north against WowConvert's axes (north is +X) and turns them if the importer did otherwise;
   - swaps the blockout materials for real ones named in `unreal/Tools/district_materials.json`.
3. Then the art goes over the blockout: modular buildings in each style (najdi, cairene, hijazi, gulf, damascene), Megascans ground, and props.

`tools/maps/preview_district.gd` opens the tiles with Godot's glTF reader and saves a picture.

The map data stays © OpenStreetMap contributors (and the Microsoft footprints), ODbL 1.0, and its credit goes in the game's credits.

### The styled districts: the test bed's own drawing, as glTF (2026-10-31)

`sh tools/maps/export_cities.sh [name ...]` builds each district exactly as the Godot test bed draws it and writes `unreal/Import/Cities/<name>.glb`. That covers facades with windows and doors, Najdi forts with round towers and crenellations, domes, minarets, mashrabiya, palms, lamps, cars and street furniture. In the editor, `unreal/Tools/import_district.py --full <name>` imports it as a scene.

What the export changes on the way (`tools/maps/export_city_gltf.gd`, then `gltf_compact.py`):
- **Dropped:** collision (Unreal makes its own), grass (Unreal's foliage), and hidden or shadow-only nodes (the boundary walls).
- **Materials:** shader materials become plain ones named `M_<style>_<texture set>` (for example `M_najdi_clay_plaster`), with their textures as JPEG.
  - Glass, wood and openings take their colour from the vertices (`*vertex_colour*`); in Unreal they need a material that uses the vertex colour.
- **UVs:** surfaces without UVs get box-projected ones at the shader's own `metres`.
- **Winding:** surfaces wound against their normals are turned round. The walls were like that; Godot's shaders drew them anyway, while any other viewer showed them black.
- **Size:** tangents are dropped, colours stored as 8-bit, and loose triangles share their corners. Riyadh comes to 134 MB and Cairo to 172 MB.
