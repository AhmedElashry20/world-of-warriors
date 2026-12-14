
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
