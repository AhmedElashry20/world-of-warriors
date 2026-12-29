#!/bin/sh
# Draws the soldier's poses without the engine (Tools/pose/bench.cpp), to judge a change in a second.
# Usage: sh Tools/pose/bench.sh <out.png> <what> [its words]
#   CLIPS: the folder Tools/import_epic.py dumped its clips to (default Saved/Clips).
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$ROOT/Saved/pose"
B="$ROOT/Saved/pose/bench"
NEW=$(find "$ROOT/Tools/pose" "$ROOT/Source/WorldOfWarriors/Rules/WowPose.h" "$ROOT"/Source/WorldOfWarriors/Rules/WowBody* -newer "$B" 2>/dev/null | head -1)
if [ ! -x "$B" ] || [ -n "$NEW" ]; then
	clang++ -std=c++17 -O2 -Wall -Wextra -I "$ROOT/Tools/pose" -I "$ROOT/Source/WorldOfWarriors" -I "$ROOT/Source/WorldOfWarriors/Rules" \
		"$ROOT/Tools/pose/bench.cpp" $(ls "$ROOT"/Source/WorldOfWarriors/Rules/WowBody*.cpp 2>/dev/null) "$ROOT/Source/WorldOfWarriors/Rules/WowJson.cpp" -lz -o "$B" || exit 1
fi
OUT=$1; shift
"$B" "$ROOT/Import/Soldier" "${CLIPS:-$ROOT/Saved/Clips}" "$OUT" "$@"
