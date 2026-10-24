class_name ZoneView
extends Node3D
## A combat operation's circle in the world: a tall pale-blue curtain standing on the safe circle
## (seen from inside and out), following it as it closes. Drawn only; the server decides who is
## outside.

const HEIGHT := 140.0
const WALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
varying float h;
void vertex() {
	h = VERTEX.y / 140.0 + 0.5;
}
void fragment() {
	float bands = 0.5 + 0.5 * sin(h * 60.0 - TIME * 1.5);
	ALBEDO = mix(vec3(0.35, 0.62, 1.0), vec3(0.75, 0.88, 1.0), bands * 0.4);
	ALPHA = (1.0 - smoothstep(0.0, 0.45, h)) * (0.28 + 0.08 * bands);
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
