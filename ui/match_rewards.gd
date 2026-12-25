class_name MatchRewards
extends HBoxContainer
## What a match earned, on one line under the results: the stars (the match's own and every
## challenge finished in it), then where the player's level, the season and the look being saved
## for stand now. Shown when the server's pay has come; already the player's, nothing to press.

var _shown: Dictionary = {}


static func make() -> MatchRewards:
	var r := MatchRewards.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 10)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	return r


## Shows pay `got` (GameState.shop_take_match's), once; hidden with an empty one.
func show_for(got: Dictionary) -> void:
	visible = not got.is_empty()
	if got.is_empty() or got == _shown:
		return
	_shown = got.duplicate(true)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var stars := RewardUI.plate(Color(RewardUI.STAR, 0.5), 8, 8, Color(0, 0, 0, 0.35))
	var pay := RewardUI.amount(int(got.get("earned", got.get("stars", 0))), &"Value", RewardUI.STAR, true)
	pay.alignment = BoxContainer.ALIGNMENT_CENTER
	stars.custom_minimum_size.x = 96
	stars.add_child(pay)
	add_child(stars)
	var at := GameState.warrior_level()
	var up := not (got.get("levels", []) as Array).is_empty()
	_part(Loc.fmt("level.up" if up else "level.short", {"n": int(at["level"])}), int(at["into"]), int(at["need"]), up)
	var season: Dictionary = Shop.catalog()["season"]
	if not season.is_empty():
		var s := GameState.shop_state()
		var tier := Shop.tier(s)
		var per := int(season["xp_per_tier"])
		var last := tier >= int(season["tiers"])
		_part(Loc.fmt("match.season_at", {"tier": tier}), per if last else int(s["pass"]["xp"]) % per, per, int(got.get("tiers", 0)) > 0)
	var goal := GameState.shop_goal()
	if not goal.is_empty():
		var item: Dictionary = Shop.catalog()["by_id"][String(goal["id"])]
		_part(ShopScreen.grant_name(String(item["grant"])), int(goal["have"]), int(goal["price"]), int(goal["have"]) >= int(goal["price"]))


func _part(name: String, have: int, need: int, glad: bool) -> void:
	var p := RewardUI.plate(Color(RewardUI.GOLD, 0.8) if glad else Color(1, 1, 1, 0.1), 8, 8, Color(0, 0, 0, 0.35))
	p.custom_minimum_size.x = 170
	var col := UIKit.vbox(4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(col)
	var l := RewardUI.wrapped(name, &"Caption", 1)
	if glad:
		l.add_theme_color_override("font_color", RewardUI.GOLD)
	col.add_child(l)
	col.add_child(RewardUI.bar(have if need > 0 else 1, maxi(need, 1), RewardUI.GOLD, 6.0))
	add_child(p)
