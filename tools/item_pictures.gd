extends SceneTree
## Pictures of things the owner has not sent one for, from our own models (GearModel), in the
## manner of his (assets/ui/items: the thing alone, three-quarter view, studio light, clear ground):
##   Godot --path . --resolution 512x512 --script res://tools/item_pictures.gd -- <out dir>
## Writes <out dir>/item_pills.png (256 x 256): the bottle with a few capsules spilled by it; and
## item_laser.png: the laser module (AttachmentModel.laser), its red window towards the viewer.

const SIZE := Vector2i(512, 512)
const OUT := Vector2i(256, 256)

var _out := ""
var _ids := ["pills", "laser"]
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
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.environment.ambient_light_energy = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_vp.add_child(env)
	for l: Array in [[Vector3(-40, 35, 0), 2.2, Color(1.0, 0.97, 0.92)], [Vector3(20, -140, 0), 0.5, Color(0.8, 0.88, 1.0)],
			[Vector3(-15, 170, 0), 0.9, Color(1, 1, 1)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_vp.add_child(_cam)


func _capsule(parent: Node3D, at: Vector3, rot: Vector3) -> void:
	# Two halves: orange and white.
	for half in [[-1.0, Color(0.95, 0.5, 0.12)], [1.0, Color(0.95, 0.94, 0.9)]]:
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.0055
		cm.height = 0.02
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = half[1]
		m.roughness = 0.25
		mi.material_override = m
		var node := Node3D.new()
		node.position = at
		node.rotation = rot
		parent.add_child(node)
		mi.position = Vector3(0, float(half[0]) * 0.006, 0)
		node.add_child(mi)


func _build(id: String) -> Node3D:
	var h := Node3D.new()
	_vp.add_child(h)
	match id:
		"pills":
			var b := GearModel.pills(h)
			b.rotation.y = 0.5
			_capsule(h, Vector3(0.045, 0.006, 0.03), Vector3(PI * 0.5, 0.7, 0))
			_capsule(h, Vector3(0.06, 0.006, -0.01), Vector3(PI * 0.5, -0.3, 0))
			_capsule(h, Vector3(0.035, 0.006, 0.055), Vector3(PI * 0.5, 1.6, 0))
		"laser":
			var l := AttachmentModel.laser(4.0)
			# Its window turned towards the camera's side, a little down, so the red shows.
			l.rotation = Vector3(-0.15, PI * 0.78, 0.1)
			h.add_child(l)
	return h


func _process(_dt: float) -> bool:
	_frame += 1
	if _frame == 2:
		_holder = _build(_ids[_i])
		return false
	if _frame == 4:
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in _holder.find_children("*", "MeshInstance3D", true, false):
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		_cam.size = box.size.length() * 0.95
		# A three-quarter view from a little above.
		_cam.look_at_from_position(c + Vector3(0.6, 0.45, 0.8).normalized() * 2.0, c)
		return false
	if _frame == 8:
		var img := _vp.get_texture().get_image()
		img.resize(OUT.x, OUT.y, Image.INTERPOLATE_LANCZOS)
		img.save_png(_out.path_join("item_%s.png" % _ids[_i]))
		print("picture item_%s saved" % _ids[_i])
		_holder.queue_free()
		_i += 1
		_frame = 0
		return _i >= _ids.size()
	return false
