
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
