# Progress log

Newest entry last.

## 2026-10-18 — Needs loop, project docs, rules aligned with CLAUDE.md section 4

**Completed**
- Hunger, thirst, food, water flask, oasis water, well, date palms, daily rations, campfire cooking
  (cook and burn), tent sleep, supplies panel (I / Tab), drink key (Q).
- Project memory and docs: `CLAUDE.md`, `docs/DECISIONS.md`, `docs/MILESTONES.md`,
  `reference/world-of-warriors-prototype.html` (the owner's browser prototype).
- Needs, terrain, wind and injury numbers aligned with the spec: water rates by time of day, x1.8
  sprint, per-second health drain below 5, healing 0.8/s capped at the 30% injury threshold, six
  surfaces, slope caps, wind 3–17 m/s with −32% / +6%.
- Character rules aligned with the spec: attributes 5 + 6 points (max 9 at creation, 20 overall),
  level-up points spent on the character sheet, skills Melee / Marksmanship / Tactics / Fitness,
  proficiency 0.35 / 0.40 / 0.25, XP round(100 × L^1.5), health 80 + 4·End, stamina 70 + 6·Sta,
  carry 20 + 1.5·Str (overloaded −35% speed, no sprint), aging as a body factor and tactical wisdom.
- Save schema v3 with migration from v2 (attribute rescale, skill mapping, levels → points).
- Autoplay measures run distances in physics steps and no longer hangs when macOS stops drawing a
  hidden window.

**Files changed**: `core/*` (balance_config, character_data, attribute_rules, progression, vitals,
needs, terrain, wind, item_catalog, name_rules, save_migrations), `scenes/player/player.gd`,
`scenes/world/test_world.gd`, `ui/hud.gd`, `ui/character_sheet.gd`,
`scenes/character_creation/character_creation.gd`, `localization/strings.csv`, `tests/unit/*`,
`tools/autoplay.gd`, docs.

**Test results** (Godot 4.7.2, this Mac)
- Unit tests: `39 tests, 0 failed assertions`.
- Autoplay, English: 28 ok, `AUTOPLAY PASS`. Arabic: 28 ok, `AUTOPLAY PASS`.
- In the last autoplay runs macOS was not drawing the window (it was hidden), so screenshots from the
  third-person view onward were skipped, and Godot crashed with signal 11 inside a macOS window
  notification *after* `AUTOPLAY PASS` (exit 134). The checks themselves passed. The character sheet
  with the new "+" buttons has not been visually checked yet.

**Known defects and blockers**
- Unreal Engine 5 needs a Windows PC with an RTX-class GPU; this Mac can only run the Godot test bed.
- Art is placeholder (primitive shapes); dust is faint; the night looks grey-blue.
- No swimming, sea or river yet; no medkit (injured characters stay capped at 30% health).
- XP comes from training only until missions exist.

**Manual steps for the owner**
- Send reference images directly in chat (places, people, clothing), not Pinterest links.
- To see the game: open the project in Godot 4.7 and press Play, or run
  `/Applications/Godot.app/Contents/MacOS/Godot --path ~/world-of-warriors`.

**Next prioritized task**
- Visually check the character sheet and the creation screen at the new 5–20 scale.
- Rivers, sea and swimming (depth > 1.2 m: 42% speed, stamina drain, drowning); sea water undrinkable.
- Medkit and the canned-food / water-bottle trader.
