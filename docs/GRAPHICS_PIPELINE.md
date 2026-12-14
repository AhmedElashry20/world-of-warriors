# Graphics pipeline (2026-12-14)

From `project.godot`, `env/quality.gd`, `env/*`, `scenes/range/auto_quality.gd`, the shaders and the
logged history. Godot was not run for this document: **renderer behaviour is NOT VERIFIED here**
unless a dated source is cited. Owner's own rating: graphics 4/10 on Dec 13 (comments in
`scenes/maps/styles/*.gd`), **2/10 on Dec 14**.

## 1. Renderer per platform

| Platform | Renderer in effect | How chosen | Evidence it runs |
|---|---|---|---|
| Desktop (Linux/Windows/macOS editor or build) | Forward+ (Vulkan; D3D12/Metal per platform default) | `renderer/rendering_method="forward_plus"` | Only on the cloud's software Vulkan (lavapipe), 2026-12-12 (`docs/PROGRESS.md`). **Never on a real GPU.** The owner's 2015 Mac cannot run Forward+ (Vulkan/MoltenVK rejects its GPU, root project file §0, `docs/DECISIONS.md` 2026-10-20) |
| Desktop when Vulkan fails | Godot may fall back to OpenGL (Compatibility); the code handles it: `Quality.rich()` is false when `RenderingServer.get_current_rendering_method() != "forward_plus"` | engine fallback (settings for fallback not set in `project.godot`) | NOT VERIFIED |
| Android | Compatibility (OpenGL ES 3) | `renderer/rendering_method.mobile="gl_compatibility"` | Owner's TECNO KJ6 (Mali), many builds since 2026-10-25 (`PROGRESS.md`) |
| iOS | Compatibility (same `.mobile` override applies to iOS) | same | Xcode project compiled unsigned (`docs/LAUNCH.md`); **never run on an iPhone**. Which GL path Godot 4.7.2 uses on iOS for Compatibility is NOT VERIFIED |
| Dedicated server | none (headless) | `--headless` | `docs/SERVER.md` |

The Mobile renderer (Vulkan) was tried on the owner's phone on 2026-10-29: 13.6 fps vs 13.8 on
Compatibility, not kept (`docs/HANDOFF_GRAPHICS.md` line 38).

## 2. Graphics capability matrix

Engine column values are from Godot 4.x documentation as known to the author (**not re-checked
against 4.7.2 release notes; verify before relying on them**). "Project" says what this project does
with it.

| Feature | Compatibility (phones now) | Mobile (unused) | Forward+ (desktop) | Project |
|---|---|---|---|---|
| PBR StandardMaterial3D (albedo/normal/roughness/metal) | Yes | Yes | Yes | Used everywhere (`map_kit.gd` `pbr()`, Poly Haven sets) |
| Directional shadows (PSSM 2/4 splits) | Yes | Yes | Yes | 2 splits on every tier (`quality.gd` comment: 4 cost 7-8 fps for no visible gain) |
| Soft shadow filter | Yes (cheaper path) | Yes | Yes | quality 3 in `project.godot`; blur ×0.45 on Forward+ (`RICH_SHADOW_BLUR`) |
| Omni/spot lights | Limited per-object count | Limited | Clustered | Avoided: real muzzle OmniLight stalled ~145 ms (`PERFORMANCE_AUDIT.md`); faked |
| SSAO (engine) | No | No | Yes | Forward+ Medium+; Compatibility uses custom `AoOverlay` (`env/ssao.gdshader`, depth texture) on High (8 samples) and Ultra (12) |
| SSIL | No | No | Yes | Forward+ High+ (intensity 0.5) |
| SDFGI | No | No | Yes | Off on every tier (walls out of the sun went near black, 2026-12-12) |
| VoxelGI / LightmapGI | Lightmaps only (Compat support partial) | Yes | Yes | Not used (maps built at run time: nothing to bake) |
| Volumetric fog | No | No | Yes | Forward+ High+ |
| Screen-space reflections | No | No | Yes | Forward+ Ultra |
| Reflection probes | Limited/version-dependent | Yes | Yes | One over the covered souq, Forward+ only (`env/interior_light.gd`) |
| Glow/bloom | Yes | Yes | Yes | Compatibility High+; Forward+ Medium+ |
| Tonemap AgX, exposure, adjustments | Yes | Yes | Yes | `env/main_env.tres`; exposure ×1.12, contrast ×1.1 on Forward+ |
| Depth fog / height fog / sky affect | Yes | Yes | Yes | Haze ×0.45 on Forward+ (`RICH_HAZE`) |
| MSAA | Yes | Yes | Yes | High 2x, Ultra 4x |
| TAA / FSR 2 upscaling | No | No (FSR1 only) | Yes | Not used |
| Screen texture in spatial shaders | Yes | Yes | Yes | `heat_haze.gd` (disabled on all tiers: white patch with glow under Compatibility, `quality.gd` comment 2026-10-29) |
| Depth texture in spatial shaders | Yes | Yes | Yes | `env/ssao.gdshader`, `heat_haze.gd` |
| Global shader uniforms | Yes | Yes | Yes | `project.godot` `[shader_globals]`; read by building, ground, openings, furniture, skyline, maghrebi_seafront, gulf_glass shaders |
| Vertex colour colour-space | sRGB | linear | linear | Fixed by `scenes/maps/vcol.gdshaderinc` and `vertex_color_is_srgb` (`PROGRESS.md` 2026-12-12) |
| Occlusion culling (OccluderInstance3D) | Yes (CPU raster) | Yes | Yes | On in `project.godot`; occluders made in `city_map.gd` (~line 547); "gave nothing" on the town (`HANDOFF_GRAPHICS.md`) |
| Mesh LOD / visibility ranges | Yes | Yes | Yes | `mesh_lod_threshold` per tier; visibility ranges in maps; one LOD per 100 m chunk |
| Decals | No (Compat lacks Decal node, per docs) | Yes | Yes | Bullet holes are meshes/quads in `range_fx.gd` (NOT VERIFIED which) |

### Shader validation (by reading; not rendered for this audit)
| Shader | Uses | Compatibility | Forward+ |
|---|---|---|---|
| `scenes/maps/building.gdshader` (255 lines) | globals, worn patches, `inside_sky` | Yes (phone builds) | Yes (lavapipe 2026-12-12) |
| `openings.gdshader`, `ground.gdshader`, `furniture.gdshader`, `skyline*.gdshader(inc)` | globals, haze include | Yes | Yes (lavapipe) |
| `styles/gulf_glass.gdshader` | globals, Fresnel, night rooms | Yes (software GL renders, `reports/gulf_modern-part12.md`) | NOT VERIFIED |
| `styles/gulf_wake.gdshader`, `wet_glow.gdshader`, `rain.gdshader`, `haboob_wall.gdshader` | unshaded transparent | Yes ("drawn on the phone's renderer too", git log) | NOT VERIFIED |
| `env/hazy_sky.gdshader` | sky shader, `sky_gamma` 1.45 on Forward+ | Yes | Yes (lavapipe) |
| `env/ssao.gdshader` | depth texture | Yes (only used there) | not used |
| `scenes/range/{terrain,grass,dressed,outfit,parked_car}.gdshader`, `scenes/world/*.gdshader` | standard | Yes | NOT VERIFIED on a GPU |
| `ui/night_vision.gdshader` | canvas screen texture | NOT VERIFIED | NOT VERIFIED |
| Inline shaders in `loot_ring.gd`, `zone_view.gd`, `night_sky.gd`, `case_model.gd`, `range_hud.gd`, `ui/film_layer.gd`, `heat_haze.gd` | various | NOT VERIFIED individually | NOT VERIFIED |

## 3. Current tiers (`env/quality.gd` `TIERS`, applied by `Quality.apply` from `Range._apply_graphics`)

| Setting | LOW (0) | MEDIUM (1, default) | HIGH (2) | ULTRA (3) |
|---|---|---|---|---|
| 3D render scale (× `Settings.render_scale` 0.5-1 × phone `screen_factor`) | 0.75 | 1.0 | 1.0 | 1.0 |
| Sun shadow distance (m) / splits / atlas | 40 / 2 / 2048 | 60 / 2 / 2048 | 100 / 2 / 4096 (blend splits) | 160 / 2 / 4096 |
| MSAA | off | off | 2x | 4x |
| Glow | off (Forward+: off) | off (Forward+: on) | on | on |
| Heat haze | off | off | off | off |
| Mesh LOD threshold | 8.0 | 4.0 | 1.5 | 1.0 |
| Camera far (m) | 260 | 400 | 600 | 700 |
| AO overlay samples (Compatibility) | 0 | 0 | 8 | 12 |
| Forward+ only: SSAO / SSIL / SDFGI / vol. fog / SSR | -/-/-/-/- | on/-/-/-/- | on/on/-/on/- | on/on/-/on/on |
| Other soldiers drawn to (far + 150 m, `soldier_far`) | 410 m | 550 m | 750 m | 850 m |
| Soldier kit drawn to (`KIT_FAR`) | 90 m | 90 m | 90 m | 90 m |
| Texture sets (`map_kit.gd`) | 1K | 1K | 2K on desktop | 2K on desktop |

Other tier-dependent content: grass cell distance (`city_map.gd`), detail/shop/square draw distances
in `styles/{cairene,hijazi,gulf,damascene}.gd`, plain high windows on Low in Gulf-modern
(`reports/gulf_modern-part12.md`), fine shading switch in `maghrebi.gd`, soldier shadows from Medium
(`net_player.gd:1322`). Phones: 2K files are not exported; `MobileRes` loads 1K copies; the 3D view
is drawn about 1280 px wide (`Quality.screen_factor`, `MOBILE_WIDTH`).

Player controls (`autoload/settings.gd`): tier 0-3, `auto_graphics` (default on), `render_scale`,
`shadows` on/off, `max_fps` (0/30/60), `perf_stats`. Debug builds: `perf_off` switches (haze, glow,
msaa, shadows, grass, far, lod, scale, atlas, soft, clutter, worn, nimr, anim, bots, ao, tick30 …).

Automatic lowering (`AutoQuality`): after 8 s settling, a 5 s window below 48 fps (desktop) or 24 fps
(phone) drops one tier, saves it and tells the player; with auto off, a hint after 12 s below 25 fps.
**There is no hardware detection and no automatic raising.** Settings start at MEDIUM on every device.

## 4. Proposal: LOW / MEDIUM / HIGH / ULTRA with device detection — **NOT IMPLEMENTED (proposal only)**

The four tiers already exist with these names; the proposal keeps them 1:1 (no save-format change:
`settings.cfg [video] graphics` stays 0-3) and fills the controls the brief lists that are missing.

| Brief's control | LOW | MEDIUM | HIGH | ULTRA | Today |
|---|---|---|---|---|---|
| Render scale | 0.70-0.75 | 0.85-1.0 | 1.0 | 1.0 (+FSR2 on Forward+ when < native) | exists (no FSR) |
| Shadow quality | 40 m, 2048 | 60 m, 2048 | 100 m, 4096 | 160 m, 4096, soft high | exists |
| Texture quality | 1K, aniso 2 | 1K, aniso 4 | 2K (desktop) | 2K + full aniso | partly (1K/2K by platform+tier) |
| View distance / LOD | 260 / 8.0 | 400 / 4.0 | 600 / 1.5 | 700 / 1.0 | exists |
| Effects (glow, AO, vol. fog, SSIL) | none | Compat: none; F+: SSAO, glow | AO, glow, F+: SSIL, vol. fog | + SSR | exists |
| Particle density | 0.4× | 0.7× | 1.0× | 1.0× | **missing** (only debug `perf_off` keys) |
| Ambient effects (dust, townsfolk, grass, clutter) | reduced counts | | | full | partly (grass by tier) |
| Anti-aliasing | none (or FXAA) | FXAA | MSAA 2x | MSAA 4x / TAA on F+ | MSAA only |
| Reflections | none | none | probe (F+) | probe + SSR (F+) | partly |

Device detection (first launch and when the device changes), using only engine calls; thresholds
must be set from measurements, not guessed:
1. `OS.has_feature("mobile")` and `OS.get_name()` → platform family.
2. `RenderingServer.get_video_adapter_name()` / `get_video_adapter_vendor()` → GPU family table (e.g. Mali-G57 class
   → LOW, Adreno 7xx/Apple A15+ → MEDIUM-HIGH; desktop discrete → HIGH).
3. `OS.get_processor_count()`, `OS.get_memory_info()` (physical RAM) and screen size → caps
   (e.g. < 4 GB RAM → never above LOW).
4. Runtime monitor (exists as `AutoQuality`): keep lowering; add a careful raise after a long stable
   window; on phones never pick ULTRA automatically, and cap the automatic choice at HIGH until a
   device is measured.
5. Thermal: Godot has no portable thermal API (NOT VERIFIED for 4.7.2); proxy by sustained frame-time
   rise, or an Android plugin later (owner approval needed for any plugin).

Validation needed before adoption: each tier measured on the owner's phone and on a real desktop GPU
(FPS, frame time, memory), screenshots per tier on both renderers.
