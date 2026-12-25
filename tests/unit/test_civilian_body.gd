extends TestCase
## Civilian clothes as whole bodies (the owner, Dec 18: civilian clothes for sale, a real shirt,
## jeans and jacket): each civilian top is a Rocketbox man in his own clothes, sold in the store,
## never worn by bots, and on the wire it takes numbers after every choice there was. Worn, his
## body is bound to the soldier's own skeleton and of NIMR only the kit is drawn. And whatever NIMR
## is dressed in, the holster and the guns hung on his skeleton keep their own colours (the owner's
## v28 picture: a white patch on the thigh).


func test_bodies_are_tops_sold_and_never_on_bots() -> void:
	var keys := Outfits.CLOTH.keys()
	# (The city collection came later still, after the bodies.)
	var cities := keys.filter(func(k: String) -> bool: return CityLooks.layer(k) >= 0.0)
	var first := keys.size() - Outfits.BODIES.size() - cities.size()
	for k: String in Outfits.BODIES:
		check(keys.find(k) >= first and keys.find(k) < first + Outfits.BODIES.size(), "%s comes after every choice there was before it (the wire's numbers stay)" % k)
		check(Outfits.valid("top", k), "%s is a top" % k)
		check(not Outfits.valid("pants", k), "%s is no trousers" % k)
		check(k in Outfits.STORE_CHOICES, "%s is the store's" % k)
		var avatar := String(Outfits.BODIES[k])
		check(ResourceLoader.exists("res://assets/characters/%s/%s.fbx" % [avatar, avatar]), "%s: its body is there" % k)
		check_eq(Outfits.body_of(Outfits.clean({"top": k})), avatar, "%s wears %s" % [k, avatar])
		check(Outfits.swatch("top", k) != Color("5f6244"), "%s has a swatch of its own" % k)
	check_eq(Outfits.body_of(Outfits.clean({"top": "denim"})), "", "a colour is no body")
	check_eq(Outfits.choices("pants"), keys.slice(0, first) + cities, "the trousers' choices as before, then the cities'")
	var o := {"top": "civ_track", "pants": "woodland", "shoes": "brown"}
	check_eq(Outfits.unpack(Outfits.pack(o)), Outfits.clean(o), "a civilian body over the wire and back")
	for i in 300:
		check(Outfits.body_of(Outfits.for_seed(-i - 1)) == "", "bot %d wears no civilian body" % (i + 1))
	var sold := 0
	for item: Dictionary in Shop.catalog()["items"]:
		var g := String(item["grant"])
		if g.begins_with("top:civ_"):
			sold += 1
			check_eq(String(item["tab"]), "civilian", "%s on the civilian side" % item["id"])
	check_eq(sold, Outfits.BODIES.size(), "every civilian body is for sale")


func test_civilian_body_worn_over_the_skeleton() -> void:
	var s := SoldierModel.new()
	var avatar: Node3D = (load("res://assets/characters/military_male_01/military_male_01.fbx") as PackedScene).instantiate()
	s.add_child(avatar)
	s.skeleton = avatar.find_children("*", "Skeleton3D", true, false)[0]
	s.nimr = NimrModel.instantiate()
	s.add_child(s.nimr)
	s._wear_civilian("male_adult_04")
	check(not s._civ_meshes.is_empty(), "his civilian body is drawn")
	for mi in s._civ_meshes:
		check(mi.get_parent() == s.skeleton and mi.get_node_or_null(mi.skeleton) == s.skeleton, "%s moves with the soldier's own bones" % mi.name)
		check(mi.skin != null, "%s keeps its skin" % mi.name)
		for k in mi.mesh.get_surface_count():
			check(mi.get_surface_override_material(k) != null, "%s surface %d dressed" % [mi.name, k])
	var body := s.nimr.find_child("NimrBody", true, false) as MeshInstance3D
	if body and body.mesh.get_surface_count() == 1:
		check(float((body.get_instance_shader_parameter("kit") as Vector4).z) > 0.5, "of NIMR only the kit is drawn")
	var detail := s.nimr.find_child("NimrDetail", true, false) as Node3D
	if detail:
		check(not detail.visible, "and not his eyes")
	NimrModel.set_kit(s.nimr, -1, 1, 1)
	if body and body.mesh.get_surface_count() == 1:
		check(float((body.get_instance_shader_parameter("kit") as Vector4).z) > 0.5, "still so after his kit changes")
	s._wear_civilian("")
	check(s._civ_meshes.is_empty(), "back in uniform: no civilian body")
	if body and body.mesh.get_surface_count() == 1:
		check(float((body.get_instance_shader_parameter("kit") as Vector4).z) < 0.5, "and NIMR whole again")
	s.free()


func test_holster_keeps_its_colour() -> void:
	var nimr := NimrModel.instantiate()
	var skel: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	var mount := BoneAttachment3D.new()
	skel.add_child(mount)
	var holster := CarriedGuns.build_holster(mount)
	var grip := CarriedGuns.build_grip(mount, 30.0).get_child(0) as MeshInstance3D
	var want := [holster.get_active_material(0), grip.get_active_material(0)]
	NimrModel.set_team(nimr, 0)
	NimrModel.set_kit(nimr, 1, 2, 2)
	NimrModel.set_tint(nimr, Color(0.5, 0.5, 0.5))
	NimrModel.dress(nimr, Outfits.of_set("tactical"))
	NimrModel.set_team(nimr, -1)
	check(holster.get_active_material(0) == want[0], "the holster keeps its own dark nylon")
	check(grip.get_active_material(0) == want[1], "the pistol's grip keeps its own dark metal")
	nimr.free()
