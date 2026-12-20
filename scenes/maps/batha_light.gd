extends RefCounted
## High and Ultra only. Light on the pavement, wall and road and a soft
## corona at each bulb share the existing reflection surface and draw call.
const SHADER = preload("res://scenes/maps/batha_light.gdshader")
const QUAD := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]
enum Layer { GLASS, SHUTTER, WALK, BULB }


static func prepare(target: MeshInstance3D, fronts: Array, lamps: Array[Transform3D], colors: Array,
		tags := PackedInt32Array()) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	for i in fronts.size():
		var row: Array = fronts[i]
		st.set_custom(0, Color(float(tags[i]) if not tags.is_empty() else 0.0, 0, 0, 0))
		var mid: Vector2 = row[0]
		var n: Vector2 = row[1]
		var road: Vector2 = row[2]
		var facing := Vector3(n.x, 0.0, n.y)
		var right := Vector3(n.y, 0.0, -n.x)
		var wall := Vector3(mid.x, 0.0, mid.y)
		var sign := wall + facing * 0.21 + Vector3.UP * 2.84
		var hue: Color = colors[i % colors.size()]
		var gap := maxf(0.0, mid.distance_to(road) - float(row[3]))
		_quad(st, Layer.GLASS, sign, hue, facing, gap)
		_quad(st, Layer.SHUTTER, sign - facing * 0.04 - Vector3.UP * 0.53, hue, facing, gap,
				right * 5.7, Vector3.DOWN * 4.3)
		var reach := minf(6.5, gap)
		if reach > 0.25:
			var center := wall + Vector3.UP * 0.153 + facing * (reach * 0.5)
			_quad(st, Layer.WALK, center, hue, facing, reach, right * 6.0, facing * reach)
	# Free-standing lamps do not belong to the last storefront.
	st.set_custom(0, Color(0, 0, 0, 0))
	for lamp in lamps:
		_quad(st, Layer.BULB, lamp.origin + Vector3.UP * 5.8, Color("ffb96e"), Vector3.UP, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("grain", MapKit.wear_noise())
	# Draw the bloom behind the original Arabic lettering.
	mat.render_priority = -1
	target.mesh = st.commit()
	target.material_override = mat
	# The road streak can extend 52 metres towards the eye in the vertex shader.
	target.custom_aabb = target.mesh.get_aabb().grow(56.0)


static func _quad(st: SurfaceTool, layer: int, center: Vector3, hue: Color, facing: Vector3, gap: float,
		width := Vector3.ZERO, depth := Vector3.ZERO) -> void:
	for uv: Vector2 in QUAD:
		st.set_normal(facing)
		st.set_uv(uv)
		st.set_uv2(Vector2(layer, gap))
		st.set_color(hue)
		st.add_vertex(center + width * (uv.x - 0.5) + depth * (uv.y - 0.5))
