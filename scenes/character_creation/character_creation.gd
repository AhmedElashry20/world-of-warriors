extends Control
## New-character workflow: name, appearance, point-buy attributes and a live 3D preview.
## The character always starts at the configured age (18) with 50% combat proficiency.

const APPEARANCE_FIELDS: Array[String] = ["body_type", "skin_tone", "hair_style", "hair_color", "outfit_color"]
const NAMED_FIELDS: Array[String] = ["body_type", "hair_style"]

var cfg: BalanceConfig
var look: Dictionary = CharacterData.default_appearance()
var attrs: Dictionary = {}
var name_edit: LineEdit
var begin_button: Button
var _name_err: Label
var _attr_err: Label
var _free: Label
var _attr_rows := {}
var _look_values := {}
var _nimr: Node3D
var _turntable: Node3D
var _dragging := false


func _ready() -> void:
	cfg = GameState.config
	attrs = CharacterData.default_attributes(cfg)
	theme = UITheme.get_theme()
	layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not GameState.saves.is_valid_slot(GameState.active_slot):
		GameState.active_slot = 1
	_build()
	_refresh()
	Settings.changed.connect(_refresh)
	name_edit.grab_focus.call_deferred()


func _build() -> void:
	var bg := UIKit.full_rect(ColorRect.new())
	bg.color = UITheme.BG
	add_child(bg)
	var m := UIKit.full_rect(UIKit.margin(40, 28))
	add_child(m)
	var col := UIKit.vbox(16)
	m.add_child(col)

	var head := UIKit.vbox(2)
	head.add_child(UIKit.label("create.eyebrow", &"Eyebrow"))
	head.add_child(UIKit.label("create.title", &"Heading"))
	# The heir of a retired warrior (Lineage): whose, what he is given, the engraved weapon.
	var teacher := GameState.retired_teacher()
	if teacher:
		var rec := teacher.retired_heirloom
		var b := Lineage.heir_bonus(rec, cfg)
		for line: Array in [[Loc.fmt("lineage.heir_of", {"name": teacher.display_name}), &"Value", Color()],
				[Loc.fmt("lineage.heir_start", {"m": snappedf(float(b["marksmanship"]), 0.1), "t": snappedf(float(b["tactics"]), 0.1)}), &"Caption", Color()],
				[Loc.fmt("lineage.engraving", Lineage.engraving(rec)), &"Caption", UITheme.ACCENT]]:
			var l := UIKit.label(line[0], line[1], false)
			l.text_direction = Control.TEXT_DIRECTION_INHERITED
			if line[2] != Color():
				l.add_theme_color_override("font_color", line[2])
			head.add_child(l)
	col.add_child(head)

	var body := UIKit.hbox(24)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 500
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var form := UIKit.vbox(18)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(form)
	_build_identity(form)
	_build_appearance(form)
	_build_attributes(form)
	_build_profile(form)

	body.add_child(_build_preview())

	var footer := UIKit.hbox(12)
	footer.add_child(UIKit.button("common.back", func() -> void: GameState.go_to(GameState.MAIN_MENU), &"Ghost"))
	footer.add_child(UIKit.spacer())
	var slot_lbl := UIKit.label(Loc.fmt("create.slot", {"n": GameState.active_slot}), &"Caption", false)
	slot_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(slot_lbl)
	begin_button = UIKit.button("create.begin", _on_begin, &"Primary")
	footer.add_child(begin_button)
	col.add_child(footer)


func _section(parent: Control, key: String) -> VBoxContainer:
	var card := UIKit.panel(&"Card")
	var box := UIKit.vbox(10)
	box.add_child(UIKit.label(key, &"Eyebrow"))
	card.add_child(box)
	parent.add_child(card)
	return box


func _build_identity(parent: Control) -> void:
	var box := _section(parent, "create.identity")
	box.add_child(UIKit.label("create.name"))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "create.name_hint"
	name_edit.max_length = NameRules.MAX_LEN
	name_edit.text_changed.connect(func(_t: String) -> void: _refresh())
	name_edit.text_submitted.connect(func(_t: String) -> void: _on_begin())
	box.add_child(name_edit)
	_name_err = UIKit.label("", &"Error", false)
	box.add_child(_name_err)


func _build_appearance(parent: Control) -> void:
	var box := _section(parent, "create.appearance")
	for field in APPEARANCE_FIELDS:
		var row := UIKit.hbox(10)
		var l := UIKit.label("look." + field)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		# The picker always reads left-to-right so the arrows point the same way in both languages.
		var picker := UIKit.hbox(6)
		picker.layout_direction = Control.LAYOUT_DIRECTION_LTR
		picker.add_child(UIKit.button("◀", _cycle.bind(field, -1), &"Small"))
		var value: Control
		if field in NAMED_FIELDS:
			var v := UIKit.label("", &"Value", false)
			v.custom_minimum_size.x = 130
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value = v
		else:
			var sw := ColorRect.new()
			sw.custom_minimum_size = Vector2(130, 28)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			value = sw
		picker.add_child(value)
		picker.add_child(UIKit.button("▶", _cycle.bind(field, 1), &"Small"))
		row.add_child(picker)
		_look_values[field] = value
		box.add_child(row)


func _build_attributes(parent: Control) -> void:
	var box := _section(parent, "create.attributes")
	var hint := UIKit.label("create.attributes_hint", &"Caption")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_free = UIKit.label("", &"Value", false)
	box.add_child(_free)
	for key in CharacterData.ATTRIBUTE_KEYS:
		var row := UIKit.hbox(8)
		var l := UIKit.label("attr." + key)
		l.custom_minimum_size.x = 150
		l.tooltip_text = "attr_desc." + key
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(l)
		var minus := UIKit.button("−", _adjust.bind(key, -AttributeRules.STEP), &"Small")
		row.add_child(minus)
		var bar := UIKit.bar(UITheme.ACCENT, 8.0, cfg.attribute_max_at_creation)
		row.add_child(bar)
		var plus := UIKit.button("+", _adjust.bind(key, AttributeRules.STEP), &"Small")
		row.add_child(plus)
		var v := UIKit.label("", &"Value", false)
		v.custom_minimum_size.x = 44
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(v)
		_attr_rows[key] = {"bar": bar, "minus": minus, "plus": plus, "value": v}
		box.add_child(row)
	_attr_err = UIKit.label("", &"Error", false)
	box.add_child(_attr_err)


func _build_profile(parent: Control) -> void:
	var box := _section(parent, "create.profile")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_child(UIKit.label("create.age", &"Caption"))
	grid.add_child(UIKit.label(Loc.num(cfg.start_age), &"Value", false))
	grid.add_child(UIKit.label("hud.proficiency", &"Caption"))
	grid.add_child(UIKit.label(Loc.pct(cfg.skill_start), &"Value", false))
	box.add_child(grid)
	var note := UIKit.label("create.prof_note", &"Caption")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	box.add_child(UIKit.label("create.starter_items", &"Caption"))
	for item in CharacterData.STARTER_ITEMS:
		box.add_child(UIKit.label("·  " + tr(item), &"", false))


func _build_preview() -> Control:
	var frame := UIKit.panel(&"Card")
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.gui_input.connect(_on_preview_input)
	svc.tooltip_text = "create.preview_hint"
	frame.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	# Over the owner's picture of an old city at dusk (behind the clear viewport), darkened.
	vp.transparent_bg = true
	svc.add_child(vp)
	var art := OwnerArt.cover(OwnerArt.DIR + "menu_background.jpg")
	if art:
		frame.add_child(art)
		frame.move_child(art, 0)
		art.modulate = Color(0.72, 0.68, 0.64)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8a8f96")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-35), deg_to_rad(-30), 0)
	key.light_energy = 1.3
	key.light_color = Color("ffe7c4")
	key.shadow_enabled = true
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-20), deg_to_rad(150), 0)
	rim.light_energy = 0.7
	rim.light_color = Color("9fc0e0")
	vp.add_child(rim)
	var floor := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 1.1
	fm.bottom_radius = 1.15
	fm.height = 0.06
	floor.mesh = fm
	floor.position.y = -0.03
	var fmat := StandardMaterial3D.new()
	# (Dark worn stone under the rooftop picture; the grey disc stood out of it.)
	fmat.albedo_color = Color(0.07, 0.065, 0.06)
	fmat.roughness = 0.95
	floor.material_override = fmat
	vp.add_child(floor)
	_turntable = Node3D.new()
	_turntable.rotation.y = PI + 0.5
	vp.add_child(_turntable)
	# The warrior as the game draws its soldiers (NIMR, the owner's character), in its own idle.
	_nimr = NimrModel.instantiate()
	_nimr.rotation.y = PI
	_turntable.add_child(_nimr)
	var ap := _nimr.find_children("*", "AnimationPlayer", true, false)
	for anim: String in (ap[0] as AnimationPlayer).get_animation_list() if not ap.is_empty() else []:
		if anim.contains("Idle"):
			(ap[0] as AnimationPlayer).get_animation(anim).loop_mode = Animation.LOOP_LINEAR
			(ap[0] as AnimationPlayer).play(anim)
			break
	_apply_look()
	var cam := Camera3D.new()
	cam.fov = 32.0
	cam.position = Vector3(0, 1.15, 4.6)
	cam.rotation.x = deg_to_rad(-4.0)
	vp.add_child(cam)
	return frame


func _process(dt: float) -> void:
	if _turntable and not _dragging:
		_turntable.rotation.y += dt * 0.25


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_turntable.rotation.y += event.relative.x * 0.01
	elif event is InputEventScreenDrag:
		_turntable.rotation.y += event.relative.x * 0.01


func _cycle(field: String, step: int) -> void:
	var n := int(CharacterData.APPEARANCE_LIMITS[field])
	look[field] = posmod(int(look[field]) + step, n)
	_refresh()


func _adjust(key: String, delta: float) -> void:
	if AttributeRules.can_adjust(attrs, key, delta, cfg):
		attrs[key] = float(attrs[key]) + delta
	_refresh()


## The look on NIMR: the outfit as the cloth's tint, the build as a little wider or narrower.
## (Skin and hair are under the helmet, mask and gloves.)
func _apply_look() -> void:
	if _nimr == null:
		return
	NimrModel.set_tint(_nimr, NimrModel.OUTFIT_TINTS[clampi(int(look.get("outfit_color", 0)), 0, NimrModel.OUTFIT_TINTS.size() - 1)])
	var w: float = [0.93, 1.0, 1.08][clampi(int(look.get("body_type", 1)), 0, 2)]
	_nimr.scale = Vector3(w, 1.0, w)


func _refresh() -> void:
	_apply_look()
	for field in APPEARANCE_FIELDS:
		var idx := int(look[field])
		var w: Control = _look_values[field]
		match field:
			"body_type", "hair_style":
				(w as Label).text = tr("look.%s.%d" % [field, idx])
			"skin_tone":
				(w as ColorRect).color = CharacterModel.SKIN_TONES[idx]
			"hair_color":
				(w as ColorRect).color = CharacterModel.HAIR_COLORS[idx]
			"outfit_color":
				(w as ColorRect).color = NimrModel.OUTFIT_SWATCH[clampi(idx, 0, NimrModel.OUTFIT_SWATCH.size() - 1)]
	var free := AttributeRules.free_points(attrs, cfg)
	_free.text = Loc.fmt("create.free_points", {"n": int(free)})
	_free.add_theme_color_override("font_color", UITheme.ACCENT if free > 0.0 else UITheme.MUTED)
	for key in CharacterData.ATTRIBUTE_KEYS:
		var r: Dictionary = _attr_rows[key]
		var v := float(attrs[key])
		(r["bar"] as ProgressBar).value = v
		(r["value"] as Label).text = Loc.num(v)
		(r["minus"] as Button).disabled = not AttributeRules.can_adjust(attrs, key, -AttributeRules.STEP, cfg)
		(r["plus"] as Button).disabled = not AttributeRules.can_adjust(attrs, key, AttributeRules.STEP, cfg)
	var name_err := NameRules.validate(name_edit.text)
	_name_err.text = "" if name_edit.text.strip_edges() == "" else (tr(name_err) if name_err != "" else "")
	var attr_err := AttributeRules.validate(attrs, cfg)
	_attr_err.text = tr(attr_err) if attr_err != "" else ""
	begin_button.disabled = name_err != "" or attr_err != ""


func _on_begin() -> void:
	_refresh()
	if begin_button.disabled:
		if NameRules.validate(name_edit.text) != "":
			_name_err.text = tr(NameRules.validate(name_edit.text))
		return
	var ch := CharacterData.create(name_edit.text, look, attrs, cfg, 0)
	if ch == null:
		return
	# The heir of the warrior who retired here: his teaching, his weapon (the lobby starts him
	# with it), his line.
	var teacher := GameState.retired_teacher()
	if teacher and Lineage.inherit(ch, teacher, cfg, 0):
		var w := String(teacher.retired_heirloom.get("weapon", ""))
		for i in LoadoutPanel.WEAPONS.size():
			if i != LoadoutPanel.PISTOL and String(LoadoutPanel.WEAPONS[i]).get_file().get_basename() == w:
				Settings.set_value("loadout_primary", i)
	GameState.start_new_game(ch, GameState.active_slot)
	GameState.go_to(GameState.WORLD)
