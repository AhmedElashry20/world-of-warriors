# Graphics changelog

Visible changes, newest first, with the screenshots that show them. Measurements are on this
Mac (see PERFORMANCE_AUDIT.md for conditions).

## 2026-10-30 (graphics side, branch graphics-pass)

- **Cinematic tier (Forward+), for strong devices.** A fifth graphics tier. Picking it writes
  `user://renderer_override.cfg` (read at start-up through `application/config/project_settings_override`),
  so it takes effect on the next launch. Under Forward+: SSAO from High, SSIL and SSR from Ultra,
  SDFGI, volumetric fog, four shadow cascades to 220 m, PCSS-soft sun shadows and TAA at Cinematic.
  Not offered on the web or on Intel Macs. A device that cannot start Forward+ falls back to
  gl_compatibility (`rendering_device/fallback_to_opengl3`); `Settings._check_renderer()` sees that on
  boot, goes back to Ultra and removes the override, and the settings page says why.
  - **Verified:** the fallback path, on a machine with no Vulkan (Linux, Mesa llvmpipe): the
    override was read, Vulkan refused, the engine started in OpenGL, the setting went back to 3 and
    the override was removed.
  - **Not verified:** the Forward+ look itself. No machine here starts Forward+ (no GPU, no
    software Vulkan); it needs a Windows PC with a GPU, an Apple Silicon Mac or a recent phone.
- **Plaster wear:** the patches where plaster has fallen off the mud walls were spread evenly and
  read as camouflage paint. Now mostly low on the wall (rain splash, passers-by), rare above
  1.8-4.5 m, smaller (noise repeat 11 → 7 m), and the bricks pulled a third of the way to the
  plaster colour. Before/after shots sent to the owner in chat (the LFS upload is blocked from the cloud session).
  `tools/wall_swatch.gd` draws a wall material alone in seconds, for tuning without a match.

## 2026-10-22

- Stances seen by others: prone (lying, rifle level), lean (tilt), crouch with the rifle at the
  chest instead of arms raised (`docs/screens/2026-10-22_movement/`).

- Materials: wall shader with dust at the wall foot, sand on upward faces, per-house tint, AO;
  rock on high slopes; thatch and corrugated iron stall roofs (`docs/screens/2026-10-22_materials/`,
  before on the left, after on the right). The change is visible but modest at these views.

- Times of day: morning, noon, sunset, night, each with its own sky, sun, exposure and haze
  (`docs/screens/2026-10-22_time_of_day/`); Ultra tier and a render-scale setting.

- Heat haze over the far desert floor, High only (`docs/screens/2026-10-22_haze/`).
- Dust motes and blowing sand on the wind; muzzle flash lights the hands, rifle and ground.
- Damage vignette shader, hit-direction arc (`docs/screens/2026-10-22_bots/`).
- Ragdoll deaths (`docs/screens/2026-10-22_ragdoll/`).
- Round tapered towers like Masmak, loopholes on the wall (`docs/screens/2026-10-22_towers/`).
- Town square draw calls 370 -> 154, render time 18.4 -> 11–12.8 ms (`docs/screens/2026-10-22_perf/`).
- Bisht over the thobe for some townsmen (`docs/screens/2026-10-22_bisht/`).

## 2026-10-21

- Traditional dress for townspeople (`docs/screens/2026-10-21_dress/`).
- Najdi walled town with market and townspeople (`docs/screens/2026-10-21_town/`).
- Visual pass: terrain, Poly Haven props and textures, HDRI lighting, soldiers
  (`docs/screens/2026-10-21_visual/`), real rifle and arms (`docs/screens/2026-10-21_weapon/`).
