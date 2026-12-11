class_name Challenges
extends RefCounted
## Daily and weekly challenges (docs: the design doc's "daily and weekly challenges and the season
## path"): the reason to come back each day. Pure logic, run by the server only: it rolls each
## player's set, counts what happened in their matches against it and pays a finished challenge
## once, under its own transaction id. A client is sent `to_client()` and never decides anything.
##
## The challenges are data (data/challenges.json), so new ones go in without an app update:
##   {"id", "event", "count", "reward", "text", optional "filter" and "distinct"}
## `event` is what the server reports (EVENTS); `filter` narrows it (FILTERS); `distinct` counts
## only new values of one field of the event (four different cities, not four matches in one).
## `reward` is in warrior stars (the game's own coin: cosmetics only, never power).
##
## Periods. A day starts at `reset_hour_utc` (01:00 UTC is 04:00 in Riyadh); a week starts on the
## day the Unix epoch fell on, a Thursday (the first day of the Arab weekend), at the same hour. So
## the period is plain arithmetic on the server's Unix time, the same on every server, and a set
## rolled again for the same player and period is the same set (a restarted server agrees).

const DATA := "res://data/challenges.json"
const KINDS := ["daily", "weekly"]
## What the server can report, and the fields each may carry.
const EVENTS := ["kill", "headshot", "revive", "match_played", "match_won", "story_won",
	"flag_captured", "hardpoint_held", "last_squad", "caravan_saved", "falcon_spot", "bounty_claimed",
	"bounty_survived"]
## `squad`: true counts only what happened with at least one other real player on the player's
## team (squads drop in together, as in the combat operation); the server sets it from the team.
const FILTERS := ["mode", "weapon", "min_distance", "difficulty", "haboob", "map", "time", "squad"]
## The most a period can hold, and the most stars one challenge can pay.
const MAX_ACTIVE := 8
const MAX_REWARD := 1000
const MAX_COUNT := 500
## Free changes of one daily challenge per day.
const FREE_REROLLS := 1
## Paid transaction ids kept (the newest last): two weeks of every challenge and then some.
const MAX_TXNS := 128

static var _catalog: Dictionary = {}


## The catalog: {"reset_hour_utc", "daily_count", "weekly_count", "daily": [defs], "weekly": [defs]}.
static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var f := FileAccess.open(DATA, FileAccess.READ)
		_catalog = parse(JSON.parse_string(f.get_as_text()) if f else null)
	return _catalog


## A catalog from the JSON's parsed data. A broken entry is dropped (problems() names it); an empty
## or broken file gives no challenges at all, never an error.
static func parse(d: Variant) -> Dictionary:
	var out := {"reset_hour_utc": 1, "daily_count": 3, "weekly_count": 5, "daily": [], "weekly": []}
	if not d is Dictionary:
		return out
	var dd := d as Dictionary
	out["reset_hour_utc"] = clampi(_int(dd.get("reset_hour_utc", 1), 1), 0, 23)
	out["daily_count"] = clampi(_int(dd.get("daily_count", 3), 3), 0, MAX_ACTIVE)
	out["weekly_count"] = clampi(_int(dd.get("weekly_count", 5), 5), 0, MAX_ACTIVE)
	var seen := {}
	for kind: String in KINDS:
		var list: Variant = dd.get(kind, [])
		if not list is Array:
			continue
		for e: Variant in list:
			var def := _def(e)
			if def.is_empty() or seen.has(def["id"]):
				continue
			seen[def["id"]] = true
			(out[kind] as Array).append(def)
	return out


static func _int(v: Variant, fallback: int) -> int:
	return int(v) if (v is int or v is float) and is_finite(float(v)) else fallback


## One challenge, checked and cleaned ({} when it cannot be used).
static func _def(e: Variant) -> Dictionary:
	if not e is Dictionary:
		return {}
	var d := e as Dictionary
	var id := String(d.get("id", ""))
	var event := String(d.get("event", ""))
	var text := String(d.get("text", ""))
	var count := _int(d.get("count", 0), 0)
	var reward := _int(d.get("reward", 0), 0)
	if id.is_empty() or id.length() > 40 or not event in EVENTS or text.is_empty():
		return {}
	if count < 1 or count > MAX_COUNT or reward < 1 or reward > MAX_REWARD:
		return {}
	var filter := {}
	var f: Variant = d.get("filter", {})
	if f is Dictionary:
		for k: Variant in (f as Dictionary):
			if not String(k) in FILTERS:
				return {}
			filter[String(k)] = (f as Dictionary)[k]
	var out := {"id": id, "event": event, "count": count, "reward": reward, "text": text, "filter": filter}
	if d.has("distinct"):
		out["distinct"] = String(d["distinct"])
	return out


## Problems with a catalog's source data (an empty list when it is sound): every entry used, enough
## of each kind to fill a period, and every reward in reach.
static func problems(d: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if not d is Dictionary:
		out.append("not a dictionary")
		return out
	var c := parse(d)
	for kind: String in KINDS:
		var raw: Variant = (d as Dictionary).get(kind, [])
		var n := (raw as Array).size() if raw is Array else 0
		if (c[kind] as Array).size() != n:
			out.append("%s: %d of %d entries are unusable or repeated" % [kind, n - (c[kind] as Array).size(), n])
		if (c[kind] as Array).size() < int(c["%s_count" % kind]) + FREE_REROLLS:
			out.append("%s: too few to fill a period and change one" % kind)
	return out


# --- Periods -------------------------------------------------------------------------------------

## The day number of Unix time `unix` (a day starts at the reset hour, UTC).
static func day_of(unix: int, reset_hour_utc: int) -> int:
	return floori(float(unix - reset_hour_utc * 3600) / 86400.0)


## The week number: weeks start on Thursday (1970-01-01 was a Thursday), at the reset hour.
static func week_of(unix: int, reset_hour_utc: int) -> int:
	return floori(float(day_of(unix, reset_hour_utc)) / 7.0)


## Seconds left in the period (for the lobby's countdown).
static func seconds_left(kind: String, unix: int, reset_hour_utc: int) -> int:
	var day_start := day_of(unix, reset_hour_utc) * 86400 + reset_hour_utc * 3600
	if kind == "daily":
		return day_start + 86400 - unix
	var week_start := week_of(unix, reset_hour_utc) * 7 * 86400 + reset_hour_utc * 3600
	return week_start + 7 * 86400 - unix


# --- Rolling a set -------------------------------------------------------------------------------

## `n` challenge ids for one player and one period, from `pool` (defs), leaving out `except`: the
## pool ordered by a hash of the player, the period and each id, so the same inputs give the same
## set on any server and different players get different sets.
static func pick(pool: Array, n: int, player: String, kind: String, period: int, except: Array = []) -> Array:
	var keyed: Array = []
	for def: Dictionary in pool:
		if def["id"] in except:
			continue
		# (A SHA-256 of the key, not String.hash(): that one moves by 1 for a last letter one apart,
		# so every player and day sorted the pool the same way.)
		keyed.append([("%s|%s|%d|%s" % [player, kind, period, def["id"]]).sha256_text().substr(0, 15).hex_to_int(), def["id"]])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	var out: Array = []
	for i in mini(n, keyed.size()):
		out.append(keyed[i][1])
	return out


## A new, empty state for a player (nothing rolled yet).
static func new_state() -> Dictionary:
	return {"day": -1, "week": -1, "daily": [], "weekly": [], "rerolls": 0, "stars": 0, "txns": []}


## Brings `state` to the period of `unix`: a new day rolls a new daily set (and gives the free
## change back), a new week a new weekly set. Progress on a set that is still current is kept.
## Returns true when anything was rolled.
static func refresh(state: Dictionary, player: String, unix: int, cat: Dictionary = {}) -> bool:
	var c := cat if not cat.is_empty() else catalog()
	var hour: int = c["reset_hour_utc"]
	var rolled := false
	var day := day_of(unix, hour)
	if int(state.get("day", -1)) != day:
		state["day"] = day
		state["daily"] = _items(pick(c["daily"], c["daily_count"], player, "daily", day))
		state["rerolls"] = 0
		rolled = true
	var week := week_of(unix, hour)
	if int(state.get("week", -1)) != week:
		state["week"] = week
		state["weekly"] = _items(pick(c["weekly"], c["weekly_count"], player, "weekly", week))
		rolled = true
	return rolled


static func _items(ids: Array) -> Array:
	var out: Array = []
	for id: Variant in ids:
		out.append({"id": String(id), "progress": 0, "seen": [], "paid": false})
	return out


## A challenge's words in the player's language, its count put in ("Get 5 kills with a pistol").
static func words(text_key: String, count: int) -> String:
	var t := String(TranslationServer.translate(text_key))
	return t % count if t.contains("%d") else t


## A challenge's definition by id ({} for none), from the catalog.
static func def_of(id: String) -> Dictionary:
	return _def_by_id(id, catalog())


static func _def_by_id(id: String, cat: Dictionary) -> Dictionary:
	for kind: String in KINDS:
		for def: Dictionary in cat[kind]:
			if def["id"] == id:
				return def
	return {}


## Changes the daily challenge at `index` for another one (FREE_REROLLS a day). One already
## finished or with progress on it is not changed. The new one is drawn as a set is, from those
## not in today's set, so it is the same on any server. True when it changed.
static func reroll(state: Dictionary, index: int, player: String, cat: Dictionary = {}) -> bool:
	var c := cat if not cat.is_empty() else catalog()
	var items: Array = state.get("daily", [])
	if index < 0 or index >= items.size() or int(state.get("rerolls", 0)) >= FREE_REROLLS:
		return false
	var item: Dictionary = items[index]
	if bool(item["paid"]) or int(item["progress"]) > 0:
		return false
	var now: Array = []
	for it: Dictionary in items:
		now.append(it["id"])
	var day := int(state["day"])
	var fresh := pick(c["daily"], 1, player, "daily_reroll", day, now)
	if fresh.is_empty():
		return false
	items[index] = _items(fresh)[0]
	state["rerolls"] = int(state.get("rerolls", 0)) + 1
	return true


# --- Counting ------------------------------------------------------------------------------------

## Whether `event` (what the server saw: {"kind", and fields such as "weapon", "mode",
## "distance", "difficulty", "haboob", "map", "time", "squad"}) counts for `def`.
static func matches(def: Dictionary, event: Dictionary) -> bool:
	if String(event.get("kind", "")) != def["event"]:
		return false
	var f: Dictionary = def["filter"]
	for k: String in f:
		var want: Variant = f[k]
		match k:
			"min_distance":
				if float(event.get("distance", 0.0)) < float(want):
					return false
			"haboob", "squad":
				if bool(event.get(k, false)) != bool(want):
					return false
			_:
				# mode, weapon, difficulty, map, time: one value or a list of allowed values.
				var have := String(event.get(k, ""))
				if want is Array:
					if not have in (want as Array):
						return false
				elif have != String(want):
					return false
	return true


## An event as a player's machine takes it from the server: only a known kind and the known fields,
## each of its own type and size ({} when it is not an event at all).
static func clean_event(ev: Variant) -> Dictionary:
	if not ev is Dictionary:
		return {}
	var d := ev as Dictionary
	var kind: Variant = d.get("kind", "")
	if not kind is String or not kind in EVENTS:
		return {}
	var out := {"kind": kind}
	for k: String in ["mode", "weapon", "difficulty", "map", "time"]:
		var v: Variant = d.get(k, "")
		if v is String and (v as String).length() <= 40:
			out[k] = v
	var dist: Variant = d.get("distance", 0.0)
	if (dist is float or dist is int) and is_finite(float(dist)):
		out["distance"] = clampf(float(dist), 0.0, 5000.0)
	for k: String in ["haboob", "squad"]:
		var flag: Variant = d.get(k, false)
		out[k] = flag is bool and bool(flag)
	return out


## Counts one event against the player's current challenges: [ids newly finished]. Finished ones
## are paid at once (pay()), so a finished challenge is never left unpaid by a crash in between.
static func record(state: Dictionary, player: String, event: Dictionary, cat: Dictionary = {}) -> Array:
	var c := cat if not cat.is_empty() else catalog()
	var done: Array = []
	for kind: String in KINDS:
		for item: Dictionary in state.get(kind, []):
			if bool(item["paid"]):
				continue
			var def := _def_by_id(item["id"], c)
			if def.is_empty() or not matches(def, event):
				continue
			if def.has("distinct"):
				var v := String(event.get(def["distinct"], ""))
				if v.is_empty() or v in (item["seen"] as Array):
					continue
				(item["seen"] as Array).append(v)
			item["progress"] = mini(int(item["progress"]) + 1, int(def["count"]))
			if int(item["progress"]) >= int(def["count"]) and pay(state, player, kind, item, def):
				done.append(item["id"])
	return done


## The transaction id of one challenge's reward: the player, the kind, the period and the challenge.
static func txn(player: String, kind: String, period: int, id: String) -> String:
	return "ch:%s:%s:%d:%s" % [player, kind, period, id]


## Pays a finished challenge once: false when its transaction was already taken.
static func pay(state: Dictionary, player: String, kind: String, item: Dictionary, def: Dictionary) -> bool:
	var period := int(state["day"] if kind == "daily" else state["week"])
	var t := txn(player, kind, period, item["id"])
	var txns: Array = state.get("txns", [])
	if txns.has(t):
		item["paid"] = true
		return false
	txns.append(t)
	while txns.size() > MAX_TXNS:
		txns.pop_front()
	state["txns"] = txns
	state["stars"] = int(state.get("stars", 0)) + int(def["reward"])
	item["paid"] = true
	return true


# --- Saving and sending --------------------------------------------------------------------------

## A state from saved data: anything malformed is dropped rather than trusted (the save is the
## server's, but a hand-edited file must not mint stars).
static func from_dict(d: Variant) -> Dictionary:
	var s := new_state()
	if not d is Dictionary:
		return s
	var dd := d as Dictionary
	s["day"] = _int(dd.get("day", -1), -1)
	s["week"] = _int(dd.get("week", -1), -1)
	s["rerolls"] = clampi(_int(dd.get("rerolls", 0), 0), 0, FREE_REROLLS)
	s["stars"] = maxi(_int(dd.get("stars", 0), 0), 0)
	for kind: String in KINDS:
		var list: Variant = dd.get(kind, [])
		if not list is Array:
			continue
		for it: Variant in list:
			if not it is Dictionary or String((it as Dictionary).get("id", "")).is_empty():
				continue
			var seen: Array = []
			var sv: Variant = (it as Dictionary).get("seen", [])
			if sv is Array:
				for v: Variant in sv:
					seen.append(String(v))
			(s[kind] as Array).append({"id": String(it["id"]),
				"progress": maxi(_int((it as Dictionary).get("progress", 0), 0), 0),
				"seen": seen.slice(0, MAX_COUNT), "paid": bool((it as Dictionary).get("paid", false))})
	var tx: Variant = dd.get("txns", [])
	if tx is Array:
		for t: Variant in tx:
			if t is String and (t as String).length() <= 120 and not (s["txns"] as Array).has(t):
				(s["txns"] as Array).append(t)
		s["txns"] = (s["txns"] as Array).slice(-MAX_TXNS)
	return s


static func to_dict(state: Dictionary) -> Dictionary:
	return state.duplicate(true)


## What a client is shown: each challenge's text key, progress, target, reward and whether it is
## done, the stars, the free changes left and the seconds to each reset.
static func to_client(state: Dictionary, unix: int, cat: Dictionary = {}) -> Dictionary:
	var c := cat if not cat.is_empty() else catalog()
	var out := {"stars": int(state.get("stars", 0)),
		"rerolls_left": maxi(FREE_REROLLS - int(state.get("rerolls", 0)), 0),
		"daily_left": seconds_left("daily", unix, c["reset_hour_utc"]),
		"weekly_left": seconds_left("weekly", unix, c["reset_hour_utc"])}
	for kind: String in KINDS:
		var rows: Array = []
		for item: Dictionary in state.get(kind, []):
			var def := _def_by_id(item["id"], c)
			if def.is_empty():
				continue
			rows.append({"id": item["id"], "text": def["text"], "progress": item["progress"],
				"count": def["count"], "reward": def["reward"], "done": item["paid"]})
		out[kind] = rows
	return out
