# Decisions

Newest last. Each entry: date, decision, reason.

## 2026-10-18 — Godot 4 as the systems test bed, Unreal Engine 5 as the final client

Unreal Engine 5 cannot run usefully on the owner's Mac (GPU supports Metal 2 only; Vulkan/MoltenVK needs
Metal 3.2). The owner chose Godot 4 to start. Game rules live in engine-neutral classes under `core/` with
headless tests, so they can be ported to Unreal C++ and checked against the same numbers. Photoreal art
(MetaHuman, Lumen, Nanite), vehicles and realistic weapons wait for the Unreal client.

## 2026-10-18 — Compatibility (OpenGL) renderer

The Forward+ renderer crashes on this GPU (MoltenVK rejects `metal3.2`). `gl_compatibility` is used for
desktop and mobile. Lighting is tuned for it; it will be revisited on stronger hardware.

## 2026-10-18 — Browser prototype is the reference for rule numbers

`reference/world-of-warriors-prototype.html` and `CLAUDE.md` section 4 define the starting numbers. Earlier
Godot values (attributes 35–65, three skills, different needs and terrain rates) were chosen before these
documents arrived and are being aligned to section 4. All tunables stay in `data/balance.tres`.

## 2026-10-18 — No Git LFS yet

`git-lfs` is not installed on this machine (the Homebrew install hung). The repo has no large binaries
except the reference prototype; LFS will be set up before licensed art is added.

## 2026-10-18 — Rule alignment details

- **Skill XP for now comes from training.** The prototype awards XP from missions and combat, which do
  not exist here yet. Each training bout gives 4 XP so levelling can be tested; this will move to
  missions in Milestone D.
- **Daily practice soft limit kept.** On top of the spec's diminishing-returns formula, repeating one
  activity on the same in-game day gives less (anti-grind). It can be disabled with
  `daily_soft_limit` set very high.
- **Aging uses whole years** (the last birthday), so the body factor changes once a year.
- **Save schema v3.** Old 35–65 attributes scale as value / 50 × 6 (50 → 6), ranged → Marksmanship,
  defense → Tactics, Fitness starts at 50, earned levels become unspent attribute points.
- **Packed earth became "gravel track"** to match the spec's surface list.
- **Raw meat** always adds 25 fatigue and no longer costs health (spec: "eating raw adds fatigue").
