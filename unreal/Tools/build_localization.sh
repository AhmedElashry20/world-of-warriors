#!/bin/sh
# Builds the game's translations (Content/Localization/Game) from Content/Localization/WowStrings.csv
# and ar/WowStrings.po. Run it after either changes. Usage: sh Tools/build_localization.sh
# UE_ROOT: the engine's folder, if it is not the default below.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOC="$ROOT/Content/Localization"
mkdir -p "$LOC/Game/ar"
cp "$LOC/ar/WowStrings.po" "$LOC/Game/ar/Game.po"
"$UE/Engine/Binaries/Mac/UnrealEditor-Cmd" "$ROOT/WorldOfWarriors.uproject" -run=GatherText \
	-config=Config/Localization/Game.ini -unattended -nopause -nullrhi -nosplash -stdout
