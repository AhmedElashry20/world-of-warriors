extends TestCase
## Traditional dress (Garment) is built into the avatar's own mesh: one skinned mesh with the
## robe and head cloth as extra surfaces, every vertex bound to a real bone, the robe down to
## the feet, and the same clothes for each townsperson on every machine.


func _avatar(avatar_name: String) -> Node3D:
	return (load("res://assets/characters/%s/%s.fbx" % [avatar_name, avatar_name]) as PackedScene).instantiate()


func _body(avatar: Node3D) -> MeshInstance3D:
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		if mi.skin:
			return mi
	return null


func _check_dress(avatar_name: String, look: Dictionary, parts := 2) -> void:
	var avatar := _avatar(avatar_name)
	var skel: Skeleton3D = avatar.find_children("*", "Skeleton3D", true, false)[0]
	var body := _body(avatar)
	var before := body.mesh.get_surface_count()
	Garment.dress(skel, body, avatar_name, look)
	var mesh := body.mesh
	check(mesh.get_surface_count() >= before + 1, "%s: robe and head cloth added (%d -> %d surfaces)" % [avatar_name, before, mesh.get_surface_count()])
	var dressed := 0
	var binds := body.skin.get_bind_count()
	# Mesh space to skeleton space (the same for every bind).
	var to_skel := skel.get_bone_global_rest(skel.find_bone(body.skin.get_bind_name(0))) * body.skin.get_bind_pose(0)
	if body.skin.get_bind_bone(0) >= 0:
		to_skel = skel.get_bone_global_rest(body.skin.get_bind_bone(0)) * body.skin.get_bind_pose(0)
	var eye_y := skel.get_bone_global_rest(skel.find_bone("Bip01 LEye")).origin.y
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var bad := 0
		for b: int in arrays[Mesh.ARRAY_BONES]:
			bad += 1 if b < 0 or b >= binds else 0
		check(bad == 0, "%s surface %d: every bone index is a bind (%d bad)" % [avatar_name, s, bad])
		if body.get_surface_override_material(s) == null:
			continue
		dressed += 1
		var low := INF
		var high := -INF
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var y := (to_skel * v).y
			low = minf(low, y)
			high = maxf(high, y)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		if dressed == 3:
			# The bisht: its own colour and the gold braid, from the shoulders to above the robe's hem.
			var gold := 0
			for c in colors:
				gold += 1 if Vector3(c.r - Garment.GOLD.r, c.g - Garment.GOLD.g, c.b - Garment.GOLD.b).length() < 0.02 else 0
			check(gold > 0 and gold < colors.size() / 2, "%s: bisht has a gold braid (%d of %d vertices)" % [avatar_name, gold, colors.size()])
			check(low > 0.1 and high < eye_y, "%s: bisht hangs from the shoulders to above the hem (%.2f..%.2f m)" % [avatar_name, low, high])
		elif dressed == 1:
			# The lowest robe points are the trouser legs under the skirt, down at the shoes.
			check(low > -0.04 and low < 0.12, "%s: robe reaches the feet and not into the ground (%.3f m)" % [avatar_name, low])
			check(high < eye_y, "%s: robe stays below the eyes (%.2f m)" % [avatar_name, high])
		else:
			check(high > eye_y + 0.1, "%s: head cloth covers the crown (%.2f m, eyes %.2f m)" % [avatar_name, high, eye_y])
	check(dressed == parts, "%s: every garment has a cloth material (%d of %d)" % [avatar_name, dressed, parts])
	avatar.free()


func test_thobe_and_shemagh() -> void:
	_check_dress("male_adult_02", {"robe": Color(0.86, 0.86, 0.84), "head": "shemagh"})


func test_abaya_and_tarha() -> void:
	_check_dress("female_adult_04", {"robe": Color(0.03, 0.03, 0.035), "head": "tarha", "female": true})


func test_bisht_over_thobe() -> void:
	_check_dress("male_adult_03", {"robe": Color(0.86, 0.86, 0.84), "head": "ghutra", "bisht": Color(0.22, 0.14, 0.08)}, 3)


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
	check(heads.has("shemagh") and heads.has("ghutra") and heads.has("tarha"), "the crowd has shemaghs, ghutras and tarhas: %s" % heads.keys())
	check(bishts >= 1 and bishts <= Townsfolk.COUNT / 3, "a few men wear a bisht (%d of %d people)" % [bishts, Townsfolk.COUNT])
