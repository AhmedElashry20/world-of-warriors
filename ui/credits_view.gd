class_name CreditsView
extends Control
## The credits screen: every third-party work the game uses, with its author and licence, read
## from data/credits.json (written from CREDITS.md by tools/assets/credits_json.py). Creative
## Commons Attribution asks for the credit where players see the work, so it opens from the
## settings' General page, over the menu or the match, and scrolls by finger.

signal closed

const PATH := "res://data/credits.json"
## The names' and the small lines' sizes (px).
const NAME_FS := 17
const SMALL_FS := 13


## The credits as read from the file ([] when it is missing or broken).
static func entries() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return data if data is Array else []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48 if side in ["left", "right"] else 28)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.PANEL, UITheme.LINE, 10, 18))
	margin.add_child(panel)
	var col := UIKit.vbox(12)
	panel.add_child(col)
	var head := UIKit.hbox(12)
	var title := UIKit.label("settings.credits", &"Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UIKit.button("common.back", func() -> void: close(), &"Small")
	back.custom_minimum_size.x = 110
	head.add_child(back)
	col.add_child(head)
	var list := UIKit.vbox(6)
	col.add_child(SettingsPanel.in_scroll(list, 0.0))
	for section: Variant in entries():
		if not section is Dictionary:
			continue
		var heading := UIKit.label(str(section.get("section", "")), &"", false)
		heading.add_theme_color_override("font_color", UITheme.ACCENT)
		heading.add_theme_font_size_override("font_size", NAME_FS + 2)
		list.add_child(heading)
		for item: Variant in section.get("items", []):
			if item is Dictionary:
				list.add_child(_item(item))
		var gap := Control.new()
		gap.custom_minimum_size.y = 10
		list.add_child(gap)


## One work: its name, then who made it and its licence, then where it comes from.
func _item(item: Dictionary) -> Control:
	var box := UIKit.vbox(1)
	var what := UIKit.label(str(item.get("what", "")), &"", false)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	what.add_theme_font_size_override("font_size", NAME_FS)
	box.add_child(what)
	var parts: PackedStringArray = []
	for key in ["who", "licence"]:
		if str(item.get(key, "")) != "":
			parts.append(str(item[key]))
	if str(item.get("link", "")) != "":
		parts.append(str(item["link"]))
	if not parts.is_empty():
		var small := UIKit.label("  ·  ".join(parts), &"", false)
		small.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		small.add_theme_font_size_override("font_size", SMALL_FS)
		small.add_theme_color_override("font_color", UITheme.MUTED)
		box.add_child(small)
	return box


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	closed.emit()
