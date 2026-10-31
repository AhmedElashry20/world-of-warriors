class_name LivingLink
extends Node
## The test bed's link to the backend for the Living World (docs/LIVING_WORLD.md), so the mode can
## be tried in the Godot Life world before the Unreal client runs. The test bed's Life world is
## played on one machine, which is its own game server: this is the game server's side of the
## backend (a service token; the game client of a real match never calls the backend).
##
## From the environment only (never saved, never in the build):
##   WOW_BACKEND_URL     e.g. http://127.0.0.1:8080/v1
##   WOW_SERVICE_TOKEN   the backend's service token
##   WOW_ADMIN_TOKEN     optional, for trying it out: grants this character's player the paid
##                       feature for a day (an audited admin grant, once per day)
##
## The backend keeps a character of its own for the test bed's character (the ids are kept in
## user://living_link.json): the Living World's memory, missions and money are the backend's.

const CACHE := "user://living_link.json"
## A valid starting sheet for the backend's character (its own creation rules): the test bed's
## character may have grown past them; only its name and id matter to the people.
const ATTRS := {"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}

var base := ""
var token := ""
var admin := ""
var player_id := ""
var character_id := ""


func _init() -> void:
	base = OS.get_environment("WOW_BACKEND_URL").trim_suffix("/")
	token = OS.get_environment("WOW_SERVICE_TOKEN")
	admin = OS.get_environment("WOW_ADMIN_TOKEN")


func configured() -> bool:
	return base != "" and token.length() >= 32


func connected() -> bool:
	return character_id != ""


## One request; {"code": int (0: no answer), "json": Variant}.
func call_api(method: int, path: String, body: Variant = null, as_admin := false, timeout := 30.0) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout
	add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + (admin if as_admin else token)])
	var err := req.request(base + path, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return {"code": 0, "json": null}
	var out: Array = await req.request_completed
	req.queue_free()
	var text := (out[3] as PackedByteArray).get_string_from_utf8()
	return {"code": int(out[1]) if int(out[0]) == HTTPRequest.RESULT_SUCCESS else 0, "json": JSON.parse_string(text) if text != "" else null}


## Finds (or makes) the backend's character for `ch`, and, with an admin token, makes sure its player
## holds the paid feature today. True when talking can start.
func connect_character(ch: CharacterData) -> bool:
	if not configured() or ch == null:
		return false
	var cache := _load_cache()
	var mine: Variant = cache.get(ch.id, {})
	if mine is Dictionary and String(mine.get("character", "")) != "":
		var r := await call_api(HTTPClient.METHOD_GET, "/characters/" + String(mine["character"]))
		if r["code"] == 200:
			player_id = String(mine.get("player", ""))
			character_id = String(mine["character"])
	if character_id == "":
		var p := await call_api(HTTPClient.METHOD_POST, "/players", {"external_id": "godot|" + ch.id})
		if p["code"] not in [200, 201] or not p["json"] is Dictionary:
			return false
		player_id = String(p["json"].get("id", ""))
		var name := ch.display_name.strip_edges()
		for attempt in 6:
			var tried := name if attempt == 0 else "%s %d" % [name.left(13), randi_range(10, 99)]
			var c := await call_api(HTTPClient.METHOD_POST, "/characters", {"player_id": player_id, "name": tried, "attributes": ATTRS})
			if c["code"] == 201 and c["json"] is Dictionary:
				character_id = String(c["json"].get("id", ""))
				break
			if c["code"] != 409:
				return false
		if character_id == "":
			return false
		cache[ch.id] = {"player": player_id, "character": character_id}
		_save_cache(cache)
	if admin.length() >= 32 and player_id != "":
		var day := Time.get_date_string_from_system(true)
		await call_api(HTTPClient.METHOD_POST, "/admin/players/%s/entitlements" % player_id,
			{"id": "godot-dev:%s:%s" % [player_id, day], "feature": "living_world", "days": 1, "reason": "test bed trial"}, true)
	return true


## One line to person `npc`. The backend's answer ({"say", "canned", "mission", "voice", ...}), or
## {"error": key} (living.err_locked, living.err_limit, living.npc_busy ...).
func talk(npc: String, text: String, lang: String, facts: Dictionary, can: Array) -> Dictionary:
	if not connected():
		return {"error": "living.err_offline"}
	var r := await call_api(HTTPClient.METHOD_POST, "/living/talk",
		{"character_id": character_id, "npc": npc, "text": text, "lang": lang, "facts": facts, "can": can})
	if r["code"] == 200 and r["json"] is Dictionary:
		return r["json"]
	var e: Variant = r["json"].get("error", "") if r["json"] is Dictionary else ""
	return {"error": String(e) if String(e).begins_with("living.") else "living.npc_busy"}


## A mission's state for the backend ("accepted", "done": it pays, "failed"), tried a few times.
func mission_state(id: String, state: String) -> bool:
	for attempt in 3:
		var r := await call_api(HTTPClient.METHOD_POST, "/living/missions/" + id, {"character_id": character_id, "state": state})
		if r["code"] == 200:
			return true
		if r["code"] in [404, 409, 422]:
			return false
		await get_tree().create_timer(1.0 + attempt).timeout
	return false


## A person's line spoken (the backend's WVA1 stream; empty when not voiced or not reachable).
func voice(line_id: String) -> PackedByteArray:
	if line_id.length() != 40 or not connected():
		return PackedByteArray()
	var req := HTTPRequest.new()
	req.timeout = 30.0
	add_child(req)
	var err := req.request(base + "/living/voice/" + line_id, PackedStringArray(["Authorization: Bearer " + token]))
	if err != OK:
		req.queue_free()
		return PackedByteArray()
	var out: Array = await req.request_completed
	req.queue_free()
	return out[3] if int(out[0]) == HTTPRequest.RESULT_SUCCESS and int(out[1]) == 200 else PackedByteArray()


## The character's money as the backend holds it (-1: unknown).
func money() -> int:
	var r := await call_api(HTTPClient.METHOD_GET, "/accounts/char:" + character_id)
	return int(r["json"].get("balance", -1)) if r["code"] == 200 and r["json"] is Dictionary else -1


func _load_cache() -> Dictionary:
	var f := FileAccess.open(CACHE, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func _save_cache(d: Dictionary) -> void:
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
