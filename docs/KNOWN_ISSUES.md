# Known issues

## Damascene district: Damascus, Beirut, Amman

- **Where the triangles go in a street view** (`WOW_SPOT_ABLATE`, Dec 14). The leading costs are not damascene code:
  - Facade openings (city_map facades): about 280k primitives in Damascus hamidiyya and 470k in Beirut emir_bechir, shadow passes included.
  - Soldiers' NimrBody: about 80k.
  - Skyline proxies: about 60k.
- **Damascene's own leading costs:**
  - Souq shops: about 64k in Damascus after the LODs.
  - The covered souqs' vaults: about 30k. One multimesh with 137 bays over 1.5 km and no visibility range, so it is still drawn from the plane.
- **Overexposed ground:** the district ground plane and the cobbled streets are blown out to near-white in full sun in all three cities. A concrete ground looked pure white. This is city_map `MapKit.ground`, tint WHITE with sand 0.4, or exposure.
- **Cover along the streets (Dec 14, part 2 of phase 3):** the longest open run along a street, with nothing solid within 5 m (or the half width and 1.5 m on wide streets), was 128 m in Damascus, 112 m in Amman and 200 m in Beirut. It is now 28 m in all three (`tools/maps/levant_cover_audit.gd`). Syria Street and King Faisal Street were already covered by parked cars.
  - The fruit stand's solid box (1.6 x 1.0 x 0.8 m) is a little bigger than what you see under its table: a bullet aimed through its legs stops.
  - The souq stall (souq_stall_01) has seven surfaces and cost 40–80 draw calls more in a street view, so it is not used for cover.
  - Bots walk the streets' middle lines; the pieces stand at least 1.2 m off any line and leave 2.6 m to pass. Not checked in a full match with bots yet (NOT VERIFIED).
- **Frame-time spikes on phones can't be measured here.** The cloud renderer is software and evenly slow. Hitch logs show no damascene script cost per frame.
- **Levant facade openings end at 120 m (Dec 14):** walking down a long street, windows may appear at 120 m. Not visible in the shots at 1280x720 (far walls keep their painted proxy windows), not checked on a phone (NOT VERIFIED). Rollback: `DamasceneStyle.FACADE_REACH` back to 200.
- **Beirut foch and emir_bechir are still over a million primitives** at street level; foch did not change with the facade reach, so its cost is elsewhere (next to measure).
- **Levant balcony and window shadows are drawn only near (Dec 14):** within 90 m of each 100 m facade chunk's middle. Moving down a street, a far balcony's shadow may appear; not visible in the shots, not checked on a phone (NOT VERIFIED). Beirut emir_bechir is still about 1.0M primitives (dense near facades, parked cars about 144k).
- **Open-ground barriers (Dec 14):** about 590 pairs in Amman and 630 in Beirut; the white barriers read faint on the overexposed ground, and a wide lot full of the same barrier can look repetitive. Not checked in a full match with bots (NOT VERIFIED); every pair stands at least the street's half width plus 3.2 m off its middle line.

- Levant street paving and pavements stay bright in full sun: their tint is in city_map `_streets` (Baghdadi-only hook). Damascene hook proposed to the lead (2026-12-14). Phone look NOT VERIFIED.

- Levant walls show long thin diagonal dark lines across a wall face in close views (Amman souq lane; visible on the old sandstone and the new limestone alike): they follow the wall mesh's triangle edges, so they come from the wall's mesh or building.gdshader (lead's files), not the texture. NOT VERIFIED which (2026-12-14).
