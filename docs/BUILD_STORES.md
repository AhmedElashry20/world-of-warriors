# Store builds

## An APK given out directly (the trial of Jan 20)

1. `cp tools/build/android_apk.cfg export_presets.cfg` (not in git), then in the editor: the real package name, the
   version, the launch icons and the release keystore. **Keep one keystore and one package name for good**: a phone
   installs a newer APK over the old one, with the player's progress, only when both are the same and
   `version/code` is higher.
2. No Gradle here: `godot --headless --path . --export-release "Android APK" builds/wow.apk`. arm64 only.
3. `*_2k.*` is left out (phones read the `_1k` copies: `core/mobile_res.gd`). Measured Dec 25: 739 MB of files, about
   490 MB as a zip packs them, so an APK of about 520 MB (counted, not built: this machine has no export templates).
4. Before giving it out: `GODOT=<engine> tools/build/check_pack.sh riyadh case` packs the same files and starts the game
   from the pack alone. Dec 25: the opening film, Riyadh's Case Run and Cairo's team match started with no error.
5. Players must allow "install unknown apps" for the app they open the file with; Play Protect may ask once more.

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
