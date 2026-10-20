class_name Viewmodel
extends Node3D
## First-person rifle and hands, attached to the local camera. Presentation only: it reads the
## predicted weapon state and never changes it. Motion layers: hip/ADS/sprint poses, mouse sway,
## walk bob, a recoil spring per shot, and a reload animation driven by the reload timer.
## Placeholder geometry built in code until licensed models arrive (docs/ASSETS.md).

const HIP := Vector3(0.12, -0.15, -0.4)
## Sight centred on the camera axis: the red dot sits exactly under the crosshair.
const DOT := Vector3(0.0, 0.096, -0.09)
const ADS := Vector3(0.0, -0.096, -0.24)
const SPRINT_POS := Vector3(0.16, -0.21, -0.36)
const SPRINT_ROT := Vector3(-0.35, 0.75, 0.35)
const MUZZLE := Vector3(0.0, 0.012, -0.62)
## No dynamic muzzle light: on this GPU an OmniLight3D stalled the Compatibility renderer for
## about 145 ms on the first shot, even when warmed up or left on dimly (docs/DECISIONS.md).
## Springs are integrated in small steps so a long frame cannot make them blow up.
const SPRING_STEP := 1.0 / 120.0

var _root: Node3D
var _mag: Node3D
var _flash: MeshInstance3D
var _flash_t := 0.0
var _kick := Vector3.ZERO
var _kick_vel := Vector3.ZERO
var _sway := Vector2.ZERO
var _look_delta := Vector2.ZERO
var _bob_phase := 0.0
var _sprint := 0.0
var _reload_total := 0.0


func _ready() -> void:
	_root = Node3D.new()
	add_child(_root)
	_build()
	position = HIP


func muzzle_global() -> Vector3:
	return _root.global_transform * MUZZLE


## Mouse movement this frame (radians), for sway.
func add_look(delta: Vector2) -> void:
	_look_delta += delta


## One of our shots: recoil spring kick plus the muzzle flash.
func fire(data: WeaponData, ads: float) -> void:
	var k := lerpf(1.0, 0.45, ads)
	_kick_vel += Vector3(randf_range(-0.6, 0.6), deg_to_rad(data.kick_rot) * 60.0, data.kick_back * 60.0) * k
	_flash_t = 0.05
	_flash.rotation.z = randf() * TAU
	# Smaller through the sight, so the flash does not hide the target.
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25) * lerpf(1.0, 0.45, ads)


func update_pose(player: NetPlayer, dt: float) -> void:
	var w := player.weapon
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var ads := ease(w.ads, -1.8)
	_sprint = move_toward(_sprint, 1.0 if player.sprinting and speed > 1.0 else 0.0, dt * 6.0)

	# Sway lags behind the view and settles.
	_sway = _sway.lerp(-_look_delta * lerpf(1.0, 0.2, ads) * 1.6, 1.0 - exp(-10.0 * dt))
	_sway = _sway.limit_length(0.12)
	_look_delta = Vector2.ZERO
	if player.grounded:
		_bob_phase += dt * speed * 1.9
	var bob_amt := clampf(speed / 4.6, 0.0, 1.6) * lerpf(1.0, 0.12, ads) * (1.0 if player.grounded else 0.3)
	var bob := Vector3(sin(_bob_phase) * 0.012, -absf(cos(_bob_phase)) * 0.01, 0.0) * bob_amt

	# Recoil spring: kicks back and up, returns in about 0.12 s.
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, SPRING_STEP)
		_kick_vel += (-_kick * 600.0 - _kick_vel * 38.0) * h
		_kick += _kick_vel * h
		left -= h

	var reload := 0.0
	if w.is_reloading():
		_reload_total = maxf(_reload_total, w.reload_left)
		reload = 1.0 - w.reload_left / maxf(_reload_total, 0.01)
	else:
		_reload_total = 0.0
	var dip := sin(clampf(reload, 0.0, 1.0) * PI)

	var pose := HIP.lerp(ADS, ads).lerp(SPRINT_POS, _sprint)
	position = pose + bob + Vector3(_sway.x * 0.15, _sway.y * 0.15, _kick.z) + Vector3(0.0, -0.06, 0.03) * dip
	rotation = Vector3(_kick.y + _sway.y + SPRINT_ROT.x * _sprint - 0.35 * dip,
		_sway.x + SPRINT_ROT.y * _sprint * 0.3 + _kick.x * 0.05,
		SPRINT_ROT.z * _sprint + 0.6 * dip + _kick.x * 0.03)
	# Magazine drops out in the first half of the reload and seats in the second.
	var mag_out := clampf(1.0 - absf(reload - 0.5) * 3.0, 0.0, 1.0) if reload > 0.0 else 0.0
	_mag.position = Vector3(0.0, -0.075 - mag_out * 0.18, -0.12)

	_flash_t -= dt
	_flash.visible = _flash_t > 0.0


func _build() -> void:
	var metal := _mat(Color("2a2b2d"), 0.55, 0.4)
	var polymer := _mat(Color("1d1e1f"), 0.0, 0.72)
	var glove := _mat(Color("23211e"), 0.0, 0.9)
	# Receiver and rail, barrel with muzzle brake, handguard, stock, grip.
	_part(Vector3(0.05, 0.07, 0.28), Vector3(0, 0, -0.04), metal)
	_part(Vector3(0.024, 0.012, 0.26), Vector3(0, 0.041, -0.06), metal)
	_cyl(0.011, 0.36, Vector3(0, 0.012, -0.37), metal)
	_cyl(0.017, 0.05, Vector3(0, 0.012, -0.585), metal)
	_part(Vector3(0.056, 0.06, 0.26), Vector3(0, 0.008, -0.31), polymer)
	_part(Vector3(0.04, 0.06, 0.16), Vector3(0, -0.01, 0.2), polymer)
	var grip := _part(Vector3(0.03, 0.09, 0.042), Vector3(0, -0.075, 0.06), polymer)
	grip.rotation.x = deg_to_rad(-18)
	_mag = Node3D.new()
	_root.add_child(_mag)
	var mag := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.026, 0.14, 0.06)
	mag.mesh = mb
	mag.material_override = metal
	mag.rotation.x = deg_to_rad(12)
	mag.position.y = -0.05
	_mag.add_child(mag)
	# Red-dot sight: an open frame on a base, so the view through it stays clear.
	_part(Vector3(0.034, 0.018, 0.05), Vector3(0, 0.056, -0.07), metal)
	for x in [-0.0195, 0.0195]:
		_part(Vector3(0.005, 0.062, 0.045), Vector3(x, 0.096, -0.07), polymer)
	_part(Vector3(0.044, 0.006, 0.045), Vector3(0, 0.13, -0.07), polymer)
	var dot := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 0.0011
	dm.height = 0.0022
	dot.mesh = dm
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.albedo_color = Color(1.0, 0.12, 0.08)
	dot.material_override = dmat
	dot.position = DOT
	_root.add_child(dot)
	# Gloved hands on the grip and handguard. Arms wait for a rigged model (docs/ASSETS.md).
	var right := _part(Vector3(0.045, 0.05, 0.09), Vector3(0.0, -0.085, 0.07), glove)
	right.rotation.x = deg_to_rad(-18)
	_part(Vector3(0.055, 0.035, 0.09), Vector3(-0.01, -0.03, -0.32), glove)

	_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	_flash.mesh = q
	_flash.material_override = RangeFx.flash_material()
	_flash.position = MUZZLE + Vector3(0, 0, -0.06)
	_flash.visible = false
	_root.add_child(_flash)
	# The rifle would shadow the view; it casts none. (It can still clip into walls up close.)
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Draws the flash once at spawn so its shader compiles then, not on the first shot.
func warm_up() -> void:
	_flash_t = 0.1
	_flash.scale = Vector3.ONE * 0.01


func _part(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	_root.add_child(mi)
	return mi


func _cyl(radius: float, length: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 12
	mi.mesh = c
	mi.rotation.x = PI * 0.5
	mi.position = pos
	mi.material_override = mat
	_root.add_child(mi)
	return mi


func _mat(c: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = rough
	return m
