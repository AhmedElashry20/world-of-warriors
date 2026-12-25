class_name WarriorLevel
extends RefCounted
## The player's own level, over every mode: all the experience ever earned in matches and
## challenges (kept with the store, Shop's "total_xp"), which never goes down and never resets with
## a season. Each level pays warrior stars, some a look from the city collection (data/shop.json
## "levels"). Looks and stars only: a level changes nothing in a match.
## (Apart from the story character's level, Progression, which is that save's own.)

const MAX := 100
const FIRST := 100
const STEP := 50
const MOST := 1200
## A name for the level, from this level on (strings: level.t_<name>).
const TITLES := [[1, "recruit"], [5, "fighter"], [10, "scout"], [15, "hunter"], [20, "rider"], [30, "captain"],
	[40, "leader"], [50, "falcon"], [70, "leopard"], [90, "legend"]]


## Experience from `level` to the next (0 at the last).
static func need(level: int) -> int:
	return 0 if level >= MAX else mini(FIRST + STEP * (maxi(level, 1) - 1), MOST)


## {"level", "into" (experience past the level's start), "need" (to the next; 0 at the last)}.
static func at(total_xp: int) -> Dictionary:
	var level := 1
	var left := maxi(total_xp, 0)
	while level < MAX and left >= need(level):
		left -= need(level)
		level += 1
	return {"level": level, "into": left if level < MAX else 0, "need": need(level)}


static func title_key(level: int) -> String:
	var out := "recruit"
	for t: Array in TITLES:
		if level >= int(t[0]):
			out = String(t[1])
	return "level.t_" + out


## What reaching `level` pays: {"stars", and "grant" where it gives a look}, from the catalog's
## "levels" (Shop.parse).
static func reward(level: int, levels: Dictionary) -> Dictionary:
	if level < 2 or level > MAX or levels.is_empty():
		return {}
	var out := {"stars": int(levels["fifth"] if level % 5 == 0 else levels["each"])}
	var g := String((levels["grants"] as Dictionary).get(level, ""))
	if g != "":
		out["grant"] = g
	return out


## The next level over `level` that gives a look (0 when none is left).
static func next_look(level: int, levels: Dictionary) -> int:
	var best := 0
	for l: int in (levels.get("grants", {}) as Dictionary):
		if l > level and (best == 0 or l < best):
			best = l
	return best
