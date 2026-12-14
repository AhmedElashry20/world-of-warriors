# Implementation status

Master checklist (owner's governance rules, 2026-12-14). Statuses: NOT STARTED / IN PROGRESS /
IMPLEMENTED / TESTING / VERIFIED / BLOCKED / AWAITING OWNER APPROVAL. VERIFIED means seen working
on the owner's phone or a real device; cloud-only results stay TESTING and are marked NOT VERIFIED.
District and specialist agents add their own sections below the master list.

## Release gate (v21 APK)

No APK is built until every row here is at least TESTING with real evidence (owner, 2026-12-14 05:42).

| # | Item | Owner | Status | Evidence / note |
|---|---|---|---|---|
| 1 | Plane intro: seated in the hold away from the city, rear doors open on screen, run down the ramp and jump near the city | lead | TESTING (NOT VERIFIED on phone) | e58251d1; op tests 70/0; renders `world-of-warriors-renders/plane-hold-2026-12-14/` |
| 2 | Death box with a loot button on every killed player | lead | TESTING (NOT VERIFIED on phone) | e58251d1: crates kept (not pruned at 20, no expiry), placed on the ground under an airborne victim; op tests |
| 3 | Loading screens: full pictures, thin bar, no loading text | UI | IMPLEMENTED (not merged when written) | feature/ui |
| 4 | Cut-out logo, Arabic and English, on start | UI | IMPLEMENTED (not merged when written) | feature/ui |
| 5 | Outfits in each city's camo + wardrobe (tactical / civilian, helmet, armour) | soldiers | IN PROGRESS | feature/soldiers |
| 6 | "Coming soon" modes built, with stories (war mode: two armies, district by district, chapters) | lead + districts | NOT STARTED | |
| 7 | Lobby rebuilt: lit stage, idle poses, slow camera, squad, wardrobe outfit, ambient effects | UI + soldiers | IN PROGRESS | feature/ui phase 1 |
| 8 | Professional polish: no placeholders or debug overlays, consistent fonts and icons, smooth transitions | all | IN PROGRESS | keyboard-help overlay still shows on touch in renders |
| 9 | Third person by default, first person toggle, ADS stays first person, choice saved | lead | TESTING (NOT VERIFIED on phone) | e58251d1; `Settings.third_person` |
| 10 | Ground graphics and stutter | districts + lead | IN PROGRESS | district reports in `world-of-warriors-docs/reports/` |
| 11 | In-game credits screen (CC BY attribution) | UI | NOT STARTED | KNOWN_ISSUES B5 |
| 12 | Phone FPS measured on the owner's phone | owner | BLOCKED | needs a number from his phone; cloud numbers only so far |

## AAA brief phases (owner, 2026-12-14 05:47)

| Phase | Status | Note |
|---|---|---|
| 1 Audit | IMPLEMENTED | PROJECT_AUDIT.md, ARCHITECTURE.md, GRAPHICS_PIPELINE.md, PLATFORM_COMPATIBILITY.md, PERFORMANCE_REPORT.md, GAMEPLAY_SYSTEMS.md, KNOWN_ISSUES.md written from code, not from a running phone build |
| 2 Graphics profiles LOW/MEDIUM/HIGH/ULTRA | IN PROGRESS | tiers exist; no hardware detection yet (every device starts MEDIUM) |
| 3 Environment / districts | IN PROGRESS | 8 district agents, LOD and cover work |
| 4 Characters and outfits | IN PROGRESS | soldiers agent |
| 5 Weapons and sound | IN PROGRESS | weapons agent; 100 catalog weapons on 10 models |
| 6 Movement and camera | TESTING | third person default |
| 7 AI bots | IN PROGRESS | match the player's strength (owner rule); navmesh proposal in INTEGRATION_REPORT.md |
| 8 UI / lobby | IN PROGRESS | UI agent |
| 9 Performance | IN PROGRESS | cloud numbers only; PERFORMANCE_REPORT.md |
| 10 Platforms | BLOCKED (iOS) | iOS needs a Mac, Xcode and an Apple account; Windows/macOS presets not added yet |
| 11 Networking | AWAITING OWNER APPROVAL | server hookup parked by the owner; any replacement needs his approval |
| 12 Security / fairness | AWAITING OWNER APPROVAL | client-declared touch aim help (KNOWN_ISSUES C1) changes gameplay: proposal pending |
| 13 Licences and credits | IN PROGRESS | B1/B2 fixed 2026-12-14; B5 credits screen open |
| 14 Tests | IN PROGRESS | unit 710/0, op 70/0 on cloud (TEST_REPORT.md) |
| 15 Release | NOT STARTED | gated by the table above |
