extends TestCase
## Traditional dress (Garment) is built into the avatar's own mesh: one skinned surface with skin,
## robe and head cloth told apart by UV2, every vertex bound to a real bone, the robe down to the
## feet, and the same clothes for each townsperson on every machine.


func _avatar(avatar_name: String) -> Node3D:
	return (load("res://assets/characters/%s/%s.fbx" % [avatar_name, avatar_name]) as PackedScene).instantiate()


func _body(avatar: Node3D) -> MeshInstance3D:
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		if mi.skin:
			return mi
	return null


func _check_dress(avatar_name: String, look: Dictionary) -> void:
	var avatar := _avatar(avatar_name)
	var skel: Skeleton3D = avatar.find_children("*", "Skeleton3D", true, false)[0]
	var body := _body(avatar)
	Garment.dress(skel, body, avatar_name, look)
	var mesh := body.mesh
	# One skinned surface per person: each one costs a GPU submission on the test machine.
	check(mesh.get_surface_count() == 1, "%s: dressed into one surface (%d)" % [avatar_name, mesh.get_surface_count()])
	check(body.get_surface_override_material(0) is ShaderMaterial, "%s: drawn with the dressed shader" % avatar_name)
	var binds := body.skin.get_bind_count()
	# Mesh space to skeleton space (the same for every bind).
	var to_skel := skel.get_bone_global_rest(skel.find_bone(body.skin.get_bind_name(0))) * body.skin.get_bind_pose(0)
	if body.skin.get_bind_bone(0) >= 0:
		to_skel = skel.get_bone_global_rest(body.skin.get_bind_bone(0)) * body.skin.get_bind_pose(0)
	var eye_y := skel.get_bone_global_rest(skel.find_bone("Bip01 LEye")).origin.y
	var arrays := mesh.surface_get_arrays(0)
	var bad := 0
	for b: int in arrays[Mesh.ARRAY_BONES]:
		bad += 1 if b < 0 or b >= binds else 0
	check(bad == 0, "%s: every bone index is a bind (%d bad)" % [avatar_name, bad])
	# Lowest and highest point and gold vertices of each part (UV2.x).
	var low := {}
	var high := {}
	var gold := 0
	var robe := 0
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var parts: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for v in verts.size():
		var part := int(round(parts[v].x))
		var y := (to_skel * verts[v]).y
		low[part] = minf(low.get(part, INF), y)
		high[part] = maxf(high.get(part, -INF), y)
		if part == Garment.Part.ROBE:
			robe += 1
			var c := colors[v]
			gold += 1 if Vector3(c.r - Garment.GOLD.r, c.g - Garment.GOLD.g, c.b - Garment.GOLD.b).length() < 0.02 else 0
	check(low.has(Garment.Part.BODY) and low.has(Garment.Part.FACE), "%s: skin and face kept (%s)" % [avatar_name, low.keys()])
	# The lowest robe points are the trouser legs under the skirt, down at the shoes.
	check(low.get(Garment.Part.ROBE, INF) > -0.04 and low.get(Garment.Part.ROBE, INF) < 0.12, "%s: robe reaches the feet and not into the ground (%.3f m)" % [avatar_name, low.get(Garment.Part.ROBE, INF)])
	check(high.get(Garment.Part.ROBE, INF) < eye_y, "%s: robe stays below the eyes (%.2f m)" % [avatar_name, high.get(Garment.Part.ROBE, INF)])
	var cloth_part := Garment.Part.PATTERNED_HEAD_CLOTH if look.get("head", "") == "shemagh" else Garment.Part.HEAD_CLOTH
	check(high.get(cloth_part, -INF) > eye_y + 0.1, "%s: head cloth covers the crown (%.2f m, eyes %.2f m)" % [avatar_name, high.get(cloth_part, -INF), eye_y])
	if look.has("bisht"):
		check(gold > 0 and gold < robe / 4, "%s: bisht has a gold braid (%d of %d robe vertices)" % [avatar_name, gold, robe])
	else:
		check(gold == 0, "%s: no gold without a bisht (%d)" % [avatar_name, gold])
	avatar.free()


func test_thobe_and_shemagh() -> void:
	_check_dress("male_adult_02", {"robe": Color(0.86, 0.86, 0.84), "head": "shemagh"})


func test_abaya_and_tarha() -> void:
	_check_dress("female_adult_04", {"robe": Color(0.03, 0.03, 0.035), "head": "tarha", "female": true})


func test_bisht_over_thobe() -> void:
	_check_dress("male_adult_03", {"robe": Color(0.86, 0.86, 0.84), "head": "ghutra", "bisht": Color(0.22, 0.14, 0.08)})


func test_townsfolk_dress_is_the_same_everywhere() -> void:
	var heads := {}
	var bishts := 0
	for i in Townsfolk.COUNT:
		var a: Array = Townsfolk.AVATARS[i % Townsfolk.AVATARS.size()]
		var look := Townsfolk.look(i, a[1])
		check(look == Townsfolk.look(i, a[1]), "person %d dresses the same on every call" % i)
		if a[1]:
			check(look["head"] == "tarha" and look["robe"] == Townsfolk.ABAYA, "women wear the abaya and tarha")
		heads[look["head"]] = true
		bishts += 1 if look.has("bisht") else 0
	check(heads.has("shemagh") and heads.has("ghutra") and heads.has("tarha"), "the crowd has shemaghs, ghutras and tarhas: %s" % [heads.keys()])
	check(bishts >= 1 and bishts <= Townsfolk.COUNT / 3, "a few men wear a bisht (%d of %d people)" % [bishts, Townsfolk.COUNT])
