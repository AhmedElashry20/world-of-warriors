class_name Gear
extends RefCounted
## Kit worn over NIMR (the owner's character), each a model fixed to one of his bones so it moves
## with him: the backpack on his back (PUBG's), knee pads on his knees. Each is fitted by its own
## size: scaled so its longest side is `size` metres, centred at `at` (metres, in the body's frame
## at rest: X to his left, Y up, Z the way he faces), turned `turn` (radians about X, Y, Z).
## Models: DanlyVostok's "Low Poly Game Ready Military Tactical Backpack" and RivierKlee's "knee
## pad" (Sketchfab, CC BY 4.0; CREDITS.md).

const PIECES := [
	{"name": "backpack", "path": "res://assets/gear/backpack/backpack.glb", "bone": "CC_Base_Spine02",
		"size": 0.6, "at": Vector3(0.0, 1.26, -0.24), "turn": Vector3.ZERO},
	{"name": "knee_l", "path": "res://assets/gear/kneepad/kneepad.glb", "bone": "CC_Base_L_KneeShareBone",
		"size": 0.17, "at": Vector3(0.12, 0.5, 0.07), "turn": Vector3.ZERO},
	{"name": "knee_r", "path": "res://assets/gear/kneepad/kneepad.glb", "bone": "CC_Base_R_KneeShareBone",
		"size": 0.17, "at": Vector3(-0.12, 0.5, 0.07), "turn": Vector3.ZERO},
]
## Each model's parts dressed in code (mesh name start -> [albedo, normal, occlusion or ""]): the
## backpack's file uses glTF's old specular-glossiness materials, which drew black; the knee pads
## came blue and orange and glossy, re-coloured to the owner's dark olive and black, matt.
const DRESS := {
	"backpack": {"default645456": ["backpack_0.jpg", "backpack_2.png", "backpack_3.png"],
		"default00112331": ["backpack_4.png", "backpack_6.png", "backpack_7.png"]},
	"knee": {"kneepads": ["kneepad_olive.jpg", "kneepad_1.png", ""], "part1": ["straps_dark.jpg", "kneepad_3.png", ""]},
}
## Maps toned over their own colour: the backpack's canvas map is a pale grey that read as a white
## bag on the soldier's back in the lobby's sun, next to the sand camo (Dec 14, close-up review);
## toned to a coyote canvas. (Its straps' map, backpack_4, is already dark.)
const GEAR_TONE := {"backpack_0.jpg": Color(0.74, 0.66, 0.53)}
static var _dressed := {}


## Puts the kit on the NIMR scene `nimr` (instanced, at rest, in the tree): one BoneAttachment3D
## per piece. Returns the pieces put on.
static func wear(nimr: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	# (perf_off "gear": none, for measuring what it costs a phone.)
	var settings: Node = nimr.get_tree().root.get_node_or_null("Settings") if nimr.is_inside_tree() else null
	if settings and "gear" in settings.perf_off:
		return out
	var skel: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	for p: Dictionary in PIECES:
		if not ResourceLoader.exists(p["path"]) or skel.find_bone(p["bone"]) < 0:
			continue
		var hold := BoneAttachment3D.new()
		hold.bone_name = p["bone"]
		skel.add_child(hold)
		var piece := Node3D.new()
		piece.name = p["name"]
		hold.add_child(piece)
		var model: Node3D = (load(p["path"]) as PackedScene).instantiate()
		piece.add_child(model)
		# Its size and middle, in its own frame.
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			var b := model.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		_dress(model, String(p["path"]).get_base_dir() + "/", DRESS["backpack" if p["name"] == "backpack" else "knee"])
		# (The knee pads: too small and close to the leg for a shadow of their own; the leg's covers them.)
		if p["name"] != "backpack":
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var k := float(p["size"]) / maxf(box.get_longest_axis_size(), 0.001)
		model.scale = Vector3.ONE * k
		model.position = -box.get_center() * k
		# Placed in the body's frame (NIMR's root), whatever the bone's own axes.
		var turn: Vector3 = p["turn"]
		piece.global_transform = nimr.global_transform * Transform3D(Basis.from_euler(turn), p["at"])
		out.append(piece)
	return out


static func _dress(model: Node3D, dir: String, parts: Dictionary) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for start: String in parts:
			if not String(mi.name).begins_with(start):
				continue
			var maps: Array = parts[start]
			var key: String = dir + String(maps[0])
			if not _dressed.has(key):
				var m := StandardMaterial3D.new()
				m.albedo_texture = load(dir + String(maps[0]))
				m.normal_enabled = true
				m.normal_texture = load(dir + String(maps[1]))
				if String(maps[2]) != "":
					m.ao_enabled = true
					m.ao_texture = load(dir + String(maps[2]))
				m.roughness = 0.85
				m.metallic = 0.0
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.albedo_color = GEAR_TONE.get(String(maps[0]), Color.WHITE)
				_dressed[key] = m
			mi.material_override = _dressed[key]
