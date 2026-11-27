extends Node
## The muzzle's smoke in the game, after one shot, from the player's eye on Riyadh's main street:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-smoke-shots=<dir>[,name[,weapon[,way[,yaw]]]]
## smoke_<name>_0.png (0.12 s after the shot), _1 (0.45 s) and _2 (1.0 s). `weapon`: 0 the rifle,
## 1 the pistol, 3 the shotgun. `way`: how the smoke is made for this run, to find what draws it
## wrong on a renderer: as_is, unshaded, no_layer (off the weapon's render layer),
## unshaded_no_layer, no_fog, opaque_test (no blending: where its quads are), puffs_only (with
## --wow-puffs: a phone's plain puffs alone). `yaw` (degrees): where the player looks (-133 down the
## street, the tools' usual).
## Prints the sun's place before the eye, the world's light and the smoke's material.

var _dir := ""
var _name := "now"
var _weapon := 1
var _way := "as_is"
var _yaw := -133.0


func _ready() -> void:
	var arg := String(GameState.cli.get("smoke-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1 and arg[1] != "":
		_name = arg[1]
	if arg.size() > 2 and arg[2] != "":
		_weapon = int(arg[2])
	if arg.size() > 3 and arg[3] != "":
		_way = arg[3]
	if arg.size() > 4 and arg[4] != "":
		_yaw = float(arg[4])
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	# [held buttons, pulsed buttons, frames the pulse has left].
	var press := [NetInput.SECONDARY if _weapon == 1 else 0, 0, 0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = deg_to_rad(_yaw)
		f.buttons = int(press[0])
		if press[2] > 0:
			f.buttons |= int(press[1])
			press[2] -= 1
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	if _weapon != 1:
		me.loadout.choose_primary(_weapon)
	me.loadout.refill()
	await get_tree().create_timer(1.6).timeout
	var vm: Viewmodel = me.viewmodel
	var smoke: CPUParticles3D = vm._smoke
	var mat := (smoke.mesh as QuadMesh).material as StandardMaterial3D
	match _way:
		"unshaded":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"no_layer":
			smoke.layers = 1
		"unshaded_no_layer":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smoke.layers = 1
		"no_fog":
			mat.disable_fog = true
		"opaque_test":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		"puffs_only":
			# As a phone draws it: the plain puffs (run with --wow-puffs), the particles not drawn.
			smoke.visible = false
	var cam := me.camera
	var env := cam.get_world_3d().environment
	if cam.environment:
		env = cam.environment
	for l: Node in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
		var d := l as DirectionalLight3D
		# A directional light shines along its -Z: the way to it is +Z.
		print("SMOKE light %s: energy %.2f, towards it from the eye %.2f ahead, %.2f up (1 straight ahead / overhead), visible %s, mask %d" % [
			d.name, d.light_energy, d.global_basis.z.dot(-cam.global_basis.z), d.global_basis.z.y, d.visible, d.light_cull_mask])
	if env:
		print("SMOKE world: ambient source %d, energy %.2f, colour %s, sky contribution %.2f, fog %s (density %.4f), tonemap %d, glow %s, background %d" % [
			env.ambient_light_source, env.ambient_light_energy, env.ambient_light_color, env.ambient_light_sky_contribution,
			env.fog_enabled, env.fog_density, env.tonemap_mode, env.glow_enabled, env.background_mode])
	print("SMOKE made %s: shading %d, transparency %d, billboard %d, vertex colour %s, fog off %s, layers %d, amount %d" % [
		_way, mat.shading_mode, mat.transparency, mat.billboard_mode, mat.vertex_color_use_as_albedo, mat.disable_fog, smoke.layers, smoke.amount])
	press[1] = NetInput.FIRE
	press[2] = 2
	var at := 0.0
	var moments := [0.12, 0.45, 1.0]
	for m in moments.size():
		await get_tree().create_timer(float(moments[m]) - at).timeout
		at = moments[m]
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("smoke_%s_%d.png" % [_name, m]))
		# The picture's colour just ahead of the muzzle, where the smoke hangs.
		var spot := cam.unproject_position(vm._root.global_transform * (vm._muzzle + Vector3(0.0, 0.02, -0.08)))
		var scale := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var px := (spot * scale).clamp(Vector2.ZERO, Vector2(img.get_size()) - Vector2.ONE)
		var c := img.get_pixelv(Vector2i(px))
		print("SMOKE %s %d (%.2f s): at the muzzle (%.0f, %.0f) colour (%.2f, %.2f, %.2f)" % [_name, m, moments[m], px.x, px.y, c.r, c.g, c.b])
	print("SMOKE DONE")
	get_tree().quit()
