class_name AttachmentModel
extends RefCounted
## What a weapon's attachments (Attachments: WeaponSim.mods) look like on the gun: a suppressor's
## long matte can on the muzzle, a compensator's short slotted block there, a vertical grip under
## the handguard, an extended magazine's longer body under the magazine, a laser module on the
## handguard's left side. Built from a few
## primitives (one material each, no textures): about 1-4 draw calls a weapon.
## Every gun's root has its muzzle at `muzzle`, the barrel along -Z (Viewmodel, the ground models).
## Presentation only: the rules (quieter, less kick, more rounds) are in Attachments.

const NODE := "Attachments"
## Suppressor: radius and length (m), a little wider at the back where it threads on.
const CAN_RADIUS := 0.021
const CAN_LENGTH := 0.17
## Compensator: radius, length and its three side slots.
const COMP_RADIUS := 0.015
const COMP_LENGTH := 0.055
## Vertical grip: radius and length down from the handguard.
const GRIP_RADIUS := 0.014
const GRIP_LENGTH := 0.085
## How much longer an extended magazine is (of the magazine's own height).
const MAG_LONGER := 0.33
## The laser module's box: across, high, long (m).
const LASER_SIZE := Vector3(0.016, 0.022, 0.05)

static var _mats: Dictionary = {}


## The finish of a part: "can" matte black, "steel" dark parkerised steel, "poly" black polymer.
static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"can":
			m.albedo_color = Color(0.075, 0.075, 0.08)
			m.roughness = 0.78
			m.metallic = 0.35
		"steel":
			m.albedo_color = Color(0.16, 0.16, 0.17)
			m.roughness = 0.45
			m.metallic = 0.85
		"lens":
			# The laser's window: deep red glass with a faint glow (no light of its own).
			m.albedo_color = Color(0.35, 0.02, 0.02)
			m.roughness = 0.15
			m.metallic = 0.2
			m.emission_enabled = true
			m.emission = Color(1.0, 0.08, 0.05)
			m.emission_energy_multiplier = 0.8
		_:
			m.albedo_color = Color(0.09, 0.09, 0.095)
			m.roughness = 0.7
			m.metallic = 0.0
	_mats[kind] = m
	return m


## Fits `mods` on the gun under `root`: replaces whatever was fitted before. `points` holds the
## root-space "muzzle" (Vector3), and optionally "fore" (Vector3, the left hand's place under the
## handguard) and "mag" (the magazine's Node3D, which a reload moves). `scale` sizes the parts for
## a gun drawn smaller or larger than life. Each attachment goes on its socket (its AttachmentData's
## `socket`: the gun's Marker3D of that name, sockets()). Returns the sockets by name.
static func fit(root: Node3D, mods: int, points: Dictionary, scale := 1.0) -> Dictionary:
	clear(root)
	var at := sockets(root, points, scale)
	for bit: int in Attachments.BITS:
		if not mods & bit:
			continue
		var socket: String = Attachments.of(bit).socket
		if not at.has(socket):
			continue
		var part: Node3D = null
		match bit:
			Attachments.SUPPRESSOR:
				part = suppressor(Vector3.ZERO, scale)
			Attachments.COMPENSATOR:
				part = compensator(Vector3.ZERO, scale)
			Attachments.GRIP:
				part = grip(Vector3(0, 0.004 * scale, 0), scale)
			Attachments.LASER:
				part = laser(scale)
			Attachments.EXTENDED:
				var mag: Node3D = points.get("mag")
				part = extended_mag(mag, root) if mag and is_instance_valid(mag) else null
				if part:
					part.name = "ExtendedMag"
		if part == null:
			continue
		var holder := (at[socket] as Node3D).get_node_or_null(NODE) as Node3D
		if holder == null:
			holder = Node3D.new()
			holder.name = NODE
			(at[socket] as Node3D).add_child(holder)
		holder.add_child(part)
	for name: String in at:
		var holder := (at[name] as Node3D).get_node_or_null(NODE) as Node3D
		if holder:
			merge(holder)
	return at


const SOCKETS := "Sockets"
## How far out from the handguard's side the laser's module sits, and how far ahead of the left
## hand (m, at scale 1).
const LASER_OUT := 0.004
const LASER_AHEAD := 0.07


## The gun's sockets, Marker3D nodes an attachment is fitted to (AttachmentData.socket), made
## once and put back in place on each fit: under a "Sockets" node of `root`, "muzzle" at the bare
## muzzle, "fore" on the handguard's underside over the left hand and "side" on its side
## a little ahead (its left side, the one the player sees, when `points` has "fore"); and "mag" under the magazine node (when it has "mag"), so a
## reload carries what is on it.
static func sockets(root: Node3D, points: Dictionary, scale := 1.0) -> Dictionary:
	var holder := root.get_node_or_null(SOCKETS) as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = SOCKETS
		root.add_child(holder)
	var muzzle: Vector3 = points.get("muzzle", Vector3.ZERO)
	var mag: Node3D = points.get("mag")
	if mag and not is_instance_valid(mag):
		mag = null
	var want := {"muzzle": Transform3D(Basis.IDENTITY, muzzle)}
	if points.has("fore"):
		var fore: Vector3 = points["fore"]
		# The handguard's underside over the hand (a grip clamps on there), and its right side:
		# from the gun's surface, measured once a gun and these points (kept on the gun).
		var key := "%s|%s|%s" % [muzzle, fore, scale]
		var kept: Dictionary = root.get_meta("socket_spots", {})
		if kept.get("key", "") != key:
			var verts := gun_vertices(root, mag)
			var under := underside_of(verts, fore, muzzle)
			# (Ahead of the left hand, on the side the player sees.)
			var side := side_of(verts, fore + Vector3(0, 0, -LASER_AHEAD * scale), muzzle)
			kept = {"key": key, "fore": Vector3(fore.x, under, fore.z),
				"side": Vector3(side.x - LASER_OUT * scale, side.y, side.z)}
			root.set_meta("socket_spots", kept)
		want["fore"] = Transform3D(Basis.IDENTITY, kept["fore"])
		want["side"] = Transform3D(Basis.IDENTITY, kept["side"])
	var out := {}
	for name: String in want:
		var m := holder.get_node_or_null(name) as Marker3D
		if m == null:
			m = Marker3D.new()
			m.name = name
			holder.add_child(m)
		m.transform = want[name]
		out[name] = m
	for c: Node in holder.get_children():
		if not want.has(String(c.name)):
			c.free()
	if mag:
		var m := mag.get_node_or_null(SOCKETS) as Marker3D
		if m == null:
			m = Marker3D.new()
			m.name = SOCKETS
			mag.add_child(m)
		out["mag"] = m
	return out


## The parts under `node` drawn as one mesh a finish (a draw call each, not one a part).
static func merge(node: Node3D) -> void:
	var by_mat := {}
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var m: Material = mi.material_override
		if not by_mat.has(m):
			by_mat[m] = []
		(by_mat[m] as Array).append(mi)
	for m: Material in by_mat:
		var parts: Array = by_mat[m]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi: MeshInstance3D in parts:
			var t := node.global_transform.affine_inverse() * mi.global_transform if node.is_inside_tree() else _relative(mi, node)
			st.append_from(mi.mesh, 0, t)
		var one := MeshInstance3D.new()
		one.mesh = st.commit()
		one.material_override = m
		for mi: MeshInstance3D in parts:
			mi.get_parent().remove_child(mi)
			mi.free()
		node.add_child(one)
	# (Emptied part nodes go too.)
	for c: Node in node.get_children():
		if not (c is MeshInstance3D) and c.get_child_count() == 0:
			c.free()


## Takes the fitted parts off `root` (and its magazine, if one was fitted there by fit()).
static func clear(root: Node3D) -> void:
	var old := root.get_node_or_null(NODE)
	if old:
		old.free()
	for n: Node in root.find_children(NODE, "Node3D", true, false):
		# (One inside another goes with it.)
		if is_instance_valid(n):
			n.free()


## How far past the bare muzzle the shot now leaves (m along -Z): the can's or the brake's length.
static func muzzle_reach(mods: int, scale := 1.0) -> float:
	if mods & Attachments.SUPPRESSOR:
		return CAN_LENGTH * scale
	if mods & Attachments.COMPENSATOR:
		return COMP_LENGTH * scale
	return 0.0


## A cylinder of `radius` and `length` lying along -Z from `from` (its back face at `from`).
static func _tube(from: Vector3, radius: float, length: float, mat: String, sides := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = sides
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = material(mat)
	mi.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), from + Vector3(0, 0, -length * 0.5))
	return mi


static func suppressor(muzzle: Vector3, scale := 1.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Suppressor"
	# The threaded collar, then the can itself (a little wider), then its dark end cap.
	n.add_child(_tube(muzzle + Vector3(0, 0, 0.012 * scale), CAN_RADIUS * 0.72 * scale, 0.028 * scale, "steel"))
	n.add_child(_tube(muzzle + Vector3(0, 0, -0.012 * scale), CAN_RADIUS * scale, (CAN_LENGTH - 0.012) * scale, "can", 14))
	var cap := _tube(muzzle + Vector3(0, 0, -(CAN_LENGTH - 0.004) * scale), CAN_RADIUS * 0.55 * scale, 0.006 * scale, "steel")
	n.add_child(cap)
	return n


static func compensator(muzzle: Vector3, scale := 1.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Compensator"
	n.add_child(_tube(muzzle + Vector3(0, 0, 0.006 * scale), COMP_RADIUS * scale, COMP_LENGTH * scale, "steel", 8))
	# Its slots: three dark bars across the top (the gas vents up and pushes the muzzle down).
	for i in 3:
		var b := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(COMP_RADIUS * 1.6, COMP_RADIUS * 0.5, 0.006) * scale
		b.mesh = box
		b.material_override = material("can")
		b.position = muzzle + Vector3(0, COMP_RADIUS * 0.8 * scale, (-0.012 - 0.013 * i) * scale)
		n.add_child(b)
	return n


static func grip(fore: Vector3, scale := 1.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Grip"
	# Hanging down from the handguard's underside, raked a little forward.
	var c := CylinderMesh.new()
	c.top_radius = GRIP_RADIUS * scale
	c.bottom_radius = GRIP_RADIUS * 0.85 * scale
	c.height = GRIP_LENGTH * scale
	c.radial_segments = 10
	c.rings = 1
	var g := MeshInstance3D.new()
	g.mesh = c
	g.material_override = material("poly")
	g.transform = Transform3D(Basis(Vector3.RIGHT, -0.12), fore + Vector3(0, (0.005 - GRIP_LENGTH * 0.5) * scale, -0.004 * scale))
	n.add_child(g)
	return n


## A laser module on the handguard's left side (out along -X from its socket): a small polymer box
## with its rail clamp, and the red window at its front (two draw calls once merged).
static func laser(scale := 1.0) -> Node3D:
	var n := Node3D.new()
	n.name = "Laser"
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(LASER_SIZE.x, LASER_SIZE.y, LASER_SIZE.z) * scale
	body.mesh = bm
	body.material_override = material("poly")
	body.position = Vector3(-LASER_SIZE.x * 0.5, 0, 0) * scale
	n.add_child(body)
	var clamp := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.006, LASER_SIZE.y * 0.7, LASER_SIZE.z * 0.6) * scale
	clamp.mesh = cm
	clamp.material_override = material("poly")
	clamp.position = Vector3(0.002, 0, 0.004) * scale
	n.add_child(clamp)
	var lens := _tube(Vector3(-LASER_SIZE.x * 0.5, LASER_SIZE.y * 0.12, -LASER_SIZE.z * 0.5 + 0.001) * scale, 0.0045 * scale, 0.003 * scale, "lens", 10)
	n.add_child(lens)
	return n


## The magazine made longer: its bottom carried on along its own curve by MAG_LONGER of its
## height (a block as wide and deep as the bottom, and a base plate), in the gun's space; under the
## magazine node, so a reload carries it. Null when the magazine has no mesh to measure.
static func extended_mag(mag: Node3D, root: Node3D) -> Node3D:
	var pts := mag_points(mag, root)
	if pts.size() < 8:
		return null
	var lo := INF
	var hi := -INF
	for v: Vector3 in pts:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var h := hi - lo
	if h <= 0.01:
		return null
	# The bottom (its lowest sixth) and a band half way up: the line between their middles is
	# the way the magazine runs at its end (a curved one bends forward).
	var bottom := AABB()
	var mid := Vector3.ZERO
	var n_mid := 0
	var first := true
	for v: Vector3 in pts:
		if v.y < lo + h / 12.0:
			bottom = AABB(v, Vector3.ZERO) if first else bottom.expand(v)
			first = false
		elif absf(v.y - (lo + h * 0.5)) < h * 0.08:
			mid += v
			n_mid += 1
	var foot := bottom.get_center()
	foot.y = lo
	var along := Vector3.DOWN if n_mid == 0 else (foot - mid / n_mid).normalized()
	if along.y > -0.3:
		along = Vector3.DOWN
	var extra := h * MAG_LONGER
	var axis := Basis.looking_at(Vector3.FORWARD.slide(along).normalized() if absf(along.z) < 0.99 else Vector3.RIGHT, -along)
	# (looking_at: -Z forward, Y up; here the block's Y runs back up the magazine.)
	axis = Basis(axis.x, -along, axis.x.cross(-along)).orthonormalized()
	# Its cross-section across the way it runs, from its end (the last eighth along that way).
	var span_x := Vector2(INF, -INF)
	var span_z := Vector2(INF, -INF)
	for v: Vector3 in pts:
		var d := v - foot
		if d.dot(along) > -h * 0.12:
			span_x = Vector2(minf(span_x.x, d.dot(axis.x)), maxf(span_x.y, d.dot(axis.x)))
			span_z = Vector2(minf(span_z.x, d.dot(axis.z)), maxf(span_z.y, d.dot(axis.z)))
	var width := clampf(span_x.y - span_x.x, 0.015, 0.05)
	var depth := clampf(span_z.y - span_z.x, 0.02, 0.08)
	# (Centred on that cross-section, not on the lowest corner of a slanted floor plate.)
	foot += axis.x * (span_x.x + span_x.y) * 0.5 + axis.z * (span_z.x + span_z.y) * 0.5
	var n := Node3D.new()
	n.name = NODE
	# (Built in the gun's space, metres, whatever the magazine driver's own axes and scale.)
	n.transform = _world(mag).affine_inverse() * _world(root)
	var body := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(width * 0.96, extra + 0.006, depth * 0.92)
	body.mesh = b
	body.material_override = material("poly")
	body.transform = Transform3D(axis, foot + along * (extra * 0.5 - 0.003))
	n.add_child(body)
	var plate := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(width * 1.12, 0.007, depth * 1.04)
	plate.mesh = pb
	plate.material_override = material("poly")
	plate.transform = Transform3D(axis, foot + along * extra)
	n.add_child(plate)
	return n


## The magazine's vertices in `space`'s space: its meshes', or on a skinned gun those that follow
## its bone (ClassicGun.MagDriver).
static func mag_points(mag: Node3D, space: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := _world(space).affine_inverse()
	if "bone" in mag and "skeleton" in mag and mag.get("skeleton") != null:
		var skel: Skeleton3D = mag.get("skeleton")
		for mi: MeshInstance3D in skel.get_parent().find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or mi.skin == null:
				continue
			for si in mi.mesh.get_surface_count():
				var pts := posed_vertices(mi, si, mag.get("bone"), true)
				var t: Transform3D = inv * pts[1]
				for v: Vector3 in pts[0] as PackedVector3Array:
					out.append(t * v)
		return out
	var nodes: Array[Node] = mag.find_children("*", "MeshInstance3D", true, false)
	if mag is MeshInstance3D:
		nodes.append(mag)
	for mi: MeshInstance3D in nodes:
		if mi.mesh == null or _fitted(mi, mag):
			continue
		var t := inv * _world(mi)
		for si in mi.mesh.get_surface_count():
			for v: Vector3 in drawn(mi.mesh.surface_get_arrays(si)):
				out.append(t * v)
	return out


## The lowest point of the gun's own surface (root space, y) over `fore`, between the hand and the
## barrel: the handguard's underside, where a grip clamps on. The magazine is left out. From the
## mesh vertices within 3 cm ahead or behind; the hand's height plus a little when none is found.
static func underside(root: Node3D, fore: Vector3, muzzle: Vector3, mag: Node3D) -> float:
	return underside_of(gun_vertices(root, mag), fore, muzzle)


static func underside_of(verts: PackedVector3Array, fore: Vector3, muzzle: Vector3) -> float:
	var best := INF
	for v: Vector3 in verts:
		if absf(v.z - fore.z) < 0.03 and absf(v.x - muzzle.x) < 0.05 and v.y > fore.y - 0.01 and v.y < muzzle.y + 0.01:
			best = minf(best, v.y)
	return best if best < INF else fore.y + 0.024


## The handguard's left side at `fore` (root space): the farthest left of the gun's surface within
## 3 cm ahead or behind, between the hand and the barrel's height, at the middle of the height it
## spans there. Beside the barrel when none is found.
static func side_of(verts: PackedVector3Array, fore: Vector3, muzzle: Vector3) -> Vector3:
	var left := INF
	var lo := INF
	var hi := -INF
	for v: Vector3 in verts:
		if absf(v.z - fore.z) < 0.03 and absf(v.x - muzzle.x) < 0.05 and v.y > fore.y - 0.01 and v.y < muzzle.y + 0.01:
			left = minf(left, v.x)
			lo = minf(lo, v.y)
			hi = maxf(hi, v.y)
	if left == INF:
		return Vector3(muzzle.x - 0.02, (fore.y + muzzle.y) * 0.5, fore.z)
	return Vector3(left, (lo + hi) * 0.5, fore.z)


## Every vertex of the gun's meshes under `root` in root space (a skinned gun's as posed), its
## magazine's left out (those under `mag`, and on a skinned gun those that follow its bone).
static func gun_vertices(root: Node3D, mag: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var mag_bone := -1
	if mag and "bone" in mag and "skeleton" in mag:
		mag_bone = mag.get("bone")
	var inv := _world(root).affine_inverse()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or _fitted(mi, root) or (mag and mag.is_ancestor_of(mi)) or not mi.is_visible_in_tree():
			continue
		for si in mi.mesh.get_surface_count():
			var pts := posed_vertices(mi, si, mag_bone, false)
			var t: Transform3D = inv * pts[1]
			for v: Vector3 in pts[0] as PackedVector3Array:
				out.append(t * v)
	return out


## Surface `si` of `mi` as drawn: [its vertices, the transform from their space to the world]. A
## skinned surface's vertices are where its skeleton holds them now (the mesh baked in its current
## pose); with `only` true just those that `bone` weighs most on, else all but those (-1: all).
static func posed_vertices(mi: MeshInstance3D, si: int, bone: int, only: bool) -> Array:
	var arr := mi.mesh.surface_get_arrays(si)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin else null
	if skel == null or arr[Mesh.ARRAY_BONES] == null or arr[Mesh.ARRAY_WEIGHTS] == null or verts.is_empty():
		return [PackedVector3Array() if only else drawn(arr), _world(mi)]
	var ref := mi.get_skin_reference()
	var baked: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose() if ref and ref.get_skeleton().is_valid() else null
	if baked and si < baked.get_surface_count():
		var posed: PackedVector3Array = baked.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		if posed.size() == verts.size():
			verts = posed
	var used := _used_mask(arr)
	if bone < 0:
		var all := PackedVector3Array()
		for i in verts.size():
			if used.is_empty() or used[i]:
				all.append(verts[i])
		return [all, _world(mi)]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / verts.size()
	var is_bone: Array[bool] = []
	for b in mi.skin.get_bind_count():
		var sb := mi.skin.get_bind_bone(b)
		if sb < 0:
			sb = skel.find_bone(mi.skin.get_bind_name(b))
		is_bone.append(sb == bone)
	var out := PackedVector3Array()
	for i in verts.size():
		var top := -1.0
		var bi := 0
		for k in per:
			var w := weights[i * per + k]
			if w > top:
				top = w
				bi = bones[i * per + k]
		var mine := bi < is_bone.size() and is_bone[bi]
		if mine == only and (used.is_empty() or used[i]):
			out.append(verts[i])
	return [out, _world(mi)]


## A surface's vertices that its triangles use (a model's shared buffer can hold others' too).
static func drawn(arr: Array) -> PackedVector3Array:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var used := _used_mask(arr)
	if used.is_empty():
		return verts
	var out := PackedVector3Array()
	for i in verts.size():
		if used[i]:
			out.append(verts[i])
	return out


static func _used_mask(arr: Array) -> PackedByteArray:
	var out := PackedByteArray()
	if arr[Mesh.ARRAY_INDEX] == null:
		return out
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		return out
	out.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	for i in idx:
		out[i] = 1
	return out


## The bounds of every mesh under `node`, in `node`'s own space (its fitted parts left out).
static func local_bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var inv := node.global_transform.affine_inverse() if node.is_inside_tree() else Transform3D.IDENTITY
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or _fitted(mi, node):
			continue
		var t := inv * mi.global_transform if node.is_inside_tree() else _relative(mi, node)
		var b := t * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var own := (node as MeshInstance3D).mesh.get_aabb()
		out = own if first else out.merge(own)
	return out


## The bounds of every fitted part on the gun under `root` (all sockets, its magazine's too), in
## `root`'s space; an empty box when nothing is fitted.
static func fitted_bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not _fitted(mi, root):
			continue
		var b := _relative(mi, root) * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func _fitted(n: Node, top: Node) -> bool:
	while n and n != top:
		if n.name == NODE:
			return true
		n = n.get_parent()
	return false


## Where a node sits: its global transform on screen, or through its parents when off the tree.
static func _world(n: Node3D) -> Transform3D:
	return n.global_transform if n.is_inside_tree() else _relative(n, null)


static func _relative(n: Node3D, top: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n and n != top:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## Attachment `bit` (Attachments) as it lies on the ground as loot.
static func on_floor(bit: int) -> Node3D:
	# The attachment itself (the parts fitted on the gun: AttachmentModel), lying on its side, a
	# little larger than on the gun so it reads on the floor.
	var k := 1.6
	var part: Node3D = null
	match bit:
		Attachments.SUPPRESSOR:
			part = suppressor(Vector3(0, 0.035, 0.08 * k), k)
		Attachments.COMPENSATOR:
			part = compensator(Vector3(0, 0.03, 0.03 * k), k)
		Attachments.GRIP:
			part = grip(Vector3.ZERO, k)
			part.rotation.x = PI * 0.5
			part.position.y = 0.025
		Attachments.LASER:
			part = laser(k)
			part.position.y = LASER_SIZE.y * 0.5 * k
		_:
			# An extended magazine: a long curved box mag with its base plate, on its side.
			var body := Node3D.new()
			# Four overlapping blocks along a gentle curve (a rifle magazine's), the bottom one last.
			var at := Vector3.ZERO
			var ang := 0.0
			for i in 4:
				var seg := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.028, 0.072, 0.06)
				seg.mesh = bm
				seg.material_override = material("poly")
				seg.position = at
				seg.rotation.x = ang
				body.add_child(seg)
				at += Vector3(0, -cos(ang), -sin(ang)) * 0.058
				ang += 0.09
			var plate := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.034, 0.01, 0.07)
			plate.mesh = pm
			plate.material_override = material("steel")
			plate.position = at + Vector3(0, 0.03, 0)
			plate.rotation.x = ang
			body.add_child(plate)
			body.rotation.z = PI * 0.5
			body.position = Vector3(-0.1, 0.016, 0.0)
			part = body
	return part
