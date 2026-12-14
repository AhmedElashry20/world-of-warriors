class_name HudWeaponBar
extends Control
## The weapons and health at the bottom middle of the screen, laid out as the phone shooters do
## (Call of Duty Mobile): the two carried weapons side by side, each with its name and its ammo
## as "magazine/reserve", the one in the hands framed amber; the grenades beside them; a thin
## health bar under them (and the vest's and helmet's while worn). The ammo turns orange when the
## magazine is low and red when it is empty, and a coloured word left of the crosshair says so
## ("low ammo", yellow) or that it is reloading (green).

## Sizes at 720 px screen height (scaled with the screen).
const SLOT := Vector2(176, 54)  # (wider and taller for the weapon's picture, as PUBG's slots)
const GAP := 6.0
## The small numbers' one size (the throwables', the meds', the kits' badge, the pills' and the
## health's): each size of a font is its own sheet of letters, a draw call each (part 50).
const SMALL := 12.0
const CHIP := 46.0
const BOTTOM := 26.0
const HEALTH_H := 6.0
## The worn helmet's and vest's boxes left of the health bar.
const GEAR_SIDE := 22.0
## A magazine at or under this share is low.
const LOW_SHARE := 0.25
const FRAME := Color("e8b13a")
const LOW := Color("f0a040")
const EMPTY := Color("ff5a4a")
const LOW_WORD := Color("f2d24b")
const RELOAD_WORD := Color("7ee08a")

var session: Node
## Kills in a row since our last death, counted from the kill feed (as the server counts its
## streaks: a kill by the mortar does not add, a death ends it), for the streak slots.
var streak := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if session and session.has_signal("kill_feed"):
		session.kill_feed.connect(_on_kill)


func _on_kill(killer: int, victim: int, _head: bool) -> void:
	var me: int = session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1
	streak = next_streak(streak, me, killer, victim, String(session.get("last_kill_with")))


## The streak after a kill in the feed: ours (not by the mortar) adds one, our death ends it.
static func next_streak(current: int, me: int, killer: int, victim: int, with: String) -> int:
	if victim == me:
		return 0
	if killer == me and with != "mortar":
		return current + 1
	return current


func _process(_dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(_dt)
	FrameCost.add("weapon bar", frame_t0)


func _process_timed(dt: float) -> void:
	# The health just lost stays as a red stretch a moment, then runs down to the bar (PUBG's).
	var p: NetPlayer = session.local_player if session else null
	if p:
		if p.hp >= _trail_hp or not p.alive:
			_trail_hp = p.hp
			_trail_wait = TRAIL_WAIT
		else:
			_trail_wait -= dt
			if _trail_wait <= 0.0:
				_trail_hp = maxf(p.hp, _trail_hp - TRAIL_SPEED * dt)
	queue_redraw()


## The health bar's red trail: the health it showed, how long it waits before running down, and
## how fast (health a second).
var _trail_hp := NetPlayer.MAX_HP
var _trail_wait := 0.0
const TRAIL_WAIT := 0.45
const TRAIL_SPEED := 40.0
var _bar_back: StyleBox
var _bar_fill: StyleBox
## The bar's thin light edge, and the corner radius its panels were made for.
var _bar_edge: StyleBox
var _bar_radius := -1


## The health bar's colour: white, amber under half, red (beating) under a quarter.
static func health_color(share: float, msec: int) -> Color:
	if share < 0.25:
		return Color("ee4b3c").lerp(Color("ff8a7a"), 0.5 + 0.5 * sin(msec * 0.01))
	if share < 0.5:
		return Color("f2c14e")
	return Color("eeeae0")


## A worn helmet or vest as its own picture on dark glass, its level in the corner; the
## picture white while it is sound, amber then red as it wears out (PUBG's).
var _later: Array[Callable] = []
## Pictures, drawn after every box and bar and before the words (part 46: a picture between two
## boxes, or between two words, broke the batch; the bar was 22 of the HUD's 85 draw calls).
var _pics: Array[Callable] = []
## Circles and rings, drawn after the boxes and bars and before the pictures (a circle between two
## boxes broke the batch too).
var _round: Array[Callable] = []
## Frames (outlines) and the health bar's rounded boxes, each drawn after every plain rectangle:
## each kind of shape between two rectangles broke the batch too (part 50).
var _lines: Array[Callable] = []
var _boxes: Array[Callable] = []
var _bar_trail: StyleBox


func _draw_gear(box: Rect2, kind: String, level: int, left: float, s: float, bold: Font) -> void:
	draw_rect(box, Color(0.02, 0.03, 0.04, 0.55))
	var col := gear_color(left)
	# The gear's own picture for its level (assets/ui/icons/helmet_N, vest_N), tinted by wear.
	var tex := gear_icon(kind, level)
	if tex:
		_pics.append(draw_texture_rect.bind(tex, box.grow(-2.0 * s), false, col))
	# Wear: a line along the foot of the box.
	draw_rect(Rect2(box.position + Vector2(0, box.size.y - 2.0 * s), Vector2(box.size.x * left, 2.0 * s)), col)
	var lfs := maxi(int(10 * s), 8)
	var at := box.position + Vector2(box.size.x - lfs * 0.55, lfs * 0.85)
	_later.append(draw_string_outline.bind(bold, at, str(level), HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, int(3 * s), Color(0, 0, 0, 0.7)))
	_later.append(draw_string.bind(bold, at, str(level), HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(1, 1, 1, 0.95)))


## A worn piece's colour: white while sound, amber under half, red under a quarter (PUBG's).
static func gear_color(left: float) -> Color:
	return Color("eeeae0") if left > 0.5 else (Color("f2c14e") if left > 0.25 else Color("ee4b3c"))


var _gear_tex := {}


## The helmet's or vest's picture for its level (null if missing).
func gear_icon(kind: String, level: int) -> Texture2D:
	var key := "%s_%d" % ["helmet" if kind == "helmet" else "vest", clampi(level, 1, 3)]
	if not _gear_tex.has(key):
		var path := "res://assets/ui/icons/%s.png" % key
		_gear_tex[key] = IconAtlas.icon(path)
	return _gear_tex[key]


## The scorestreak slots left of the weapons (as Call of Duty Mobile's): the UAV at 3 kills in a
## row and the mortar at 5, each a square with its picture and a bar of the kills towards it;
## amber when earned on this life.
var _streak_tex := {}
var _flash_icon: Texture2D
## The bandage's and the first-aid kit's pictures for the meds chip.
var _med_icons: Array[Texture2D] = []
func _draw_streaks(right_top: Vector2, h: float, s: float) -> void:
	var tdm: Variant = session.get("tdm")
	if tdm == null:
		return
	var side := h
	var items := [["uav", int(session.get("UAV_STREAK"))], ["mortar", int(session.get("MORTAR_STREAK"))]]
	for k in items.size():
		var need: int = items[k][1]
		var r := Rect2(right_top - Vector2((side + GAP * s) * (items.size() - k), 0), Vector2(side, side))
		var got := streak >= need
		draw_rect(r, Color(0.05, 0.06, 0.07, 0.5))
		var col := FRAME if got else Color(1, 1, 1, 0.35)
		if got:
			_lines.append(draw_rect.bind(r, FRAME, false, maxf(2.0 * s, 1.0)))
		var icon := r.grow(-side * 0.18)
		icon.position.y -= side * 0.06
		# The owner's icons (assets/ui/icons/streak_*.png); the drawn ones if missing.
		var pic := "res://assets/ui/icons/streak_%s.png" % items[k][0]
		if ResourceLoader.exists(pic):
			if not _streak_tex.has(pic):
				_streak_tex[pic] = IconAtlas.icon(pic)
			_pics.append(draw_texture_rect.bind(_streak_tex[pic], icon, false, col))
		elif items[k][0] == "mortar":
			WeaponIcon.draw(self, "mortar", icon, col)
		else:
			# A small drone: a body and two wings.
			var c := icon.get_center()
			var w := icon.size.x * 0.5
			draw_colored_polygon(PackedVector2Array([c + Vector2(-w, 0), c + Vector2(0, -w * 0.35), c + Vector2(w, 0), c + Vector2(0, w * 0.25)]), col)
			draw_rect(Rect2(c - Vector2(w * 0.12, w * 0.6), Vector2(w * 0.24, w * 1.1)), col)
		# Kills towards it.
		var bar := Rect2(r.position + Vector2(4 * s, side - 7 * s), Vector2(side - 8 * s, 3 * s))
		draw_rect(bar, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(float(streak) / need, 0.0, 1.0), bar.size.y)), col)


## The colour for `ammo` rounds left of a `magazine`: white, orange when low, red when empty.
static func ammo_color(ammo: int, magazine: int) -> Color:
	if ammo <= 0:
		return EMPTY
	if float(ammo) <= float(magazine) * LOW_SHARE:
		return LOW
	return Color.WHITE


## The word right of the crosshair, as [translation key, colour], or [] for none: "reloading"
## while reloading, "low ammo" when the magazine is low (or empty) and there is more to load.
static func ammo_word(w: WeaponSim) -> Array:
	if w == null:
		return []
	if w.is_reloading():
		return ["range.reloading", RELOAD_WORD]
	if float(w.ammo) <= float(w.data.magazine) * LOW_SHARE and (w.reserve > 0 or w.ammo > 0):
		return ["range.low_ammo", LOW_WORD]
	return []


## What a tap at `at` (screen pixels) falls on: a carried weapon's catalog index (its slot),
## TAP_THROWABLE for the grenade's chip, or -1 for nothing. The same layout as _draw.
const TAP_THROWABLE := -2
## The weapons shown, in the bar's order: the first long gun, the second (PUBG's two primaries),
## the pistol.
static func shown_slots(l: Loadout) -> Array[int]:
	var out: Array[int] = [l.primary]
	if l.primary2 >= 0 and l.primary2 != l.primary:
		out.append(l.primary2)
	if l.weapons.size() > 1:
		out.append(1)
	return out


## How far left the bar moves (0 or less) so its right end, the meds' chip and the syringes and
## pills, stays clear of the phone buttons beside it (reload, crouch, prone): on a 4:3 tablet and
## a 16:9 phone the bar centred on the screen ran under the reload button (part 48). Never so far
## that its left end, the two streak boxes, leaves the screen.
func shift(width: float, y0: float, h: float, s: float, l: Loadout) -> float:
	var more := 0.0 if l == null else 8.0 * s + 40.0 * s * (int(l.syringes > 0) + int(l.pills > 0))
	var streaks := 2.0 * (h + GAP * s) if session and session.get("tdm") != null else 0.0
	return slide(size.x, width, s, more, streaks, clear_of_buttons(Vector2(y0, y0 + h)))


## The move itself: a bar `width` wide centred on a screen `screen_w` wide, with `more` past its
## right end (the meds) and `streaks` before its left, its right end kept left of `limit`.
static func slide(screen_w: float, width: float, s: float, more: float, streaks: float, limit: float) -> float:
	var right := (screen_w - width) * 0.5 + width + 8.0 * s + CHIP * s + more
	var left := (screen_w - width) * 0.5 - streaks
	if limit >= right:
		return 0.0
	return maxf(limit - right, 12.0 * s - left)


## The left edge of the nearest phone button right of the middle that shares the bar's height
## (local), less a small gap; the screen's width when there is none.
func clear_of_buttons(band: Vector2) -> float:
	var touch: TouchControls = session.get("touch") if session else null
	var s := size.y / 720.0
	var limit := size.x - 12.0 * s
	if touch == null or not touch.is_visible_in_tree():
		return limit
	for b: Array in TouchControls.BUTTONS:
		var r: Rect2 = touch.button_rect(b[0])
		if not r.has_area():
			continue
		r.position -= global_position
		if r.end.y < band.x or r.position.y > band.y or r.get_center().x < size.x * 0.5:
			continue
		limit = minf(limit, r.position.x - 10.0 * s)
	return limit


func tap_at(at: Vector2) -> int:
	var p: NetPlayer = session.local_player if session else null
	if p == null or not p.alive or p.loadout == null:
		return -1
	var s := size.y / 720.0
	var l := p.loadout
	var shown := shown_slots(l)
	var slot := SLOT * s
	var width := slot.x * shown.size() + GAP * s * shown.size() + CHIP * s
	var y0 := size.y - (BOTTOM + HEALTH_H + 10.0) * s - slot.y
	var x0 := (size.x - width) * 0.5 + shift(width, y0, slot.y, s, l)
	var local := at - global_position
	for k in shown.size():
		if Rect2(Vector2(x0 + k * (slot.x + GAP * s), y0), slot).has_point(local):
			return shown[k]
	var cc := Vector2(x0 + width - CHIP * s * 0.5, y0 + slot.y * 0.5)
	if local.distance_to(cc) < CHIP * s * 0.5:
		return TAP_THROWABLE
	return -1


func _draw() -> void:
	var p: NetPlayer = session.local_player if session else null
	if p == null or not p.alive or p.loadout == null:
		return
	# Words and small pictures are drawn after every box and bar (_later): one between two boxes
	# broke the batch, each its own draw call (40 for the bar before 2026-12-12).
	_later.clear()
	_pics.clear()
	_round.clear()
	_lines.clear()
	_boxes.clear()
	_lines.clear()
	_boxes.clear()
	var s := size.y / 720.0
	var font := UITheme.font()
	var bold := UITheme.font(true)
	var l := p.loadout
	var shown := shown_slots(l)
	var slot := SLOT * s
	var width := slot.x * shown.size() + GAP * s * shown.size() + CHIP * s
	var y0 := size.y - (BOTTOM + HEALTH_H + 10.0) * s - slot.y
	var x0 := (size.x - width) * 0.5 + shift(width, y0, slot.y, s, l)
	# The weapon slots.
	for k in shown.size():
		var w: WeaponSim = l.weapons[shown[k]]
		var r := Rect2(Vector2(x0 + k * (slot.x + GAP * s), y0), slot)
		var held := l.held_index() == shown[k]
		draw_rect(r, Color(0.05, 0.06, 0.07, 0.62 if held else 0.42))
		if held:
			_lines.append(draw_rect.bind(r, FRAME, false, maxf(2.0 * s, 1.0)))
		# The weapon's picture filling the right of the slot (as PUBG's slots; the owner wanted it
		# realistic and its name gone, Dec 12); its silhouette where there is no picture.
		var pic := Rect2(r.position + Vector2(slot.x - 114.0 * s, 4.0 * s), Vector2(110, 46) * s)
		var tex := WeaponIcon.picture(w.data.icon_id())
		if tex:
			_pics.append(draw_texture_rect.bind(tex, WeaponIcon.fit(tex, pic), false, Color(1, 1, 1, 1.0 if held else 0.55)))
		else:
			WeaponIcon.draw(self, w.data.icon_id(), Rect2(r.position + Vector2(slot.x - 74.0 * s, 15.0 * s), Vector2(66, 26) * s), Color(1, 1, 1, 0.8 if held else 0.45))
		var mag := str(w.ammo)
		# (A left-to-right mark first: on its own "/120" has no direction, and Arabic shows it "120/".)
		var rest := "\u200E/%d" % w.reserve
		var big := int(22 * s)
		var small := int(14 * s)
		var at := r.position + Vector2(8, 35) * s
		_later.append(draw_string.bind(bold, at, mag, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ammo_color(w.ammo, w.data.magazine) if held else Color(1, 1, 1, 0.6)))
		at.x += bold.get_string_size(mag, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 2.0 * s
		_later.append(draw_string.bind(font, at, rest, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.7 if held else 0.45)))
	_draw_streaks(Vector2(x0, y0), slot.y, s)
	# The throwable held ready: a round chip with its count, a grenade or (lit) a smoke's cloud.
	var kind: int = session.throwable() if session.has_method("throwable") else 0
	var smoke := kind == 1
	var count: int = l.flashes if kind == 2 else (l.smokes if smoke else l.grenades)
	var cc := Vector2(x0 + width - CHIP * s * 0.5, y0 + slot.y * 0.5)
	_chip(cc, CHIP * s * 0.42, Color(1, 0.8, 0.45, 0.9) if kind > 0 else Color(1, 1, 1, 0.35), maxf(1.5 * s, 1.0))
	var glyph := Color(0.75, 0.78, 0.72, 0.9 if count > 0 else 0.3)
	if kind == 2:
		# The owner's stun grenade icon.
		if _flash_icon == null:
			_flash_icon = IconAtlas.icon("res://assets/ui/icons/flashbang.png")
		var side := CHIP * s * 0.5
		_pics.append(draw_texture_rect.bind(_flash_icon, Rect2(cc - Vector2(side * 0.75, side * 0.6), Vector2(side, side)), false, glyph))
	elif smoke:
		for p3: Vector3 in [Vector3(-7, 0, 5), Vector3(-2, -5, 6), Vector3(3, 0, 5)]:
			_dot(cc + Vector2(p3.x, p3.y) * s, p3.z * s, glyph)
	else:
		_dot(cc + Vector2(-3, -1) * s, 7.0 * s, glyph)
	_later.append(draw_string.bind(bold, cc + Vector2(6, 14) * s, str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, int(SMALL * s), Color.WHITE))
	# The meds carried, right of the throwable, as a round chip like it (PUBG's): the bandage's
	# picture (the kit's when only kits are left) and its count, the kits' count in a small badge
	# on its rim. (A red cross with "3" over "+1" beside it read as a sum.)
	var mc := Vector2(x0 + width + 8.0 * s + CHIP * s * 0.5, cc.y)
	var has_meds := l.bandages + l.kits > 0
	_chip(mc, CHIP * s * 0.42, Color(0.95, 0.45, 0.4, 0.85) if has_meds else Color(1, 1, 1, 0.35), maxf(1.5 * s, 1.0))
	var only_kits := l.bandages <= 0 and l.kits > 0
	if _med_icons.is_empty():
		_med_icons = [IconAtlas.icon("res://assets/ui/icons/bandage.png"), IconAtlas.icon("res://assets/ui/icons/first_aid.png")]
	var mside := CHIP * s * 0.5
	_pics.append(draw_texture_rect.bind(_med_icons[1 if only_kits else 0], Rect2(mc - Vector2(mside * 0.62, mside * 0.6), Vector2(mside, mside)), false, Color(1, 1, 1, 0.9 if has_meds else 0.3)))
	_later.append(draw_string.bind(bold, mc + Vector2(6, 14) * s, str(l.kits if only_kits else l.bandages), HORIZONTAL_ALIGNMENT_LEFT, -1, int(SMALL * s), Color.WHITE))
	if l.kits > 0 and not only_kits:
		var kb := mc + Vector2(CHIP * 0.32, -CHIP * 0.3) * s
		_dot(kb, 9.0 * s, Color(0.78, 0.22, 0.2, 0.95))
		_later.append(draw_string.bind(bold, kb + Vector2(-9.0, 4.5) * s, str(l.kits), HORIZONTAL_ALIGNMENT_CENTER, 18.0 * s, int(SMALL * s), Color.WHITE))
	# Syringes and pills, when carried: their pictures, small, with the count.
	var sx := mc.x + CHIP * s * 0.5 + 8.0 * s
	for pair: Array in [[112, l.syringes], [113, l.pills]]:
		if int(pair[1]) <= 0:
			continue
		var file := HudNearby.picture_file(pair[0], 1)
		if file != "":
			_pics.append(draw_texture_rect.bind(IconAtlas.icon(file), Rect2(Vector2(sx, y0 + slot.y * 0.5 - 15.0 * s), Vector2(26.0, 26.0) * s), false))
		_later.append(draw_string.bind(bold, Vector2(sx + 24.0 * s, y0 + slot.y * 0.5 + 9.0 * s), "%d" % pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(SMALL * s), Color.WHITE))
		sx += 40.0 * s
	# Healing under way: its seconds over the crosshair, and a bar filling.
	if l.heal_left > 0.0:
		var total := Loadout.use_time(l.heal_kind)
		var text := tr("hud.boosting" if l.heal_kind == "pills" else ("hud.injecting" if l.heal_kind == "syringe" else "hud.healing")) % ceili(l.heal_left)
		var fs := int(17 * s)
		var ts := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		var hp_at := size * 0.5 + Vector2(-ts.x * 0.5, 90.0 * s)
		_later.append(draw_string_outline.bind(bold, hp_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(5 * s), Color(0, 0, 0, 0.6)))
		_later.append(draw_string.bind(bold, hp_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.6, 0.95, 0.65)))
		var bw := 160.0 * s
		var br := Rect2(size.x * 0.5 - bw * 0.5, hp_at.y + 8.0 * s, bw, 4.0 * s)
		draw_rect(br, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(br.position, Vector2(bw * (1.0 - l.heal_left / total), br.size.y)), Color(0.6, 0.95, 0.65))
	# Health under the slots (as PUBG's: a rounded bar, the health just lost red a moment, amber
	# under half, red under a quarter); the vest and the helmet as small pictures at its start with
	# their level, coloured by what is left of them; breath and the pills' boost as thin lines
	# under it (the boost in PUBG's four parts).
	var hy := y0 + slot.y + 7.0 * s
	var hw := slot.x * shown.size() + GAP * s * (shown.size() - 1)
	var hh := HEALTH_H * s + 2.0 * s
	var radius := int(hh * 0.5)
	if _bar_back == null or _bar_radius != radius:
		# (Part 54: from the HUD's shared sheet, tinted, so the bar's four panels go down with the
		# chips and pictures in one draw call; a flat panel with round corners is one each.)
		_bar_radius = radius
		_bar_edge = _panel(radius + 1)
		_bar_back = _panel(radius)
		_bar_fill = _panel(radius)
		_bar_trail = _panel(radius)
		HudNearby.tint(_bar_edge, Color(1, 1, 1, 0.16))
		HudNearby.tint(_bar_back, Color(0.02, 0.02, 0.03, 0.55))
	var back := Rect2(x0, hy, hw, hh)
	# (The light edge a pixel round the bar, the dark back inside it: as the flat panel's border.)
	_boxes.append(draw_style_box.bind(_bar_edge, back.grow(1.0 * s)))
	_boxes.append(draw_style_box.bind(_bar_back, back))
	var share := clampf(p.hp / NetPlayer.MAX_HP, 0.0, 1.0)
	var trail := clampf(_trail_hp / NetPlayer.MAX_HP, 0.0, 1.0)
	if trail > share + 0.002:
		HudNearby.tint(_bar_trail, Color(0.9, 0.2, 0.15, 0.85))
		_boxes.append(draw_style_box.bind(_bar_trail, Rect2(back.position, Vector2(maxf(back.size.x * trail, hh), hh))))
	if share > 0.0:
		HudNearby.tint(_bar_fill, health_color(share, Time.get_ticks_msec()))
		_boxes.append(draw_style_box.bind(_bar_fill, Rect2(back.position, Vector2(maxf(back.size.x * share, hh), hh))))
	# The number on the bar's end, small.
	var hp_text := str(ceili(p.hp))
	var hp_fs := int(SMALL * s)
	var htw := bold.get_string_size(hp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hp_fs).x
	_later.append(draw_string.bind(bold, Vector2(back.end.x + 6.0 * s, back.get_center().y + 4.0 * s), hp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, hp_fs, Color(1, 1, 1, 0.8)))
	# The vest and the helmet, at the bar's start.
	var gx := back.position.x - 8.0 * s
	for g: Array in [[p.helmet, p.helmet_level, "helmet"], [p.armor, p.armor_level, "vest"]]:
		if float(g[0]) <= 0.0:
			continue
		# (As tall as the gap under the slots allows, centred on the bar.)
		var side := GEAR_SIDE * s
		var box := Rect2(Vector2(gx - side, back.get_center().y - side * 0.5), Vector2(side, side))
		_draw_gear(box, String(g[2]), NetPlayer.level_of(int(g[1])), clampf(float(g[0]) / 100.0, 0.0, 1.0), s, bold)
		gx -= side + 3.0 * s
	hy += hh + 3.0 * s
	# Breath, a thin pale line, while it is not full (red when run dry).
	if p.stamina < p.cfg.fight_stamina - 0.5:
		draw_rect(Rect2(x0, hy, hw, 2.0 * s), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(x0, hy, hw * clampf(p.stamina / p.cfg.fight_stamina, 0.0, 1.0), 2.0 * s), Color("e8b4a6") if p.winded else Color("d8cf9c"))
		hy += 4.0 * s
	if l.boost > 0.0:
		var parts := 4
		var pw := (hw - (parts - 1) * 3.0 * s) / parts
		var b := clampf(l.boost / Loadout.BOOST_MAX, 0.0, 1.0) * parts
		for k in parts:
			var pr := Rect2(x0 + k * (pw + 3.0 * s), hy, pw, 3.0 * s)
			draw_rect(pr, Color(0, 0, 0, 0.45))
			draw_rect(Rect2(pr.position, Vector2(pw * clampf(b - k, 0.0, 1.0), pr.size.y)), Color("f0a53a"))
	# Low ammo / reloading, right of the crosshair (the owner, Nov 16: "the writing in the middle of
	# the screen should be on the right").
	var word := ammo_word(p.weapon)
	if not word.is_empty():
		var text := tr(word[0])
		var fs := int(18 * s)
		var ts := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		# (Close under the crosshair's right: further out it lay across a phone's buttons.)
		var wp := size * 0.5 + Vector2(36 * s, 104 * s)
		_later.append(draw_string_outline.bind(bold, wp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(5 * s), Color(0, 0, 0, 0.6)))
		_later.append(draw_string.bind(bold, wp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, word[1]))
	for d: Callable in _boxes:
		d.call()
	for d: Callable in _lines:
		d.call()
	for d: Callable in _round:
		d.call()
	for d: Callable in _pics:
		d.call()
	for d: Callable in _later:
		d.call()
	_later.clear()
	_pics.clear()
	_round.clear()
	_lines.clear()
	_boxes.clear()


## A rounded panel from the HUD's shared sheet (a flat one if the sheet is full).
static func _panel(radius: int) -> StyleBox:
	var sb: StyleBox = IconAtlas.round_box(radius)
	if sb == null:
		var flat := StyleBoxFlat.new()
		flat.set_corner_radius_all(radius)
		sb = flat
	return sb


## A disc, tinted, from the shared sheet with the pictures (part 54: a drawn circle is a draw
## call of its own on the phone).
func _dot(at: Vector2, r: float, col: Color) -> void:
	var disc := IconAtlas.disc()
	if disc == null:
		_round.append(draw_circle.bind(at, r, col))
		return
	_pics.append(draw_texture_rect.bind(disc, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col))


## A round chip: its dark disc and its rim (`w` wide, in `rim`), both from the shared sheet.
func _chip(at: Vector2, r: float, rim: Color, w: float) -> void:
	_dot(at, r, Color(0.05, 0.06, 0.07, 0.5))
	var ring := IconAtlas.ring()
	if ring == null:
		_round.append(draw_arc.bind(at, r, 0, TAU, 32, rim, w, true))
		return
	_pics.append(draw_texture_rect.bind(ring, IconAtlas.ring_rect(at, r, w * 1.2), false, rim))
