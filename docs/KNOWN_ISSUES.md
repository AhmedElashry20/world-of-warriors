# Known issues

Each area appends its own section; nothing here is rewritten by another area.

## Gulf modern districts (Abu Dhabi, Riyadh Al-Olaya, Jeddah Al-Hamra)

- Window geometry is still most of a street view's triangles: Abu Dhabi has about 10.5 million triangles of windows at full detail. Godot's mesh LODs pick one level per 100 m chunk, so the chunk a player stands in is drawn in full. The low tier now simplifies windows above 15 m; a per-building or finer-chunk LOD would do more but costs draw calls.
- Ending the windows at 200 m (as the old towns do via `_near_facades`) was tried and reverted for this style: the far rows of apartment blocks became bare walls.
- Glass towers read pale grey-blue at 200 m and more, from the city's haze; nearer they read as glass.
- No phone frame-time numbers from this side (software GL in the cloud); the owner's device numbers are needed for the real before/after.
