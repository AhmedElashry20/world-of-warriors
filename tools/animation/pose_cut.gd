extends SceneTree
## A baked clip cut to its pose at one time (two keys a track, as SoldierModel.pose_at), for a held pose
## shipped without the rest of its clip:
##   godot --headless --path . --script res://tools/animation/pose_cut.gd -- <clip.res> <seconds> <out.res>
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var anim: Animation = load(a[0])
	var at := float(a[1])
	var out := Animation.new()
	out.length = 0.5
	out.loop_mode = Animation.LOOP_LINEAR
	for t in anim.get_track_count():
		var kind := anim.track_get_type(t)
		if kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_ROTATION_3D:
			continue
		var o := out.add_track(kind)
		out.track_set_path(o, anim.track_get_path(t))
		for k in [0.0, out.length]:
			if kind == Animation.TYPE_POSITION_3D:
				out.position_track_insert_key(o, k, anim.position_track_interpolate(t, at))
			else:
				out.rotation_track_insert_key(o, k, anim.rotation_track_interpolate(t, at))
	print("saved ", ResourceSaver.save(out, a[2]) == OK)
	quit()
