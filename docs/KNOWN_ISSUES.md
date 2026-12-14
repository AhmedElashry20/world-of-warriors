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
- **Long sightlines with no cover yet:** wide boulevards such as Beirut's Syria Street and Amman's King Faisal Street. Their cover is parked cars and barriers only.
- **Frame-time spikes on phones can't be measured here.** The cloud renderer is software and evenly slow. Hitch logs show no damascene script cost per frame.
