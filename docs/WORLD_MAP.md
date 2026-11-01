# The Arab world map

> The owner's war mode: every city its own map, and travel between them along the real roads (5 to
> 15 real minutes). Built 2026-11-02 from the owner's OpenStreetMap extracts (Geofabrik, 2026-10-24),
> no download. Arab countries only (his choice): the others are left empty.

## What is in it (`data/world/arab_world.json`)

- **23 regions:** the 22 Arab League members and Western Sahara (so there is no hole between Morocco
  and Mauritania).
  - Each has its border rings, its names in Arabic and English, and its land area.
  - The land is the border cut back to the coast. In OpenStreetMap the borders run 12 nautical miles
    out to sea.
- **4,167 cities and towns:** every `place=city` and `place=town`, with names in Arabic and English,
  population where tagged, and capitals marked. Each is placed inside its country.
- **The main roads:** motorway, trunk and primary, with their ramps (`*_link`).
  - Without the ramps, a motorway's pieces did not meet at interchanges. Riyadh to Jeddah went round
    by Medina (1,248 km).
  - Each road is joined end to end and thinned to 500 m, keeping every junction.
- **The coastline and the land borders.** The borders out at sea are not drawn.
- **The land picture:** `assets/world/arab_world.png`, 2 km a pixel, each country in its own colour,
  neighbours never alike, clear outside.

## Measured

Road distances (`ArabWorld.distance`, Dijkstra over the road graph):

| From | To | Road | Travel time |
|---|---|---|---|
| Riyadh | Jeddah | 921 km | 11.1 min |
| Riyadh | Dammam | 409 km | 7.7 min |
| Riyadh | Kuwait City | 707 km | 9.7 min |
| Riyadh | Dubai | 1,004 km | 11.7 min |
| Muscat | Dubai | 425 km | 7.8 min |
| Cairo | Alexandria | 216 km | 6.4 min |
| Cairo | Khartoum | 1,975 km | 15.0 min |
| Amman | Damascus | 201 km | 6.3 min |
| Baghdad | Amman | 934 km | 11.2 min |
| Algiers | Tunis | 838 km | 10.6 min |

Land areas against the usual figures. Most are within a few per cent: Algeria 2.36 M km², Egypt
1.01 M km², Jordan, Kuwait, Oman, Qatar, Tunisia. These are what OpenStreetMap's borders hold:

- **Saudi Arabia:** 1.90 M km². The UN's figure is 1.96 M km².
- **Yemen:** 0.43 M km², on OSM's line with Saudi Arabia.
- **Palestine:** 3,100 km². OSM's relation is a set of West Bank areas and Gaza.
- **Morocco and Western Sahara:** 0.63 and 0.08 M km². OSM's Morocco holds most of the Sahara.

The rings of every country close, with no way missing.

## Pictures

`docs/shots/world_map_{all,gulf,egypt_levant,maghreb}.png`, made by
`godot --path . --script res://tools/world_map_shot.gd -- <dir>`. The Gulf picture shows the
Riyadh-Jeddah route along Highway 40 through Taif.

## Making it again

1. Run `python3 -I tools/maps/world_extract.py <country>.osm.pbf <scratch>/<country>.json` for each
   extract, three at a time. It takes about 35 minutes for all 17.
2. Merge them: `python3 -I tools/maps/world_merge.py <scratch>/*.json data/world/arab_world.json`.
3. Draw the land: `python3 -I tools/maps/world_raster.py data/world/arab_world.json assets/world/arab_world.png`.
4. Check: `tests/unit/test_arab_world.gd`. It checks that:
   - all 22 countries have a border;
   - the capitals are in their countries;
   - Riyadh-Jeddah, Cairo-Alexandria and Riyadh-Dammam are within their real road distances;
   - travel takes 5 to 15 minutes.

## Notes for what comes next

- A way crossing two files is cut short in one of them. Each point carries its index in its way, and
  the merge puts the copies together.
- Palestine is tagged `boundary=disputed` with no admin level; Western Sahara likewise.
- Under a `--script` main loop, Controls drawn in a SubViewport did not show on this Mac, and
  `draw_set_transform` displaced the land picture. The map view is Node2D layers.
- Next:
  - the map in the game (choosing the region comes later, the owner said);
  - each capital as a playable district (`docs/CITIES.md`);
  - names kept from overlapping in dense places (the Nile Delta);
  - a smaller road file for phones.

Data: (c) OpenStreetMap contributors, ODbL 1.0.
