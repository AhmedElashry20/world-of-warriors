extends Node
## Case Run as a player sees it, for a look: the case at the landmark under its pillar of light
## (case_ground.png, from 14 m off), then the player walking over it, the view toward home with the
## banner up (case_picked.png):
##   godot --path . --resolution 1600x720 -- --wow-host --wow-bots=8 --wow-match=case --wow-map=riyadh --wow-case-shots=<dir>


func _ready() -> void:
	Settings.auto_graphics = false
	Settings.graphics = Quality.MEDIUM
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("case-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("case_run") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	var cr: CaseRun = r.case_run
	r.bots_passive = true
	r.bots_hold_fire = true
	var look_at := [cr.pos + Vector3(0, 0.6, 0)]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		var to: Vector3 = look_at[0] - me.eye_position()
		f.yaw = atan2(-to.x, -to.z)
		f.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		return f
	var away := Vector3(cr.pos.x + 10.0, cr.pos.y + 0.1, cr.pos.z + 10.0)
	for i in 90:
		me.global_position = away
		me.velocity = Vector3.ZERO
		me.hp = me.MAX_HP
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("case_ground.png"))
	print("CASE shot ground: case at %s, homes %s / %s" % [cr.pos, cr.homes[0], cr.homes[1]])
	# Picked up: walked over, the banner up, the view toward home.
	var home: Vector2 = cr.homes[r.tdm.team_of(me.peer_id)]
	look_at[0] = Vector3(home.x, cr.pos.y + 1.5, home.y)
	for i in 70:
		me.global_position = Vector3(cr.pos.x, cr.pos.y + 0.1, cr.pos.z) if cr.holder == 0 else me.global_position
		me.velocity = Vector3.ZERO
		me.hp = me.MAX_HP
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("case_picked.png"))
	print("CASE shot picked: holder %d (me %d)" % [cr.holder, me.peer_id])
	get_tree().quit()
