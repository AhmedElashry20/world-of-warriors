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
	check(Shop.buy(s, wallet, "gun_desert"), "a paint bought with stars")
	check(Shop.can_wear(s, "gun", "g_desert"), "and worn then")
	check_eq(int(wallet["stars"]), 10000 - 400, "its price taken once")


func test_set_keeps_the_paint() -> void:
	var o := Outfits.clean({"top": "black", "gun": "g_crimson"})
	var worn := Outfits.with_set(o, "city_casual")
	check_eq(String(worn["gun"]), "g_crimson", "a set leaves the paint on")
	check_eq(String(worn["top"]), "linen", "and puts its own clothes on")


func test_paint_on_the_wire() -> void:
	var o := Outfits.clean({"top": "denim", "gun": "g_gold"})
	check_eq(Outfits.unpack(Outfits.pack(o)), o, "the paint comes through")
	var old := Outfits.unpack(PackedInt32Array([1, 1, 1, 1, 1]))
	check_eq(String(old["gun"]), "default", "an older build's five: the gun as it comes")
	check(String(old["top"]) != "default", "and its clothes kept")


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
