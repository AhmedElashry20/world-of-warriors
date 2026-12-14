# Known issues

Each area appends its own section; nothing here is rewritten by another area.

## Gulf modern districts (Abu Dhabi, Riyadh Al-Olaya, Jeddah Al-Hamra)

- Window geometry is still most of a street view's triangles: Abu Dhabi has about 10.5 million triangles of windows at full detail. Godot's mesh LODs pick one level per 100 m chunk, so the chunk a player stands in is drawn in full. The low tier now simplifies windows above 15 m; a per-building or finer-chunk LOD would do more but costs draw calls.
- Ending the windows at 200 m (as the old towns do via `_near_facades`) was tried and reverted for this style: the far rows of apartment blocks became bare walls.
- Glass towers read pale grey-blue at 200 m and more, from the city's haze; nearer they read as glass.
- No phone frame-time numbers from this side (software GL in the cloud); the owner's device numbers are needed for the real before/after.
- Low tier only: from 160 m (instead of the tier's 260 m) these districts show the buildings' proxies, one painted mesh a chunk, in place of their facades. The proxies share the buildings' footprints and heights, so cover and sightlines keep their shapes, but small facade relief (balconies, frames) past 160 m isn't drawn on the low tier.
- The godot-demo-projects `3d/visibility_ranges` approach (visibility_parent, MIT) was looked at for this and not integrated: the city already builds its own far level (the proxies, faded in by the skyline shader past `detail_distance`), so the same effect came from moving that distance; a second HLOD tree would duplicate meshes and draw calls.
- Cover in the modern districts is measured on the ground plan (tools/cover_exposure.gd: distance from each open point to the nearest wall, parked car or cover group), not by line-of-sight rays; long straight boulevards still give long sightlines along them, as the real streets do. Not yet checked in a played match with bots.
- Palms on the low tier are the second dearest thing in a modern street view after the windows (Abu Dhabi light_0: about 63k triangles for the date palms with dates). The cause is the sun's shadow: each 100 m square of palms is drawn whole, near its full detail, into both shadow splits. Two fixes were tried and dropped in part 16: drawing every palm from its model's first coarser level (the renderer already picks that level for most of them, so the frame barely changed), and giving the palm a coarse `ArrayMesh.shadow_mesh` (Godot 4.7.2's compatibility renderer crashed, signal 11). Smaller palm squares, or no palm shadows past the nearest square, remain to try; both cost draw calls.
- tools/spot_shots.gd's `WOW_SPOT_TRIS` counts each mesh's full-detail triangles, not the level the renderer picked; use `WOW_SPOT_ABLATE` (hide each kind and re-measure the frame) for real costs.
- The towers' lobbies (part 18) are bare: plain walls lit as an interior, a ground-coloured floor, two columns and a desk. No glass front or doors, no furniture yet. A few lobbies (2 in Al-Olaya, 1 each in Abu Dhabi and Al-Hamra) have no bot place or loot because the street graph has no clear line to their front; players can still go in.
- An air conditioner on the first floor can hang just inside the top of a lobby's opening where it stands off the window's middle (seen once in Abu Dhabi).
- Al-Hamra's fighting area is 4.2% built (the corniche roundabout and empty lots); the lobbies add 6 rooms there but it stays the emptiest of the three. Proposal: reports/gulf_modern-part18-proposal-hamra-area.md.
- At the high tier, seen straight down from about 230 m, Al-Hamra's roads show a saw-tooth pattern of missing triangles; not seen at the low tier or from the plane's drop view. Not yet looked into.
