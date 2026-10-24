class_name Garment
extends RefCounted
## Traditional dress built at run time into a Rocketbox person's own mesh, skinned to the same
## skeleton so every clip still plays: a robe (thobe for men, abaya for women) and a head cloth
## (white ghutra or red shemagh held by a black agal, or a black tarha), and for some men a bisht
## over the thobe: an open cloak with gold edges.
##
## The robe replaces the clothed part of the body surface: those triangles are smoothed and
## pushed out along their normals and drawn in cloth, so the dress costs no extra body geometry.
## A skirt of rings generated round the hips and legs hangs from the waist to the ankles,
## weighted between the pelvis and the legs so it sways while the legs stride inside it. The head
## cloth is a dome fitted to the head and hair that falls to the shoulders, open for the face.
## Everything is one surface per person, drawn by dressed.gdshader with UV2.x telling the parts
## apart and the cloth colours in the vertex colours: each skinned surface costs a separate GPU
## submission on this machine's driver, so a person with five surfaces cost five. Presentation only.

const FABRIC := "res://assets/textures/terlenka/terlenka_%s_1k.jpg"
## Fabric repeats per metre of generated cloth, and per UV unit of the body atlas (about one
## person per unit).
const WEAVE := 9.0
const SHELL_WEAVE := 11.0
const AZIMUTH_STEPS := 24
const SKIRT_RINGS := 10
const SHADER := "res://scenes/range/dressed.gdshader"
## The avatars' textures (as SoldierModel.DIR).
const AVATAR_DIR := "res://assets/characters/%s/"
## Parts of the merged surface (UV2.x), as dressed.gdshader reads them.
enum Part { BODY, FACE, HAIR, ROBE, HEAD_CLOTH, PATTERNED_HEAD_CLOTH }
const GHUTRA := Color(0.9, 0.9, 0.88)
const AGAL := Color(0.03, 0.03, 0.03)
## Gold braid (zari) of the bisht's edges, and the share of the way round its skirt that the braid
## takes on each side of the opening.
const GOLD := Color(0.66, 0.51, 0.25)
const BISHT_TRIM := 0.03

## Bones of the generated parts, in the order the generators number them.
const BINDS := ["Bip01 Pelvis", "Bip01 L Thigh", "Bip01 L Calf", "Bip01 R Thigh", "Bip01 R Calf",
	"Bip01 Head", "Bip01 Neck", "Bip01 Spine2"]
enum { PELVIS, L_THIGH, L_CALF, R_THIGH, R_CALF, HEAD, NECK, SPINE2 }

static var _built := {}
static var _materials := {}
static var _shemagh: ImageTexture


## `look`: {"robe": Color, "head": "ghutra" | "shemagh" | "tarha" | "none", "female": bool, "bisht": Color}.
## `body` is the avatar's skinned MeshInstance3D: it gets the dressed mesh (shared by everyone
## who looks the same) with the avatar's dressed material as a surface override. Call before
## setting its other materials, and leave surfaces that already have an override alone.
static func dress(skeleton: Skeleton3D, body: MeshInstance3D, avatar_name: String, look: Dictionary) -> void:
	var female: bool = look.get("female", false)
	var head: String = look.get("head", "tarha" if female else "ghutra")
	var robe: Color = look.get("robe", Color(0.86, 0.86, 0.84))
	var bisht: Color = look.get("bisht", Color.TRANSPARENT)
	# Colours are in the vertex colours, so they are part of the key.
	var key := "%s|%s|%s|%s|%s" % [avatar_name, female, head, robe, bisht]
	if not _built.has(key):
		_built[key] = _build(skeleton, body, female, head, robe, bisht)
	body.mesh = _built[key]
	body.set_surface_override_material(0, _material(avatar_name))


## The avatar's skin, face and hair textures with the cloth's weave and the shemagh pattern.
static func _material(avatar_name: String) -> ShaderMaterial:
	if _materials.has(avatar_name):
		return _materials[avatar_name]
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	var dir := AVATAR_DIR % avatar_name
	for part in ["body", "head"]:
		m.set_shader_parameter(part + "_albedo", load(dir + part + "_albedo.jpg"))
		m.set_shader_parameter(part + "_normal", load(dir + part + "_normal.png"))
		m.set_shader_parameter(part + "_rough", load(dir + part + "_rough.jpg"))
	m.set_shader_parameter("hair", load(dir + "opacity.png"))
	m.set_shader_parameter("cloth_normal", load(FABRIC % "nor_gl"))
	m.set_shader_parameter("cloth_rough", load(FABRIC % "rough"))
	m.set_shader_parameter("pattern", _shemagh_texture())
	_materials[avatar_name] = m
	return m


## Red and white shemagh weave: small checks, notched on one corner, with a white line every
## eight checks.
static func _shemagh_texture() -> ImageTexture:
	if _shemagh:
		return _shemagh
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var white := Color(0.93, 0.92, 0.89)
	var red := Color(0.62, 0.06, 0.07)
	for y in size:
		for x in size:
			var cx := x / 4
			var cy := y / 4
			var c := white
			if (cx + cy) % 2 == 0 and not (x % 4 == 3 and y % 4 == 0):
				c = red
			if cx % 8 == 7 or cy % 8 == 7:
				c = white if (cx + cy) % 2 else white.darkened(0.06)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	_shemagh = ImageTexture.create_from_image(img)
	return _shemagh


# --- Geometry (once per avatar, sex and head cloth) ---------------------------

static func _build(skel: Skeleton3D, body: MeshInstance3D, female: bool, head: String, robe_color: Color, bisht: Color) -> Mesh:
	var skin := body.skin
	var to_skel: Array[Transform3D] = []
	var bind_bone := PackedInt32Array()
	var bind_of := {}
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = skel.find_bone(skin.get_bind_name(b))
		bind_bone.append(bone)
		bind_of[skel.get_bone_name(bone)] = b
		to_skel.append(skel.get_bone_global_rest(bone) * skin.get_bind_pose(b))
	# Mesh space to skeleton space is the same for every bind (an export rotation); generated
	# parts are built in skeleton space and brought back with its inverse.
	var to_mesh := to_skel[0].affine_inverse()
	var remap := PackedInt32Array()
	for n: String in BINDS:
		remap.append(bind_of[n])
	# Biped hangs the clavicles under the neck, so the neck counts on its own, not with its children.
	var bare := _bones_under(skel, ["Bip01 Head", "Bip01 L Foot", "Bip01 R Foot"])
	bare[skel.find_bone("Bip01 Neck")] = true
	# The sleeve reaches the wrist: only skin that is mostly hand stays bare.
	var hands := _bones_under(skel, ["Bip01 L Hand", "Bip01 R Hand"])
	var arms := _bones_under(skel, ["Bip01 L Clavicle", "Bip01 R Clavicle"])
	var head_bones := _bones_under(skel, ["Bip01 Head"])
	var rest := func(bone_name: String) -> Vector3:
		return skel.get_bone_global_rest(skel.find_bone(bone_name)).origin
	var forward := signf(rest.call("Bip01 MNose").z - rest.call("Bip01 Head").z)
	var eye: Vector3 = rest.call("Bip01 LEye")

	var body_points := PackedVector3Array()
	var head_points := PackedVector3Array()
	var all := {}
	var body_surface := _surface(body, "body")
	var hair := _surface(body, "opacity")
	var face_surface := _surface(body, "head")
	for s in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		var bare_w := PackedFloat32Array()
		bare_w.resize(verts.size())
		var at := PackedVector3Array()
		at.resize(verts.size())
		for v in verts.size():
			var p := Vector3.ZERO
			var on_bare := 0.0
			var on_arm := 0.0
			var on_head := 0.0
			for k in per:
				var w := weights[v * per + k]
				if w <= 0.0:
					continue
				var bone := bind_bone[bones[v * per + k]]
				p += (to_skel[bones[v * per + k]] * verts[v]) * w
				on_bare += w if bare.has(bone) else (w * 0.6 if hands.has(bone) else 0.0)
				on_arm += w if arms.has(bone) else 0.0
				on_head += w if head_bones.has(bone) else 0.0
			bare_w[v] = on_bare
			at[v] = p
			if on_head > 0.5:
				head_points.append(p)
			elif on_arm < 0.3:
				body_points.append(p)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		if s == body_surface:
			# Split: bare skin stays, the rest becomes the robe.
			var clothed := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var tri := [idx[t], idx[t + 1], idx[t + 2]]
				if bare_w[tri[0]] < 0.5 and bare_w[tri[1]] < 0.5 and bare_w[tri[2]] < 0.5:
					clothed.append_array(tri)
				else:
					keep.append_array(tri)
			_append(all, _shell(arrays, clothed, 0.016 if female else 0.012), Transform3D.IDENTITY, PackedInt32Array(), SHELL_WEAVE, robe_color, Part.ROBE)
			if bisht.a > 0.0:
				var upper := _bisht_shell(arrays, clothed, at, rest, forward, bisht, to_mesh)
				_append(all, upper, Transform3D.IDENTITY, PackedInt32Array(), SHELL_WEAVE, Color.WHITE, Part.ROBE, upper[Mesh.ARRAY_COLOR])
		elif s == hair and head == "none":
			# Bare-headed (a Cairo galabiya): the hair stays as it is.
			keep = idx
		elif s == hair:
			# Hair would show through the head cloth: keep only the lashes and brows, in front
			# of the eyes and not above the brow.
			for t in range(0, idx.size(), 3):
				var face := true
				for k in 3:
					var q := at[idx[t + k]]
					face = face and q.y < eye.y + 0.045 and (q.z - eye.z) * forward > -0.035
				if face:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		elif s == face_surface:
			keep = idx
		# Anything else (the pack's untextured knife) is left out.
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		_append(all, arrays, Transform3D.IDENTITY, PackedInt32Array(), 1.0, Color.WHITE,
			Part.BODY if s == body_surface else (Part.HAIR if s == hair else Part.FACE))

	_append(all, _skirt(body_points, rest, forward, female), to_mesh, remap, WEAVE, robe_color, Part.ROBE)
	if bisht.a > 0.0:
		var lower := _skirt(body_points, rest, forward, female, bisht)
		_append(all, lower, to_mesh, remap, WEAVE, Color.WHITE, Part.ROBE, lower[Mesh.ARRAY_COLOR])
	var cloth_part := Part.PATTERNED_HEAD_CLOTH if head == "shemagh" else Part.HEAD_CLOTH
	var cloth_color: Color = robe_color if head == "tarha" else (Color.WHITE if head == "shemagh" else GHUTRA)
	if head != "none":
		_append(all, _head_cloth(head_points, body_points, rest, forward, female, 0.05 if bisht.a > 0.0 else 0.02), to_mesh, remap, WEAVE * 0.5, cloth_color, cloth_part)
	if head != "tarha" and head != "none":
		_append(all, _agal(head_points, rest, forward), to_mesh, remap, WEAVE, AGAL, cloth_part)
	# Built as an ImporterMesh so it gets levels of detail like the imported avatar had.
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _arrays(all))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()


static func _surface(mi: MeshInstance3D, part: String) -> int:
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m and m.resource_name.ends_with(part):
			return s
	return -1


## Indices of the named bones and everything below them.
static func _bones_under(skel: Skeleton3D, roots: Array) -> Dictionary:
	var out := {}
	for b in skel.get_bone_count():
		var i := b
		while i >= 0:
			if roots.has(skel.get_bone_name(i)):
				out[b] = true
				break
			i = skel.get_bone_parent(i)
	return out


## Adds a part (surface arrays) to a growing surface: positions and directions through `xform`,
## bone numbers through `remap` (empty: unchanged), UVs times `uv_scale`, vertex colour `color`
## (times `colors`, one per vertex, if given), the part number in UV2.x.
static func _append(dst: Dictionary, arrays: Array, xform: Transform3D, remap: PackedInt32Array, uv_scale: float, color: Color, part: Part, colors := PackedColorArray()) -> void:
	if dst.is_empty():
		for k in ["v", "n", "t", "uv", "uv2", "b", "w", "c", "i"]:
			dst[k] = PackedFloat32Array() if k in ["t", "w"] else (PackedInt32Array() if k in ["b", "i"] else (PackedVector3Array() if k in ["v", "n"] else (PackedVector2Array() if k in ["uv", "uv2"] else PackedColorArray())))
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(verts.size(), 1)
	# Only the vertices the triangles use (a shell uses part of the body's).
	var index_of := {}
	for v: int in arrays[Mesh.ARRAY_INDEX]:
		if index_of.has(v):
			dst["i"].append(index_of[v])
			continue
		index_of[v] = dst["v"].size()
		dst["i"].append(dst["v"].size())
		dst["v"].append(xform * verts[v])
		dst["n"].append((xform.basis * normals[v]).normalized())
		if tangents.size() >= (v + 1) * 4:
			var t := (xform.basis * Vector3(tangents[v * 4], tangents[v * 4 + 1], tangents[v * 4 + 2])).normalized()
			dst["t"].append_array([t.x, t.y, t.z, tangents[v * 4 + 3]])
		else:
			dst["t"].append_array([1.0, 0.0, 0.0, 1.0])
		dst["uv"].append(uvs[v] * uv_scale)
		dst["uv2"].append(Vector2(part, 0.0))
		for k in 4:
			var b := bones[v * per + k] if k < per else 0
			dst["b"].append(remap[b] if remap.size() > 0 else b)
			dst["w"].append(weights[v * per + k] if k < per else 0.0)
		dst["c"].append(color * colors[v] if v < colors.size() else color)


static func _arrays(src: Dictionary) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = src["v"]
	a[Mesh.ARRAY_NORMAL] = src["n"]
	a[Mesh.ARRAY_TANGENT] = src["t"]
	a[Mesh.ARRAY_TEX_UV] = src["uv"]
	a[Mesh.ARRAY_TEX_UV2] = src["uv2"]
	a[Mesh.ARRAY_BONES] = src["b"]
	a[Mesh.ARRAY_WEIGHTS] = src["w"]
	a[Mesh.ARRAY_COLOR] = src["c"]
	a[Mesh.ARRAY_INDEX] = src["i"]
	return a


## The clothed triangles of the body surface, smoothed and pushed out along their normals.
static func _shell(arrays: Array, clothed: PackedInt32Array, offset: float) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var smooth := _smoothed(verts, clothed, 8)
	var out_verts := PackedVector3Array()
	out_verts.resize(verts.size())
	for v in verts.size():
		out_verts[v] = smooth[v] + normals[v] * offset
	var copy := arrays.duplicate()
	copy[Mesh.ARRAY_VERTEX] = out_verts
	copy[Mesh.ARRAY_INDEX] = clothed
	return copy


## The bisht's top: the clothed body above the hips, further out than the robe, open down the
## front. Vertex colours: the bisht's colour, gold braid along the front edges and at the cuffs
## (the head cloth covers the collar).
static func _bisht_shell(arrays: Array, clothed: PackedInt32Array, at: PackedVector3Array, rest: Callable, forward: float, colour: Color, to_mesh: Transform3D) -> Array:
	var pelvis: Vector3 = rest.call("Bip01 Pelvis")
	var neck: Vector3 = rest.call("Bip01 Neck")
	var hands: Array[Vector3] = [rest.call("Bip01 L Hand"), rest.call("Bip01 R Hand")]
	# How far a point is inside the front opening (negative: on the cloth).
	var inside := func(q: Vector3) -> float:
		if (q.z - pelvis.z) * forward <= 0.0:
			return -1.0
		var s := clampf((q.y - pelvis.y) / (neck.y - pelvis.y), 0.0, 1.0)
		return lerpf(0.085, 0.06, s) - absf(q.x - pelvis.x)
	var tris := PackedInt32Array()
	for t in range(0, clothed.size(), 3):
		var c := (at[clothed[t]] + at[clothed[t + 1]] + at[clothed[t + 2]]) / 3.0
		if c.y > pelvis.y + 0.02 and inside.call(c) < 0.0:
			tris.append_array([clothed[t], clothed[t + 1], clothed[t + 2]])
	var colors := PackedColorArray()
	colors.resize(at.size())
	for v in at.size():
		var q := at[v]
		var braid: bool = inside.call(q) > -0.022
		for h in hands:
			braid = braid or q.distance_to(h) < 0.06
		colors[v] = GOLD if braid else colour
	var out := _shell(arrays, tris, 0.034)
	out[Mesh.ARRAY_COLOR] = colors
	# Corners of the edge triangles that reach into the opening move out sideways onto its edge,
	# so the front edges run straight instead of following the triangles.
	var verts: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var used := {}
	for i in tris:
		used[i] = true
	for v: int in used:
		var d: float = inside.call(at[v])
		if d > 0.0:
			verts[v] += to_mesh.basis * Vector3(d * signf(at[v].x - pelvis.x), 0.0, 0.0)
	out[Mesh.ARRAY_VERTEX] = verts
	return out


## Taubin smoothing (a shrinking pass, then an inflating one, so the volume stays) over the welded
## surface (vertices split at UV seams move together): the robe drapes over the shapes of the
## clothes underneath instead of copying them.
static func _smoothed(verts: PackedVector3Array, idx: PackedInt32Array, passes: int) -> PackedVector3Array:
	var group := PackedInt32Array()
	group.resize(verts.size())
	var ids := {}
	var pos := PackedVector3Array()
	for v in verts.size():
		var key := verts[v].snapped(Vector3.ONE * 0.0005)
		if not ids.has(key):
			ids[key] = pos.size()
			pos.append(verts[v])
		group[v] = ids[key]
	var links: Array[PackedInt32Array] = []
	links.resize(pos.size())
	for t in range(0, idx.size(), 3):
		for k in 3:
			var a := group[idx[t + k]]
			var b := group[idx[t + (k + 1) % 3]]
			if not links[a].has(b):
				links[a].append(b)
				links[b].append(a)
	for pass_index in passes * 2:
		var amount := 0.5 if pass_index % 2 == 0 else -0.53
		var next := pos.duplicate()
		for g in pos.size():
			var n := links[g].size()
			if n == 0:
				continue
			var mean := Vector3.ZERO
			for o in links[g]:
				mean += pos[o]
			next[g] = pos[g].lerp(mean / n, amount)
		pos = next
	var out := PackedVector3Array()
	out.resize(verts.size())
	for v in verts.size():
		out[v] = pos[group[v]]
	return out


## Furthest point of `points` within `band` metres of height y, per azimuth step round `centre`
## (azimuth 0 = forward). Empty steps take their neighbours' value.
static func _hull(points: PackedVector3Array, y: float, band: float, centre: Vector3, forward: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(AZIMUTH_STEPS)
	r.fill(-1.0)
	for p in points:
		if absf(p.y - y) > band:
			continue
		var d := Vector2(p.x - centre.x, (p.z - centre.z) * forward)
		var i := posmod(roundi(atan2(d.x, d.y) / TAU * AZIMUTH_STEPS), AZIMUTH_STEPS)
		r[i] = maxf(r[i], d.length())
	for _pass in AZIMUTH_STEPS:
		var filled := true
		for i in AZIMUTH_STEPS:
			if r[i] < 0.0:
				filled = false
				r[i] = maxf(r[(i + 1) % AZIMUTH_STEPS], r[(i + AZIMUTH_STEPS - 1) % AZIMUTH_STEPS])
		if filled:
			break
	# Smooth: a cloth spans the hollows between the furthest points.
	var smooth := PackedFloat32Array()
	smooth.resize(AZIMUTH_STEPS)
	for i in AZIMUTH_STEPS:
		smooth[i] = maxf(maxf(r[i], 0.0), 0.5 * (r[(i + 1) % AZIMUTH_STEPS] + r[(i + AZIMUTH_STEPS - 1) % AZIMUTH_STEPS]))
	return smooth


static func _dir(i: int, forward: float) -> Vector3:
	var a := float(i) / AZIMUTH_STEPS * TAU
	return Vector3(sin(a), 0.0, cos(a) * forward)


## Rings from the waist to the ankles round both legs, flaring a little towards the hem. With a
## `cloak` colour it is the bisht's skirt instead: outside the robe's, shorter and fuller, open
## down the front with a gold braid on both edges (colours in the vertex colours).
static func _skirt(points: PackedVector3Array, rest: Callable, forward: float, female: bool, cloak := Color.TRANSPARENT) -> Array:
	var open := cloak.a > 0.0
	var pelvis: Vector3 = rest.call("Bip01 Pelvis")
	var knee_y: float = rest.call("Bip01 L Calf").y
	var left_side := signf(rest.call("Bip01 L Thigh").x - pelvis.x)
	var top := pelvis.y + 0.07
	var hem := 0.16 if open else (0.025 if female else 0.07)
	var flare := 0.07 if female else 0.045
	var margin := 0.03
	# Columns round the ring: [share of the way round, colour]. The bisht's goes from one edge of
	# the opening round the back to the other, with a sharp change from braid to cloth.
	var cols := []
	if open:
		cols = [[0.0, GOLD], [BISHT_TRIM, GOLD], [BISHT_TRIM, cloak]]
		for i in range(1, AZIMUTH_STEPS):
			cols.append([lerpf(BISHT_TRIM, 1.0 - BISHT_TRIM, float(i) / AZIMUTH_STEPS), cloak])
		cols += [[1.0 - BISHT_TRIM, cloak], [1.0 - BISHT_TRIM, GOLD], [1.0, GOLD]]
	else:
		for i in AZIMUTH_STEPS + 1:
			cols.append([float(i) / AZIMUTH_STEPS, Color.WHITE])
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedFloat32Array()
	var length := 0.0
	for k in SKIRT_RINGS + 1:
		var t := float(k) / SKIRT_RINGS
		var y := lerpf(top, hem, t)
		var hull := _hull(points, y, 0.04, pelvis, forward)
		# Half the opening, as an angle from the front.
		var gap := deg_to_rad(lerpf(20.0, 27.0, t)) if open else 0.0
		var angles := PackedFloat32Array()
		var ring := PackedFloat32Array()
		var base := PackedFloat32Array()
		var half_width := 0.0
		for c in cols.size():
			var a := lerpf(gap, TAU - gap, cols[c][0])
			var r := _hull_at(hull, a) + margin
			if prev.size() > 0:
				r = maxf(r, prev[c])
			r += flare * t * t / SKIRT_RINGS * 2.0
			base.append(r)
			# The bisht hangs outside the robe (never at the same radius, or the two would flicker
			# through each other; the extra is not carried down to the next ring).
			if open:
				r += 0.008 + 0.006 * smoothstep(0.0, 0.25, t) + 0.05 * t * t
			angles.append(a)
			ring.append(r)
			half_width = maxf(half_width, absf(sin(a) * r))
		if k > 0:
			length += (top - hem) / SKIRT_RINGS
		# Legs pull the cloth more the lower it is; below the knee the shin takes a little of it.
		var leg_share := smoothstep(0.0, 0.5, t) * 0.94
		var calf_share := smoothstep(knee_y, knee_y - 0.2, y) * 0.35
		for c in cols.size():
			var dir := Vector3(sin(angles[c]), 0.0, cos(angles[c]) * forward)
			var p := Vector3(pelvis.x, y, pelvis.z) + dir * ring[c]
			var side := clampf(dir.x * ring[c] / maxf(half_width * 0.75, 0.01), -1.0, 1.0) * left_side
			var on_left := smoothstep(-1.0, 1.0, side)
			var w := {PELVIS: 1.0 - leg_share,
				L_THIGH: leg_share * on_left * (1.0 - calf_share), L_CALF: leg_share * on_left * calf_share,
				R_THIGH: leg_share * (1.0 - on_left) * (1.0 - calf_share), R_CALF: leg_share * (1.0 - on_left) * calf_share}
			_skin_vertex(st, w)
			st.set_normal(dir)
			st.set_color(cols[c][1])
			st.set_uv(Vector2(angles[c] / TAU * 2.4, length))
			st.add_vertex(p)
		prev = base
	# Two columns at one angle (where the braid meets the cloth) make no cell.
	_quads(st, SKIRT_RINGS + 1, cols.size(), func(_row: int, col: int) -> bool: return cols[col][0] < cols[col + 1][0])
	st.generate_tangents()
	return st.commit_to_arrays()


## A hull radius at any angle, between its steps.
static func _hull_at(hull: PackedFloat32Array, angle: float) -> float:
	var f := angle / TAU * AZIMUTH_STEPS
	var i := floori(f)
	return lerpf(hull[posmod(i, AZIMUTH_STEPS)], hull[posmod(i + 1, AZIMUTH_STEPS)], f - i)


## The head cloth: a dome round the head and hair down to the ears, then hanging over the neck
## and shoulders, `clearance` metres off the body (more over a bisht). Men's (ghutra) is open at the front below the forehead; a woman's tarha leaves
## only the face open and closes under the chin.
static func _head_cloth(head: PackedVector3Array, body: PackedVector3Array, rest: Callable, forward: float, female: bool, clearance: float) -> Array:
	var neck_y: float = rest.call("Bip01 Neck").y
	var eye_y: float = rest.call("Bip01 LEye").y
	var e := _ellipsoid(head, rest, forward, 0.016)
	var c: Vector3 = e["centre"]
	# The cloth's front edge: mid forehead for the ghutra, the hairline for the tarha.
	var forehead_y := eye_y + (0.045 if not female else 0.055)
	var chin_y := eye_y - 0.125
	var both := head.duplicate()
	both.append_array(body)
	var dome_rows := 8
	var hang_rows := 5
	var rows := dome_rows + hang_rows
	var points: Array[PackedVector3Array] = []
	for j in rows:
		points.append(PackedVector3Array())
	for i in AZIMUTH_STEPS + 1:
		var dir := _dir(i % AZIMUTH_STEPS, forward)
		var back := maxf(0.0, -cos(float(i) / AZIMUTH_STEPS * TAU))
		var front := maxf(0.0, cos(float(i) / AZIMUTH_STEPS * TAU))
		var last := Vector3.ZERO
		for j in dome_rows:
			# Elevation from the crown (90°) to just below the centre (-12°).
			var el := deg_to_rad(lerpf(90.0, -12.0, float(j) / (dome_rows - 1)))
			last = _on_ellipsoid(e, dir, el)
			points[j].append(last)
		var end_y := neck_y - (0.06 if female else 0.1) - 0.16 * back - (0.12 if female else 0.0) * front
		for j in hang_rows:
			var s := float(j + 1) / hang_rows
			var y := lerpf(last.y, end_y, s)
			var r := Vector2(last.x - c.x, last.z - c.z).length() * (1.0 + 0.12 * s)
			if female:
				# The front closes in round the chin and neck instead of hanging straight.
				r = lerpf(r, 0.0, front * smoothstep(0.0, 0.5, s))
			var hull := _hull(both, y, 0.025, c, forward)
			r = maxf(r, hull[i % AZIMUTH_STEPS] + clearance)
			points[dome_rows + j].append(Vector3(c.x, y, c.z) + dir * r)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows:
		for i in AZIMUTH_STEPS + 1:
			var p: Vector3 = points[j][i]
			var down := clampf((neck_y + 0.05 - p.y) / 0.2, 0.0, 1.0)
			_skin_vertex(st, {HEAD: 1.0 - 0.75 * down, NECK: 0.15 * down, SPINE2: 0.6 * down})
			st.set_normal((p - c).normalized())
			st.set_uv(Vector2(float(i) / AZIMUTH_STEPS * 0.9, _arc(points, j)))
			st.add_vertex(p)
	var face := deg_to_rad(52.0 if not female else 44.0)
	_quads(st, rows, AZIMUTH_STEPS + 1, func(row: int, col: int) -> bool:
		var az := (float(col) + 0.5) / AZIMUTH_STEPS * TAU
		if absf(wrapf(az, -PI, PI)) > face:
			return true
		var y := 0.5 * (points[row][col].y + points[row + 1][col].y)
		if y > forehead_y:
			return true
		return female and y < chin_y)
	st.generate_tangents()
	return st.commit_to_arrays()


## Length of cloth from the crown down to `row` (measured at the side of the head).
static func _arc(points: Array[PackedVector3Array], row: int) -> float:
	var d := 0.0
	var col := AZIMUTH_STEPS / 4
	for j in row:
		d += points[j][col].distance_to(points[j + 1][col])
	return d


## Ellipsoid round the skull and hair above the head bone: centre and three half axes (the
## front one stops at the forehead, so the nose does not push the cloth out).
static func _ellipsoid(head: PackedVector3Array, rest: Callable, forward: float, margin: float) -> Dictionary:
	var head_bone: Vector3 = rest.call("Bip01 Head")
	var cy: float = rest.call("Bip01 LEye").y - 0.02
	var top := cy
	var min_x := INF
	var max_x := -INF
	for p in head:
		top = maxf(top, p.y)
		if p.y > cy:
			min_x = minf(min_x, p.x)
			max_x = maxf(max_x, p.x)
	var cx := 0.5 * (min_x + max_x)
	var front := 0.0
	var back := 0.0
	var cz := head_bone.z
	for p in head:
		if p.y > cy + 0.07:
			front = maxf(front, (p.z - cz) * forward)
		if p.y > cy:
			back = maxf(back, (cz - p.z) * forward)
	return {"centre": Vector3(cx, cy, cz), "x": 0.5 * (max_x - min_x) + margin, "y": top - cy + margin * 0.6,
		"front": front + margin, "back": back + margin, "forward": forward}


## A superellipsoid (exponent below 1): fuller than an ellipsoid towards the crown, as a skull is.
static func _on_ellipsoid(e: Dictionary, dir: Vector3, elevation: float) -> Vector3:
	var horizontal := pow(absf(cos(elevation)), 0.75)
	var vertical := signf(elevation) * pow(absf(sin(elevation)), 0.85)
	var z_half: float = e["front"] if dir.z * e["forward"] > 0.0 else e["back"]
	return e["centre"] + Vector3(dir.x * horizontal * e["x"], vertical * e["y"], dir.z * horizontal * z_half)


## The agal: two black cords round the crown, a little lower at the back.
static func _agal(head: PackedVector3Array, rest: Callable, forward: float) -> Array:
	var e := _ellipsoid(head, rest, forward, 0.016)
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tube := 0.0085
	var sides := 4
	var rows := 0
	for cord in 2:
		var el := deg_to_rad(36.0 + cord * 7.0)
		for i in AZIMUTH_STEPS + 1:
			var dir := _dir(i % AZIMUTH_STEPS, forward)
			var tilt := -0.018 * maxf(0.0, -dir.z * forward)
			var centre := _on_ellipsoid(e, dir, el) + Vector3(0.0, tilt, 0.0) + dir * (tube * 0.6)
			for k in sides + 1:
				var a := float(k) / sides * TAU
				var n := (dir * cos(a) + Vector3.UP * sin(a)).normalized()
				_skin_vertex(st, {HEAD: 1.0})
				st.set_normal(n)
				st.set_uv(Vector2(float(i) / AZIMUTH_STEPS * 3.0, float(k) / sides * 0.06))
				st.add_vertex(centre + n * tube)
			rows += 1
		_quads(st, AZIMUTH_STEPS + 1, sides + 1, func(_row: int, _col: int) -> bool: return true, (rows - AZIMUTH_STEPS - 1) * (sides + 1))
	st.generate_tangents()
	return st.commit_to_arrays()


## Up to four bone weights, largest first, normalised.
static func _skin_vertex(st: SurfaceTool, w: Dictionary) -> void:
	var pairs := []
	for b: int in w:
		if w[b] > 0.001:
			pairs.append([b, float(w[b])])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	pairs.resize(mini(pairs.size(), 4))
	var total := 0.0
	for p: Array in pairs:
		total += p[1]
	var bones := PackedInt32Array([0, 0, 0, 0])
	var weights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for k in pairs.size():
		bones[k] = pairs[k][0]
		weights[k] = pairs[k][1] / total
	st.set_bones(bones)
	st.set_weights(weights)


## Two triangles per grid cell (rows × cols vertices from `base`), wound to face outwards;
## `keep(row, col)` drops cells (the face opening).
static func _quads(st: SurfaceTool, rows: int, cols: int, keep: Callable, base := 0) -> void:
	for j in rows - 1:
		for i in cols - 1:
			if not keep.call(j, i):
				continue
			var a := base + j * cols + i
			var b := a + 1
			var c := a + cols + 1
			var d := a + cols
			st.add_index(a)
			st.add_index(b)
			st.add_index(c)
			st.add_index(a)
			st.add_index(c)
			st.add_index(d)
