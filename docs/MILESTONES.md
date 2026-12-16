# World of Warriors — برومبتات المراحل لـ Claude Code

**طريقة الاستخدام:**

1. حط ملف `PROJECT_NOTES.md` في جذر مجلد اللعبة.
2. حط نموذج المتصفح `world-of-warriors.html` في `reference/world-of-warriors-prototype.html`.
3. افتح المجلد في Claude Code وابعت برومبت **مرحلة واحدة بس** في كل جلسة.
4. ما تبعتش المرحلة اللي بعدها غير لما Claude Code يقولك إن **البوابة** نجحت، ومعاه دليل من نتائج البناء والاختبارات.

القواعد الثابتة كلها موجودة في `PROJECT_NOTES.md`، علشان كده كل برومبت هنا قصير ومركّز على مرحلته.

---

## قبل ما تبدأ: تجهيزات على جهازك (مش شغل Claude Code)

- Unreal Engine 5 (آخر إصدار مستقر) من Epic Games Launcher للتجارب. للسيرفر المخصص (المرحلة C) لازم نسخة **مبنية من السورس** من GitHub (محتاج تربط حساب Epic بحساب GitHub).
- Visual Studio 2022 مع مكوّنات "Game development with C++".
- Git و Git LFS.
- للأندرويد: Android Studio وSDK وNDK بالإصدارات اللي Unreal بيطلبها.
- للآيفون: جهاز Mac فيه Xcode، وحساب Apple Developer.
- مساحة فاضية 300 جيجا على الأقل (المحرك من السورس والأصول تقيلة).

---

## المرحلة A: البيئة والمعمارية

```text
Read PROJECT_NOTES.md fully. We are starting Milestone A — Environment and Architecture.

1. Audit the machine: OS, Unreal Engine versions installed (launcher and/or source build), Visual Studio / compilers, Git + Git LFS, Android SDK/NDK, Xcode if present, free disk space. Report findings as a table.
2. If no usable UE5 is installed, stop and tell me exactly what to install. Do not fake a project.
3. Create (or adopt, after reading what exists) a UE5 C++ project named WorldOfWarriors with the module layout from PROJECT_NOTES.md section 5, a Git repo with a proper .gitignore and .gitattributes for Git LFS.
4. Create docs/ARCHITECTURE.md, docs/DECISIONS.md, docs/MILESTONES.md (A–G with their gates), docs/ASSETS.md, docs/PROGRESS.md.
5. Build the editor target and report the real build output.

Gate: the project builds with zero errors and the docs exist. End with the session report from PROJECT_NOTES.md section 6.
```

---

## المرحلة B: شخصية قابلة للعب

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone B — Playable Character. Use the prototype in reference/ for gameplay numbers.

1. Character creation flow: name validation (2–16 chars), body type, MetaHuman-based appearance (or a documented placeholder if MetaHuman assets are not set up yet), 6 attributes with 6 points to spend, fixed age 18, proficiency 50%.
2. Progression component (C++): attributes, skills with diminishing returns, proficiency formula, XP/levels, in-game calendar and aging factors — exactly as PROJECT_NOTES.md section 4.
3. Third-person and first-person camera on one character, smooth switch, camera collision, Enhanced Input mappings for PC and gamepad.
4. Movement: walk, run, sprint, crouch, jump, stamina and fatigue.
5. Local save/load with schema version and validation of corrupted saves.
6. Unreal Automation tests for: initial age = 18, proficiency = 50, skill gain curve, XP curve, save round-trip, rejected invalid names.

Gate: a character can be created, walked around in both camera modes, saved and loaded; all tests pass with real output shown.
```

---

## المرحلة C: أساس اللعب الجماعي

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone C — Multiplayer Foundation.

1. Confirm a source-built engine is available for a Dedicated Server target; if not, stop and tell me how to get it.
2. Add Server and Client targets. Replicate movement, camera mode state, stamina, and health correctly.
3. Server-authoritative damage: client sends fire/melee requests; the server validates and resolves hits. Camera mode must not change hit results.
4. Two independent clients connect to one dedicated server on the same machine; basic session join flow; disconnect and reconnect without losing valid state.
5. Automated or scripted tests that launch a server + 2 clients and check replication and damage consistency.

Gate: two clients see each other move and can damage each other with the server as the only authority, verified by a real run.
```

---

## المرحلة D: البقاء والتقدّم والحفظ على السيرفر

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone D — Survival, Progression and Persistence.

1. Survival component: food, water, fatigue, injury, swimming/drowning, exactly per PROJECT_NOTES.md section 4; time-of-day heat affects thirst.
2. Environment component: wind (direction, gusts, effect on movement and stamina) and surface types via Physical Materials (speed/stamina multipliers, footstep sounds), slope effect.
3. Data-driven items (Data Assets): weapons, ammo, armor with condition, food, water, medkit. Inventory with weight capacity, unique item-instance ids, server-validated ownership.
4. Loot from defeated enemies and rewards, idempotent (no duplicates on retry or reconnect).
5. Mission framework (data-driven): prerequisites, objectives, progress, success/failure, rewards, decisions affecting faction reputation. Port the 4 prototype missions.
6. Backend service (FastAPI + PostgreSQL candidate, confirm first): character, inventory, missions, reputation; versioned API; migrations; the game server is the only writer.
7. Tests: needs decay, surface/wind multipliers, duplicate-reward prevention, inventory capacity, save/restore through the backend.

Gate: progress survives a server restart and a client reconnect; no duplicate items or rewards in tests.
```

---

## المرحلة E: شريحة العالم

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone E — World Vertical Slice (2×2 km).

1. World Partition map with: base with army tents, village with mud/stone houses and a well, oasis forest, river with a bridge, coast and sea, Bedouin camp, mercenary outpost, ruins, sand roads and a mountain track.
2. Lumen + Sky Atmosphere day/night cycle, Volumetric Fog, Niagara dust tied to wind, fires that cook food and light the night, Water plugin for river and sea.
3. Use Megascans and other licensed assets; log every asset in docs/ASSETS.md. Placeholders must be named and listed for replacement.
4. Enemy AI with State Tree or Behavior Trees + AI Perception: patrol, investigate, combat, retreat, search, team alerts. Civilian NPCs with simple routines.
5. Shops (army trader, Bedouin provisions), training ground, the mission chain from the prototype.
6. Profile the map; report frame time, memory and draw calls on my PC.

Gate: one full loop works end to end — create a character, train, fight, loot, eat and drink, complete the mission chain, save, reconnect.
```

---

## المرحلة F: الموبايل والصقل

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone F — Mobile and Polish.

1. Touch controls: virtual joystick, contextual buttons, separate camera drag, camera mode button.
2. Mobile scalability profile (no Lumen/Nanite assumptions), texture/LOD budgets, World Partition streaming tuned for memory.
3. Package and run on Android first; iOS only if a Mac with Xcode is available. Report real device results (fps, temperature, memory).
4. Full Arabic and English pass: RTL layout, shaping, mixed text, long strings, numbers, language persisted.
5. Accessibility: sensitivity, FOV, subtitles, colour contrast.

Gate: Android build runs the full loop at a stable 30 fps on a mid-range test device; both languages render correctly.
```

---

## المرحلة G: التوسّع والإطلاق

```text
Read PROJECT_NOTES.md and docs/PROGRESS.md. Milestone G — Scale and Release Preparation.

1. Load tests on dedicated servers; raise players per instance only as measured results allow.
2. Anti-cheat integration (Easy Anti-Cheat candidate), abuse reporting, suspicious-activity detection, admin tools with permissions and audit logs.
3. Combat Operations mode: squads 1–4, matchmaking, shrinking zone, extraction, AI fill-ins.
4. Squads and clans: invites, shared missions and storage, group reputation.
5. Vehicles with Chaos Vehicles: pickup, SUV, military truck, motorbike, boat, camel; fuel, damage, ownership on the server.
6. Observability, backups and restore drill, store compliance checklists (Steam, Google Play, App Store), age rating prep.

Gate: a release candidate passes the full test plan with real results recorded in docs/PROGRESS.md.
```

---

## برومبت جلسة متابعة (بعد أي انقطاع)

```text
Read PROJECT_NOTES.md, docs/DECISIONS.md and the last entry of docs/PROGRESS.md. Tell me in Arabic, in five lines or fewer, where we stopped, what is broken, and the next task. Then continue the current milestone. Do not start a new milestone until its gate passes.
```
