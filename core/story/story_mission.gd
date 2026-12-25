class_name StoryMission
extends RefCounted
## A story mission (the owner: "the game should have stories"), read from data/story/<id>.json:
## a title, briefing lines, and steps done one after the other. Pure logic: the server runs it and
## sends clients `to_array()`; places are given as names the map resolves (`at`), and every text
## is a key in localization/strings.csv. Armies and people are fictional (no real nations).
##
## Step kinds:
##   "goto"    reach `at` (within `radius` m)
##   "clear"   no enemy left within `radius` m of `at` (after `count` were sent there)
##   "hold"    stay within `radius` m of `at` for `seconds` while enemies come (being away pauses it)
##   "plant"   at `at` (within `radius` m), hold USE for `seconds` (charges, a device); what is done
##             stays done if let go
##   "extract" reach `at` to end the mission (won); with `"chase": <count>`, that many enemies come
##             after the player from behind on the way there (half at once, half CHASE_AGAIN s on)
##   "search"  (Chapter 2) `count` points (the server picks them from the map's street points, spread
##             round `at` within `radius` m); reach each, in any order, to collect what is there
##             (SEARCH_REACH m). The HUD counts n/count and marks the nearest left.
##   "rescue"  (Chapter 2) the ally `ally` (an index in allies) is a captive at `at`, held by `count`
##             guards within `guard_radius` m of it; with them down, reach the captive (within
##             `radius` m): they join and follow from then on. Until then the captive cannot be hurt.
## A "plant" step may carry `"blast": false` (a tracking beacon, not a charge): nothing goes up when
## the mission is won.
## A step may carry `"escort": {"ally": <index in allies>, "lost": <text key>}`: if that ally falls
## while the step is in play, the mission is lost (the text says why).
## A step may carry `"unseen": true` (Chapter 3; goto, search and plant only): stealth. The step needs
## `guards` (sentries the server posts round the step's place: they stand at their posts and look, they
## do not roam), and if any sentry's own senses take the player in (the bots' sight and hearing, see
## StoryDirector.spotted: it sees them, or it heard them and goes to look) the mission is lost with
## `story.lost_spotted` (or the step's own `lost` text). Sentries read only the player, never the
## allies, and the allies hold their fire while it lasts.
## A step may carry `"limit": <seconds>` (Chapter 3; any kind): the step must be done within that many
## seconds of its start or the mission is lost (`story.lost_time`, or the step's own `lost` text). The
## harder levels shorten it: the limit is divided by the level's `time` (Easy 1.18 x, Hard 0.91 x,
## Veteran 0.83 x). A step begun again (a resumed checkpoint) starts its clock again.
## Each step may carry `lines`: [{"who": key, "say": key, "after": seconds}], radio lines shown in
## order once the step starts.

const DATA := "res://data/story/%s.json"
const KINDS := ["goto", "clear", "hold", "plant", "extract", "search", "rescue"]
## How near (m) the player must come to collect a point of a "search".
const SEARCH_REACH := 3.5
const SEARCH_MAX := 12
## The steps a stealth ("unseen") can be on, and the range of a time "limit" (seconds).
const UNSEEN_KINDS := ["goto", "search", "plant"]
const LIMIT_MIN := 10.0
const LIMIT_MAX := 900.0
## A hold's last seconds: its waves come twice as fast (last_push). Holds shorter than this many
## times it have none.
const LAST_PUSH := 16.0
const CHASE_MAX := 8
enum State { BRIEFING, PLAYING, WON, FAILED }

var id := ""
var title_key := ""
var map_name := ""
## The light it is played under (a TimeOfDay preset).
var time_name := "noon"
var briefing: PackedStringArray = []
## The names over the friendly soldiers with the player (keys), in the order they join.
var allies: PackedStringArray = []
## True when the allies come with the player (Hana, Yasser: they meet the player and go with them);
## false, they hold the place (Rashid's section, pinned at Masmak's gate).
var allies_follow := false
## The chapter of the story it belongs to (1: Riyadh to Damascus, 2: the money, 3: the unpaid).
var chapter := 1
## How far along the campaign it is (0 for the first): each tier sharpens the mercenaries a little
## (DifficultyLevels.tier_skill), so the eight missions rise as levels do.
var tier := 0
## The difficulty level it is played at (DifficultyLevels): the server sets it at Start and tells
## the clients in `to_array`. Scales the seconds of a hold and a plant.
var difficulty := "normal"
## Experience for finishing it the first time (paid once, under reward_txn).
var xp := 0
var steps: Array[Dictionary] = []
## Where the run is: the step, its progress (seconds held), seconds since it began, state.
var index := 0
var held := 0.0
var step_time := 0.0
var state := State.BRIEFING
## Lines already said in this step (how many of its `lines`).
var said := 0
## Holding: seconds the place has been overrun (OVERRUN_ENEMIES or more enemies in it while the
## player is away from it); at OVERRUN_TIME the mission is lost. It recovers while it is not.
const OVERRUN_ENEMIES := 3
const OVERRUN_TIME := 12.0
var overrun := 0.0
## A "search": which of its points were collected (bit i = point i). It lives with the step: a
## step begun again (a resumed checkpoint) starts it over.
var found := 0
## Why a lost mission was lost: a text key ("" for being overrun, or not lost).
var fail_key := ""


const ORDER := "res://data/story/order.json"


## The missions in the order they are played.
static func order() -> Array:
	var f := FileAccess.open(ORDER, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	return d if d is Array else []


## The first mission not yet done (`done`: ids); the last one once all are.
static func next_id(done: PackedStringArray) -> String:
	var all := order()
	for id: Variant in all:
		if not String(id) in done:
			return String(id)
	return String(all.back()) if not all.is_empty() else ""


## The missions open to play: every one done, and the next after them (in order).
static func open_ids(done: PackedStringArray) -> Array:
	var out: Array = []
	for id: Variant in order():
		out.append(String(id))
		if not String(id) in done:
			break
	return out


## The mission after `mission_id` in the order, "" after the last (the campaign is complete).
static func next_after(mission_id: String) -> String:
	var all := order()
	var i := all.find(mission_id)
	return String(all[i + 1]) if i >= 0 and i + 1 < all.size() else ""


## What the end screen's first button does: {"play": mission id ("" for none), "key": its label key
## ("" for none), "head": the heading key}. Lost: try this one again. Won: the next mission, or, after
## the last, nothing to play (the campaign is complete; the second button goes back to the menu). The
## last of a chapter says so in the heading (story.chapter_done.<n>) and still offers the next.
static func end_plan(mission_id: String, lost: bool, why := "") -> Dictionary:
	if lost:
		return {"play": mission_id, "key": "story.retry", "head": why if not why.is_empty() else "story.failed_overrun"}
	var next := next_after(mission_id)
	if next.is_empty():
		return {"play": "", "key": "", "head": "story.campaign_complete"}
	# The last mission of a chapter: its end is told (the next one is the next chapter's first).
	var here := chapter_of(mission_id)
	if chapter_of(next) != here:
		return {"play": next, "key": "story.next", "head": "story.chapter_done.%d" % here}
	return {"play": next, "key": "story.next", "head": "story.won"}


## The chapter a mission is in (1 for one with no `chapter`, or unknown).
static func chapter_of(mission_id: String) -> int:
	var m := load_mission(mission_id)
	return m.chapter if m else 1


## The chapter's name key ("story.chapter_name.2"): the briefing's eyebrow and the lobby's prefix.
static func chapter_key(chapter_no: int) -> String:
	return "story.chapter_name.%d" % chapter_no


static func load_mission(mission_id: String) -> StoryMission:
	var f := FileAccess.open(DATA % mission_id, FileAccess.READ)
	if f == null:
		return null
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return null
	return from_dict(d)


static func from_dict(d: Dictionary) -> StoryMission:
	var m := StoryMission.new()
	m.id = String(d.get("id", ""))
	m.title_key = String(d.get("title", ""))
	m.map_name = String(d.get("map", ""))
	m.time_name = String(d.get("time", "noon"))
	for b: Variant in d.get("briefing", []):
		m.briefing.append(String(b))
	for a: Variant in d.get("allies", []):
		m.allies.append(String(a))
	m.allies_follow = bool(d.get("allies_follow", false))
	m.xp = maxi(int(d.get("xp", 0)), 0)
	m.chapter = maxi(int(d.get("chapter", 1)), 1)
	m.tier = clampi(int(d.get("tier", 0)), 0, 20)
	for s: Variant in d.get("steps", []):
		if s is Dictionary and String((s as Dictionary).get("kind", "")) in KINDS:
			m.steps.append(s)
	return m


## Problems with the data (an empty list when it is sound).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if id.is_empty() or title_key.is_empty() or map_name.is_empty():
		out.append("id, title and map are needed")
	if steps.is_empty():
		out.append("no steps")
	elif String(steps.back().get("kind")) != "extract":
		out.append("the last step must be an extract")
	if xp <= 0:
		out.append("xp: a reward is needed")
	for i in steps.size():
		var s := steps[i]
		if String(s.get("at", "")).is_empty() or String(s.get("objective", "")).is_empty():
			out.append("step %d: needs at and objective" % i)
		if String(s["kind"]) in ["hold", "plant"] and float(s.get("seconds", 0.0)) <= 0.0:
			out.append("step %d: %s needs seconds" % [i, s["kind"]])
		if String(s["kind"]) == "clear" and int(s.get("count", 0)) <= 0:
			out.append("step %d: clear needs a count" % i)
		if String(s["kind"]) == "search":
			var n := int(s.get("count", 0))
			if n < 1 or n > SEARCH_MAX or float(s.get("radius", 0.0)) < 15.0:
				out.append("step %d: search needs a count of 1-%d and a radius of 15 m or more" % [i, SEARCH_MAX])
		if String(s["kind"]) == "rescue":
			var a := int(s.get("ally", -1))
			if a < 0 or a >= allies.size() or int(s.get("count", -1)) < 0 or float(s.get("guard_radius", 0.0)) < 10.0:
				out.append("step %d: rescue needs an ally of the mission, a guard count and a guard_radius of 10 m or more" % [i])
		_step_problems_ext(i, s, out)
		var esc: Variant = s.get("escort")
		if esc != null and not (esc is Dictionary and int((esc as Dictionary).get("ally", -1)) >= 0 and int((esc as Dictionary).get("ally", -1)) < allies.size() and not String((esc as Dictionary).get("lost", "")).is_empty()):
			out.append("step %d: escort needs an ally of the mission and a lost text" % i)
	return out


## Problems of a step's `unseen`, `limit`, `guards` and `lost` (Chapter 3's fields).
func _step_problems_ext(i: int, s: Dictionary, out: PackedStringArray) -> void:
	var kind := String(s["kind"])
	if s.has("limit"):
		var lim: Variant = s["limit"]
		if not (lim is float or lim is int) or not is_finite(float(lim)) or float(lim) < LIMIT_MIN or float(lim) > LIMIT_MAX:
			out.append("step %d: limit is seconds, %d to %d" % [i, int(LIMIT_MIN), int(LIMIT_MAX)])
	if s.has("chase") and (kind != "extract" or int(s["chase"]) < 1 or int(s["chase"]) > CHASE_MAX):
		out.append("step %d: chase is for an extract, 1 to %d" % [i, CHASE_MAX])
	if s.has("lost") and (not s["lost"] is String or (s["lost"] as String).is_empty()):
		out.append("step %d: lost is a text key" % i)
	var unseen: Variant = s.get("unseen", false)
	if not unseen is bool:
		out.append("step %d: unseen is true or false" % i)
		unseen = false
	var guards := int(s.get("guards", 0))
	if bool(unseen):
		if not kind in UNSEEN_KINDS:
			out.append("step %d: unseen is for %s steps only" % [i, ", ".join(PackedStringArray(UNSEEN_KINDS))])
		if guards < 1:
			out.append("step %d: unseen needs guards (sentries) of 1 or more" % i)
	# Sentries of a reach or a charge are posted round it, so they need a ring to stand in; a search's
	# ring is its own radius. Without `unseen` only a search keeps guards (they roam it).
	if guards > 0 and kind in ["goto", "plant"]:
		if not bool(unseen):
			out.append("step %d: %s guards are sentries: they need unseen" % [i, kind])
		elif float(s.get("guard_radius", 0.0)) < 20.0:
			out.append("step %d: sentries need a guard_radius of 20 m or more" % [i])
	if s.has("guard_near") and (float(s["guard_near"]) < 0.0 or float(s["guard_near"]) >= float(s.get("guard_radius", s.get("radius", 40.0))) * 0.8):
		out.append("step %d: guard_near must lie inside the guard ring" % i)


## The mercenaries' aim for a player of `level` (BotBrain.skill): a new character meets the easy
## 0.6 (the auto player fell about 20 times in the first mission at 1.0), and each level after the
## first sharpens them a little, up to MAX_SKILL. The server uses the level the player's own side
## told it at Start: it only sets how hard their own mission is.
const BASE_SKILL := 0.6
const MAX_SKILL := 0.85
const SKILL_PER_LEVEL := 0.015
static func enemy_skill(level: int) -> float:
	return clampf(BASE_SKILL + SKILL_PER_LEVEL * float(maxi(level, 1) - 1), BASE_SKILL, MAX_SKILL)


## The mercenaries' aim for a player of `level` in a mission of campaign `tier` at difficulty
## `level_id`: enemy_skill, sharpened DifficultyLevels.tier_skill a tier, times the level's own skill.
## Tier 0 at Normal is enemy_skill itself.
static func skill_for(player_level: int, tier_no: int, level_id: String) -> float:
	return enemy_skill(player_level) * (1.0 + DifficultyLevels.tier_skill() * float(maxi(tier_no, 0))) * DifficultyLevels.mult(level_id, "skill")


## The transaction id of a mission's reward: one per mission and level, so a repeated message, or
## playing it again at the same level, never pays twice (CharacterData.take_match_xp keeps the ids
## it has taken). Normal's is the id every earlier build used ("story:<mission>"); the others add
## the level ("story:<mission>:hard").
static func reward_txn(mission_id: String, level_id := "normal") -> String:
	var l := DifficultyLevels.normalize(level_id)
	return "story:%s" % mission_id if l == "normal" else "story:%s:%s" % [mission_id, l]


## The experience a mission of `mission_xp` pays when won at `level_id`.
static func reward_xp(mission_xp: int, level_id: String) -> int:
	return roundi(float(mission_xp) * DifficultyLevels.mult(level_id, "xp"))


## What to credit for the reward `txn` of `xp` (what the server told), given the transaction ids
## `taken` already: the pay is for the hardest level won, never more than once. A level's id is paid
## once, and only what exceeds the best level paid before (Easy, then Hard: the rest of Hard's pay;
## Hard, then Easy: nothing, the id is only marked). A txn this does not understand is paid as told.
static func reward_due(txn: String, xp: int, taken: Array) -> int:
	var parts := txn.split(":")
	if parts.size() < 2 or parts.size() > 3 or parts[0] != "story":
		return xp
	var m := load_mission(parts[1])
	if m == null:
		return xp
	var best := 0
	for l: String in DifficultyLevels.ids():
		if taken.has(reward_txn(m.id, l)):
			best = maxi(best, reward_xp(m.xp, l))
	return maxi(xp - best, 0)


func step() -> Dictionary:
	return steps[index] if index < steps.size() else {}


func radius() -> float:
	return float(step().get("radius", 6.0))


## Briefing read: play starts at the first step.
## `at`: the step to start from (a verified checkpoint's; 0 from the beginning).
func begin(at := 0) -> void:
	if state == State.BRIEFING:
		state = State.PLAYING
		_enter(clampi(at, 0, maxi(steps.size() - 1, 0)))


func fail(why := "") -> void:
	if state == State.PLAYING:
		state = State.FAILED
		fail_key = why


## The ally the current step has to keep alive (index in `allies`), or -1.
func escort_ally() -> int:
	var e: Variant = step().get("escort")
	return int((e as Dictionary).get("ally", -1)) if e is Dictionary else -1


## One server tick. `dist`: the player's distance (m) to the step's place; `enemies_near`: enemies
## alive within the step's radius of it (and, for "clear", how many of its count are left in all).
## `spotted`: a sentry took the player in (only counts in an "unseen" step: lost). A step with a `limit`
## still undone when its time is up: lost. Returns what happened: {"done": the step finished, "lines":
## line dictionaries to show now}.
func tick(dt: float, dist: float, enemies_near: int, using := false, escort_down := false, spotted := false) -> Dictionary:
	var out := {"done": false, "lines": []}
	if state != State.PLAYING:
		return out
	# The ally to keep alive fell: lost, whatever else the step has done.
	if escort_down and escort_ally() >= 0:
		fail(String((step()["escort"] as Dictionary).get("lost", "")))
		return out
	# Seen in a stealth step: lost, whatever else the step has done.
	if spotted and unseen():
		fail(lost_text("story.lost_spotted"))
		return out
	step_time += dt
	var lines: Array = step().get("lines", [])
	while said < lines.size() and step_time >= float((lines[said] as Dictionary).get("after", 0.0)):
		(out["lines"] as Array).append(lines[said])
		said += 1
	var inside := dist <= radius()
	var finished := false
	match String(step()["kind"]):
		"goto":
			finished = inside
		"clear":
			finished = enemies_near == 0 and step_time > 0.5
		"hold":
			if inside:
				held += dt
			finished = held >= seconds()
			if not inside and enemies_near >= OVERRUN_ENEMIES:
				overrun += dt
			else:
				overrun = maxf(overrun - dt, 0.0)
			if overrun >= OVERRUN_TIME and not finished:
				state = State.FAILED
				return out
		"plant":
			if inside and using:
				held += dt
			finished = held >= seconds()
		"extract":
			finished = inside
		"search":
			finished = found_count() >= int(step().get("count", 1))
		"rescue":
			finished = inside and enemies_near == 0 and step_time > 0.5
	# Time up with the step not done (done on the very tick it runs out counts as done).
	if not finished and limit_seconds() > 0.0 and step_time >= limit_seconds():
		fail(lost_text("story.lost_time"))
		return out
	if finished:
		out["done"] = true
		if index + 1 >= steps.size():
			state = State.WON
		else:
			_enter(index + 1)
	return out


func _enter(i: int) -> void:
	index = i
	held = 0.0
	overrun = 0.0
	step_time = 0.0
	said = 0
	found = 0


## Points collected so far in a "search" step.
func found_count() -> int:
	var n := 0
	for i in SEARCH_MAX:
		if found & (1 << i) != 0:
			n += 1
	return n


## Point `i` of the search in play collected (true the first time; false when it was already, or
## there is no such point).
func mark_found(i: int) -> bool:
	if state != State.PLAYING or String(step().get("kind", "")) != "search" or i < 0 or i >= int(step().get("count", 0)) or i >= SEARCH_MAX:
		return false
	if found & (1 << i) != 0:
		return false
	found |= 1 << i
	return true


## The ally of the step in play kept captive (index in `allies`), or -1: until the rescue step is
## done the captive is held by its guards and cannot be hurt.
func captive() -> int:
	return captive_at(index)


## The captive ally at step `i` (a rescue step at or after it), or -1.
func captive_at(i: int) -> int:
	for j in range(maxi(i, 0), steps.size()):
		if String(steps[j].get("kind", "")) == "rescue":
			return int(steps[j].get("ally", -1))
	return -1


## The step in play is a stealth step (sentries watch; being spotted loses).
func unseen() -> bool:
	return bool(step().get("unseen", false)) and String(step().get("kind", "")) in UNSEEN_KINDS


## The seconds the step in play may take (0: no limit): its data's `limit` over the level's `time`.
func limit_seconds() -> float:
	var lim: Variant = step().get("limit", 0.0)
	if not (lim is float or lim is int) or not is_finite(float(lim)) or float(lim) <= 0.0:
		return 0.0
	return float(lim) / DifficultyLevels.mult(difficulty, "time")


## Seconds left of the step's limit (0 when it has none, or it is up).
func limit_left() -> float:
	return maxf(limit_seconds() - step_time, 0.0) if limit_seconds() > 0.0 else 0.0


## The text of a loss in the step in play: its own `lost` key, else `fallback`.
func lost_text(fallback: String) -> String:
	var own: Variant = step().get("lost", "")
	return String(own) if own is String and not (own as String).is_empty() and (own as String).length() <= 80 else fallback


## Seconds left to hold (a "hold" or "plant" step), else 0.
func hold_left() -> float:
	return maxf(seconds() - held, 0.0) if String(step().get("kind", "")) in ["hold", "plant"] else 0.0


## The end of a hold: the last attack is on.
func last_push() -> bool:
	return String(step().get("kind", "")) == "hold" and seconds() >= LAST_PUSH * 1.8 and hold_left() <= LAST_PUSH and hold_left() > 0.0


## How many come after the player in the step in play.
func chase() -> int:
	return clampi(int(step().get("chase", 0)), 0, CHASE_MAX) if String(step().get("kind", "")) == "extract" else 0


## The seconds the step in play takes (a hold, a plant): its data's, times the level's `time`.
func seconds() -> float:
	return float(step().get("seconds", 0.0)) * DifficultyLevels.mult(difficulty, "time")


## [state, step index, seconds held, seconds overrun, why lost, search points found (bits),
## difficulty id, seconds since the step began (the clients' countdown of a `limit`)]: what clients
## need to show it.
func to_array() -> Array:
	return [state, index, held, overrun, fail_key, found, difficulty, step_time]


func set_from_array(a: Array) -> void:
	if a.size() < 3:
		return
	state = int(a[0]) as State
	if int(a[1]) != index:
		_enter(int(a[1]))
	held = float(a[2])
	overrun = float(a[3]) if a.size() > 3 else 0.0
	fail_key = String(a[4]) if a.size() > 4 and a[4] is String and (a[4] as String).length() <= 80 else ""
	found = clampi(int(a[5]), 0, (1 << SEARCH_MAX) - 1) if a.size() > 5 and (a[5] is int or a[5] is float) else 0
	difficulty = DifficultyLevels.normalize(a[6]) if a.size() > 6 and a[6] is String else "normal"
	var st: Variant = a[7] if a.size() > 7 else 0.0
	step_time = clampf(float(st), 0.0, 100000.0) if (st is float or st is int) and is_finite(float(st)) else 0.0
