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
const CHIP := 46.0
const BOTTOM := 26.0
const HEALTH_H := 6.0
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


func _process_timed(_dt: float) -> void:
	queue_redraw()


## The scorestreak slots left of the weapons (as Call of Duty Mobile's): the UAV at 3 kills in a
## row and the mortar at 5, each a square with its picture and a bar of the kills towards it;
## amber when earned on this life.
var _streak_tex := {}
var _flash_icon: Texture2D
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
			draw_rect(r, FRAME, false, maxf(2.0 * s, 1.0))
		var icon := r.grow(-side * 0.18)
		icon.position.y -= side * 0.06
		# The owner's icons (assets/ui/icons/streak_*.png); the drawn ones if missing.
		var pic := "res://assets/ui/icons/streak_%s.png" % items[k][0]
		if ResourceLoader.exists(pic):
			if not _streak_tex.has(pic):
				_streak_tex[pic] = load(pic)
			draw_texture_rect(_streak_tex[pic], icon, false, col)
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


func tap_at(at: Vector2) -> int:
	var p: NetPlayer = session.local_player if session else null
	if p == null or not p.alive or p.loadout == null:
		return -1
	var s := size.y / 720.0
	var l := p.loadout
	var shown := shown_slots(l)
	var slot := SLOT * s
	var width := slot.x * shown.size() + GAP * s * shown.size() + CHIP * s
	var x0 := (size.x - width) * 0.5
	var y0 := size.y - (BOTTOM + HEALTH_H + 10.0) * s - slot.y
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
	var s := size.y / 720.0
	var font := UITheme.font()
	var bold := UITheme.font(true)
	var l := p.loadout
	var shown := shown_slots(l)
	var slot := SLOT * s
	var width := slot.x * shown.size() + GAP * s * shown.size() + CHIP * s
	var x0 := (size.x - width) * 0.5
	var y0 := size.y - (BOTTOM + HEALTH_H + 10.0) * s - slot.y
	# The weapon slots.
	for k in shown.size():
		var w: WeaponSim = l.weapons[shown[k]]
		var r := Rect2(Vector2(x0 + k * (slot.x + GAP * s), y0), slot)
		var held := l.held_index() == shown[k]
		draw_rect(r, Color(0.05, 0.06, 0.07, 0.62 if held else 0.42))
		if held:
			draw_rect(r, FRAME, false, maxf(2.0 * s, 1.0))
		# The weapon's picture at the right of the slot, under its name (as PUBG's slots; the owner
		# wanted it realistic); its silhouette where there is no picture.
		var pic := Rect2(r.position + Vector2(slot.x - 102.0 * s, 15.0 * s), Vector2(98, 36) * s)
		if not WeaponIcon.draw_picture(self, w.data.icon_id(), pic, 1.0 if held else 0.55):
			WeaponIcon.draw(self, w.data.icon_id(), Rect2(r.position + Vector2(slot.x - 66.0 * s, 20.0 * s), Vector2(58, 24) * s), Color(1, 1, 1, 0.8 if held else 0.45))
		var name := tr(w.data.name_key)
		draw_string(font, r.position + Vector2(8, 16) * s, name, HORIZONTAL_ALIGNMENT_LEFT, slot.x - 16.0 * s, int(13 * s), Color(1, 1, 1, 0.85 if held else 0.55))
		var mag := str(w.ammo)
		# (A left-to-right mark first: on its own "/120" has no direction, and Arabic shows it "120/".)
		var rest := "\u200E/%d" % w.reserve
		var big := int(22 * s)
		var small := int(14 * s)
		var at := r.position + Vector2(8, 40) * s
		draw_string(bold, at, mag, HORIZONTAL_ALIGNMENT_LEFT, -1, big, ammo_color(w.ammo, w.data.magazine) if held else Color(1, 1, 1, 0.6))
		at.x += bold.get_string_size(mag, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 2.0 * s
		draw_string(font, at, rest, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.7 if held else 0.45))
	_draw_streaks(Vector2(x0, y0), slot.y, s)
	# The throwable held ready: a round chip with its count, a grenade or (lit) a smoke's cloud.
	var kind: int = session.throwable() if session.has_method("throwable") else 0
	var smoke := kind == 1
	var count: int = l.flashes if kind == 2 else (l.smokes if smoke else l.grenades)
	var cc := Vector2(x0 + width - CHIP * s * 0.5, y0 + slot.y * 0.5)
	draw_circle(cc, CHIP * s * 0.42, Color(0.05, 0.06, 0.07, 0.5))
	draw_arc(cc, CHIP * s * 0.42, 0, TAU, 32, Color(1, 0.8, 0.45, 0.9) if kind > 0 else Color(1, 1, 1, 0.35), maxf(1.5 * s, 1.0), true)
	var glyph := Color(0.75, 0.78, 0.72, 0.9 if count > 0 else 0.3)
	if kind == 2:
		# The owner's stun grenade icon.
		if _flash_icon == null:
			_flash_icon = load("res://assets/ui/icons/flashbang.png")
		var side := CHIP * s * 0.5
		draw_texture_rect(_flash_icon, Rect2(cc - Vector2(side * 0.75, side * 0.6), Vector2(side, side)), false, glyph)
	elif smoke:
		for p3: Vector3 in [Vector3(-7, 0, 5), Vector3(-2, -5, 6), Vector3(3, 0, 5)]:
			draw_circle(cc + Vector2(p3.x, p3.y) * s, p3.z * s, glyph)
	else:
		draw_circle(cc + Vector2(-3, -1) * s, 7.0 * s, glyph)
	draw_string(bold, cc + Vector2(6, 14) * s, str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s), Color.WHITE)
	# The meds carried, right of the throwable (PUBG's): bandages and first-aid kits, a cross and
	# the counts.
	var mx := x0 + width + 8.0 * s
	var med := Color(0.86, 0.3, 0.28, 0.95 if l.bandages + l.kits > 0 else 0.35)
	draw_rect(Rect2(Vector2(mx + 4.0 * s, y0 + slot.y * 0.5 - 9.0 * s), Vector2(6.0 * s, 18.0 * s)), med)
	draw_rect(Rect2(Vector2(mx - 2.0 * s, y0 + slot.y * 0.5 - 3.0 * s), Vector2(18.0 * s, 6.0 * s)), med)
	draw_string(bold, Vector2(mx + 20.0 * s, y0 + slot.y * 0.5 - 2.0 * s), "%d" % l.bandages, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s), Color.WHITE)
	draw_string(bold, Vector2(mx + 20.0 * s, y0 + slot.y * 0.5 + 13.0 * s), "+%d" % l.kits, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s), Color(1, 0.75, 0.7))
	# Syringes and pills, when carried: their pictures, small, with the count.
	var sx := mx + 44.0 * s
	for pair: Array in [[112, l.syringes], [113, l.pills]]:
		if int(pair[1]) <= 0:
			continue
		var file := HudNearby.picture_file(pair[0], 1)
		if file != "":
			draw_texture_rect(load(file), Rect2(Vector2(sx, y0 + slot.y * 0.5 - 15.0 * s), Vector2(26.0, 26.0) * s), false)
		draw_string(bold, Vector2(sx + 24.0 * s, y0 + slot.y * 0.5 + 9.0 * s), "%d" % pair[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * s), Color.WHITE)
		sx += 40.0 * s
	# Healing under way: its seconds over the crosshair, and a bar filling.
	if l.heal_left > 0.0:
		var total := Loadout.use_time(l.heal_kind)
		var text := tr("hud.boosting" if l.heal_kind == "pills" else ("hud.injecting" if l.heal_kind == "syringe" else "hud.healing")) % ceili(l.heal_left)
		var fs := int(17 * s)
		var ts := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		var hp_at := size * 0.5 + Vector2(-ts.x * 0.5, 90.0 * s)
		draw_string_outline(bold, hp_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(5 * s), Color(0, 0, 0, 0.6))
		draw_string(bold, hp_at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.6, 0.95, 0.65))
		var bw := 160.0 * s
		var br := Rect2(size.x * 0.5 - bw * 0.5, hp_at.y + 8.0 * s, bw, 4.0 * s)
		draw_rect(br, Color(0, 0, 0, 0.5))
		draw_rect(Rect2(br.position, Vector2(bw * (1.0 - l.heal_left / total), br.size.y)), Color(0.6, 0.95, 0.65))
	# Health under the slots, then the vest and the helmet as thinner lines.
	var hy := y0 + slot.y + 8.0 * s
	var hw := slot.x * shown.size() + GAP * s * (shown.size() - 1)
	var bars: Array = [[p.hp / NetPlayer.MAX_HP, Color("e9e4d8"), HEALTH_H]]
	if p.armor > 0.0:
		bars.append([p.armor / 100.0, Color("7f9fb8"), 3.0])
	if p.helmet > 0.0:
		bars.append([p.helmet / 100.0, Color("a8a070"), 3.0])
	# Breath, a thin pale line, while it is not full (red when run dry).
	if p.stamina < p.cfg.fight_stamina - 0.5:
		bars.append([p.stamina / p.cfg.fight_stamina, Color("e8b4a6") if p.winded else Color("d8cf9c"), 2.0])
	# The pills' energy (PUBG's boost bar), orange.
	if l.boost > 0.0:
		bars.append([l.boost / Loadout.BOOST_MAX, Color("e8a33a"), 3.0])
	for b: Array in bars:
		var h: float = b[2] * s
		draw_rect(Rect2(x0, hy, hw, h), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(x0, hy, hw * clampf(b[0], 0.0, 1.0), h), b[1])
		hy += h + 2.0 * s
	# Low ammo / reloading, right of the crosshair (the owner, Nov 16: "the writing in the middle of
	# the screen should be on the right").
	var word := ammo_word(p.weapon)
	if not word.is_empty():
		var text := tr(word[0])
		var fs := int(18 * s)
		var ts := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		# (Close under the crosshair's right: further out it lay across a phone's buttons.)
		var wp := size * 0.5 + Vector2(36 * s, 104 * s)
		draw_string_outline(bold, wp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(5 * s), Color(0, 0, 0, 0.6))
		draw_string(bold, wp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, word[1])
