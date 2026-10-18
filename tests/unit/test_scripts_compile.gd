extends TestCase
## Loads every script in the project so parse and type errors fail the suite, even for scripts
## that no other test touches (UI, scenes, tools).


func test_all_scripts_compile() -> void:
	var count := 0
	for path in _scripts("res://"):
		var s: GDScript = load(path)
		check(s != null and s.can_instantiate(), "compiles: " + path)
		count += 1
	check(count > 20, "found the project scripts (%d)" % count)


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "tests":
			out.append_array(_scripts(dir.path_join(d)))
	return out
