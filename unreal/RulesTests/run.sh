#!/bin/sh
# Builds and runs the rules' tests three ways: g++ strict, clang strict (sign conversions too),
# and with AddressSanitizer + UndefinedBehaviorSanitizer. Usage: sh unreal/RulesTests/run.sh [build dir]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-${TMPDIR:-/tmp}/wow_rules}
mkdir -p "$OUT"
SRC="$HERE/*.cpp $HERE/../Source/WorldOfWarriors/Rules/*.cpp"
STRICT="-std=c++17 -Wall -Wextra -Wshadow -Wconversion -Werror"
echo "== g++"
g++ $STRICT -O2 $SRC -o "$OUT/gcc" && "$OUT/gcc"
echo "== clang++"
clang++ $STRICT -Wsign-conversion -O2 $SRC -o "$OUT/clang" && "$OUT/clang"
echo "== g++ with ASan + UBSan"
g++ -std=c++17 -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all $SRC -o "$OUT/asan" && "$OUT/asan"
echo "== all rules as one unity file (as Unreal builds them)"
UNITY="$OUT/unity.cpp"
: > "$UNITY"
for f in "$HERE"/../Source/WorldOfWarriors/Rules/*.cpp; do echo "#include \"$f\"" >> "$UNITY"; done
g++ -std=c++17 -Wall -Wextra -Wshadow -Werror -fsyntax-only "$UNITY" && echo "unity build: clean"
