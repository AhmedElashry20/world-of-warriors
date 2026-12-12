
## 2026-12-12 - Town streets: dry, gritty ground instead of smooth dirt

- The town ground now uses Poly Haven's dry_ground_rocks set in place of plain dirt, so the streets show cracks and small stones.
- The terrain shader samples the town texture at two sizes and angles and blends them, which hides the repeating pattern from far away.
- A small contrast lift and a warm tint keep it close to the old brightness and in the same sandy colour as the walls.
- Picture: world-of-warriors-renders/progress-2026-12-11/town_ground_before_after.jpg (top row before, right side after).
- Checks: unit tests 579 with 0 failed; match runner 45/45.
