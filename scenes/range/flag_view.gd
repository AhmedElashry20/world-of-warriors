class_name FlagView
extends Node3D
## Domination's flags in the world: a pole with a banner over a ring on the ground at each flag,
## the banner in the colour of the team holding it (white: nobody), the letter floating above.

var session: Node
var _flags: Array = []


func _process(_dt: float) -> void:
	var d: Domination = session.get("dom") if session else null
	visible = d != null
	if d == null:
		return
	if _flags.is_empty():
		for i in 3:
			_flags.append(_build(i))
	var tdm: TdmMatch = session.get("tdm")
	var mine := tdm.team_of(session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1) if tdm else 0
	for i in 3:
		var node: Node3D = _flags[i]
		var p := d.position(i)
		node.global_position = Vector3(p.x, 0.0, p.y)
		var owner: int = d.flags[i][2]
		var col := Color(0.92, 0.92, 0.9) if owner < 0 else (Color("5aa0d8") if owner == mine else Color("d0614b"))
		(node.get_meta("banner") as StandardMaterial3D).albedo_color = col
		(node.get_meta("ring") as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.35)


func _build(i: int) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.06
	cm.height = 5.0
	pole.mesh = cm
	pole.position = Vector3(0, 2.5, 0)
	root.add_child(pole)
	var banner := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.3, 0.8, 0.03)
	banner.mesh = bm
	banner.position = Vector3(0.7, 4.4, 0)
	var bmat := StandardMaterial3D.new()
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	banner.material_override = bmat
	root.add_child(banner)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = Domination.RADIUS - 0.15
	tm.outer_radius = Domination.RADIUS
	tm.rings = 48
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.1, 1)
	ring.position = Vector3(0, 0.05, 0)
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = rmat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	var letter := Label3D.new()
	letter.text = Domination.LETTERS[i]
	letter.font_size = 96
	letter.pixel_size = 0.01
	letter.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	letter.no_depth_test = true
	letter.outline_size = 16
	letter.position = Vector3(0, 6.2, 0)
	root.add_child(letter)
	root.set_meta("banner", bmat)
	root.set_meta("ring", rmat)
	return root
