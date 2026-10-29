class_name ZoneView
extends Node3D
## A combat operation's circle in the world: a tall blue wall standing on the safe circle (seen
## from inside and out), PUBG's, following it as it closes. Drawn only; the server decides who is
## outside.

const HEIGHT := 140.0
const WALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// The circle's radius (m): the stripes keep their spacing (STRIPE m) whatever its size.
uniform float radius = 100.0;
varying float h;
void vertex() {
	h = VERTEX.y / 140.0 + 0.5;
}
void fragment() {
	// PUBG's blue wall: thin bright stripes running up it, a slow band sweeping down, a glowing
	// foot where it meets the ground; strong low down, fading out high up.
	float around = UV.x * 6.2832 * radius / 4.0;
	float stripes = smoothstep(0.85, 1.0, 0.5 + 0.5 * sin(around + h * 18.0 - TIME * 2.0));
	float sweep = smoothstep(0.92, 1.0, 0.5 + 0.5 * sin(h * 40.0 + TIME * 2.6));
	float foot = 1.0 - smoothstep(0.0, 0.035, h);
	vec3 deep = vec3(0.08, 0.32, 0.95);
	vec3 bright = vec3(0.55, 0.85, 1.0);
	ALBEDO = mix(deep, bright, clamp(stripes * 0.7 + sweep * 0.5 + foot, 0.0, 1.0));
	float fade = 1.0 - smoothstep(0.05, 0.6, h);
	ALPHA = clamp(fade * (0.34 + 0.3 * stripes + 0.2 * sweep) + foot * 0.5, 0.0, 0.85);
}
"""

var session: Node
var _wall: MeshInstance3D


func _ready() -> void:
	_wall = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = HEIGHT
	cyl.radial_segments = 96
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_wall.mesh = cyl
	# Brighter towards the ground and fading out upwards, with slow bands rising through it (the
	# flat curtain read as a dark wall from inside).
	var sh := Shader.new()
	sh.code = WALL_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	_wall.material_override = m
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.visible = false
	add_child(_wall)


func _process(_dt: float) -> void:
	var z: ShrinkingZone = session.get("zone") if session else null
	_wall.visible = z != null and z.radius > 0.5
	if not _wall.visible:
		return
	_wall.position = Vector3(z.centre.x, HEIGHT * 0.5 - 2.0, z.centre.y)
	_wall.scale = Vector3(z.radius, 1.0, z.radius)
	(_wall.material_override as ShaderMaterial).set_shader_parameter("radius", z.radius)
