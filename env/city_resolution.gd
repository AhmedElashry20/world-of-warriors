extends Node
## Per-session 3D budget. Never changes UI, simulation, or saved preferences.
var ceiling := 1.0
var scale_now := 1.0
var fps := 30
var elapsed := 0.0
var frames := 0
var slow := 0
var stable := 0
var warmup := 3.0
var previous := 0

static func install(host: Node, mobile_low: bool) -> void:
	var args := OS.get_cmdline_user_args()
	var existing := host.get_node_or_null("CityResolution")
	var enabled := (mobile_low or "--wow-adaptive" in args or "--wow-adaptive60" in args) and not "--wow-fixed" in args
	if not enabled or DisplayServer.get_name() == "headless":
		if existing:
			existing.set_process(false)
			existing.ceiling = host.get_viewport().scaling_3d_scale
		return
	if not existing:
		existing = new()
		existing.name = "CityResolution"
		host.add_child(existing)
	var cap := Engine.max_fps
	var target := 60 if "--wow-adaptive60" in args else 30
	existing.configure(host.get_viewport().scaling_3d_scale, mini(cap, target) if cap > 0 else target)
	existing.set_process(true)

func configure(limit: float, target: int) -> void:
	ceiling = clampf(limit, 0.35, 1.0)
	scale_now = ceiling
	fps = maxi(target, 1)
	previous = 0
	_reset(3.0)

func _reset(delay: float) -> void:
	elapsed = 0.0
	frames = 0
	slow = 0
	stable = 0
	warmup = delay

func sample(seconds: float) -> float:
	if seconds <= 0.0 or seconds > 0.25:
		_reset(1.0)
		return scale_now
	if warmup > 0.0:
		warmup -= seconds
		return scale_now
	elapsed += seconds
	frames += 1
	if elapsed < 1.0:
		return scale_now
	var rate := frames / elapsed
	elapsed = 0.0
	frames = 0
	slow = slow + 1 if rate < fps * 0.90 else 0
	stable = stable + 1 if rate >= fps * 0.985 else 0
	if slow >= 2:
		scale_now = maxf(maxf(0.35, ceiling * 0.80), scale_now - ceiling * 0.05)
		_reset(1.0)
	elif stable >= 8 and scale_now < ceiling:
		scale_now = minf(ceiling, scale_now + ceiling * 0.05)
		_reset(2.0)
	return scale_now

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var last := previous
	previous = now
	if last == 0:
		return
	var vp := get_viewport()
	if not is_equal_approx(vp.scaling_3d_scale, scale_now):
		configure(vp.scaling_3d_scale, fps)
		return
	var next := sample((now - last) / 1000000.0)
	if not is_equal_approx(next, vp.scaling_3d_scale):
		vp.scaling_3d_scale = next
		scale_now = vp.scaling_3d_scale

func _exit_tree() -> void:
	var vp := get_viewport()
	if is_processing() and vp and is_equal_approx(vp.scaling_3d_scale, scale_now):
		vp.scaling_3d_scale = ceiling
