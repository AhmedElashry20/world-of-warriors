#!/bin/sh
# Makes what soldiers dress wounds with and what lies about to be taken, and the sounds of it, from
# nothing but the formulas in Tools/kit: unreal/Import/Kit/*.kit and *.wav. Then, in the editor:
#   UnrealEditor-Cmd WorldOfWarriors.uproject -run=pythonscript -script="Tools/import_kit.py" -AllowCommandletRendering
# sh unreal/Tools/make_kit.sh [only the things whose names begin so]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/../Import/Kit"
mkdir -p "$OUT" "$HERE/../Saved"
clang++ -std=c++20 -O2 -Wall -Wextra "-DKIT_HOME=\"$HERE/kit\"" "$HERE/kit/kit.cpp" -o "$HERE/../Saved/kit"
"$HERE/../Saved/kit" "$OUT" "$@"
python3 "$HERE/kit/sounds.py" "$OUT"
