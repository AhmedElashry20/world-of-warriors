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
