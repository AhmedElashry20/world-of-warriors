extends Node
## The online menu (with the city districts) as a screenshot:
##   godot --path . --resolution 1280x720 -- --wow-menu-shots=<dir> [--wow-lang=ar]
## With --wow-menu-credits, the credits screen. With --wow-menu-friend, playing with a friend. With --wow-menu-war, the war's tab. With --wow-menu-challenges, the challenges and squad screens. With --wow-menu-settings, the
## settings panel instead (add --wow-touch for the phone controls,
## scrolled to the end where they are).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("menu-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	if GameState.cli.has("bake-icons"):
		return  # (tools/ui/bake_round_icons.gd has the menu then.)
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
	# Where the lobby's draw calls go (--wow-menu-cost): the 3D stage's and the buttons' apart, then
	# the stage again with each of its parts hidden in turn.
	if GameState.cli.has("menu-cost"):
		await _lobby_cost(menu)
		get_tree().quit()
		return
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
	# Playing with a friend (--wow-menu-friend): the lobby with its button, then the friend's
	# screen (rooms heard on this network listed while it is open).
	if GameState.cli.has("menu-friend"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_lobby_friend.png"))
		menu._show_local()
		await get_tree().create_timer(2.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_friend.png"))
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
	# The store (--wow-menu-shop; use with --wow-save-dir=<a scratch folder>): each tab, then with
	# stars given, the falcon outfit chosen and bought, and the pass with a few tiers reached.
	if GameState.cli.has("menu-shop"):
		for t: String in ["cities", "civilian", "military", "weapons", "chutes", "pass", "gold"]:
			menu._show_shop(t)
			await get_tree().create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_%s.png" % t))
		# A civilian body tried on (Outfits.BODIES).
		menu._show_shop("civilian")
		await get_tree().create_timer(0.3).timeout
		(menu._wardrobe as ShopScreen)._choose("body_blazer")
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_body_tried.png"))
		menu._show_shop("chutes")
		await get_tree().create_timer(0.3).timeout
		(menu._wardrobe as ShopScreen)._choose("chute_sunset")
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_chute_tried.png"))
		menu._show_shop("weapons")
		await get_tree().create_timer(0.3).timeout
		(menu._wardrobe as ShopScreen)._choose("gun_crimson")
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_gun_tried.png"))
		GameState.shop_state()["gold"] = 540
		Shop.add_pass_xp(GameState.shop_state(), 2400)
		menu._show_shop("military")
		var screen := menu._wardrobe as ShopScreen
		await get_tree().create_timer(0.3).timeout
		screen._choose("set_falcon")
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_chosen.png"))
		screen._buy()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_bought.png"))
		menu._show_shop("pass")
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_pass_reached.png"))
		menu._ward_slot = "sets"
		menu._show_wardrobe()
		await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_shop_wardrobe_sets.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	# What brings a player back (--wow-menu-rewards; with --wow-save-dir=<a scratch folder>): a player
	# of some weeks, his level card, the lobby, the challenges, the cities' store, a look saved for,
	# the question before buying, bought, the season.
	if GameState.cli.has("menu-rewards"):
		var st := GameState.challenges_state()
		var shop := GameState.shop_state()
		Shop.add_pass_xp(shop, 2450)
		GameState.take_level_news()
		GameState._settle_levels()
		var news: Array = GameState.take_level_news()
		st["stars"] = 410
		for i in 3:
			(st["daily"][i] as Dictionary)["progress"] = 1
		(st["daily"][1] as Dictionary)["paid"] = true
		(st["daily"][1] as Dictionary)["progress"] = int(Challenges.def_of(st["daily"][1]["id"])["count"])
		(st["weekly"][0] as Dictionary)["paid"] = true
		(st["weekly"][0] as Dictionary)["progress"] = int(Challenges.def_of(st["weekly"][0]["id"])["count"])
		st["stamps"] = 4
		st["stamp_day"] = st["day"]
		shop["goal"] = "city_gun_dubai"
		var shot := func(name: String, wait := 0.7) -> void:
			await get_tree().create_timer(wait).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("rewards_%s.png" % name))
		menu._refresh()
		await shot.call("lobby")
		GameState.level_news = news.slice(-3)
		menu._show_news()
		await shot.call("level")
		for c in menu.get_children():
			if c is LevelCard:
				c.queue_free()
		menu._show_challenges()
		await shot.call("challenges")
		ShopScreen.city = "cairo"
		menu._show_shop("cities")
		await shot.call("cities")
		var screen := menu._wardrobe as ShopScreen
		await get_tree().process_frame
		screen._choose("city_set_cairo")
		await shot.call("chosen")
		screen._fill_bar(true)
		await shot.call("asked")
		screen._buy()
		await shot.call("bought")
		ShopScreen.city = "dubai"
		menu._show_shop("cities")
		await get_tree().process_frame
		(menu._wardrobe as ShopScreen)._choose("city_gun_dubai")
		await shot.call("goal")
		menu._show_shop("military")
		await get_tree().process_frame
		(menu._wardrobe as ShopScreen)._choose("set_falcon")
		await shot.call("elite")
		menu._show_shop("pass")
		await shot.call("season")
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


func _view_calls(v: Viewport) -> Vector2i:
	return Vector2i(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
			v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))


func _lobby_cost(menu: Node) -> void:
	var stage: LobbyStage = menu.find_children("*", "LobbyStage", true, false)[0]
	var view: SubViewport = stage._view
	await RenderingServer.frame_post_draw
	var all := _view_calls(view)
	print("COST stage: %d draw calls, %d primitives; root (buttons): %d draw calls" % [all.x, all.y, _view_calls(get_viewport()).x])
	var world: Node = view.get_child(0)
	for c: Node in world.get_children():
		if not (c is Node3D) or not (c as Node3D).visible:
			continue
		(c as Node3D).visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var w := _view_calls(view)
		(c as Node3D).visible = true
		var what := c.get_class()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			what += " %s surf=%d" % [(c as MeshInstance3D).mesh.resource_name, (c as MeshInstance3D).mesh.get_surface_count()]
		print("COST %-28s %-40s -%d calls -%d prims" % [c.name, what, all.x - w.x, all.y - w.y])

	# The buttons' share: the whole frame's calls with each of the menu's own parts hidden in turn.
	var total := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("COST frame: %d draw calls" % total)
	await _ui_cost(menu, total, 0)


func _ui_cost(node: Node, total: float, depth: int) -> void:
	for c: Node in node.get_children():
		if not (c is CanvasItem) or not (c as CanvasItem).visible or c is LobbyStage:
			continue
		(c as CanvasItem).visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var w := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		(c as CanvasItem).visible = true
		if total - w >= 6:
			print("COST UI %s%-30s %-16s -%d calls (%d children)" % ["  ".repeat(depth), c.name, c.get_class(), total - w, c.get_child_count()])
			if depth < 3:
				await _ui_cost(c, total, depth + 1)
