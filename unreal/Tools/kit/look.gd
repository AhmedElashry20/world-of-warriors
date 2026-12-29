extends SceneTree
## Pictures of what kit.cpp has made, without the engine (Godot, used only to look):
##   Godot --rendering-driver opengl3 --script look.gd -- <folder of .kit> <WowKit.ush> <out folder> "name|size|x,y,z;..."
## Each piece is drawn with the very material the game has (its words turned into this renderer's).

var from := ""
var stuff: ShaderMaterial


func _initialize() -> void:
	_run.call_deferred()


func _material(path: String) -> ShaderMaterial:
	var code := FileAccess.get_file_as_string(path).replace("#pragma once", "")
	for pair: Array in [["float2", "vec2"], ["float3", "vec3"], ["float4", "vec4"], ["lerp(", "mix("], ["frac(", "fract("], ["fmod(", "mod("]]:
		code = code.replace(pair[0], pair[1])
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
varying vec3 at_;
varying vec3 way;
varying vec4 kit_a;
varying vec4 kit_b;
float saturate(float x) { return clamp(x, 0.0, 1.0); }
""" + code + """
void vertex() { at_ = vec3(VERTEX.x, VERTEX.z, VERTEX.y) * 100.0; way = vec3(NORMAL.x, NORMAL.z, NORMAL.y); kit_a = CUSTOM0; kit_b = CUSTOM1; }
void fragment()
{
	vec3 c; vec3 n; float r; float m; float o;
	KitStuff(at_, normalize(way), max(length(dFdx(at_)), length(dFdy(at_))), kit_a.rgb, kit_b.x, kit_b.y, kit_b.z, kit_a.a, kit_b.w, c, n, r, m, o);
	ALBEDO = c * mix(1.0, o, 0.35); ROUGHNESS = r; METALLIC = m; AO = o; AO_LIGHT_AFFECT = 0.45;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n.x, n.z, n.y, 0.0)).xyz);
}
"""
	var out := ShaderMaterial.new()
	out.shader = sh
	return out


func _mesh(path: String) -> ArrayMesh:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_32() != 0x54494B57:
		return null
	var nv := f.get_32()
	var nt := f.get_32()
	var v := f.get_buffer(nv * 64).to_float32_array()
	var ix := f.get_buffer(nt * 12).to_int32_array()
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var a := PackedFloat32Array()
	var b := PackedFloat32Array()
	for i in nv:
		var k := i * 16
		p.append(Vector3(v[k], v[k + 1], v[k + 2]))
		n.append(Vector3(v[k + 3], v[k + 4], v[k + 5]))
		a.append_array([v[k + 6], v[k + 7], v[k + 8], v[k + 9]])
		b.append_array([v[k + 12], v[k + 13], v[k + 14], v[k + 15]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_CUSTOM0] = a
	arr[Mesh.ARRAY_CUSTOM1] = b
	arr[Mesh.ARRAY_INDEX] = ix
	var out := ArrayMesh.new()
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return out


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	from = args[0]
	stuff = _material(args[1])
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.50, 0.53, 0.57)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.78, 0.85, 1.0)
	e.ambient_light_energy = 0.42
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.75, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 6.0
	root.add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation = Vector3(-0.35, -2.4, 0.0)
	back.light_energy = 0.35
	root.add_child(back)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8, 8)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.46, 0.43, 0.38)
	grey.roughness = 0.95
	plane.material = grey
	floor_.mesh = plane
	root.add_child(floor_)
	var cam := Camera3D.new()
	cam.near = 0.01
	cam.fov = 28
	root.add_child(cam)
	cam.current = true
	root.size = Vector2i(900, 700)
	root.msaa_3d = Viewport.MSAA_4X
	DisplayServer.window_set_size(Vector2i(900, 700))
	for one in args[3].split(";", false):
		var bits := one.split("|")
		var thing := Node3D.new()
		root.add_child(thing)
		var box := AABB()
		var any := false
		for file in DirAccess.get_files_at(from):
			if file.begins_with(bits[0] + "."):
				var mi := MeshInstance3D.new()
				mi.mesh = _mesh(from + "/" + file)
				mi.material_override = stuff
				thing.add_child(mi)
				box = mi.mesh.get_aabb() if not any else box.merge(mi.mesh.get_aabb())
				any = true
		if not any:
			print("nothing named ", bits[0])
			continue
		floor_.position.y = box.position.y - 0.0003
		var mid := box.get_center()
		var way := Vector3(-0.5, 0.75, -0.8)
		if bits.size() > 2:
			var q := bits[2].split_floats(",")
			way = Vector3(q[0], q[1], q[2])
		if bits.size() > 3:
			var q := bits[3].split_floats(",")
			mid = Vector3(q[0], q[1], q[2])
		var far := float(bits[1]) if bits.size() > 1 and float(bits[1]) > 0.0 else box.size.length() * 0.62 / tan(deg_to_rad(14.0))
		cam.look_at_from_position(mid + way.normalized() * far, mid, Vector3.UP)
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(args[2] + "/" + bits[0] + (("_" + bits[4]) if bits.size() > 4 else "") + ".jpg", 0.92)
		print(bits[0], " ", box.size)
		thing.queue_free()
	quit()
