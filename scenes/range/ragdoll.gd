class_name Ragdoll
extends RefCounted
## Physical bones for a Rocketbox (Biped) skeleton, so a killed soldier falls under physics
## instead of vanishing. Built the way Godot's "Create Physical Skeleton" tool builds them: one
## capsule per bone from the bone to its child, the joint at the bone's start, here with cone
## joints along the bone so limbs bend within limits. Presentation only (clients); bodies collide
## with the world (layer 1) but not with players, bullets or each other.

## Bodies are on their own layer: nothing aims at it, and they do not collide with each other.
const LAYER := 1 << 4

## [bone, bone its capsule reaches to (or a length in metres), radius, mass kg, swing deg, twist deg]
const BONES := [
	["Bip01 Pelvis", "Bip01 Spine", 0.13, 12.0, 0.0, 0.0],
	["Bip01 Spine1", "Bip01 Neck", 0.14, 14.0, 25.0, 15.0],
	["Bip01 Head", 0.2, 0.1, 5.0, 35.0, 30.0],
	["Bip01 L UpperArm", "Bip01 L Forearm", 0.055, 2.5, 70.0, 30.0],
	["Bip01 L Forearm", "Bip01 L Hand", 0.045, 1.5, 70.0, 20.0],
	["Bip01 R UpperArm", "Bip01 R Forearm", 0.055, 2.5, 70.0, 30.0],
	["Bip01 R Forearm", "Bip01 R Hand", 0.045, 1.5, 70.0, 20.0],
	["Bip01 L Thigh", "Bip01 L Calf", 0.08, 8.0, 50.0, 15.0],
	["Bip01 L Calf", "Bip01 L Foot", 0.06, 4.0, 60.0, 10.0],
	["Bip01 R Thigh", "Bip01 R Calf", 0.08, 8.0, 50.0, 15.0],
	["Bip01 R Calf", "Bip01 R Foot", 0.06, 4.0, 60.0, 10.0],
]


## Adds a PhysicalBoneSimulator3D with the bodies under `skel`, not simulating yet.
static func build(skel: Skeleton3D) -> PhysicalBoneSimulator3D:
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "Ragdoll"
	sim.active = false
	skel.add_child(sim)
	for spec: Array in BONES:
		var bone := skel.find_bone(spec[0])
		if bone < 0:
			continue
		# The capsule runs from the bone to the child (in the bone's own space).
		var tip: Vector3
		if spec[1] is String:
			var child := skel.find_bone(spec[1])
			tip = skel.get_bone_global_rest(bone).affine_inverse() * skel.get_bone_global_rest(child).origin
		else:
			tip = Vector3(float(spec[1]), 0.0, 0.0)
		var half := tip.length() * 0.5
		var radius: float = spec[2]
		var shape := CapsuleShape3D.new()
		shape.radius = radius
		shape.height = maxf(half * 2.0, radius * 2.0 + 0.01)
		var col := CollisionShape3D.new()
		col.shape = shape
		# Capsules are upright (Y); the body looks down its -Z towards the child.
		col.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		var up := Vector3.UP if not Vector3.UP.cross(tip).is_zero_approx() else Vector3.BACK
		var body_basis := Basis.looking_at(tip, up)
		var pb := PhysicalBone3D.new()
		pb.name = String(spec[0]).replace(" ", "_")
		pb.bone_name = spec[0]
		pb.add_child(col)
		pb.body_offset = Transform3D(body_basis, body_basis * Vector3(0, 0, -half))
		# The joint sits at the bone's start, its X (the cone's axis) along the bone.
		pb.joint_offset = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, half))
		pb.mass = spec[3]
		pb.friction = 0.8
		pb.linear_damp = 0.1
		pb.angular_damp = 1.5
		pb.collision_layer = LAYER
		pb.collision_mask = 1
		if float(spec[4]) > 0.0:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", float(spec[4]))
			pb.set("joint_constraints/twist_span", float(spec[5]))
		sim.add_child(pb)
	return sim


## The arms' own start down (m/s) on top: limp, not held up.
const ARMS_DROP := Vector3(0.0, -2.2, 0.0)


## Starts the fall: every body takes the soldier's `velocity` plus `push` (m/s) on the upper body.
static func fall(sim: PhysicalBoneSimulator3D, velocity: Vector3, push: Vector3) -> void:
	sim.active = true
	sim.physical_bones_start_simulation()
	for pb: PhysicalBone3D in sim.get_children():
		var upper: bool = pb.bone_name in ["Bip01 Spine1", "Bip01 Head"]
		# (The arms let go: dropped as the body goes, not held out ahead stiff in the aim.)
		var arm: bool = pb.bone_name.contains("Arm") or pb.bone_name.contains("Forearm")
		pb.linear_velocity = velocity + (push if upper else push * 0.4) + (ARMS_DROP if arm else Vector3.ZERO)


static func stop(sim: PhysicalBoneSimulator3D) -> void:
	sim.physical_bones_stop_simulation()
	sim.active = false
