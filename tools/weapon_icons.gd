extends SceneTree
## The weapons' icons as pictures of our own models (the owner: "like PUBG and Free Fire, the
## weapon's icon a bit realistic"): each weapon side-on, muzzle to the right, in a studio light on a
## transparent ground, cropped to its shape:
##   Godot --path . --resolution 1024x384 --script res://tools/weapon_icons.gd -- <out dir>
## Writes <out dir>/<icon id>.png for rifle, dmr, pistol and shotgun (the ids WeaponData.icon_id()
## gives). The same models the player holds (their licences in docs/ASSETS.md); no marks of makers.

const SIZE := Vector2i(1024, 384)

var _out := ""
var _ids := ["rifle", "dmr", "pistol", "shotgun"]
var _i := 0
var _frame := 0
var _vp: SubViewport
var _holder: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	# A studio: the key light high in front, a cool fill from below the other side, a rim behind.
	for l: Array in [[Vector3(-35, 25, 0), 1.6, Color(1.0, 0.97, 0.92)], [Vector3(25, -150, 0), 0.5, Color(0.8, 0.88, 1.0)],
			[Vector3(-10, 160, 0), 0.9, Color(1, 1, 1)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)


func _build(id: String) -> Node3D:
	var h := Node3D.new()
	_vp.add_child(h)
	match id:
		"rifle":
			load("res://scenes/range/viewmodel.gd").call("build_rifle", h, 0.9)
		"shotgun":
			load("res://scenes/range/shotgun_model.gd").call("build", h)
		"pistol", "dmr":
			var classic: Script = load("res://scenes/range/classic_gun.gd")
			var inner := Node3D.new()
			# (their muzzles point along +Z; ours along -Z, as the viewmodel turns them)
			inner.rotation.y = PI
			h.add_child(inner)
			var gun: Node3D = classic.call("instantiate", "1911" if id == "pistol" else "M14")
			inner.add_child(gun)
			if id == "dmr":
				var at: Variant = classic.call("bone_at", gun, "ATTACH_SCOPE", h)
				if at != null:
					load("res://scenes/range/viewmodel.gd").call("build_scope", h, (at as Transform3D).origin + Vector3(0, 0.04, 0))
	return h


func _process(_dt: float) -> bool:
	_frame += 1
	if _frame == 2:
		_holder = _build(_ids[_i])
		return false
	if _frame == 4:
		# Frame the weapon: the camera on its right side (+X) looking back, so -Z (the muzzle) is to
		# the right of the picture.
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in _holder.find_children("*", "MeshInstance3D", true, false):
			if not mi.visible:
				continue
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		_cam.size = maxf(box.size.z * float(SIZE.y) / float(SIZE.x), box.size.y) * 1.12
		_cam.look_at_from_position(c + Vector3(3.0, 0.0, 0.0), c)
		return false
	if _frame == 8:
		var img := _vp.get_texture().get_image()
		img.save_png(_out.path_join("%s.png" % _ids[_i]))
		print("icon %s saved" % _ids[_i])
		_holder.queue_free()
		_i += 1
		_frame = 0
		return _i >= _ids.size()
	return false
