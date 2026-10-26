class_name PauseMenu
extends CanvasLayer
## Pause overlay: resume, save, character sheet, settings, save and return to the main menu.
## Pausing the tree also stops the in-game clock.

var _root: Control
var _menu: VBoxContainer
var _sheet: Control
var _settings: SettingsPanel
var _content: PanelContainer


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = UIKit.full_rect(Control.new())
	_root.theme = UITheme.get_theme()
	_root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	add_child(_root)
	var shade := UIKit.full_rect(ColorRect.new())
	shade.color = Color(0.03, 0.035, 0.04, 0.72)
	_root.add_child(shade)

	var m := UIKit.full_rect(UIKit.margin(56))
	_root.add_child(m)
	var row := UIKit.hbox(32)
	m.add_child(row)

	_menu = UIKit.vbox(10)
	_menu.custom_minimum_size.x = 280
	_menu.add_child(UIKit.label("pause.title", &"Eyebrow"))
	var t := UIKit.label("game.title", &"Title")
	t.add_theme_font_size_override("font_size", 40)
	_menu.add_child(t)
	_menu.add_child(UIKit.button("pause.resume", close, &"Primary"))
	_menu.add_child(UIKit.button("pause.save", func() -> void: GameState.save_game()))
	_menu.add_child(UIKit.button("pause.character", _show_sheet))
	_menu.add_child(UIKit.button("menu.settings", _show_settings))
	_menu.add_child(UIKit.button("pause.save_quit", _save_and_quit, &"Ghost"))
	row.add_child(_menu)

	_content = UIKit.panel()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.visible = false
	row.add_child(_content)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_content.visible = false
	(_menu.get_child(2) as Button).grab_focus()


func close() -> void:
	visible = false
	get_tree().paused = false
	if not GameState.cli.has("no-capture"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _clear_content() -> void:
	for c in _content.get_children():
		c.queue_free()
	_content.visible = true


func _show_settings() -> void:
	_clear_content()
	_settings = SettingsPanel.new()
	_settings.closed.connect(func() -> void: _content.visible = false)
	_content.add_child(SettingsPanel.in_scroll(_settings, get_viewport().get_visible_rect().size.y - 140.0))


func _show_sheet() -> void:
	_clear_content()
	_sheet = CharacterSheet.new()
	_content.add_child(_sheet)


func _save_and_quit() -> void:
	GameState.save_game()
	GameState.time_running = false
	GameState.world_state_provider = Callable()
	GameState.go_to(GameState.MAIN_MENU)
