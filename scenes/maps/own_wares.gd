class_name OwnWares
extends RefCounted
## Our own goods for the old souqs' open shops (tools/assets/blender/own/make_wares.py and
## make_shops.py): a room full of what the shop sells seen through its open front, and the same goods
## set out before it: sacks of spice, crates of fruit, robes, bolts of cloth, brass, basins, bread.
## Gathered cell by cell into one mesh of one material (Batch), so a stretch of souq is one draw call
## more however much stands in it. Drawn only: nothing here is solid, as the boxes it replaces were not.

const WARES := "res://assets/models/own/wares/wares.glb"
const STREET := "res://assets/models/own/wares/street.glb"
const SHEET := "res://assets/models/own/wares/wares_2k.jpg"
const ROOMS := "res://assets/models/own/shops/shop_rooms_2k.jpg"
const ROOMS_DEPTH := "res://assets/models/own/shops/shop_depth.png"
const SHADER := preload("res://scenes/maps/own_wares.gdshader")
## The rooms by their number on the sheet (make_shops.py, SHOPS).
enum Shop { GROCER, SPICES, CLOTH, GREENS, BAKERY, PHONES, PHARMACY, SWEETS, BRASS, HOUSEHOLD, BOOKS, PERFUMES, CLOTHES, BARBER, ELECTRICS, CAFE }
## What an old souq sells, some more often than others.
const SOUQ_SHOPS := [Shop.SPICES, Shop.SPICES, Shop.CLOTH, Shop.CLOTH, Shop.CLOTHES, Shop.CLOTHES, Shop.GREENS, Shop.GREENS, Shop.BRASS, Shop.BRASS,
	Shop.BAKERY, Shop.SWEETS, Shop.HOUSEHOLD, Shop.PERFUMES, Shop.GROCER, Shop.BOOKS, Shop.CAFE]
## The street's own pieces (tools/assets/blender/own/street.py) by the plain-coloured model each takes
## the place of, standing in the same room, and how many kinds of it there are. OWN_STREET false
## brings the old ones back.
const OWN_STREET := true
const STREET_PIECES := {
	"cairene_fruit_stand": ["fruit_stand", 3], "cairene_vendor_table": ["vendor_table", 3], "cairene_clothes_rack": ["clothes_rack", 2],
	"cairene_plastics": ["plastics", 2], "cairene_trash": ["trash", 2], "cairene_cafe": ["cafe", 1], "cairene_foul_cart": ["foul_cart", 1],
	"cairene_tea_stall": ["tea_stall", 1], "cairene_kiosk": ["kiosk", 1], "cairene_bin": ["bin", 1], "cairene_zeer_stand": ["zeer_stand", 1],
	"cairene_lantern_shop": ["lantern_shop", 1], "cairene_rakuba": ["rakuba", 1], "cairene_scooter": ["scooter", 3], "cairene_raksha": ["raksha", 2],
	"riyadh_dish_01": ["dish", 1], "riyadh_roof_tank_01": ["roof_tank_0", 1], "riyadh_roof_tank_02": ["roof_tank_1", 1], "riyadh_window_ac_01": ["window_ac", 1],
	"exterior_aircon_unit": ["ac_unit", 1], "souq_stall_01": ["souq_stall_0", 1], "souq_stall_02": ["souq_stall_1", 1],
}
const FRUITS := ["orange", "tomato", "cucumber", "apple", "lemon", "aubergine", "pomegranate", "pepper", "potato", "onion", "mango", "date"]

## How many looks along the eye's way into a room find what stands in it (own_shops.gdshaderinc).
const LOOK := 14
const LOOK_LOW := 4
## How coarse a pixel may be (m) for looking at all: on the lowest level only within about 8 m.
const NEAR := 0.03
const NEAR_LOW := 0.012

## The two lighter levels: the least share of a piece's triangles each keeps, and how far off the true
## shape it is taken to be (m): drawn once that is under a pixel, about 25 m and 60 m off.
const LOD_SHARE := [1.0, 0.40, 0.15]
const LOD_OFF := [0.0, 0.03, 0.075]

static var _pieces := {}
## Whether the pieces read are the lowest graphics level's (light_piece).
static var _light := false
static var _meshes := {}
static var _mat: ShaderMaterial


## One cell's goods and rooms, gathered into one mesh with two lighter levels: every piece's own
## levels are worked out once (OwnWares.piece) and put side by side here, so a square of street full
## of them is made in a few hundredths of a second.
class Batch:
	extends RefCounted
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colours := PackedColorArray()
	var falls := PackedFloat32Array()
	## Whether it has open fronts: their rooms' numbers and sizes are in its UVs.
	var rooms := false
	var off: Array = LOD_OFF
	## Under 1: every plain piece added so much darker (the shade in UV2.x).
	var dim := 1.0
	var levels: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]

	func empty() -> bool:
		return verts.is_empty()

	## Piece `piece` (OwnWares.piece) at `xf`, on the building `fall` (its number + 1; 0 none).
	func add(piece: Array, xf: Transform3D, fall: float) -> void:
		if piece.is_empty():
			return
		var b := verts.size()
		var v: PackedVector3Array = piece[0]
		verts.append_array(xf * v)
		normals.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (piece[1] as PackedVector3Array))
		uvs.append_array(piece[2])
		uv2s.append_array(piece[3])
		_tag(v.size(), Color.WHITE, fall)
		for k in 3:
			var from: PackedInt32Array = piece[4 + k]
			var to := levels[k]
			var o := to.size()
			var n := from.size()
			to.resize(o + n)
			for q in n:
				to[o + q] = from[q] + b
			levels[k] = to

	## An open front looking into room `shop`: `w` wide round `at` (its foot), `dir` along the wall,
	## `out` from it, `h` high.
	func front(shop: int, at: Vector3, dir: Vector3, out: Vector3, w: float, h: float, fall: float) -> void:
		rooms = true
		# (Across as the shader's own: cross(normal, up).)
		var across := out.cross(Vector3.UP)
		if across.dot(dir) < 0.0:
			dir = -dir
		var l := at - dir * w * 0.5
		var r := at + dir * w * 0.5
		var b := verts.size()
		for c: Array in [[l, 0.001, 0.0], [r, 0.999, 0.0], [r, 0.999, h], [l, 0.001, h]]:
			verts.append((c[0] as Vector3) + Vector3(0.0, c[2], 0.0))
			normals.append(out)
			uvs.append(Vector2(float(shop) + float(c[1]), 1.0 if float(c[2]) > 0.0 else 0.0))
			uv2s.append(Vector2(w, h))
		_tag(4, Color(1, 1, 1, 0), fall)
		# (Its front faces out: Godot's wind clockwise.)
		for k in 3:
			levels[k].append_array(PackedInt32Array([b, b + 1, b + 2, b, b + 2, b + 3]))

	## A box `size` (along `dir`, up, along `out`) with the middle of its foot at `at`, wearing the sheet's plain
	## patch at `uv`: its front, top, underside and two ends (its back is on a wall).
	func box(at: Vector3, dir: Vector3, out: Vector3, size: Vector3, uv: Vector2, fall: float, shade := 1.0, keep := 2) -> void:
		var up := Vector3.UP * size.y
		var x := dir * size.x * 0.5
		var z := out * size.z * 0.5
		var m := at + up * 0.5
		for f: Array in [[m + z, out, x, 1.0], [m + x, dir, z, 0.86], [m - x, -dir, z, 0.86], [m + up * 0.5, Vector3.UP, x, 1.0], [m - up * 0.5, Vector3.DOWN, x, 0.6]]:
			var n: Vector3 = f[1]
			quad(f[0], n, f[2], up * 0.5 if absf(n.y) < 0.5 else z, Rect2(uv, Vector2.ZERO), fall, shade * float(f[3]), keep)

	## A flat piece round `m` facing `n`, half its sides `a` and `b`, wearing the sheet's `uv`.
	func quad(m: Vector3, n: Vector3, a: Vector3, b: Vector3, uv: Rect2, fall: float, shade := 1.0, keep := 2) -> void:
		if a.cross(b).dot(n) < 0.0:
			a = -a
		var o := verts.size()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(m + a * c.x + b * c.y)
			normals.append(n)
			uvs.append(uv.position + Vector2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5) * uv.size)
			uv2s.append(Vector2(shade * dim, 0.0))
		_tag(4, Color.WHITE, fall)
		for k in keep + 1:
			levels[k].append_array(PackedInt32Array([o, o + 2, o + 1, o, o + 3, o + 2]))

	## A plain triangle and a plain four-cornered piece facing `n` (the corners in order round it), seen up to
	## the lighter level `keep`.
	func tri(p: Vector3, q: Vector3, r: Vector3, n: Vector3, uv: Vector2, shade: float, fall: float, keep := 2) -> void:
		if (q - p).cross(r - p).dot(n) > 0.0:
			var t := q
			q = r
			r = t
		_corners([p, q, r], [n, n, n], uv, shade, fall)
		var o := verts.size() - 3
		for k in keep + 1:
			levels[k].append_array(PackedInt32Array([o, o + 1, o + 2]))

	func four(p: Vector3, q: Vector3, r: Vector3, s: Vector3, n: Vector3, uv: Vector2, shade: float, fall: float, keep := 2) -> void:
		_corners([p, q, r, s], [n, n, n, n], uv, shade, fall)
		_four(verts.size() - 4, (q - p).cross(r - p).dot(n) > 0.0, keep)

	func _corners(at: Array, n: Array, uv: Vector2, shade: float, fall: float) -> void:
		for i in at.size():
			verts.append(at[i])
			normals.append(n[i])
			uvs.append(uv)
			uv2s.append(Vector2(shade * dim, 0.0))
		_tag(at.size(), Color.WHITE, fall)

	func _four(o: int, turned: bool, keep: int) -> void:
		var i := PackedInt32Array([o, o + 2, o + 1, o, o + 3, o + 2] if turned else [o, o + 1, o + 2, o, o + 2, o + 3])
		for k in keep + 1:
			levels[k].append_array(i)

	## A round piece from radius `r0` at `at` to `r1` `h` above it, smooth; its lighter levels have fewer sides
	## only where `keep` drops it.
	func cone(at: Vector3, r0: float, r1: float, h: float, uv: Vector2, fall: float, sides := 12, shade := 1.0, keep := 2) -> void:
		var lean := (r0 - r1) / maxf(h, 0.01)
		for j in sides:
			var d0 := Vector3(cos(TAU * j / sides), 0.0, sin(TAU * j / sides))
			var d1 := Vector3(cos(TAU * (j + 1) / sides), 0.0, sin(TAU * (j + 1) / sides))
			var n0 := (d0 + Vector3.UP * lean).normalized()
			var n1 := (d1 + Vector3.UP * lean).normalized()
			var p := [at + d0 * r0, at + d1 * r0, at + d1 * r1 + Vector3.UP * h, at + d0 * r1 + Vector3.UP * h]
			_corners(p, [n0, n1, n1, n0], uv, shade, fall)
			_four(verts.size() - 4, ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(n0) > 0.0, keep)

	## A band `h` high round `at` with its top and underside.
	func ring(at: Vector3, r: float, h: float, uv: Vector2, fall: float, sides := 16, shade := 1.0, keep := 2) -> void:
		cone(at, r, r, h, uv, fall, sides, shade, keep)
		for j in sides:
			var d0 := Vector3(cos(TAU * j / sides), 0.0, sin(TAU * j / sides)) * r
			var d1 := Vector3(cos(TAU * (j + 1) / sides), 0.0, sin(TAU * (j + 1) / sides)) * r
			tri(at + Vector3.UP * h, at + d0 + Vector3.UP * h, at + d1 + Vector3.UP * h, Vector3.UP, uv, shade, fall, keep)
			tri(at, at + d0, at + d1, Vector3.DOWN, uv, shade * 0.55, fall, mini(keep, 1))

	## A dome of radius `r`, `tall` times as high, in ribs of two colours by turns (one wide, one thin); the
	## lighter levels round it with half as many sides.
	func dome(at: Vector3, r: float, tall: float, uv: Vector2, rib: Vector2, fall: float, shade := 1.0, sides := 24) -> void:
		for level in 2:
			var s := sides if level == 0 else maxi(8, sides / 2)
			var rows := 8 if level == 0 else 4
			for j in s:
				var spans := [[0.0, 0.86, uv], [0.86, 1.0, rib]] if level == 0 else [[0.0, 1.0, uv]]
				for span: Array in spans:
					var a0 := TAU * (j + float(span[0])) / s
					var a1 := TAU * (j + float(span[1])) / s
					for i in rows:
						var e0 := PI * 0.5 * i / rows
						var e1 := PI * 0.5 * (i + 1) / rows
						var p := []
						var n := []
						for q: Vector2 in [Vector2(a0, e0), Vector2(a1, e0), Vector2(a1, e1), Vector2(a0, e1)]:
							p.append(at + Vector3(cos(q.x) * cos(q.y) * r, sin(q.y) * r * tall, sin(q.x) * cos(q.y) * r))
							n.append(Vector3(cos(q.x) * cos(q.y), sin(q.y) / tall, sin(q.x) * cos(q.y)).normalized())
						# (A little darker at its foot, as a dome is over its own ledge.)
						_corners(p, n, span[2], shade * (0.8 + 0.2 * float(i + 1) / rows), fall)
						var o := verts.size() - 4
						var turned := ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(n[0]) > 0.0
						var idx := PackedInt32Array([o, o + 2, o + 1, o, o + 3, o + 2] if turned else [o, o + 1, o + 2, o, o + 2, o + 3])
						if level == 0:
							levels[0].append_array(idx)
						else:
							levels[1].append_array(idx)
							levels[2].append_array(idx)

	## A gilt rod with three balls and an open crescent's stand-in, a slim point.
	func finial(at: Vector3, h: float, uv: Vector2, fall: float) -> void:
		cone(at, h * 0.030, h * 0.012, h, uv, fall, 5, 1.0, 1)
		for b: Array in [[0.12, 0.10], [0.36, 0.075], [0.56, 0.05]]:
			cone(at + Vector3.UP * h * (float(b[0]) - float(b[1])), 0.01, h * float(b[1]), h * float(b[1]), uv, fall, 7, 0.9, 1)
			cone(at + Vector3.UP * h * float(b[0]), h * float(b[1]), 0.01, h * float(b[1]), uv, fall, 7, 1.0, 1)

	func _tag(n: int, colour: Color, fall: float) -> void:
		var c := PackedColorArray()
		c.resize(n)
		c.fill(colour)
		colours.append_array(c)
		var f := PackedFloat32Array()
		f.resize(n)
		f.fill(fall)
		falls.append_array(f)

	## [the surface's arrays, its lighter levels, how many triangles the lightest has].
	func made() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = normals
		a[Mesh.ARRAY_COLOR] = colours
		a[Mesh.ARRAY_TEX_UV] = uvs
		a[Mesh.ARRAY_TEX_UV2] = uv2s
		a[Mesh.ARRAY_CUSTOM0] = falls
		a[Mesh.ARRAY_INDEX] = levels[0]
		# (A piece too plain to be made lighter keeps the levels it has.)
		var lighter := {}
		var last := levels[0].size()
		for k in [1, 2]:
			if levels[k].size() < last:
				last = levels[k].size()
				lighter[off[k]] = levels[k]
		return [a, lighter, last / 3]

	## The whole batch as one mesh in the wares' material.
	func commit() -> ArrayMesh:
		var m := made()
		var mesh := ArrayMesh.new()
		# (Packed: 24 bytes a vertex for 44; Old Cairo's carts and stands were 82 MB. Not a front, whose
		# UVs' whole part is its room's number: rounding would change it.)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m[0], [], m[1], CityMap.FALL_FORMAT | (0 if rooms else Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES))
		mesh.surface_set_material(0, OwnWares.material(OwnWares.low()))
		return mesh


## The boards over the shops (tools/assets/blender/own/make_signs.py): one for each room by its number,
## a second for some of them; 3 across, 8 down, all the same shape; and the picture's white patch.
const SIGNS := "res://assets/models/own/signs/shop_signs_2k.jpg"
const SIGN_COUNT := 24
const SIGN_ASPECT := 682.0 / 248.0
const SIGN_WHITE := Vector2(64.0 / 2048.0, 2020.0 / 2048.0)
const SIGN_SECOND := {Shop.GROCER: 16, Shop.SPICES: 17, Shop.CLOTH: 18, Shop.GREENS: 19, Shop.BAKERY: 20, Shop.BRASS: 21, Shop.CLOTHES: 22, Shop.CAFE: 23}
## The same rooms' signs among Bur Dubai's and Deira's own (GulfStyle.SIGN_UV); -1: none says it.
const GULF_SIGNS := [0, 10, 1, 0, 22, 6, 15, 14, -1, 18, -1, 3, 23, 16, 5, 8]


static func signs_ready() -> bool:
	return ready() and ResourceLoader.exists(MobileRes.pick(SIGNS))


static func signs_picture() -> Texture2D:
	return load(MobileRes.pick(SIGNS))


## The board over a shop of `room`, for the spot hashed `hh`: its number on the picture.
static func sign_of(room: int, hh: int) -> int:
	return int(SIGN_SECOND[room]) if hh % 2 == 1 and SIGN_SECOND.has(room) else room


static func sign_uv(pick: int) -> Rect2:
	# (A pixel in from its edges: the smaller copies do not bring the next board's frame in.)
	return Rect2((float(pick % 3) * 682.0 + 2.0) / 2048.0, (float(pick / 3) * 248.0 + 2.0) / 2048.0, 678.0 / 2048.0, 244.0 / 2048.0)


## The room behind the glass of the shop bay at `at` (CityMap._shopfront numbers its panes so).
static func room_at(at: Vector2) -> int:
	return int(CityMap._window_number(posmod(hash(Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0) + 5)), 9973)))


## Our own street trees (tools/assets/blender/own/make_trees.py): "ficus_0", "ficus_1" (5 m to the
## middle of a clipped crown), "neem" (an old one, 11 m high). Null when they are not there.
const TREES := "res://assets/models/own/trees/trees.glb"
const TREE_PICTURE := "res://assets/models/own/trees/tree_1k.png"
static var _trees := {}
static func tree(kind: String) -> Mesh:
	if _trees.is_empty():
		if not OWN_STREET or not ResourceLoader.exists(TREES):
			return null
		var m := ShaderMaterial.new()
		m.shader = load("res://scenes/maps/own_tree.gdshader")
		m.set_shader_parameter("picture", load(TREE_PICTURE.replace("_1k", "_512") if low() else TREE_PICTURE))
		var root := (load(TREES) as PackedScene).instantiate()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := mi.mesh as ArrayMesh
			mesh.surface_set_material(0, m)
			_trees[String(mi.name)] = mesh
		root.free()
	return _trees.get(kind)


static func ready() -> bool:
	return ResourceLoader.exists(WARES) and ResourceLoader.exists(MobileRes.pick(ROOMS))


## The shared material (one for the map; `low`: the half-size sheets).
static func material(low := false) -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	_mat.set_shader_parameter("wares", load(SHEET.replace("_2k", "_1k") if low else MobileRes.pick(SHEET)))
	_mat.set_shader_parameter("shop_rooms", load(ROOMS.replace("_2k", "_1k") if low else MobileRes.pick(ROOMS)))
	_mat.set_shader_parameter("shop_depth", load(ROOMS_DEPTH))
	_mat.set_shader_parameter("shop_steps", LOOK_LOW if low else LOOK)
	_mat.set_shader_parameter("shop_near", NEAR_LOW if low else NEAR)
	return _mat


## Whether the player's graphics level is the lowest (the half-size sheets, fewer looks into a room).
static func low() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree else null
	return settings != null and int(settings.graphics) <= 0


static func set_night(on: bool) -> void:
	if _mat:
		_mat.set_shader_parameter("night", 1.0 if on else 0.0)


## A ware or a street piece: [places, normals, uvs, uv2s, its triangles, about half of them, about a
## fifth]. [] when there is none of that name.
static func piece(name: String) -> Array:
	if _pieces.is_empty():
		_read(WARES)
		if ResourceLoader.exists(STREET):
			_read(STREET)
	return _pieces.get(name, [])


## The pieces read before the workers ask for them, and read again when the graphics level has
## changed between the lowest and the rest since. (On the main thread.)
static func warm() -> void:
	if not ready():
		return
	if not _pieces.is_empty() and _light != low():
		_pieces = {}
		_meshes = {}
	piece("")


## A piece as the lowest graphics level has it: its second level for its first, and only the vertices
## that one uses (what a phone's memory held for a shape its screen shows at a few pixels).
static func light_piece(whole: Array) -> Array:
	var used := {}
	var levels: Array = []
	for k in [5, 5, 6]:
		var idx := PackedInt32Array()
		for i: int in whole[k]:
			if not used.has(i):
				used[i] = used.size()
			idx.append(used[i])
		levels.append(idx)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	for i: int in used:
		v.append(whole[0][i])
		n.append(whole[1][i])
		u.append(whole[2][i])
		u2.append(whole[3][i])
	return [v, n, u, u2] + levels


static func _read(scene: String) -> void:
	_light = low()
	var packed := load(scene) as PackedScene
	if packed == null:
		push_warning("OwnWares: not imported: %s" % scene)
		_pieces[""] = []
		return
	var root := packed.instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		var whole := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		var levels: Array = [a[Mesh.ARRAY_INDEX], a[Mesh.ARRAY_INDEX], a[Mesh.ARRAY_INDEX]]
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
		im.generate_lods(25.0, 60.0, [])
		for l in im.get_surface_lod_count(0):
			var idx := im.get_surface_lod_indices(0, l)
			for k in [1, 2]:
				if idx.size() >= whole * float(LOD_SHARE[k]):
					levels[k] = idx
		var whole_piece := [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_TEX_UV2]] + levels
		_pieces[String(mi.name)] = light_piece(whole_piece) if _light else whole_piece
	root.free()


## Our street piece in place of `model` for the spot hashed `hh`, or "" (none: the old one stays).
static func street_piece(model: String, hh: int) -> String:
	if not OWN_STREET or not ready():
		return ""
	var kinds: Array = STREET_PIECES.get(model, [])
	if kinds.is_empty():
		return ""
	var named: String = kinds[0] if int(kinds[1]) == 1 else "%s_%d" % [kinds[0], posmod(hh, int(kinds[1]))]
	return named if not piece(named).is_empty() else ""


## Our street piece in place of `model` as a mesh of its own, for many of them drawn at once; null none.
static func street_mesh(model: String, kind := 0) -> ArrayMesh:
	return named_mesh(street_piece(model, kind))


## The piece of this name as a mesh of its own; null none.
static func named_mesh(named: String) -> ArrayMesh:
	if named.is_empty() or not OWN_STREET or not ready() or piece(named).is_empty():
		return null
	if not _meshes.has(named):
		warm()
		var b := Batch.new()
		b.add(piece(named), Transform3D.IDENTITY, 0.0)
		_meshes[named] = b.commit()
	return _meshes[named]


## The wares' sheet's plain patches and its striped cloth (make_wares.py), for fronts made here.
const PATCH := {"ochre": Vector2(689, 415), "copper": Vector2(717, 415), "grey": Vector2(745, 415), "brown": Vector2(773, 415), "black": Vector2(801, 415),
	"white": Vector2(829, 415), "red": Vector2(857, 415), "blue": Vector2(885, 415), "yellow": Vector2(689, 443), "green": Vector2(717, 443),
	"steel": Vector2(773, 443), "maroon": Vector2(801, 443), "navy": Vector2(829, 443), "cream": Vector2(857, 443), "pine": Vector2(885, 443),
	"teal": Vector2(829, 239), "rust": Vector2(801, 267), "tan": Vector2(829, 267)}
const STRIPES := Rect2(697.0 / 900.0, 290.0 / 900.0, 181.0 / 900.0, 92.0 / 900.0)
## A modern street's shop front (Al-Batha's): its board's band, by what it sells.
const BANDS := ["green", "maroon", "navy", "pine", "ochre", "blue", "white", "red", "brown", "yellow", "teal", "maroon", "black", "blue", "yellow", "copper"]


static func patch(name: String) -> Vector2:
	return PATCH[name] / 900.0


## A shop in a modern block: room `shop` between two plastered piers, under its roller's box, the band its board
## hangs on, sometimes a striped awning; what it sells on the pavement. `at` the foot of the wall there, `deep`
## how far the front stands out from it, `bay` its width with the piers, `top` the height of its opening.
static func street_shop(b: Batch, shop: int, at: Vector3, dir: Vector3, out: Vector3, bay: float, deep: float, top: float, band_top: float, hh: int, fall: float) -> void:
	var w := bay - 0.36
	b.front(shop, at + out * (deep - 0.06) + Vector3.UP * 0.1, dir, out, w, top - 0.36, fall)
	b.box(at + out * deep * 0.5, dir, out, Vector3(w, 0.1, deep + 0.16), patch("grey"), fall, 0.8)
	b.box(at + out * deep * 0.5 + Vector3.UP * (top - 0.28), dir, out, Vector3(w, 0.28, deep + 0.04), patch("steel"), fall, 0.9)
	street_band(b, shop, at, dir, out, bay, deep, top, band_top, fall)
	if hh % 5 < 2:
		# (Cloth on two arms, out over the pavement, and its hem.)
		var y := top + 0.02
		var reach := 1.15
		var fold := (out * reach - Vector3.UP * 0.42) * 0.5
		var m := at + out * deep + Vector3.UP * y + fold
		var n := dir.cross(fold).normalized()
		n = n if n.y > 0.0 else -n
		b.quad(m, n, dir * w * 0.5, -fold, STRIPES, fall)
		b.quad(m - n * 0.01, -n, dir * w * 0.5, -fold, STRIPES, fall, 0.45)
		var hem := at + out * (deep + reach) + Vector3.UP * (y - 0.52)
		b.quad(hem, out, dir * w * 0.5, Vector3.UP * 0.1, STRIPES, fall, 0.9)
	set_out(b, shop, at + out * (deep + 0.1), dir, out, w * 0.92, 0.5, top - 0.4, hh, fall)


## The piers either side of a bay and the band over it.
static func street_band(b: Batch, shop: int, at: Vector3, dir: Vector3, out: Vector3, bay: float, deep: float, top: float, band_top: float, fall: float) -> void:
	for side: float in [-1.0, 1.0]:
		b.box(at + dir * side * (bay * 0.5 - 0.09) + out * (deep + 0.03) * 0.5, dir, out, Vector3(0.18, top, deep + 0.03), patch("cream"), fall, 0.85)
	b.box(at + out * (deep - 0.03) * 0.5 + Vector3.UP * top, dir, out, Vector3(bay, band_top - top, deep - 0.03), patch(BANDS[shop]), fall, 0.8)
	b.box(at + out * (deep + 0.05) * 0.5 + Vector3.UP * band_top, dir, out, Vector3(bay, 0.07, deep + 0.05), patch("cream"), fall, 0.8)


## The shop behind an open front of a souq, by the hash of its spot.
static func souq_shop(hh: int) -> int:
	return SOUQ_SHOPS[posmod(hh / 41, SOUQ_SHOPS.size())]


## Sets out what `shop` sells before its front: `at` the foot of the front's middle, `w` its width,
## within `deep` of the wall. `top`: the height a rail of clothes may hang from. How many pieces.
static func set_out(b: Batch, shop: int, at: Vector3, dir: Vector3, out: Vector3, w: float, deep: float, top: float, hh: int, fall: float) -> int:
	# (The pieces' street side is -z.)
	var turn := Basis(Vector3.UP, atan2(-out.x, -out.z))
	var made := 0
	var place := func(name: String, x: float, y: float, z: float, yaw := 0.0, tilt := 0.0, size := 1.0) -> void:
		var bs := (turn * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)).scaled(Vector3.ONE * size)
		b.add(piece(name), Transform3D(bs, at + dir * x + out * z + Vector3(0.0, y, 0.0)), fall)
	var half := w * 0.5
	match shop:
		Shop.SPICES, Shop.GROCER:
			var n := maxi(2, floori(w / 0.55))
			for j in n:
				place.call("sack_%d" % posmod(hh / (17 + j) + j * 3, 8), -half + (j + 0.5) * w / n, 0.0, deep * 0.5, float(posmod(hh / (5 + j), 7)), 0.0, 0.92 + 0.04 * float(posmod(hh / (3 + j), 4)))
				made += 1
		Shop.GREENS:
			var n := maxi(2, floori(w / 0.54))
			for j in n:
				var x := -half + (j + 0.5) * w / n
				place.call("cartons" if posmod(hh / (7 + j), 9) == 0 else "crate_" + String(FRUITS[posmod(hh / (19 + j), 12)]), x, 0.0, deep * 0.55)
				place.call("crate_" + String(FRUITS[posmod(hh / (23 + j) + 5, 12)]), x, 0.30, deep * 0.36, 0.0, -0.32)
				made += 2
		Shop.CLOTH:
			place.call("bolts", -half + 0.5, 0.0, deep * 0.4)
			place.call("cloth_a" if hh % 2 == 0 else "cloth_b", half - 0.42, 0.0, deep * 0.42)
			made += 2
		Shop.CLOTHES, Shop.PERFUMES:
			if shop == Shop.CLOTHES:
				var n := maxi(3, floori(w / 0.36))
				for j in n:
					place.call("robe_%d" % posmod(hh / (29 + j) + j, 8), -half + (j + 0.5) * w / n, top, 0.12 + 0.05 * float(j % 2), float(posmod(hh / (31 + j), 5) - 2) * 0.12)
					made += 1
		Shop.BRASS:
			var n := maxi(3, floori(w / 0.42))
			for j in n:
				place.call("pot_brass" if posmod(hh / (13 + j), 3) > 0 else "pot_copper", -half + (j + 0.5) * w / n, 0.0, deep * (0.36 + 0.28 * float(j % 2)), 0.0, 0.0, 0.8 + 0.18 * float(posmod(hh / (7 + j), 4)))
				made += 1
		Shop.HOUSEHOLD:
			var n := maxi(2, floori(w / 0.52))
			for j in n:
				place.call("basins_" + ["red", "blue", "green", "pink"][posmod(hh / (11 + j), 4)], -half + (j + 0.5) * w / n, 0.0, deep * 0.5)
				made += 1
		Shop.BAKERY, Shop.SWEETS:
			var n := maxi(1, floori(w / 0.8))
			for j in n:
				var x := -half + (j + 0.5) * w / n
				place.call("cartons", x, 0.0, deep * 0.4)
				if shop == Shop.BAKERY:
					place.call("bread", x, 0.56, deep * 0.42)
				made += 1
		Shop.BOOKS:
			place.call("cartons", -half + 0.45, 0.0, deep * 0.45)
			made += 1
	return made
