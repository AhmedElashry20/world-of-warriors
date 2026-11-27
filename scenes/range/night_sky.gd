class_name NightSky
extends Node3D
## The night sky one finds his way by (SkyNav): the pole star, bright, over north as high as the
## latitude; the moon where the night's light comes from. Drawn on a clear night only (not in the
## rain's cloud), close enough to be inside every graphics tier's view (DIST) and kept round the
## camera, so they stand still in the sky as one moves. Their own glow, no fog.

const DIST := 230.0
## Their size in the sky (degrees): the moon a little larger than the real one's half degree, to
## be found; the star a point with a glow.
const MOON_DEG := 1.3
const STAR_DEG := 0.6

var session: Node
var _star: MeshInstance3D
var _moon: MeshInstance3D


func _ready() -> void:
	_star = _disc(Color(0.85, 0.92, 1.0), STAR_DEG, 5.0, true)
	_moon = _disc(Color(0.98, 0.96, 0.86), MOON_DEG, 1.2, false)


func _disc(col: Color, deg: float, power: float, glow: bool) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	var s := 2.0 * DIST * tan(deg_to_rad(deg) * 0.5) * (4.0 if glow else 1.0)
	q.size = Vector2(s, s)
	m.mesh = q
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color;
uniform float power = 1.0;
uniform bool glow = false;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = glow ? (smoothstep(1.0, 0.0, r) * 0.25 + smoothstep(0.25, 0.0, r)) : (1.0 - smoothstep(0.92, 1.0, r));
	ALBEDO = tint.rgb * power;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tint", col)
	mat.set_shader_parameter("power", power)
	mat.set_shader_parameter("glow", glow)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m


func _process(_dt: float) -> void:
	var clear_night: bool = session != null and String(session.get("time_of_day")) == "night"
	var cam := get_viewport().get_camera_3d()
	_star.visible = clear_night and cam != null
	_moon.visible = _star.visible
	if not _star.visible:
		return
	var at := cam.global_position
	_star.global_position = at + SkyNav.pole_star() * DIST
	var sun: DirectionalLight3D = session.get("_sun")
	var moon_dir := sun.global_basis.z.normalized() if sun else SkyNav.moon(23.0)
	_moon.global_position = at + moon_dir * DIST
