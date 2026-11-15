extends TestCase
## Phones load the half-size copies of the 2K textures and skies (the Android export leaves the
## 2K files out): every 2K file has its copy, and MobileRes picks it on mobile only.


func test_every_2k_file_has_a_phone_copy() -> void:
	var missing: PackedStringArray = []
	var count := 0
	for dir_path in ["res://assets/textures", "res://assets/hdri"]:
		for f in _files(dir_path):
			if f.contains("_2k.") and not f.ends_with(".import"):
				count += 1
				if not ResourceLoader.exists(f.replace("_2k.", "_1k.")):
					missing.append(f)
	check(count >= 14 and missing.is_empty(), "%d 2K files, each with a 1K copy (missing %s)" % [count, missing])


func test_mobile_res_picks() -> void:
	var sky := "res://assets/hdri/goegap_2k.hdr"
	check_eq(MobileRes.pick_for(sky, false), sky, "the desktop keeps 2K")
	check_eq(MobileRes.pick_for(sky, true), "res://assets/hdri/goegap_1k.hdr", "a phone gets the 1K copy")
	var plain := "res://assets/textures/dirt/dirt_diff_1k.jpg"
	check_eq(MobileRes.pick_for(plain, true), plain, "files without a 2K name are left alone")
	# A build that leaves the 2K files out (the server's): the 1K copy there too.
	var gone := "res://assets/textures/gravelly_sand/gravelly_sand_diff_2k.jpg".replace("gravelly_sand_diff", "gravelly_sand_none")
	check_eq(MobileRes.pick_for(gone, false), gone, "no 2K and no 1K: the path as asked")
	var only_small := "res://assets/hdri/goegap_2k.hdr".replace("goegap", "missing")
	check_eq(MobileRes.pick_for(only_small, false), only_small, "a name with neither file is left alone on a computer too")


func _files(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		out.append_array(_files(dir_path.path_join(sub)))
	return out
