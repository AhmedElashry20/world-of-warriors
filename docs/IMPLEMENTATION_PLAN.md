# Implementation plan (2026-10-22)

Merges the three owner briefs (WOW_AAA_UPGRADE.md phases 1–10, the Master Directive stages
1–7, the North Africa / Egypt blueprint) into one order of work, highest visible impact first,
within what this Mac can run. Each stage: its own git branch (`stage-N-...`), tests (unit,
network, bots), screenshots before/after, an entry in PROGRESS.md and CHANGELOG_GRAPHICS.md,
then a fast-forward merge to `main`.

Identity (all stages): an original fictional Arab region. The next areas follow the North
Africa / Egypt brief (a Cairo-style popular quarter, Atlas and Sahara, a Maghreb white-and-blue
coastal town and port) next to the existing Najdi town. No real armies, flags or politics; no
fighting in or around mosques (skyline landmarks only, not destructible); no gore.

| Stage | Content | Brief sections |
|---|---|---|
| 1 | Audit (this set of documents) | Directive 2; WOW phase 0 |
| 2 | Rendering: Low/Medium/High/Ultra presets (render scale, shadow distance, view distance, glow, haze, MSAA) saved in `user://settings.cfg`; time of day (morning, noon, sunset) with CC0 HDRIs; sandstorm/haboob weather; real recorded weapon sounds and footsteps (already downloaded) | WOW 1, 7; Directive 3.2, 7; NA 1, 3 |
| 3 | Movement and weapons: slide, lean/peek, prone, vault; weapon switching with equip time; pistol, SMG, shotgun, sniper with bullet drop; frag and smoke grenades; all server-authoritative and tested | WOW 3, 4; Directive 4, 5; NA 2 |
| 4 | First new environment: Cairo-style popular quarter ("hara") with enterable multi-floor buildings, balconies, rooftops, narrow alleys, a small square; CQC routes and cover; reverb in alleys and rooms | WOW 6; Directive 6 D/A; NA 4 |
| 5 | Match and UI: team deathmatch with server score, kill feed, compass, minimap, results screen; audio buses and ambience (wind, crowd, seagulls) | WOW 7, 9; Directive 8, 9 |
| 6 | Mobile: Android export (ETC2/ASTC textures, preset, APK on the owner's phone), then iPhone via Xcode; measure fps, memory, load time on the phone; tune Low/Medium for it | WOW 0.1 platform; Directive 11 |
| 7 | Expansion: Maghreb coastal town and port, Atlas/Sahara with wadis and an oasis, battle royale (zone, loot, inventory), vehicles (4x4 pickup, buggy) | WOW 6, 8; Directive 6, 8; NA 4 |

## Blockers and what the owner can unblock

| Blocker | Unblocks | Owner action |
|---|---|---|
| GPU cannot run Forward+/Mobile | GI, SSAO, SSR, volumetric fog | none here; test the Mobile renderer on an Android phone in stage 6 |
| Mixamo needs an Adobe account | third-person fire/reload/prone/slide clips | sign in at mixamo.com and download the clips Claude lists |
| Freesound needs an API key | more varied sounds | optional now (CC0 libraries downloaded) |
| iPhone signing | iOS build | sign in to Xcode with an Apple ID |
