class_name MatchCalls
extends RefCounted
## What is called out as a match builds to its end: who took the lead, how few are left to win, the
## last minute, overtime, a battle's last squads, a circle brought forward. Worked out on each side
## from the match state the server already sends (nothing new goes over the network). Pure logic: a
## picture of the match in, the calls out.

## How many to go to win are called: for matches won by a few (up to FEW), and by many.
const FEW := 60
const TO_GO_FEW := [5, 3, 1]
const TO_GO_MANY := [25, 10]
## No call of a changed lead before this much of the score to win is on the board, nor sooner than
## LEAD_EVERY seconds after the last (a match going to and fro would talk without end).
const LEAD_FROM := 0.15
const LEAD_EVERY := 12.0
const LAST_MINUTE := 60.0
const LAST_SECONDS := 10
const SQUADS := [10, 5, 3]
## A wait cut by more than this in one go is a circle brought forward.
const FORWARD := 8.0
## The zone's move is called this many seconds ahead.
## Seconds into a chapter of the war its rule is said, and at least between two words of supplies.
const WAR_SAY := 6.0
const SUPPLY_EVERY := 15.0
const ZONE_WARN := 10.0

enum Tone { PLAIN, GOOD, BAD, BIG }

var _was := {}
var _lead_said := -INF
var _time := 0.0
## The marks already called this match.
var _said := {}
var _since := 0.0
var _fed := -1
var _supply_said := -INF


## `now`: "playing" (bool), "round", "op" (bool), "clock" (s; under 0 in overtime), "mine",
## "theirs", "limit"; in a battle "squads", "mine_up" (bool), "zone_wait" (s left to wait, -1 while
## closing) and "zone_phase". Returns the calls of this moment, the most telling last:
## {key, args, tone, sound}, and "sub" (a second line's key) for the big ones.
func look(now: Dictionary, dt: float) -> Array:
	_time += dt
	var out: Array = []
	if not bool(now.get("playing", false)):
		_was = {}
		return out
	if _was.is_empty() or int(_was.get("round", 0)) != int(now.get("round", 0)):
		# (Joined, or play just started: nothing before now to compare with. Marks already passed
		# are not called late.)
		_said = {}
		_lead_said = -INF
		_since = _time
		_fed = -1
		_supply_said = -INF
		if not bool(now.get("op", false)):
			now["led"] = signi(int(now.get("mine", 0)) - int(now.get("theirs", 0)))
		_was = now
		_pass_marks(now)
		return out
	if bool(now.get("op", false)):
		_battle(now, out)
	else:
		_teams(now, out)
	_was = now
	return out


func _pass_marks(now: Dictionary) -> void:
	if bool(now.get("op", false)):
		for n: int in SQUADS + [2]:
			if int(now.get("squads", 99)) <= n:
				_said["squads%d" % n] = true
		return
	for side in ["mine", "theirs"]:
		for n: int in marks(int(now.get("limit", 0))):
			if int(now.get("limit", 0)) - int(now.get(side, 0)) <= n:
				_said["%s%d" % [side, n]] = true
	if float(now.get("clock", INF)) <= LAST_MINUTE:
		_said["minute"] = true
	if bool(now.get("stretch", false)):
		_said["stretch"] = true


static func marks(limit: int) -> Array:
	if limit <= 5:
		return [1]
	return TO_GO_FEW if limit <= FEW else TO_GO_MANY


func _teams(now: Dictionary, out: Array) -> void:
	var limit := int(now["limit"])
	var mine := int(now["mine"])
	var theirs := int(now["theirs"])
	var was_gap := signi(int(_was["mine"]) - int(_was["theirs"]))
	var gap := signi(mine - theirs)
	# The lead: called when it passes from one side to the other (through a draw too).
	if gap != 0:
		if was_gap != gap and int(_was.get("led", 0)) == -gap and maxi(mine, theirs) >= limit * LEAD_FROM and _time - _lead_said >= LEAD_EVERY:
			_lead_said = _time
			out.append(_call("call.lead_ours", {}, Tone.GOOD, "call_good") if gap > 0 else _call("call.lead_theirs", {}, Tone.BAD, "call_bad"))
		now["led"] = gap
	else:
		now["led"] = int(_was.get("led", 0))
	# How few to go, each mark once a side; the nearest passed is the one said.
	for side: String in ["theirs", "mine"]:
		var left := limit - int(now[side])
		var hit := 0
		for n: int in marks(limit):
			if left <= n and left > 0 and not _said.has("%s%d" % [side, n]):
				_said["%s%d" % [side, n]] = true
				hit = left
		if hit > 0 and int(now[side]) > int(_was[side]):
			out.append(_call("call.near_win" if side == "mine" else "call.near_loss", {"n": hit}, Tone.GOOD if side == "mine" else Tone.BAD, "call_good" if side == "mine" else "call_bad"))
	var clock := float(now["clock"])
	var was_clock := float(_was["clock"])
	if was_clock > LAST_MINUTE and clock <= LAST_MINUTE and clock > 0.0 and not _said.has("minute"):
		_said["minute"] = true
		out.append(_call("call.last_minute", {}, Tone.BIG, "call_big", String(now.get("minute_sub", ""))))
	if clock > 0.0 and ceili(clock) <= LAST_SECONDS and ceili(clock) < ceili(was_clock):
		out.append(_call("", {}, Tone.PLAIN, "call_tick"))
	if clock <= 0.0 and was_clock > 0.0 and (mine == theirs or bool(now.get("last_run", false))):
		out.append(_call("call.last_run", {}, Tone.BIG, "call_big", "call.last_run_sub") if mine != theirs else _call("call.overtime", {}, Tone.BIG, "call_big", String(now.get("overtime_sub", ""))))
	_objectives(now, out)


## The objectives' own: a flag taken or lost, the zone about to move and moved, and the last stretch
## (TdmMatch.in_stretch), where the middle flag or the zone pays double.
func _objectives(now: Dictionary, out: Array) -> void:
	var flags: Array = now.get("flags", [])
	var was: Array = _was.get("flags", [])
	for i in mini(flags.size(), was.size()):
		if int(flags[i]) == int(was[i]) or int(flags[i]) < 0:
			continue
		var ours := int(flags[i]) == 0
		out.append(_call("call.flag_ours" if ours else "call.flag_theirs", {"l": "ABC"[i]}, Tone.GOOD if ours else Tone.BAD, "call_good" if ours else "call_bad"))
	if now.has("zone") and _was.has("zone"):
		if int(now["zone"]) != int(_was["zone"]):
			out.append(_call("call.zone_moved", {}, Tone.PLAIN, "call_good"))
		elif float(_was["zone_left"]) > ZONE_WARN and float(now["zone_left"]) <= ZONE_WARN:
			out.append(_call("call.zone_moves", {"n": int(ZONE_WARN)}, Tone.PLAIN, "call_tick"))
	if now.has("war"):
		_war(now, out)
	# The case close to a home: 0 ours, 1 theirs (-1: neither).
	if now.has("case_near") and int(now["case_near"]) >= 0 and int(now["case_near"]) != int(_was.get("case_near", -1)):
		var ours := int(now["case_near"]) == 0
		out.append(_call("call.case_near_ours" if ours else "call.case_near_theirs", {}, Tone.GOOD if ours else Tone.BAD, "call_good" if ours else "call_bad"))
	if bool(now.get("stretch", false)) and not _said.has("stretch"):
		_said["stretch"] = true
		out.append(_call("call.stretch", {}, Tone.BIG, "call_big", String(now.get("stretch_sub", ""))))


## A chapter of the war's own (WarRules): what it is about, said a few seconds in; the Legion's
## supplies cut and back; its waves.
func _war(now: Dictionary, out: Array) -> void:
	var chapter := int(now["war"])
	if chapter in [2, 3, 4, 5] and not _said.has("war") and _time - _since > WAR_SAY:
		_said["war"] = true
		out.append(_call("call.war_%d" % chapter, {}, Tone.PLAIN, "call_good"))
		return
	if chapter == 3:
		var holder := int(now["holder"])
		if holder in [0, 1] and holder != _fed and _time - _supply_said >= SUPPLY_EVERY:
			_fed = holder
			_supply_said = _time
			out.append(_call("call.war_cut", {}, Tone.GOOD, "call_good") if holder == 0 else _call("call.war_fed", {}, Tone.BAD, "call_bad"))
	if chapter == 4 and float(now["wave"]) > float(_was.get("wave", 0.0)) + 1.0:
		out.append(_call("call.war_wave", {}, Tone.BAD, "call_bad"))


func _battle(now: Dictionary, out: Array) -> void:
	var squads := int(now["squads"])
	# (The state's clock comes a few times a second: a drop past that is the server's doing.)
	var wait := float(now["zone_wait"])
	var was_wait := float(_was["zone_wait"])
	if wait >= 0.0 and was_wait >= 0.0 and int(now["zone_phase"]) == int(_was["zone_phase"]) and was_wait - wait > FORWARD:
		out.append(_call("call.zone_forward", {"t": "%d:%02d" % [ceili(wait) / 60, ceili(wait) % 60]}, Tone.BAD, "call_bad"))
	var hit := 0
	for n: int in SQUADS:
		if squads <= n and squads > 2 and not _said.has("squads%d" % n):
			_said["squads%d" % n] = true
			hit = squads
	if hit > 0:
		out.append(_call("call.squads_left", {"n": hit}, Tone.PLAIN, "call_good" if bool(now.get("mine_up", false)) else ""))
	if squads == 2 and not _said.has("squads2"):
		_said["squads2"] = true
		out.append(_call("call.last_two", {}, Tone.BIG, "call_big", "call.last_two_sub" if bool(now.get("mine_up", false)) else ""))


static func _call(key: String, args: Dictionary, tone: int, sound: String, sub := "") -> Dictionary:
	return {"key": key, "args": args, "tone": tone, "sound": sound, "sub": sub}


## Whether the end's drums play: a battle's last two squads with ours among them, overtime, or a
## team match's last minute or last tenth of the score with the sides close.
static func drums(now: Dictionary) -> bool:
	if not bool(now.get("playing", false)):
		return false
	if bool(now.get("op", false)):
		return int(now.get("squads", 99)) == 2 and bool(now.get("mine_up", false))
	var limit := int(now.get("limit", 0))
	var most := maxi(int(now.get("mine", 0)), int(now.get("theirs", 0)))
	var close := absi(int(now.get("mine", 0)) - int(now.get("theirs", 0))) <= maxi(4, roundi(limit * 0.15))
	return close and (float(now.get("clock", INF)) <= LAST_MINUTE or (most > 0 and limit - most <= maxi(1, roundi(limit * 0.1))))
