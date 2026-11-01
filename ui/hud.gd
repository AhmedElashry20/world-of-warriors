class_name HUD
extends CanvasLayer
## In-game overlay: identity and clock, vitals, combat proficiency, interaction prompt,
## camera-mode hint and grouped progress notifications.

const GAIN_FLUSH := 1.4

var player: Player
var _root: Control
var _name: Label
var _sub: Label
var _clock: Label
var _prof: Label
var _prof_detail: Label
var _health: ProgressBar
var _stamina: ProgressBar
var _fatigue: ProgressBar
var _hunger: ProgressBar
var _thirst: ProgressBar
var _wind: Label
var _ground: Label
var _xp: ProgressBar
var _prompt_panel: PanelContainer
var _prompt: Label
var _cam_hint: Label
var _crosshair: ColorRect
var _toasts: VBoxContainer
var _help: PanelContainer
var _pending := {}
var _flush_t := 0.0
var _refresh_t := 0.0


func bind(p: Player) -> void:
	player = p
	player.interaction_changed.connect(_on_prompt)
	player.camera_mode_changed.connect(func(_fp: bool) -> void: _refresh())
	player.need_warning.connect(func(key: String) -> void: toast(tr(key), UITheme.DANGER))
	GameState.notice.connect(func(text: String) -> void: toast(text, UITheme.INK))
	GameState.training_applied.connect(_on_training)
	GameState.level_up.connect(func(lv: int) -> void: toast(Loc.fmt("toast.level_up", {"level": lv}), UITheme.ACCENT))
	GameState.birthday.connect(_on_birthday)
	GameState.saved.connect(func(ok: bool) -> void: toast(tr("toast.saved") if ok else tr("toast.save_failed"), UITheme.OK if ok else UITheme.DANGER))


func _ready() -> void:
	layer = 5
	_root = UIKit.full_rect(Control.new())
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UITheme.get_theme()
	_root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	add_child(_root)
	# Containers (not absolute positions) so the whole layout mirrors for right-to-left locales.
	var frame := UIKit.full_rect(UIKit.margin(20))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(frame)
	var rows := UIKit.vbox(12)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(rows)

	# Top: identity and clock at the start edge, combat proficiency at the end edge.
	var top := UIKit.hbox(12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(top)
	var id_panel := UIKit.panel(&"HudPanel")
	var idb := UIKit.vbox(2)
	_name = UIKit.label("", &"Heading", false)
	_sub = UIKit.label("", &"Caption", false)
	_clock = UIKit.label("", &"Caption", false)
	_xp = UIKit.bar(UITheme.XP, 4.0)
	_xp.custom_minimum_size.x = 220
	for c in [_name, _sub, _xp, _clock]:
		idb.add_child(c)
	id_panel.add_child(idb)
	id_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(id_panel)
	top.add_child(UIKit.spacer())
	var prof_panel := UIKit.panel(&"HudPanel")
	prof_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var pb := UIKit.vbox(0)
	pb.add_child(UIKit.label("hud.proficiency", &"Eyebrow"))
	_prof = UIKit.label("", &"Title", false)
	_prof.add_theme_font_size_override("font_size", 40)
	_prof_detail = UIKit.label("", &"Caption", false)
	for c in [_prof, _prof_detail]:
		pb.add_child(c)
	prof_panel.add_child(pb)
	top.add_child(prof_panel)

	# Middle: notifications on the end edge.
	var mid := UIKit.hbox(0)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(mid)
	mid.add_child(UIKit.spacer())
	_toasts = UIKit.vbox(6)
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_toasts)

	# Interaction prompt, centred above the bottom row.
	var prompt_row := CenterContainer.new()
	prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_row.custom_minimum_size.y = 52
	rows.add_child(prompt_row)
	_prompt_panel = UIKit.panel(&"HudPanel")
	_prompt = UIKit.label("", &"", false)
	_prompt_panel.add_child(_prompt)
	_prompt_panel.visible = false
	prompt_row.add_child(_prompt_panel)

	# Bottom: vitals at the start edge, camera mode at the end edge.
	var bottom := UIKit.hbox(12)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(bottom)
	var vit := UIKit.panel(&"HudPanel")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	_health = _vital(grid, "hud.health", UITheme.HEALTH)
	_stamina = _vital(grid, "hud.stamina", UITheme.STAMINA)
	_fatigue = _vital(grid, "hud.fatigue", UITheme.FATIGUE)
	_hunger = _vital(grid, "hud.hunger", Color("b4823e"))
	_thirst = _vital(grid, "hud.thirst", Color("4f93b8"))
	grid.add_child(UIKit.label("hud.wind", &"Caption"))
	_wind = UIKit.label("", &"Value", false)
	_wind.add_theme_font_size_override("font_size", 16)
	grid.add_child(_wind)
	grid.add_child(UIKit.label("hud.ground", &"Caption"))
	_ground = UIKit.label("", &"Value", false)
	_ground.add_theme_font_size_override("font_size", 16)
	grid.add_child(_ground)
	vit.add_child(grid)
	bottom.add_child(vit)
	# On a phone the vitals sit low in the middle, in four columns (shorter), between the stick and
	# the buttons, which would otherwise cover them at the corner.
	if TouchControls.wanted():
		grid.columns = 4
		bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	else:
		bottom.add_child(UIKit.spacer())
	_cam_hint = UIKit.label("", &"Caption", false)
	_cam_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(_cam_hint)
	_cam_hint.visible = not TouchControls.wanted()

	_crosshair = ColorRect.new()
	_crosshair.color = Color(1, 1, 1, 0.75)
	_crosshair.size = Vector2(4, 4)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crosshair)

	# Controls help (H).
	var help_center := UIKit.full_rect(CenterContainer.new())
	help_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(help_center)
	_help = UIKit.panel()
	var hb := UIKit.vbox(6)
	hb.add_child(UIKit.label("help.title", &"Heading"))
	for key in ["help.move", "help.look", "help.sprint", "help.jump", "help.crouch", "help.attack", "help.interact", "help.camera", "help.inventory", "help.drink", "help.pause", "help.wind"]:
		hb.add_child(UIKit.label(key))
	_help.add_child(hb)
	_help.visible = false
	help_center.add_child(_help)

	# (No keyboard on a phone: the on-screen buttons show themselves.)
	if not TouchControls.wanted():
		toast(tr("toast.help_hint"), UITheme.MUTED)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("help"):
		_help.visible = not _help.visible


func _vital(grid: GridContainer, key: String, color: Color) -> ProgressBar:
	var l := UIKit.label(key, &"Caption")
	grid.add_child(l)
	var b := UIKit.bar(color, 10.0)
	b.custom_minimum_size.x = 220
	grid.add_child(b)
	return b


func _process(dt: float) -> void:
	if player == null:
		return
	var ch := player.ch
	var cfg := player.cfg
	_health.value = ch.health / Vitals.max_health(ch, cfg) * 100.0
	_stamina.value = player.stamina_ratio() * 100.0
	# Out of breath: the bar turns until the breath is back (Player.winded).
	_stamina.modulate = Color(1, 0.62, 0.55) if player.winded else Color.WHITE
	_stamina.max_value = 100.0
	_fatigue.value = ch.fatigue
	_hunger.value = ch.hunger
	_thirst.value = ch.thirst
	_hunger.modulate = Color(1, 0.55, 0.5) if ch.hunger < cfg.needs_low_threshold else Color.WHITE
	_thirst.modulate = Color(1, 0.55, 0.5) if ch.thirst < cfg.needs_low_threshold else Color.WHITE
	_crosshair.visible = player.first_person
	_update_environment()
	_refresh_t -= dt
	if _refresh_t <= 0.0:
		_refresh_t = 0.25
		_refresh()
	if not _pending.is_empty():
		_flush_t -= dt
		if _flush_t <= 0.0:
			_flush_gains()


func _refresh() -> void:
	var ch := player.ch
	var cfg := player.cfg
	_name.text = ch.display_name
	_sub.text = Loc.fmt("hud.level_age", {"level": ch.level, "age": GameState.current_age()})
	var d := GameState.calendar.date(cfg)
	_clock.text = Loc.fmt("hud.date", {"day": d["day"], "month": tr("month.%d" % d["month"]), "year": d["year"]}) + "  ·  " + Loc.clock(d["hour"], d["minute"])
	_xp.value = ch.xp / Progression.xp_for_level(ch.level, cfg) * 100.0
	_prof.text = Loc.pct(ch.combat_proficiency())
	_prof_detail.text = Loc.fmt("hud.prof_detail", {"melee": ch.skills["melee"], "marksmanship": ch.skills["marksmanship"], "tactics": ch.skills["tactics"]})
	_cam_hint.text = tr("hud.cam_first" if player.first_person else "hud.cam_third")


const ARROWS := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]


## Wind speed, its direction relative to the camera (↑ = blowing the way you look), how it hits
## your movement, plus the ground type, slope and combined effort multiplier.
func _update_environment() -> void:
	var w := GameState.wind_vector()
	var yaw := player.pivot.rotation.y
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var rel := atan2(w.dot(right), w.dot(fwd))
	var arrow: String = ARROWS[posmod(roundi(rel / (PI / 4.0)), 8)]
	var text := arrow + "  " + Loc.num(w.length() * 3.6) + " " + tr("unit.kmh")
	if player.velocity.length() > 0.5 and player.is_on_floor():
		if player.wind_along < -1.5:
			text += "  ·  " + tr("hud.headwind")
		elif player.wind_along > 1.5:
			text += "  ·  " + tr("hud.tailwind")
		else:
			text += "  ·  " + tr("hud.crosswind")
	_wind.text = text
	var g := tr("surface." + player.surface)
	if player.velocity.length() > 0.5:
		if player.grade > 0.08:
			g += "  ·  " + tr("hud.uphill")
		elif player.grade < -0.08:
			g += "  ·  " + tr("hud.downhill")
		g += "  ·  " + tr("hud.effort") + " ×" + Loc.num(player.effort, 2)
	_ground.text = g


func _on_prompt(key: String) -> void:
	_prompt_panel.visible = key != ""
	if key != "":
		var bind_key := "[E] " if key != "prompt.stand_up" else "[E / WASD] "
		_prompt.text = bind_key + tr(key)


func _on_training(_activity: String, result: Dictionary) -> void:
	for target in result.get("gains", {}):
		_pending[target] = float(_pending.get(target, 0.0)) + float(result["gains"][target])
	if _flush_t <= 0.0:
		_flush_t = GAIN_FLUSH


func _flush_gains() -> void:
	var parts := PackedStringArray()
	for target in _pending:
		var amount := float(_pending[target])
		if amount < 0.005:
			continue
		parts.append("+" + Loc.num(amount, 2) + " " + tr("skill." + String(target)))
	_pending.clear()
	if not parts.is_empty():
		toast("  ·  ".join(parts), UITheme.INK)


func _on_birthday(age: int, deltas: Dictionary) -> void:
	toast(Loc.fmt("toast.birthday", {"age": age}), UITheme.ACCENT)
	toast(Loc.fmt("toast.aging", {"body": Loc.pct(float(deltas.get("physical", 1.0)) * 100.0, 0), "wisdom": Loc.pct(float(deltas.get("wisdom", 0.0)) * 100.0, 1)}), UITheme.MUTED)


func toast(text: String, color: Color) -> void:
	var p := UIKit.panel(&"HudPanel")
	var l := UIKit.label(text, &"", false)
	l.add_theme_color_override("font_color", color)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(p)
	while _toasts.get_child_count() > 5:
		_toasts.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(3.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
