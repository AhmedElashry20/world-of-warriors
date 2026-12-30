#!/bin/sh
# Makes the people of the cities (Tools/people) from the avatars and clips of assets/characters into
# unreal/Import/People, for Tools/import_people.py. Some ten minutes: every robe is sewn, dropped on a
# body and swung through every step. Needs only the Mac's own clang and sips.
#   sh Tools/make_people.sh
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$HERE/Import/People"
mkdir -p "$OUT" "$HERE/Saved"
clang++ -std=c++20 -O3 -Wall -Wextra "$HERE"/Tools/people/*.cpp -lz -o "$HERE/Saved/tailor"
"$HERE/Saved/tailor" "$HERE/../assets/characters" "$OUT"
