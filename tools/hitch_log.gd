extends Node
## Logs long frames in a hosted match, to find hitches:
##   godot --path . --disable-vsync -- --wow-host --wow-map=cairo --wow-hitch=40
## prints every frame over 40 ms for the given number of seconds (default 40) with the node and
## draw-call counts, then quits.

var _t := 0.0
var _for := 40.0
var _r: Node = null


func _ready() -> void:
	var s := String(GameState.cli.get("hitch", "1"))
	_for = float(s) if s.is_valid_float() and float(s) > 1.0 else 40.0


func _process(dt: float) -> void:
	if _r == null:
		var cur := get_tree().current_scene
		if cur and cur.has_method("ping_ms") and cur.is_node_ready():
			_r = cur
			print("HITCH start")
		return
	_t += dt
	if dt > 0.04:
		print("HITCH t=%.2f %.0f ms  nodes %d  draw calls %d" % [_t, dt * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	if _t > _for:
		print("HITCH done")
		get_tree().quit()
