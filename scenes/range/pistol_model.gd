class_name PistolModel
extends RefCounted
## A generic semi-automatic pistol built from boxes (our own placeholder until a licensed model is
## added): steel slide with rear serrations and three-dot sights, polymer frame with a stippled
## grip, trigger guard, and a magazine that drops out of the grip on reload. Facing -Z, bore on
## the X = 0 plane, 0.19 m long. Shared by the first-person view and the third-person soldiers.

## Grip tilt (radians): the bottom of the grip sits further back than the top.
const GRIP_TILT := -0.3
const GRIP_CENTRE := Vector3(0.0, -0.083, 0.062)
## How far the slide runs back (its own length, m), firing and locked open on an empty magazine.
const SLIDE_TRAVEL := 0.028

static var _steel: StandardMaterial3D
static var _polymer: StandardMaterial3D
static var _dot: StandardMaterial3D


## Builds the pistol under `parent` (scaled by `size`). Returns, in `parent` space: "muzzle", "sight"
## (top of the rear sight), "grip" (centre of the grip), "mag" (the magazine MeshInstance3D), "slide"
## (its node: moved back along +Z by SLIDE_TRAVEL as it cycles).
static func build(parent: Node3D, size := 1.0) -> Dictionary:
	_make_materials()
	var root := Node3D.new()
	root.scale = Vector3.ONE * size
	parent.add_child(root)
	# Slide (its own node: it runs back on each shot and stays back empty), and the frame under it.
	var slide := Node3D.new()
	slide.name = "Slide"
	root.add_child(slide)
	_box(slide, Vector3(0.0, 0.0, 0.0), Vector3(0.03, 0.033, 0.19), _steel)
	_box(root, Vector3(0.0, -0.025, 0.008), Vector3(0.028, 0.018, 0.168), _polymer)
	# Rail under the frame's front.
	_box(root, Vector3(0.0, -0.036, -0.06), Vector3(0.022, 0.006, 0.05), _polymer)
	# Slide serrations at the back, both sides.
	for side in [-1.0, 1.0]:
		for i in 6:
			_box(slide, Vector3(0.0151 * side, 0.002, 0.05 + i * 0.0065), Vector3(0.0012, 0.022, 0.0025), _polymer)
	# Ejection port.
	_box(slide, Vector3(0.0151, 0.008, -0.005), Vector3(0.0012, 0.012, 0.035), _polymer)
	# Barrel crown at the front of the slide.
	var crown := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0068
	cyl.bottom_radius = 0.0068
	cyl.height = 0.004
	cyl.radial_segments = 12
	crown.mesh = cyl
	crown.material_override = _polymer
	crown.rotation.x = PI * 0.5
	crown.position = Vector3(0.0, 0.003, -0.0955)
	slide.add_child(crown)
	# Sights: two rear posts with a notch between, one front post; a light dot on each.
	for side in [-1.0, 1.0]:
		_box(slide, Vector3(0.0085 * side, 0.0205, 0.084), Vector3(0.007, 0.008, 0.008), _steel)
		_box(slide, Vector3(0.0085 * side, 0.022, 0.0798), Vector3(0.0022, 0.0022, 0.0004), _dot)
	_box(slide, Vector3(0.0, 0.0205, -0.087), Vector3(0.0045, 0.008, 0.006), _steel)
	_box(slide, Vector3(0.0, 0.022, -0.0838), Vector3(0.0022, 0.0022, 0.0004), _dot)
	# Grip (tilted), trigger guard and trigger.
	var grip := Node3D.new()
	grip.position = GRIP_CENTRE
	grip.rotation.x = GRIP_TILT
	root.add_child(grip)
	_box(grip, Vector3.ZERO, Vector3(0.03, 0.105, 0.05), _polymer)
	# Beaver tail over the hand.
	_box(root, Vector3(0.0, -0.03, 0.098), Vector3(0.026, 0.01, 0.018), _polymer)
	_box(root, Vector3(0.0, -0.047, -0.022), Vector3(0.009, 0.004, 0.05), _polymer)
	_box(root, Vector3(0.0, -0.04, -0.047), Vector3(0.009, 0.016, 0.004), _polymer)
	_box(root, Vector3(0.0, -0.039, -0.015), Vector3(0.005, 0.017, 0.004), _steel)
	# Magazine: hidden in the grip but for its base plate.
	var mag := _box(grip, Vector3(0.0, -0.012, 0.002), Vector3(0.024, 0.104, 0.038), _steel)
	_box(mag, Vector3(0.0, -0.054, 0.0), Vector3(0.031, 0.008, 0.05), _polymer)
	var to_parent := func(p: Vector3) -> Vector3: return root.transform * p
	return {"muzzle": to_parent.call(Vector3(0.0, 0.003, -0.097)), "sight": to_parent.call(Vector3(0.0, 0.0245, 0.084)),
		"grip": to_parent.call(GRIP_CENTRE), "mag": mag, "slide": slide}


static func _box(parent: Node3D, at: Vector3, box_size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = box_size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


static func _make_materials() -> void:
	if _steel:
		return
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = Color("2a2c2f")
	_steel.metallic = 0.75
	_steel.roughness = 0.38
	_polymer = StandardMaterial3D.new()
	_polymer.albedo_color = Color("1d1e1f")
	_polymer.roughness = 0.78
	# Stippling: a fine noise as the normal map.
	var noise := FastNoiseLite.new()
	noise.frequency = 0.35
	var tex := NoiseTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.seamless = true
	tex.as_normal_map = true
	tex.bump_strength = 4.0
	tex.noise = noise
	_polymer.normal_enabled = true
	_polymer.normal_texture = tex
	_polymer.uv1_triplanar = true
	_polymer.uv1_scale = Vector3.ONE * 30.0
	_dot = StandardMaterial3D.new()
	_dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dot.albedo_color = Color(0.92, 0.95, 0.85)
