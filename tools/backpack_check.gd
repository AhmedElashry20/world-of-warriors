extends Node
## The backpack in a live game, for a look and a check:
##   godot --path . -- --wow-host --wow-bots=0 --wow-bag-shots=<dir> [--wow-touch]
## Gives the player a second gun, bandages and a kit, opens the backpack (a picture), drops the
## second gun and a roll of bandages through Range.drop_item, and checks they lie on the ground in
## front, are not walked up again, and the backpack shows what is left (a second picture).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("bag-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.global_position = Vector3(0, 0.1, 12)
	var lo := me.loadout
	var shotgun := -1
	for i in lo.weapons.size():
		if lo.weapons[i].data.id == "shotgun":
			shotgun = i
	lo.take(shotgun, 6, 24)
	lo.bandages = 5
	lo.kits = 2
	me.armor = 80.0
	for i in 30:
		await get_tree().process_frame
	r._hud.toggle_bag()
	for i in 20:
		await get_tree().process_frame
	await _shot("bag_open.png")
	var before: int = r._pickups.size()
	r.drop_item("gun2")
	r.drop_item("bandage")
	for i in 60:
		await get_tree().process_frame
	var new_ids: Array = r._pickups.keys().filter(func(id: int) -> bool: return r._pickups[id].get("left_by", 0) == me.peer_id)
	var near := true
	for id: int in new_ids:
		near = near and (r._pickups[id]["pos"] as Vector3).distance_to(me.global_position) < 1.5
	print("BAG dropped: %d on the ground (was %d), left by the player: %d, in front: %s" % [r._pickups.size(), before, new_ids.size(), near])
	print("BAG after: second gun %d, bandages %d, kits %d, slot %d" % [lo.primary2, lo.bandages, lo.kits, lo.slot])
	# Standing on them for a second: not taken back by walking over.
	me.global_position = (r._pickups[new_ids[0]]["pos"] as Vector3) if not new_ids.is_empty() else me.global_position
	for i in 60:
		await get_tree().process_frame
	var still: int = r._pickups.keys().filter(func(id: int) -> bool: return r._pickups[id].get("left_by", 0) == me.peer_id).size()
	print("BAG standing on them: %d still on the ground, second gun %d" % [still, lo.primary2])
	await _shot("bag_after.png")
	print("BAG DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join(name))
