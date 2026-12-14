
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
- Inside a Baghdad room the view still draws 97-134 batches and 0.42-0.69 M triangles: the 100 m
  ground and wall chunks are not hidden by the room's walls (their boxes reach past them). Smaller
  chunks, or an occluder for the room's ceiling, would cut more; shared code, not done.
- Open-house occluders are Baghdad's only (a style check in CityMap); every city's open houses
  could take them. Proposed to the lead.
- Every city's furniture (_furniture_meshes) is drawn to 45 m in 100 m squares, measured to the
  square's middle: a house near a square's edge can show bare rooms from inside. Baghdad's now
  uses 20 m squares; the others are unchanged.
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
- Baghdad's far proxies (lean_proxies): most of Baghdad's footprints stand apart, so only 4% of the
  proxies' walls are back to back; the plane views read 4 to 8 more draw calls in the runs after the
  change (the proxies are the same 8 meshes with the same bounds: not explained, NOT VERIFIED as
  theirs). Other cities' proxies are unchanged (proposal to the lead).
