# Platform compatibility (2026-12-14)

Read from `export_presets.cfg` (this cloud copy), `project.godot`, `core/input_setup.gd`,
`scenes/range/touch_controls.gd`, `docs/ANDROID.md`, `docs/BUILD_STORES.md`, `docs/LAUNCH.md`,
`docs/SERVER.md`, `docs/PROGRESS.md`. No build was made for this document.

Note on presets: `export_presets.cfg` is git-ignored (`.gitignore` line 11; it holds signing
settings). This copy has **Android Phone** and **Linux Server** only. The "Android" (emulator, adds
x86_64), "Android Play" (AAB) and "iOS" presets in `docs/BUILD_STORES.md` exist only on the owner's Mac
(NOT VERIFIED from here). **No Windows or macOS preset exists in any source read.**

## Summary

| | Android | PC (Windows / Linux / macOS) | iOS |
|---|---|---|---|
| Export preset | Yes (`Android Phone`, arm64-v8a, APK, debug-key signed via env vars; package `org.worldofwarriors.testbed`, version 0.9 / code 1) | Linux Server only (headless pack). No client preset for Windows/macOS/Linux | On the owner's Mac only (arm64, iOS 15+, export project only; Team ID and bundle id placeholders) |
| Renderer | Compatibility (`.mobile` override) | Forward+ | Compatibility (`.mobile` override) |
| Built | Yes, many times (APK 404 MB, `docs/ANDROID.md`; AAB 504 MB debug, `docs/BUILD_STORES.md` 2026-11-07) | Run from the editor / command line only | Xcode project generated, compiled unsigned `** BUILD SUCCEEDED **` (`docs/LAUNCH.md`); pck 566 MB |
| Run on a device | Owner's TECNO KJ6 / Spark 20 Pro (MediaTek mt6789, Mali GPU, Android 13, 2460x1080) since 2026-10-25 | Owner's 2015 MacBook Pro (Compatibility then; cannot start Forward+); cloud Linux under xvfb with software GL/Vulkan | **Never** |
| Status | Playable dev builds; performance well below 30 fps in larger matches (PERFORMANCE_REPORT.md) | Playable from source; Forward+ path NOT VERIFIED on real hardware | NOT VERIFIED |

## Android (current platform)

- **Tested on the owner's phone** per `docs/PROGRESS.md` (first run 2026-10-25, phone tests through
  2026-12-12) and his reports of Dec 13-14 (see KNOWN_ISSUES.md).
- Preset details: arm64 only, no Gradle (APK), immersive mode, permissions internet / network state /
  Wi-Fi state / **record audio** (voice chat) / vibrate. Exclude filter drops tests, tools, docs,
  reference, builds, Unity/Unreal ports, backend, `*_2k.*` textures and video; include filter adds
  translations and `data/*.json` (`docs/BUILD_STORES.md` notes that `data/online`, `data/voice` etc. must be
  listed). This copy's preset uses the single pattern `data/*.json`; Godot's wildcard is expected to
  match across `/` and so cover `data/maps/`, `data/online/` etc., but that is NOT VERIFIED here — check
  the exported file list on the next phone build.
- Textures: `import_etc2_astc=true`; 1K copies for phones (`core/mobile_res.gd`,
  `tools/make_mobile_textures.py`).
- Touch: floating joystick, right-side look, fire on both sides, aim, crouch/prone toggles, reload,
  jump, grenade, swap, use (context), talk, map; sizes, opacity, sensitivities, gyro (`touch_gyro`),
  icon styles, presets and a layout editor (`ui/touch_layout_editor.gd`).
- Device-aware graphics: render width capped near 1280 px (`Quality.screen_factor`), FPS-based
  automatic lowering (24 fps line on phones), frame cap 30/60 option. No GPU/RAM detection, no thermal
  handling (see GRAPHICS_PIPELINE.md §4).
- Lifecycle: back button pauses (`NOTIFICATION_WM_GO_BACK_REQUEST`); **no handling of
  `NOTIFICATION_APPLICATION_PAUSED/RESUMED`** in the match. ENet peer timeout 15-30 s
  (`PEER_TIMEOUT_MIN_MS/MAX_MS`). What happens when the app is backgrounded mid-match is NOT VERIFIED.
- Store path: AAB via Gradle template, upload key needed (owner); Play Console account and, for a new
  personal account, a 12-tester closed test (`docs/LAUNCH.md`).

## PC

- **Export presets:** none for Windows, macOS or Linux desktop clients. The Linux Server preset is a
  headless server pack (excludes images, sounds, fonts).
- **Renderer:** Forward+ with tier-driven SSAO/SSIL/volumetric fog/SSR (`env/quality.gd`); only ever
  seen on software Vulkan (lavapipe). A real Windows GPU run is required.
- **Keyboard and mouse (in code):** full default map with physical keycodes (`core/input_setup.gd`):
  WASD/arrows, Shift sprint, Ctrl/C crouch, Z prone, Space jump, Q/E lean, LMB fire, RMB aim, R
  reload, 1-4 weapons, wheel swap, F use, G grenade, T throwable, H heal, J boost, X falcon, B next
  loadout, V camera, N night vision, Tab/I inventory, Esc pause, Y/U/K voice. Mouse sensitivity, FOV,
  invert Y in `Settings`.
- **Gamepad (in code):** left stick move, right stick look (`look_*` actions read in
  `Range._sample_input`), A jump, B crouch, X use, Y swap/camera, RB fire, LT aim, LB grenade, D-pad
  prone/lean/next loadout, Start pause, Back inventory; `stick_sensitivity` setting. **No in-game
  remapping; menus have almost no gamepad focus navigation** (3 `grab_focus` calls). Gamepad play NOT
  VERIFIED.
- High refresh rate: `max_fps` 0 (uncapped) allowed; vsync settings not exposed (NOT VERIFIED).
- Adjustable resolution: render scale 0.5-1.0; window mode options not found in `Settings`.
- To do: Windows Desktop preset (owner approval: new export target), test on a real GPU, D3D12 vs
  Vulkan choice, remapping UI, gamepad menu navigation.

## iOS

- Preset exists on the owner's Mac per `docs/BUILD_STORES.md` (not in this copy). Renderer:
  Compatibility via the same `rendering_method.mobile` override — **Android and iOS must not be assumed
  identical**: the GL path on iOS (Apple deprecated OpenGL ES) needs its own check on 4.7.2; the
  Mobile/Forward+ renderers would use Metal (directly or through MoltenVK depending on the Godot
  version) — NOT VERIFIED.
- Touch controls are the same code path as Android (`OS.has_feature("mobile")`), NOT VERIFIED on iOS.
- Lifecycle and memory: no pause/resume handling (see Android); iOS kills apps faster on memory
  pressure, and the phone used 2.2 GB in a 100-player match on Android (`docs/LAUNCH.md`) — iOS memory
  limits NOT VERIFIED. Microphone usage strings exist in the preset per `docs/BUILD_STORES.md`.
- **What is needed and why it cannot be done from this cloud machine:** a Mac with macOS and Xcode
  (the cloud machine is Linux; Godot's iOS export produces an Xcode project that must be compiled and
  signed with Xcode), an Apple Developer Program account (paid, yearly; owner only) for the Team ID,
  certificates and provisioning profiles, an iPhone for testing (TestFlight or direct), and App Store
  Connect for upload. The owner's Mac has Xcode installed (`docs/PROGRESS.md`: Xcode 26, Metal
  toolchain fetched) and compiled the project unsigned once.

## Shared behaviour across platforms (by code)
- Same gameplay code and data on all platforms; differences are only `OS.has_feature("mobile")`
  (touch, render width, auto-quality line, 1K textures) and `Quality.rich()` (Forward+ effects).
- Server-authoritative play is identical; touch players get reduced kick/spread through the
  client-sent `TOUCH` flag (a fairness and security issue, KNOWN_ISSUES.md).
