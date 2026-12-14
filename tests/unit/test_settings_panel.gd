extends TestCase
## The settings screen (SettingsPanel), as PUBG Mobile's: a picture on every category, a short
## help line under the settings that need one, and a "back to default" on every page that asks
## once before it puts that page back.


func test_icons_hints_and_reset() -> void:
	var saved := [Settings.shadows, Settings.fov, Settings.master_volume]
	var tree := Engine.get_main_loop() as SceneTree
	var panel := SettingsPanel.new()
	panel.side_list = true
	tree.root.add_child(panel)
	# (The runner's root takes children before its first frame without readying them.)
	if not panel.is_node_ready():
		panel._ready()
	for b: Button in panel._tabs:
		check(b.icon != null, "every category has its picture")
	check(SettingsPanel.hint_key("settings.shadows") != "", "the shadows have a help line")
	check(SettingsPanel.hint_key("settings.title") == "", "no help line where the strings have none")
	Settings.set_value("shadows", false)
	Settings.set_value("fov", 104.0)
	Settings.set_value("master_volume", 0.2)
	var reset := panel._pages[SettingsPanel.DISPLAY].get_node("Reset") as Button
	reset.pressed.emit()
	check(Settings.shadows == false, "the first press only asks")
	reset.pressed.emit()
	check(Settings.shadows == true and is_equal_approx(Settings.fov, 90.0), "the second puts the picture page back (shadows %s, fov %s)" % [Settings.shadows, Settings.fov])
	check(is_equal_approx(Settings.master_volume, 0.2), "and leaves the other pages as they were")
	check(panel._pages.size() == SettingsPanel.TABS.size() and panel._pages[SettingsPanel.DISPLAY].get_node_or_null("Reset") != null, "the form is built again, with its buttons")
	panel.free()
	Settings.set_value("shadows", saved[0])
	Settings.set_value("fov", saved[1])
	Settings.set_value("master_volume", saved[2])


## The list's scroll bar is a thin gold line that keeps its lane (Godot's grey 18 px block drew
## over the rows' edge), and a slider's number sits in its own small box.
func test_thin_scroll_bar_and_value_box() -> void:
	var theme := UITheme.get_theme()
	var grab := theme.get_stylebox("grabber", "VScrollBar") as StyleBoxFlat
	check(grab != null, "the bar's grabber is a drawn box")
	var drawn := UITheme.SCROLL_BAR_W + grab.expand_margin_left + grab.expand_margin_right
	check(is_equal_approx(drawn, UITheme.SCROLL_LINE), "only a line of it is drawn (%s px)" % drawn)
	var lane := theme.get_stylebox("scroll", "VScrollBar").get_minimum_size().x
	check(lane >= UITheme.SCROLL_BAR_W, "and the bar keeps a lane a thumb can take (%s px)" % lane)
	check(theme.has_stylebox("normal", "ValuePill"), "a slider's number has its box")
	check(SettingsPanel.NAME_W >= 320, "names and their help lines get room for one line")


## The categories' pictures come out one size on their buttons: each is cut to a square round its
## drawn part (the microphone filled a third of its canvas and showed as a speck).
func test_tab_icons_one_size() -> void:
	var mic := UIKit.trimmed(load("res://assets/ui/icons_line/btn_mic.png")) as AtlasTexture
	check(mic != null and is_equal_approx(mic.region.size.x, mic.region.size.y), "a square cut (%s)" % (mic.region if mic else Rect2()))
	check(mic.region.size.x < 160.0, "round the drawing, not the whole canvas (%s)" % mic.region)
	var view := UIKit.trimmed(load("res://assets/ui/icons_line/btn_view.png")) as AtlasTexture
	check(view.region.position.x >= 0.0 and view.region.end.x <= 256.0 and view.region.end.y <= 256.0, "kept inside the picture (%s)" % view.region)


## The controls page opens on the match view: over the shoulder by default, through the eyes as
## the other tile, and picking one keeps it (Settings.third_person, read when a match starts).
func test_view_row() -> void:
	var saved := Settings.third_person
	var tree := Engine.get_main_loop() as SceneTree
	var panel := SettingsPanel.new()
	panel.side_list = true
	tree.root.add_child(panel)
	if not panel.is_node_ready():
		panel._ready()
	var page := panel._pages[SettingsPanel.CONTROLS]
	var tiles: Array[Button] = []
	for b: Node in page.find_children("*", "Button", true, false):
		if (b as Button).text in ["settings.view_third", "settings.view_first"]:
			tiles.append(b as Button)
	check(tiles.size() == 2, "two view tiles on the controls page (%d)" % tiles.size())
	if tiles.size() == 2:
		tiles[1].pressed.emit()
		check(Settings.third_person == false, "first person picked")
		tiles[0].pressed.emit()
		check(Settings.third_person == true, "third person picked")
	check(SettingsPanel.PAGE_SETTINGS[SettingsPanel.CONTROLS].has("third_person"), "the page's reset puts it back too")
	var fresh: Node = (Settings.get_script() as GDScript).new()
	check(fresh.get("third_person") == true, "over the shoulder by default")
	fresh.free()
	panel.free()
	Settings.set_value("third_person", saved)
