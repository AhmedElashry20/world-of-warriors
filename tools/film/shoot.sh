#!/bin/sh
# One shot of the opening film: tools/film/shoot.sh <shot[,shot]> <city> <time> <out dir> [pictures a second, 24] [WxH]
# GODOT: the engine. Its display is a virtual one when there is none.
cd "$(dirname "$0")/../.."
export FILM_SHOT="$1" FILM_OUT="$4" FILM_FPS="${5:-24}"
SIZE="${6:-1920x804}"
mkdir -p "$4"
xvfb-run -a -s "-screen 0 ${SIZE}x24" "$GODOT" --audio-driver Dummy --rendering-method gl_compatibility --path . \
	--resolution "$SIZE" --fixed-fps "${5:-24}" --script res://tools/film/film.gd -- --wow-host --wow-port=$((8000 + $$ % 900)) \
	--wow-map="$2" --wow-match=tdm --wow-seed=5 --wow-bots=0 --wow-no-capture --wow-phone-look --wow-time="$3"
