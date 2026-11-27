class_name CharacterSheet
extends ScrollContainer
## Character record: attributes (with level-up points to spend), skills, progression, body,
## statistics, inventory and history.


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var ch := GameState.character
	var cfg := GameState.config
	# (room for the scroll bar on either side: in Arabic it sits on the left, over the ends of the
	# experience and statistics values, which were cut)
	var pad := UIKit.margin(16, 0, 16, 0)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(pad)
	var col := UIKit.vbox(14)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_child(col)

	col.add_child(UIKit.label(ch.display_name, &"Heading", false))
	col.add_child(UIKit.label(Loc.fmt("sheet.summary", {"level": ch.level, "age": GameState.current_age()}), &"Caption", false))
	var xp_row := UIKit.hbox(10)
	xp_row.add_child(UIKit.label("sheet.xp", &"Caption"))
	var xp := UIKit.bar(UITheme.XP, 6.0, Progression.xp_for_level(ch.level, cfg))
	xp.value = ch.xp
	xp_row.add_child(xp)
	xp_row.add_child(UIKit.label(Loc.num(ch.xp) + " / " + Loc.num(Progression.xp_for_level(ch.level, cfg)), &"Caption", false))
	col.add_child(xp_row)
	_build_lineage(col, ch, cfg)

	var cols := UIKit.hbox(28)
	col.add_child(cols)
	var left := UIKit.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(UIKit.label("sheet.attributes", &"Eyebrow"))
	if ch.free_points > 0:
		left.add_child(UIKit.label(Loc.fmt("sheet.free_points", {"n": ch.free_points}), &"Value", false))
	for key in CharacterData.ATTRIBUTE_KEYS:
		var row := _stat_row(left, "attr." + key, float(ch.attributes[key]), UITheme.ACCENT, cfg.attribute_cap)
		if ch.free_points > 0 and float(ch.attributes[key]) < cfg.attribute_cap:
			row.add_child(UIKit.button("+", _spend.bind(key), &"Small"))
	left.add_child(UIKit.label("sheet.skills", &"Eyebrow"))
	for key in CharacterData.SKILL_KEYS:
		_stat_row(left, "skill." + key, float(ch.skills[key]), UITheme.XP, cfg.skill_cap)
	var prof := UIKit.label(Loc.fmt("sheet.proficiency", {}) + "  " + Loc.pct(ch.combat_proficiency()), &"Value", false)
	left.add_child(prof)
	left.add_child(UIKit.label("create.prof_note", &"Caption"))
	cols.add_child(left)

	var right := UIKit.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(UIKit.label("sheet.stats", &"Eyebrow"))
	_kv(right, "stat.distance_walked", Loc.num(float(ch.stats.get("distance_walked", 0.0)) / 1000.0, 2) + " " + tr("unit.km"))
	_kv(right, "stat.distance_sprinted", Loc.num(float(ch.stats.get("distance_sprinted", 0.0)) / 1000.0, 2) + " " + tr("unit.km"))
	_kv(right, "stat.jumps", Loc.num(float(ch.stats.get("jumps", 0.0))))
	_kv(right, "stat.training_hits", Loc.num(float(ch.stats.get("training_hits", 0.0))))
	_kv(right, "stat.play_time", Loc.num(float(ch.stats.get("play_seconds", 0.0)) / 60.0) + " " + tr("unit.min"))
	_kv(right, "stat.kills", Loc.num(float(ch.stats.get("kills", 0.0))))
	_kv(right, "stat.matches", Loc.num(float(ch.stats.get("matches", 0.0))))
	_kv(right, "hud.fatigue", Loc.pct(ch.fatigue, 0))
	_kv(right, "sheet.health_max", Loc.num(Vitals.max_health(ch, cfg)))
	_kv(right, "sheet.body", Loc.pct(Progression.physical_factor(ch, cfg) * 100.0, 0))
	_kv(right, "sheet.wisdom", "+" + Loc.pct(Progression.wisdom_bonus(ch, cfg) * 100.0, 1))
	_kv(right, "sheet.load", Loc.num(GameState.items.load_kg(ch), 1) + " / " + Loc.num(Vitals.carry_capacity(ch, cfg), 1) + " " + tr("unit.kg"))
	right.add_child(UIKit.label("sheet.inventory", &"Eyebrow"))
	for item in ch.inventory:
		right.add_child(UIKit.label("·  " + tr(String(item)), &"", false))
	right.add_child(UIKit.label("sheet.history", &"Eyebrow"))
	var shown := 0
	for i in range(ch.history.size() - 1, -1, -1):
		var e: Variant = ch.history[i]
		if not (e is Dictionary):
			continue
		var args: Dictionary = e.get("args", {}) if e.get("args") is Dictionary else {}
		var day := Loc.fmt("sheet.day", {"day": int(e.get("day", 0)) + 1})
		right.add_child(UIKit.label(day + "  —  " + Loc.fmt(String(e.get("event", "")), _ints(args)), &"Caption", false))
		shown += 1
		if shown >= 8:
			break
	cols.add_child(right)


## The heirloom (Lineage): the warriors before him, the weapons handed down with their engravings,
## and, once he is old enough, retiring to train his heir (a second press to be sure).
func _build_lineage(col: Control, ch: CharacterData, cfg: BalanceConfig) -> void:
	if not ch.lineage.is_empty():
		col.add_child(UIKit.label("sheet.lineage", &"Eyebrow"))
		for a: Dictionary in ch.lineage:
			var al := UIKit.label("·  " + Loc.fmt("lineage.ancestor", a), &"Caption", false)
			# (A name in Latin letters set the line's direction: in Arabic it read backwards.)
			al.text_direction = Control.TEXT_DIRECTION_INHERITED
			col.add_child(al)
	if not ch.heirlooms.is_empty():
		col.add_child(UIKit.label("sheet.heirlooms", &"Eyebrow"))
		for h: Dictionary in ch.heirlooms:
			var path := "res://data/weapons/%s.tres" % h.get("weapon", "")
			var gun: String = tr((load(path) as WeaponData).name_key) if String(h.get("weapon", "")) != "" and ResourceLoader.exists(path) else ""
			var l := UIKit.label(gun + "  —  " + Loc.fmt("lineage.engraving", Lineage.engraving(h)), &"Caption", false)
			l.add_theme_color_override("font_color", UITheme.ACCENT)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.text_direction = Control.TEXT_DIRECTION_INHERITED
			col.add_child(l)
	if ch.retired_day >= 0:
		col.add_child(UIKit.label("sheet.retired", &"Caption"))
		return
	var why := Lineage.can_retire(ch, cfg, GameState.today())
	if why != "":
		col.add_child(UIKit.label(Loc.fmt(why, {"age": cfg.retire_age}), &"Caption", false))
		return
	var b := UIKit.button("sheet.retire", func() -> void: pass, &"Ghost")
	b.pressed.connect(func() -> void:
		if b.get_meta("sure", false):
			if GameState.retire_character() == "":
				GameState.go_to(GameState.CREATION)
		else:
			b.set_meta("sure", true)
			b.text = tr("sheet.retire_confirm"))
	col.add_child(b)


func _spend(key: String) -> void:
	if Progression.spend_point(GameState.character, key, GameState.config):
		_build()


func _stat_row(parent: Control, key: String, value: float, color: Color, max_value: float) -> HBoxContainer:
	var row := UIKit.hbox(10)
	var l := UIKit.label(key)
	l.custom_minimum_size.x = 150
	row.add_child(l)
	var b := UIKit.bar(color, 6.0, max_value)
	b.value = value
	row.add_child(b)
	var v := UIKit.label(Loc.num(value, 1), &"Value", false)
	v.custom_minimum_size.x = 52
	row.add_child(v)
	parent.add_child(row)
	return row


func _kv(parent: Control, key: String, value: String) -> void:
	var row := UIKit.hbox(10)
	var l := UIKit.label(key, &"Caption")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UIKit.label(value, &"Value", false))
	parent.add_child(row)


func _ints(args: Dictionary) -> Dictionary:
	var out := {}
	for k in args:
		out[k] = int(args[k]) if (args[k] is float or args[k] is int) else args[k]
	return out
