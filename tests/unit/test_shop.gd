extends TestCase
## The store and the season pass (Shop): the data file is sound and every name translated; every
## free choice and free set stays free; store pieces are locked until owned and a hand-edited save
## cannot unlock them; buying takes the price once, in its own coin; the pass's tiers, tracks and
## claims; a match pays once per transaction id; gold comes only through a purchase's order id,
## and the billing stub buys nothing.


func _strings() -> Dictionary:
	var table := {}
	var sf := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	while not sf.eof_reached():
		var row := sf.get_csv_line()
		if row.size() >= 3:
			table[row[0]] = row
	return table


func test_data_file_is_sound() -> void:
	var f := FileAccess.open(Shop.DATA, FileAccess.READ)
	check(f != null, "data/shop.json opens")
	if f == null:
		return
	var raw: Dictionary = JSON.parse_string(f.get_as_text())
	var c := Shop.parse(raw)
	check_eq((c["items"] as Array).size(), (raw["items"] as Array).size(), "every store item is usable")
	var season: Dictionary = c["season"]
	check(not season.is_empty(), "a season")
	check_eq((season["free"] as Dictionary).size(), (raw["season"]["free"] as Array).size(), "every free reward usable")
	check_eq((season["paid"] as Dictionary).size(), (raw["season"]["paid"] as Array).size(), "every paid reward usable")
	# The paid track gives back less gold than it costs (no loop that mints gold).
	var back := 0
	for rw: Dictionary in (season["paid"] as Dictionary).values():
		back += int(rw.get("gold", 0))
	check(back < int(season["premium_gold"]), "the gold track pays back less than it costs")
	var table := _strings()
	for k: String in ["lobby.shop", "shop.title", "shop.buy", "shop.no_stars", "shop.no_gold", "shop.claimed",
			"shop.not_yet", "shop.need_premium", "shop.unknown", "shop.owned", String(season["name"]), "billing.unavailable",
			"shop.match_stars", "shop.tier_up", "shop.locked_pass", "shop.try"]:
		check(table.has(k) and String(table[k][2]) != "", "translated: " + k)
	for choice: String in Outfits.STORE_CHOICES:
		check(table.has(Outfits.label_key(choice)), "named: " + choice)
	for name: String in Outfits.SETS:
		check(table.has("wardrobe.set_" + name), "named: set " + name)


func test_free_stays_free() -> void:
	var c := Shop.catalog()
	var s := Shop.new_state()
	for slot: String in Outfits.SLOTS:
		for choice: String in Outfits.choices(slot):
			if not choice in Outfits.STORE_CHOICES:
				check(Shop.can_wear(s, slot, choice, c), "free: %s %s" % [slot, choice])
	for name: String in Outfits.FREE_SETS:
		check(Shop.can_wear_set(s, name, c), "free set: " + name)
		var o := Outfits.of_set(name)
		check_eq(Shop.wearable(s, o, c), o, "a free set is worn whole: " + name)
	# Old saves' choices keep their numbers on the wire (the store's come after).
	for slot: String in Outfits.SLOTS:
		var seen_store := false
		for choice: String in Outfits.choices(slot):
			if choice in Outfits.STORE_CHOICES:
				seen_store = true
			else:
				check(not seen_store, "%s: free %s before every store choice" % [slot, choice])


func test_store_pieces_locked_until_owned() -> void:
	var c := Shop.catalog()
	var s := Shop.new_state()
	check(not Shop.can_wear(s, "top", "falcon", c), "the falcon top is locked")
	check(not Shop.can_wear(s, "pants", "falcon", c), "in every slot")
	check(not Shop.can_wear_set(s, "falcon", c), "the falcon outfit is locked")
	var worn := Shop.wearable(s, Outfits.of_set("falcon"), c)
	check_eq(String(worn["top"]), "default", "not owned: worn as issued")
	check_eq(String(worn["pants"]), "charcoal", "its free pieces stay")
	# A hand-edited save cannot unlock what is not a store piece, nor mint gold.
	var forged := Shop.from_dict({"gold": -50, "owned": ["top:falcon", "top:khaki", "nonsense", 3]}, c)
	check_eq(forged["owned"], ["top:falcon"], "only store pieces are kept as owned")
	check_eq(int(forged["gold"]), 0, "no negative gold")


func test_buy() -> void:
	# Everything for elite (the owner, Dec 18); stars traded for it.
	var c := Shop.catalog()
	var s := Shop.new_state()
	var wallet := {"stars": 1000}
	var price := int(c["by_id"]["set_falcon"]["gold"])
	check_eq(Shop.why_not(s, 1000, "set_falcon", c), "shop.no_gold", "elite needed, not stars")
	check(not Shop.buy(s, wallet, "set_falcon", c), "not bought")
	check_eq(int(wallet["stars"]), 1000, "nothing taken")
	s["gold"] = price + 20
	check(Shop.buy(s, wallet, "set_falcon", c), "bought")
	check_eq(int(s["gold"]), 20, "its price taken")
	check_eq(int(wallet["stars"]), 1000, "no stars taken")
	check(Shop.can_wear_set(s, "falcon", c) and Shop.can_wear(s, "top", "falcon", c) and Shop.can_wear(s, "head", "falcon", c), "the outfit and its pieces")
	check_eq(Shop.why_not(s, 500, "set_falcon", c), "shop.owned", "owned")
	s["gold"] = 5000
	check(not Shop.buy(s, wallet, "set_falcon", c), "not twice")
	check_eq(int(s["gold"]), 5000, "not charged twice")
	check(Shop.owns_item(s, c["by_id"]["top_falcon"]), "the single piece counts as owned too")
	check_eq(Shop.why_not(s, 500, "nope", c), "shop.unknown", "unknown")
	var stars_only := Shop.parse({"items": [{"id": "x", "grant": "top:falcon", "stars": 100, "tab": "military"}]})
	check_eq((stars_only["items"] as Array).size(), 1, "an item priced in stars still parses (the code keeps both coins)")


func test_season_pass() -> void:
	var c := Shop.catalog()
	var season: Dictionary = c["season"]
	var per := int(season["xp_per_tier"])
	var s := Shop.from_dict({}, c)
	var wallet := {"stars": 0}
	check_eq(Shop.tier(s, c), 0, "no tier at first")
	check_eq(Shop.why_not_claim(s, "free", 2, c), "shop.not_yet", "not reached")
	check_eq(Shop.add_pass_xp(s, per * 2, c), 2, "two tiers")
	check(Shop.claim(s, wallet, "free", 2, c), "tier 2's free reward")
	check_eq(int(wallet["stars"]), 50, "50 stars")
	check_eq(Shop.why_not_claim(s, "free", 2, c), "shop.claimed", "once")
	check_eq(Shop.why_not_claim(s, "paid", 1, c), "shop.need_premium", "the gold track is shut")
	check(not Shop.unlock_premium(s, c), "no gold to open it")
	s["gold"] = int(season["premium_gold"])
	check(Shop.unlock_premium(s, c), "opened")
	check_eq(int(s["gold"]), 0, "its price taken")
	check(Shop.claim(s, wallet, "paid", 1, c), "the crimson top")
	check(Shop.can_wear(s, "top", "crimson", c), "worn now")
	Shop.add_pass_xp(s, per * 1000, c)
	check_eq(Shop.tier(s, c), int(season["tiers"]), "capped at the last tier")
	var n := Shop.claimable(s, c).size()
	check(n > 20, "everything else ready (%d)" % n)
	# A new season starts the pass over and keeps what was owned.
	var saved := Shop.to_dict(s)
	saved["pass"]["season"] = "old"
	var again := Shop.from_dict(saved, c)
	check_eq(int(again["pass"]["xp"]), 0, "a new season's pass starts at 0")
	check(Shop.can_wear(again, "top", "crimson", c), "what was owned stays")


func test_levels_pay_once_and_keep_old_progress() -> void:
	var c := Shop.catalog()
	# A save from before the levels: what its pass had counted is its experience, and the levels
	# that reaches are paid on the first settling, once.
	var old := Shop.from_dict({"gold": 7, "owned": ["top:crimson"], "pass": {"season": "s1", "xp": 1000, "premium": true, "free": [2], "paid": [1]}, "txns": []}, c)
	check_eq(int(old["total_xp"]), 1000, "the pass's experience counts")
	check_eq(int(old["pass"]["xp"]), 1000, "the pass is where it was")
	check(old["pass"]["premium"] and old["pass"]["free"] == [2] and old["pass"]["paid"] == [1], "its track and what was taken too")
	check(int(old["gold"]) == 7 and Shop.can_wear(old, "top", "crimson", c), "elite and looks kept")
	var level := int(WarriorLevel.at(1000)["level"])
	var wallet := {"stars": 5}
	var got := Shop.settle(old, wallet, c)
	check_eq(got.size(), level - 1, "every level reached is paid")
	check(int(wallet["stars"]) > 5, "in stars")
	check(Shop.settle(old, wallet, c).is_empty(), "once")
	var again := Shop.from_dict(Shop.to_dict(old), c)
	check(Shop.settle(again, wallet, c).is_empty(), "and not again after a save and load")
	check(not Shop.can_wear(Shop.new_state(), "head", "k_riyadh", c), "a level's look is locked before it")
	check(Shop.can_wear(again, "head", "k_riyadh", c), "level 5's helmet is worn")
	# The curve: always up, the last level the end.
	for l in range(1, WarriorLevel.MAX - 1):
		check(WarriorLevel.need(l + 1) >= WarriorLevel.need(l), "level %d asks no less than the one before" % (l + 1))
	check_eq(int(WarriorLevel.at(100000000)["level"]), WarriorLevel.MAX, "stops at the last")
	check_eq(int(WarriorLevel.at(0)["level"]), 1, "starts at 1")
	check_eq(int(WarriorLevel.at(100)["level"]), 2, "100 XP: level 2")


func test_the_first_days_season_is_kept() -> void:
	# A new player's pass has its season's name from the start, so a second launch keeps it.
	var c := Shop.catalog()
	var s := Shop.from_dict(null, c)
	check_eq(String(s["pass"]["season"]), String(c["season"]["id"]), "a new player is in this season")
	Shop.add_pass_xp(s, 700, c)
	check_eq(int(Shop.from_dict(Shop.to_dict(s), c)["pass"]["xp"]), 700, "his first day's progress is there the next time")
	# And one saved before that, without the name.
	var old := Shop.to_dict(s)
	old["pass"]["season"] = ""
	old["pass"]["free"] = [2]
	var back := Shop.from_dict(old, c)
	check(int(back["pass"]["xp"]) == 700 and back["pass"]["free"] == [2], "an older first day's too")


func test_owned_look_pays_its_price() -> void:
	var c := Shop.catalog()
	var s := Shop.from_dict({"owned": ["head:k_cairo"]}, c)
	Shop.add_pass_xp(s, int(c["season"]["xp_per_tier"]), c)
	var wallet := {"stars": 0}
	check(Shop.claim(s, wallet, "free", 1, c), "tier 1's helmet, owned already")
	check_eq(int(wallet["stars"]), Shop.star_value("head:k_cairo", c), "pays its price in stars")


func test_set_costs_less_by_what_is_owned() -> void:
	var c := Shop.catalog()
	var s := Shop.from_dict({}, c)
	var item: Dictionary = c["by_id"]["city_set_cairo"]
	var full := int(item["stars"])
	var apart := Shop.star_value("top:k_cairo", c) + Shop.star_value("head:k_cairo", c)
	check(full < apart, "a set is less than its pieces (%d, %d)" % [full, apart])
	check_eq(Shop.price_now(s, item, c), full, "nothing owned: its price")
	var wallet := {"stars": 1000}
	check(Shop.buy(s, wallet, "city_top_cairo", c), "its shirt bought alone")
	check_eq(int(wallet["stars"]), 1000 - 220, "for stars")
	var now := Shop.price_now(s, item, c)
	check(now < full - 100 and now > 0, "the set costs less now (%d)" % now)
	var had := int(wallet["stars"])
	check(Shop.buy(s, wallet, "city_set_cairo", c), "bought")
	check_eq(int(wallet["stars"]), had - now, "at that price")
	check_eq(int(s["gold"]), 0, "no elite in it")


func test_goal() -> void:
	var c := Shop.catalog()
	var s := Shop.from_dict({"goal": "city_gun_dubai"}, c)
	var g := Shop.goal(s, 120, c)
	check(int(g["have"]) == 120 and int(g["price"]) == 300, "how far to the look saved for")
	check_eq(int(Shop.goal(s, 900, c)["have"]), 300, "never past its price")
	check(Shop.buy(s, {"stars": 300}, "city_gun_dubai", c) and Shop.goal(s, 0, c).is_empty(), "gone once bought")
	check(Shop.goal(Shop.from_dict({"goal": "nonsense"}, c), 10, c).is_empty(), "an unknown one is none")


func test_season_over_hands_over_what_was_reached() -> void:
	var data := {"items": [{"id": "h", "grant": "head:k_cairo", "stars": 150, "tab": "cities"}],
		"season": {"id": "s2", "tiers": 10, "xp_per_tier": 100, "free": [], "paid": []},
		"past_seasons": [{"id": "s1", "tiers": 10, "xp_per_tier": 100,
			"free": [{"tier": 1, "stars": 50}, {"tier": 2, "stars": 70}, {"tier": 3, "grant": "top:k_cairo"}, {"tier": 9, "stars": 900}],
			"paid": [{"tier": 1, "stars": 500}]}]}
	var c := Shop.parse(data)
	var s := Shop.from_dict({"pass": {"season": "s1", "xp": 350, "premium": false, "free": [1], "paid": []}}, c)
	check_eq(String(s["pass"]["season"]), "s2", "the new season")
	check_eq(int(s["pass"]["xp"]), 0, "from its start")
	check(Shop.can_wear(s, "top", "k_cairo", c), "the look reached and not taken is his")
	var wallet := {"stars": 0}
	Shop.settle(s, wallet, c)
	check_eq(int(wallet["stars"]), 70, "and the stars reached: not those taken, not reached, or of a track he had not opened")
	Shop.settle(s, wallet, c)
	check_eq(int(wallet["stars"]), 70, "once")


func test_match_pay_once() -> void:
	var c := Shop.catalog()
	var s := Shop.from_dict({}, c)
	var wallet := {"stars": 0}
	var got := Shop.take_match(s, wallet, "match:abc:1", 150, c)
	check_eq(int(got["stars"]), 15, "150 XP: 15 stars")
	check_eq(int(got["pass_xp"]), 150, "and 150 pass XP")
	check(Shop.take_match(s, wallet, "match:abc:1", 150, c).is_empty(), "the same match never pays twice")
	check_eq(int(wallet["stars"]), 15, "paid once")
	check_eq(int(Shop.match_reward(0, c)["stars"]), 2, "a lost match still pays a little")
	check_eq(int(Shop.match_reward(100000, c)["stars"]), 40, "capped")


func test_gold_only_by_purchase() -> void:
	var c := Shop.catalog()
	var s := Shop.from_dict({}, c)
	check(not Billing.available(), "no real billing connected")
	check(not bool(Billing.buy("gold_300")["ok"]), "the stub buys nothing")
	check(not Shop.add_gold(s, "gold_999", "o1", c), "unknown pack")
	check(not Shop.add_gold(s, "gold_300", "", c), "no order id")
	check(Shop.add_gold(s, "gold_300", "o1", c), "a purchase credits")
	check(not Shop.add_gold(s, "gold_300", "o1", c), "the same order never twice")
	check_eq(int(s["gold"]), 300, "300 gold")
