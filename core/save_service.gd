class_name SaveService
extends RefCounted
## Local save slots. Each save is written atomically (temp file, then rename) and keeps the
## previous version as .bak. The payload is stored as a JSON string with a SHA-256 checksum so
## truncated or corrupted files are detected and the backup is used instead.

const FORMAT := "wow-save"
const SLOT_COUNT := 3

var base_dir: String


func _init(dir: String = "user://saves") -> void:
	base_dir = dir


func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


func slot_path(slot: int) -> String:
	return base_dir.path_join("slot_%d.json" % slot)


func save_slot(slot: int, payload: Dictionary) -> Error:
	if not is_valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var err := DirAccess.make_dir_recursive_absolute(base_dir)
	if err != OK:
		return err
	var body := JSON.stringify(payload, "", true, true)
	var envelope := {
		"format": FORMAT,
		"schema_version": CharacterData.SCHEMA_VERSION,
		"saved_unix": int(Time.get_unix_time_from_system()),
		"checksum": body.sha256_text(),
		"payload": body,
	}
	var path := slot_path(slot)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(envelope, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		var bak := path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		err = DirAccess.rename_absolute(path, bak)
		if err != OK:
			return err
	return DirAccess.rename_absolute(tmp, path)


## Returns {"ok": bool, "error": localization key, "payload": Dictionary, "from_backup": bool, "saved_unix": int}.
func load_slot(slot: int) -> Dictionary:
	if not is_valid_slot(slot):
		return {"ok": false, "error": "save.err_missing", "payload": {}, "from_backup": false}
	var main := _read(slot_path(slot))
	if main["ok"]:
		return main
	var bak := _read(slot_path(slot) + ".bak")
	if bak["ok"]:
		bak["from_backup"] = true
		return bak
	return main


func delete_slot(slot: int) -> void:
	for p in [slot_path(slot), slot_path(slot) + ".bak", slot_path(slot) + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Summaries for the slot picker: {"slot", "exists", "ok", "error", "summary", "saved_unix"}.
func list_slots() -> Array:
	var out := []
	for slot in range(1, SLOT_COUNT + 1):
		var exists := FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(slot_path(slot) + ".bak")
		var entry := {"slot": slot, "exists": exists, "ok": false, "error": "", "summary": {}, "saved_unix": 0}
		if exists:
			var r := load_slot(slot)
			entry["ok"] = r["ok"]
			entry["error"] = r["error"]
			if r["ok"]:
				var s: Variant = r["payload"].get("summary", {})
				entry["summary"] = s if s is Dictionary else {}
				entry["saved_unix"] = r.get("saved_unix", 0)
		out.append(entry)
	return out


func _read(path: String) -> Dictionary:
	var fail := func(key: String) -> Dictionary:
		return {"ok": false, "error": key, "payload": {}, "from_backup": false}
	if not FileAccess.file_exists(path):
		return fail.call("save.err_missing")
	var text := FileAccess.get_file_as_string(path)
	var env: Variant = JSON.parse_string(text)
	if not (env is Dictionary) or env.get("format") != FORMAT:
		return fail.call("save.err_corrupt")
	var version: Variant = env.get("schema_version")
	if not (version is float or version is int):
		return fail.call("save.err_corrupt")
	if int(version) > CharacterData.SCHEMA_VERSION:
		return fail.call("save.err_newer")
	var body: Variant = env.get("payload")
	if not (body is String) or String(body).sha256_text() != env.get("checksum"):
		return fail.call("save.err_corrupt")
	var payload: Variant = JSON.parse_string(body)
	if not (payload is Dictionary):
		return fail.call("save.err_corrupt")
	payload = SaveMigrations.migrate(payload, int(version))
	if payload == null:
		return fail.call("save.err_corrupt")
	return {"ok": true, "error": "", "payload": payload, "from_backup": false, "saved_unix": int(env.get("saved_unix", 0))}
