class_name SmokeCloud
extends Node3D
## A smoke grenade's cloud (drawn only; `Range.smokes` is what blocks a bot's sight): soft grey
## puffs that swell from the can to `radius` over `spread` seconds, drift up a little, and thin
## out over the last FADE seconds of `life`, then go.

const PUFFS := 34
## The first LOW_PUFFS keep to the ground (0.35-0.9 m up), nearer the middle, and do not drift: all
## of them rising left the bottom bare after a few seconds, and a bot crouched behind the cloud
## showed under it.
const LOW_PUFFS := 14
const FADE := 4.0
const GREY := Color(0.8, 0.8, 0.78, 0.92)

static var _soft: GradientTexture2D


static func spawn(parent: Node, at: Vector3, radius: float, spread: float, life: float) -> SmokeCloud:
	var c := SmokeCloud.new()
	parent.add_child(c)
	c.global_position = at
	c._build(radius, spread, life)
	return c


func _build(radius: float, spread: float, life: float) -> void:
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.55, Color(1, 1, 1, 0.55))
		_soft.gradient = g
		_soft.width = 64
		_soft.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = _soft
	mat.albedo_color = GREY
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(global_position.round()))
	for i in PUFFS:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A dense wall from the ground to about head height and a little over (as PUBG's).
		var low := i < LOW_PUFFS
		# (The low ones nearer the middle and bigger: spread as wide as the rest, few lay on a
		# line through the middle, and a bot behind still showed faintly.)
		var flat := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius * (0.55 if low else 0.85)
		var to := Vector3(flat.x, rng.randf_range(0.35, 0.9) if low else rng.randf_range(0.6, 2.6), flat.y)
		var size := rng.randf_range(3.2, 4.8) * radius / 3.2 * (1.25 if low else 1.0)
		add_child(mi)
		mi.position = Vector3.UP * 0.2
		mi.scale = Vector3.ONE * size * 0.15
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", to, spread).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * size, spread).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(mi, "position", to + Vector3.UP * (0.0 if low else 0.8), maxf(life - spread, 0.1))
	var fade := create_tween()
	fade.tween_interval(maxf(life - FADE, 0.0))
	fade.tween_property(mat, "albedo_color", Color(GREY, 0.0), FADE)
	fade.tween_callback(queue_free)
