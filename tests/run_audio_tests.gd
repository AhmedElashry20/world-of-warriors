extends SceneTree
## Sound that needs a physics world: how the listener's spot is classed (open, alley, covered,
## inside) from rays against walls and a roof.
##   godot --headless --path . --script res://tests/run_audio_tests.gd

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _box(root: Node, at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	root.add_child(b)
	b.global_position = at


func _class_at(at: Vector3) -> String:
	var amb: GDScript = load("res://scenes/range/ambience.gd")
	return amb.classify(root.get_world_3d().direct_space_state, at)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	await physics_frame
	check(_class_at(Vector3(0, 1.6, 0)) == "open", "nothing round: open")
	# A street 4 m wide between two long walls, open to the sky.
	var street := Node3D.new()
	root.add_child(street)
	_box(street, Vector3(-2.5, 4, 0), Vector3(1, 8, 60))
	_box(street, Vector3(2.5, 4, 0), Vector3(1, 8, 60))
	await physics_frame
	await physics_frame
	check(_class_at(Vector3(0, 1.6, 0)) == "alley", "between two close walls under the sky: alley (%s)" % _class_at(Vector3(0, 1.6, 0)))
	check(_class_at(Vector3(0, 1.6, 20)) == "alley", "...all along the street")
	# One wall alone is not an alley.
	var lone := Node3D.new()
	root.add_child(lone)
	_box(lone, Vector3(100.5, 4, 0), Vector3(1, 8, 60))
	await physics_frame
	await physics_frame
	check(_class_at(Vector3(98, 1.6, 0)) == "open", "one wall only: open")
	# A roof over the street makes it covered or inside, never an alley.
	_box(street, Vector3(0, 6, 0), Vector3(6, 0.5, 60))
	await physics_frame
	await physics_frame
	var under := _class_at(Vector3(0, 1.6, 0))
	check(under == "covered" or under == "inside", "a roof over it: %s" % under)
	check((load("res://core/audio_mix.gd") as GDScript).enclosure_of("alley") > 0.0 and (load("res://core/audio_mix.gd") as GDScript).enclosure_of("alley") < (load("res://core/audio_mix.gd") as GDScript).enclosure_of("covered"), "an alley sounds a little closed in, less than a roofed street")
	_finish()


func check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok    ", label)
	else:
		_failures.append(label)
		print("  FAIL  ", label)


func _finish() -> void:
	print("%d checks, %d failed" % [_checks, _failures.size()])
	quit(1 if _failures.size() > 0 else 0)
