extends SceneTree
## Paints where a soldier's team bands lie on NIMR's atlas (nimr_atlas.gdshader's orm_map, in its alpha): a cloth
## band round each upper arm and a strip round the helmet, found on the body as it stands at rest
## and written through its own UVs.
##   godot --headless --path . --script res://tools/make_team_bands.gd
## Writes assets/characters/nimr/atlas/body_orm_bands.png: body_orm.png as it is, with the bands as
## its alpha. (Not a picture of their own: a phone's shader has sixteen places for pictures, the
## renderer takes about half of them, and the body's shader had one left.)

const ORM := "res://assets/characters/nimr/atlas/body_orm.png"
const OUT := "res://assets/characters/nimr/atlas/body_orm_bands.png"
const SIZE := Vector2i(2048, 1024)
## The body at rest, in centimetres: the shoulder and the elbow (left; the right mirrored), the
## band's middle along them, its half width, how far from the bone the sleeve is.
const SHOULDER := Vector3(19.9, 139.8, -3.4)
const ELBOW := Vector3(35.1, 119.9, -2.9)
const ARM_AT := 0.56
const ARM_HALF := 3.4
const ARM_REACH := 9.5
## The helmet's strip: between these heights.
const HELMET := Vector2(171.0, 174.2)


func _initialize() -> void:
	var mesh: ArrayMesh = load(NimrModel.ATLAS_BAKED)
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var img := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_L8)
	var painted := 0
	for t in range(0, idx.size(), 3):
		var p := [v[idx[t]], v[idx[t + 1]], v[idx[t + 2]]]
		var q := [uv[idx[t]] * Vector2(SIZE), uv[idx[t + 1]] * Vector2(SIZE), uv[idx[t + 2]] * Vector2(SIZE)]
		var mid: Vector2 = (uv[idx[t]] + uv[idx[t + 1]] + uv[idx[t + 2]]) / 3.0
		var part := clampi(int(mid.x * 4.0), 0, 3) + 4 * clampi(int(mid.y * 2.0), 0, 1)
		if part != 0 and part != 3:
			continue
		var lo: Vector2 = (q[0] as Vector2).min(q[1]).min(q[2]) - Vector2.ONE
		var hi: Vector2 = (q[0] as Vector2).max(q[1]).max(q[2]) + Vector2.ONE
		var area: float = (q[1] - q[0]).cross(q[2] - q[0])
		if absf(area) < 0.0001:
			continue
		for y in range(maxi(int(lo.y), 0), mini(int(hi.y) + 1, SIZE.y)):
			for x in range(maxi(int(lo.x), 0), mini(int(hi.x) + 1, SIZE.x)):
				var c := Vector2(x + 0.5, y + 0.5)
				var w1: float = (c - q[0]).cross(q[2] - q[0]) / area
				var w2: float = (q[1] - q[0]).cross(c - q[0]) / area
				var w0 := 1.0 - w1 - w2
				# (A little past the edges, so no seam shows between two pieces of the map.)
				if minf(w0, minf(w1, w2)) < -0.6 / sqrt(absf(area)) - 0.02:
					continue
				var at: Vector3 = p[0] * w0 + p[1] * w1 + p[2] * w2
				var on := band(part, at)
				if on > 0.0:
					img.set_pixel(x, y, Color(1, 1, 1) * maxf(on, img.get_pixel(x, y).r))
					painted += 1
	var orm := Image.load_from_file(ProjectSettings.globalize_path(ORM))
	orm.convert(Image.FORMAT_RGBA8)
	var data := orm.get_data()
	var mask := img.get_data()
	for i in mask.size():
		data[i * 4 + 3] = mask[i]
	Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, data).save_png(OUT)
	print("team bands: %d pixels" % painted)
	quit()


## How much of a band is at `at` (cm, at rest) of part 0 (the shirt) or 3 (the helmet).
static func band(part: int, at: Vector3) -> float:
	if part == 3:
		return clampf(minf(at.y - HELMET.x, HELMET.y - at.y) / 0.3 + 0.5, 0.0, 1.0)
	var m := Vector3(absf(at.x), at.y, at.z)
	var axis := (ELBOW - SHOULDER).normalized()
	var along := (m - SHOULDER).dot(axis)
	if (m - SHOULDER - axis * along).length() > ARM_REACH:
		return 0.0
	return clampf((ARM_HALF - absf(along - SHOULDER.distance_to(ELBOW) * ARM_AT)) / 0.3 + 0.5, 0.0, 1.0)
