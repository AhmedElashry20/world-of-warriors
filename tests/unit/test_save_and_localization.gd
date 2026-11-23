extends TestCase

const DIR := "user://test_saves"


func _service() -> SaveService:
	var s := SaveService.new(DIR)
	for slot in range(1, SaveService.SLOT_COUNT + 1):
		s.delete_slot(slot)
	return s


func _payload(c: BalanceConfig) -> Dictionary:
	return {"character": make_character(c).to_dict(), "calendar_seconds": 12345.5, "world": {"position": [1.0, 2.0, 3.0]}, "summary": {"name": "Saif"}}


func test_save_load_roundtrip() -> void:
	var c := cfg()
	var s := _service()
	check_eq(s.save_slot(1, _payload(c)), OK, "save ok")
	var r := s.load_slot(1)
	check(r["ok"], "load ok")
	check_near(float(r["payload"]["calendar_seconds"]), 12345.5, "calendar persisted")
	check(CharacterData.from_dict(r["payload"]["character"], c) != null, "character parses")
	var slots := s.list_slots()
	check(slots[0]["ok"] and not slots[1]["exists"], "slot listing")
	check_eq(slots[0]["summary"]["name"], "Saif", "summary")


func test_invalid_slot() -> void:
	var s := _service()
	check_eq(s.save_slot(0, {}), ERR_INVALID_PARAMETER, "slot 0 rejected")
	check_eq(s.save_slot(SaveService.SLOT_COUNT + 1, {}), ERR_INVALID_PARAMETER, "slot past max rejected")
	check_eq(s.load_slot(2)["error"], "save.err_missing", "empty slot")


func test_corruption_falls_back_to_backup() -> void:
	var c := cfg()
	var s := _service()
	var first := _payload(c)
	first["calendar_seconds"] = 1.0
	s.save_slot(2, first)
	s.save_slot(2, _payload(c))
	var f := FileAccess.open(s.slot_path(2), FileAccess.READ_WRITE)
	f.seek(f.get_length() / 2)
	f.store_string("CORRUPTED")
	f.close()
	var r := s.load_slot(2)
	check(r["ok"], "backup loaded")
	check(r["from_backup"], "flagged as backup")
	check_near(float(r["payload"]["calendar_seconds"]), 1.0, "backup holds previous save")


func test_tampered_payload_detected() -> void:
	var c := cfg()
	var s := _service()
	s.save_slot(3, _payload(c))
	var env: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(s.slot_path(3)))
	env["payload"] = String(env["payload"]).replace("\"level\":1", "\"level\":60")
	var f := FileAccess.open(s.slot_path(3), FileAccess.WRITE)
	f.store_string(JSON.stringify(env))
	f.close()
	DirAccess.remove_absolute(s.slot_path(3) + ".bak")
	check_eq(s.load_slot(3)["error"], "save.err_corrupt", "checksum mismatch detected")


func test_newer_schema_rejected() -> void:
	var c := cfg()
	var s := _service()
	s.save_slot(1, _payload(c))
	var env: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(s.slot_path(1)))
	env["schema_version"] = CharacterData.SCHEMA_VERSION + 1
	var f := FileAccess.open(s.slot_path(1), FileAccess.WRITE)
	f.store_string(JSON.stringify(env))
	f.close()
	DirAccess.remove_absolute(s.slot_path(1) + ".bak")
	check_eq(s.load_slot(1)["error"], "save.err_newer", "newer schema refused")


func test_every_key_translated() -> void:
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	check(f != null, "csv present")
	if f == null:
		return
	var header := f.get_csv_line()
	check_eq(Array(header), ["keys", "en", "ar"], "csv header")
	var count := 0
	var arabic := RegEx.create_from_string("[\\x{0600}-\\x{06FF}]")
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 3 or row[0] == "":
			continue
		count += 1
		check(row[1].strip_edges() != "", row[0] + " has English")
		check(row[2].strip_edges() != "", row[0] + " has Arabic")
		check(arabic.search(row[2]) != null, row[0] + " Arabic column contains Arabic script")
		for token in RegEx.create_from_string("\\{[a-z_]+\\}").search_all(row[1]):
			check(row[2].contains(token.get_string()), row[0] + " keeps placeholder " + token.get_string())
	check(count > 100, "table has entries")


func test_translations_load() -> void:
	for loc in ["en", "ar"]:
		var t: Translation = load("res://localization/strings.%s.translation" % loc)
		check(t != null, loc + " translation imported")
		if t:
			check(t.get_message("menu.new_game") != "", loc + " has menu.new_game")
	var ar: Translation = load("res://localization/strings.ar.translation")
	if ar:
		check_eq(String(ar.get_message("game.title")), "عالم المحاربين", "Arabic title")


## The settings file's [debug] switches count in a development build only.
func test_debug_switches_are_a_development_builds() -> void:
	var cf := ConfigFile.new()
	cf.set_value("debug", "perf_off", "grass,haze")
	cf.set_value("debug", "team_size", 20)
	var dev: Dictionary = Settings.debug_switches(cf, true)
	check(Array(dev["perf_off"]) == ["grass", "haze"] and dev["team_size"] == 20, "a development build reads them (%s)" % [dev])
	var released: Dictionary = Settings.debug_switches(cf, false)
	check((released["perf_off"] as PackedStringArray).is_empty() and released["team_size"] == 0, "a released game does not (%s)" % [released])


## A released game reads only a server's, a host's and a joiner's start-up switches.
func test_released_game_reads_few_switches() -> void:
	var typed := {"server": "1", "map": "riyadh", "match": "op", "port": "7801", "timescale": "4", "others-hidden": "1",
		"net-loss": "50", "spectate-shots": "/tmp/x", "lang": "ar"}
	var kept: Dictionary = GameState.released_cli(typed)
	var keys := kept.keys()
	keys.sort()
	check(keys == ["lang", "map", "match", "port", "server"], "a server's and the language are kept, the developer's dropped (%s)" % [keys])
	check(kept["map"] == "riyadh" and kept["port"] == "7801", "with their values")


## Arabic first (the owner, Nov 23): whatever the phone's language, and a file saved by the old
## first run (the device's English, not chosen) starts in Arabic; English only when chosen.
func test_arabic_first() -> void:
	var S: GDScript = load("res://autoload/settings.gd")
	check(S.starting_language(null, false) == "ar", "no file: Arabic")
	check(S.starting_language("en", null) == "ar", "an old file's English, not chosen: Arabic")
	check(S.starting_language("en", false) == "ar", "English not chosen: Arabic")
	check(S.starting_language("en", true) == "en", "English chosen in the settings: English")
	check(S.starting_language("fr", true) == "ar", "a language the game has not: Arabic")
