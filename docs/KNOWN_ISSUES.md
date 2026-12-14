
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
- Al-Rasheed in the fighting area is mostly its 5-6 m pedestrian stretches; there only the vendors'
  goods stand (at the side). 65% of its ground still has nothing solid within 4 m: the open stretch
  is shorter (27 m), not gone.
- The vendors' goods are the Cairene district's own Blender models (fruit stand, seller's table);
  a Baghdad-only model would set the city apart more.
