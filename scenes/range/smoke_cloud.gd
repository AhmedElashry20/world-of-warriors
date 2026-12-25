class_name SmokeCloud
extends Node3D
## A smoke grenade's cloud (drawn only; `Range.smokes` is what blocks a bot's sight): soft grey
## puffs that swell from the can to `radius` over `spread` seconds, drift up a little, and thin
## out over the last FADE seconds of `life`, then go.

## Its puffs: LOW_PUFFS on the ground (one on the can, the others round it) and the rest above
## them, round the middle and one over it. Each is about 4 m across for a cloud of 3.2 m.
## (34 of them until 2026-11-27, each drawn 1 m across whatever its size: their material turned
## them to the eye and dropped their node's size, docs/DECISIONS.md. A scatter of discs one saw
## through: "the bottom bare", "a bot behind showed faintly" were that, and more puffs did not
## mend it. With their size kept, 13 are a wall; 34 of that size would fill the screen fifteen
## times over for a player standing in it.)
const PUFFS := 13
## The low ones keep to the ground (0.5-0.6 m up) and do not drift: all of them rising left the
## bottom bare after a few seconds, and a bot crouched behind the cloud showed under it.
const LOW_PUFFS := 6
## Where the rings of puffs stand, in parts of the cloud's radius (the low ring and the high one),
## and how wide a puff is for a cloud of 3.2 m (the one on the can, the low ring's, the high
## ring's, the one on top). Chosen by reckoning what still shows along every level line through
## the cloud (thin_through), at the worst of all directions and heights: 1 % within 0.7 of the
## radius, 3 % at 0.85 of it, a third at the radius itself (an eighth at the mean), where a bot's
## sight stops being blocked (Range.SMOKE_RADIUS). A sheet hides only what is behind it: a man in
## the cloud's near side, ahead of its last sheets, is seen from that side.
const LOW_RING := 0.78
const HIGH_RING := 0.65
const PUFF_SIZES: Array[float] = [4.2, 4.0, 3.7, 3.8]
const FADE := 4.0
const GREY := Color(1.02, 1.02, 1.0, 1.0)
## A puff is painted lighter at its top than at its foot (they take no light: it is painted on),
## so the cloud has a lit top and a shaded underside and its puffs read as rounds, not one flat
## shape. The foot's tone, of the top's.
const FOOT_TONE := 0.86
## A puff thins as the eye comes up to it: clear within NEAR_CLEAR metres, whole from NEAR_THICK.
## A puff is a sheet turned to the eye, and is gone at once when the eye passes it: the last one
## on the way out of the cloud cleared the whole view in one step. Now it thins over its last
## steps. Kept short: over a longer way (1.8 m was tried) a man standing inside the cloud's last
## puffs saw out through them plainly while those outside could not see him.
const NEAR_CLEAR := 0.05
const NEAR_THICK := 0.6

## How far a sheet of 1 m reaches from its middle, turned any way (its corner: half its diagonal).
const SHEET_REACH := 0.71

## Four billows on round soft sheets (tools/textures/make_burst_sheets.py, our own work).
const SHEET := preload("res://assets/textures/fx/smoke_screen.png")
## The four puffs' meshes, one for each of them.
static var _quads: Array[ArrayMesh] = []


static func spawn(parent: Node, at: Vector3, radius: float, spread: float, life: float, darkness := 0.0) -> SmokeCloud:
	var c := SmokeCloud.new()
	parent.add_child(c)
	c.global_position = at
	c._build(radius, spread, life, darkness)
	return c


## The smoke's colour in a scene of `darkness` (0 day .. 1 full night): by night it has only the
## night's light (RangeFx.NIGHT_LIGHT). It takes no light, and stood pale white in the dark.
static func tone(darkness: float) -> Color:
	return RangeFx.lit(GREY, darkness)


## A puff's sheet: a square of 1 m (sized by its node), its top edge white and its foot FOOT_TONE,
## showing billow `kind` of the four drawn ones.
static func puff_mesh(kind := 0) -> ArrayMesh:
	while _quads.size() < 4:
		var k := _quads.size()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(-0.5, 0.5, 0), Vector3(0.5, 0.5, 0)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		var cell := Vector2(0.5 * (k % 2), 0.5 * floorf(k * 0.5))
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([cell + Vector2(0, 0.5), cell + Vector2(0.5, 0.5), cell, cell + Vector2(0.5, 0)])
		var foot := Color(FOOT_TONE, FOOT_TONE, FOOT_TONE)
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([foot, foot, Color.WHITE, Color.WHITE])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3])
		var quad := ArrayMesh.new()
		quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# A box that holds the sheet turned any way. The engine leaves out of the picture what
		# its box says is out of view, and a sheet's own box is flat and faces north whichever
		# way the sheet is turned to the eye: looking along it, a puff still over half the
		# screen was dropped at once (the view cleared by 0.58 in one step of 5 cm).
		quad.custom_aabb = AABB(Vector3.ONE * -SHEET_REACH, Vector3.ONE * SHEET_REACH * 2.0)
		_quads.append(quad)
	return _quads[kind % 4]


## The puffs' material: a drawn billow's light and shade on a sheet as thick as puff_thick says
## (thick through its middle, thinning over its outer half: when it thinned from the middle out, a man
## behind three puffs still showed as a shade), turned to the eye, and keeping its node's size (a puff is a sheet of
## 1 m sized by its node as it swells); of the colour for `darkness`, thinning near the eye.
static func puff_material(darkness := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = SHEET
	mat.albedo_color = tone(darkness)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = NEAR_CLEAR
	mat.distance_fade_max_distance = NEAR_THICK
	return mat


## Where puff `i` of a cloud of `radius` stands when the cloud has spread (x, y, z from the can,
## before the cloud's own turn and a little scatter) and how wide it is (w, metres). The low ones:
## one on the can and the others round it at LOW_RING of the radius; the high ones round the
## middle at HIGH_RING of it, and the last over the middle.
static func puff_spot(i: int, radius: float) -> Vector4:
	var k := radius / 3.2
	if i == 0:
		return Vector4(0.0, 0.6, 0.0, PUFF_SIZES[0] * k)
	if i < LOW_PUFFS:
		var a := TAU * (i - 1) / (LOW_PUFFS - 1)
		return Vector4(cos(a) * LOW_RING * radius, 0.5 + 0.1 * (i % 2), sin(a) * LOW_RING * radius, PUFF_SIZES[1] * k)
	var high := PUFFS - LOW_PUFFS
	var j := i - LOW_PUFFS
	if j == high - 1:
		return Vector4(0.0, 2.7, 0.0, PUFF_SIZES[3] * k)
	var b := TAU * (j + 0.5) / (high - 1)
	return Vector4(cos(b) * HIGH_RING * radius, 1.7 + 0.35 * (j % 3), sin(b) * HIGH_RING * radius, PUFF_SIZES[2] * k)


## Where the puffs of a cloud let out at `at` come to stand (x, y, z from the can) and how wide
## each is (w): puff_spot's, turned about and scattered a little by the place, so that a cloud is
## the same for everyone who sees it and no two clouds are alike.
static func puff_places(at: Vector3, radius: float) -> Array[Vector4]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(at.round()))
	var turn := rng.randf() * TAU
	var places: Array[Vector4] = []
	for i in PUFFS:
		var spot := puff_spot(i, radius)
		var to := Vector3(spot.x, spot.y, spot.z).rotated(Vector3.UP, turn) + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.2, 0.2)) * radius / 3.2
		places.append(Vector4(to.x, to.y, to.z, spot.w * rng.randf_range(0.94, 1.06)))
	return places


## How thick a puff is (0 clear .. 1) at `r` of the way from its middle (0) to its edge (1): the
## texture's own fade (puff_material), by its full colour's.
static func puff_thick(r: float) -> float:
	if r >= 1.0:
		return 0.0
	if r <= 0.45:
		return lerpf(1.0, 0.94, r / 0.45) * GREY.a
	if r <= 0.72:
		return lerpf(0.94, 0.5, (r - 0.45) / 0.27) * GREY.a
	return lerpf(0.5, 0.0, (r - 0.72) / 0.28) * GREY.a


## How much of a thing behind a spread cloud of `radius` still shows (1 plain .. 0 hidden) along
## a level line of sight at `height` that passes `aside` metres from the cloud's middle, looking
## along `angle` (radians): each puff it crosses lets through what its thickness there leaves.
static func thin_through(radius: float, angle: float, aside: float, height: float) -> float:
	var across := Vector2(-sin(angle), cos(angle))
	var shows := 1.0
	for i in PUFFS:
		var spot := puff_spot(i, radius)
		var off := Vector2(spot.x, spot.z).dot(across) - aside
		shows *= 1.0 - puff_thick(Vector2(off, spot.y - height).length() / (spot.w * 0.5))
	return shows


func _build(radius: float, spread: float, life: float, darkness: float) -> void:
	var mat := puff_material(darkness)
	var places := puff_places(global_position, radius)
	for i in PUFFS:
		var mi := MeshInstance3D.new()
		mi.mesh = puff_mesh(i)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# A dense wall from the ground to about head height and a little over (as PUBG's).
		var to := Vector3(places[i].x, places[i].y, places[i].z)
		var size := places[i].w
		var low := i < LOW_PUFFS
		add_child(mi)
		mi.position = Vector3.UP * 0.2
		mi.scale = Vector3.ONE * size * 0.15
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", to, spread).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * size, spread).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(mi, "position", to + Vector3.UP * (0.0 if low else 0.6), maxf(life - spread, 0.1))
	var fade := create_tween()
	fade.tween_interval(maxf(life - FADE, 0.0))
	fade.tween_property(mat, "albedo_color", Color(mat.albedo_color, 0.0), FADE)
	fade.tween_callback(queue_free)
