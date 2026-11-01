extends TestCase
## data/export/*.json (the game's data as plain JSON, for the M5 Pro's engine) matches the .tres
## files it comes from: when a weapon or the balance changes, run tools/export_neutral.gd.


func test_exports_up_to_date() -> void:
	var docs: Dictionary = load("res://tools/export_neutral.gd").documents()
	for name: String in docs:
		var path := "res://data/export/%s.json" % name
		check(FileAccess.file_exists(path), "%s.json is there" % name)
		if not FileAccess.file_exists(path):
			continue
		var on_disk: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var now: Variant = JSON.parse_string(JSON.stringify(docs[name], "\t", true))
		check(on_disk == now, "%s.json is up to date (else run tools/export_neutral.gd)" % name)
