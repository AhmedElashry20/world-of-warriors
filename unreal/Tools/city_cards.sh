#!/bin/sh
# Pictures of the cities for the menu and the loading screen, taken in the game itself on the afternoon's
# light: Tools/cards/<level>.jpg, which Tools/import_ui.py takes instead of the painted one. Run it after
# a city has changed its look, then import_ui.py again. Build the editor target first.
# Usage: sh Tools/city_cards.sh [level ...; default: every one below]
# UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SHOTS="$ROOT/Saved/Screenshots/MacEditor"
HOUR=16.9
mkdir -p "$ROOT/Tools/cards"
# The level; where the picture is taken from and what it looks at (the rules' metres): the long street
# beside the city's landmark; and the hour, if another than the afternoon's.
while read -r LEVEL VIEW AT; do
	case " ${*:-$LEVEL} " in *" $LEVEL "*) ;; *) continue ;; esac
	[ -f "$ROOT/Content/Maps/$LEVEL.umap" ] || { echo "$LEVEL: no such level here"; continue; }
	rm -f "$SHOTS/Look_card.png"
	WIDTH=1600 HEIGHT=896 sh "$ROOT/Tools/look.sh" "$LEVEL" "${AT:-$HOUR}" "card,$VIEW" < /dev/null
	[ -f "$SHOTS/Look_card.png" ] || { echo "$LEVEL: no picture"; continue; }
	SMALL=$(echo "$LEVEL" | tr '[:upper:]' '[:lower:]')
	sips -Z 1280 -s format jpeg -s formatOptions 86 "$SHOTS/Look_card.png" --out "$ROOT/Tools/cards/$SMALL.jpg" > /dev/null
	echo "$LEVEL: Tools/cards/$SMALL.jpg"
done << 'END'
Algiers 387.7,2.6,64.4,367.2,4.6,120.8
Amman -273.2,2.6,-262.1,-234.7,4.6,-216.1
Baghdad -87.4,2.6,132.1,-48.9,4.6,86.1
Beirut -211.4,2.6,-63.0,-201.0,4.6,-122.1
CapitalCbd -40,2.4,40,-188,130,-104 9.8
Deira -266.9,2.6,505.9,-206.9,4.6,505.9
DohaWestbay 110,2.4,255,-220,95,90 9.4
DubaiDowntown -30,2.6,300,-70,95,-190 16.2
DubaiMarina -60,5,-20,-12,14,-120 16.6
Khartoum -126.7,2.6,42.0,-67.6,4.6,31.6
RiyadhKafd -40,2.4,130,103,110,35 16.3
Tripoli 85.5,2.6,-768.7,131.4,4.6,-730.1
END
