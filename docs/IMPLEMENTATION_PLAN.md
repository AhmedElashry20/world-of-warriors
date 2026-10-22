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

Stage numbers follow `WOW_MASTER_DIRECTIVE.md` (the owner's consolidated brief).

| Stage | Content (in this project) |
|---|---|
| 0 | Forensic audit: these documents, baseline run (done 2026-10-22) |
| 1 | Lighting: `res://env/main_env.tres`; morning/noon/sunset/night presets with CC0 HDRIs; Low/Medium/High/Ultra settings (render scale, shadows, view distance, effects) in `user://settings.cfg` with a settings menu; measured cost of each effect. SDFGI/SSAO/SSIL/SSR/volumetric fog/TAA/FSR are not available in the Compatibility renderer here: documented, not faked |
| 2 | Materials and terrain: `tools/fetch_textures.py` (Poly Haven API, ambientCG), more surfaces (asphalt, metal, mud-brick, glass), wear decals; Terrain3D evaluated against the Compatibility renderer |
| 3 | Movement and animation: slide, lean, prone, vault, tactical sprint, third-person toggle, directional locomotion (strafe clips), real footstep recordings |
| 4 | Weapons: switching, pistol, SMG, shotgun, LMG, DMR, sniper (bullet drop), frag/smoke/flash, limb multipliers, attachments later; real gunshot recordings (CC0, downloaded) |
| 5 | World: first polished area = old town + souq + desert edge (the Najdi town grows a covered souq and enterable houses); then North Africa / Egypt areas (Cairo-style quarter, Maghreb coast), Gulf city, port, mountains |
| 6 | Audio: buses, reverb zones, ambience (wind, souq, seagulls), heartbeat, tinnitus |
| 7 | Modes: team deathmatch first, then battle royale, vehicles; bots on a navigation mesh |
| 8 | UI/HUD: compass, minimap, kill feed, scoreboard, settings, loadout, results |
| 9 | Multiplayer: Linux/ARM64 server export, bandwidth and CPU measurements |
| 10 | Performance and mobile: Android APK (ETC2/ASTC), iPhone, phone measurements |

## Blockers and what the owner can unblock

| Blocker | Unblocks | Owner action |
|---|---|---|
| GPU cannot run Forward+/Mobile | GI, SSAO, SSR, volumetric fog | none here; test the Mobile renderer on an Android phone in stage 6 |
| Mixamo needs an Adobe account | third-person fire/reload/prone/slide clips | sign in at mixamo.com and download the clips Claude lists |
| Freesound needs an API key | more varied sounds | optional now (CC0 libraries downloaded) |
| iPhone signing | iOS build | sign in to Xcode with an Apple ID |
