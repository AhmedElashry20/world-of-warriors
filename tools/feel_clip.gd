extends Node
## The movement's feel on a fixed course, the same every run, for before/after clips: on the range
## with no bots, the player stands still 1.5 s (breathing), turns right at 2.4 rad/s for 0.5 s and
## stops (the weapon lags and settles, the view rolls), waits 1 s, then walks forward 2 s and
## stops. Run under Godot's movie maker, so time steps are fixed and every frame is kept:
##   godot --path . --resolution 1280x720 --fixed-fps 60 --write-movie <dir>/f.png -- --wow-host --wow-bots=0 --wow-feel-clip=<dir>
## Writes <dir>/feel.csv: per frame the time, the view's yaw, the weapon's turn and lift off its
## rest (radians), the camera's roll and its height over the body. With --wow-feel-hurt the player
## is at 25 health (injured).

const START := 1.5
const TURN := 0.5
const TURN_RATE := -2.4
const WALK_FROM := 3.0
const WALK := 2.0
const END := 5.8

var _t := -1.0
var _rest := Vector3.INF


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("feel-clip", ""))
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.1, 45)
	var hurt := GameState.cli.has("feel-hurt")
	var yaw0 := 0.0
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		var t := maxf(_t, 0.0)
		f.yaw = yaw0 + TURN_RATE * clampf(t - START, 0.0, TURN)
		f.pitch = -0.05
		if t > WALK_FROM and t < WALK_FROM + WALK:
			f.move = Vector2(0.0, -1.0)
		return f
	for i in 30:
		await get_tree().process_frame
	var csv := FileAccess.open(dir.path_join("feel.csv"), FileAccess.WRITE)
	csv.store_line("t,yaw,weapon_turn,weapon_lift,camera_roll,camera_y")
	_t = 0.0
	while _t < END:
		await get_tree().process_frame
		_t += get_process_delta_time()
		if hurt:
			me.hp = 25.0
		var vm: Node3D = me.viewmodel
		if _rest == Vector3.INF:
			_rest = vm.rotation
		csv.store_line("%.4f,%.5f,%.5f,%.5f,%.5f,%.5f" % [_t, me.yaw, vm.rotation.y - _rest.y, vm.rotation.x - _rest.x, me.camera.rotation.z, me.camera.position.y])
	csv.close()
	print("FEEL clip done: %.1f s" % _t)
	get_tree().quit()
