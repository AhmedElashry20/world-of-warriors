class_name PalmImpostor
extends RefCounted
## The far street palms as pictures (the owner's video, Dec 15: GTA 6 draws its far trees so): each
## palm a card turned to the eye, showing the date palm as baked from the nearest of 8 sides
## (tools/bake_palm_impostors.gd), or, seen from high above (from the plane), a card lying over its
## crown with the palm from above. Both models in one atlas, so all the far palms of a square are one
## draw call, against 3 or 4 a model for the palms themselves; 4 triangles a palm against 1,600.
## A square of cards is shown only from `near` metres on (CityMap._draw_palms draws the palms
## themselves nearer), so a near palm never shows as a flat picture.

const ATLAS := "res://assets/textures/impostors/date_palms.png"
const FRAMES := 8
const ROWS := 2
## Per model (date_palm_01, _02), from the bake: the side card's size (metres, square, from the
## palm's foot), the top card's width and the crown's height.
const SIDES := [11.33, 11.17]
const TOPS := [10.65, 11.17]
const HEIGHTS := [11.11, 8.25]

const SHADER := """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 sides;
uniform vec2 tops;
uniform vec2 heights;
uniform float steep_from = 0.62;
varying vec2 atlas_uv;
varying float top_card;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 bx = MODEL_MATRIX[0].xyz;
	vec3 bz = MODEL_MATRIX[2].xyz;
	float scale = length(bx);
	bx /= max(scale, 0.0001);
	bz /= max(length(bz), 0.0001);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - origin;
	float dist = length(to_cam);
	vec3 d = to_cam / max(dist, 0.0001);
	int m = int(INSTANCE_CUSTOM.r + 0.5);
	float side = m == 0 ? sides.x : sides.y;
	float top = m == 0 ? tops.x : tops.y;
	float crown = m == 0 ? heights.x : heights.y;
	bool is_top = UV2.x > 0.5;
	bool steep = d.y > steep_from;
	top_card = is_top ? 1.0 : 0.0;
	float frame = 8.0;
	vec3 pos;
	if (is_top) {
		pos = origin + (bx * (UV.x - 0.5) * top + bz * (UV.y - 0.5) * top + vec3(0.0, crown * 0.92, 0.0)) * scale;
	} else {
		vec3 flat_dir = normalize(vec3(d.x, 0.0, d.z) + vec3(0.0001, 0.0, 0.0));
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), flat_dir));
		float yaw = atan(dot(flat_dir, bx), dot(flat_dir, bz));
		frame = mod(floor(yaw / (6.2831853 / 8.0) + 0.5), 8.0);
		pos = origin + (right * (UV.x - 0.5) * side + vec3(0.0, (1.0 - UV.y) * side, 0.0)) * scale;
	}
	if (is_top != steep) {
		pos = origin;
	}
	VERTEX = pos;
	atlas_uv = vec2((frame + UV.x) / 9.0, (float(m) + UV.y) / 2.0);
}

void fragment() {
	vec4 t = texture(atlas, atlas_uv);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.9;
	NORMAL = top_card > 0.5 ? (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz : normalize(vec3(0.0, 0.35, 1.0));
}
"""

static var _mesh: ArrayMesh
static var _material: ShaderMaterial
## Whether the atlas is there (else the palms are drawn as before).
static func ready() -> bool:
	return ResourceLoader.exists(ATLAS)


## The two cards of one palm: the side card (UV2.x 0) and the top card (UV2.x 1), each a quad whose
## corners the shader places (UV 0..1 across and down).
static func mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for card in 2:
		for uv: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(uv)
			st.set_uv2(Vector2(card, 0))
			st.set_normal(Vector3.UP)
			st.set_color(Color.WHITE)
			st.add_vertex(Vector3(uv.x - 0.5, 1.0 - uv.y, 0.0) * 6.0)
	_mesh = st.commit()
	# (Its corners are placed in the shader: its bounds made big enough for any palm.)
	_mesh.custom_aabb = AABB(Vector3(-6.0, -1.0, -6.0), Vector3(12.0, 14.0, 12.0))
	_mesh.surface_set_material(0, material())
	return _mesh


static func material() -> ShaderMaterial:
	if _material:
		return _material
	var sh := Shader.new()
	sh.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = sh
	_material.set_shader_parameter("atlas", load(ATLAS))
	_material.set_shader_parameter("sides", Vector2(SIDES[0], SIDES[1]))
	_material.set_shader_parameter("tops", Vector2(TOPS[0], TOPS[1]))
	_material.set_shader_parameter("heights", Vector2(HEIGHTS[0], HEIGHTS[1]))
	return _material


## The far palms of `palms` ([transform, model]) under `parent`, in `cell`-metre squares, one draw
## call a square, shown from `near` to `far` metres (to a square's middle). Each palm a little
## lighter or darker, as the palms are.
static func draw(parent: Node3D, palms: Array, cell: float, far: float, near := 0.0) -> int:
	var squares := {}
	for p: Array in palms:
		var x: Transform3D = p[0]
		var key := Vector2i(floori(x.origin.x / cell), floori(x.origin.z / cell))
		if not squares.has(key):
			squares[key] = []
		(squares[key] as Array).append(p)
	for key: Vector2i in squares:
		var list: Array = squares[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = mesh()
		mm.instance_count = list.size()
		for i in list.size():
			var x: Transform3D = list[i][0]
			mm.set_instance_transform(i, x)
			mm.set_instance_custom_data(i, Color(float(list[i][1]), 0, 0, 0))
			var h := hash(Vector2i(roundi(x.origin.x * 7.0), roundi(x.origin.z * 7.0)))
			var dark := float(h % 100) / 100.0 * 0.12
			mm.set_instance_color(i, Color(1.0 - dark, 1.0 - dark, 1.0 - dark * 1.2))
		var mi := MultiMeshInstance3D.new()
		mi.name = "PalmCards_%d_%d" % [key.x, key.y]
		mi.multimesh = mm
		mi.visibility_range_begin = near
		mi.visibility_range_end = far
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	return squares.size()
