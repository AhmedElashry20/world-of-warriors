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
	var top := UIKit.hbox(14)
	page.add_child(top)
	top.add_child(UIKit.label("bag.title", &"Heading"))
	_pack_label = UIKit.label("", &"Body", false)
	_pack_label.modulate = Color(1, 1, 1, 0.75)
	top.add_child(_pack_label)
	var space := UIKit.hbox(8)
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(space)
	space.add_child(UIKit.label("bag.space", &"Body"))
	_space_bar = _bar(Color(0.95, 0.78, 0.36), 10.0)
	space.add_child(_space_bar)
	_space_label = UIKit.label("", &"Body", false)
	_space_label.text_direction = Control.TEXT_DIRECTION_LTR
	_space_label.custom_minimum_size.x = 70
	space.add_child(_space_label)
	var close := UIKit.button("✕", toggle, &"Ghost")
	close.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	close.custom_minimum_size = Vector2(56, 44)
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
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.1, 0.11, 0.12, 0.82), Color(1, 1, 1, 0.08), 6, 10))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = share
	parent.add_child(panel)
	var box := UIKit.vbox(6)
	panel.add_child(box)
	var head := UIKit.label(title, &"Body")
	head.modulate = Color(1, 0.86, 0.45)
	box.add_child(head)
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
	for it: Dictionary in gear_column(items):
		if it.has("slot"):
			_gear.add_child(_empty_slot(String(it["slot"])))
			continue
		var row := _row(it)
		if it.has("condition"):
			var cond := _bar(Color(0.45, 0.85, 0.45) if int(it["condition"]) > 40 else Color(0.95, 0.45, 0.3), 4.0)
			cond.value = float(it["condition"])
			(row.get_meta("text") as VBoxContainer).add_child(cond)
		_gear.add_child(row)
	if in_bag == 0:
		_bag.add_child(_empty("bag.empty"))


func _fill_ground(near: Array) -> void:
	for c in _ground.get_children():
		c.queue_free()
	if near.is_empty():
		_ground.add_child(_empty("bag.none_near"))
		return
	var datas: Array = session.weapon_datas
	for it: Dictionary in near:
		var kind: int = it["kind"]
		var row_it := {"name": session.pickup_name_key(kind), "amount": "", "drop": ""}
		if kind >= 0 and kind < datas.size():
			row_it["gun"] = datas[kind].icon_id()
			row_it["amount"] = "%d" % (int(it["ammo"]) + int(it["reserve"]))
		else:
			var level: int = session.pickup_level(it) if session.has_method("pickup_level") else 0
			row_it["file"] = HudNearby.picture_file(kind, level)
			if level > 0:
				row_it["level"] = level
		var pid := int(it["pid"])
		_ground.add_child(_row(row_it, UIKit.button("bag.take", func() -> void: session.request_pickup(pid), &"Ghost")))


## One thing's row: its picture, its name (in its level's colour for gear) with its level or
## amount, and its button (Drop, Take, or room kept so the rows line up).
func _row(it: Dictionary, button: Control = null) -> Control:
	var panel := PanelContainer.new()
	var level := int(it.get("level", 0))
	var edge := level_color(level) if level > 0 else Color(1, 1, 1, 0.06)
	edge.a = 0.55 if level > 0 else edge.a
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.06), edge, 4, 4, 2 if level > 0 else 1))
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
		button = UIKit.button("bag.drop", func() -> void: session.drop_item(what), &"Ghost") if what != "" else Control.new()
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
	b.add_theme_stylebox_override("panel", UITheme.box(level_color(level) * Color(1, 1, 1, 0.25), level_color(level), 3, 2))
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
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.14), 4, 4))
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


func _empty(key: String) -> Control:
	var l := UIKit.label(key, &"Body")
	l.modulate = Color(1, 1, 1, 0.5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.y = 50
	return l


## A thing's picture (kept to its shape, in the middle of its box), or a gun's silhouette
## (WeaponIcon, its own picture where there is one).
class _Pic extends Control:
	var texture: Texture2D
	var gun := ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if texture:
			var ts := texture.get_size()
			var k := minf(r.size.x / ts.x, r.size.y / ts.y)
			var sz := ts * k
			draw_texture_rect(texture, Rect2(r.position + (r.size - sz) * 0.5, sz), false)
		elif gun != "":
			if not WeaponIcon.draw_picture(self, gun, r):
				WeaponIcon.draw(self, gun, r, Color(1, 1, 1, 0.9))
