class_name GrenadeModel
extends RefCounted
## A fragmentation grenade built from simple meshes (our own): olive egg-shaped body, a steel fuse
## head with the spoon down one side and the pull ring. About 9 cm tall, centred on its body.

static var _body: StandardMaterial3D
static var _steel: StandardMaterial3D


static func build(parent: Node3D) -> Node3D:
	if _body == null:
		_body = StandardMaterial3D.new()
		_body.albedo_color = Color("4a5032")
		_body.roughness = 0.65
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color("5d5f60")
		_steel.metallic = 0.8
		_steel.roughness = 0.4
	var root := Node3D.new()
	parent.add_child(root)
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.068
	sphere.radial_segments = 12
	sphere.rings = 8
	body.mesh = sphere
	body.material_override = _body
	root.add_child(body)
	var head := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.011
	cyl.bottom_radius = 0.013
	cyl.height = 0.022
	cyl.radial_segments = 10
	head.mesh = cyl
	head.material_override = _steel
	head.position.y = 0.041
	root.add_child(head)
	var spoon := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.012, 0.06, 0.004)
	spoon.mesh = box
	spoon.material_override = _steel
	spoon.position = Vector3(0.0, 0.022, 0.031)
	spoon.rotation.x = -0.18
	root.add_child(spoon)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.009
	torus.outer_radius = 0.012
	torus.rings = 10
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = _steel
	ring.position = Vector3(-0.016, 0.046, 0.0)
	ring.rotation.z = PI * 0.5
	root.add_child(ring)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
