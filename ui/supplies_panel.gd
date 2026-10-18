class_name SuppliesPanel
extends CanvasLayer
## Supplies overlay (I / Tab): food with eat buttons and the water flask. The world keeps running
## while it is open, as it would in real life.

var _root: Control
var _list: VBoxContainer
var _flask: Label
var _drink: Button


func _ready() -> void:
	layer = 12
	_root = UIKit.full_rect(Control.new())
	_root.theme = UITheme.get_theme()
	_root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var m := UIKit.full_rect(UIKit.margin(20, 120))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(m)
	var row := UIKit.hbox(0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	row.add_child(UIKit.spacer())
	var panel := UIKit.panel()
	panel.custom_minimum_size.x = 380
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(panel)
	var col := UIKit.vbox(10)
	panel.add_child(col)
	col.add_child(UIKit.label("supplies.title", &"Heading"))
	var flask_row := UIKit.hbox(10)
	_flask = UIKit.label("", &"", false)
	_flask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flask_row.add_child(_flask)
	_drink = UIKit.button("supplies.drink", func() -> void:
		GameState.drink_flask()
		refresh(), &"Small")
	flask_row.add_child(_drink)
	col.add_child(flask_row)
	col.add_child(HSeparator.new())
	_list = UIKit.vbox(8)
	col.add_child(_list)
	col.add_child(UIKit.label("supplies.hint", &"Caption"))
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory") and not get_tree().paused:
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not GameState.cli.has("no-capture"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func refresh() -> void:
	var ch := GameState.character
	_flask.text = tr("item.water_flask") + "  " + Loc.num(ch.flask_ml) + " / " + Loc.num(GameState.config.flask_capacity_ml) + " " + tr("unit.ml")
	_drink.disabled = ch.flask_ml <= 0.0
	for c in _list.get_children():
		c.queue_free()
	var ids := ch.supplies.keys()
	ids.sort()
	if ids.is_empty():
		_list.add_child(UIKit.label("supplies.empty", &"Caption"))
	for id in ids:
		var def := GameState.items.get_def(id)
		var r := UIKit.hbox(10)
		var info := UIKit.vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UIKit.label(tr(id) + "  ×" + Loc.num(int(ch.supplies[id])), &"Value", false))
		var detail := Loc.fmt("supplies.detail", {"food": int(def.get("food", 0)), "water": int(def.get("water", 0))})
		if def.get("raw", false):
			detail += "  ·  " + tr("supplies.raw_warning")
		info.add_child(UIKit.label(detail, &"Caption", false))
		r.add_child(info)
		r.add_child(UIKit.button("supplies.eat", func() -> void:
			GameState.eat(id)
			refresh(), &"Small"))
		_list.add_child(r)


func _process(_dt: float) -> void:
	if visible and Engine.get_process_frames() % 20 == 0:
		_flask.text = tr("item.water_flask") + "  " + Loc.num(GameState.character.flask_ml) + " / " + Loc.num(GameState.config.flask_capacity_ml) + " " + tr("unit.ml")
