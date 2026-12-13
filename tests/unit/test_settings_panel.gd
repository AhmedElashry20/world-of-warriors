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
