extends SceneTree
## Headless test runner:
##   godot --headless --path . --script res://tests/run_tests.gd
## Runs every test_* method in tests/unit/*.gd and exits with code 1 on any failure.


func _initialize() -> void:
	var files := DirAccess.get_files_at("res://tests/unit")
	var total := 0
	var failed: PackedStringArray = []
	# (WOW_TEST_ONLY=a,b: only the files whose names hold one of those, for a quick rerun.)
	var only := OS.get_environment("WOW_TEST_ONLY").split(",", false)
	for f in files:
		if not f.ends_with(".gd"):
			continue
		if not only.is_empty() and not Array(only).any(func(o: String) -> bool: return f.contains(o)):
			continue
		var script: GDScript = load("res://tests/unit/" + f)
		# A file that does not compile is a failure, not a hang (new() on it would stop the run
		# before quit()).
		if script == null or not script.can_instantiate():
			print("  FAIL  " + f + " does not compile")
			failed.append(f + " does not compile")
			continue
		var inst: TestCase = script.new()
		for m in inst.get_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			total += 1
			inst.current = f.get_basename() + "." + name
			var before := inst.failures.size()
			inst.call(name)
			print(("  ok    " if inst.failures.size() == before else "  FAIL  ") + inst.current)
		failed.append_array(inst.failures)
	print("")
	for msg in failed:
		printerr("FAIL " + msg)
	print("%d tests, %d failed assertions" % [total, failed.size()])
	quit(1 if not failed.is_empty() or total == 0 else 0)
