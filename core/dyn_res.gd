class_name DynRes
extends Node
## The 3D resolution lowered a step while a phone (the real one: not --wow-phone-look) on automatic graphics runs slower than SLOW_MS a
## frame (about 28 fps), and raised a step back after a few windows under FAST_MS, never below
## LOWEST of what the tier asks nor above it (Quality.dyn_scale over the tier's own scale). A busy
## street or a fight costs the graphics chip most in pixels: a lower resolution there keeps the
## frame even where the tier alone dropped to 15 (the owner's phone, v28, Riyadh). The menus and the
## HUD are not 3D and stay sharp. Not while the performance scan measures (PerfScan.busy).
## Not when the scripts and physics alone already take SLOW_MS a frame: there the processor is the
## cost (v28 in Riyadh: physics 52 ms, bots 17 of a 66 ms frame), and fewer pixels would only blur
## the picture for no frame back.

const WINDOW := 2.0
const SLOW_MS := 36.0
const FAST_MS := 26.0
const STEP := 0.05
const LOWEST := 0.7
## Windows in a row under FAST_MS before a step back up (so it does not see-saw at the edge).
const CALM := 3

var _t := 0.0
var _frames := 0
var _calm := 0
var _cpu := 0.0


## The next scale for a window whose mean frame took `mean_ms`, from `scale` (`calm`: fast windows
## in a row before this one). Returns [scale, calm].
## `cpu_ms`: the window's mean of the scripts' and physics' time a frame.
static func step(scale: float, mean_ms: float, calm: int, cpu_ms := 0.0) -> Array:
	if mean_ms > SLOW_MS:
		if cpu_ms >= SLOW_MS:
			# (The processor is the cost: a resolution lowered earlier, in a fight that cost pixels,
			# buys nothing now, so it comes back a step a window.)
			return [minf(1.0, snappedf(scale + STEP, 0.01)), 0]
		return [maxf(LOWEST, snappedf(scale - STEP, 0.01)), 0]
	if mean_ms < FAST_MS:
		calm += 1
		if calm >= CALM and scale < 1.0:
			return [minf(1.0, snappedf(scale + STEP, 0.01)), 0]
		return [scale, calm]
	return [scale, 0]


func _process(dt: float) -> void:
	# (The Settings autoload looked up, not named: a test that names this class compiles it before
	# the autoloads exist.)
	var st: Node = get_node_or_null("/root/Settings")
	if not OS.has_feature("mobile") or st == null or not bool(st.get("auto_graphics")) or PerfScan.busy:
		_t = 0.0
		_frames = 0
		_cpu = 0.0
		return
	_t += dt
	_frames += 1
	# (The physics steps this frame ran: one step's time times the steps a frame of dt holds.)
	var steps := maxf(1.0, float(Engine.physics_ticks_per_second) * dt)
	_cpu += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * steps) * 1000.0
	if _t < WINDOW:
		return
	var mean := _t * 1000.0 / maxf(float(_frames), 1.0)
	var cpu := _cpu / maxf(float(_frames), 1.0)
	_t = 0.0
	_frames = 0
	_cpu = 0.0
	var next := step(Quality.dyn_scale, mean, _calm, cpu)
	_calm = int(next[1])
	if not is_equal_approx(float(next[0]), Quality.dyn_scale):
		Quality.dyn_scale = float(next[0])
		Quality.rescale(get_viewport())
