extends TestCase
## The store's three sides (the owner, Dec 18: civilian clothes, military clothes, the weapon's
## looks) and the weapon's paint (GunPaint): each side sells something, sets and pieces; a paint
## colours the gun's solid materials and leaves glass and glows; "default" puts the gun back as it
## was; a set keeps the paint; the paint goes over the wire.


func test_three_sides_sell() -> void:
	var count := {}
	for item: Dictionary in Shop.catalog()["items"]:
		var t := String(item["tab"])
		count[t] = int(count.get(t, 0)) + 1
		if t == "weapons":
			check(String(item["grant"]).begins_with("gun:"), "%s: a weapon look is a paint" % item["id"])
		if t == "chutes":
			check(String(item["grant"]).begins_with("chute:"), "%s: a parachute look is a canopy's paint" % item["id"])
		# (The owner, Dec 18: everything sold for the store's own coin, elite.)
		check(int(item["gold"]) > 0 and int(item["stars"]) == 0, "%s is sold for elite" % item["id"])
	for side: String in Shop.SIDES:
		check(int(count.get(side, 0)) >= 10, "the %s side sells at least ten (%d)" % [side, count.get(side, 0)])
	var sets := 0
	for item: Dictionary in Shop.catalog()["items"]:
		if String(item["tab"]) == "civilian" and String(item["grant"]).begins_with("set:"):
			sets += 1
			check(String(item["grant"]).substr(4) in Outfits.CIVILIAN_SETS, "%s is a civilian set" % item["id"])
	check(sets >= 5, "whole civilian outfits are sold (%d)" % sets)


func test_paints_are_locked_until_owned() -> void:
	var s := Shop.new_state()
	check(not Shop.can_wear(s, "gun", "g_desert"), "a paint is not worn before it is bought")
	check(Shop.can_wear(s, "gun", "default"), "the gun as it comes is free")
	var wallet := {"stars": 10000}
	check(not Shop.buy(s, wallet, "gun_desert"), "stars alone buy nothing: the store sells for elite")
	check(Shop.exchange(s, wallet, 0), "stars traded for elite")
	check_eq(int(wallet["stars"]), 10000 - 500, "at the first rate's stars")
	check_eq(int(s["gold"]), 50, "for its elite")
	check(Shop.exchange(s, wallet, 1), "and again")
	check(not Shop.exchange(s, {"stars": 10}, 0), "short of stars: nothing traded")
	check(not Shop.exchange(s, wallet, 99), "an unknown rate: nothing traded")
	var had := int(s["gold"])
	check(Shop.buy(s, wallet, "gun_desert"), "a paint bought with elite")
	check(Shop.can_wear(s, "gun", "g_desert"), "and worn then")
	check_eq(int(s["gold"]), had - 80, "its price taken once")


func test_set_keeps_the_paint() -> void:
	var o := Outfits.clean({"top": "black", "gun": "g_crimson", "chute": "c_sky"})
	var worn := Outfits.with_set(o, "city_casual")
	check_eq(String(worn["gun"]), "g_crimson", "a set leaves the paint on")
	check_eq(String(worn["chute"]), "c_sky", "and the parachute")
	check_eq(String(worn["top"]), "linen", "and puts its own clothes on")


func test_paint_on_the_wire() -> void:
	var o := Outfits.clean({"top": "denim", "gun": "g_gold"})
	check_eq(Outfits.unpack(Outfits.pack(o)), o, "the paint comes through")
	var old := Outfits.unpack(PackedInt32Array([1, 1, 1, 1, 1]))
	check_eq(String(old["gun"]), "default", "an older build's five: the gun as it comes")
	check(String(old["top"]) != "default", "and its clothes kept")
	var six := Outfits.unpack(PackedInt32Array([1, 1, 1, 1, 1, 2]))
	check_eq(String(six["chute"]), "default", "six, from before the parachute: the issued canopy")
	check(String(six["gun"]) != "default", "and its paint kept")
	var o2 := Outfits.clean({"chute": "c_royal"})
	check_eq(String(Outfits.unpack(Outfits.pack(o2))["chute"]), "c_royal", "the parachute comes through")


func test_paint_colours_solid_parts_only() -> void:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.5, 0.5, 0.5)
	body.mesh.surface_set_material(0, metal)
	root.add_child(body)
	var glass := MeshInstance3D.new()
	glass.mesh = BoxMesh.new()
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.material_override = clear
	root.add_child(glass)
	GunPaint.apply(root, "g_crimson")
	var painted := body.get_surface_override_material(0) as StandardMaterial3D
	check(painted != null and painted != metal, "the metal takes the paint")
	check(painted != null and painted.albedo_color.r > painted.albedo_color.b * 1.5, "in the paint's colour (%s)" % [painted.albedo_color if painted else null])
	check(glass.material_override == clear, "the glass keeps its own")
	GunPaint.apply(root, "g_crimson")
	check(body.get_surface_override_material(0) == painted, "painted twice: the same material, made once")
	GunPaint.apply(root, "g_ice")
	var ice := body.get_surface_override_material(0) as StandardMaterial3D
	check(ice != painted and ice.albedo_color.b > painted.albedo_color.b, "another paint over the gun's own, not over the first")
	GunPaint.apply(root, "default")
	check(body.get_surface_override_material(0) == null, "default: the gun as it was")
	var plain := Node3D.new()
	var p := MeshInstance3D.new()
	p.mesh = BoxMesh.new()
	plain.add_child(p)
	GunPaint.apply(plain, "default")
	check(not p.has_meta("gun_base"), "a gun never painted is left alone")
	root.free()
	plain.free()


func test_canopy_paint() -> void:
	var a := ChuteModel.build("c_sunset")
	var canopy := a.get_child(0) as MeshInstance3D
	var mesh := canopy.mesh
	check(mesh != null, "a painted canopy is built")
	var b := ChuteModel.build("c_sunset")
	check((b.get_child(0) as MeshInstance3D).mesh == mesh, "the same paint: one mesh for everyone")
	check((b.get_child(0) as MeshInstance3D).material_override == canopy.material_override, "one material for every paint")
	var cols: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var want: Color = ChuteModel.colours("c_sunset")[0]
	var found := false
	for c in cols:
		if c.is_equal_approx(want):
			found = true
			break
	check(found, "its cells in the paint's colour")
	ChuteModel.repaint(b, "default")
	check((b.get_child(0) as MeshInstance3D).mesh != mesh, "repainted to the issued canopy")
	ChuteModel.repaint(b, "c_sunset")
	check((b.get_child(0) as MeshInstance3D).mesh == mesh, "and back")
	a.free()
	b.free()
