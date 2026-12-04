# Graphics changelog

Visible changes, newest first, with the screenshots that show them. Measurements are on this
Mac (see PERFORMANCE_AUDIT.md for conditions).

## 2026-12-04

- Round 2 D: Riyadh's plaster out of the sun reads beige with a cool cast, not orange-brown (door view 86,59,38 -> 74,68,60;
  the sunlit street 151,146,139 -> 150,149,144); city water is drawn 30 cm over the bed in its deep part (a 6 m ramp from the
  bank), so a swimmer's eye sits just over the surface with his chest under it, and the view tints blue-green when it dips under
  (`docs/screens/2026-12-04_round2/`: shade_*, swim_*, shore_*).
- Water in the cities: clear and pale at the bank with foam, dark and deep from 10 m out; grass no longer grows in it;
  Deira's whole district was under water from a badly closed creek outline, now dry (`docs/screens/2026-12-04_graphics/`
  water_baghdad_*, deira_flood_*).
- Walls: Damascus, Beirut, Amman, Dubai, Deira and the lime-washed Tripoli and Algiers walls have grain (grey_plaster_03 in
  place of the featureless beige); Baghdad's walls are buff stone, not teal-and-orange; Cairo's bricks are quieter and
  no longer repeat every 3 m (damascus_*, baghdad_*, cairo_*, tripoli_*).
- Flat ground joined per 200 m: Riyadh street view 396 -> 337 draw calls, same look (riyadh_street_before_after.jpg).
- `docs/GEMINI_PROMPTS_2026-12-04.md`: prompts and commands for each city style's own walls and paving.

## 2026-10-22

- Stances seen by others: prone (lying, rifle level), lean (tilt), crouch with the rifle at the
  chest instead of arms raised (`docs/screens/2026-10-22_movement/`).

- Materials: wall shader with dust at the wall foot, sand on upward faces, per-house tint, AO;
  rock on high slopes; thatch and corrugated iron stall roofs (`docs/screens/2026-10-22_materials/`,
  before on the left, after on the right). The change is visible but modest at these views.

- Times of day: morning, noon, sunset, night, each with its own sky, sun, exposure and haze
  (`docs/screens/2026-10-22_time_of_day/`); Ultra tier and a render-scale setting.

- Heat haze over the far desert floor, High only (`docs/screens/2026-10-22_haze/`).
- Dust motes and blowing sand on the wind; muzzle flash lights the hands, rifle and ground.
- Damage vignette shader, hit-direction arc (`docs/screens/2026-10-22_bots/`).
- Ragdoll deaths (`docs/screens/2026-10-22_ragdoll/`).
- Round tapered towers like Masmak, loopholes on the wall (`docs/screens/2026-10-22_towers/`).
- Town square draw calls 370 -> 154, render time 18.4 -> 11–12.8 ms (`docs/screens/2026-10-22_perf/`).
- Bisht over the thobe for some townsmen (`docs/screens/2026-10-22_bisht/`).

## 2026-10-21

- Traditional dress for townspeople (`docs/screens/2026-10-21_dress/`).
- Najdi walled town with market and townspeople (`docs/screens/2026-10-21_town/`).
- Visual pass: terrain, Poly Haven props and textures, HDRI lighting, soldiers
  (`docs/screens/2026-10-21_visual/`), real rifle and arms (`docs/screens/2026-10-21_weapon/`).
