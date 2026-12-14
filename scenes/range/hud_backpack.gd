class_name HudBackpack
extends Control
## The backpack (as PUBG's inventory), over the whole screen in three columns: what lies on the
## ground in reach (each with "Take"), what is in the bag (each count against what the backpack
## holds, with a bar for the bag's space, and "Drop" by what can be left), and the gear: the guns
## with their rounds, the helmet, the vest and the backpack with their level (1 grey, 2 blue,
## 3 purple, as the loot's ring on the ground) and condition. Opened and shut with I, the bag
## button or its ✕; the server does the taking and dropping (Range.request_pickup, drop_item).
## The pistol and the grenades stay.

const ICONS := "res://assets/ui/icons/"
## The owner's pictures of the real things (PUBG's inventory shows them): items by their icon's
## name, weapons by their kind; the white icon or the silhouette when one is missing.
const PICTURES := "res://assets/ui/items/"
const WEAPON_PICTURES := {"assault_rifle": "wpn_assault_rifle", "rifle": "wpn_assault_rifle", "smg": "wpn_smg", "sniper": "wpn_sniper",
	"dmr": "wpn_dmr", "shotgun": "wpn_shotgun", "pistol": "wpn_pistol"}
## A level's colour (gear in the bag, the ring under loot on the ground).
const LEVEL_COLORS := {1: Color(0.82, 0.83, 0.85), 2: Color(0.36, 0.64, 1.0), 3: Color(0.74, 0.46, 1.0)}
## The things a backpack makes room for (Loadout.max_of), as they count toward its space.
const SPACE := ["bandages", "kits", "syringes", "pills", "grenades", "smokes", "flashes"]
## The gear column's places, in order; one with nothing in it is shown as an empty place with a
## faint picture of what goes there (as PUBG's), so the player sees what is still missing.
const SLOTS := ["gun1", "gun2", "pistol", "vest", "helmet", "pack"]
const SLOT_PICTURES := {"gun1": "wpn_assault_rifle", "gun2": "wpn_assault_rifle", "vest": "vest_1", "helmet": "helmet_1", "pack": "backpack_s"}

## Sent when it opens (true) or shuts (false), also when it shuts by itself (the player down).
signal toggled(open: bool)


## The picture file for a row of contents(), "" for none.
static func picture_of(it: Dictionary) -> String:
	var name := ""
	if it.has("kind"):
		name = String(WEAPON_PICTURES.get(it["kind"], ""))
	elif it.has("icon"):
		name = "item_" + String(it["icon"])
	if name == "":
		return ""
	# Clear-backed (.png) where the owner has sent them so, else the grey-backed (.jpg).
	for ext in [".png", ".jpg"]:
		if ResourceLoader.exists(PICTURES + name + ext):
			return PICTURES + name + ext
	return ""


static func level_color(level: int) -> Color:
	return LEVEL_COLORS.get(clampi(level, 1, 3), Color.WHITE)


## The bag's space: [used, room] over the SPACE things (each counted against Loadout.max_of).
static func space_of(lo: Loadout) -> Vector2i:
	var used := 0
	var room := 0
	for what: String in SPACE:
		used += int(lo.get(what))
		room += lo.max_of(what)
	return Vector2i(used, room)


var session: Node
var _ground: VBoxContainer
var _bag: VBoxContainer
var _gear: VBoxContainer
var _pack_label: Label
var _pack_pic: _Pic
var _pack_chip: PanelContainer
## Each column's count beside its title (on the ground, in the bag, gear worn).
var _counts := {}
var _space_bar: ProgressBar
var _space_label: Label
var _seen := ""
var _seen_ground := ""


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	# Dark enough that the match's own bars under it do not read through the columns.
	dim.color = Color(0.02, 0.03, 0.04, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(dim))
	var outer := UIKit.full_rect(UIKit.margin(28, 18, 28, 18))
	add_child(outer)
	var page := UIKit.vbox(10)
	outer.add_child(page)
	# The top: the title, the backpack worn and the bag's space, the ✕.
	# (A bar as the map's: the backpack's picture and the title, the backpack worn as a chip in
	# its level's colour, the space, the ✕ in its square.)
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.08), 8))
	page.add_child(top_panel)
	var top := UIKit.hbox(14)
	top_panel.add_child(top)
	_pack_pic = _Pic.new()
	_pack_pic.custom_minimum_size = Vector2(36, 34)
	top.add_child(_pack_pic)
	top.add_child(UIKit.label("bag.title", &"Heading"))
	_pack_chip = PanelContainer.new()
	_pack_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_pack_chip)
	_pack_label = UIKit.label("", &"Body", false)
	_pack_label.add_theme_font_size_override("font_size", 14)
	_pack_chip.add_child(_pack_label)
	var space := UIKit.hbox(8)
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(space)
	var space_word := UIKit.label("bag.space", &"Body")
	space_word.modulate = Color(1, 1, 1, 0.75)
	space.add_child(space_word)
	_space_bar = _bar(Color(0.95, 0.78, 0.36), 10.0)
	space.add_child(_space_bar)
	_space_label = UIKit.label("", &"Body", false)
	_space_label.text_direction = Control.TEXT_DIRECTION_LTR
	_space_label.custom_minimum_size.x = 70
	space.add_child(_space_label)
	var close := _button("✕", toggle)
	close.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	close.custom_minimum_size = Vector2(44, 40)
	top.add_child(close)
	# The three columns.
	var cols := UIKit.hbox(16)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(cols)
	_ground = _column(cols, "bag.ground", 0.95)
	_bag = _column(cols, "bag.items", 1.15)
	_gear = _column(cols, "bag.gear", 1.0)


func _column(parent: Control, title: String, share: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.1, 0.11, 0.12, 0.82), Color(1, 1, 1, 0.08), 10))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = share
	parent.add_child(panel)
	var box := UIKit.vbox(6)
	panel.add_child(box)
	# Its title in gold with how many things are in it, a line under them.
	var head_row := UIKit.hbox(8)
	box.add_child(head_row)
	var head := UIKit.label(title, &"Body")
	head.modulate = Color(1, 0.86, 0.45)
	head_row.add_child(head)
	var count := UIKit.label("", &"Body", false)
	count.add_theme_font_size_override("font_size", 14)
	count.modulate = Color(1, 1, 1, 0.5)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count.text_direction = Control.TEXT_DIRECTION_LTR
	head_row.add_child(count)
	_counts[title] = count
	var rule := ColorRect.new()
	rule.color = Color(1, 0.86, 0.45, 0.25)
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := UIKit.vbox(5)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


## Opens or shuts it; on a computer the pointer is freed to press "Take" and "Drop" (and the gun is
## not fired meanwhile: the game reads the mouse only while it is held).
func toggle() -> void:
	visible = not visible
	_seen = ""
	# (Not "": with nothing in reach the signature is "", and the column would stay blank.)
	_seen_ground = "-"
	if session and session.get("touch") == null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	toggled.emit(visible)


func _process(_dt: float) -> void:
	if not visible:
		return
	var p: NetPlayer = session.local_player
	if p == null or not p.alive:
		toggle()
		return
	var items := contents(p.loadout, p.armor, p.helmet, p.armor_level, p.helmet_level)
	var sig := str(items)
	if sig != _seen:
		_seen = sig
		_fill(items, p.loadout)
	var near: Array = session.pickups_in_reach() if session.has_method("pickups_in_reach") else []
	var gsig := ""
	for it: Dictionary in near:
		gsig += "%d:%d:%d," % [it["pid"], it["ammo"], it["reserve"]]
	if gsig != _seen_ground:
		_seen_ground = gsig
		_fill_ground(near)


## What `lo` holds, row by row: {name (a translation key), icon (a weapon icon id or a picture),
## amount (text), drop (what Range.drop_item takes, "" for kept), where ("gun", "bag" or "gear"),
## and for the bag's things their count and max (what the backpack lets be carried), for gear its
## level and condition (0-100)}.
static func contents(lo: Loadout, armor: float, helmet: float, armor_level := 0, helmet_level := 0) -> Array:
	var out := []
	for pair: Array in [["gun1", lo.primary], ["gun2", lo.primary2]]:
		var index: int = pair[1]
		if index < 0 or (pair[0] == "gun1" and lo.primary_empty()):
			continue
		var w: WeaponSim = lo.weapons[index]
		out.append({"name": w.data.name_key, "gun": w.data.icon_id(), "kind": w.data.category if w.data.category != "" else w.data.id,
			"amount": "%d / %d" % [w.ammo, w.reserve], "drop": pair[0], "where": "gun", "mods": w.mods})
	if lo.weapons.size() > 1:
		var pistol: WeaponSim = lo.weapons[1]
		out.append({"name": pistol.data.name_key, "gun": pistol.data.icon_id(), "kind": "pistol", "amount": "%d / %d" % [pistol.ammo, pistol.reserve],
			"drop": "", "where": "gun"})
	for row: Array in [["grenades", "weapon.thr_01", "grenade_frag", ""], ["smokes", "weapon.thr_02", "grenade_smoke", ""],
			["flashes", "weapon.thr_03", "flashbang", ""], ["bandages", "item.bandages", "bandage", "bandage"],
			["kits", "item.medkit", "first_aid", "kit"], ["syringes", "item.syringe", "syringe", "syringe"], ["pills", "item.pills", "pills", "pills"]]:
		var n := int(lo.get(row[0]))
		if n > 0:
			var most := lo.max_of(row[0])
			out.append({"name": row[1], "icon": row[2], "amount": "%d / %d" % [n, most], "count": n, "max": most, "drop": row[3], "where": "bag"})
	# The gear worn, each with its level (1 the weakest, 3 the strongest) and its condition.
	if armor > 0.0:
		var al := NetPlayer.level_of(armor_level)
		out.append({"name": "item.vest", "icon": "vest_%d" % al, "level": al, "condition": roundi(armor), "amount": "%d%%" % roundi(armor), "drop": "", "where": "gear"})
	if helmet > 0.0:
		var hl := NetPlayer.level_of(helmet_level)
		out.append({"name": "item.helmet", "icon": "helmet_%d" % hl, "level": hl, "condition": roundi(helmet), "amount": "%d%%" % roundi(helmet), "drop": "", "where": "gear"})
	if lo.pack > 0:
		var pl := clampi(lo.pack, 1, 3)
		out.append({"name": "item.backpack", "icon": "backpack_%s" % ["s", "m", "l"][pl - 1], "level": pl, "amount": "", "drop": "", "where": "gear"})
	return out


## Which of SLOTS a row of contents() fills ("" for a thing in the bag).
static func slot_of(it: Dictionary) -> String:
	var where := String(it.get("where", ""))
	if where == "gun":
		var drop := String(it.get("drop", ""))
		return drop if drop != "" else "pistol"
	if where == "gear":
		var icon := String(it.get("icon", ""))
		for pair: Array in [["vest_", "vest"], ["helmet_", "helmet"], ["backpack_", "pack"]]:
			if icon.begins_with(pair[0]):
				return pair[1]
	return ""


## The gear column top to bottom: each of SLOTS with its row of `items`, or {"slot": name} alone
## for an empty place (the pistol's place is left out when there is none, as it is never found).
static func gear_column(items: Array) -> Array:
	var by_slot := {}
	for it: Dictionary in items:
		var slot := slot_of(it)
		if slot != "":
			by_slot[slot] = it
	var out := []
	for slot: String in SLOTS:
		if by_slot.has(slot):
			out.append(by_slot[slot])
		elif slot != "pistol":
			out.append({"slot": slot})
	return out


func _fill(items: Array, lo: Loadout) -> void:
	for box: VBoxContainer in [_bag, _gear]:
		for c in box.get_children():
			c.queue_free()
	var room := space_of(lo)
	_space_bar.max_value = maxf(room.y, 1.0)
	_space_bar.value = room.x
	_space_label.text = "%d / %d" % [room.x, room.y]
	_pack_label.text = Loc.fmt("bag.pack_level", {"n": lo.pack}) if lo.pack > 0 else tr("bag.no_pack")
	var pack_col := level_color(lo.pack) if lo.pack > 0 else Color(1, 1, 1, 0.45)
	_pack_label.modulate = pack_col
	_pack_chip.add_theme_stylebox_override("panel", _box(pack_col * Color(1, 1, 1, 0.16), pack_col * Color(1, 1, 1, 0.6), 8))
	var pack_file := ICONS + ("backpack_%s.png" % ["s", "s", "m", "l"][clampi(lo.pack, 0, 3)])
	_pack_pic.texture = load(pack_file) if ResourceLoader.exists(pack_file) else null
	_pack_pic.modulate = Color(1, 1, 1, 0.9 if lo.pack > 0 else 0.35)
	_pack_pic.queue_redraw()
	var in_bag := 0
	for it: Dictionary in items:
		if String(it.get("where", "bag")) != "bag":
			continue
		var row := _row(it)
		in_bag += 1
		# How full this thing is, under its name.
		var fill := _bar(Color(1, 1, 1, 0.6), 4.0, float(it["max"]))
		fill.value = float(it["count"])
		(row.get_meta("text") as VBoxContainer).add_child(fill)
		_bag.add_child(row)
	var worn := 0
	for it: Dictionary in gear_column(items):
		# (Weapons, then protection, each under its own small heading.)
		var place := String(it.get("slot", slot_of(it)))
		if place == "gun1":
			_gear.add_child(_subhead("bag.weapons"))
		elif place == "vest":
			_gear.add_child(_subhead("bag.protection"))
		if it.has("slot"):
			_gear.add_child(_empty_slot(String(it["slot"])))
			continue
		var row := _row(it)
		if it.has("condition"):
			var cond := _bar(Color(0.45, 0.85, 0.45) if int(it["condition"]) > 40 else Color(0.95, 0.45, 0.3), 4.0)
			cond.value = float(it["condition"])
			(row.get_meta("text") as VBoxContainer).add_child(cond)
		_gear.add_child(row)
		worn += 1
	(_counts["bag.items"] as Label).text = str(in_bag) if in_bag > 0 else ""
	# (Numbers as on the rows, read left to right: "3 / 6".)
	(_counts["bag.gear"] as Label).text = "%d / %d" % [worn, gear_column(items).size()]
	if in_bag == 0:
		_bag.add_child(_empty("bag.empty", "bag.empty_hint", "backpack_m"))


func _fill_ground(near: Array) -> void:
	for c in _ground.get_children():
		c.queue_free()
	(_counts["bag.ground"] as Label).text = str(near.size()) if not near.is_empty() else ""
	if near.is_empty():
		_ground.add_child(_empty("bag.none_near", "bag.none_near_hint", "hud_pickup"))
		return
	var datas: Array = session.weapon_datas
	for it: Dictionary in near:
		var kind: int = it["kind"]
		var level: int = session.pickup_level(it) if session.has_method("pickup_level") and not (kind >= 0 and kind < datas.size()) else 0
		var row_it := ground_row(it, datas, session.pickup_name_key(kind), level)
		var pid := int(it["pid"])
		_ground.add_child(_row(row_it, _button("bag.take", func() -> void: session.request_pickup(pid), true)))


## A row for a thing on the ground (as contents() gives the bag's): a gun by its picture and
## rounds with no name (the owner: no weapon names anywhere), anything else by its name, picture
## and level.
static func ground_row(it: Dictionary, datas: Array, name_key: String, level: int) -> Dictionary:
	var kind: int = it["kind"]
	var row_it := {"name": name_key, "amount": "", "drop": ""}
	if kind >= 0 and kind < datas.size():
		row_it["gun"] = datas[kind].icon_id()
		row_it["where"] = "gun"
		row_it["amount"] = "%d" % (int(it["ammo"]) + int(it["reserve"]))
	else:
		row_it["file"] = HudNearby.picture_file(kind, level)
		if level > 0:
			row_it["level"] = level
	return row_it


## One thing's row: its picture, its name (in its level's colour for gear) with its level or
## amount, and its button (Drop, Take, or room kept so the rows line up).
func _row(it: Dictionary, button: Control = null) -> Control:
	var panel := PanelContainer.new()
	var level := int(it.get("level", 0))
	var edge := level_color(level) if level > 0 else Color(1, 1, 1, 0.06)
	edge.a = 0.55 if level > 0 else edge.a
	var box := _box(Color(1, 1, 1, 0.06), edge, 4, 2 if level > 0 else 1)
	if level > 0:
		# (The level's colour as a band on the start side, as PUBG's rarity edge.)
		box.set_border_width_all(0)
		if is_layout_rtl():
			box.border_width_right = 3
		else:
			box.border_width_left = 3
	panel.add_theme_stylebox_override("panel", box)
	var row := UIKit.hbox(10)
	panel.add_child(row)
	var pic := _Pic.new()
	var file := String(it.get("file", picture_of(it)))
	if file != "":
		pic.texture = load(file)
	elif it.has("gun"):
		pic.gun = it["gun"]
	elif it.has("icon") and ResourceLoader.exists(ICONS + String(it["icon"]) + ".png"):
		pic.texture = load(ICONS + String(it["icon"]) + ".png")
	var is_gun := String(it.get("where", "")) == "gun"
	pic.custom_minimum_size = Vector2(120, 44) if is_gun else Vector2(70, 44)
	row.add_child(pic)
	var text := UIKit.vbox(2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(text)
	var line := UIKit.hbox(8)
	text.add_child(line)
	# (A weapon goes by its picture alone, no name: the owner, Dec 12.)
	var name := UIKit.label("" if is_gun else String(it["name"]), &"Body")
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	if level > 0:
		name.modulate = level_color(level)
	line.add_child(name)
	var tail := String(it.get("amount", ""))
	if level > 0:
		line.add_child(_badge(level))
	if tail != "":
		# (Numbers read left to right in Arabic too: "30 / 120" as on the weapon bar.)
		var amount := UIKit.label(tail, &"Body", false)
		amount.text_direction = Control.TEXT_DIRECTION_LTR
		amount.modulate = Color(1, 1, 1, 0.85)
		line.add_child(amount)
	if is_gun and int(it.get("mods", 0)) != 0:
		# The attachments on it, small, under the ammunition (HudNearby's pictures).
		var fitted := UIKit.hbox(4)
		for bit: int in [Attachments.SUPPRESSOR, Attachments.COMPENSATOR, Attachments.EXTENDED, Attachments.GRIP]:
			var pic_file := HudNearby.picture_file(115, bit) if int(it["mods"]) & bit else ""
			if pic_file == "":
				continue
			var icon := TextureRect.new()
			icon.texture = load(pic_file)
			icon.custom_minimum_size = Vector2(22, 22)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.tooltip_text = tr("item." + String(Attachments.IDS[bit]))
			fitted.add_child(icon)
		text.add_child(fitted)
	panel.set_meta("text", text)
	var what := String(it.get("drop", ""))
	if button == null:
		button = _button("bag.drop", func() -> void: session.drop_item(what)) if what != "" else Control.new()
	button.custom_minimum_size = Vector2(86, 40)
	row.add_child(button)
	return panel


## A bar with its empty part shown (UIKit.bar's is clear).
static func _bar(color: Color, height: float, most := 100.0) -> ProgressBar:
	var b := UIKit.bar(color, height, most)
	b.add_theme_stylebox_override("background", UITheme.box(Color(1, 1, 1, 0.12), Color.TRANSPARENT, 2, 0))
	return b


## A small square with the level's number in its colour.
func _badge(level: int) -> Control:
	var b := PanelContainer.new()
	b.add_theme_stylebox_override("panel", _box(level_color(level) * Color(1, 1, 1, 0.25), level_color(level), 2))
	var l := UIKit.label(Loc.fmt("item.level", {"n": level}), &"Body", false)
	l.add_theme_font_size_override("font_size", 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 54
	l.modulate = level_color(level)
	b.add_child(l)
	return b


## An empty gear place: a faint outline with a faint picture of what goes there and "Empty".
func _empty_slot(slot: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.14), 4))
	var row := UIKit.hbox(10)
	panel.add_child(row)
	var pic := _Pic.new()
	var file := ICONS + String(SLOT_PICTURES.get(slot, "")) + ".png"
	if ResourceLoader.exists(file):
		pic.texture = load(file)
	pic.modulate = Color(1, 1, 1, 0.22)
	pic.custom_minimum_size = Vector2(120, 44) if slot.begins_with("gun") else Vector2(70, 44)
	row.add_child(pic)
	var l := UIKit.label("bag.slot_empty", &"Body")
	l.modulate = Color(1, 1, 1, 0.35)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var keep := Control.new()
	keep.custom_minimum_size = Vector2(86, 40)
	row.add_child(keep)
	return panel


## A column with nothing in it: a faint picture, what is missing and a line on how it fills, in
## the middle of the column (as PUBG's empty lists), not a line lost at its top.
func _empty(key: String, hint := "", picture := "") -> Control:
	var box := UIKit.vbox(6)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.custom_minimum_size.y = 300
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if picture != "" and ResourceLoader.exists(ICONS + picture + ".png"):
		var pic := _Pic.new()
		pic.texture = load(ICONS + picture + ".png")
		pic.modulate = Color(1, 1, 1, 0.18)
		pic.custom_minimum_size = Vector2(0, 72)
		box.add_child(pic)
	var l := UIKit.label(key, &"Body")
	l.modulate = Color(1, 1, 1, 0.6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	if hint != "":
		var h := UIKit.label(hint, &"Body")
		h.add_theme_font_size_override("font_size", 14)
		h.modulate = Color(1, 1, 1, 0.38)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(h)
	return box


## A small heading inside the gear column (weapons, protection).
func _subhead(key: String) -> Control:
	var l := UIKit.label(key, &"Body")
	l.add_theme_font_size_override("font_size", 13)
	l.modulate = Color(1, 1, 1, 0.45)
	return l


## A button: "Take" stands out in gold, "Drop" and the ✕ as a faint box.
static func _button(text: String, on_press: Callable, strong := false) -> Button:
	var b := UIKit.button(text, on_press, &"Ghost")
	var tint := Color(0.95, 0.78, 0.36) if strong else Color(1, 1, 1)
	b.add_theme_stylebox_override("normal", _box(tint * Color(1, 1, 1, 0.14), tint * Color(1, 1, 1, 0.45), 8))
	b.add_theme_stylebox_override("hover", _box(tint * Color(1, 1, 1, 0.22), tint * Color(1, 1, 1, 0.6), 8))
	b.add_theme_stylebox_override("pressed", _box(tint * Color(1, 1, 1, 0.32), tint * Color(1, 1, 1, 0.8), 8))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if strong:
		b.add_theme_color_override("font_color", tint)
	return b


static var _used := {}


## The part of a picture that is not clear (its whole when it has no clear edge or can't be read),
## once a picture.
static func used_rect(tex: Texture2D) -> Rect2:
	var key := tex.get_rid()
	if not _used.has(key):
		var whole := Rect2(Vector2.ZERO, tex.get_size())
		var img := tex.get_image()
		if img and not img.is_compressed() and img.detect_alpha() != Image.ALPHA_NONE:
			var used := img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				# (2 px of air around it, so the edge isn't cut.)
				whole = Rect2(used).grow(2.0).intersection(whole)
		_used[key] = whole
	return _used[key]


## A thing's picture (kept to its shape, in the middle of its box), or a gun's silhouette
## (WeaponIcon, its own picture where there is one).
class _Pic extends Control:
	var texture: Texture2D
	var gun := ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if texture:
			# (Only the drawn part of the picture: the gun pictures are square with the gun in a
			# thin band across the middle, and fitted whole a rifle came out 42 px long in a 120 px slot.)
			var src := HudBackpack.used_rect(texture)
			var k := minf(r.size.x / src.size.x, r.size.y / src.size.y)
			var sz := src.size * k
			draw_texture_rect_region(texture, Rect2(r.position + (r.size - sz) * 0.5, sz), src)
		elif gun != "":
			if not WeaponIcon.draw_picture(self, gun, r):
				WeaponIcon.draw(self, gun, r, Color(1, 1, 1, 0.9))


## The screen's boxes: a flat fill with a thin edge and slightly rounded corners.
static func _box(fill: Color, edge := Color.TRANSPARENT, pad := 10, width := 1) -> StyleBoxFlat:
	return UITheme.box(fill, edge, 4, pad, width)
