# Real models plan (graphics side ↔ the Mac side)

The owner, 2026-10-30: palms, trees, water, fire, houses and cars "look like boxes, not real".
They are built in code from boxes, cylinders and extrusions; tuning light and materials cannot
make them read as real. This plan swaps them for licensed models where a model exists, and puts
the effort into better code where none fits (fire, water, the OSM houses).

## Who does what

- **The cloud session (graphics side) cannot add binary files**: Git LFS uploads from it are
  refused (the storage host is not reachable). So:
  - **The Mac side** downloads each model, checks its licence on its page, puts it in the folder
    below, imports it in Godot, records it in `docs/ASSETS.md` and `CREDITS.md`, and pushes.
  - **The graphics side** writes the code that uses it: placement, LOD, MultiMesh, materials,
    collision, the fallback to today's code-built shape when the file is missing (so nothing breaks
    on a machine without it), and the tests.
- Every download needs the owner's approval (approved sources so far: Poly Haven, ambientCG,
  Quaternius, his Sketchfab CC0/CC-BY list). No brands, logos, plates or flags on any model.

## Budgets (triangles per instance, so phones keep their frame rate)

| Thing | Near (LOD0) | Far | How many on screen |
|---|---|---|---|
| Palm | ≤ 6 k | billboard impostor beyond 60 m | 40-150 |
| Tree / bush | ≤ 4 k | billboard beyond 50 m | 50-200 |
| Parked car | ≤ 15 k | ≤ 3 k beyond 40 m | 20-60 |
| Driven car | ≤ 40 k | — | 1-8 |
| Landmark building | ≤ 60 k | ≤ 10 k | 1-5 |

Godot generates the far LODs on import (`meshes/generate_lods`); models above the near budget
need decimating in Blender first (the Mac side, or tell the graphics side the file's path and it
will write the decimation script).

## Per thing

### 1. Palms (most visible: every street and square)
- Candidate: "Realistic HD Canary Island date palm" (PlantCatalog, CC-BY 4.0, 54.6 k faces):
  https://sketchfab.com/3d-models/622ffb9dc2904166a1b6f58de6cee854 — decimate to ≤ 6 k.
  The "Realistic HD Date palm" series by the same author is 250 k-1.5 M faces: too heavy as is.
- Folder: `assets/models/nature/palm_date_01/` (`.glb` + its textures).
- Graphics side: replace `CityMap._palm_mesh()` (city_map.gd ~3047) by the model when present,
  a camera-facing impostor far away, a slight sway in the vertex shader (wind).

### 2. Cars (parked rows and the driven cars)
- Candidates (all CC-BY 4.0; check no badges or plates, remove them if any):
  - "Generic passenger car pack", 69 k faces for the pack: https://sketchfab.com/3d-models/20f9af9b8a404d5cb022ac6fe87f21f5
  - "Fairheaven LT '80", 19.5 k: https://sketchfab.com/3d-models/61766c1e6e1e4b2b803c174f33433a74
  - "Lightbody Lifted '85" (a pickup), 37 k: https://sketchfab.com/3d-models/67beae18c3d24be68f9c8f0ec382d8e3
  - "Doutrive '78" (pickup), 24.6 k: https://sketchfab.com/3d-models/30700a84311c4bea9ef722f0773ce92a
  - Not these: the Chevrolet, Chrysler and Toyota ones (real makes, CLAUDE.md rule 7).
- Folder: `assets/vehicles/<name>/`. The wheels as separate nodes if the model has them (the
  driven car turns them).
- Graphics side: `CarModel.build()` / `build_pickup()` / `parked_mesh()` load the model when
  present (paint by instance colour as now), keeping the code-built car as the fallback;
  `Vehicle` collision and seats unchanged (the box sizes stay, checked by NET tests).

### 3. Trees and bushes
- Poly Haven already gives `shrub_02`, `wild_rooibos_bush`, `quiver_tree_01` (in `assets/models`).
- Add from Poly Haven (CC0) if the owner approves: an olive or acacia-like tree for the Levant and
  Gulf maps (the Mac side picks from polyhaven.com/models/nature).

### 4. Fire (code, no files)
- GPUParticles3D with a flipbook of flame and smoke, drawn additively, a flickering light only on
  High and above (a real light stalls the 2015 Mac's GPU, docs/DECISIONS.md), embers.
- The flipbooks generated in code at load (noise), so nothing to download. Graphics side.

### 5. Water (code, no files)
- A water shader: two scrolling normal maps from noise, fresnel towards the sky colour, depth
  tint by the distance to the ground under it, foam at the edges. Replaces `CityMap._water()`'s
  material. Graphics side.

### 6. Houses (the OSM footprints: no model can fit them)
- Each footprint has its own shape, so ready-made house models cannot replace them. Instead, more
  real geometry on the code-built houses (graphics side):
  - roof clutter from models already here: `exterior_aircon_unit`, water tanks (new: a Poly Haven
    or Sketchfab tank, Mac side), satellite dishes;
  - wooden window shutters and recessed frames (Najdi, Hijazi rawasheen), doors with depth;
  - varied parapet heights and steps on long facades;
  - drain spouts (marazeem) on Najdi roofs.
- Landmarks (forts, mosques' minarets, Masmak-like gates) can take models where one fits.

## Order
1. Palms (biggest change on screen, one model).
2. Cars (one sedan, one pickup).
3. Water and fire (code only: the graphics side can start now).
4. Houses' details (code, plus a water tank model).
5. Trees.

After each: before/after pictures from `tools/look_shot.gd` views, fps on the Mac at Medium and
Highest, and on the owner's phone only with his say-so.
