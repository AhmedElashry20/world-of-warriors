# Store builds

## Google Play (AAB)

1. Once: the Gradle template: unpack `android_source.zip` from Godot's export templates into `android/build`, write the
   templates' `version.txt` into `android/.build_version`, add an empty `android/build/.gdignore` (what the editor's
   "Install Android Build Template" does; `android/` is not in git).
2. Preset "Android Play" in `export_presets.cfg` (not in git): the "Android Phone" preset with
   `gradle_build/use_gradle_build=true`, `gradle_build/export_format=1` (AAB), `gradle_build/min_sdk="24"`,
   `gradle_build/target_sdk="36"`, arm64 only; `include_filter` with `data/online/*.json`; `exclude_filter` with
   `unreal/*`.
   Every preset's `include_filter` (the JSON the game reads with FileAccess is exported only when listed):
   `localization/*.translation, data/maps/*.json, data/maps_grow/*.json, data/story/*.json, data/online/*.json, data/world/*.json,
   data/voice/*.json` (`data/voice` added 2026-11-24, for the spoken lines' speakers).
3. Build with the JVM in English (on this Mac's Arabic locale bundletool wrote `classes٢.dex` and failed):

       JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home \
       JAVA_TOOL_OPTIONS="-Duser.language=en -Duser.country=US" LC_ALL=en_US.UTF-8 \
       godot --headless --path . --export-release "Android Play" builds/play/world_of_warriors.aab

   `--export-release` needs the owner's upload keystore in the preset (`keystore/release*`); `--export-debug` signs
   with the debug key, for trying only.
4. 2026-11-07 (debug): 504 MB; base module 28 MB compressed, the game's data in the install-time asset pack
   (`assetPackInstallTime`) 475 MB compressed.

## App Store (iOS)

1. Preset "iOS" (`export_presets.cfg`): arm64, `application/export_project_only=true`, iOS 15 or later, iPhone and
   iPad, the microphone's reason in English and Arabic; `application/app_store_team_id` and
   `application/bundle_identifier` are placeholders until the owner's Team ID and the final app id are known.
2. `godot --headless --path . --export-release "iOS" builds/ios/WorldOfWarriors.ipa` writes the Xcode project
   (`builds/ios/WorldOfWarriors.xcodeproj`) and the game's data (`WorldOfWarriors.pck`, 566 MB).
3. In Xcode, with the owner's Apple account: Signing & Capabilities (his team), then Product > Archive and upload to
   App Store Connect.
