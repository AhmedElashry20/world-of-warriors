extends Node
## Weapons from the owner's list in a live game, held by the local player seen in third person (the
## body's model must be the one the hands draw: SoldierModel.set_model):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-list-shots=<dir>
## list_<model>.png for the first list weapon of each model in MODELS.

const MODELS := ["AK47", "MP5", "M700", "Tec9"]

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("list-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	print("LIST %d weapons in the loadout" % me.loadout.weapons.size())
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = 0.0
		f.pitch = -0.05
		return f
	me.set_third_person(true)
	for m: String in MODELS:
		var idx := -1
		for i in range(4, me.loadout.weapons.size()):
			if me.loadout.weapons[i].data.model == m:
				idx = i
				break
		if idx < 0:
			print("LIST no list weapon with model %s" % m)
			continue
		me.loadout.primary = idx
		me.loadout.slot = 0
		for i in 50:
			await get_tree().process_frame
		# From the right side, close (the game's camera is behind the body, which hides the weapon).
		var side := Camera3D.new()
		me.get_parent().add_child(side)
		var chest := me.global_position + Vector3(0.0, 1.35, 0.0)
		var right := Basis(Vector3.UP, me.yaw) * Vector3.RIGHT
		side.global_position = chest + right * 2.2 + Vector3(0.0, 0.1, -0.3)
		side.look_at(chest + Basis(Vector3.UP, me.yaw) * Vector3(0.0, 0.0, -0.35))
		side.fov = 35
		side.current = true
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("list_%s.png" % m))
		side.queue_free()
		var sm = me.get("_soldier")
		print("LIST %s: index %d (%s, %s), held %d, body slot %s, long %s, list pistol '%s'" % [m, idx, me.weapon.data.id,
				me.weapon.data.category, me.loadout.held_index(), sm.get("_slot"), sm.get("_long_key"), sm.get("_list_pistol")])
	get_tree().quit()
