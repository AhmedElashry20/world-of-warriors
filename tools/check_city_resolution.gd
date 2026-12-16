extends SceneTree

const Budget = preload("res://env/city_resolution.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1

func _initialize() -> void:
	var b := Budget.new()
	for target in [30, 60]:
		for cap in [0.35, 0.4, 0.75, 1.0]:
			b.configure(cap, target)
			for i in range(10 * target):
				b.sample(1.0 / target)
			check(is_equal_approx(b.scale_now, cap), "steady")
			b.sample(3.0)
			check(is_equal_approx(b.scale_now, cap), "pause")
			for i in range(target * 12):
				b.sample(2.0 / target)
			check(is_equal_approx(b.scale_now, maxf(0.35,cap * 0.8)), "floor")
			for i in range(target * 60):
				b.sample(1.0 / target)
			check(is_equal_approx(b.scale_now, cap), "restore")
	b.configure(0.75,30)
	for i in 300:
		b.sample(1.0/28.0)
	check(is_equal_approx(b.scale_now,0.75),"deadband")
	b.free()
	var sky := load("res://env/hazy_sky.gdshader") as Shader
	check(sky != null, "sky resource")
	print("City resolution and resource checks, failures = ", failures)
	quit(failures)
