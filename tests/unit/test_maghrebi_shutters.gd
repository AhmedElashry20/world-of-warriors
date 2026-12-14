extends TestCase

## Tripoli's and Algiers' louvred shutters (styles/maghrebi.gd shutters): the atlas is there, each
## shuttered window two quads in its house's paint cell, open leaves out beside the window's surround
## and flat against the wall, about one window in ten with none.

const MaghrebiStyle := preload("res://scenes/maps/styles/maghrebi.gd")


func _leaves(paint: int, wh: int) -> PackedVector3Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not MaghrebiStyle.shutters(st, Vector2(0.0, 0.05), Vector2.RIGHT, Vector2(0.0, 1.0), 0.8, 4.2, 1.2, paint, wh):
		return PackedVector3Array()
	var arrays := st.commit_to_arrays()
	return arrays[Mesh.ARRAY_VERTEX]


func test_atlas_is_there() -> void:
	check(ResourceLoader.exists(MapKit.TEXTURES % [MaghrebiStyle.SHUTTER_SET, MaghrebiStyle.SHUTTER_SET, "diff", "1k"]), "the shutters' atlas is imported")


func test_two_quads_a_window_in_its_paint() -> void:
	var none := 0
	var open_leaves := 0
	for wh in 700:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var paint := wh % 4
		if not MaghrebiStyle.shutters(st, Vector2(0.0, 0.05), Vector2.RIGHT, Vector2(0.0, 1.0), 0.8, 4.2, 1.2, paint, wh):
			none += 1
			continue
		var a := st.commit_to_arrays()
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = a[Mesh.ARRAY_COLOR]
		check(vs.size() == 12, "two quads (%d vertices)" % vs.size())
		for k in cs.size():
			var c := cs[k]
			if absf(c.a - CityMap.PART_SHUTTER) > 0.01 or c.r < float(paint % 2) * 0.5 or c.r > float(paint % 2) * 0.5 + 0.5 \
					or c.g < float(paint / 2) * 0.5 or c.g > float(paint / 2) * 0.5 + 0.5:
				check(false, "window %d: a vertex outside its paint's cell (%s)" % [wh, c])
				break
		for k in range(0, 12, 6):
			var x := (vs[k].x + vs[k + 1].x) * 0.5
			if absf(x) > 0.45:
				open_leaves += 1
				check(absf(x) >= 0.4 + 0.09 + 0.2 - 0.01, "an open leaf clear of the surround (%.2f)" % x)
				check(vs[k].z < 0.05, "an open leaf back against the wall (%.2f)" % vs[k].z)
	check(none > 30 and none < 110, "about one window in ten has no shutters (%d of 700)" % none)
	check(open_leaves > 250, "open leaves among them (%d)" % open_leaves)
	check(_leaves(-1, 3).is_empty(), "none without a house's paint")
