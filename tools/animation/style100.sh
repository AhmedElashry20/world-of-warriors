#!/bin/bash
# The soldiers' tactical walk, jog, sidesteps, backpedal and crouched walks from 100STYLE (Ian Mason,
# CC BY 4.0, https://zenodo.org/records/8127870): its Swat and Crouched takes (BVH, 60 fps), each cut
# to one clean looping gait cycle (bvh_loops.py, inside the take's usable frames from its
# Frame_Cuts.csv) and baked onto the soldiers' Rocketbox skeleton (bake_bvh.gd). The clips of one
# gait take the same time (the last argument), so blended for a diagonal they step together.
#   tools/animation/style100.sh <unzipped 100STYLE folder> <work folder>
# BAKE_ONLY=1: the cycles already cut in <work folder> baked again (after a change to bake_bvh.gd).
# Only these files of the 1.5 GB zip are needed: Frame_Cuts.csv, Swat/Swat_{FW,FR,BW,BR,SW,SR,ID}.bvh,
# Crouched/Crouched_{FW,BW,SW,ID}.bvh.
set -e
SRC="$1"
WORK="$2"
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
mkdir -p "$WORK"
# name  take  first  last  direction  gait  period  [mirror]
JOBS="swat_idle Swat/Swat_ID 636 1395 forward idle -
swat_walk Swat/Swat_FW 554 5475 forward walk 1.1
swat_walk_back Swat/Swat_BW 506 5634 backward walk 1.1
swat_walk_right Swat/Swat_SW 557 3908 right walk 1.1
swat_walk_left Swat/Swat_SW 557 3908 right walk 1.1 mirror
swat_run Swat/Swat_FR 545 4262 forward run 0.8
swat_run_back Swat/Swat_BR 560 3906 backward run 0.8
swat_run_left Swat/Swat_SR 613 2635 left run 0.8
swat_run_right Swat/Swat_SR 613 2635 left run 0.8 mirror
crouch_idle Crouched/Crouched_ID 568 1250 forward idle -
crouch_walk Crouched/Crouched_FW 430 6762 forward walk 1.3
crouch_walk_back Crouched/Crouched_BW 441 7526 backward walk 1.3
crouch_walk_right Crouched/Crouched_SW 503 5153 right walk 1.3
crouch_walk_left Crouched/Crouched_SW 503 5153 right walk 1.3 mirror"
[ "$BAKE_ONLY" = "1" ] || echo "$JOBS" | while read -r name take first last dir gait period mirror; do
	python3 -I "$HERE/bvh_loops.py" "$SRC/$take.bvh" "$first" "$last" "$dir" "$gait" "$WORK/$name.json" $mirror
done
echo "$JOBS" | while read -r name take first last dir gait period mirror; do
	if [ "$period" = "-" ]; then period=""; fi
	"$GODOT" --headless --path "$REPO" --script res://tools/animation/bake_bvh.gd -- "$WORK/$name.json" "$name" $period 2>&1 | grep -E "^BAKE|ERROR"
done
