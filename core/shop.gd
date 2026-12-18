class_name Shop
extends RefCounted
## The store and the season pass (the owner, Dec 17: "فين المتاجر اما انا هربح ازاي"): cosmetics
## only, never power. Pure logic over plain dictionaries, kept on the player's own device beside the
## challenges (GameState) until there is an account server.
##
## Two coins:
## - warrior stars, earned in play: the challenges pay them (Challenges) and every match adds a few
##   (match_reward). They are the challenges state's own "stars", so one number is shown and spent.
## - elite ("نخبة"; kept as "gold" in the save and the data, so nothing saved changes): the coin
##   everything in the store is sold for (the owner, Dec 18: "اي حاجه بتتباع عن طريق عمله تيكت").
##   Bought through Billing, which is not connected (no real payment anywhere yet), or traded for
##   stars at the catalog's rates (exchange); the paid track of the season pass gives a little back.
##
## What is sold is data (data/shop.json): items that unlock outfit pieces ("slot:choice") or whole
## sets ("set:name", every piece of Outfits.SETS[name]), and the season's two tracks of rewards.
## A choice that any item or reward grants is locked until owned; every other choice stays free, so
## nothing a player had before the store is taken away.

const DATA := "res://data/shop.json"
const TRACKS := ["free", "paid"]
## The store's sides (the owner, Dec 18): civilian clothes, military clothes, the weapon's paint,
## the parachute.
const SIDES := ["civilian", "military", "weapons", "chutes"]
const MAX_PRICE := 100000
## Transaction ids kept (newest last): a match's or a purchase's, so a repeat never pays twice.
const MAX_TXNS := 128

static var _catalog: Dictionary = {}


## The catalog: {"items": [..], "by_id": {id: item}, "gold_packs": [..], "exchanges": [..], "season": {..},
## "match": {..}, "locked": {"slot:choice": true}}.
static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var f := FileAccess.open(DATA, FileAccess.READ)
		_catalog = parse(JSON.parse_string(f.get_as_text()) if f else null)
	return _catalog


static func _int(v: Variant, fallback: int) -> int:
	return int(v) if (v is int or v is float) and is_finite(float(v)) else fallback


## Whether `g` names something Outfits has: "slot:choice" or "set:name".
static func grant_ok(g: String) -> bool:
	var i := g.find(":")
	if i <= 0:
		return false
	var kind := g.substr(0, i)
	var what := g.substr(i + 1)
	if kind == "set":
		return Outfits.SETS.has(what) and not what in Outfits.FREE_SETS
	return Outfits.valid(kind, what) and what != "default"


## The pieces a grant unlocks ("slot:choice" each; a set's own name with them as "set:name").
static func pieces(g: String) -> Array:
	if not g.begins_with("set:"):
		return [g]
	var name := g.substr(4)
	var out := [g]
	var o: Dictionary = Outfits.SETS.get(name, {})
	for slot: String in o:
		out.append("%s:%s" % [slot, o[slot]])
	return out


## A catalog from the JSON's parsed data. Broken entries are dropped; a broken file sells nothing.
static func parse(d: Variant) -> Dictionary:
	var out := {"items": [], "by_id": {}, "gold_packs": [], "exchanges": [], "season": {}, "match": {}, "locked": {}}
	if not d is Dictionary:
		return out
	var dd := d as Dictionary
	var items: Variant = dd.get("items", [])
	for e: Variant in (items as Array if items is Array else []):
		if not e is Dictionary:
			continue
		var id := String((e as Dictionary).get("id", ""))
		var g := String((e as Dictionary).get("grant", ""))
		var stars := _int((e as Dictionary).get("stars", 0), 0)
		var gold := _int((e as Dictionary).get("gold", 0), 0)
		if id.is_empty() or (out["by_id"] as Dictionary).has(id) or not grant_ok(g):
			continue
		# One price, in one coin.
		if (stars > 0) == (gold > 0) or stars > MAX_PRICE or gold > MAX_PRICE or stars < 0 or gold < 0:
			continue
		var tab := String((e as Dictionary).get("tab", ""))
		if not tab in SIDES:
			tab = "weapons" if g.begins_with("gun:") else ("chutes" if g.begins_with("chute:") else "military")
		var item := {"id": id, "grant": g, "stars": stars, "gold": gold, "tab": tab}
		(out["items"] as Array).append(item)
		out["by_id"][id] = item
	var packs: Variant = dd.get("gold_packs", [])
	for e: Variant in (packs as Array if packs is Array else []):
		if e is Dictionary and String((e as Dictionary).get("sku", "")) != "" and _int((e as Dictionary).get("gold", 0), 0) > 0:
			(out["gold_packs"] as Array).append({"sku": String(e["sku"]), "gold": _int(e["gold"], 0)})
	# Stars traded for elite: {"stars", "gold"}, both above zero, never more elite than stars.
	var ex: Variant = dd.get("exchanges", [])
	for e: Variant in (ex as Array if ex is Array else []):
		if e is Dictionary:
			var st := _int((e as Dictionary).get("stars", 0), 0)
			var gd := _int((e as Dictionary).get("gold", 0), 0)
			if st > 0 and gd > 0 and gd <= st and st <= MAX_PRICE:
				(out["exchanges"] as Array).append({"stars": st, "gold": gd})
	var s: Variant = dd.get("season", {})
	if s is Dictionary:
		var sd := s as Dictionary
		var season := {"id": String(sd.get("id", "")), "name": String(sd.get("name", "")),
			"tiers": clampi(_int(sd.get("tiers", 0), 0), 0, 200),
			"xp_per_tier": clampi(_int(sd.get("xp_per_tier", 0), 0), 0, 100000),
			"premium_gold": clampi(_int(sd.get("premium_gold", 0), 0), 0, MAX_PRICE), "free": {}, "paid": {}}
		if season["id"] != "" and int(season["tiers"]) > 0 and int(season["xp_per_tier"]) > 0:
			for track: String in TRACKS:
				var list: Variant = sd.get(track, [])
				for r: Variant in (list as Array if list is Array else []):
					var rw := _reward(r, int(season["tiers"]))
					if not rw.is_empty() and not (season[track] as Dictionary).has(rw["tier"]):
						season[track][rw["tier"]] = rw
			out["season"] = season
	var m: Variant = dd.get("match", {})
	var md: Dictionary = m if m is Dictionary else {}
	out["match"] = {"stars_per_xp": clampf(float(md.get("stars_per_xp", 0.1)) if (md.get("stars_per_xp", 0.1) is float or md.get("stars_per_xp", 0.1) is int) else 0.1, 0.0, 1.0),
		"min_stars": clampi(_int(md.get("min_stars", 2), 2), 0, 100),
		"max_stars": clampi(_int(md.get("max_stars", 40), 40), 0, 500),
		"pass_xp_per_xp": clampf(float(md.get("pass_xp_per_xp", 1.0)) if (md.get("pass_xp_per_xp", 1.0) is float or md.get("pass_xp_per_xp", 1.0) is int) else 1.0, 0.0, 10.0)}
	# Every store colour is locked in every slot until owned (a piece no item or reward sells
	# alone comes with a set), and so is every set that is not free.
	for slot: String in Outfits.SLOTS:
		for choice: String in Outfits.choices(slot):
			if choice in Outfits.STORE_CHOICES:
				out["locked"]["%s:%s" % [slot, choice]] = true
	for name: String in Outfits.SETS:
		if not name in Outfits.FREE_SETS:
			out["locked"]["set:" + name] = true
	return out


## One reward of a track: {"tier", and one of "stars", "gold", "grant"}; {} when it cannot be used.
static func _reward(r: Variant, tiers: int) -> Dictionary:
	if not r is Dictionary:
		return {}
	var d := r as Dictionary
	var tier := _int(d.get("tier", 0), 0)
	if tier < 1 or tier > tiers:
		return {}
	if d.has("grant"):
		return {"tier": tier, "grant": String(d["grant"])} if grant_ok(String(d["grant"])) else {}
	for coin: String in ["stars", "gold"]:
		if d.has(coin):
			var n := _int(d[coin], 0)
			return {"tier": tier, coin: n} if n > 0 and n <= MAX_PRICE else {}
	return {}


# --- State ---------------------------------------------------------------------------------------

static func new_state() -> Dictionary:
	return {"gold": 0, "owned": [], "pass": {"season": "", "xp": 0, "premium": false, "free": [], "paid": []}, "txns": []}


## A state from saved data, every field checked (a hand-edited file must not unlock or mint).
static func from_dict(d: Variant, cat: Dictionary = {}) -> Dictionary:
	if cat.is_empty():
		cat = catalog()
	var s := new_state()
	if not d is Dictionary:
		return s
	var dd := d as Dictionary
	s["gold"] = maxi(_int(dd.get("gold", 0), 0), 0)
	var owned: Variant = dd.get("owned", [])
	for g: Variant in (owned as Array if owned is Array else []):
		if g is String and (cat["locked"] as Dictionary).has(g) and not g in s["owned"]:
			(s["owned"] as Array).append(g)
	var p: Variant = dd.get("pass", {})
	if p is Dictionary:
		var pd := p as Dictionary
		s["pass"]["season"] = String(pd.get("season", ""))
		s["pass"]["xp"] = maxi(_int(pd.get("xp", 0), 0), 0)
		s["pass"]["premium"] = pd.get("premium", false) == true
		for track: String in TRACKS:
			var list: Variant = pd.get(track, [])
			for t: Variant in (list as Array if list is Array else []):
				var n := _int(t, 0)
				if n > 0 and not n in s["pass"][track]:
					(s["pass"][track] as Array).append(n)
	var txns: Variant = dd.get("txns", [])
	for t: Variant in (txns as Array if txns is Array else []):
		if t is String:
			(s["txns"] as Array).append(t)
	_season_start(s, cat)
	return s


static func to_dict(s: Dictionary) -> Dictionary:
	return s.duplicate(true)


## A new season starts the pass over (its xp and claims); what was owned stays.
static func _season_start(s: Dictionary, cat: Dictionary) -> void:
	var id := String((cat["season"] as Dictionary).get("id", ""))
	if String(s["pass"]["season"]) != id:
		s["pass"] = {"season": id, "xp": 0, "premium": false, "free": [], "paid": []}


static func _txn_seen(s: Dictionary, txn: String) -> bool:
	if txn == "" or (s["txns"] as Array).has(txn):
		return true
	(s["txns"] as Array).append(txn)
	while (s["txns"] as Array).size() > MAX_TXNS:
		(s["txns"] as Array).pop_front()
	return false


# --- Owning --------------------------------------------------------------------------------------

## Whether `slot`'s `choice` may be worn: free, or owned (on its own or with a set).
static func can_wear(s: Dictionary, slot: String, choice: String, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	var key := "%s:%s" % [slot, choice]
	return not (cat["locked"] as Dictionary).has(key) or key in s["owned"]


## Whether the whole set `name` may be picked.
static func can_wear_set(s: Dictionary, name: String, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	var key := "set:" + name
	return not (cat["locked"] as Dictionary).has(key) or key in s["owned"]


## `o` with every piece not owned back to "as issued".
static func wearable(s: Dictionary, o: Dictionary, cat: Dictionary = {}) -> Dictionary:
	var out := Outfits.clean(o)
	for slot: String in Outfits.SLOTS:
		if not can_wear(s, slot, String(out[slot]), cat):
			out[slot] = "default"
	return out


## The item (or "pass:<track>:<tier>") that sells `slot:choice` or `set:name`; "" when none.
static func seller(key: String, cat: Dictionary = {}) -> String:
	if cat.is_empty():
		cat = catalog()
	for item: Dictionary in cat["items"]:
		if key in pieces(String(item["grant"])):
			return String(item["id"])
	var season: Dictionary = cat["season"]
	for track: String in TRACKS:
		for rw: Dictionary in (season.get(track, {}) as Dictionary).values():
			if rw.has("grant") and key in pieces(String(rw["grant"])):
				return "pass:%s:%d" % [track, int(rw["tier"])]
	return ""


static func _unlock(s: Dictionary, g: String) -> void:
	for p: String in pieces(g):
		if not p in s["owned"]:
			(s["owned"] as Array).append(p)


static func owns_item(s: Dictionary, item: Dictionary) -> bool:
	for p: String in pieces(String(item["grant"])):
		if not p in s["owned"]:
			return false
	return true


## Why item `id` cannot be bought now ("" when it can): shop.owned, shop.no_stars, shop.no_gold,
## shop.unknown. `stars` is what the player holds.
static func why_not(s: Dictionary, stars: int, id: String, cat: Dictionary = {}) -> String:
	if cat.is_empty():
		cat = catalog()
	var item: Dictionary = (cat["by_id"] as Dictionary).get(id, {})
	if item.is_empty():
		return "shop.unknown"
	if owns_item(s, item):
		return "shop.owned"
	if int(item["stars"]) > stars:
		return "shop.no_stars"
	if int(item["gold"]) > int(s["gold"]):
		return "shop.no_gold"
	return ""


## Buys item `id`: its price out of `wallet["stars"]` (the challenges state) or the gold, the
## pieces unlocked. False, and nothing changed, when it cannot be bought.
static func buy(s: Dictionary, wallet: Dictionary, id: String, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	if why_not(s, int(wallet.get("stars", 0)), id, cat) != "":
		return false
	var item: Dictionary = cat["by_id"][id]
	wallet["stars"] = int(wallet.get("stars", 0)) - int(item["stars"])
	s["gold"] = int(s["gold"]) - int(item["gold"])
	_unlock(s, String(item["grant"]))
	return true


## Trades stars for elite at the catalog's rate `k` (an index in "exchanges"): the stars out of
## `wallet["stars"]`, the elite in. False, and nothing changed, when the stars are short.
static func exchange(s: Dictionary, wallet: Dictionary, k: int, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	var list: Array = cat["exchanges"]
	if k < 0 or k >= list.size() or int(wallet.get("stars", 0)) < int(list[k]["stars"]):
		return false
	wallet["stars"] = int(wallet.get("stars", 0)) - int(list[k]["stars"])
	s["gold"] = mini(int(s["gold"]) + int(list[k]["gold"]), MAX_PRICE * 100)
	return true


# --- The season pass -----------------------------------------------------------------------------

## The tier reached (0 before the first).
static func tier(s: Dictionary, cat: Dictionary = {}) -> int:
	if cat.is_empty():
		cat = catalog()
	var season: Dictionary = cat["season"]
	if season.is_empty():
		return 0
	return mini(int(s["pass"]["xp"]) / int(season["xp_per_tier"]), int(season["tiers"]))


## Opens the paid track with gold. False when it is open already or the gold is short.
static func unlock_premium(s: Dictionary, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	var season: Dictionary = cat["season"]
	if season.is_empty() or s["pass"]["premium"] or int(s["gold"]) < int(season["premium_gold"]):
		return false
	s["gold"] = int(s["gold"]) - int(season["premium_gold"])
	s["pass"]["premium"] = true
	return true


## Why tier `t`'s reward on `track` cannot be taken ("" when it can).
static func why_not_claim(s: Dictionary, track: String, t: int, cat: Dictionary = {}) -> String:
	if cat.is_empty():
		cat = catalog()
	var season: Dictionary = cat["season"]
	if season.is_empty() or not track in TRACKS or not (season[track] as Dictionary).has(t):
		return "shop.unknown"
	if t in s["pass"][track]:
		return "shop.claimed"
	if t > tier(s, cat):
		return "shop.not_yet"
	if track == "paid" and not s["pass"]["premium"]:
		return "shop.need_premium"
	return ""


## Takes tier `t`'s reward on `track`: stars into the wallet, gold, or pieces.
static func claim(s: Dictionary, wallet: Dictionary, track: String, t: int, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	if why_not_claim(s, track, t, cat) != "":
		return false
	var rw: Dictionary = cat["season"][track][t]
	if rw.has("stars"):
		wallet["stars"] = int(wallet.get("stars", 0)) + int(rw["stars"])
	if rw.has("gold"):
		s["gold"] = int(s["gold"]) + int(rw["gold"])
	if rw.has("grant"):
		_unlock(s, String(rw["grant"]))
	(s["pass"][track] as Array).append(t)
	return true


## Every reward ready to take now: [[track, tier], ..].
static func claimable(s: Dictionary, cat: Dictionary = {}) -> Array:
	if cat.is_empty():
		cat = catalog()
	var out := []
	var season: Dictionary = cat["season"]
	for track: String in TRACKS:
		for t: int in (season.get(track, {}) as Dictionary):
			if why_not_claim(s, track, t, cat) == "":
				out.append([track, t])
	return out


# --- Matches -------------------------------------------------------------------------------------

## What a match pays for `xp` experience: {"stars", "pass_xp"}.
static func match_reward(xp: int, cat: Dictionary = {}) -> Dictionary:
	if cat.is_empty():
		cat = catalog()
	var m: Dictionary = cat["match"]
	if m.is_empty():
		return {"stars": 0, "pass_xp": 0}
	var stars := clampi(roundi(maxf(xp, 0) * float(m["stars_per_xp"])), int(m["min_stars"]), int(m["max_stars"]))
	return {"stars": stars, "pass_xp": roundi(maxf(xp, 0) * float(m["pass_xp_per_xp"]))}


## A match's pay, once per transaction id: the stars into the wallet, the pass's experience.
## Returns what was paid ({} when the id was seen before), with "tiers" the tiers gained.
static func take_match(s: Dictionary, wallet: Dictionary, txn: String, xp: int, cat: Dictionary = {}) -> Dictionary:
	if cat.is_empty():
		cat = catalog()
	if _txn_seen(s, "match:" + txn):
		return {}
	return add_xp(s, wallet, xp, cat)


static func add_xp(s: Dictionary, wallet: Dictionary, xp: int, cat: Dictionary) -> Dictionary:
	var r := match_reward(xp, cat)
	var before := tier(s, cat)
	wallet["stars"] = int(wallet.get("stars", 0)) + int(r["stars"])
	s["pass"]["xp"] = int(s["pass"]["xp"]) + int(r["pass_xp"])
	r["tiers"] = tier(s, cat) - before
	return r


## Experience for the pass alone (a finished challenge adds its stars' worth).
static func add_pass_xp(s: Dictionary, n: int, cat: Dictionary = {}) -> int:
	if cat.is_empty():
		cat = catalog()
	var before := tier(s, cat)
	s["pass"]["xp"] = int(s["pass"]["xp"]) + maxi(n, 0)
	return tier(s, cat) - before


# --- Gold ----------------------------------------------------------------------------------------

## Gold bought (Billing's purchase, once per its order id). False for an unknown pack or a repeat.
static func add_gold(s: Dictionary, sku: String, order_id: String, cat: Dictionary = {}) -> bool:
	if cat.is_empty():
		cat = catalog()
	for pack: Dictionary in cat["gold_packs"]:
		if String(pack["sku"]) == sku:
			if order_id == "" or _txn_seen(s, "gold:" + order_id):
				return false
			s["gold"] = int(s["gold"]) + int(pack["gold"])
			return true
	return false
