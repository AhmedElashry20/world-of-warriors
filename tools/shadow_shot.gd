extends Node
## The own body's shadow seen from the eyes: the player stands with the sun behind and looks down
## at the ground ahead, standing still and then crouched.
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-shadow-shot=<dir>
## Writes shadow_stand.png and shadow_crouch.png.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("shadow-shot", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(3.0).timeout
	# (The software renderer here picks the low tier by itself; the body's shadow is from medium.)
	Settings.auto_graphics = false
	Settings.graphics = Quality.MEDIUM
	Settings.shadows = true
	r._apply_graphics()
	# Facing away from the sun (so the shadow falls ahead), looking down.
	var to_sun: Vector3 = r.sun_direction()
	var yaw := atan2(to_sun.x, to_sun.z)
	var buttons := [0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		f.pitch = -1.3
		f.buttons = buttons[0]
		return f
	await get_tree().create_timer(2.0).timeout
	var me: NetPlayer = r.local_player
	var geo: Array = me._visual.find_children("*", "GeometryInstance3D", true, false)
	print("SHADOW body visible %s, %d meshes, first casts %s; to sun %s; graphics %d shadows %s" % [me._visual.visible, geo.size(), geo[0].cast_shadow if geo.size() > 0 else -1, to_sun, Settings.graphics, Settings.shadows])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("shadow_stand.png"))
	buttons[0] = NetInput.CROUCH
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("shadow_crouch.png"))
	print("SHADOW shots in ", _dir)
	get_tree().quit()
