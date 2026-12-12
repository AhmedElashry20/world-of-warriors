class_name LoadoutPanel
extends VBoxContainer
## The lobby's loadout (Call of Duty Mobile's "Loadout"): the long guns side by side, each with its
## photograph and bars for damage, fire rate, range and magazine (each out of the best of them);
## the one picked is the primary a match starts with (Settings.loadout_primary; a combat
## operation starts everyone with an empty one, so not there).

signal closed

const WEAPONS := ["res://data/weapons/rifle.tres", "res://data/weapons/pistol.tres", "res://data/weapons/dmr.tres", "res://data/weapons/shotgun.tres"]
## The pistol is every kit's second weapon, not a choice.
const PISTOL := 1
const STATS := ["loadout.damage", "loadout.rate", "loadout.range", "loadout.magazine"]


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(UIKit.label("loadout.title", &"Heading"))
	var hint := UIKit.label("loadout.hint", &"Caption")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)
	var datas: Array = WEAPONS.map(func(p: String) -> WeaponData: return load(p) as WeaponData)
	var best := [0.0, 0.0, 0.0, 0.0]
	for i in datas.size():
		if i == PISTOL:
			continue
		var v := values(datas[i])
		for k in 4:
			best[k] = maxf(best[k], v[k])
	var group := ButtonGroup.new()
	for i in datas.size():
		if i == PISTOL:
			continue
		add_child(_row(i, datas[i], best, group))
	add_child(UIKit.button("common.back", func() -> void: closed.emit(), &"Ghost"))


## A weapon's [damage per shot (all its pellets), rounds a minute, metres it keeps full damage to,
## magazine].
static func values(d: WeaponData) -> Array:
	return [d.damage * d.pellets, d.rounds_per_minute, d.falloff_start, float(d.magazine)]


func _row(index: int, d: WeaponData, best: Array, group: ButtonGroup) -> Control:
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.button_pressed = Settings.loadout_primary == index
	b.custom_minimum_size = Vector2(0, 100)
	b.toggled.connect(func(on: bool) -> void:
		if on:
			Settings.set_value("loadout_primary", index))
	var m := UIKit.margin(10, 8)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(UIKit.full_rect(m))
	var row := UIKit.hbox(12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	var icon := Control.new()
	# The weapon's photograph in its colours (the owner, Dec 12: realistic, not a white shape).
	icon.custom_minimum_size = Vector2(190, 72)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.draw.connect(func() -> void:
		# A light card behind it: the blued steel was lost on the dark button.
		icon.draw_style_box(UITheme.box(Color(0.62, 0.64, 0.68, 0.16), Color(1, 1, 1, 0.08), 6), Rect2(Vector2.ZERO, icon.size))
		if not WeaponIcon.draw_picture(icon, d.icon_id(), Rect2(Vector2.ZERO, icon.size), 1.0, true):
			WeaponIcon.draw(icon, d.id, Rect2(Vector2.ZERO, icon.size), Color(1, 1, 1, 0.75)))
	row.add_child(icon)
	var col := UIKit.vbox(3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(UIKit.label(d.name_key, &"Body"))
	# Handed down (Lineage): its engraving.
	var rec: Dictionary = Lineage.heirloom_for(GameState.character, d.id) if GameState.character else {}
	if not rec.is_empty():
		var eng := UIKit.label(Loc.fmt("lineage.engraving", Lineage.engraving(rec)), &"Caption", false)
		eng.add_theme_color_override("font_color", UITheme.ACCENT)
		eng.mouse_filter = Control.MOUSE_FILTER_IGNORE
		eng.text_direction = Control.TEXT_DIRECTION_INHERITED
		col.add_child(eng)
	var v := values(d)
	# Two stats a line (four lines spilt out of the row).
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(grid)
	for k in 4:
		var line := UIKit.hbox(6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name := UIKit.label(STATS[k], &"Caption")
		name.custom_minimum_size.x = 70
		line.add_child(name)
		var bar := UIKit.bar(Color("c8963e"), 6.0, 1.0)
		bar.value = clampf(float(v[k]) / maxf(float(best[k]), 0.001), 0.05, 1.0)
		bar.custom_minimum_size.x = 70
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(bar)
		grid.add_child(line)
	return b
