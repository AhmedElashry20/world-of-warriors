class_name NetPlayer
extends CharacterBody3D
## A player body in the online range. On the server it is simulated from the owner's input
## frames. On the owning client it runs the same simulation ahead of the server (prediction) and
## is corrected by snapshots. Other clients only interpolate it between snapshots.

const HEIGHT := 1.8
const RADIUS := 0.35
const EYE_STAND := 1.62
const EYE_CROUCH := 1.1
## Players block the world but not each other for now; layer 2 is kept for hit checks later.
const LAYER_PLAYERS := 2

var peer_id: int = 0
var cfg: BalanceConfig
## True on the client that controls this body (it owns the camera).
var is_local := false
var yaw: float = 0.0
var pitch: float = 0.0
var crouching := false
## Floor state from the last simulated step, kept separately so a snapshot can restore it.
var grounded := true
var camera: Camera3D

var _visual: Node3D
var _head: Node3D
var _smooth := Vector3.ZERO
var _eye := EYE_STAND
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func setup(id: int, config: BalanceConfig, local: bool) -> void:
	peer_id = id
	cfg = config
	is_local = local
	name = "P%d" % id


func _ready() -> void:
	collision_layer = 1 << (LAYER_PLAYERS - 1)
	collision_mask = 1
	floor_snap_length = 0.3
	var shape := CapsuleShape3D.new()
	shape.height = HEIGHT
	shape.radius = RADIUS
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = HEIGHT * 0.5
	add_child(col)
	_build_visual()
	if is_local:
		camera = Camera3D.new()
		camera.fov = Settings.fov
		camera.near = 0.05
		camera.current = true
		add_child(camera)
		_visual.visible = false


## One fixed tick of movement from one input frame. Used by the server and by client prediction.
func simulate(input: NetInput, dt: float) -> void:
	yaw = input.yaw
	pitch = input.pitch
	crouching = input.has(NetInput.CROUCH)
	velocity = FpsMovement.step_velocity(velocity, input, grounded, dt, cfg, _gravity)
	move_and_slide()
	grounded = is_on_floor()


func snapshot() -> Array:
	var p := global_position
	return [peer_id, p.x, p.y, p.z, velocity.x, velocity.y, velocity.z, yaw, pitch, 1 if grounded else 0, 1 if crouching else 0]


## Moves the body to an authoritative state from a snapshot.
func set_state(s: Array) -> void:
	global_position = Vector3(s[1], s[2], s[3])
	velocity = Vector3(s[4], s[5], s[6])
	yaw = s[7]
	pitch = s[8]
	grounded = s[9] == 1
	crouching = s[10] == 1


## After a prediction correction the visible model keeps its old place and eases into the new
## one, so small corrections do not show as a jump. Large ones (teleports) snap.
func settle_from(before: Vector3) -> void:
	var err := before - global_position
	_smooth = (_smooth + err) if err.length() < 2.0 else Vector3.ZERO


func _process(dt: float) -> void:
	_smooth = _smooth.lerp(Vector3.ZERO, 1.0 - exp(-15.0 * dt))
	_eye = move_toward(_eye, EYE_CROUCH if crouching else EYE_STAND, dt * 4.0)
	_visual.position = _smooth
	_visual.rotation.y = yaw
	_visual.scale.y = _eye / EYE_STAND
	_head.rotation.x = pitch * 0.6
	if camera:
		camera.position = _smooth + Vector3(0.0, _eye, 0.0)
		camera.rotation = Vector3(pitch, yaw, 0.0)


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_hsv(fmod(float(peer_id) * 0.137, 1.0), 0.45, 0.75)
	mat.roughness = 0.8
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.height = 1.45
	cap.radius = RADIUS
	body.mesh = cap
	body.position.y = 0.75
	body.material_override = mat
	_visual.add_child(body)
	_head = Node3D.new()
	_head.position.y = 1.6
	_visual.add_child(_head)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.13
	sphere.height = 0.26
	head.mesh = sphere
	head.material_override = mat
	_head.add_child(head)
	# A dark visor shows which way the player is looking.
	var visor := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 0.06, 0.06)
	visor.mesh = box
	visor.position = Vector3(0.0, 0.02, -0.11)
	var vm := StandardMaterial3D.new()
	vm.albedo_color = Color("1a1a1a")
	visor.material_override = vm
	_head.add_child(visor)
