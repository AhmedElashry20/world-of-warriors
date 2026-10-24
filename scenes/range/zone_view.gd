class_name ZoneView
extends Node3D
## A combat operation's circle in the world: a tall pale-blue curtain standing on the safe circle
## (seen from inside and out), following it as it closes. Drawn only; the server decides who is
## outside.

const HEIGHT := 140.0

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
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.35, 0.6, 1.0, 0.22)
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
