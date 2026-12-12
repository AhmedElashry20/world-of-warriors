
## 2026-12-12 - Town streets: dry, gritty ground instead of smooth dirt

- The town ground now uses Poly Haven's dry_ground_rocks set in place of plain dirt, so the streets show cracks and small stones.
- The terrain shader samples the town texture at two sizes and angles and blends them, which hides the repeating pattern from far away.
- A small contrast lift and a warm tint keep it close to the old brightness and in the same sandy colour as the walls.
- Picture: world-of-warriors-renders/progress-2026-12-11/town_ground_before_after.jpg (top row before, right side after).
- Checks: unit tests 579 with 0 failed; match runner 45/45.

## 2026-12-12 - Town houses: worn plaster with brick and stone underneath

- Two of the town's three plaster sets now show what lies under the plaster where it has fallen off: mud bricks (clay_block_wall) under the clay plaster, and rubble stone (plaster_stone_wall_02) under the grey plaster. The beige set stays clean, so streets don't all look alike.
- Uses the building shader's existing worn-patch path (the same one the city's old houses use); no shader change.
- Picture: world-of-warriors-renders/progress-2026-12-11/town_walls_before_after.jpg (left before, right after; alley and a house inside).
- Checks: unit tests 579 with 0 failed; match runner 45/45. Not checked on a phone yet: the two extra wall sets add texture memory.

## 2026-12-12 - Forward+ on for the desktop; vertex colours and sky matched; hazy far mountains

- The owner said yes to Forward+ on the desktop (2026-12-12 morning). project.godot now uses forward_plus; phones stay on gl_compatibility (rendering_method.mobile).
- Why Forward+ had looked washed out: it reads vertex colours as linear where the compatibility renderer reads them as sRGB (measured with tools/vcol_probe.gd: a 0.1, 0.2, 0.6 quad came out 0.35, 0.49, 0.80 on Forward+). Every vertex-coloured wall, rug and window frame was drawn pale. Fixed: StandardMaterial3D vertex colours are marked sRGB (vertex_color_is_srgb, which the compatibility renderer ignores), and the shaders that read COLOR go through vcol() in scenes/maps/vcol.gdshaderinc (no change on the compatibility renderer).
- The sky panorama was also drawn much paler on Forward+ (sRGB 124,165,209 overhead against 66,103,178): hazy_sky.gdshader deepens it there (sky_gamma 1.45). Forward+ no longer lays distance haze over the sky; its exposure lift is 1.12 (was 1.25) and screen-space bounce light 0.5 (was 0.9, which turned rooms pink).
- Both renderers: the noon desert's far mountains (part of the sky panorama) were black cut-outs; the sky shader now draws the land on the horizon through haze (land_haze 0.6). Noon shade fill is a little bluer and less green, so beige walls in shade no longer read olive.
- Picture: world-of-warriors-renders/progress-2026-12-11/forward_plus_on_before_after.jpg (left: the old look, right: Forward+ now; street, alley, inside a house).
- Checks: unit 579 with 0 failed; match 45/45; movement 95/95; a compatibility render of the town still matches. Forward+ was only seen on the cloud's software Vulkan, not on a real graphics card.
