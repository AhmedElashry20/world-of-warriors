extends Node
## Loot as it lies on the ground, for a look: the three grenades (frag, smoke, flash) and a
## bandage roll 2 m in front of the player on the range, the view tipped down to them:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-loot-shots=<dir>


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("loot-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.pitch = -0.6
		return f
	me.global_position = Vector3(0, 0.1, 14)
	var kinds := [r.KIND_FRAG, r.KIND_SMOKE, r.KIND_FLASH, r.KIND_BANDAGE]
	for k in kinds.size():
		var pid: int = r._next_pickup
		r._next_pickup += 1
		r._add_pickup(pid, kinds[k], 0, 0, me.global_position + Vector3(-0.75 + k * 0.5, -0.05, -2.0), 0.3 * k)
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("loot_grenades.png"))
	print("LOOT shot: %d pickups" % r._pickups.size())
	get_tree().quit()
