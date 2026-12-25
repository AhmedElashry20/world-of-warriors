class_name DrillHud
extends Control
## The training round on screen: what to do, the seconds, the points; the big calls and the last
## wave's drums (MatchCallView); the count at the end, with its stars and the best so far.

const GOLD := Color(1.0, 0.8, 0.3)
const DIM := Color(1.0, 1.0, 1.0, 0.25)

var session: Node
var _line: Label
var _points: Label
var _call: MatchCallView
var _end: PanelContainer
var _end_head: Label
var _end_points: Label
var _end_best: Label
var _stars: Control
var _was := -1
var _wave := 0
var _lives := TrainingDrill.LIVES


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := UIKit.vbox(2)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 62
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	_line = _text(20)
	top.add_child(_line)
	_points = _text(26)
	_points.add_theme_color_override("font_color", GOLD)
	top.add_child(_points)
	_call = MatchCallView.new()
	add_child(UIKit.full_rect(_call))
	_end = UIKit.panel()
	_end.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end.custom_minimum_size = Vector2(420, 0)
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	_end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad := UIKit.margin(26, 20)
	var box := UIKit.vbox(10)
	pad.add_child(box)
	_end.add_child(pad)
	_end_head = _text(30)
	box.add_child(_end_head)
	_stars = Control.new()
	_stars.custom_minimum_size = Vector2(0, 64)
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars.draw.connect(_draw_stars)
	box.add_child(_stars)
	_end_points = _text(40)
	_end_points.add_theme_color_override("font_color", GOLD)
	box.add_child(_end_points)
	_end_best = _text(18)
	box.add_child(_end_best)
	# On to a match, or another round (a word on each; the round goes on by itself after a while).
	var row := UIKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(UIKit.button("drill.to_match", func() -> void: session.leave(), &"Primary"))
	row.add_child(UIKit.button("drill.again", func() -> void:
		if session.get("drill"):
			(session.get("drill") as DrillPlay).drill.again()))
	box.add_child(row)
	_end.visible = false
	add_child(_end)


func _text(size_px: int) -> Label:
	var l := UIKit.label("", &"", false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _process(_dt: float) -> void:
	var play: DrillPlay = session.get("drill")
	visible = play != null
	if play == null:
		return
	var d := play.drill
	var secs := ceili(d.left)
	match d.phase:
		TrainingDrill.Phase.FREE:
			# (While the lessons are on, their line says what to do.)
			_line.text = tr("drill.free") if Settings.learnt.contains("shoot") else ""
		TrainingDrill.Phase.STEEL:
			_line.text = Loc.fmt("drill.steel", {"n": d.steel, "s": secs})
		TrainingDrill.Phase.BREATH:
			_line.text = Loc.fmt("drill.breath", {"n": d.wave + 1, "s": secs})
		TrainingDrill.Phase.WAVE:
			_line.text = Loc.fmt("drill.wave", {"n": d.wave, "all": d.waves().size(), "left": play.raid.size()})
	if d.lives == 1 and d.phase in [TrainingDrill.Phase.BREATH, TrainingDrill.Phase.WAVE, TrainingDrill.Phase.STEEL]:
		_line.text += "   " + tr("drill.last_life")
	_line.visible = d.phase != TrainingDrill.Phase.DONE
	_points.visible = d.phase in [TrainingDrill.Phase.STEEL, TrainingDrill.Phase.BREATH, TrainingDrill.Phase.WAVE]
	_points.text = Loc.fmt("drill.points", {"n": d.points})
	var over := d.phase == TrainingDrill.Phase.DONE
	if over != _end.visible:
		_end.visible = over
		# (The buttons on the screen step aside for the card's, as for the story's end.)
		var touch: Node = session.get("touch")
		if touch:
			touch.visible = not over
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if over else Input.MOUSE_MODE_CAPTURED
	var before := _was
	var changed := d.phase != _was or d.wave != _wave
	_was = d.phase
	_wave = d.wave
	if changed and before >= 0:
		_say(d)
	if d.lives < _lives and d.lives == 1:
		_big("drill.call_life", "drill.call_life_sub")
	_lives = d.lives
	_call.set_drums(d.last_wave() or (d.phase == TrainingDrill.Phase.STEEL and d.left < 10.0))


func _say(d: TrainingDrill) -> void:
	match d.phase:
		TrainingDrill.Phase.STEEL:
			_big("drill.call_steel", "drill.call_steel_first" if d.first else "drill.call_steel_sub")
		TrainingDrill.Phase.BREATH:
			if d.wave == 0:
				_big("drill.call_raid", "drill.call_raid_sub")
		TrainingDrill.Phase.WAVE:
			if d.last_wave():
				_big("drill.call_last", "drill.call_last_sub")
		TrainingDrill.Phase.DONE:
			_end_head.text = tr("drill.won" if d.won else "drill.over")
			_end_points.text = Loc.fmt("drill.points", {"n": d.points})
			_end_best.text = tr("drill.record") if d.record else Loc.fmt("drill.best", {"n": d.best})
			_stars.queue_redraw()
			session.ui_sound("streak" if d.record else "confirm", -6.0)


func _big(key: String, sub: String) -> void:
	_call.show_call(tr(key), tr(sub))
	session.call_sound("call_big")


func _draw_stars() -> void:
	var play: DrillPlay = session.get("drill")
	if play == null:
		return
	for i in 3:
		var at := Vector2(_stars.size.x * 0.5 + (i - 1) * 70.0, _stars.size.y * 0.5)
		var pts := PackedVector2Array()
		for k in 10:
			pts.append(at + Vector2.UP.rotated(TAU * k / 10.0) * (28.0 if k % 2 == 0 else 12.0))
		_stars.draw_colored_polygon(pts, GOLD if i < play.drill.stars() else DIM)
