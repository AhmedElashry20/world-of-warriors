extends Node
## Shots at the range's car and a weapon switch, the sounds counted:
##   godot --path . -- --wow-host --wow-bots=0 --wow-metal-check=1

func _ready() -> void:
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
	var car: Node3D = r.vehicles.values()[0]
	var back := car.global_transform.basis.x
	me.global_position = car.global_position + back * 7.0 + Vector3(0, 0.1, 0)
	var to := car.global_position + Vector3(0, 0.8, 0) - (me.global_position + Vector3(0, 1.6, 0))
	var yaw := atan2(-to.x, -to.z)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	var t := [0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		t[0] += 1
		f.yaw = yaw
		f.pitch = pitch
		# Three single shots, then the pistol drawn.
		if t[0] in [20, 40, 60]:
			f.buttons = NetInput.FIRE
		if t[0] > 90:
			f.buttons = NetInput.SECONDARY
		return f
	r._fx.played.clear()
	await get_tree().create_timer(2.5).timeout
	print("METAL played %s" % r._fx.played)
	quit_now()


func quit_now() -> void:
	get_tree().quit()
