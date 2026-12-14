# Known issues

Each area appends its own section; don't rewrite the others'.

## Cairene district: Old Cairo, Downtown Cairo, Khartoum (2026-12-14)

- No phone frame times yet. This machine draws in software at a flat 133 ms a frame, so only triangles and draw calls were measured. NOT VERIFIED.
- What is left in a street view on low (Downtown, al-Maamari, counted to each item's draw range): far skyline proxies about 132k triangles and the skyline 66k (shared city code), buildings about 112k, other plain meshes about 94k, my street life about 116k, roof props about 43k. The street life is merged into one mesh per 40 m square, so it is cheap in draw calls but whole squares are drawn; a far, lighter version of each square would cut it further but cost about 1.3 s more build time in Khartoum (tried and reverted).
- Old Cairo's lanes and squares (al-Muizz, al-Mashhad) are wide open cobbles with little cover and long sightlines. More cover means more props (more triangles), so it waits for phone numbers.
- Khartoum's big ground plane stays pale/grey whatever its tint (tried brown dry mud); kept on gravel sand. Possibly the lighting of the one 2-triangle plane.
- Downtown's date palms are drawn to 250 m (shared city code, about 0.5 million triangles of trunks within that range before frustum culling).
- Old Cairo lane cover (part 2): the spot-shot cameras stand on the street lines, which cover keeps off, so the nearest groups show 10–25 m away in the pictures. Bots have not been checked against the new cover in a match. NOT VERIFIED.
