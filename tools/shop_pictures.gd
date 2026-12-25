extends Node
## The store's and the wardrobe's pictures: every look there is, on the real soldier and the real
## gun in a plain studio, saved as one small picture each (assets/shop/<grant>.webp, the ":" a "-"):
##   godot --path . --resolution 640x640 res://tools/shop_pictures.tscn -- [--wow-shop-pics=<dir>] [--wow-shop-only=<part of a name,..>]
## Run it again whenever the soldier, the guns or a look changes; the cards then show them as they are.
##
## Whole outfits: head to knee. Shirt, trousers, boots, helmet, face: close on the part. A weapon's
## paint: the rifle from its side. A parachute: the canopy from the front.

const SIDE := 256
## Camera at, looking at, field of view, the soldier's turn (degrees).
const VIEWS := {
	"set": [Vector3(0.0, 1.30, 3.0), Vector3(0.0, 1.12, 0.0), 29.0, 18.0],
	"body": [Vector3(0.0, 1.25, 3.4), Vector3(0.0, 0.96, 0.0), 32.0, 18.0],
	"top": [Vector3(0.0, 1.45, 1.9), Vector3(0.0, 1.30, 0.0), 26.0, -52.0],
	"pants": [Vector3(0.0, 0.85, 2.3), Vector3(0.0, 0.62, 0.0), 28.0, 32.0],
	"shoes": [Vector3(0.0, 0.55, 1.35), Vector3(0.0, 0.10, 0.02), 24.0, 40.0],
	"head": [Vector3(0.0, 1.80, 1.4), Vector3(0.0, 1.70, 0.0), 17.0, 30.0],
	"face": [Vector3(0.0, 1.62, 1.4), Vector3(0.0, 1.61, 0.0), 14.0, 12.0],
}

var _world: Node3D
var _cam: Camera3D
var _soldier: SoldierModel
var _gun: Node3D
var _chute: Node3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("shop-pics", "res://assets/shop"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var only := String(GameState.cli.get("shop-only", "")).split(",", false)
	_studio()
	# (Standing easy, the rifle low: he eases into it over a second or so.)
	for i in 90:
		_soldier.lobby_idle(-1.0)
		await get_tree().process_frame
	var done := 0
	for grant: String in grants():
		var file := ShopPictures.file_of(grant)
		if not only.is_empty() and not Array(only).any(func(o: String) -> bool: return file.contains(o)):
			continue
		await _pose(grant)
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var s := mini(img.get_width(), img.get_height())
		img = img.get_region(Rect2i((img.get_width() - s) / 2, (img.get_height() - s) / 2, s, s))
		img.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
		img.save_webp(ProjectSettings.globalize_path(dir).path_join(file + ".webp"), true, 0.86)
		done += 1
	print("SHOP PICTURES %d" % done)
	get_tree().quit()


## Everything with a look, once: what the store and the season give, then the rest of the wardrobe.
static func grants() -> Array[String]:
	var out: Array[String] = []
	var cat := Shop.catalog()
	var all: Array = (cat["items"] as Array).map(func(i: Dictionary) -> String: return String(i["grant"]))
	for track: String in Shop.TRACKS:
		for rw: Dictionary in (cat["season"][track] as Dictionary).values():
			if rw.has("grant"):
				all.append(String(rw["grant"]))
	# And the wardrobe's own: every free choice and the uniform as issued.
	for slot: String in Outfits.SLOTS:
		for choice: String in Outfits.choices(slot):
			all.append("%s:%s" % [slot, choice])
	for name: String in Outfits.SETS:
		all.append("set:" + name)
	for g: String in all:
		if not g in out:
			out.append(g)
	return out


func _studio() -> void:
	_world = Node3D.new()
	add_child(_world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("23282e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d2dc")
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	# A key from the left, a cooler rim from behind: plain daylight, so a colour is what it is.
	for l: Array in [[Vector3(-35, -38, 0), Color("fff4e4"), 0.62, true], [Vector3(-20, 150, 0), Color("bcd4ff"), 0.7, false], [Vector3(-12, 55, 0), Color("ffffff"), 0.35, false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 12.0
		_world.add_child(d)
	# A soft round light on the wall behind.
	var back := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(26, 26)
	back.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("6d7680"), Color("20252a")])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.86)
	m.albedo_texture = gt
	back.material_override = m
	back.position = Vector3(0, 1.4, -9.0)
	_world.add_child(back)
	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.current = true
	_soldier = SoldierModel.new()
	_world.add_child(_soldier)


func _pose(grant: String) -> void:
	var kind := ShopScreen.kind_of(grant)
	var slot := grant.get_slice(":", 0)
	var o := ShopScreen.try_on(Outfits.clean({}), grant)
	var on_man := not slot in ["gun", "chute"]
	_soldier.visible = on_man
	if _gun:
		_gun.queue_free()
		_gun = null
	if _chute:
		_chute.queue_free()
		_chute = null
	if on_man:
		_soldier.set("team", -1)
		_soldier.set_outfit(o)
		var v: Array = VIEWS["body" if kind == "body" else slot]
		_soldier.rotation_degrees.y = 180.0 + float(v[3])
		_look(v[0], v[1], v[2])
	elif slot == "gun":
		_gun = _rifle_of(String(o["gun"]))
		_world.add_child(_gun)
	else:
		_chute = ChuteModel.build(String(o["chute"]))
		_world.add_child(_chute)
		_look(Vector3(0.0, 11.5, 9.5), Vector3(0.0, 4.6, 0.0), 40.0)
		_chute.rotation_degrees.y = 180.0
	for i in 4:
		_soldier.lobby_idle(-1.0)
		await RenderingServer.frame_post_draw


## The rifle alone, held level before the camera, its muzzle to the left.
func _rifle_of(paint: String) -> Node3D:
	var src: Node3D = _soldier.get("_rifle")
	var g := src.duplicate() as Node3D
	GunPaint.apply(g, paint)
	var hold := Node3D.new()
	hold.add_child(g)
	g.transform = Transform3D.IDENTITY
	hold.position = Vector3(0.0, 1.3, 0.0)
	hold.rotation_degrees = Vector3(0.0, 78.0, 0.0)
	_look(Vector3(0.05, 1.3, 1.55), Vector3(0.05, 1.27, 0.0), 29.0)
	return hold


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.position = from
	_cam.look_at(at)
