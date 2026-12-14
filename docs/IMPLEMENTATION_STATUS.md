# Implementation status

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

Audit and measurements: `docs/WEAPONS_AUDIO_AUDIT.md`.

- **Done:** weapon numbers in data (`data/weapons/*.tres`, the owner's 100-row catalog), recoil
  pattern, pellets, ADS, reload, switching, sprint-out, attachments, armour levels, server-side
  damage, bots with the player's exact damage, rate and recoil; pooled muzzle flashes, tracers,
  impacts by surface, 64 bullet holes, spent cases, grenade blasts; shot sounds close and far,
  suppressed, echoes, the player's own shot on a compressed bus, footsteps by 7 surfaces, indoor
  and outdoor reverb, shots behind walls muffled, ambience.
- **Today:** world sounds ranked so shots and grenades are no longer cut in a firefight (0 cut,
  was 140 of 166 shots and every grenade); grenade marks and flashes pooled and compiled at spawn
  (the first grenade's 27 ms hitch gone); `tools/fx_cost_probe.gd` measures draw calls, particles,
  voices and mixing per scene.
- **Then, same day:** attachment numbers in `data/weapons/attachments.json` (one Resource file each since part 12); armour piercing per
  weapon kind in `data/weapons/armour_piercing.json` (sniper 40%, marksman 25%, machine gun 15%,
  rifle 10%, the rest 0), applied on the server; fire modes per kind in
  `data/weapons/fire_modes.json` (rifles auto, burst, single; burst rifles burst, single; SMGs and
  machine pistols auto, single; machine guns auto; the rest single), a 3-round burst 25% faster
  than auto, a switch on the network input (`NetInput.FIRE_MODE`, key L) with a selector click.
- **Then:** recoil patterns per kind and model in `data/weapons/recoil_patterns.json` (straight
  shots, swing width and pace, randomness, climb); reload sounds pitched by kind and another
  soldier's reload heard within 22 m and marked round the crosshair
  (`data/weapons/handling_sounds.json`); a grenade in the first seconds after spawn now draws its
  smoke at full size.
- **Then:** steps on a house's rug are soft (-9 dB, lower) and marked round the crosshair from
  under half as far (`CityMap.on_rug`, `Range.RUG_HEARD`). Checked: real weapon names never show
  in the game (names in `localization/strings.csv` are invented; the catalog's "like" words and
  model file names are internal only).
- **Then (part 12, the owner's five weapon repositories):** none copied (licences and
  verdicts in world-of-warriors-docs/github/GITHUB_REPOSITORY_INVENTORY.md 20-24). From his two
  mobile notes: each attachment is its own Resource file (`core/net/attachment_data.gd`,
  `data/weapons/attachments/<id>.tres`, replacing `attachments.json`), fitted on Marker3D sockets
  on the gun (`AttachmentModel.sockets`: muzzle, fore, side, mag); a new laser sight (0.7 of the
  hip spread) on the handguard's left side, in loot, the bag and Arabic/English names. Scopes were
  already FOV zoom with a 2D overlay, no SubViewport.
- **Next:** the touch button and HUD icon for the mode (UI), phone numbers for mixing and
  particles; per-weapon sway numbers in the weapon's Resource (idea from Jeh3no's MIT repo).
- **Tests:** `tests/unit/test_fx_budget.gd` (9), `test_weapon_data_files.gd` (5),
  `test_fire_modes_switch.gd` (5), `test_recoil_patterns.gd` (4), `test_rug_steps.gd` (1),
  `test_attachment_sockets.gd` (5); city test: rugs found under the feet; net test: B hears A reload.

### Weapons and sound checklist (statuses per docs/GOVERNANCE; reports in world-of-warriors-docs/reports/weapons-audio-part8..12.md)

| Item | Status |
|---|---|
| Weapon numbers, attachments, armour piercing, fire modes, recoil patterns in data | IMPLEMENTED (tests pass; NOT VERIFIED in a played match) |
| Fire-mode switch: keyboard and network | IMPLEMENTED |
| Fire-mode touch button and HUD icon | NOT STARTED (UI) |
| World voices ranked, shots and grenades never cut | IMPLEMENTED (probe: 0 cut; NOT VERIFIED on a phone) |
| Grenade marks and flashes pooled, first-grenade hitch | IMPLEMENTED (21 ms frame on cloud; NOT VERIFIED on a phone) |
| Grenade after spawn full-size smoke | IMPLEMENTED (engine render) |
| Reload sounds by kind; enemy reload heard within 22 m | IMPLEMENTED (net test) |
| Footsteps by surface, rugs soft | IMPLEMENTED (city test) |
| Indoor/outdoor acoustics | IMPLEMENTED (earlier parts) |
| Attachments as Resource files on Marker3D sockets; laser sight | IMPLEMENTED (unit tests, renders; NOT VERIFIED in a played match) |
| Scopes by FOV zoom + overlay, no second SubViewport | VERIFIED (code check: no SubViewport in any scope path) |
| Phone numbers for mixing and particles | BLOCKED (needs the next APK, which waits for the full checklist) |
