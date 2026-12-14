class_name HudNearby
extends Control
## PUBG Mobile's "nearby" list: what lies on the ground within reach, nearest first, one row each
## with its picture (the owner: "show it with its picture, so I know what I am putting in the
## bag"), its name, its level (vest, helmet, backpack) and a gun's rounds; tapping a row takes that
## one (the server checks it is still in reach). Between the screen's middle and the right thumb's
## buttons, clear of them. Shown with the keyboard and mouse too; the nearest is taken with F.

## The most rows shown, and a row's height (at 720 px).
const ROWS := 5
const ROW_H := 44.0
## Where it sits, in shares of the screen: left edge, top, width.
const AT := Vector2(0.55, 0.22)
const WIDTH := 0.2
## The owner's pictures of the things (assets/ui/items, as the backpack's): by kind, a level's
## own for the vest, the helmet and the backpack.
const PICTURES := "res://assets/ui/items/"

static var _pics := {}

var session: Node
var _items: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func _process(_dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(_dt)
	FrameCost.add("nearby", frame_t0)


func _process_timed(_dt: float) -> void:
	_items = session.pickups_in_reach().slice(0, ROWS) if session else []
	visible = not _items.is_empty()
	if visible:
		var vs := get_viewport_rect().size
		var s := vs.y / 720.0
		position = Vector2(vs.x * AT.x, vs.y * AT.y)
		size = Vector2(vs.x * WIDTH, (ROW_H * _items.size() + 4.0) * s)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var row := row_at(event.position.y, get_viewport_rect().size.y / 720.0)
		if row >= 0 and row < _items.size():
			session.request_pickup(int(_items[row]["pid"]))
			accept_event()


## The row under `y` (pixels down the list) for a screen `s` times 720 px high; -1 above it.
static func row_at(y: float, s: float) -> int:
	if y < 2.0 * s:
		return -1
	return int((y - 2.0 * s) / (ROW_H * s))


## The picture's file for an item of `kind` at `level` (1-3; 0 taken as 1), "" for none (a gun:
## its own model's picture, WeaponIcon). The kinds are Range's.
static func picture_file(kind: int, level: int) -> String:
	if kind == 115:
		# An attachment: `level` is its bit (Attachments).
		var an: String = {1: "item_suppressor", 2: "item_suppressor", 4: "item_mag_extended", 8: "item_foregrip"}.get(level, "")
		return PICTURES + an + ".png" if an != "" and ResourceLoader.exists(PICTURES + an + ".png") else ""
	var lv := clampi(level, 1, 3)
	var name: String = {
		100: "item_vest_%d" % lv, 104: "item_helmet_%d" % lv, 111: "item_backpack_%s" % ["s", "m", "l"][lv - 1],
		101: "item_first_aid", 106: "item_ammo_box", 107: "item_bandage", 108: "item_grenade_frag",
		109: "item_grenade_smoke", 110: "item_flashbang", 112: "item_syringe", 113: "item_pills",
	}.get(kind, "")
	if name == "" or not ResourceLoader.exists(PICTURES + name + ".png"):
		return ""
	return PICTURES + name + ".png"


## A panel's colour, whichever kind it is (a sheet panel's tint, a flat one's fill).
static func tint(box: StyleBox, col: Color) -> void:
	if box is StyleBoxTexture:
		(box as StyleBoxTexture).modulate_color = col
	elif box is StyleBoxFlat:
		(box as StyleBoxFlat).bg_color = col


static func _picture(path: String) -> Texture2D:
	if not _pics.has(path):
		# (On the HUD's shared sheet, part 53: the list's pictures go down together.)
		_pics[path] = IconAtlas.icon(path)
	return _pics[path]


## A level's colour, as PUBG Mobile marks its gear: 1 plain, 2 blue, 3 purple (0: none). The
## bag's colours (HudBackpack.LEVEL_COLORS), so a helmet is the same blue on the ground and in the bag.
static func level_color(level: int) -> Color:
	if level < 1 or level > 3:
		return Color(1, 1, 1, 0.0)
	return HudBackpack.level_color(level)

## The picture's tile at a row's start (px at 720 px).
const TILE_W := 70.0
## The space between two rows (px at 720 px).
const ROW_GAP := 4.0

var _row_box: StyleBox
var _tile_box: StyleBox
var _box_s := -1.0


## A row's rect inside the list of rows `ROW_H * s` apart, `w` wide.
static func row_rect(i: int, w: float, s: float) -> Rect2:
	return Rect2(0.0, 2.0 * s + i * ROW_H * s, w, ROW_H * s - ROW_GAP * s)


## The tile behind an item's picture: dark, in its level's colour from level 2 (as PUBG's loot).
static func tile_color(level: int) -> Color:
	if level < 2 or level > 3:
		return Color(1, 1, 1, 0.07)
	return Color(level_color(level), 0.32)


func _draw() -> void:
	if _items.is_empty():
		return
	var s := get_viewport_rect().size.y / 720.0
	var font := UITheme.font(false)
	var bold := UITheme.font(true)
	var rtl := is_layout_rtl()
	if _row_box == null or _box_s != s:
		# One dark glass card a row (PUBG Mobile's loot list), in place of a grey sheet with paler
		# bars on it. (Part 53: the cards and tiles from the HUD's shared sheet, so the whole list
		# is a draw call or two, not two a row.)
		_box_s = s
		_row_box = IconAtlas.round_box(int(6 * s))
		_tile_box = IconAtlas.round_box(int(5 * s))
		if _row_box == null or _tile_box == null:
			var flat := StyleBoxFlat.new()
			flat.set_corner_radius_all(int(6 * s))
			_row_box = flat
			_tile_box = flat.duplicate()
			(_tile_box as StyleBoxFlat).set_corner_radius_all(int(5 * s))
		tint(_row_box, Color(0.03, 0.04, 0.05, 0.66))
	var datas: Array = session.weapon_datas
	# Each kind of thing a pass of its own (part 53: card, picture and words a row at a time broke
	# the batch on every row): the cards and tiles first, then the level strips, the pictures, the
	# bold counts and last the names.
	var strips: Array[Callable] = []
	var pics: Array[Callable] = []
	var counts: Array[Callable] = []
	var names: Array[Callable] = []
	for i in _items.size():
		var it: Dictionary = _items[i]
		var row := row_rect(i, size.x, s)
		draw_style_box(_row_box, row)
		var kind: int = it["kind"]
		var is_gun := kind >= 0 and kind < datas.size() and WeaponIcon.has(datas[kind].icon_id())
		var level: int = 0
		if not is_gun and kind != 115 and session.has_method("pickup_level"):
			level = session.pickup_level(it)
		# The picture's tile at the row's start (the right in Arabic), its level's colour under it.
		var tile := Rect2(row.position + Vector2(3.0, 3.0) * s, Vector2(TILE_W * s, row.size.y - 6.0 * s))
		if rtl:
			tile.position.x = row.end.x - 3.0 * s - tile.size.x
		tint(_tile_box, tile_color(level))
		draw_style_box(_tile_box, tile)
		if level >= 2:
			strips.append(draw_rect.bind(Rect2(tile.position.x + 4.0 * s, tile.end.y - 2.5 * s, tile.size.x - 8.0 * s, 2.0 * s), level_color(level)))
		var tail := ""
		var icon_r := tile.grow(-2.0 * s)
		if is_gun:
			var gun_id: String = datas[kind].icon_id()
			var gun_pic := WeaponIcon.picture(gun_id)
			if gun_pic:
				pics.append(draw_texture_rect.bind(gun_pic, WeaponIcon.fit(gun_pic, icon_r), false))
			else:
				var shape := func() -> void: WeaponIcon.draw(self, gun_id, icon_r, Color(1, 1, 1, 0.9))
				strips.append(shape)
			tail = Loc.num(int(it["ammo"]) + int(it["reserve"]))
		else:
			var file := picture_file(kind, int(it.get("reserve", 0)) if kind == 115 else level)
			if file != "":
				# (Square pictures: drawn square, in the middle of the tile.)
				var side := icon_r.size.y
				pics.append(draw_texture_rect.bind(_picture(file), Rect2(icon_r.position + Vector2((icon_r.size.x - side) * 0.5, 0.0), Vector2(side, side)), false))
			if level > 0:
				tail = Loc.fmt("item.level", {"n": level})
		var mid := row.position.y + row.size.y * 0.5
		var tail_fs := int(14 * s)
		var tail_w := bold.get_string_size(tail, HORIZONTAL_ALIGNMENT_LEFT, -1, tail_fs).x if tail != "" else 0.0
		var tail_col: Color = Color(1, 0.84, 0.42) if level < 2 else level_color(level).lightened(0.25)
		var text_lo := tile.end.x + 9.0 * s
		var text_hi := row.end.x - 9.0 * s
		if rtl:
			text_lo = row.position.x + 9.0 * s
			text_hi = tile.position.x - 9.0 * s
		if tail != "":
			var tx := text_hi - tail_w if not rtl else text_lo
			counts.append(draw_string.bind(bold, Vector2(tx, mid + tail_fs * 0.36), tail, HORIZONTAL_ALIGNMENT_LEFT, -1, tail_fs, tail_col))
			if rtl:
				text_lo += tail_w + 8.0 * s
			else:
				text_hi -= tail_w + 8.0 * s
		# (A weapon: its picture says what it is; the owner wanted no weapon names, Dec 12.)
		var name := "" if is_gun or (kind >= 0 and kind < datas.size()) else tr(session.pickup_name_key(kind, int(it.get("reserve", 0))))
		if name != "":
			var fs := int(15 * s)
			var room := maxf(text_hi - text_lo, 10.0)
			names.append(draw_string.bind(font, Vector2(text_lo, mid + fs * 0.36), name, HORIZONTAL_ALIGNMENT_RIGHT if rtl else HORIZONTAL_ALIGNMENT_LEFT, room, fs, Color(1, 1, 1, 0.95)))
	for list: Array[Callable] in [pics, strips, counts, names]:
		for d: Callable in list:
			d.call()
