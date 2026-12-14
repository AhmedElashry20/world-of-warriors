# Implementation status

Each area appends its own section; nothing here is rewritten by another area.

## Gulf modern districts (Abu Dhabi, Riyadh Al-Olaya, Jeddah Al-Hamra) — branch district/gulf_modern

Status as of 2026-12-14, measured with `tools/spot_shots.gd` at the low tier (`--wow-gfx=0`, gl_compatibility, 1280x720).

Checklist (statuses as the owner's governance rules, 2026-12-14):

| Item | Status | Evidence |
|---|---|---|
| Maps grown from OSM (ODbL) + Microsoft footprints, 2.2 x 2.2 km, mosques closed, no brand names | VERIFIED | test_gulf_modern_style, city tests; owner played v14/v15 |
| Landmarks to real size, nameless (corniche tower 324 m, Cultural Foundation, Al-Olaya 302 m tower) | TESTING | tests ok, renders; not seen by the owner on his phone yet |
| Glass towers as shader curtain wall (gulf_glass.gdshader), no window geometry | TESTING | test_glass_curtain_towers; renders; low tier glass_near 611k -> 474k primitives; phone NOT VERIFIED |
| Low tier: windows from the second storey (7 m) up drawn flat (_plain_high; 15 m until part 16) | TESTING | test_plain_high_windows; part 12 Abu Dhabi streets -14..-25% primitives, part 16 a further -2..-6% (Al-Olaya up to -13%); phone NOT VERIFIED |
| Frame time on the owner's phone, before/after | NOT STARTED | cloud box is software GL (flat ~133 ms); needs his device |
| HLOD for tower facades (low tier: full buildings to 160 m, the map's own proxies past it) | TESTING | part 13: Abu Dhabi street views -6% to -11% triangles, -5% to -17% draw calls; Al-Olaya -4% to -17% triangles; not yet seen on the owner's phone |
| PBR concrete/metal finishes (grey concrete, silver cladding; walls' yellow cast cut) | TESTING | part 14: Abu Dhabi 65 buildings concrete, 39 cladding in place of sandstone/cream; same draw calls; not yet seen on the phone |
| Cover and sightlines (open ground near cover; barriers on wide pavements, more square cover) | TESTING | part 15: open ground over 12 m from cover, Abu Dhabi 31.5% to 17.2%, Al-Olaya 19.7% to 14.4%, Al-Hamra 25.4% to 13.8% (old Riyadh 16.5%); not yet played on the phone |
| Long sightlines on wide streets (roadblocks/wrecks in one lane) | AWAITING OWNER APPROVAL | part 17: median look Abu Dhabi 263 m, Al-Olaya 155 m, Al-Hamra 98 m (old Riyadh 160 m); proposal reports/gulf_modern-part17-proposal-roadblocks.md |
| Buildings to go into: open ground-floor lobbies in the modern towers | TESTING | part 18: open rooms in the fighting area Abu Dhabi 16 -> 22, Al-Olaya 2 -> 15, Al-Hamra 0 -> 6; loot places indoors 54 -> 72, 8 -> 45, 0 -> 15 (old Riyadh 1,103); test_modern_lobbies; not yet played on the phone |
| Al-Hamra's fighting area almost empty (4.2% built; Al-Olaya 34.9%, old Riyadh 34.5%) | AWAITING OWNER APPROVAL | part 18 proposal reports/gulf_modern-part18-proposal-hamra-area.md |

Reports: /mnt/project-files/world-of-warriors-docs/reports/gulf_modern-*.md. Numbers: `tools/spot_shots.gd` at `--wow-gfx=0`, gl_compatibility, 1280x720.
