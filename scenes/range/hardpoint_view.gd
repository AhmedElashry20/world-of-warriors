class_name HardpointView
extends Node3D
## Hardpoint's zone in the world: a ring on the ground and a low see-through wall around it, in
## the colour of whoever holds it (white: nobody; flashing: contested), and a light column above
## so it is found from afar.

var session: Node
var _ring_mat: StandardMaterial3D
var _wall_mat: StandardMaterial3D
var _built := false


func _process(_dt: float) -> void:
	var h: Hardpoint = session.get("hardpoint") if session else null
	visible = h != null
	if h == null:
		return
	if not _built:
		_build()
	var p := h.position()
	global_position = Vector3(p.x, 0.0, p.y)
	var tdm: TdmMatch = session.get("tdm")
	var mine := tdm.team_of(session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1) if tdm else 0
	var col := Color(0.92, 0.92, 0.9)
	if h.holder == Hardpoint.CONTESTED:
		col = Color(1.0, 0.8, 0.3).lerp(Color(0.92, 0.92, 0.9), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
	elif h.holder == 0 or h.holder == 1:
		col = Color("5aa0d8") if h.holder == mine else Color("d0614b")
	_ring_mat.albedo_color = Color(col, 0.6)
	_wall_mat.albedo_color = Color(col, 0.14)


func _build() -> void:
	_built = true
	_ring_mat = _unshaded()
	_wall_mat = _unshaded()
	_wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = Hardpoint.RADIUS - 0.2
	tm.outer_radius = Hardpoint.RADIUS
	tm.rings = 64
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.1, 1)
	ring.position.y = 0.05
	ring.material_override = _ring_mat
	add_child(ring)
	var wall := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = Hardpoint.RADIUS
	cm.bottom_radius = Hardpoint.RADIUS
	cm.height = 2.2
	cm.radial_segments = 48
	cm.cap_top = false
	cm.cap_bottom = false
	wall.mesh = cm
	wall.position.y = 1.1
	wall.material_override = _wall_mat
	add_child(wall)
	var column := MeshInstance3D.new()
	var col_mesh := CylinderMesh.new()
	col_mesh.top_radius = 0.35
	col_mesh.bottom_radius = 0.35
	col_mesh.height = 40.0
	col_mesh.radial_segments = 12
	column.mesh = col_mesh
	column.position.y = 20.0
	column.material_override = _wall_mat
	add_child(column)
	for m: MeshInstance3D in [ring, wall, column]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _unshaded() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m
