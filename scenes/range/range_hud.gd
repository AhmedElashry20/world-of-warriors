class_name RangeHud
extends CanvasLayer
## Range overlay: dynamic crosshair, hit markers, ammo, health, damage flash, death and kill
## notices, connection status, ping and frame rate, plus a pause panel that frees the mouse.
## Presentation only; it never changes game state except leaving the range.

const MESSAGE_TIME := 5.0
const MULTI_KILL_MS := 4000
## Seconds the damage direction arc stays.
const HURT_ARC_TIME := 1.6
## Aim at which the scope view takes over from the rifle (Viewmodel.aim_shown).
const SCOPE_IN := 0.85
## Seconds the district's name shows when a city map first appears.
## The line of controls along the bottom.
var _hint: Label
## How long the keys' help line shows after the match starts, and how long it takes to fade.
const HINT_TIME := 60.0
const HINT_FADE := 1.5
var _hint_t := 0.0
## Red at the screen edges: stronger with each hit, and a slow pulse while health is low.
const VIGNETTE := """
shader_type canvas_item;
uniform float strength = 0.0;
// Outside a combat operation's circle: the edges go blue instead.
uniform float outside = 0.0;
// Always: the lens's soft dark edge, as film and the console shooters show it.
uniform float lens = 0.3;
// A hit's flash, gathered on the side it came from (`side`: the screen's direction to the
// shooter, zero for no side); `strength` is the even part (low health, bleeding).
uniform float hit = 0.0;
uniform vec2 side = vec2(0.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p * vec2(1.0, 0.85));
	float edge = smoothstep(0.45, 1.3, r);
	float toward = length(side) > 0.0 ? max(dot(normalize(p + vec2(0.0001)), side), 0.0) : 0.6;
	float flash = hit * mix(0.25, 1.0, toward * toward);
	vec4 hurt = vec4(0.5, 0.0, 0.0, edge * clamp(max(strength, flash), 0.0, 0.9));
	vec4 zone = vec4(0.15, 0.35, 0.9, edge * outside * 0.75);
	vec4 top = hurt.a >= zone.a ? hurt : zone;
	float dark = smoothstep(0.6, 1.45, r) * lens;
	COLOR = vec4(top.rgb * top.a / max(top.a + dark * (1.0 - top.a), 0.001), top.a + dark * (1.0 - top.a));
}
"""

var session: Node

var _info: Label
var _ammo: Label
var _reserve: Label
var _state: Label
var _hp_bar: ProgressBar
var _armor_bar: ProgressBar
var _helmet_bar: ProgressBar
var _minimap: HudMinimap
var _map_frame: HudMapFrame
## The HUD under the backpack: not drawn while the backpack covers it (as PUBG's inventory).
var _root: Control
var _weapon_bar: HudWeaponBar
var _bag: HudBackpack
var _white: ColorRect
var _center: Label
## The panel under _center (shown while it has words).
var _center_box: PanelContainer
var _center_tone := "-"
var _pause: Control
var _pause_box: VBoxContainer
var _pause_scroll: ScrollContainer
var _match_hud: MatchHud
## The match menu's line that the match waited (AppPause), and its way to the other people.
var _waited: Label
var _people: Button
const PAUSE_DIM := Color(0.0, 0.0, 0.0, 0.55)
var _crosshair: Control
var _refresh := 0.0
var _hit_t := 0.0
var _hit_head := false
var _hit_kill := false
## Kills in a row since the last death, kills within MULTI_KILL_MS of each other, and the last.
var _streak := 0
var _multi := 0
var _last_kill := -100000
var _damage_t := 0.0
## How strong the last hit's red flash is (0.4 a graze .. 0.95).
var _damage_hit := 0.85
## 0..1: how far the view has closed in since the local player died (DEATH_CLOSE).
var _dead_t := 0.0
const DEATH_CLOSE := 0.6
var _last_hp := NetPlayer.MAX_HP
var _notice_t := 0.0
var _vignette: ShaderMaterial
var _edge: ColorRect
## How much the screen shows being outside the circle (eased 0..1).
var _outside_t := 0.0
var _pulse := 0.0
## Seconds the view stays narrowed after a near miss (suppressed()), and how long that lasts.
const SUPPRESS_TIME := 1.6
var _suppress_t := 0.0


## A bullet cracked past the local player's head: the view narrows for a moment (as Call of
## Duty's and Arma's suppression; presentation only, nothing in the rules).
func suppressed() -> void:
	_suppress_t = SUPPRESS_TIME
var _prompt: Label
## The hurt leg's note.
var _wound: Label
var _breath: Label  # (through a scope: how to steady it, steadied, out of breath)
## A real city district: its name shown for a while when it first appears, and the map data's
## credits in the pause panel (the data's licence asks for them where the map is seen).
var _place: CornerCaption
## A short message under the place title (such as the graphics being lowered), faded out.
var _message: Label
## The messages' and wound notes' panels (PUBG's notices: dark glass, a band in the tone's colour).
var _message_box: PanelContainer
var _wound_box: PanelContainer
var _message_t := 0.0
## The notice is one said again and again while it holds (the server not answering): kept at full
## between sayings, not faded in afresh each half second (it blinked: the QA pass, Dec 21).
var _message_held := false
var _place_t := -1.0
var _credits: Label
## The map credits' size in the pause panel (px).
const CREDITS_FS := 11
var _results := false
## The name of where the player is, under the minimap (CityMap.place_name), faded in on a change.
var _where: Label
var _where_name := ""
var _where_t := 0.0


var _notice_pad: Control
var _perf: HudPerf
var _ping: HudPing
## The corner where the messages and the wound notes are (_place_notes).
var _notes: VBoxContainer
## The list of things in reach on the phone, which the notes keep clear of.
var _nearby: Control
## The notes' width this frame (0: the usual), set by _place_notes.
var _notes_w := 0.0


func _ready() -> void:
	var root := Control.new()
	_root = root
	root.theme = UITheme.get_theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(root))

	var edge := ColorRect.new()
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VIGNETTE
	_vignette = ShaderMaterial.new()
	_vignette.shader = sh
	edge.material = _vignette
	_edge = edge
	root.add_child(UIKit.full_rect(edge))

	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_overlay)
	root.add_child(UIKit.full_rect(_crosshair))

	var m := UIKit.margin(20, 16)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(UIKit.full_rect(m))
	var col := UIKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	_info = UIKit.label("", &"Caption", false)
	_info.add_theme_font_size_override("font_size", 11)
	_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	_info.add_theme_constant_override("outline_size", 3)
	col.add_child(_info)
	# The notices on the right of the screen, ending at the minimap's left edge, not across its
	# middle (the owner, Nov 16: "the writing in the middle of the screen should be on the right").
	# (Its row laid out left to right whatever the language: the right is the screen's.)
	_center = UIKit.label("", &"Heading", false)
	_center.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_center.add_theme_font_size_override("font_size", 20)
	# Upper third, clear of the crosshair and hit markers.
	_center.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_center.add_theme_constant_override("line_spacing", 0)
	_center.custom_minimum_size.y = 0
	var gap := Control.new()
	gap.custom_minimum_size.y = 190
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	var notice_row := HBoxContainer.new()
	notice_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	notice_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(notice_row)
	# On the notices' dark glass with a band in its tone (knocked, out, outside the circle in red),
	# as the notices beside the minimap; the bare big words were hard to read over sunlit walls.
	_center.size_flags_horizontal = Control.SIZE_SHRINK_END
	_center.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_center.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_center_box = note_box(_center, "")
	_center_box.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_center_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_center_box.visible = false
	notice_row.add_child(_center_box)
	_notice_pad = Control.new()
	_notice_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice_pad.custom_minimum_size.x = 300
	notice_row.add_child(_notice_pad)
	var bottom := UIKit.hbox(16)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bottom)
	# Health (start side) and ammo (end side); both stay left-to-right digits.
	var hp_box := UIKit.vbox(4)
	hp_box.custom_minimum_size.x = 220
	bottom.add_child(hp_box)
	hp_box.add_child(UIKit.label("range.health", &"Caption"))
	_hp_bar = UIKit.bar(Color("d9d2c3"), 10.0, NetPlayer.MAX_HP)
	hp_box.add_child(_hp_bar)
	# The vest's condition under it, while one is worn.
	_armor_bar = UIKit.bar(Color("7f9fb8"), 5.0, 100.0)
	_armor_bar.visible = false
	hp_box.add_child(_armor_bar)
	# And the helmet's.
	_helmet_bar = UIKit.bar(Color("a8a070"), 5.0, 100.0)
	_helmet_bar.visible = false
	hp_box.add_child(_helmet_bar)
	var hint := UIKit.label("range.hint", &"Caption")
	_hint = hint
	# (The keys mean nothing on a phone: the on-screen buttons stand in for them.)
	hint.visible = not TouchControls.wanted()
	# A dark edge so the pale text still reads over sunlit sand.
	hint.add_theme_constant_override("outline_size", 4)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# Two lines rather than running off the screen.
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 200
	# Not in this row (it ran over the weapon slots): in the bottom-left corner, placed each frame
	# in _place_hint, and only for the first HINT_TIME seconds (the owner: the help line for the
	# first minute only, never over the weapons; Nov 27: "in the corner, not the middle").
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(spacer)
	# On a phone, health and ammo sit together at the bottom middle, between the stick and the
	# buttons (as the phone shooters put them), not under the buttons at the corners.
	if TouchControls.wanted():
		bottom.alignment = BoxContainer.ALIGNMENT_CENTER
		hp_box.custom_minimum_size.x = 170
	var ammo_box := UIKit.vbox(0)
	bottom.add_child(ammo_box)
	_state = UIKit.label("", &"Caption", false)
	ammo_box.add_child(_state)
	var ammo_row := UIKit.hbox(6)
	ammo_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	ammo_box.add_child(ammo_row)
	_ammo = UIKit.label("30", &"Title", false)
	_ammo.add_theme_font_size_override("font_size", 44)
	ammo_row.add_child(_ammo)
	_reserve = UIKit.label("/ 120", &"Caption", false)
	_reserve.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_row.add_child(_reserve)
	# The weapons, ammo and health are drawn at the bottom middle instead (HudWeaponBar, as the
	# phone shooters lay them out); these stay for their values only.
	hp_box.visible = false
	ammo_box.visible = false
	var weapon_bar := HudWeaponBar.new()
	weapon_bar.session = session
	_weapon_bar = weapon_bar
	root.add_child(UIKit.full_rect(weapon_bar))
	root.add_child(_hint)

	_pause = UIKit.full_rect(UIKit.margin(0))
	_pause.visible = false
	# (It still answers while the match waits for its player, AppPause.)
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_pause)
	# The game dimmed behind it (as PUBG Mobile's menus over a match): the HUD and the teammates'
	# names stayed bright around the panel and over it.
	var dim := ColorRect.new()
	dim.color = PAUSE_DIM
	_pause.add_child(dim)
	var center := CenterContainer.new()
	_pause.add_child(center)
	var panel := UIKit.panel()
	center.add_child(panel)
	# (In a scroll as tall as the screen allows: on a phone the list ran off it.)
	var page := UIKit.vbox(10)
	panel.add_child(page)
	var box := UIKit.vbox(10)
	box.custom_minimum_size.x = 340
	var in_range: bool = session.get("map_name") == "range"
	box.add_child(UIKit.label("range.title" if in_range else "range.match_menu", &"Heading"))
	_waited = UIKit.label("range.waited", &"Caption")
	_waited.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waited.visible = false
	box.add_child(_waited)
	box.add_child(UIKit.button("range.resume", func() -> void: _set_paused(false), &"Primary"))
	# The other people in the match: silence or report one (shown when there are any).
	_people = UIKit.button("players.title", func() -> void:
		box.get_parent().visible = false
		var list := PlayersPanel.new()
		list.session = session
		list.name_of = _match_hud.display_name
		var sc := SettingsPanel.in_scroll(list, minf(get_viewport().get_visible_rect().size.y * 0.8, 420.0))
		sc.custom_minimum_size.x = 640
		page.add_child(sc)
		list.closed.connect(func() -> void:
			sc.queue_free()
			box.get_parent().visible = true), &"Ghost")
	box.add_child(_people)
	# The settings in the match too, the same panel as the lobby's; back comes back here.
	box.add_child(UIKit.button("menu.settings", func() -> void:
		box.get_parent().visible = false
		var s := SettingsPanel.new()
		var sc := SettingsPanel.in_scroll(s, get_viewport().get_visible_rect().size.y * 0.8)
		# (Wide enough for the four categories with their pictures: the last was cut at 520.)
		sc.custom_minimum_size.x = 640
		page.add_child(sc)
		s.closed.connect(func() -> void:
			sc.queue_free()
			box.get_parent().visible = true), &"Ghost"))
	# Leaving: plain to see, in red (the owner looked for it).
	var leave := UIKit.button("range.leave" if in_range else "range.leave_match", func() -> void: session.leave(), &"Primary")
	leave.self_modulate = Color(1.0, 0.45, 0.4)
	box.add_child(leave)
	# (No list of weapons here any more, the owner, Dec 12: "what use is it". Guns come from the
	# ground and the loadout.)
	# The map's credits small and quiet at the panel's foot (the licence asks for them where the
	# map is seen; at the caption's size they took four big lines under the buttons).
	_credits = UIKit.label("", &"Caption", false)
	_credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_credits.add_theme_font_size_override("font_size", CREDITS_FS)
	_credits.modulate = Color(1, 1, 1, 0.5)
	_credits.visible = false
	box.add_child(_credits)
	_pause_box = box
	_pause_scroll = SettingsPanel.in_scroll(box, minf(get_viewport().get_visible_rect().size.y * 0.85, 440.0))
	page.add_child(_pause_scroll)
	# "Pick up" when a weapon on the ground is in reach.
	_prompt = UIKit.label("", &"Body", false)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.offset_top = 70
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_prompt.add_theme_constant_override("outline_size", 6)
	root.add_child(_prompt)
	_breath = UIKit.label("", &"Caption", false)
	_breath.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_breath.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_breath.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_breath.offset_top = 150
	_breath.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_breath.add_theme_constant_override("outline_size", 5)
	root.add_child(_breath)
	# A wound: what it is and what mends it, in red, in the corner with the messages (it was over
	# the weapon bar in the middle).
	_wound = UIKit.label("", &"Caption", false)
	_wound.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_wound.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_wound.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wound.add_theme_color_override("font_color", Color(1.0, 0.5, 0.42))
	_wound.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_wound.add_theme_constant_override("outline_size", 5)
	_wound_box = note_box(_wound, "warn")
	_wound_box.visible = false
	# PUBG's "nearby" list on the phone: tap what to take.
	var nearby := HudNearby.new()
	nearby.session = session
	root.add_child(nearby)
	_nearby = nearby
	# The district's name on arrival: a caption in the bottom corner on the start side (it was big
	# in the middle at the top: the owner wanted it smaller, in a corner).
	_place = CornerCaption.new()
	_place.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_place.offset_left = 32
	_place.offset_bottom = -300
	_place.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_place)
	# The messages (the falcon's, the haboob's, a streak...) and the wound notes, in the top-right
	# corner under the minimap, a narrow block whose lines wrap (they lay across the middle of the
	# screen: the owner, Nov 16, then Nov 27: "in the corner, not the middle"); placed each frame
	# by _place_notes.
	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.add_theme_constant_override("separation", 6)
	root.add_child(_notes)
	_message = UIKit.label("", &"Caption", false)
	_message.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_message.add_theme_constant_override("outline_size", 6)
	_message_box = note_box(_message, "")
	_message_box.modulate.a = 0.0
	_notes.add_child(_message_box)
	var compass := HudCompass.new()
	compass.session = session
	root.add_child(compass)
	_compass = compass
	# The performance box (Settings.perf_stats), over everything else in its corner.
	_perf = HudPerf.new()
	root.add_child(_perf)
	# The ping beside it (Settings.ping_shown): signal bars and ms, as PUBG Mobile.
	_ping = HudPing.new()
	_ping.session = session
	_ping.perf = _perf
	root.add_child(_ping)
	# After a fall: the teammate watched, or who did it (HudWatch).
	var watch := HudWatch.new()
	watch.session = session
	root.add_child(watch)
	var minimap := HudMinimap.new()
	minimap.session = session
	# The whole map's frame (the game dimmed, the bar over it), under the map itself.
	_map_frame = HudMapFrame.new()
	_map_frame.session = session
	_map_frame.minimap = minimap
	root.add_child(_map_frame)
	root.add_child(minimap)
	_minimap = minimap
	_where = UIKit.label("", &"Caption", false)
	_where.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_where.add_theme_constant_override("outline_size", 5)
	_where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_where.clip_text = true
	_where.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# On a dark strip along the minimap's foot (under it, it ran into the phone's aim button).
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(0, 0, 0, 0.55)
	strip.content_margin_left = 4
	strip.content_margin_right = 4
	_where.add_theme_stylebox_override("normal", strip)
	root.add_child(_where)
	var match_hud := MatchHud.new()
	match_hud.session = session
	_match_hud = match_hud
	root.add_child(UIKit.full_rect(match_hud))
	var story_hud := StoryHud.new()
	story_hud.session = session
	root.add_child(UIKit.full_rect(story_hud))
	var drill_hud := DrillHud.new()
	drill_hud.session = session
	root.add_child(UIKit.full_rect(drill_hud))
	var coach := CoachView.new()
	coach.session = session
	root.add_child(UIKit.full_rect(coach))
	_set_paused(false)
	session.hit_confirmed.connect(_on_hit)
	session.tag_taken.connect(func(confirmed: bool) -> void:
		_popup(tr("range.kill_confirmed") if confirmed else tr("range.kill_denied")))
	session.uav_started.connect(func(team: int) -> void:
		var tdm: TdmMatch = session.get("tdm")
		var mine: int = tdm.team_of(session.my_id()) if tdm else -1
		message(tr("range.uav_ours") if team == mine else tr("range.uav_theirs"), "good" if team == mine else "warn"))
	session.falcon_released.connect(_on_falcon)
	session.compass_found.connect(func() -> void: message(tr("range.compass_found"), "good"))
	session.caravan_changed.connect(func(state: int) -> void:
		if state == CaravanSim.State.MOVING:
			message(tr("range.caravan_out"))
		elif state == CaravanSim.State.ARRIVED:
			message(tr("range.caravan_arrived")))
	session.caravan_news.connect(func(kind: String, who: int) -> void:
		var me: int = session.my_id()
		if kind == "raided":
			message(tr("range.caravan_you_raided") if who == me else Loc.fmt("range.caravan_raided", {"name": _name_of(who)}), "good" if who == me else ""))
	session.caravan_paid_here.connect(func(kind: String, xp: int) -> void:
		message(Loc.fmt("range.caravan_paid_" + kind, {"xp": xp}), "good"))
	session.haboob_changed.connect(func(on: bool) -> void:
		if on:
			message(tr("range.haboob_coming"), "warn"))
	session.red_zone_started.connect(func() -> void: message(tr("range.red_zone"), "warn"))
	session.mosque_closed.connect(func() -> void: message(tr("range.mosque_closed")))
	session.mortar_called.connect(func(team: int) -> void:
		var tdm: TdmMatch = session.get("tdm")
		var mine: int = tdm.team_of(session.my_id()) if tdm else -1
		message(tr("range.mortar_ours") if team == mine else tr("range.mortar_theirs"), "good" if team == mine else "warn"))
	session.primary_chosen.connect(_on_primary)
	# Blinded by a stun grenade: white over everything (the pause panel stays above it).
	_white = ColorRect.new()
	_white.color = Color(1, 1, 1, 0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.visible = false
	root.add_child(UIKit.full_rect(_white))
	root.move_child(_white, _pause.get_index() if _pause.get_parent() == root else root.get_child_count() - 1)


## The district's name once the map is there, in a corner caption (CornerCaption: typed, held,
## faded); its credits kept in the pause panel.
func _show_place(dt: float) -> void:
	var city := session.get("map") as CityMap
	if city == null:
		return
	if _place_t < 0.0:
		var arabic := TranslationServer.get_locale().begins_with("ar")
		# (A story mission's own card says where it is, in the same corner.)
		if session.get("story_view") != null:
			_place_t = 0.0
			_credits.text = Loc.fmt("range.map_credits", {"credits": "\n".join(_credit_lines(city.data.get("credits", [])))})
			_credits.visible = true
			return
		# (the city as the name, the district under it: "الرياض" / "الديرة")
		var parts := city.title(arabic).split(" — ")
		var chapter := int(session.get("war_chapter")) if session.get("war_chapter") != null else 0
		if chapter > 0:
			# The war: the chapter's card on arrival (its number and name, where, the objective).
			_place.play(war_lines(chapter, city.title(arabic).replace(" — ", "، ")))
		else:
			_place.play([parts[0], parts[1] if parts.size() > 1 else "", tr("range.place_caption")])
		_credits.text = Loc.fmt("range.map_credits", {"credits": "\n".join(_credit_lines(city.data.get("credits", [])))})
		_credits.visible = true
		_place_t = 0.0
	# Not over the pause panel.
	_place.suppressed = _pause.visible
	# On a phone beside the small map: where it was, it lay over the aim button (over the left fire
	# button in English) for its first seconds.
	if session.touch and _place.visible and _minimap and not _minimap.full:
		var at := _minimap.get_global_rect()
		_place.global_position = Vector2(at.position.x - _place.size.x - 14.0, at.position.y)


## The corner card on arriving in a war chapter: "الفصل التالت · قلب السوق", where, and the
## objective ("الهدف: ...").
static func war_lines(chapter: int, where: String) -> Array:
	return [TranslationServer.translate(WarCampaign.title_key(chapter)), where,
		TranslationServer.translate("war.goal_label") + ": " + TranslationServer.translate(WarBriefCard.goal_key(chapter))]


## What a pickup is called in the prompt: its item name, or for any weapon only "the weapon" (no
## weapon names anywhere: the owner, Dec 12).
## The maps' credits in the player's language (the licences' names and the sources' own names
## stay as they are written).
func _credit_lines(lines: Array) -> Array:
	var out := []
	for l: String in lines:
		if l.contains("OpenStreetMap"):
			out.append(tr("credit.osm"))
		elif l.contains("Microsoft"):
			out.append(tr("credit.footprints"))
		else:
			out.append(l)
	return out


func _pickup_word(kind: int) -> String:
	var key: String = session.pickup_name_key(kind)
	return "item.weapon" if key.begins_with("weapon.") else key


func _on_primary(index: int, now: bool) -> void:
	# (No weapon names: the bar shows its picture now; for the next life, a line.)
	if now:
		return
	_center.text = tr("range.next_primary")
	_notice_t = 2.0


func _on_hit(head: bool, killed: bool) -> void:
	# (A kill's mark stays while the last rounds of the same burst go into the body.)
	if killed or not _hit_kill or _hit_t < 0.3:
		_hit_t = HitMark.LIFE[HitMark.kind_of(head, killed)]
		_hit_head = head
		_hit_kill = killed
	Haptics.play("kill" if killed else ("head" if head else "hit"))
	if killed and session.local_player:
		session.local_player.kill_beat()
	session.ui_sound("kill" if killed else ("hit_head" if head else "hit_body"), -1.0 if killed else -3.0)
	if killed:
		# In a match the kill banner under the crosshair says it, with whom (MatchHud, part 47).
		if session.get("tdm") == null:
			_center.text = tr("range.kill")
			_notice_t = 1.2
		# Call of Duty's score popups and streak calls.
		var now := Time.get_ticks_msec()
		_streak += 1
		_multi = _multi + 1 if now - _last_kill < MULTI_KILL_MS else 1
		_last_kill = now
		_popup("+%d" % (150 if head else 100) + ("  " + tr("range.headshot") if head else ""))
		if _multi >= 2:
			message(tr("range.double_kill") if _multi == 2 else Loc.fmt("range.multi_kill", {"n": _multi}), "good")
		elif _streak >= 3:
			message(Loc.fmt("range.streak", {"n": _streak}), "good")


## Screen pixels to one of the marks' design pixels: by the screen's height, a little larger under
## thumbs (a phone's screen is a hand across).
static func mark_scale(height: float) -> float:
	return maxf(height / 720.0, 0.75) * (1.2 if DisplayServer.is_touchscreen_available() else 1.0)


## A score popup just under the crosshair that rises and fades.
func _popup(text: String) -> void:
	var l := UIKit.label(text, &"Title", false)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# ("+100", not "100+", in Arabic too.)
	l.text_direction = Control.TEXT_DIRECTION_LTR
	add_child(l)
	l.size = Vector2(320, 30)
	l.position = get_viewport().get_visible_rect().size * 0.5 + Vector2(-160, 34)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 40.0, 1.1)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.1).set_delay(0.5)
	tw.tween_callback(l.queue_free)


## Shows `text` in the notices' corner for a few seconds, on a panel whose band and words take
## the tone's colour: "warn" (danger near you: red), "good" (yours: gold), "" (news: white).
func message(text: String, tone := "") -> void:
	_message.text = text
	_message_t = MESSAGE_TIME
	_message_held = false
	_tone_box(_message_box, tone)
	_fit_note(_message)


## Notice tones (PUBG's notices: a red band for danger, gold for your own feats).
const TONES := {"warn": Color("ee4b3c"), "good": Color("e8b13a"), "": Color(1, 1, 1, 0.55)}
const NOTE_PAD := Vector2(12, 6)
const NOTE_BAND := 3


## The panel a notice sits on: dark glass, rounded, a band in the tone's colour on the right (the
## words are right-aligned, both in Arabic and English), hugging its words.
static func note_box(label: Label, tone: String) -> PanelContainer:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_SHRINK_END
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.05, 0.62)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = NOTE_PAD.x
	sb.content_margin_right = NOTE_PAD.x + NOTE_BAND
	sb.content_margin_top = NOTE_PAD.y
	sb.content_margin_bottom = NOTE_PAD.y
	box.add_theme_stylebox_override("panel", sb)
	if label.get_parent():
		label.get_parent().remove_child(label)
	box.add_child(label)
	_tone_box(box, tone)
	return box


static func _tone_box(box: PanelContainer, tone: String) -> void:
	var sb := box.get_theme_stylebox("panel") as StyleBoxFlat
	var col: Color = TONES.get(tone, TONES[""])
	sb.border_width_right = NOTE_BAND
	sb.border_color = col
	var label := box.get_child(0) as Label
	label.add_theme_color_override("font_color", Color(1, 1, 1) if tone == "" else col.lerp(Color.WHITE, 0.35))


## The tone of the big notice for player `p` with `text` on it: red while down, knocked or
## outside the circle; gold for a kill; plain otherwise.
static func center_tone(p: NetPlayer, text: String, outside: bool) -> String:
	if p != null and (not p.alive or p.knocked or outside):
		return "warn"
	return "good" if text == TranslationServer.translate("range.kill") else ""


func _show_center(p: NetPlayer) -> void:
	if _center_box == null:
		return
	_center_box.visible = _center.text != ""
	if not _center_box.visible:
		return
	var tone := center_tone(p, _center.text, _outside_t > 0.5)
	if tone != _center_tone:
		_center_tone = tone
		_tone_box(_center_box, tone)
	if _center.get_meta("fit_for", "") != _center.text:
		_center.set_meta("fit_for", _center.text)
		_fit_note(_center)


## A notice's width: its words' if they fit on one line, else the corner's (then they wrap).
func _fit_note(label: Label) -> void:
	var view := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	var s := view.y / 720.0
	var most := minf(NOTES_WIDTH * s, view.x * 0.3)
	if _notes_w > 0.0:
		most = minf(most, _notes_w)
	most -= NOTE_PAD.x * 2.0 + NOTE_BAND
	label.custom_minimum_size.x = note_width(label, most)


static func note_width(label: Label, most: float) -> float:
	var font := label.get_theme_font("font")
	var fs := label.get_theme_font_size("font_size")
	var widest := 0.0
	for line in label.text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return minf(ceilf(widest) + 2.0, most)


## Down: who killed you, with what, from how far, and the health they have left (as Call of
## Duty's death screen shows).
func _killer_card(p: NetPlayer) -> String:
	var kid: int = session.get("killed_by")
	if kid == 0 or not session.players.has(kid):
		return ""
	var k: NetPlayer = session.players[kid]
	if session.get("killed_by_mortar"):
		return Loc.fmt("range.killed_by_mortar", {"name": _name_of(kid), "m": roundi(k.global_position.distance_to(p.global_position))})
	return Loc.fmt("range.killed_by", {"name": _name_of(kid), "m": roundi(k.global_position.distance_to(p.global_position)), "hp": roundi(k.hp)})


## Next to a knocked-down teammate: what to do, or how far the revive has got.
func _reviving(p: NetPlayer) -> String:
	var tdm: TdmMatch = session.get("tdm")
	if tdm == null or session.get("match_mode") != "op":
		return ""
	for id in session.players:
		var m: NetPlayer = session.players[id]
		if m != p and m.alive and m.knocked and tdm.team_of(id) == tdm.team_of(p.peer_id) and m.global_position.distance_to(p.global_position) < session.REVIVE_REACH:
			return _touch_clean(Loc.fmt("range.revive", {"key": _key("F"), "name": _name_of(id), "p": roundi(m.revive * 100.0)}))
	return ""


## The key to name in a prompt: none on a phone, where the screen's own button (with its picture)
## is the one to press, and a symbol for it showed as a box on phones with no font for it.
func _key(desktop: String) -> String:
	return "" if session.touch else desktop


## A prompt written for a key, with the empty key's brackets and gaps taken out on a phone.
func _touch_clean(text: String) -> String:
	if not session.touch:
		return text
	return text.replace(" []", "").replace("[]", "").replace("  ", " ").strip_edges()


## A player's name as the scoreboard shows it.
func _name_of(id: int) -> String:
	var mh := find_children("*", "MatchHud", true, false)
	return (mh[0] as MatchHud).display_name(id) if not mh.is_empty() else str(id)


## How white the screen is `age` seconds into a blinding of `strength` lasting `length` seconds:
## the strength for its first 40%, then fading to nothing.
static func flash_white(strength: float, age: float, length: float) -> float:
	if length <= 0.0 or age >= length:
		return 0.0
	return strength * clampf((length - age) / (length * 0.6), 0.0, 1.0)


## Whether the screen's edge (the vignette) has anything to show: the lens's dark edge, low health
## or bleeding, a hit's flash, the circle outside.
static func edge_shown(lens: float, strength: float, hit: float, outside: float) -> bool:
	return maxf(maxf(lens, strength), maxf(hit, outside)) > 0.005


## The messages' and wound notes' corner: under the minimap, its right edge with the minimap's,
## NOTES_WIDTH wide. On a phone, beside the minimap instead (under it are the aim and look
## buttons). With the minimap hidden (the whole map open), the screen's top-right corner.
const NOTES_WIDTH := 300.0


func _place_notes() -> void:
	if _notes == null:
		return
	if _wound_box.get_parent() == null:
		_notes.add_child(_wound_box)
	var view := get_viewport().get_visible_rect().size
	var s := view.y / 720.0
	var w := minf(NOTES_WIDTH * s, view.x * 0.3)
	var right := view.x - 20.0 * s
	# No minimap (out of the fight, or hidden): under the kills/alive pills and the zone box at the
	# top (MatchHud, offset 56 and two rows), not across them.
	var top := 128.0 * s
	if _minimap and _minimap.visible and not _minimap.full:
		if session.touch:
			right = _minimap.position.x - 14.0 * s
			top = _minimap.position.y + 150.0 * s
		else:
			right = _minimap.position.x + _minimap.size.x
			top = _minimap.position.y + _minimap.size.y + 12.0 * s
	if _nearby and _nearby.visible:
		var fit := notes_clear_of(_nearby.get_rect(), right, w, top, s)
		w = fit.x
		top = fit.y
	# (The notes' words wrap to that width: _fit_note.)
	_notes_w = w
	_fit_note(_message)
	_fit_note(_wound)
	_notes.size = Vector2(w, 0.0)
	_notes.reset_size()
	_notes.position = Vector2(right - w, top)


## The notes' width and top kept clear of the nearby list `list` (part 53: the red zone's warning
## sat on the list's second row): narrower beside it while 150 px (at 720) are left, else under it.
static func notes_clear_of(list: Rect2, right: float, w: float, top: float, s: float) -> Vector2:
	if top >= list.end.y or right - w >= list.end.x + 10.0 * s or right <= list.position.x:
		return Vector2(w, top)
	var room := right - (list.end.x + 10.0 * s)
	if room >= 150.0 * s:
		return Vector2(minf(w, room), top)
	return Vector2(w, list.end.y + 8.0 * s)


## The help in the bottom-left corner (the owner, Nov 27: "the writing when the game starts in the
## corner, not the middle of the screen"): a narrow block, its lines wrapped, clear of the weapon
## slots in the middle (HudWeaponBar) and of the kill feed at the top left.
const HINT_WIDTH := 360.0
const HINT_MARGIN := 18.0


## Whether the player stands in a city's dark by night, out of the lamps' light: there he is seen from
## far less far. Looked at four times a second.
var _dark_t := 0.0
var _dark := false
func _in_the_dark(p: NetPlayer) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _dark_t > 0.25:
		_dark_t = now
		var lights: CityLights = session.city_lights() if session.has_method("city_lights") else null
		var lit := lights.light_at(p.global_position) if lights else 1.0
		_dark = lights != null and p.alive and not p.freefall and not p.in_plane and lit < (0.12 if _dark else 0.07)
	return _dark


func _place_hint() -> void:
	var view := get_viewport().get_visible_rect().size
	var s := view.y / 720.0
	var w := minf(HINT_WIDTH * s, view.x * 0.3)
	_hint.size = Vector2(w, 0.0)
	_hint.reset_size()
	_hint.size.x = w
	_hint.position = Vector2(HINT_MARGIN * s, view.y - HINT_MARGIN * s - _hint.size.y)


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("hud", frame_t0)


## When our falcon may go again (msec): X before then says how long it still rests.
var _falcon_back := 0


func _on_falcon(owner_id: int, team: int) -> void:
	var tdm: TdmMatch = session.get("tdm")
	var me: int = session.my_id()
	if owner_id == me:
		_falcon_back = Time.get_ticks_msec() + int(FalconSim.COOLDOWN * 1000.0)
		message(tr("range.falcon_out"), "good")
	elif tdm == null or team != tdm.team_of(me):
		message(tr("range.falcon_theirs"), "warn")


## The town that remembers (DistrictMemory): entering a quarter, its mood if it is not calm (or
## calm again after one that was not), with its place's name.
var _quarter := Vector2i(1 << 30, 0)
var _quarter_mood := "calm"
var _quarter_t := 0.0


func _check_quarter(dt: float) -> void:
	_quarter_t -= dt
	var p: NetPlayer = session.local_player
	var map: Node = session.get("map")
	if _quarter_t > 0.0 or p == null or not p.alive or not (map is CityMap or map is TownMap) or session.get("tdm") != null:
		return
	_quarter_t = 0.5
	var key := DistrictMemory.cell_of(p.global_position)
	if key == _quarter:
		return
	_quarter = key
	var mood := DistrictMemory.mood((session.districts as DistrictMemory).standing_at(p.global_position))
	if mood != _quarter_mood and (mood != "calm" or _quarter_mood in ["hostile", "wary"]):
		var place: String = map.place_name(Vector2(p.global_position.x, p.global_position.z), TranslationServer.get_locale().begins_with("ar")) if map.has_method("place_name") else ""
		message(Loc.fmt("district." + mood, {"place": place if place != "" else tr("district.here")}))
	_quarter_mood = mood


## Navigating by the stars (SkyNav): at night in free play, away from the lamps and without a
## compass, the map loses his place and the compass band fades; said once when it happens.
var _lost := 0.0
var _lost_t := 0.0
var _lost_said := false
var _compass: HudCompass


func _check_lost(dt: float) -> void:
	_lost_t -= dt
	if _lost_t <= 0.0:
		_lost_t = 0.5
		var p: NetPlayer = session.local_player
		var night := TimeOfDay.is_night(String(session.get("time_of_day")))
		var ch: CharacterData = GameState.character
		var compass: bool = (ch != null and ch.inventory.has("item.compass")) or bool(session.get("compass_carried"))
		var want := 0.0
		if p and p.alive and session.get("tdm") == null and night:
			want = SkyNav.lost(true, _light_distance(p.global_position), compass)
		_lost = want
		if want >= 0.8 and not _lost_said:
			_lost_said = true
			message(tr("range.lost_night"), "warn")
		elif want <= 0.2 and _lost_said:
			_lost_said = false
			message(tr("range.found_light"))
	_minimap.lost = _lost
	if _compass:
		_compass.lost = _lost
	if _where:
		_where.modulate.a = 1.0 - _lost


## How far `at` is from the nearest light one could read his place by: a city's street lamps; a
## town's middle (its lit square, 60 m round); none in the open desert.
func _light_distance(at: Vector3) -> float:
	var map: Node = session.get("map")
	var here := Vector2(at.x, at.z)
	if map is CityMap:
		var best := INF
		var lights: CityLights = (map as CityMap).lights
		if lights:
			for i in lights.spots.size():
				if lights.is_lit(i):
					best = minf(best, Vector2(lights.spots[i].x, lights.spots[i].z).distance_squared_to(here))
			return sqrt(best)
		for s: Vector2 in (map as CityMap).lamp_spots:
			best = minf(best, s.distance_squared_to(here))
		return sqrt(best)
	if map is TownMap:
		return maxf(here.length() - 60.0, 0.0)
	return INF


func _process_timed(dt: float) -> void:
	_hit_t = maxf(_hit_t - dt, 0.0)
	_check_quarter(dt)
	_check_lost(dt)
	if Input.is_action_just_pressed("falcon") and Time.get_ticks_msec() < _falcon_back:
		message(tr("range.falcon_wait") % ceili((_falcon_back - Time.get_ticks_msec()) / 1000.0))
	if session.touch:
		session.touch.falcon_rest = clampf((_falcon_back - Time.get_ticks_msec()) / (FalconSim.COOLDOWN * 1000.0), 0.0, 1.0)
	var white := flash_white(float(session.get("flash_strength")), (Time.get_ticks_msec() - int(session.get("flash_at"))) / 1000.0, float(session.get("flash_for")))
	_white.visible = white > 0.0
	_white.color.a = white
	# Under the open backpack the HUD is not drawn (it was dimmed to nothing anyway; a fully clear
	# item is skipped by the renderer, which saves its draw calls). Back with the pause panel.
	_root.modulate.a = 0.0 if _bag != null and _bag.visible and not _pause.visible else 1.0
	# In the drop nothing is in the hands (PUBG's): no weapon slots or health under them. (The
	# overlay stays: it draws the height meter.)
	# (Down while fallen too: the spectate card takes the screen's foot, as PUBG's.)
	# (And away under the open map, as PUBG's: its right end lay cut under the map's edge.)
	var map_open := _minimap != null and _minimap.full and _minimap.visible
	_weapon_bar.visible = not _results and drop_state(session.local_player) == "" \
			and (session.local_player == null or session.local_player.alive) and not map_open
	if _compass:
		_compass.under_map = map_open
	# Fingers on the open map move and zoom it rather than turn the view.
	if session.touch:
		session.touch.map_rect = _minimap.get_global_rect() if _minimap and _minimap.full and _minimap.visible else Rect2()
		session.touch.driving = session.local_player != null and session.local_player.in_vehicle != 0
		# Down for good (watching a teammate or the killer): only pause, the map and the mic.
		session.touch.out = session.local_player == null or not session.local_player.alive
		# The drop (PUBG's): only its buttons, the jump big and gold with its word.
		var drop := drop_state(session.local_player)
		session.touch.dropping = drop
		session.touch.drop_word = drop_word(drop, session.local_player.height_over_ground() if drop == "fall" else 0.0)
		# Aboard, the jump only once the ramp is down, and not again while running down the hold.
		if drop == "plane" and (not session.local_player.ramp_down or session.local_player.plane_run > 0.0):
			session.touch.drop_word = ""
		session.touch.drop_wait = drop_wait(drop, session.local_player.ramp_down, session.plane_seconds() if session.has_method("plane_seconds") else 0.0)
		session.touch.use_context = session.use_context()
		var gun: Variant = session.local_player.weapon if session.local_player and not session.touch.holster else null
		if gun and gun.data and gun.magazine() > 0:
			session.touch.set_gun(clampf(float(gun.ammo) / gun.magazine(), 0.0, 1.0),
					clampf(1.0 - gun.reload_left / maxf(gun.data.reload_time, 0.1), 0.0, 1.0) if gun.is_reloading() else -1.0)
		else:
			session.touch.set_gun(-1.0, -1.0)
		session.touch.can_talk = session.voice_mic != null and session.has_people_to_hear()
		session.touch.squad_talk = not session.squad_mates.is_empty()
		var lo = session.local_player.loadout if session.local_player else null
		session.touch.can_heal = lo != null and lo.heal_choice() != ""
		session.touch.can_boost = lo != null and lo.pills > 0 and lo.boost < lo.BOOST_MAX - 1.0
		if not session.touch.carry2.is_valid():
			session.touch.carry2 = func() -> bool: return session.local_player != null and session.local_player.loadout.primary2 >= 0
		if session.touch.weapon2 and not session.touch.carry2.call():
			session.touch.weapon2 = false
	_message_t = maxf(_message_t - dt, 0.0)
	_message_box.modulate.a = clampf(minf(_message_t, MESSAGE_TIME - _message_t) / 0.5, 0.0, 1.0)
	_message_box.visible = _message_box.modulate.a > 0.0
	# The controls line gives way to the sights: gone by the time a scope fills the view.
	var aimed: NetPlayer = session.local_player
	var scoped := aimed != null and aimed.alive and aimed.weapon.data.scope and aimed.viewmodel != null and aimed.viewmodel.aim_shown > SCOPE_IN
	var breath := String(session.get("breath_state")) if scoped else "-"
	_breath.visible = scoped and not session.touch
	_breath.text = {"": tr("range.breath_hint"), "hold": tr("range.breath_hold"), "gasp": tr("range.breath_gasp")}.get(breath, "")
	_breath.modulate = Color(1.0, 0.55, 0.45) if breath == "gasp" else Color.WHITE
	# (Bleeding first: it costs health while it lasts.)
	var notes: Array[String] = []
	if aimed != null and aimed.alive and aimed.bleed_rate > 0.0:
		notes.append(tr("hud.bleeding"))
	if aimed != null and aimed.alive and aimed.leg_wound:
		notes.append(tr("hud.leg_wound"))
	if aimed != null and aimed.alive and aimed.arm_wound:
		notes.append(tr("hud.arm_wound"))
	_wound.text = "\n".join(notes)
	_wound_box.visible = not notes.is_empty() and not scoped
	_hint_t += dt
	_place_hint()
	_place_notes()
	_hint.modulate.a = clampf((HINT_TIME - _hint_t) / HINT_FADE, 0.0, 1.0) * (1.0 - clampf((aimed.viewmodel.aim_shown if aimed and aimed.viewmodel else 0.0) / SCOPE_IN, 0.0, 1.0))
	_damage_t = maxf(_damage_t - dt, 0.0)
	_notice_t = maxf(_notice_t - dt, 0.0)
	_show_place(dt)
	var p: NetPlayer = session.local_player
	if p:
		var w := p.weapon
		_ammo.text = str(w.ammo)
		_ammo.modulate = Color(1, 0.45, 0.35) if w.ammo <= 5 else Color.WHITE
		_reserve.text = "/ %d   ● %d" % [w.reserve, p.loadout.grenades]
		var reach: Dictionary = session.pickup_in_reach()
		var key := _key("F")
		_prompt.text = Loc.fmt("range.pickup", {"key": key, "w": tr(_pickup_word(int(reach["kind"])))}) if not reach.is_empty() else ""
		# On a phone the nearby list beside it says it with pictures, and a tap on its row takes it
		# (PUBG Mobile shows no words in the middle for it).
		if session.touch and not reach.is_empty():
			_prompt.text = ""
		# Driving: how to get out; by a free car: how to get in.
		if p.in_vehicle != 0:
			_prompt.text = Loc.fmt("range.vehicle_out", {"key": key})
		elif session.vehicle_in_reach() != null and reach.is_empty():
			# The wheel if it is free, else a passenger's seat.
			_prompt.text = Loc.fmt("range.vehicle_in" if session.vehicle_in_reach().driver == 0 else "range.vehicle_ride", {"key": key})
		# Aboard the plane: how to get out.
		elif p.in_plane:
			# (On a phone the big Jump button says it.)
			# (Only once the ramp is down, and not again running down the hold.)
			var can_jump: bool = p.ramp_down and p.plane_run <= 0.0
			_prompt.text = "" if session.touch or not can_jump else Loc.fmt("range.plane_jump", {"key": _key("Space")})
		# Falling free: how high and how fast (as PUBG shows it), and the parachute once it can open.
		elif p.freefall:
			var below := p.height_over_ground()
			_prompt.text = Loc.fmt("range.freefall", {"h": roundi(below), "v": roundi(p.velocity.length() * 3.6)})
			# (On a phone the height meter shows how high and how fast, the big button the canopy.)
			if session.touch:
				_prompt.text = tr("range.freefall_tip")
			elif below <= NetPlayer.CHUTE_EARLIEST:
				_prompt.text += "   " + Loc.fmt("range.chute_open", {"key": _key("Space")})
		elif reach.is_empty():
			var door: Dictionary = session.door_in_reach()
			var box: Dictionary = session.power_in_reach()
			if session.haven_play.room != null:
				_prompt.text = Loc.fmt("haven.leave", {"key": key}) if Havens.STAY - p.haven_left > Havens.LEAST else ""
			elif session.haven_play.in_reach() >= 0:
				_prompt.text = Loc.fmt("haven.knock", {"key": key})
			elif not box.is_empty():
				_prompt.text = Loc.fmt("lights.box_off" if box["on"] else "lights.box_on", {"key": key})
			elif not door.is_empty():
				_prompt.text = Loc.fmt("range.door_close" if door["open"] else "range.door_open", {"key": key})
		_prompt.text = _touch_clean(_prompt.text)
		# What the weapon in the hands is doing (its name was noise: the bar shows its picture).
		_state.text = tr("range.reloading") if w.is_reloading() else (tr("lights.hidden") if _in_the_dark(p) else "")
		_hp_bar.value = p.hp
		_armor_bar.value = p.armor
		_armor_bar.visible = p.armor > 0.0
		_helmet_bar.value = p.helmet
		_helmet_bar.visible = p.helmet > 0.0
		if p.hp < _last_hp - 0.5:
			# A graze flashes less than a heavy hit (until Dec 17 every hit alike, at 0.85).
			_damage_hit = clampf(0.4 + (_last_hp - p.hp) / 40.0, 0.4, 0.95)
			_damage_t = 0.5
		_last_hp = p.hp
		if not p.alive:
			_streak = 0
		# Low health: a slow heartbeat of red at the edges.
		_pulse += dt * 5.0
		var low := clampf(remap(p.hp, 40.0, 10.0, 0.0, 1.0), 0.0, 1.0) if p.alive else 0.0
		var beat := low * (0.35 + 0.15 * sin(_pulse))
		# Bleeding: a faint red pulse at the edges while it lasts, stronger the faster it runs.
		if p.alive and p.bleed_rate > 0.0:
			beat = maxf(beat, clampf(p.bleed_rate / 0.5, 0.5, 1.0) * (0.3 + 0.12 * sin(_pulse * 1.4)))
		# Under fire (a bullet cracking past): the view narrows for a moment, the edges dark.
		_suppress_t = maxf(_suppress_t - dt, 0.0)
		# Dead: the view closes in, dark, over DEATH_CLOSE (until the killcam or the watched player:
		# until Dec 17 the world stayed bright and open round a dead player, as if nothing had happened).
		var watching_other: bool = session.get("spectate") != null and (session.get("spectate") as SpectateCam).watching != 0
		var replay: bool = session.get("killcam") != null and session.killcam.playing
		_dead_t = move_toward(_dead_t, 1.0 if not p.alive and not watching_other and not replay else 0.0, dt / DEATH_CLOSE)
		var lens := Quality.lens_edge(Settings.graphics) + 1.1 * maxf(clampf(_suppress_t / SUPPRESS_TIME, 0.0, 1.0), _dead_t)
		var hit := _damage_t / 0.5 * _damage_hit
		_vignette.set_shader_parameter("lens", lens)
		_vignette.set_shader_parameter("strength", clampf(beat, 0.0, 0.9))
		_vignette.set_shader_parameter("hit", hit)
		_vignette.set_shader_parameter("side", hurt_side(p.camera.global_transform if p.camera else Transform3D(), session.get("hurt_marks")))
		var z: ShrinkingZone = session.get("zone")
		var out := z != null and p.alive and not (p.in_plane or p.freefall or p.chute) and not z.contains(Vector2(p.global_position.x, p.global_position.z))
		_outside_t = move_toward(_outside_t, 1.0 if out else 0.0, dt * 2.0)
		_vignette.set_shader_parameter("outside", _outside_t)
		# (Drawn only while it shows something: Quality.lens_edge.)
		_edge.visible = edge_shown(lens, beat, hit, _outside_t)
		var spec: SpectateCam = session.get("spectate")
		if not p.alive and spec and spec.watching != 0:
			# (Who is watched, and the arrows to move on, are on the card at the bottom: HudWatch.)
			_center.text = ""
		elif not p.alive and session.get("match_mode") == "op":
			_center.text = tr("range.out_this_round")
		elif session.get("killcam") and session.killcam.playing and session.killcam.final:
			var kc_me: bool = session.killcam.killer == session.local_player.peer_id
			_center.text = tr("range.final_killcam") + "\n" + (Loc.fmt("range.final_kill_you", {"victim": _name_of(session.killcam._victim)}) if kc_me else Loc.fmt("range.final_kill", {"killer": _name_of(session.killcam.killer), "victim": _name_of(session.killcam._victim)}))
		elif not p.alive and _killer_card(p) != "" and session.get("killed_by_mortar"):
			_center.text = _killer_card(p)
		elif not p.alive and _killer_card(p) != "":
			# (The killer, their gun's picture, the distance and their health: on HudWatch's card.)
			_center.text = ""
		elif not p.alive:
			_center.text = tr("range.down")
		elif p.knocked:
			_center.text = Loc.fmt("range.knocked", {"p": roundi(p.revive * 100.0)})
		elif _reviving(p) != "":
			_center.text = _reviving(p)
		elif _outside_t > 0.5:
			var zz: ShrinkingZone = session.get("zone")
			_center.text = Loc.fmt("range.outside_circle", {"m": roundi(Vector2(p.global_position.x, p.global_position.z).distance_to(zz.centre) - zz.radius)}) if zz else ""
		elif _notice_t <= 0.0:
			_center.text = ""
	_show_center(p)
	_crosshair.queue_redraw()
	_show_where(dt)
	_refresh -= dt
	if _refresh > 0.0:
		return
	_refresh = 0.5
	# A small grey line in the corner, as the phone shooters keep it: the link's state only when it
	# is not plainly connected, the ping, and the frame rate and costs only with the performance
	# counter's own box (HudPerf) apart (it read "connected · players: 60 · 3 FPS" in white over the minimap).
	var parts: PackedStringArray = []
	if session.status != "range.connected":
		parts.append(tr(session.status))
	if session.has_method("lan_line"):
		var room: String = session.lan_line()
		if room != "":
			parts.append(room)
	var ping: int = session.ping_ms()
	# (The ping has its own box when that is shown, HudPing.)
	if ping >= 0 and not Settings.ping_shown:
		parts.append(Loc.fmt("range.ping", {"ms": ping}))
	# (The frame rate, frame time and draw calls are in their own box, HudPerf.)
	var silent: float = session.line_silent()
	if silent > session.WEAK_LINE:
		parts.insert(0, tr("range.weak_line"))
	# Seconds with no word from the server: said plainly in red, with the count (only "weak" in grey
	# small print at the corner until the connection timed out 20 s later; the QA pass, Dec 20).
	if silent > session.LINE_LOST:
		var said := Loc.fmt("range.line_lost", {"s": floori(silent)})
		if _message_held and _message_t > 0.0:
			_message.text = said
			_message_t = MESSAGE_TIME - 0.5
			_fit_note(_message)
		else:
			message(said, "warn")
			_message_held = true
	elif _message_held:
		# The server heard again: the notice goes now, faded out, not 4 s later.
		_message_held = false
		_message_t = minf(_message_t, 0.5)
	_info.text = "  ·  ".join(parts)


## The place's name under the minimap: looked up twice a second, faded in over 0.4 s when it
## changes; hidden with the minimap (the whole map open, or down).
func _show_where(dt: float) -> void:
	var map: Node = session.get("map")
	var p: NetPlayer = session.local_player
	var shown := map != null and map.has_method("place_name") and p != null and _minimap.visible and not _minimap.full
	_where.visible = shown and _where_name != ""
	if not shown:
		return
	# (The notices end where the minimap begins.)
	var beside := maxf(get_viewport().get_visible_rect().size.x - _minimap.position.x, 0.0)
	if _notice_pad:
		_notice_pad.custom_minimum_size.x = beside
	_where.size = Vector2(_minimap.size.x, 0)
	_where.position = _minimap.position + Vector2(0, _minimap.size.y - _where.size.y)
	_where_t += dt
	if _where_t >= 0.5:
		_where_t = 0.0
		var name: String = map.place_name(Vector2(p.global_position.x, p.global_position.z), TranslationServer.get_locale().begins_with("ar"))
		if name != _where_name:
			_where_name = name
			_where.text = name
			_where.modulate.a = 0.0
	_where.modulate.a = minf(_where.modulate.a + dt / 0.4, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not _pause.visible)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M and not _pause.visible:
		toggle_map()
	elif event.is_action_pressed("camera_toggle") and not _pause.visible:
		toggle_view()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I and not _pause.visible:
		toggle_bag()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _pause.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and session.touch == null and not (_bag and _bag.visible):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


## The backpack (I, or the bag button).
func toggle_bag() -> void:
	if _bag == null:
		_bag = HudBackpack.new()
		_bag.session = session
		# The on-screen buttons step aside while it is open (as for pause), so a tap on "Take" or
		# "Drop" does not also fire, aim or walk the soldier under it.
		_bag.toggled.connect(func(_open: bool) -> void: _show_touch())
		add_child(_bag)
	_bag.toggle()


## The on-screen controls are shown unless the pause panel, the results or the backpack is up.
func _show_touch() -> void:
	if session.touch:
		session.touch.visible = not _pause.visible and not _results and not (_bag != null and _bag.visible)


## First or third person (V, or the eye button).
func toggle_view() -> void:
	var p: NetPlayer = session.local_player
	if p:
		p.set_third_person(not p.third_person)
		Settings.set_value("third_person", p.third_person)


## The whole map on the right half of the screen, or back to the corner (the map button, or M).
func toggle_map() -> void:
	if _minimap:
		_minimap.full = not _minimap.full
		# Opened whole each time (as PUBG's).
		_minimap.map_zoom = 1.0
		_minimap.map_pan = Vector2.ZERO
		_minimap.queue_redraw()


## Whether a tap at `at` (screen) beside the open map at `map_rect` closes it: off the map's card
## and not on the left of the screen, where the stick is.
static func map_tap_out(at: Vector2, map_rect: Rect2, screen: Vector2) -> bool:
	if at.x < screen.x * 0.45:
		return false
	return not HudMapFrame.card_rect(map_rect).has_point(at)


## A phone's Back button: closes the open map, else the pause menu (or back out of it).
func back_pressed() -> void:
	if _minimap and _minimap.full and _minimap.visible:
		toggle_map()
		return
	_set_paused(not _pause.visible)


## A tap on the phone that hit no button (TouchControls.tap_handler), as PUBG's HUD takes them: a
## weapon slot draws that weapon, the grenade's chip switches frag / smoke, the minimap opens the
## whole map. Returns whether it took the tap.
func touch_tap(at: Vector2) -> bool:
	var t: TouchControls = session.touch
	if t == null:
		return false
	if _map_frame and _map_frame.tap_at(at):
		return true
	# The open map closes with a tap beside it (as the owner asked, Dec 14), away from the stick's
	# side, which still walks.
	if _minimap and _minimap.full and _minimap.visible and map_tap_out(at, _minimap.get_global_rect(), get_viewport().get_visible_rect().size):
		toggle_map()
		return true
	if _minimap and _minimap.visible and not _minimap.full and _minimap.get_global_rect().has_point(at):
		toggle_map()
		return true
	var hit := _weapon_bar.tap_at(at) if _weapon_bar else -1
	if hit == HudWeaponBar.TAP_THROWABLE:
		t.next_throwable()
		return true
	if hit >= 0:
		var lo: Loadout = session.local_player.loadout if session.local_player else null
		t.secondary = hit == 1
		t.holster = false
		t.weapon2 = hit != 1 and lo != null and hit == lo.primary2 and lo.primary2 != lo.primary
		return true
	return false


func _fit_pause() -> void:
	if not is_instance_valid(_pause_box):
		return
	# (Added up by hand: a wrapped label's own minimum is measured at whatever width it had last,
	# a sliver while hidden, which made the panel as tall as the screen.)
	var w := maxf(_pause_box.size.x, _pause_box.custom_minimum_size.x)
	var h := 0.0
	var shown := 0
	for c: Control in _pause_box.get_children():
		if not c.visible:
			continue
		shown += 1
		if c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
			var l := c as Label
			var font := l.get_theme_font("font")
			var fs := l.get_theme_font_size("font_size")
			var th := font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
			var lines := maxf(roundf(th / font.get_height(fs)), 1.0)
			h += th + lines * l.get_theme_constant("line_spacing")
		else:
			h += c.get_combined_minimum_size().y
	h += maxf(shown - 1, 0) * _pause_box.get_theme_constant("separation")
	_pause_scroll.custom_minimum_size.y = pause_height(h + 4.0, get_viewport().get_visible_rect().size.y)


## The pause list's height: what it holds, up to 85% of the screen (it scrolls past that).
static func pause_height(content: float, view_h: float) -> float:
	return minf(content, view_h * 0.85)


## The game keeps running while paused: it is online, so the world cannot stop.
func _set_paused(on: bool) -> void:
	_pause.visible = on
	if not on:
		_waited.visible = false
		if session.app_pause:
			session.app_pause.release()
	_people.visible = not session.other_people().is_empty()
	if on:
		# Over everything of the HUD (the match's pills and the teammates' names were added after it),
		# and the panel as tall as what it holds (it had an empty half under the buttons).
		_root.move_child(_pause, -1)
		# (Measured once laid out: the credits' wrapped lines are only known at their real width.)
		_fit_pause.call_deferred()
	# With touch controls the pointer is a finger: nothing to capture.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or _results or session.touch else Input.MOUSE_MODE_CAPTURED
	_show_touch()
	if on:
		(_pause.find_children("*", "Button", true, false)[0] as Button).grab_focus.call_deferred()


## The phone took the player away and this match waited for them (AppPause): the menu, saying so.
func show_waiting() -> void:
	_waited.visible = true
	_set_paused(true)


## The match's results screen is up (MatchHud): the on-screen controls step aside and the pointer
## is free, so its buttons can be tapped or clicked, as the pause panel does.
func set_results(on: bool) -> void:
	if on == _results:
		return
	_results = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or _pause.visible or session.touch else Input.MOUSE_MODE_CAPTURED
	_show_touch()
	# The weapons, the health and the drop's height meter step aside too (they showed through the
	# out card's dim, the height meter still counting after the fall).
	_weapon_bar.visible = not on
	_crosshair.visible = not on


## Where the player is in the drop: "plane" aboard, "fall" falling free, "chute" under the canopy,
## "" on the ground (or no player).
static func drop_state(p: NetPlayer) -> String:
	if p == null or not p.alive:
		return ""
	if p.in_plane:
		return "plane"
	if p.freefall:
		return "fall"
	if p.chute:
		return "chute"
	return ""


## The word under the drop's big button: jump aboard, open the parachute once low enough to.
static func drop_word(state: String, below: float) -> String:
	if state == "plane":
		return TranslationServer.translate("touch.drop_jump")
	if state == "fall" and below <= NetPlayer.CHUTE_EARLIEST:
		return TranslationServer.translate("touch.drop_chute")
	return ""


## Aboard with the ramp still up: what the jump button says until it opens ("The door opens in
## 12"); "" once it is down, and off the plane.
static func drop_wait(state: String, ramp_down: bool, seconds: float) -> String:
	if state != "plane" or ramp_down:
		return ""
	return String(TranslationServer.translate("touch.drop_wait")).replace("%d", Loc.num(maxi(1, ceili(-seconds))))


## Where `from` lies seen from a camera at `cam`, as an angle on the screen: 0 in front (up),
## growing clockwise (PI / 2 to the right, PI behind).
## Enemies heard (Range.sound_marks): a short arc on a ring round the crosshair at the sound's
## direction, the view's own (0 ahead, at the top), fading over SOUND_MARK_TIME; white for steps,
## amber for shots, with a small chevron for a shot. Never where they are: the direction only. Off
## with Settings.sound_marks.
const SOUND_MARK_TIME := 1.4
func _draw_sound_marks(p: NetPlayer, c: Vector2, s: float) -> void:
	if not Settings.sound_marks or session.get("sound_marks") == null:
		return
	var h := HudCompass.heading(p.camera.global_basis)
	var now := Time.get_ticks_msec()
	for id: int in (session.sound_marks as Dictionary).keys():
		var m: Array = session.sound_marks[id]
		var age := (now - int(m[0])) / 1000.0
		if age >= SOUND_MARK_TIME:
			session.sound_marks.erase(id)
			continue
		var at: Vector3 = m[1]
		var off := HudCompass.gunfire_offset(h, Vector2(at.x - p.global_position.x, at.z - p.global_position.z))
		var ang := deg_to_rad(off) - PI * 0.5
		var a := (1.0 - age / SOUND_MARK_TIME) * float(m[3])
		var shot := int(m[2]) == 1
		var col := Color(1.0, 0.72, 0.28, 0.95 * a) if shot else Color(0.93, 0.97, 1.0, 0.95 * a)
		var r := 112.0 * s
		var half := 0.2 if shot else 0.17
		var w := (7.0 if shot else 6.0) * s
		_crosshair.draw_arc(c, r, ang - half - 0.02, ang + half + 0.02, 16, Color(0, 0, 0, 0.55 * a), w + 3.0, true)
		_crosshair.draw_arc(c, r, ang - half, ang + half, 16, col, w, true)
		if shot:
			var out := Vector2.from_angle(ang)
			var side := out.orthogonal()
			_crosshair.draw_colored_polygon(PackedVector2Array([c + out * (r + 16.0 * s), c + out * (r + 7.0 * s) + side * 7.0 * s,
				c + out * (r + 7.0 * s) - side * 7.0 * s]), col)


## The screen's direction (y down) to the newest hit's shooter for the edge's red flash, or zero.
static func hurt_side(cam: Transform3D, marks: Variant) -> Vector2:
	if not marks is Array or (marks as Array).is_empty():
		return Vector2.ZERO
	var newest: Array = (marks as Array).back()
	if Time.get_ticks_msec() - int(newest[1]) > 700:
		return Vector2.ZERO
	return Vector2.from_angle(hurt_angle(cam, newest[0]) - PI * 0.5)


static func hurt_angle(cam: Transform3D, from: Vector3) -> float:
	var to: Vector3 = cam.basis.inverse() * (from - cam.origin)
	return atan2(to.x, -to.z)


## The drop's gauge (PUBG's): a bar up the left side, its marker at the height over the ground
## (from the plane's height down), the height in metres by it and the speed in km/h under it.
func _draw_drop(p: NetPlayer, size: Vector2) -> void:
	var s := size.y / 720.0
	var top := Vector2(size.x * 0.06, size.y * 0.28)
	var length := size.y * 0.42
	var high := float(session.get("DROP_HEIGHT")) if session.get("DROP_HEIGHT") != null else 220.0
	var over := clampf(p.height_over_ground(), 0.0, high) if not p.in_plane else high
	var bottom := top + Vector2(0, length)
	_crosshair.draw_line(top, bottom, Color(1, 1, 1, 0.5), 3.0 * s)
	for k in 5:
		var y := top.y + length * k / 4.0
		_crosshair.draw_line(Vector2(top.x - 6.0 * s, y), Vector2(top.x + 6.0 * s, y), Color(1, 1, 1, 0.5), 2.0 * s)
	# Where the parachute opens by itself: a small amber tick.
	var open_y := bottom.y - length * clampf(NetPlayer.CHUTE_OPEN / high, 0.0, 1.0)
	_crosshair.draw_line(Vector2(top.x - 9.0 * s, open_y), Vector2(top.x + 9.0 * s, open_y), Color(1, 0.75, 0.3, 0.9), 3.0 * s)
	var at := Vector2(top.x, bottom.y - length * over / high)
	_crosshair.draw_colored_polygon(PackedVector2Array([at + Vector2(10, 0) * s, at + Vector2(22, -8) * s, at + Vector2(22, 8) * s]), Color.WHITE)
	var font := UITheme.font(true)
	var big := int(22 * s)
	_crosshair.draw_string(font, at + Vector2(28, 8) * s, tr("hud.metres") % roundi(over), HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	var kmh := p.velocity.length() * 3.6
	_crosshair.draw_string(font, bottom + Vector2(-20, 34) * s, tr("hud.kmh") % roundi(kmh), HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * s), Color(1, 0.85, 0.55))


func _draw_overlay() -> void:
	var size := _crosshair.size
	var c := size * 0.5
	var p: NetPlayer = session.local_player
	# Where the hits came from: an arc round the crosshair for each shooter, turning with the view,
	# with a point outwards (as Call of Duty's), fading.
	if p and p.alive and p.camera:
		var s := size.y / 720.0
		for m: Array in session.hurt_marks:
			var age := (Time.get_ticks_msec() - int(m[1])) / 1000.0
			if age >= HURT_ARC_TIME:
				continue
			var ang := hurt_angle(p.camera.global_transform, m[0]) - PI * 0.5
			var a := 1.0 - age / HURT_ARC_TIME
			var col := Color(0.88, 0.1, 0.05, 0.85 * a)
			var r := 150.0 * s
			# A soft glow under a hard core, the core wider at its middle than at its ends (a solid
			# bar of one width until Dec 17).
			_crosshair.draw_arc(c, r, ang - 0.4, ang + 0.4, 28, Color(col, 0.22 * a), 22.0 * s, true)
			_crosshair.draw_arc(c, r, ang - 0.34, ang + 0.34, 24, Color(col, 0.5 * a), 8.0 * s, true)
			_crosshair.draw_arc(c, r, ang - 0.2, ang + 0.2, 16, Color(1.0, 0.25, 0.15, 0.95 * a), 5.0 * s, true)
			var out := Vector2.from_angle(ang)
			var side := out.orthogonal()
			_crosshair.draw_colored_polygon(PackedVector2Array([c + out * (r + 22.0 * s), c + out * (r + 6.0 * s) + side * 11.0 * s,
				c + out * (r + 6.0 * s) - side * 11.0 * s]), col)
		_draw_sound_marks(p, c, s)
	# (Nothing of the player's own aim over a killcam's replay.)
	if p == null or _pause.visible or not p.alive or p.camera_held:
		return
	if p.freefall or p.chute or p.in_plane:
		_draw_drop(p, size)
	if session.haven_play.room != null:
		_draw_guest(p, size)
		return
	_draw_haven_mark(p, size)
	_draw_reading(p, size)
	if p.weapon.data.scope and p.viewmodel and p.viewmodel.aim_shown > SCOPE_IN:
		_draw_scope(c, size)
	_draw_grenade_warnings(p, c)
	# Crosshair gap shows the real spread cone; it fades out while aiming down sights.
	var vis := (1.0 - (p.viewmodel.aim_shown if p.viewmodel else p.weapon.ads)) * (0.0 if p.sprinting else 1.0)
	# Over an enemy the crosshair turns red (and a red dot shows aimed in, through a red dot too).
	var on_enemy: bool = session.has_method("enemy_under_crosshair") and session.enemy_under_crosshair()
	var mark := Color(1.0, 0.18, 0.12, 0.95) if on_enemy else Color(1, 1, 1, 0.9)
	if on_enemy and vis <= 0.02 and not (p.weapon.data.scope and p.viewmodel and p.viewmodel.aim_shown > SCOPE_IN):
		_crosshair.draw_circle(c, 3.5, Color(0, 0, 0, 0.5))
		_crosshair.draw_circle(c, 2.2, mark)
	if vis > 0.02 and p.camera:
		var across := size.x if p.camera.keep_aspect == Camera3D.KEEP_WIDTH else size.y
		var focal := (across * 0.5) / tan(deg_to_rad(p.camera.fov) * 0.5)
		var gap := clampf(tan(deg_to_rad(p.current_spread())) * focal, 3.0, 120.0)
		# (Sized by the screen since Dec 25: 1.5 px lines on a phone's 1080 lines were lost on a
		# sunlit wall. The gap is the real cone, whatever the screen.)
		var ms := mark_scale(size.y)
		var arm := 9.0 * ms
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			_crosshair.draw_line(c + d * (gap - 1.2 * ms), c + d * (gap + arm + 1.2 * ms), Color(0, 0, 0, 0.55 * vis), 4.4 * ms)
			_crosshair.draw_line(c + d * gap, c + d * (gap + arm), Color(mark.r, mark.g, mark.b, mark.a * vis), (2.4 if on_enemy else 2.0) * ms)
		_crosshair.draw_circle(c, 1.9 * ms, Color(0, 0, 0, 0.5 * vis))
		_crosshair.draw_circle(c, 1.1 * ms, Color(mark.r, mark.g, mark.b, mark.a * vis))
	if _hit_t > 0.0:
		var kind := HitMark.kind_of(_hit_head, _hit_kill)
		HitMark.draw(_crosshair, c, kind, HitMark.LIFE[kind] - _hit_t, mark_scale(size.y))


## In the house that took him in: how long he may still stay, and which of its doors he faces.
func _draw_guest(p: NetPlayer, size: Vector2) -> void:
	var s := size.y / 720.0
	var c := Vector2(size.x * 0.5, size.y * 0.68)
	var gold := Color(1.0, 0.8, 0.42)
	var share := clampf(p.haven_left / Havens.STAY, 0.0, 1.0)
	_crosshair.draw_circle(c, 27.0 * s, Color(0, 0, 0, 0.45))
	_crosshair.draw_arc(c, 24.0 * s, -PI * 0.5, -PI * 0.5 + TAU * share, 40, gold, 4.0 * s, true)
	var font := UITheme.font(true)
	var n := str(ceili(p.haven_left))
	var big := int(24 * s)
	_crosshair.draw_string(font, c + Vector2(-font.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x * 0.5, 8.5 * s), n, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color.WHITE)
	var room: HavenRoom = session.haven_play.room
	var words := tr("haven.turn") if Havens.STAY - p.haven_left < Havens.LEAST else tr("haven.front" if room.faced(p.yaw) == 0 else "haven.back")
	var small := int(19 * s)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var at := c + Vector2(-wide * 0.5, 54.0 * s)
	_crosshair.draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, small, int(5 * s), Color(0, 0, 0, 0.7))
	_crosshair.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, small, gold)


## The prints he is reading (TrailPlay): an arrow the way they went, what went by and how long ago.
func _draw_reading(p: NetPlayer, size: Vector2) -> void:
	var r: Dictionary = session.trail_play.reading
	if r.is_empty() or p.camera == null:
		return
	var s := size.y / 720.0
	var gold := Color(1.0, 0.8, 0.42)
	var c := Vector2(size.x * 0.5, size.y * 0.73)
	var font := UITheme.font(true)
	var age: float = r["age"]
	var what := tr(["trail.walk", "trail.run", "trail.sneak", "trail.crawl", "trail.car"][int(r["gait"])])
	if int(r["many"]) > 1:
		what += " · " + Loc.fmt("trail.many", {"n": r["many"]})
	var when := tr("trail.now") if age < 6.0 else (Loc.fmt("trail.seconds", {"n": roundi(age / 5.0) * 5}) if age < 62.0 else tr("trail.minute"))
	var small := int(20 * s)
	var wide := maxf(font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x, font.get_string_size(when, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * s)).x)
	var box := Rect2(c + Vector2(-wide * 0.5 - 46.0 * s, -30.0 * s), Vector2(wide + 72.0 * s, 60.0 * s))
	_crosshair.draw_rect(box, Color(0.05, 0.04, 0.03, 0.55))
	_crosshair.draw_rect(Rect2(box.position, Vector2(3.0 * s, box.size.y)), gold)
	# (Up on the screen is the way he faces.)
	var turn := float(p.yaw) - float(r["way"])
	var to := Vector2(sin(turn), -cos(turn))
	var at := Vector2(box.position.x + 28.0 * s, c.y)
	var side := to.orthogonal()
	_crosshair.draw_colored_polygon(PackedVector2Array([at + to * 17.0 * s, at - to * 11.0 * s + side * 11.0 * s, at - to * 4.0 * s, at - to * 11.0 * s - side * 11.0 * s]), gold)
	var x := box.position.x + 54.0 * s
	_crosshair.draw_string(font, Vector2(x, c.y - 4.0 * s), what, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color.WHITE)
	_crosshair.draw_string(font, Vector2(x, c.y + 19.0 * s), when, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * s), Color(1, 1, 1, 0.75))


## Hurt, with a house that shelters one near: its lantern's mark over its door, at the screen's edge when
## it is behind; and at the door, how far the knock has come.
const HAVEN_SEEN := 70.0
var _haven_icon: Texture2D
func _draw_haven_mark(p: NetPlayer, size: Vector2) -> void:
	var h: Havens = session.havens()
	if h == null or p.camera == null:
		return
	var s := size.y / 720.0
	var gold := Color(1.0, 0.8, 0.42)
	var knock: float = session.haven_play.knock_share()
	if knock > 0.0:
		var c := size * 0.5
		_crosshair.draw_arc(c, 34.0 * s, -PI * 0.5, -PI * 0.5 + TAU * knock, 32, gold, 5.0 * s, true)
	var i: int = session.haven_play.marked()
	if i < 0:
		return
	if _haven_icon == null:
		_haven_icon = IconAtlas.icon("res://assets/ui/icons/hud_haven.png")
	var step := h.step_of(i, 0, 0.0)
	var at := Vector3(step.x, 3.1, step.y)
	var far := p.global_position.distance_to(Vector3(step.x, p.global_position.y, step.y))
	var view := Rect2(Vector2(size.x * 0.08, size.y * 0.16), Vector2(size.x * 0.84, size.y * 0.5))
	var to: Vector3 = p.camera.global_transform.basis.inverse() * (at - p.camera.global_position)
	var sp := p.camera.unproject_position(at) if to.z < -0.1 else Vector2(size.x * (0.92 if to.x > 0.0 else 0.08), size.y * 0.42)
	sp = sp.clamp(view.position, view.end)
	var r := 15.0 * s
	_crosshair.draw_circle(sp, r + 4.0 * s, Color(0, 0, 0, 0.45))
	_crosshair.draw_texture_rect(_haven_icon, Rect2(sp - Vector2(r, r), Vector2(r, r) * 2.0), false, gold)
	var font := UITheme.font(true)
	var words := tr("hud.metres") % roundi(far)
	var small := int(15 * s)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	_crosshair.draw_string_outline(font, sp + Vector2(-wide * 0.5, r + 20.0 * s), words, HORIZONTAL_ALIGNMENT_LEFT, -1, small, int(4 * s), Color(0, 0, 0, 0.7))
	_crosshair.draw_string(font, sp + Vector2(-wide * 0.5, r + 20.0 * s), words, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color.WHITE)


## A live grenade within reach of its blast: its icon where it is or, behind or off screen, on a
## ring round the crosshair with an arrow its way. Redder and pulsing faster the closer it is.
func _draw_grenade_warnings(p: NetPlayer, c: Vector2) -> void:
	if p.camera == null:
		return
	var reach := GrenadeSim.OUTER + 1.5
	for gid: int in session._grenades:
		var sim: GrenadeSim = session._grenades[gid]["sim"]
		var d := p.global_position.distance_to(sim.position)
		if d > reach:
			continue
		var near := 1.0 - clampf((d - GrenadeSim.INNER) / (reach - GrenadeSim.INNER), 0.0, 1.0)
		var pulse := 0.7 + 0.3 * sin(Time.get_ticks_msec() / 1000.0 * lerpf(6.0, 16.0, near))
		var col := Color(1.0, lerpf(0.8, 0.22, near), 0.15, pulse)
		var at := sim.position + Vector3.UP * 0.2
		var view := Rect2(Vector2(70, 70), _crosshair.size - Vector2(140, 140))
		var sp := Vector2.INF
		if not p.camera.is_position_behind(at):
			sp = p.camera.unproject_position(at)
		if view.has_point(sp):
			_grenade_icon(sp, col)
			continue
		var to: Vector3 = p.camera.global_transform.basis.inverse() * (at - p.camera.global_position)
		var dir := Vector2(to.x, to.z).normalized()
		_grenade_icon(c + dir * 175.0, col)
		var tip := c + dir * 212.0
		var side := Vector2(-dir.y, dir.x) * 9.0
		_crosshair.draw_primitive(PackedVector2Array([tip, tip - dir * 14.0 + side, tip - dir * 14.0 - side]), PackedColorArray([col, col, col]), PackedVector2Array())


func _grenade_icon(at: Vector2, col: Color) -> void:
	_crosshair.draw_circle(at, 19.0, Color(0, 0, 0, 0.45 * col.a))
	_crosshair.draw_circle(at + Vector2(0, 3), 8.5, col)
	_crosshair.draw_rect(Rect2(at + Vector2(-3.5, -10), Vector2(7, 6)), col)
	_crosshair.draw_line(at + Vector2(3.5, -8), at + Vector2(8, 4), col, 2.0)
	_crosshair.draw_arc(at + Vector2(-6, -9), 3.2, 0.0, TAU, 10, col, 1.5)


## The view through the marksman rifle's scope: black round a circle of the screen, a soft rim,
## a fine cross with heavy posts outside, and range dots along the cross.
func _draw_scope(c: Vector2, size: Vector2) -> void:
	var r := size.y * 0.46
	var wide := size.length()
	# Black from the circle out past the corners, as a ring of quads (one arc drawn as wide as the
	# screen came out all black on a phone's GPU: the scope showed nothing).
	var seg := 64
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		_crosshair.draw_colored_polygon(PackedVector2Array([c + Vector2.from_angle(a0) * r, c + Vector2.from_angle(a0) * wide,
			c + Vector2.from_angle(a1) * wide, c + Vector2.from_angle(a1) * r]), Color.BLACK)
	# The tube's rim round the lens: dark metal with its upper edge catching the light (the owner,
	# against his Call of Duty pictures: the scope was a black mask with a thin cross).
	for i in 5:
		_crosshair.draw_arc(c, r + 2.0 + i * 2.5, 0.0, TAU, 96, Color(0.13 - i * 0.025, 0.13 - i * 0.025, 0.14 - i * 0.025), 2.6)
	_crosshair.draw_arc(c, r + 1.5, PI * 1.08, PI * 1.92, 64, Color(0.42, 0.43, 0.45, 0.55), 1.5)
	# The glass: a faint cool tint, then the shade inside the tube's edge.
	_crosshair.draw_circle(c, r, Color(0.16, 0.3, 0.36, 0.06))
	for i in 6:
		_crosshair.draw_arc(c, r - 3.0 - i * 4.0, 0.0, TAU, 96, Color(0, 0, 0, 0.32 - i * 0.05), 4.0)
	# A soft reflection on the lens, upper left, and a thin coloured fringe at its edge.
	_crosshair.draw_arc(c, r * 0.82, PI * 1.12, PI * 1.38, 48, Color(1, 1, 1, 0.07), r * 0.06)
	_crosshair.draw_arc(c, r * 0.9, PI * 1.2, PI * 1.3, 24, Color(1, 1, 1, 0.05), r * 0.025)
	_crosshair.draw_arc(c, r - 1.0, 0.0, TAU, 96, Color(0.3, 0.55, 0.75, 0.18), 2.0)
	var ink := Color(0.02, 0.02, 0.02, 0.95)
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		_crosshair.draw_line(c + d * 3.0, c + d * r, ink, 1.2)
		if d != Vector2.UP:
			_crosshair.draw_line(c + d * r * 0.5, c + d * r, ink, 5.0)
		for k in range(1, 6):
			_crosshair.draw_circle(c + d * r * 0.08 * k, 2.0, ink)
	# The lit centre: a small red dot.
	_crosshair.draw_circle(c, 2.6, Color(0, 0, 0, 0.6))
	_crosshair.draw_circle(c, 1.8, Color(1.0, 0.16, 0.1))
