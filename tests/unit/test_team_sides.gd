extends TestCase
## Whose side a soldier is on, told from far off (Dec 25): bands and an edge in blue or red-orange,
## as the player at this screen sees it (NimrModel.set_side, Range.side_seen).

const RANGE := preload("res://scenes/range/range.gd")


func test_whose_side() -> void:
	check_eq(RANGE.side_seen("tdm", 0, 0), 1, "a teammate")
	check_eq(RANGE.side_seen("tdm", 0, 1), -1, "an enemy")
	check_eq(RANGE.side_seen("tdm", 1, 0), -1, "and he sees you as one")
	check_eq(RANGE.side_seen("op", 3, 3), 1, "a squad mate in the combat operation")
	check_eq(RANGE.side_seen("op", 3, 7), 0, "nobody else is given away there")
	check_eq(RANGE.side_seen("tdm", -1, 1), 0, "no team yet: no side")


func test_the_bands_are_on_the_body() -> void:
	var img := (load(NimrModel.ATLAS_DIR + "body_orm_bands.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var on := {}
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > 0.5:
				var part := int(4.0 * x / img.get_width()) + 4 * int(2.0 * y / img.get_height())
				on[part] = int(on.get(part, 0)) + 1
	check_eq(on.size(), 2, "on the shirt and the helmet, nothing else (%s)" % on)
	check(int(on.get(0, 0)) > 200 and int(on.get(3, 0)) > 200, "both wide enough to be seen (%s)" % on)
	var node := NimrModel.instantiate()
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	NimrModel.set_team(node, 0)
	NimrModel.set_side(node, -1)
	var worn: Vector4 = body.get_instance_shader_parameter("side")
	check(worn.x > 0.9 and worn.z < 0.2 and worn.w == 1.0, "an enemy: red-orange")
	NimrModel.set_side(node, 1)
	worn = body.get_instance_shader_parameter("side")
	check(worn.z > 0.9 and worn.x < 0.2, "a teammate: blue")
	NimrModel.set_side(node, 0)
	worn = body.get_instance_shader_parameter("side")
	check_eq(worn.w, 0.0, "neither: nothing")
	NimrModel.side_night = true
	NimrModel.set_side(node, -1)
	worn = body.get_instance_shader_parameter("side")
	check(worn.w > 0.0 and worn.w < 0.01, "a foe by night: his colour only under a lamp")
	NimrModel.set_side(node, 1)
	check(float((body.get_instance_shader_parameter("side") as Vector4).w) > 0.2, "a mate by night still told")
	NimrModel.side_night = false
	node.free()
