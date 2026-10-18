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
