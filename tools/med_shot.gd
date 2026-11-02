extends Node
## The new gear and meds in a live game, for a look (the owner, Nov 1):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-med-shots=<dir>
## med_nearby.png: a level-1, 2 and 3 vest, helmet and backpack, a syringe, pills and a gun lying
## within reach, the view tipped down, the nearby list showing each with its picture and level.
## med_syringe_*.png: the syringe in first person (cap off, needle in, plunger pushed);
## med_pills_*.png: the pills (shaken, tipped to the mouth). Prints the health and energy after.
## med_leg.png: a hurt leg's and a bleeding's notes; then a first-aid kit used (med_kit.png midway), and whether it
## mended the leg and stopped the bleeding.


func _ready() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("MED shot %s" % path.get_file())


func _run() -> void:
	var dir := String(GameState.cli.get("med-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var buttons := [0]
	var pitch := [-0.75]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = 0.0
		f.pitch = pitch[0]
		f.buttons = buttons[0]
		return f
	me.global_position = Vector3(0, 0.1, 14)
	var at: Vector3 = me.global_position
	# (Built here, not over the network: the visual and the list read _pickups.)
	# (Past the walk-over reach, 1.2 m, inside the list's, 2 m: walked over they would be taken.)
	var lay := [[r.KIND_VEST, 3, Vector3(-0.75, 0, -1.3)], [r.KIND_HELMET, 1, Vector3(0.0, 0, -1.45)], [r.KIND_BACKPACK, 2, Vector3(0.75, 0, -1.3)],
		[r.KIND_SYRINGE, 0, Vector3(-0.45, 0, -1.75)], [r.KIND_PILLS, 0, Vector3(0.4, 0, -1.75)], [r.KIND_HELMET, 3, Vector3(0.0, 0, -1.9)]]
	for k in lay.size():
		var pid: int = r._next_pickup
		r._next_pickup += 1
		r._add_pickup(pid, lay[k][0], 0, lay[k][1], at + lay[k][2] + Vector3(0, -0.05, 0), 0.4 * k)
	for i in 40:
		await get_tree().process_frame
		me.global_position = at
	await _shot(dir.path_join("med_nearby.png"))
	for pid: int in r._pickups.keys():
		r._remove_pickup(pid)
	# The syringe, hurt.
	pitch[0] = 0.0
	me.loadout.syringes = 2
	me.loadout.pills = 3
	me.hp = 40.0
	buttons[0] = NetInput.HEAL
	for i in 6:
		await get_tree().physics_frame
	buttons[0] = 0
	for mark: Array in [[0.7, "cap"], [1.55, "needle_in"], [3.0, "pushing"]]:
		while Loadout.SYRINGE_TIME - me.loadout.heal_left < float(mark[0]) and me.loadout.heal_left > 0.0:
			await get_tree().process_frame
		await _shot(dir.path_join("med_syringe_%s.png" % mark[1]))
	while me.loadout.heal_left > 0.0:
		await get_tree().process_frame
	for i in 10:
		await get_tree().physics_frame
	print("MED after the syringe: health %.0f, syringes %d" % [me.hp, me.loadout.syringes])
	buttons[0] = NetInput.BOOST
	for i in 6:
		await get_tree().physics_frame
	buttons[0] = 0
	for mark: Array in [[0.4, "shake"], [1.3, "tip"]]:
		while Loadout.PILL_TIME - me.loadout.heal_left < float(mark[0]) and me.loadout.heal_left > 0.0:
			await get_tree().process_frame
		await _shot(dir.path_join("med_pills_%s.png" % mark[1]))
	while me.loadout.heal_left > 0.0:
		await get_tree().process_frame
	for i in 10:
		await get_tree().physics_frame
	print("MED after the pills: energy %.0f, pills %d, sounds %s" % [me.loadout.boost, me.loadout.pills, str(r._fx.played)])
	# A hurt leg: the note on the screen; a first-aid kit mends it.
	me.leg_wound = true
	me.bleed_rate = 0.25
	me.loadout.kits = 1
	me.loadout.syringes = 0
	for i in 20:
		await get_tree().physics_frame
	await _shot(dir.path_join("med_leg.png"))
	# Under fire as well: the view narrowed (RangeHud.suppressed).
	r._hud.suppressed()
	await get_tree().process_frame
	await _shot(dir.path_join("med_suppressed.png"))
	buttons[0] = NetInput.HEAL
	for i in 6:
		await get_tree().physics_frame
	buttons[0] = 0
	print("MED the leg: healing with %s" % me.loadout.heal_kind)
	var kit_shot := false
	while me.loadout.heal_left > 0.0:
		await get_tree().process_frame
		# Midway: the gauze wound round the raised forearm (Viewmodel.bandage_hands).
		if not kit_shot and me.loadout.heal_left < Loadout.use_time(me.loadout.heal_kind) * 0.5:
			kit_shot = true
			await _shot(dir.path_join("med_kit.png"))
	for i in 10:
		await get_tree().physics_frame
	print("MED after the kit: leg hurt %s, bleeding %.2f, kits %d" % [me.leg_wound, me.bleed_rate, me.loadout.kits])
	get_tree().quit()
