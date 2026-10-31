extends Node
## Free look (PUBG's eye button) in third person, with the touch controls:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-touch --wow-free-look-shots=<dir>
## free_look_before.png, free_look_held.png (the eye held and dragged), free_look_after.png (let
## go, 0.6 s on); each with the player's facing and the camera's printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("free-look-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("touch") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	var tc: TouchControls = r.touch
	for i in 40:
		await get_tree().process_frame
	await _shot(me, "before")
	var at := tc._centre(["look", TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "look")[0][1]])
	tc._touch(7, at, true)
	for i in 30:
		tc._drag(7, at + Vector2(-12.0 * i, 0), Vector2(-12, 0))
		await get_tree().process_frame
	for i in 20:
		await get_tree().process_frame
	await _shot(me, "held")
	tc._touch(7, at, false)
	for i in 36:
		await get_tree().process_frame
	await _shot(me, "after")
	get_tree().quit()


func _shot(me: NetPlayer, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("free_look_%s.png" % name))
	print("FREELOOK %s: the player faces %.0f deg, the camera %.0f deg" % [name, rad_to_deg(me.yaw), rad_to_deg(me.camera.global_rotation.y)])
