# Android build

## Build the debug APK (this Mac)

    export JAVA_HOME=/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home
    export ANDROID_HOME=$HOME/Library/Android/sdk
    export GODOT_ANDROID_KEYSTORE_DEBUG_PATH=$HOME/.android/debug.keystore
    export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
    export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
    /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "Android" builds/android/world_of_warriors.apk

Two presets: `Android Phone` (arm64-v8a only, for phones: `builds/android/world_of_warriors_phone.apk`)
and `Android` (also x86_64, for the emulator). Both leave the 2K textures and skies out: phones
load their 1K copies (`MobileRes`, made by `tools/make_mobile_textures.py`). They build package
`org.worldofwarriors.testbed`, landscape, internet permissions for online play. Textures are
imported for mobile too (ETC2/ASTC). Godot's editor settings need `export/android/java_sdk_path`
(set to the JDK above) and `export/android/android_sdk_path`. The debug keystore is the standard
Android one; a release keystore must stay outside the repo (environment variables
`GODOT_ANDROID_KEYSTORE_RELEASE_*`).

## Put it on your phone

1. Copy `builds/android/world_of_warriors.apk` to the phone (USB cable, Google Drive, or a message
   to yourself) and open it; Android asks once to allow installing apps from that source.
2. Or with a cable and USB debugging on (Settings > About phone > tap "Build number" seven times,
   then Developer options > USB debugging):
   `~/Library/Android/sdk/platform-tools/adb install -r builds/android/world_of_warriors.apk`

## Try it in the emulator

A test emulator `WoW_Test` (16 GB storage; the other emulators here were too full for a 404 MB
APK) was made for this. Software rendering in the emulator runs at about 1 frame a second: it
shows that the game runs, not how fast.

    ~/Library/Android/sdk/emulator/emulator -avd WoW_Test -gpu swiftshader_indirect
    ~/Library/Android/sdk/platform-tools/adb install -r builds/android/world_of_warriors.apk
