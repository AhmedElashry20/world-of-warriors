class_name HudCompass
extends Control
## A compass strip across the top of the screen: the heading the view faces in the middle, ticks
## every 5 degrees, numbers every 15, the eight winds named, fading towards the ends.

const SPAN := 120.0
const WIDTH := 440.0
const HEIGHT := 30.0
## Gunfire on the band (as CoD Mobile marks it): enemies who fired within SHOT_SHOWN ms and
## HEARD metres, a red bar at their bearing, stronger the nearer and the newer.
const SHOT_SHOWN := 2500
const HEARD := 90.0
const WINDS := {0: "compass.n", 45: "compass.ne", 90: "compass.e", 135: "compass.se", 180: "compass.s",
	225: "compass.sw", 270: "compass.w", 315: "compass.nw"}

var session: Node
## Set by RangeHud while the whole map is open.
var under_map := false
## How lost the player is (SkyNav.lost, set by the HUD): the band fades out with it.
var lost := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	custom_minimum_size = Vector2(WIDTH, HEIGHT + 18.0)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = 6.0
	offset_bottom = 6.0 + HEIGHT + 18.0


## Degrees clockwise from north (-Z) that a camera with this basis faces.
static func heading(basis: Basis) -> float:
	var f := -basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func _process(_dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(_dt)
	FrameCost.add("compass", frame_t0)


func _process_timed(_dt: float) -> void:
	var p: Node = session.local_player if session else null
	# (Away while the whole map is open: half of it lay under the map's bar, and the map has north.)
	visible = p != null and p.alive and p.camera != null and lost < 0.99 and not under_map
	if not visible:
		return
	modulate.a = 1.0 - lost
	queue_redraw()


## Red bars along the band's foot at the bearing of each enemy heard firing; one beyond the band's
## span shows as a red wedge at that edge.
func _draw_gunfire(p: Node, h: float, mid: float, per_deg: float) -> void:
	var tdm: TdmMatch = session.get("tdm")
	var me: int = session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1
	var seen: Dictionary = session.get("shot_seen") if session.get("shot_seen") != null else {}
	var now := Time.get_ticks_msec()
	for id in session.players:
		var o: Node = session.players[id]
		if o == p or not o.alive:
			continue
		if tdm and not tdm.enemies(me, id):
			continue
		var age := now - int(seen.get(id, -100000))
		var to: Vector3 = o.global_position - p.global_position
		var dist := Vector2(to.x, to.z).length()
		if age > SHOT_SHOWN or dist > HEARD:
			continue
		var strength := (1.0 - float(age) / SHOT_SHOWN) * clampf(1.2 - dist / HEARD, 0.35, 1.0)
		var col := Color(1.0, 0.22, 0.15, 0.95 * strength)
		var off := gunfire_offset(h, Vector2(to.x, to.z))
		if absf(off) <= SPAN * 0.5:
			var x := mid + off * per_deg
			draw_rect(Rect2(x - 9, HEIGHT - 5, 18, 5), col)
		else:
			var side := signf(off)
			var ex := mid + side * (WIDTH * 0.5 - 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(ex, HEIGHT * 0.5), Vector2(ex - side * 12, 4), Vector2(ex - side * 12, HEIGHT - 4)]), col)


## How far off the heading `h` (degrees) a sound from offset `to` (x east, y south) is, -180..180.
static func gunfire_offset(h: float, to: Vector2) -> float:
	return wrapf(rad_to_deg(atan2(to.x, -to.y)) - h, -180.0, 180.0)


func _draw() -> void:
	var p: Node = session.local_player
	if p == null or p.camera == null:
		return
	var h := heading(p.camera.global_basis)
	var font := get_theme_default_font()
	var mid := WIDTH * 0.5
	var per_deg := WIDTH / SPAN
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), Color(0, 0, 0, 0.22))
	var first := int(ceil((h - SPAN * 0.5) / 5.0)) * 5
	var deg := first
	# The ticks first, the letters and numbers after: a line between two words broke the batch
	# (each word its own draw call, 20 for the band before 2026-12-12). The ticks are thin rects
	# (part 57), going down with the band behind them and the gunfire marks.
	var words: Array = []
	while deg <= h + SPAN * 0.5:
		var x := mid + (deg - h) * per_deg
		var a := clampf(1.0 - absf(x - mid) / mid, 0.0, 1.0)
		a = a * a * (3.0 - 2.0 * a)
		var d := posmod(deg, 360)
		var col := Color(1, 1, 1, 0.9 * a)
		if d % 45 == 0:
			draw_rect(Rect2(x - 1.0, 2, 2.0, 10), col)
			var text := tr(WINDS[d])
			var size := 15 if d % 90 == 0 else 12
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var c := Color(1.0, 0.82, 0.45, a) if d == 0 else col
			words.append([Vector2(x - w * 0.5, 27), text, size, c])
		elif d % 15 == 0:
			draw_rect(Rect2(x - 0.75, 2, 1.5, 7), col)
			var num := Loc.num(d)
			var w := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			words.append([Vector2(x - w * 0.5, 25), num, 11, Color(1, 1, 1, 0.6 * a)])
		else:
			draw_rect(Rect2(x - 0.5, 2, 1.0, 4), Color(1, 1, 1, 0.5 * a))
		deg += 5
	# Objectives on the band at their bearing: Domination's flags (the holders' colours) and an
	# operation's supply drop (red).
	var marks: Array = []
	var d: Domination = session.get("dom")
	var tdm: TdmMatch = session.get("tdm")
	var mine := tdm.team_of(session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1) if tdm else 0
	if d:
		for i in 3:
			var owner: int = d.flags[i][2]
			marks.append([d.position(i), Domination.LETTERS[i], Color(0.92, 0.92, 0.9) if owner < 0 else (Color("5aa0d8") if owner == mine else Color("d0614b"))])
	var hp: Hardpoint = session.get("hardpoint")
	if hp:
		var hc := Color(0.92, 0.92, 0.9)
		if hp.holder == 0 or hp.holder == 1:
			hc = Color("5aa0d8") if hp.holder == mine else Color("d0614b")
		elif hp.holder == Hardpoint.CONTESTED:
			hc = Color(1.0, 0.8, 0.3)
		marks.append([hp.position(), "◎", hc])
	var drop: Vector3 = session.get("airdrop_at") if session.get("airdrop_at") != null else Vector3.INF
	if drop != Vector3.INF:
		marks.append([Vector2(drop.x, drop.z), "■", Color(0.9, 0.2, 0.15)])
	# The wanted, on the band while their last showing lasts (red, or gold for a teammate).
	var wid: int = session.get("wanted_id") if session.get("wanted_id") != null else 0
	var me_id := session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1
	if wid != 0 and wid != me_id and int(session.wanted_seen) + int(Bounty.SHOWN * 1000.0) > Time.get_ticks_msec():
		var wa: Vector3 = session.wanted_at
		marks.append([Vector2(wa.x, wa.z), "◆", Color(0.91, 0.72, 0.29) if tdm and not tdm.enemies(me_id, wid) else Color(1.0, 0.22, 0.15)])
	for mk: Array in marks:
		var to: Vector2 = (mk[0] as Vector2) - Vector2(p.global_position.x, p.global_position.z)
		var bearing := rad_to_deg(atan2(to.x, -to.y))
		var off := wrapf(bearing - h, -180.0, 180.0)
		if absf(off) > SPAN * 0.5:
			continue
		var mx := mid + off * per_deg
		var tw := font.get_string_size(mk[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		words.append([Vector2(mx - tw * 0.5, HEIGHT - 4), mk[1], 14, mk[2]])
	# The player's own map marker: a pin at its bearing (at the band's edge when behind), the
	# distance under it.
	var wp: Vector3 = session.get("waypoint") if session.get("waypoint") != null else Vector3.INF
	var pin_at := Vector2.INF
	if wp != Vector3.INF:
		var to_w := Vector2(wp.x - p.global_position.x, wp.z - p.global_position.z)
		var off_w := wrapf(rad_to_deg(atan2(to_w.x, -to_w.y)) - h, -180.0, 180.0)
		var wx := mid + clampf(off_w, -SPAN * 0.5, SPAN * 0.5) * per_deg
		pin_at = Vector2(wx, HEIGHT - 2)
		var dl := tr("hud.metres").replace("%d", Loc.num(roundi(to_w.length())))
		var dw := font.get_string_size(dl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		words.append([Vector2(wx - dw * 0.5, HEIGHT + 31), dl, 11, HudMinimap.WAYPOINT])
	_draw_gunfire(p, h, mid, per_deg)
	# The heading itself, under a marker in the middle.
	# The pin, beside the marker: both pictures from the HUD's sheet, after the gunfire's rects
	# (part 58).
	if pin_at != Vector2.INF:
		HudMinimap.draw_pin(self, pin_at, 5.5, HudMinimap.WAYPOINT)
	# (From the HUD's sheet, part 57: the polygon was a draw call of its own on the phone.)
	var tri := IconAtlas.tri()
	if tri:
		draw_texture_rect(tri, Rect2(mid - 6, HEIGHT + 1, 12, 6), false, Color(1.0, 0.82, 0.45))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(mid - 6, HEIGHT + 7), Vector2(mid + 6, HEIGHT + 7), Vector2(mid, HEIGHT + 1)]), Color(1.0, 0.82, 0.45))
	var hd := Loc.num(roundi(h) % 360)
	var hw := font.get_string_size(hd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	words.append([Vector2(mid - hw * 0.5, HEIGHT + 19), hd, 12, Color(1, 1, 1, 0.85)])
	# Every word last, each size's together (part 51: the band's 15, 12 and 11 took turns, one
	# draw call per switch).
	for size: int in sizes_of(words):
		for wd: Array in words:
			if wd[2] == size:
				draw_string(font, wd[0], wd[1], HORIZONTAL_ALIGNMENT_LEFT, -1, wd[2], wd[3])


## The text sizes in `words` ([at, text, size, colour] each), in the order each first appears.
static func sizes_of(words: Array) -> Array:
	var out := []
	for wd: Array in words:
		if not out.has(wd[2]):
			out.append(wd[2])
	return out
