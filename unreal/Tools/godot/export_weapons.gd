extends SceneTree
## Every weapon model of the Godot version in its moving parts, and the player's own arms, for
## Tools/import_weapons.py (what the player holds) and Tools/grips/ (where his fingers close):
##   sh unreal/Tools/export_weapons.sh
## A weapon keeps one frame through all its files: its muzzle along -Z, its right +X, up +Y, metres,
## at its own true size, so its parts drawn at one place make the whole weapon.
## <out>/gun_<key>.glb the weapon as others see it (its magazine apart: mag_<key>.glb),
## part_<key>_<part>.glb what moves on it, arms.glb, and prop_<name>.glb what else the hands hold.
## <out>/shape_<key>.bin the parts' bare triangles, <out>/weapons.json the points on them, the arms'
## bones and their thickness, the materials.

const CARBINE_LENGTH := 0.84
## The arms' own size: as modelled a hand is 22 cm from the wrist to its finger's end, in a thin glove
## (a big man's is 20): beside weapons of their true size the hands were a giant's.
const ARMS_SIZE := 0.91
## The classic pack's bones: which part of the weapon each one carries. All others are the body's.
const CLASSIC := {
	"ak47": {"model": "AK47", "sight": "open", "parts": {"MAGAZINE": "mag", "SLIDE": "bolt", "TRIGGER": "trigger"}},
	"mp5": {"model": "MP5", "sight": "open", "parts": {"MAGASINE": "mag", "BOLT": "handle", "BOLT_02": "bolt", "TRIGGER": "trigger"}},
	"m14": {"model": "M14", "sight": "open", "parts": {"MAGAZINE": "mag", "BOLT": "bolt", "OPERATING_HANDLE": "bolt", "TRIGGER": "trigger"}},
	"m14_scope": {"model": "M14", "sight": "scope", "parts": {"MAGAZINE": "mag", "BOLT": "bolt", "OPERATING_HANDLE": "bolt", "TRIGGER": "trigger"}},
	"m700_scope": {"model": "M700", "sight": "scope", "parts": {"BOLT": "bolt", "MAGAZINE": "mag", "TRIGGER": "trigger"}},
	"m1911": {"model": "1911", "sight": "", "parts": {"MAGAZINE": "mag", "SLIDE": "slide", "TRIGGER": "trigger", "HAMMER": "hammer"}},
	"mac10": {"model": "Mac10", "sight": "open", "parts": {"MAGAZINE": "mag", "SLIDE": "bolt"}},
	"tec9": {"model": "Tec9", "sight": "", "parts": {"MAGAZINE": "mag", "SLIDE": "bolt", "TRIGGER": "trigger"}},
}
## The machine gun has no bones: its ammunition box is what lies in this box of its own space
## (muzzle +Z), and its cocking handle is a part of the body.
## The carbine's charging handle: what of it lies in this box (the weapon's own space).
const CARBINE_HANDLE := AABB(Vector3(-0.03, 0.0698, 0.1455), Vector3(0.06, 0.019, 0.0235))
## The machine gun's ammunition box (in the weapon's space: every piece lying wholly inside).
const LMG_BOX := AABB(Vector3(-0.068, -0.087, -0.174), Vector3(0.124, 0.121, 0.0885))

# (Loaded as the script runs: named outright they are compiled before the game's own singletons are.)
var Viewmodel: GDScript
var ClassicGun: GDScript
var ShotgunModel: GDScript
var ArmSleeves: GDScript

var _out := ""
var _said := {"guns": {}, "materials": {}, "arms": {}}
## key -> {part: [[mesh, surface, transform, material]]}
var _guns := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	Viewmodel = load("res://scenes/range/viewmodel.gd")
	ClassicGun = load("res://scenes/range/classic_gun.gd")
	ShotgunModel = load("res://scenes/range/shotgun_model.gd")
	ArmSleeves = load("res://scenes/range/arm_sleeves.gd")
	await _carbine()
	for key: String in CLASSIC:
		await _classic(key, CLASSIC[key])
	await _machine_gun()
	await _shotgun()
	await _props()
	for key: String in _guns:
		_write_gun(key)
	await _arms()
	var f := FileAccess.open(_out + "/weapons.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_said, "\t"))
	f.close()
	print("export: %d weapons, %d materials" % [_guns.size(), _said["materials"].size()])
	quit()


func _stage() -> Node3D:
	var at := Node3D.new()
	root.add_child(at)
	return at


static func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Everything drawn under `from` into part `part` of weapon `key`, as it stands in `space`.
func _take(key: String, part: String, from: Node, space: Node3D, but: Array = []) -> void:
	for mi: MeshInstance3D in from.find_children("*", "MeshInstance3D", true, false) + ([from] if from is MeshInstance3D else []):
		if mi.mesh == null or not _shown(mi, space) or but.any(func(n: Node) -> bool: return n == mi or n.is_ancestor_of(mi)):
			continue
		for s in mi.mesh.get_surface_count():
			_put(key, part, mi.mesh, s, space.global_transform.affine_inverse() * mi.global_transform, mi.get_active_material(s))


func _put(key: String, part: String, mesh: Mesh, surface: int, at: Transform3D, look: Material) -> void:
	if not _guns.has(key):
		_guns[key] = {}
	if not _guns[key].has(part):
		_guns[key][part] = []
	_guns[key][part].append([mesh, surface, at, look])


## A surface whose triangles wholly inside a box (in the weapon's space) are another part's.
func _cut(key: String, mesh: Mesh, surface: int, place: Transform3D, look: Material, boxes: Dictionary, whole := false) -> void:
	var a := mesh.surface_get_arrays(surface)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var by := {"body": PackedInt32Array()}
	var piece := _pieces(v, idx) if whole else PackedInt32Array()
	var inside := {}  # (piece -> whether all of it lies in the box)
	for t in range(0, idx.size(), 3):
		var part := "body"
		for name: String in boxes:
			var b: AABB = boxes[name]
			var here := b.has_point(place * v[idx[t]]) and b.has_point(place * v[idx[t + 1]]) and b.has_point(place * v[idx[t + 2]])
			if whole:
				inside[piece[idx[t]]] = inside.get(piece[idx[t]], true) and here
			elif here:
				part = name
		if whole:
			continue
		if not by.has(part):
			by[part] = PackedInt32Array()
		var into: PackedInt32Array = by[part]
		into.append_array([idx[t], idx[t + 1], idx[t + 2]])
	if whole:
		for name: String in boxes:
			by[name] = PackedInt32Array()
			for t in range(0, idx.size(), 3):
				var to: PackedInt32Array = by[name if inside[piece[idx[t]]] else "body"]
				to.append_array([idx[t], idx[t + 1], idx[t + 2]])
	for part: String in by:
		if (by[part] as PackedInt32Array).is_empty():
			continue
		var one := a.duplicate()
		one[Mesh.ARRAY_INDEX] = by[part]
		var cut := ArrayMesh.new()
		cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, one)
		_put(key, part, cut, 0, place, look)


## Which piece each vertex is of: triangles that touch are one (the seams' doubled points too).
static func _pieces(v: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	var up := PackedInt32Array()
	up.resize(v.size())
	var at := {}
	for i in v.size():
		var where := v[i].snappedf(0.0002)
		up[i] = at.get(where, i)
		at[where] = up[i]
	var top := func(i: int) -> int:
		while up[i] != i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for t in range(0, idx.size(), 3):
		var a: int = top.call(idx[t])
		up[top.call(idx[t + 1])] = a
		up[top.call(idx[t + 2])] = a
	for i in v.size():
		up[i] = top.call(i)
	return up


static func _shown(n: Node, top: Node) -> bool:
	var at := n
	while at and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


func _carbine() -> void:
	var at := _stage()
	var r: Dictionary = Viewmodel.build_rifle(at, CARBINE_LENGTH, true)
	await process_frame
	var mag: Node3D = r["mag"]
	for mi: MeshInstance3D in at.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not _shown(mi, at) or mag.is_ancestor_of(mi):
			continue
		var place := at.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			_cut("carbine", mi.mesh, s, place, mi.get_active_material(s), {"handle": CARBINE_HANDLE})
	_take("carbine", "mag", mag, at)
	var b: AABB = r["body"]
	var mg: AABB = r["magbox"]
	var sight: Vector3 = (r["scope_mesh"] as Node3D).position
	_said["guns"]["carbine"] = {"kind": "rifle", "muzzle": _v(Vector3(b.get_center().x, b.position.y + b.size.y * 0.72, b.position.z)),
		"sight": _v(sight), "mag": _v(mg.get_center()), "mag_box": [_v(mg.position), _v(mg.size)]}
	at.queue_free()


## A skinned gun taken apart by the bone each triangle hangs from.
func _classic(key: String, how: Dictionary) -> void:
	var at := _stage()
	var turned := Node3D.new()
	at.add_child(turned)
	turned.rotation.y = PI     # (its muzzle along +Z; ours along -Z)
	var gun: Node3D = ClassicGun.instantiate(how["model"])
	turned.add_child(gun)
	await process_frame
	var points := {}
	for sk: Skeleton3D in gun.find_children("*", "Skeleton3D", true, false):
		for b in sk.get_bone_count():
			points[sk.get_bone_name(b)] = at.global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_rest(b).origin
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		var place := at.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var look := mi.get_active_material(s)
			if a[Mesh.ARRAY_BONES] == null:
				_put(key, "body", mi.mesh, s, place, look)
				continue
			var by := {}
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var bone_of := _bones_of(a, mi)
			for t in range(0, idx.size(), 3):
				var bone: String = bone_of[idx[t]]
				var part := "" if bone.begins_with("BULLET") and not bone.begins_with("BULLETS") and how["model"] == "AK47" else String(how["parts"].get(bone, "body"))
				if bone.contains("BULLET"):
					part = "mag" if _low(a[Mesh.ARRAY_VERTEX], idx, t, place, points.get("MAGAZINE", points.get("MAGASINE", Vector3.ZERO))) else ""
				if part == "":
					continue
				if not by.has(part):
					by[part] = PackedInt32Array()
				var into: PackedInt32Array = by[part]
				into.append_array([idx[t], idx[t + 1], idx[t + 2]])
			for part: String in by:
				var one := a.duplicate()
				one[Mesh.ARRAY_INDEX] = by[part]
				one[Mesh.ARRAY_BONES] = null
				one[Mesh.ARRAY_WEIGHTS] = null
				var cut := ArrayMesh.new()
				cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, one)
				_put(key, part, cut, 0, place, look)
	var told := {"kind": "rifle", "muzzle": _v(points["FX_FIRE"]), "mag": _v(points.get("MAGAZINE", points.get("MAGASINE", Vector3.ZERO)))}
	for pair: Array in [["TRIGGER", "trigger"], ["FX_CASING", "eject"], ["IRONSIGHT", "front"], ["ATTACH_SCOPE", "mount"], ["HAMMER", "hammer"], ["BOLT", "bolt"], ["SLIDE", "slide"], ["OPERATING_HANDLE", "handle"]]:
		if points.has(pair[0]):
			told[pair[1]] = _v(points[pair[0]])
	if how["sight"] == "open":
		var on := Node3D.new()
		at.add_child(on)
		on.position = (points["ATTACH_SCOPE"] as Vector3) + Vector3(0.0, Viewmodel.OPEN_RISE - Viewmodel.OPEN_SUNK, 0.0)
		Viewmodel._fill_open_sight(on)
		await process_frame
		_take(key, "body", on, at)
		told["sight"] = _v(on.position)
	elif how["sight"] == "scope":
		var axis := (points["ATTACH_SCOPE"] as Vector3) + Vector3(0.0, 0.031, 0.0)
		var scope: Node3D = Viewmodel.build_scope(at, axis)
		await process_frame
		_take(key, "body", scope, at)
		told["sight"] = _v(axis)
		told["scope"] = Viewmodel.SCOPE_LENGTH
	_said["guns"][key] = told
	at.queue_free()


## The bone each vertex weighs on most, by name.
static func _bones_of(a: Array, mi: MeshInstance3D) -> PackedStringArray:
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var n: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var per := bones.size() / n
	var sk: Skeleton3D = mi.get_node(mi.skeleton)
	var out := PackedStringArray()
	for i in n:
		var best := 0
		for k in per:
			if weights[i * per + k] > weights[i * per + best]:
				best = k
		var b := bones[i * per + best]
		var said := String(mi.skin.get_bind_name(b))
		out.append(said if said != "" else String(sk.get_bone_name(mi.skin.get_bind_bone(b))))
	return out


## Whether a loose round lies in the magazine (kept with it) or in the chamber (left out: it is
## behind the bolt).
static func _low(v: PackedVector3Array, idx: PackedInt32Array, t: int, at: Transform3D, mag: Vector3) -> bool:
	return (at * v[idx[t]]).y < mag.y + 0.055


func _machine_gun() -> void:
	var at := _stage()
	var turned := Node3D.new()
	at.add_child(turned)
	turned.rotation.y = PI
	var gun: Node3D = ClassicGun.instantiate("LMG")
	turned.add_child(gun)
	await process_frame
	var points: Dictionary = gun.get_meta("points")
	var there := func(n: String) -> Vector3: return at.global_transform.affine_inverse() * gun.global_transform * (points[n] as Vector3)
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		var place := at.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			_cut("lmg", mi.mesh, s, place, mi.mesh.surface_get_material(s), {"mag": LMG_BOX}, true)
	var on := Node3D.new()
	at.add_child(on)
	on.position = (there.call("ATTACH_SCOPE") as Vector3) + Vector3(0.0, Viewmodel.OPEN_RISE - Viewmodel.OPEN_SUNK - 0.008, 0.0)
	Viewmodel._fill_open_sight(on)
	await process_frame
	_take("lmg", "body", on, at)
	_said["guns"]["lmg"] = {"kind": "lmg", "muzzle": _v(Vector3(0.0, 0.084, -0.673)), "sight": _v(on.position), "mag": _v(there.call("MAGAZINE")),
		"trigger": _v(there.call("TRIGGER")), "lift": ClassicGun.GLB["LMG"]["lift"]}
	at.queue_free()


func _shotgun() -> void:
	var at := _stage()
	var g: Dictionary = ShotgunModel.build(at)
	await process_frame
	var pump: Node3D = g["pump"]
	var shell: Node3D = g["shell"]
	_take("shotgun", "body", at, at, [pump, shell])
	_take("shotgun", "pump", pump, at)
	shell.visible = true
	_take("shotgun", "shell", shell, at)
	_said["guns"]["shotgun"] = {"kind": "shotgun", "muzzle": _v(g["muzzle"]), "sight": _v(g["bead"]), "rear": _v(g["sight"]), "grip": _v(g["grip"]),
		"fore": _v(g["fore"]), "shell": _v(shell.position), "travel": ShotgunModel.PUMP_TRAVEL, "trigger": [0.0, -0.044, 0.093], "eject": [0.0215, 0.008, 0.035],
		"mag": _v(shell.position)}
	at.queue_free()


## What else the hands hold (Tools/godot/hand_props.gd), each as a weapon is: in its parts.
func _props() -> void:
	var props: GDScript = load(get_script().resource_path.get_base_dir() + "/hand_props.gd")
	for name: String in ["frag", "smoke", "flash", "bandage", "injector", "bottle"]:
		var at := _stage()
		props.call(name, at)
		await process_frame
		for part: Node in at.get_children():
			# (A grenade's head adds to a body begun before it: the node's name is then numbered.)
			var called := String(part.name).trim_suffix("2")
			_take(name, called if not called.begins_with("@") else "body", part, at)
		_said["guns"][name] = {"kind": "prop"}
		at.queue_free()


func _write_gun(key: String) -> void:
	var parts: Dictionary = _guns[key]
	var whole := []
	for part: String in parts:
		if part != "mag" and part != "shell":
			whole += parts[part]
	_write_mesh("gun_" + key, whole, key)
	for part: String in parts:
		_write_mesh("mag_" + key if part == "mag" else "part_%s_%s" % [key, part], parts[part], key)
	# The bare triangles for the fingers: per part its name's length and name, how many, their corners.
	var f := FileAccess.open("%s/shape_%s.bin" % [_out, key], FileAccess.WRITE)
	f.store_32(parts.size())
	var box := AABB()
	for part: String in parts:
		var tris := PackedVector3Array()
		for p: Array in parts[part]:
			var a: Array = (p[0] as Mesh).surface_get_arrays(p[1])
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if a[Mesh.ARRAY_INDEX] == null or (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				for q in v:
					tris.append((p[2] as Transform3D) * q)
			else:
				for i in a[Mesh.ARRAY_INDEX]:
					tris.append((p[2] as Transform3D) * v[i])
		var name := part.to_utf8_buffer()
		f.store_32(name.size())
		f.store_buffer(name)
		f.store_32(tris.size() / 3)
		f.store_buffer(tris.to_byte_array())
		var own := AABB(tris[0], Vector3.ZERO)
		for q in tris:
			own = own.expand(q)
		box = own if box.size == Vector3.ZERO else box.merge(own)
		_said["guns"][key][part + "_box"] = [_v(own.position), _v(own.size)]
		print("export: %s %s %d triangles, box %s" % [key, part, tris.size() / 3, own])
	f.close()
	_said["guns"][key]["box"] = [_v(box.position), _v(box.size)]
	_said["guns"][key]["parts"] = parts.keys()


## One mesh, a surface a material, in its own file.
func _write_mesh(name: String, list: Array, key: String) -> void:
	var tools := {}
	for p: Array in list:
		if not tools.has(p[3]):
			tools[p[3]] = SurfaceTool.new()
		(tools[p[3]] as SurfaceTool).append_from(p[0], p[1], p[2])
	var whole := ArrayMesh.new()
	for m: Material in tools:
		(tools[m] as SurfaceTool).commit(whole)
		whole.surface_set_material(whole.get_surface_count() - 1, _bare(m, key))
	var stage := _stage()
	var one := MeshInstance3D.new()
	one.name = name
	one.mesh = whole
	stage.add_child(one)
	one.owner = stage
	_save(stage, name)


var _named := {}


## A bare material of a fixed name, its maps and values noted in the manifest (put on in Unreal).
func _bare(m: Material, key: String) -> StandardMaterial3D:
	if not _named.has(m):
		var b := m as BaseMaterial3D
		var told := {"maps": {}, "albedo": b.albedo_color.to_html(), "roughness": b.roughness, "metallic": b.metallic, "alpha": b.transparency,
			"emission": b.emission.to_html() if b.emission_enabled else ""}
		var file := ""
		for slot: String in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture"]:
			var t: Texture2D = b.get(slot)
			if t == null:
				continue
			var path := t.resource_path
			if not path.begins_with("res://assets/"):
				# (Drawn by the game itself, as the shotgun's walnut: written out.)
				path = "%s/%s_%s.png" % [_out, key, slot]
				var picture := t.get_image()
				if picture.is_compressed():
					picture.decompress()
				picture.save_png(path)
				path = "import:" + path.get_file()
			told["maps"][slot] = path
			file = file if file != "" else path.get_file().get_basename()
		if told["maps"].has("roughness_texture"):
			told["channels"] = [b.roughness_texture_channel, b.metallic_texture_channel, b.ao_texture_channel]
		var stem := String(b.resource_name)
		if stem == "" or stem.contains("lambert") or stem.begins_with("material"):
			stem = file
		if stem == "":
			stem = "%s_%s" % ["glass" if b.transparency == 1 else "plain", b.albedo_color.to_html(false)]
		stem = stem.validate_node_name().replace(" ", "_").replace(".", "_")
		var name := stem
		var n := 2
		while _said["materials"].has(name):
			if _said["materials"][name] == told:
				break
			name = "%s_%d" % [stem, n]
			n += 1
		_said["materials"][name] = told
		var out := StandardMaterial3D.new()
		out.resource_name = name
		_named[m] = out
	return _named[m]


func _save(stage: Node3D, name: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(stage, state)
	if err == OK:
		err = doc.write_to_filesystem(state, "%s/%s.glb" % [_out, name])
	if err != OK:
		print("export: ERROR %s.glb %s" % [name, error_string(err)])
	stage.queue_free()


static func _clean(bone: String) -> String:
	return bone.replace(".", "_").replace(" ", "_")


static func _plain(t: Transform3D) -> Transform3D:
	return Transform3D(t.basis.orthonormalized(), t.origin)


## The player's own arms: their mesh on clean bones, a vertex colour telling the cloth (green), the
## glove's finger ends (red) from the rest, and each finger bone's length and thickness.
func _arms() -> void:
	var from: Node3D = (load(Viewmodel.ARMS_SCENE) as PackedScene).instantiate()
	root.add_child(from)
	await process_frame
	var skel: Skeleton3D = from.find_children("*", "Skeleton3D", true, false)[0]
	var mi: MeshInstance3D = from.find_children("*", "MeshInstance3D", true, false)[0]
	var stage := _stage()
	var to := Skeleton3D.new()
	to.name = "Skeleton"
	stage.add_child(to)
	to.owner = stage
	# Only the bones that carry something: no poles, controls or ends (their places are noted).
	var kept := {}
	var rests := {}
	for b in skel.get_bone_count():
		var n := String(skel.get_bone_name(b))
		rests[b] = _plain(from.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_rest(b))
		rests[b].origin *= ARMS_SIZE
		if n.contains("pole") or n.contains("control") or n.contains("_end"):
			continue
		kept[b] = to.add_bone(_clean(n))
	var told := []
	for b: int in kept:
		var up := skel.get_bone_parent(b)
		to.set_bone_parent(kept[b], kept.get(up, -1))
		to.set_bone_rest(kept[b], (rests[up] as Transform3D).affine_inverse() * rests[b] if up >= 0 else rests[b])
	to.reset_bone_poses()
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n_: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var per := bones.size() / v.size()
	var place := from.global_transform.affine_inverse() * mi.global_transform
	# Bound in the frame of `from`: a bind takes a vertex there to its bone.
	var skin := Skin.new()
	var bind_to := PackedInt32Array()
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i)
		if String(mi.skin.get_bind_name(i)) != "":
			b = skel.find_bone(mi.skin.get_bind_name(i))
		while not kept.has(b) and b >= 0:
			b = skel.get_bone_parent(b)
		bind_to.append(b)
	for b: int in kept:
		skin.add_bind(kept[b], (rests[b] as Transform3D).affine_inverse())
	# (At rest a vertex stands where its bones put it: the mesh's own place is under the skin's binds.)
	var where := PackedVector3Array()
	for i in v.size():
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			var bind := bones[i * per + k]
			var b0 := mi.skin.get_bind_bone(bind)
			if String(mi.skin.get_bind_name(bind)) != "":
				b0 = skel.find_bone(mi.skin.get_bind_name(bind))
			var whole := from.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_rest(b0) * mi.skin.get_bind_pose(bind)
			p += whole * v[i] * w
			q += whole.basis * n_[i] * w
		p *= ARMS_SIZE
		where.append(p)
		v[i] = p
		n_[i] = q.normalized()
	for i in bones.size():
		bones[i] = kept[bind_to[bones[i]]]
	var sleeve: Dictionary = ArmSleeves.sleeve_triangles(a[Mesh.ARRAY_TEX_UV], idx)
	var colours := PackedColorArray()
	colours.resize(v.size())
	colours.fill(Color(0, 0, 0, 1))
	for t: int in sleeve:
		for j in 3:
			colours[idx[t * 3 + j]].g = 1.0
	for i in v.size():
		for k in per:
			var name := to.get_bone_name(bones[i * per + k])
			if name.contains("3_") and not name.contains("thumb"):
				colours[i].r += weights[i * per + k]
			elif name.contains("thumb3"):
				colours[i].r += weights[i * per + k]
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n_
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_COLOR] = colours
	a[Mesh.ARRAY_TANGENT] = null
	for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		a[c] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	var look := StandardMaterial3D.new()
	look.resource_name = "arms"
	look.vertex_color_use_as_albedo = false
	mesh.surface_set_material(0, look)
	var one := MeshInstance3D.new()
	one.name = "Arms"
	one.mesh = mesh
	one.skin = skin
	to.add_child(one)
	one.owner = stage
	one.skeleton = NodePath("..")
	# The hands' skin for the finger tool: a place, a normal, four bones and weights a vertex; the triangles.
	var f := FileAccess.open(_out + "/arms_skin.bin", FileAccess.WRITE)
	f.store_32(v.size())
	for i in v.size():
		for x: float in [v[i].x, v[i].y, v[i].z, n_[i].x, n_[i].y, n_[i].z]:
			f.store_float(x)
		for k in 4:
			f.store_32(bones[i * per + k])
			f.store_float(weights[i * per + k])
	f.store_32(idx.size() / 3)
	f.store_buffer(idx.to_byte_array())
	f.close()
	# For the fingers: each kept bone's place, its end, and how thick the glove is round it.
	for b: int in kept:
		var g: Transform3D = rests[b]
		var end := Vector3.ZERO
		var down := []
		for c in skel.get_bone_count():
			if skel.get_bone_parent(c) == b:
				down.append((rests[c] as Transform3D).origin)
		if down.size() == 1:
			end = down[0]
		var thick := []
		if end != Vector3.ZERO:
			for i in v.size():
				var most := 0.0
				for k in per:
					if bones[i * per + k] == kept[b]:
						most = maxf(most, weights[i * per + k])
				if most > 0.75:
					var near := Geometry3D.get_closest_point_to_segment(where[i], g.origin, end)
					thick.append(near.distance_to(where[i]))
		thick.sort()
		told.append({"name": to.get_bone_name(kept[b]), "parent": to.get_bone_parent(kept[b]), "at": _v(g.origin),
			"x": _v(g.basis.x), "y": _v(g.basis.y), "z": _v(g.basis.z), "end": _v(end), "thick": thick[thick.size() / 2] if thick.size() > 0 else 0.0})
	_said["arms"] = {"bones": told}
	_save(stage, "arms")
	from.queue_free()
