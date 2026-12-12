class_name CaseModel
extends RefCounted
## Case Run's case (CaseRun), modelled in code: a hard-shell case in dark olive with steel corners,
## a handle and two latches, about 0.6 x 0.42 x 0.18 m, and over it a soft pillar of light
## (unshaded, fading upward, seen over the roofs) so either side finds it from afar.

const BODY := Color(0.20, 0.23, 0.17)
const STEEL := Color(0.62, 0.63, 0.62)
const BEAM := Color(1.0, 0.78, 0.32)


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Case"
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = BODY
	body_mat.roughness = 0.55
	var steel := StandardMaterial3D.new()
	steel.albedo_color = STEEL
	steel.metallic = 0.9
	steel.roughness = 0.35
	_box(root, Vector3(0.6, 0.42, 0.18), Vector3(0, 0.21, 0), body_mat)
	# The rim round the lid's seam, the corners, the latches and the handle.
	_box(root, Vector3(0.615, 0.03, 0.19), Vector3(0, 0.30, 0), steel)
	for x in [-0.29, 0.29]:
		for y in [0.02, 0.40]:
			_box(root, Vector3(0.05, 0.05, 0.2), Vector3(x, y, 0), steel)
	for x in [-0.17, 0.17]:
		_box(root, Vector3(0.06, 0.06, 0.2), Vector3(x, 0.30, 0), steel)
	_box(root, Vector3(0.2, 0.025, 0.04), Vector3(0, 0.46, 0), steel)
	for x in [-0.09, 0.09]:
		_box(root, Vector3(0.025, 0.05, 0.04), Vector3(x, 0.435, 0), steel)
	# The pillar of light: a tall open cylinder, brightest at the foot.
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.35
	cyl.height = 1.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	cyl.radial_segments = 12
	cyl.rings = 1
	beam.mesh = cyl
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color;
varying float up;
void vertex() { up = VERTEX.y + 0.5; }
void fragment() { ALBEDO = tint.rgb; ALPHA = tint.a * (1.0 - up) * (1.0 - up); }
"""
	var bm := ShaderMaterial.new()
	bm.shader = sh
	bm.set_shader_parameter("tint", Color(BEAM, 0.55))
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	set_beam(root, 60.0)
	return root


## The pillar `h` metres tall, standing on the case.
static func set_beam(root: Node3D, h: float) -> void:
	var beam := root.get_node_or_null("Beam") as MeshInstance3D
	if beam:
		beam.scale = Vector3(1.0, h, 1.0)
		beam.position = Vector3(0, h * 0.5, 0)


static func _box(root: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
