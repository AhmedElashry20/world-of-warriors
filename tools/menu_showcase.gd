extends Node
## The online menu (with the city districts) as a screenshot:
##   godot --path . --resolution 1280x720 -- --wow-menu-shots=<dir> [--wow-lang=ar]
## With --wow-menu-credits, the credits screen. With --wow-menu-war, the war's tab. With --wow-menu-challenges, the challenges and squad screens. With --wow-menu-settings, the
## settings panel instead (add --wow-touch for the phone controls,
## scrolled to the end where they are).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("menu-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var menu: Node = null
	while menu == null or not menu.has_method("_show_range"):
		await get_tree().process_frame
		menu = get_tree().current_scene
	await get_tree().create_timer(1.0).timeout
	# The credits screen over the menu (--wow-menu-credits).
	if GameState.cli.has("menu-credits"):
		var sp := SettingsPanel.new()
		menu.add_child(sp)
		sp.visible = false
		sp.open_credits()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_credits.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	if GameState.cli.has("menu-settings"):
		menu._show_settings()
		# A page of the settings (--wow-menu-settings-tab=0..3: picture, sound, controls, general).
		if GameState.cli.has("menu-settings-tab"):
			for sp: SettingsPanel in menu.find_children("*", "SettingsPanel", true, false):
				sp.show_tab(int(GameState.cli["menu-settings-tab"]))
		await get_tree().create_timer(0.8).timeout
		# (Twice: the first frames lay the panel out, and the end moves as it grows.)
		# (--wow-menu-settings-top: left at the page's top.)
		for k in (0 if GameState.cli.has("menu-settings-top") else 2):
			for sc: ScrollContainer in menu.find_children("*", "ScrollContainer", true, false):
				sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
			await get_tree().create_timer(0.3).timeout
		print("MENU scroll containers: %d" % menu.find_children("*", "ScrollContainer", true, false).size())
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_settings.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_lobby.png"))
	# The lobby's cost (its 3D stage included): draw calls and objects in a frame, the frame time.
	print("MENU lobby: %d draw calls, %d objects, %d primitives, %.1f ms a frame" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	# The challenges and the squad screens (--wow-menu-challenges).
	if GameState.cli.has("menu-challenges"):
		menu._show_challenges()
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_challenges.png"))
		menu._show_squad()
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_squad.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The cities to pick from (--wow-menu-cities).
	if GameState.cli.has("menu-cities"):
		menu._show_cities()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_cities.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The wardrobe, dressed in --wow-outfit=top,pants,shoes,head (--wow-menu-wardrobe): one
	# picture a slot.
	if GameState.cli.has("menu-wardrobe"):
		var worn := String(GameState.cli.get("outfit", "")).split(",")
		var o := {}
		for i in mini(worn.size(), Outfits.SLOTS.size()):
			o[Outfits.SLOTS[i]] = worn[i]
		Settings.outfit = Outfits.clean(o)
		menu._stage.dress(Settings.outfit)
		for slot in Outfits.SLOTS:
			menu._ward_slot = slot
			menu._show_wardrobe()
			# The trousers seen a little from the side: a finger's drag turns the soldier.
			if slot == "pants":
				menu._stage.spin(-90.0)
			await get_tree().create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_wardrobe_%s.png" % slot))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The phone buttons' layout editor (--wow-menu-touch-editor): as opened, then with one button
	# moved and Exit pressed (the question about saving).
	if GameState.cli.has("menu-touch-editor"):
		# Opened from the settings' controls page, as a player does.
		menu._show_settings()
		await get_tree().create_timer(0.4).timeout
		var ed: TouchLayoutEditor = (menu.find_children("*", "SettingsPanel", true, false)[0] as SettingsPanel).open_touch_editor()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_touch_editor.png"))
		# One button picked, as a finger on it does: the fire button made bigger, the jump one fainter.
		ed._pad._touch(0, ed._pad._centre(TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "jump")[0]), true)
		ed._pad._touch(0, Vector2.ZERO, false)
		ed._alpha.value = 0.45
		ed._pad._touch(0, ed._pad._centre(TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "fire")[0]), true)
		ed._pad._touch(0, Vector2.ZERO, false)
		ed._size.value = 1.3
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_touch_editor_tune.png"))
		print("MENU touch tune: fire size %.2f, jump alpha %.2f" % [ed._pad.button_size("fire"), ed._pad.button_alpha("jump")])
		ed._pad.layout["jump"] = Vector2(0.5, 0.5)
		ed._pad.queue_redraw()
		ed._leave()
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_touch_editor_leave.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The war's tab, Riyadh's second chapter up next (--wow-menu-war).
	if GameState.cli.has("menu-war"):
		Settings.lobby_mode = "war"
		Settings.lobby_map = "riyadh"
		Settings.war_progress = WarCampaign.dump({"riyadh": 1, "jeddah": 5})
		menu._show_picker()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_war.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The mode and city picker on the drop's tab, with the squad sizes (--wow-menu-picker).
	if GameState.cli.has("menu-picker"):
		Settings.lobby_mode = "op"
		await RenderingServer.frame_post_draw
		print("MENU lobby cost: dc %d objects %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
		menu._show_picker()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_picker_squads.png"))
		# The region map: the cost of the screen, then a city picked on it (flown in).
		await RenderingServer.frame_post_draw
		print("MENU picker open: dc %d objects %d tex %.1f MB" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
		var rmaps := menu.find_children("*", "RegionMap", true, false)
		if not rmaps.is_empty():
			var rm: RegionMap = rmaps[0]
			var info := func() -> Array:
				return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0]
			await RenderingServer.frame_post_draw
			print("MENU picker cost: dc %d objects %d tex %.1f MB" % info.call())
			rm.pick(String(GameState.cli.get("menu-picker-city", "Damascus")))
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_picker_city.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# The loadout panel over the lobby.
	if GameState.cli.has("menu-loadout"):
		menu._show_loadout()
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_loadout.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	menu._show_range()
	await get_tree().create_timer(0.8).timeout
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_online.png"))
	print("MENU SHOT DONE")
	get_tree().quit()
