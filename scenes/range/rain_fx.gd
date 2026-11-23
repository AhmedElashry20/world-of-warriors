class_name RainFx
extends Node3D
## Rain falling round the view under the rain time presets (the owner, Nov 23, after GTA 6: its wet
## streets in the rain): streaks of drops in a box round the camera (rain.gdshader), slanted by the
## wind, and the rain's sound on the Ambience bus (muffled indoors as the rest is). Under a covered
## street fewer drops, inside none (Ambience's class of the listener's spot). Presentation only,
## client only; the ground's and the walls' wetness is the shaders' global `wet`
## (TimeOfDay.apply_weather).

const BOX := Vector3(36.0, 22.0, 36.0)
## Drops by the graphics tier (Low .. Highest).
const DROPS := [700, 1300, 2000, 2600]
## How fast the drops fall (m/s: rain's terminal speed is about 9), and how much the wind slants them.
const SPEED := 9.5
const WIND_SLANT := 0.45
const STREAK := Vector2(0.012, 0.6)
const SOUND := "res://assets/audio/ambience/rain.wav"
const SOUND_DB := -3.0
## How much of the rain a spot keeps out (Ambience.place).
const COVER := {"open": 0.0, "covered": 0.65, "inside": 1.0}

## How hard it rains (0..1: TimeOfDay.rain_of) and whether it is night (dimmer drops).
var amount := 1.0
var night := false
## The range's Ambience (its `place`), or null: open air.
var ambience: Node
## The drops drawn (the tier's share of DROPS).
var drops := 0
## The share of the rain shown now (eased towards 1 - the spot's cover).
var shown := 1.0
var _mat: ShaderMaterial
var _sound: AudioStreamPlayer


func _ready() -> void:
	# (The autoloads from the tree's root: the tests build it before it is in the tree.)
	var tree := Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree else null
	var state: Node = tree.root.get_node_or_null("GameState") if tree else null
	drops = DROPS[clampi(int(settings.graphics) if settings else 1, 0, DROPS.size() - 1)]
	var quad := QuadMesh.new()
	quad.size = STREAK
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scenes/range/rain.gdshader")
	_mat.set_shader_parameter("box", BOX)
	_mat.set_shader_parameter("speed", SPEED)
	_mat.set_shader_parameter("tint", Color(0.55, 0.6, 0.68) if night else Color(0.8, 0.83, 0.88))
	_mat.set_shader_parameter("alpha", 0.16 if night else 0.24)
	quad.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = drops
	# (Their places in the box: the shader wraps them round the eye.)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in drops:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf() * BOX.x, rng.randf() * BOX.y, rng.randf() * BOX.z)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Drops"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (Drawn round the eye wherever it is, not where their places are: never left out.)
	mi.custom_aabb = AABB(Vector3(-20000.0, -2000.0, -20000.0), Vector3(40000.0, 4000.0, 40000.0))
	add_child(mi)
	_sound = AudioStreamPlayer.new()
	_sound.name = "Sound"
	_sound.stream = load(SOUND)
	_sound.bus = AudioSetup.AMBIENCE if AudioServer.get_bus_index(AudioSetup.AMBIENCE) >= 0 else &"Master"
	add_child(_sound)
	if is_inside_tree() and amount > 0.0:
		_sound.play(randf() * 18.0)
	set_wind(state.wind_vector() if state and state.is_node_ready() else Vector2.ZERO)


## The wind (m/s along the ground, x and z) the drops slant with.
func set_wind(w: Vector2) -> void:
	if _mat:
		_mat.set_shader_parameter("wind", w * WIND_SLANT)


func _process(dt: float) -> void:
	var place := String(ambience.get("place")) if ambience else "open"
	var cover := float(COVER.get(place, 0.0))
	shown = move_toward(shown, 1.0 - cover, dt * 2.0)
	_mat.set_shader_parameter("amount", amount * shown)
	_sound.volume_db = SOUND_DB + linear_to_db(maxf(amount * lerpf(1.0, 0.55, cover), 0.001))
