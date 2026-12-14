extends TestCase
## The lobby's look (part 43; the owner, Dec 14: "بدائي"): the soldier framed big, the fort soft
## behind him through the lens, and the big Start on a gold plate with a shine now and then.


func test_soldier_framed_big() -> void:
	# The camera near enough that he fills most of the picture's height (fov 38, him 1.85 m tall).
	var dist := LobbyStage.REST_AT.z - 0.3
	var seen := 2.0 * tan(deg_to_rad(19.0)) * dist
	check(1.85 / seen > 0.66, "he fills %.0f%% of the height" % (100.0 * 1.85 / seen))
	check(1.85 / seen < 0.85, "and his head and feet stay in")


func test_lens_shader() -> void:
	var sh: Shader = LobbyStage.LENS_SHADER
	check(sh != null, "the lens loads")
	var names := []
	for u: Dictionary in sh.get_shader_uniform_list():
		names.append(u["name"])
	for n in ["keep", "horizon", "blur_px", "strength", "vignette"]:
		check(n in names, "it takes %s" % n)


func test_lens_keeps_soldier_sharp() -> void:
	var eye := Transform3D(Basis(), LobbyStage.REST_AT).looking_at(LobbyStage.REST_LOOK)
	var size := Vector2(1600, 720)
	var at := Vector3(0.0, 0.0, 0.3)
	var k: Array = LobbyStage.lens_keep(eye, 38.0, at, size)
	var keep: Vector4 = k[0]
	var horizon: float = k[1]
	var mid := LobbyStage.screen_at(eye, 38.0, size, at + Vector3(0, 0.95, 0))
	check(absf(keep.x - mid.x) < 0.03 and absf(keep.y - mid.y) < 0.05, "the sharp oval on him (%.2f, %.2f)" % [keep.x, keep.y])
	check(keep.w > 0.3 and keep.w < 0.5, "as tall as he stands (half %.2f)" % keep.w)
	check(keep.z > 0.03 and keep.z < 0.2, "and about as wide (half %.2f)" % keep.z)
	check(horizon < keep.y + keep.w and horizon > keep.y - keep.w, "the horizon behind him, soft above it (%.2f)" % horizon)
	# The same as Godot's own camera would put it (the middle of the picture, looked at).
	var centre := LobbyStage.screen_at(eye, 38.0, size, LobbyStage.REST_LOOK)
	check(centre.distance_to(Vector2(0.5, 0.5)) < 0.001, "what it looks at in the middle")


func test_go_plate_shine() -> void:
	var seen := 0
	for i in 900:
		var at := GoPlate.shine_at(i * 0.01)
		if at >= 0.0:
			seen += 1
			check(at <= 1.0, "across the plate only")
	var share := float(seen) / 900.0
	check(share > 0.1 and share < 0.3, "now and then, not always (%.0f%% of the time)" % (share * 100.0))


func test_go_plate_under_button() -> void:
	var b := Button.new()
	var p := GoPlate.make(b)
	check(p.button == b, "it follows its button's press")
	check(GoPlate._rounded(Rect2(0, 0, 360, 76), 8).size() == 20, "rounded corners, five points each")
	p.free()
	b.free()
