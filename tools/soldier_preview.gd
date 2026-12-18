extends SceneTree
## Renders the third-person soldier on its own from a few angles, for quick checks of the
## model, materials, animation and rifle IK.
##   godot --path . --resolution 960x720 --script res://tools/soldier_preview.gd -- <out_dir> [speed] [pitch] [teams] [slot] [action] [raised]
## `raised`: 1 (default) the weapon aimed along the look, 0 at the low ready.
## `teams` (e.g. "-1,0,1") lines up one soldier per team camo, 1 m apart, the first in the middle
## of the frame as without it.
## Anywhere after <out_dir>: `carry=<right>,<left>,<holster>` the weapons carried and not in the
## hands (CarriedGuns: a built-in weapon's name, rifle dmr shotgun pistol, or a code of the owner's
## list; empty for none), `pack=<0..3>` the backpack's level, `close` also the hands, the back and
## the right hip close up (soldier_close_*.png), `name=<n>` pictures named soldier_<n>_<view>.png,
## `drop=free` falling out of the plane as NetPlayer draws it (nothing in the hands, tipped forward,
## looking down) or `drop=chute` under the canopy (the hands on its lines, the canopy over him),
## also seen as the player sees himself from behind and above (soldier_<n>_game.png); `drop=old`
## after it: the body as it was drawn before SoldierModel.fall (its amount left at 0).

## The parachute flare for drop=chute (`flare=`).
var flare_at := 0.0
## A steering pull for drop=chute (`steer=`).
var steer_at := 0.0
var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# The named ones, taken out of the list: the rest are told by their place in it, as before.
	var drop := ""
	var drop_old := false
	var carry := PackedStringArray()
	var pack := -1
	var close := false
	var label := ""
	var plain := PackedStringArray()
	for a: String in args:
		if a.begins_with("carry="):
			carry = a.trim_prefix("carry=").split(",")
		elif a.begins_with("pack="):
			pack = int(a.trim_prefix("pack="))
		elif a.begins_with("gfx="):
			# The graphics tier the bodies are built for (their detail-level bias: Quality.body_lod_bias).
			# (Settings by its node: the autoloads aren't names a --script tool compiles against.)
			root.get_node("Settings").set("graphics", int(a.trim_prefix("gfx=")))
		elif a.begins_with("name="):
			label = a.trim_prefix("name=") + "_"
		elif a == "close":
			close = true
		elif a.begins_with("drop="):
			drop = a.trim_prefix("drop=")
		elif a.begins_with("flare="):
			flare_at = float(a.trim_prefix("flare="))
		elif a.begins_with("steer="):
			steer_at = float(a.trim_prefix("steer="))
		elif a == "drop=old" or a == "old":
			drop_old = true
		else:
			plain.append(a)
	args = plain
	_out = args[0] if args.size() > 0 else "user://"
	var speed := float(args[1]) if args.size() > 1 else 0.0
	var pitch := float(args[2]) if args.size() > 2 else 0.0
	var raised := float(args[6]) if args.size() > 6 else 1.0
	## `crouch` (8th): 0..1.
	var crouch := float(args[7]) if args.size() > 7 else 0.0
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f9aa6")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	world.add_child(sun)
	var teams := (args[3] if args.size() > 3 else "-1").split(",")
	var soldiers: Array[Node3D] = []
	for i in teams.size():
		var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
		s.team = int(teams[i])
		s.position.x = 1.0 * i - (teams.size() - 1) * 0.5
		world.add_child(s)
		soldiers.append(s)
	var soldier := soldiers[0]
	# Slot 1: the pistol in the hands.
	await process_frame
	for s in soldiers:
		s.set_weapon(int(args[4]) if args.size() > 4 else 0)
		# An arm move (cook, throw, climb) in full.
		if args.size() > 5:
			s.set_action(args[5], 1.0)
		if pack >= 0:
			s.set_kit(-1, -1, pack)
		if not carry.is_empty():
			var carried: Array[WeaponData] = [null, null, null]
			for k in mini(carry.size(), 3):
				carried[k] = _weapon(carry[k])
			s.set_carried(carried[0], carried[1], carried[2])
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	if drop != "":
		await _drop_views(soldier, world, cam, drop, drop_old, label)
		quit()
		return
	for i in 30:
		for s in soldiers:
			s.animate(speed, crouch, pitch, 0.0, raised)
		await process_frame
	# `prone` (9th, 1): lying as a prone player is drawn (tilted on a holder, as NetPlayer's body),
	# crawling at `speed`: four side views 0.2 s apart (soldier_crawl_0..3.png), then quit.
	if args.size() > 8 and args[8] == "1":
		var holder := Node3D.new()
		world.add_child(holder)
		soldier.reparent(holder)
		holder.rotation.x = -1.48
		holder.position = Vector3(0.0, 0.16, 0.85)
		# From above and a little behind: the knees come up beside the body, along the ground.
		cam.position = Vector3(0.0, 3.4, 2.4)
		cam.look_at(Vector3(0, 0.2, 0.0))
		for shot in 4:
			var t := 0.0
			while t < 0.2:
				soldier.animate(speed, 0.0, pitch, 1.48, raised)
				await process_frame
				t += 1.0 / 60.0
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_out.path_join("soldier_crawl_%d.png" % shot))
		quit()
		return
	var views := {"front": Vector3(0.6, 1.3, -3.6), "side": Vector3(3.6, 1.3, -0.3), "back": Vector3(-0.8, 1.5, 3.4)}
	for v in views:
		cam.position = views[v] * (1.0 + 0.45 * (soldiers.size() - 1))
		cam.look_at(Vector3(0, 1.05, 0))
		for i in 3:
			soldier.animate(speed, crouch, pitch, 0.0, raised)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join("soldier_%s%s.png" % [label, v]))
	if close:
		# Close up: the hands on the weapon from his right and from ahead on his left, his back,
		# and his right hip. [the eye, what it looks at]
		var near := {"close_right": [Vector3(1.5, 1.4, -0.45), Vector3(0.1, 1.3, -0.25)], "close_left": [Vector3(-1.1, 1.45, -1.4), Vector3(0.05, 1.3, -0.3)],
			"close_back": [Vector3(0.5, 1.5, 1.7), Vector3(0.0, 1.2, 0.1)], "close_back_side": [Vector3(1.7, 1.3, 0.7), Vector3(0.1, 1.2, 0.15)],
			"close_hip": [Vector3(1.3, 0.95, -0.5), Vector3(0.15, 0.8, 0.0)], "close_hip_back": [Vector3(0.9, 0.95, 1.1), Vector3(0.15, 0.8, 0.0)]}
		for v: String in near:
			cam.fov = 30
			cam.position = near[v][0]
			cam.look_at(near[v][1])
			for i in 3:
				soldier.animate(speed, crouch, pitch, 0.0, raised)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_out.path_join("soldier_%s%s.png" % [label, v]))
	# Where each carried weapon is now (the soldier's own frame) and how large its model is.
	for place: String in (soldier.get("_carry_built") if soldier.get("_carry_built") != null else {}):
		for k: String in soldier._carry_built[place]:
			var g: Node3D = soldier._carry_built[place][k]
			print("CARRIED %s %s: at %s size %s shown %s" % [place, k, (soldier.global_transform.affine_inverse() * g.global_position).snapped(Vector3.ONE * 0.001), (g.get_meta("size", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.001), g.is_visible_in_tree()])
	# The backpack's box as it would be with the body at rest (the soldier's own frame): what a
	# weapon carried on the back has to clear.
	if soldier.nimr:
		var nsk: Skeleton3D = soldier.nimr.find_children("*", "Skeleton3D", true, false)[0]
		var spine := nsk.find_bone("CC_Base_Spine02")
		for piece: Node3D in soldier.nimr.find_children("backpack", "Node3D", true, false):
			if not piece.is_visible_in_tree():
				continue
			# From the world, through the bone as posed, back out through the bone at rest.
			var to_rest: Transform3D = (nsk.global_transform.affine_inverse() * soldier.global_transform).affine_inverse() * nsk.get_bone_global_rest(spine) * nsk.get_bone_global_pose(spine).affine_inverse() * nsk.global_transform.affine_inverse()
			var box := AABB()
			var first := true
			for mi: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
				var b: AABB = to_rest * mi.global_transform * mi.get_aabb()
				box = b if first else box.merge(b)
				first = false
			print("PACK at rest: from %s to %s" % [box.position.snapped(Vector3.ONE * 0.001), box.end.snapped(Vector3.ONE * 0.001)])
	var sk: Skeleton3D = soldier.skeleton
	for b in ["Bip01", "Bip01 R Hand", "Bip01 L Hand", "Bip01 Head"]:
		var i := sk.find_bone(b)
		print("%-14s global %s" % [b, (sk.global_transform * sk.get_bone_global_pose(i)).origin.snapped(Vector3.ONE * 0.01)])
	print("skeleton node scale %s, global basis scale %s" % [sk.scale, sk.global_transform.basis.get_scale().snapped(Vector3.ONE * 0.001)])
	quit()


## A weapon by name: a built-in one's (data/weapons/<name>.tres) or a code of the owner's list; null
## for none.
func _weapon(what: String) -> WeaponData:
	if what == "":
		return null
	var path := "res://data/weapons/%s.tres" % what
	if ResourceLoader.exists(path):
		return load(path)
	for d: WeaponData in WeaponCatalog.weapons():
		if d.id == what:
			return d
	push_error("no weapon named %s" % what)
	return null


## The drop (`what` "free" or "chute") as NetPlayer draws it: the body on a holder tipped forward
## 1.2 rad falling free (upright under the canopy), nothing in the hands (on the canopy's lines),
## looking down 0.9 rad falling free (0.35 under the canopy), the legs not walking. Pictures from
## the side, the front, the back, below, and as the player sees himself (TPP_OFFSET back, 2 and 2.6
## times as far). Prints where the feet, knees, hands and elbows are in the body's own frame.
func _drop_views(soldier: Node3D, world: Node3D, cam: Camera3D, what: String, old: bool, label: String) -> void:
	var free := what == "free"
	var holder := Node3D.new()
	world.add_child(holder)
	holder.position = Vector3(0.0, 1.0, 0.0)
	soldier.reparent(holder)
	soldier.position = Vector3(0.0, -1.0, 0.0)
	holder.rotation.x = -1.2 if free else 0.0
	soldier.set_empty_handed(true, not free)
	if "fall" in soldier and not old:
		soldier.fall = 1.0 if free else 0.0
	# (`flare=` 0..1: the parachute's flare, the lines pulled down and the legs ready to land.)
	if "flare" in soldier and not free:
		soldier.flare = flare_at
	# (`steer=` -1..1: a steering pull, the canopy banked as NetPlayer banks it.)
	if "steer" in soldier and not free:
		soldier.steer = steer_at
		# (Swung out on the lines as NetPlayer.body_swing draws it: rolled BODY_SWING 0.22 about
		# the risers at 1.55 m.)
		var turned := Basis(Vector3.BACK, -0.22 * steer_at)
		holder.transform = Transform3D(turned, Vector3(0.0, 1.55, 0.0) - turned * Vector3(0.0, 0.55, 0.0))
	if not free:
		var canopy: Node3D = (load("res://scenes/range/chute_model.gd") as GDScript).build()
		world.add_child(canopy)
		if "steer" in soldier:
			# (NetPlayer.CANOPY_BANK about NetPlayer.CANOPY_PIVOT: NetPlayer needs the autoloads a
			# --script run lacks.)
			var turned := Basis.from_euler(Vector3(0.0, 0.0, -0.22 * steer_at))
			canopy.transform = Transform3D(turned, Vector3(0.0, 1.55, 0.0) - turned * Vector3(0.0, 1.55, 0.0))
	var pitch := -0.9 if free else -0.35
	for i in 40:
		soldier.animate(0.0, 0.0, pitch, 0.0, 0.0)
		await process_frame
	var views := {"side": [Vector3(3.4, 1.2, -0.2), Vector3(0.0, 1.0, -0.2)], "front": [Vector3(0.4, 1.4, -3.6), Vector3(0.0, 1.0, -0.3)],
		"back": [Vector3(-0.3, 1.6, 3.4), Vector3(0.0, 1.0, 0.0)], "below": [Vector3(0.3, -2.6, -0.6), Vector3(0.0, 1.0, -0.3)],
		"game": [Vector3(0.55, 2.4, 3.2) if free else Vector3(0.6, 2.2, 4.6), Vector3(0.0, 1.0, -1.0)]}
	cam.fov = 40
	for v: String in views:
		cam.position = views[v][0]
		cam.look_at(views[v][1])
		if v == "game":
			cam.fov = 70
		for i in 3:
			soldier.animate(0.0, 0.0, pitch, 0.0, 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join("soldier_%s%s.png" % [label, v]))
	# (Read as the skeleton finishes its modifiers: afterwards it tells its bones as the clips left them.)
	var sk: Skeleton3D = soldier.skeleton
	var bones := ["Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 R Foot", "Bip01 L UpperArm", "Bip01 L Forearm", "Bip01 L Hand", "Bip01 R Hand", "Bip01 Head"]
	var posed := {}
	sk.skeleton_updated.connect(func() -> void:
		for b: String in bones:
			posed[b] = soldier.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin))
	for i in 3:
		soldier.animate(0.0, 0.0, pitch, 0.0, 0.0)
		await process_frame
	var line := "DROP %s%s:" % [what, " (old)" if old else ""]
	for b: String in bones:
		line += "  %s %s" % [b.trim_prefix("Bip01 "), (posed.get(b, Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.01)]
	# The knee's bend (the angle between thigh and shin; 0 straight) and the elbow's.
	if posed.size() == bones.size():
		var knee := ((posed["Bip01 L Calf"] as Vector3) - (posed["Bip01 L Thigh"] as Vector3)).angle_to((posed["Bip01 L Foot"] as Vector3) - (posed["Bip01 L Calf"] as Vector3))
		var elbow := ((posed["Bip01 L Forearm"] as Vector3) - (posed["Bip01 L UpperArm"] as Vector3)).angle_to((posed["Bip01 L Hand"] as Vector3) - (posed["Bip01 L Forearm"] as Vector3))
		line += "  | knee bent %d deg, elbow bent %d deg, feet %.2f m apart" % [roundi(rad_to_deg(knee)), roundi(rad_to_deg(elbow)), (posed["Bip01 L Foot"] as Vector3).distance_to(posed["Bip01 R Foot"])]
	print(line)
