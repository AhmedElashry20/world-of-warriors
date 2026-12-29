extends SceneTree
## Records the soldier as the Godot version poses him, for Tools/import_soldier.py: his body with
## each weapon's hold (its clips, IK and grip baked to plain bone animation, a "weapon" and a "mag"
## bone carrying what the hands hold), the player's own arms with the same weapons at the hip,
## aimed and reloading, and the weapons themselves.
##   sh unreal/Tools/export_soldier.sh
## <out>/body.glb, arms.glb: mesh, skeleton and every clip.  gun_<hold>.glb, mag_<hold>.glb.
## <out>/soldier.json: the clips' lengths and paces, the materials' names.

const FPS := 30.0
const SETTLE := 45          # frames for a pose to ease in before it is recorded
const LOOK := 6.0           # seconds recorded of a gait, to find a whole number of steps in
## The holds: the body's weapon index and the view's kit (the same order in both).
const HOLDS := {"rifle": 0, "pistol": 1, "marksman": 2, "shotgun": 3}
const WAYS := {"f": 0.0, "b": PI, "l": PI * 0.5, "r": -PI * 0.5}
const AIM := 1.0            # radians, the aim clips' look up and down
const RELOAD := 2.0         # seconds, the reload clips' length (played to the weapon's own time)

var _out := ""
var _said := {"clips": {}, "materials": {}}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	await _body()
	await _arms()
	var f := FileAccess.open(_out + "/soldier.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_said, "\t"))
	f.close()
	print("export: %d clips" % _said["clips"].size())
	quit()


## Follows a posed skeleton: every bone's place in `space`, as each frame's last modifier leaves it.
class Recorder:
	var skel: Skeleton3D
	var space: Node3D
	var held: Array          # nodes carried as bones: "weapon", "mag"
	var now: Array[Transform3D] = []

	func _init(s: Skeleton3D, sp: Node3D) -> void:
		skel = s
		space = sp
		skel.skeleton_updated.connect(read)

	func read() -> void:
		var out: Array[Transform3D] = []
		var to := space.global_transform.affine_inverse() * skel.global_transform
		for b in skel.get_bone_count():
			out.append(to * skel.get_bone_global_pose(b))
		now = out

	## The bones, then what is held (read when the frame is over: they follow the hands' targets).
	func frame() -> Array[Transform3D]:
		var out := now.duplicate()
		for n: Node3D in held:
			out.append(space.global_transform.affine_inverse() * n.global_transform)
		return out


func _body() -> void:
	NimrModel.use_atlas = false
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 1.4, -3.0)     # (near: every bone posed every frame, RigCopy)
	cam.look_at(Vector3(0, 1, 0))
	cam.current = true
	var tip := Node3D.new()
	world.add_child(tip)
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	s.team = 0
	s.manual_animation = true
	tip.add_child(s)
	await process_frame
	var skel: Skeleton3D = s.nimr.find_children("*", "Skeleton3D", true, false)[0]
	var rec := Recorder.new(skel, world)
	var clips := {}
	for hold: String in HOLDS:
		s.set_model("", false)
		s.set_weapon(HOLDS[hold])
		var gun: Node3D = {"rifle": s._rifle, "marksman": s._rifle, "shotgun": s._shotgun, "pistol": s._pistol}[hold]
		await _frames(2)
		rec.held = [gun, s._carbine_mag if hold == "rifle" else gun]
		var gaits := {"walk": s._dir_speeds[0], "jog": s._dir_speeds[1]}
		var p := {"speed": 0.0, "crouch": 0.0, "pitch": 0.0, "lie": 0.0, "raised": 1.0, "off": 0.0, "air": 0.0}
		clips[hold + "_idle"] = await _loop(s, tip, rec, p, 0.0)
		clips[hold + "_ease"] = await _loop(s, tip, rec, _with(p, {"raised": 0.0}), 0.0)
		clips[hold + "_up"] = await _still(s, tip, rec, _with(p, {"pitch": AIM}))
		clips[hold + "_down"] = await _still(s, tip, rec, _with(p, {"pitch": -AIM}))
		for g: String in gaits:
			for w: String in WAYS:
				var pace: float = gaits[g][WAYS.keys().find(w)]
				clips["%s_%s_%s" % [hold, g, w]] = await _loop(s, tip, rec, _with(p, {"speed": pace, "off": WAYS[w]}), pace)
		clips[hold + "_run"] = await _loop(s, tip, rec, _with(p, {"speed": s._gait[2], "raised": 0.6}), s._gait[2])
		clips[hold + "_sprint"] = await _loop(s, tip, rec, _with(p, {"speed": s._gait[3], "raised": 0.0}), s._gait[3])
		clips[hold + "_crouch"] = await _loop(s, tip, rec, _with(p, {"crouch": 1.0}), 0.0)
		clips[hold + "_sneak"] = await _loop(s, tip, rec, _with(p, {"crouch": 1.0, "speed": 0.88}), 0.88)
		clips[hold + "_lie"] = await _loop(s, tip, rec, _with(p, {"lie": 1.0}), 0.0)
		clips[hold + "_crawl"] = await _loop(s, tip, rec, _with(p, {"lie": 1.0, "speed": 0.8}), 0.8)
		clips[hold + "_air"] = await _still(s, tip, rec, _with(p, {"air": 1.0}))
		clips[hold + "_reload"] = await _once(s, tip, rec, p)
		_gun(gun, s._carbine_mag if hold == "rifle" else null, "tp_" + hold)
	var meshes: Array = s.nimr.find_children("Nimr*", "MeshInstance3D", true, false)
	_write("body", skel, meshes, ["CC_Base_R_Hand", "weapon"], clips, rec, world)
	world.queue_free()
	await _frames(2)


func _with(p: Dictionary, more: Dictionary) -> Dictionary:
	var out := p.duplicate()
	out.merge(more, true)
	return out


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _step(s: Node3D, tip: Node3D, p: Dictionary) -> void:
	tip.rotation.x = -1.48 * float(p["lie"])
	s.move_off = p["off"]
	s.air = p["air"]
	s.air_rise = 0.0
	s.animate(p["speed"], p["crouch"], p["pitch"], 1.48 * float(p["lie"]), p["raised"])
	s.step_animation(1.0 / FPS)
	await process_frame


## A gait's steps over and over: a stretch whose end is most like its start, begun as the left foot
## passes highest (so that every gait starts on the same step and they blend in time).
func _loop(s: Node3D, tip: Node3D, rec: Recorder, p: Dictionary, pace: float) -> Dictionary:
	for i in SETTLE:
		await _step(s, tip, p)
	var all := []
	for i in int(LOOK * FPS):
		await _step(s, tip, p)
		all.append(rec.frame())
	var foot := rec.skel.find_bone("CC_Base_L_Foot")
	if pace <= 0.0:
		# Standing: a breath or so, its end eased back into its start (_seam).
		return {"frames": _seam(all.slice(LEAD, LEAD + 90), all.slice(0, LEAD)), "pace": 0.0}
	var from := LEAD
	for i in range(LEAD, LEAD + int(FPS * 1.6)):
		if (all[i][foot] as Transform3D).origin.y > (all[from][foot] as Transform3D).origin.y:
			from = i
	var best := INF
	var length := 0
	var offs := {}
	for n in range(int(FPS * 0.45), int(FPS * 2.6)):
		var off := 0.0
		for k in range(0, 12, 3):
			for b in rec.skel.get_bone_count():
				off += (all[from + k][b] as Transform3D).origin.distance_squared_to((all[from + k + n][b] as Transform3D).origin)
		offs[n] = off
		best = minf(best, off)
	# The first whole cycle, not two of them: the shortest that is nearly as good as the best, or
	# within a few millimetres a bone.
	var fine := maxf(best * 2.0, 4.0 * rec.skel.get_bone_count() * 0.008 * 0.008)
	for n: int in offs:
		if offs[n] <= fine and offs[n] <= offs.get(n + 1, INF):
			length = n
			best = offs[n]
			break
	return {"frames": _seam(all.slice(from, from + length), all.slice(from - LEAD, from)), "pace": pace, "miss": sqrt(best / 4.0 / rec.skel.get_bone_count())}


## The last frames turned, one by one, into those that led up to the first (`before`): the loop closes
## without a jump and without the feet slowing for it.
const LEAD := 10
func _seam(frames: Array, before: Array) -> Array:
	var over := mini(before.size(), frames.size() / 2)
	for i in over:
		var k := smoothstep(0.0, 1.0, float(i + 1) / (over + 1))
		var a: Array = frames[frames.size() - over + i]
		var to: Array = before[before.size() - over + i]
		for b in a.size():
			a[b] = (a[b] as Transform3D).interpolate_with(to[b], k)
	frames.append(frames[0])
	return frames


func _still(s: Node3D, tip: Node3D, rec: Recorder, p: Dictionary) -> Dictionary:
	for i in SETTLE:
		await _step(s, tip, p)
	var f := rec.frame()
	return {"frames": [f, f], "pace": 0.0}


func _once(s: Node3D, tip: Node3D, rec: Recorder, p: Dictionary) -> Dictionary:
	var frames := []
	for i in SETTLE:
		await _step(s, tip, p)
	var n := int(RELOAD * FPS)
	for i in n + 1:
		s.set_action("reload", clampf(float(i) / n, 0.001, 0.999))
		await _step(s, tip, p)
		frames.append(rec.frame())
	s.set_action("", 0.0)
	return {"frames": frames, "pace": 0.0}


## The player's own arms, in the eye's space (its origin the eye, looking along -Z).
func _arms() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	var me: Node = load("res://scenes/range/net_player.gd").new()   # (never in the tree: only read)
	var datas := []
	for id: String in ["rifle", "pistol", "dmr", "shotgun"]:
		datas.append(load("res://data/weapons/%s.tres" % id))
	me.loadout = load("res://core/net/loadout.gd").new(datas)
	var rec := Recorder.new(vm._skel, cam)
	var clips := {}
	for hold: String in HOLDS:
		var index: int = HOLDS[hold]
		var lo: RefCounted = me.loadout
		if index == 1:
			lo.slot = 1
		else:
			lo.slot = 0
			lo.primary = index
		var w: RefCounted = lo.weapons[lo.held_index()]
		for pose: String in ["hip", "aim", "sprint", "reload"]:
			w.ads = 1.0 if pose == "aim" else 0.0
			w.reload_left = 0.0
			me.sprinting = pose == "sprint"
			me.velocity = Vector3(0, 0, -0.0001 if pose != "sprint" else -1.01)
			for i in SETTLE * 2:
				vm.update_pose(me, 1.0 / FPS)
				await process_frame
			rec.held = [vm._root, vm._mag]
			var frames := []
			if pose == "reload":
				# (A round left: no pull at the charging handle.)
				w.ammo = 1
				var total: float = w.data.reload_time
				var n := int(RELOAD * FPS)
				for i in n + 1:
					w.reload_left = maxf(total * (1.0 - float(i) / n), 0.001)
					vm.update_pose(me, 1.0 / FPS)
					await process_frame
					frames.append(rec.frame())
			else:
				for i in 2:
					frames.append(rec.frame())
				frames = [frames[0], frames[0]]
			clips["%s_%s" % [hold, pose]] = {"frames": frames, "pace": 0.0}
		w.reload_left = 0.0
		for i in 3:
			vm.update_pose(me, 1.0 / FPS)
			await process_frame
		_gun(vm._root, vm._mag, hold, [vm._flash, vm._glare])
		_said["muzzle_" + hold] = [vm._muzzle.x, vm._muzzle.y, vm._muzzle.z]
		# The ring and dot in the sight's window (none on a scoped weapon): its middle and its size.
		if vm._ads_sight is MeshInstance3D and (vm._ads_sight as MeshInstance3D).mesh is QuadMesh:
			var ring: MeshInstance3D = vm._ads_sight
			_said["ring_" + hold] = [ring.position.x, ring.position.y, ring.position.z, (ring.mesh as QuadMesh).size.x]
	_write("arms", vm._skel, vm._arm_meshes, ["hand.R_024", "weapon"], clips, rec, cam)
	me.free()
	world.queue_free()


## A clip's frames as an animation on a clean skeleton (its own scale taken out: metres), the mesh
## bound to it, in one glTF file.
func _write(name: String, skel: Skeleton3D, meshes: Array, under: Array, clips: Dictionary, rec: Recorder, space: Node3D) -> void:
	var stage := Node3D.new()
	stage.name = name.capitalize()
	root.add_child(stage)
	var to := Skeleton3D.new()
	to.name = "Skeleton"
	stage.add_child(to)
	to.owner = stage
	var n := skel.get_bone_count()
	var scale_by := skel.global_transform.basis.get_scale().x
	var rests: Array[Transform3D] = []
	for b in n:
		rests.append(_plain(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_by), Vector3.ZERO) * skel.get_bone_global_rest(b)))
		to.add_bone(_clean(skel.get_bone_name(b)))
	for b in n:
		var up := skel.get_bone_parent(b)
		to.set_bone_parent(b, up)
		to.set_bone_rest(b, rests[up].affine_inverse() * rests[b] if up >= 0 else rests[b])
	var parents := []
	for b in n:
		parents.append(skel.get_bone_parent(b))
	for k in 2:
		to.add_bone(["weapon", "mag"][k])
		var up := to.find_bone(_clean(under[k]))
		to.set_bone_parent(n + k, up)
		to.set_bone_rest(n + k, Transform3D.IDENTITY)
		parents.append(up)
		rests.append(rests[up])
	to.reset_bone_poses()
	for mi: MeshInstance3D in meshes:
		var one := MeshInstance3D.new()
		one.name = mi.name
		# (The mesh may be in other units than its bones, its binds between them: a centimetre body on
		# a metre skeleton.)
		var first: int = mi.skin.get_bind_bone(0)
		if first < 0 or String(mi.skin.get_bind_name(0)) != "":
			first = skel.find_bone(mi.skin.get_bind_name(0))
		var mesh_by := scale_by * (skel.get_bone_global_rest(first) * mi.skin.get_bind_pose(0)).basis.get_scale().x
		one.mesh = _scaled(mi, mesh_by)
		var skin := Skin.new()
		for i in mi.skin.get_bind_count():
			var bone: int = mi.skin.get_bind_bone(i)
			if bone < 0 or String(mi.skin.get_bind_name(i)) != "":
				bone = skel.find_bone(mi.skin.get_bind_name(i))
			# The bind takes mesh space to the bone's: the same one with the scale taken out of both sides.
			var b: Transform3D = mi.skin.get_bind_pose(i)
			var whole := (Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * mesh_by), Vector3.ZERO) * b.affine_inverse())
			skin.add_bind(bone, (_plain(whole)).affine_inverse())
		# (The carried two weigh on nothing, but only a skin's own joints keep their clips in Unreal.)
		for k in 2:
			skin.add_bind(n + k, rests[n + k].affine_inverse())
		one.skin = skin
		to.add_child(one)
		one.owner = stage
		one.skeleton = NodePath("..")
	var player := AnimationPlayer.new()
	player.name = "Clips"
	stage.add_child(player)
	player.owner = stage
	var lib := AnimationLibrary.new()
	for clip: String in clips:
		var frames: Array = clips[clip]["frames"]
		var a := Animation.new()
		a.length = (frames.size() - 1) / FPS
		for b in parents.size():
			var path := NodePath("Skeleton:" + to.get_bone_name(b))
			var turn := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(turn, path)
			var move := a.add_track(Animation.TYPE_POSITION_3D)
			a.track_set_path(move, path)
			var was := Quaternion.IDENTITY
			for i in frames.size():
				var g := _plain(frames[i][b])
				var up: int = parents[b]
				var local := _plain(frames[i][up]).affine_inverse() * g if up >= 0 else g
				var q := local.basis.get_rotation_quaternion()
				if i > 0 and was.dot(q) < 0.0:
					q = -q
				was = q
				a.rotation_track_insert_key(turn, i / FPS, q)
				a.position_track_insert_key(move, i / FPS, local.origin)
		lib.add_animation(clip, a)
		_said["clips"]["%s/%s" % [name, clip]] = {"seconds": a.length, "pace": clips[clip]["pace"], "miss": clips[clip].get("miss", 0.0)}
	player.add_animation_library("", lib)
	_save(stage, name)


## A place without its scale.
static func _plain(t: Transform3D) -> Transform3D:
	return Transform3D(t.basis.orthonormalized(), t.origin)


static func _clean(bone: String) -> String:
	return bone.replace(".", "_").replace(" ", "_")


## A mesh grown by `by`, on bare materials of the same names (the maps are put on in Unreal).
func _scaled(mi: MeshInstance3D, by: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] *= by
		a[Mesh.ARRAY_VERTEX] = v
		var eight := (a[Mesh.ARRAY_BONES] as PackedInt32Array).size() == v.size() * 8 if a[Mesh.ARRAY_BONES] != null else false
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight else 0)
		out.surface_set_material(s, _bare(mi.mesh.surface_get_material(s) if String(mi.name).begins_with("Nimr") else null, "arms_%d" % s, mi.get_active_material(s)))
	return out


## Noted in the manifest: which maps and colours the material had.
func _bare(m: Material, other: String, worn: Material) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	var name := String(m.resource_name) if m and String(m.resource_name) != "" else other
	out.resource_name = name.validate_node_name().replace(" ", "_")
	var told := {"kind": worn.get_class() if worn else "", "maps": {}, "values": {}}
	if worn is BaseMaterial3D:
		var b := worn as BaseMaterial3D
		for slot: String in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture", "emission_texture"]:
			var t: Texture2D = b.get(slot)
			if t:
				var file := t.resource_path
				# (A picture the game draws itself, as the shotgun's walnut, has no file: written out.)
				if not file.begins_with("res://assets/") and t.get_image():
					file = "%s_%s.png" % [name, slot]
					var picture := t.get_image()
					if picture.is_compressed():
						picture.decompress()
					picture.save_png(_out + "/" + file)
					file = "res://unreal/Import/Soldier/" + file
				told["maps"][slot] = file
		told["values"] = {"albedo": b.albedo_color.to_html(), "roughness": b.roughness, "metallic": b.metallic, "alpha": b.transparency, "emission": b.emission.to_html() if b.emission_enabled else ""}
	elif worn is ShaderMaterial:
		var sm := worn as ShaderMaterial
		told["shader"] = sm.shader.resource_path
		for u: Dictionary in sm.shader.get_shader_uniform_list():
			var v: Variant = sm.get_shader_parameter(u["name"])
			if v is Texture2D:
				told["maps"][u["name"]] = (v as Texture2D).resource_path
			elif v != null:
				told["values"][u["name"]] = str(v)
	_said["materials"][String(out.resource_name)] = told
	return out


## A weapon as it is built for the hands, in its own space, a surface a material; its magazine apart.
func _gun(at: Node3D, mag: Node3D, name: String, but := []) -> void:
	for part in (2 if mag else 1):
		var from: Node3D = mag if part == 1 else at
		var space := from.global_transform if part == 0 else _plain(from.global_transform)   # (as its bone: no scale)
		var tools := {}          # material -> its surface being built
		for mi: MeshInstance3D in from.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or mi in but or not _shown(mi, from) or (part == 0 and mag and mag.is_ancestor_of(mi)):
				continue
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				if not tools.has(m):
					tools[m] = SurfaceTool.new()
				(tools[m] as SurfaceTool).append_from(mi.mesh, s, space.affine_inverse() * mi.global_transform)
		if tools.is_empty():
			continue
		var whole := ArrayMesh.new()
		for m: Material in tools:
			(tools[m] as SurfaceTool).commit(whole)
			var i := whole.get_surface_count() - 1
			whole.surface_set_material(i, _bare(null, "%s%s_%d" % [name, "_mag" if part == 1 else "", i], m))
		print("export: %s part %d box %s" % [name, part, whole.get_aabb()])
		if part == 0:
			var low := whole.get_aabb().position
			_said["corner_" + name] = [low.x, low.y, low.z]    # (where each view's frame is on the weapon)
		if name.begins_with("tp_"):
			continue    # (the same weapon as in the player's own hands: only measured, to be sure of that)
		var stage := Node3D.new()
		stage.name = name
		root.add_child(stage)
		var one := MeshInstance3D.new()
		one.name = ("gun_" if part == 0 else "mag_") + name
		one.mesh = whole
		stage.add_child(one)
		one.owner = stage
		_save(stage, one.name)


static func _shown(n: Node3D, top: Node3D) -> bool:
	var at: Node = n
	while at and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


func _save(stage: Node3D, name: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(stage, state)
	if err == OK:
		err = doc.write_to_filesystem(state, "%s/%s.glb" % [_out, name])
	print("export: %s.glb %s" % [name, error_string(err)])
	stage.queue_free()
