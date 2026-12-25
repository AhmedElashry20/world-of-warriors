class_name OfficialServers
extends RefCounted
## The game's own servers (data/online/servers.json): one host, and on it one server process for each
## map and mode, each on its own port. Play joins one of them; with no host set, or when none
## answers, the match is played here on the device with bots.

const FILE := "res://data/online/servers.json"


static func _read() -> Dictionary:
	var text := FileAccess.get_file_as_string(FILE)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	return parsed if parsed is Dictionary else {}


## Whether the game has a server of its own (its address is set). Without one there is no match between
## homes: what needs it (a squad's code, sent to friends) is not offered, only friends on one Wi-Fi.
static func any(list: Variant = null) -> bool:
	return String((list if list is Dictionary else _read()).get("host", "")) != ""


## The server to join for `map` in `match_mode`, as {"address", "port", "map", "match"}: that map
## and mode, else the same mode on another map; {} when there is none. `list` in place of the file's
## (tests).
static func find(map: String, match_mode: String, list: Variant = null) -> Dictionary:
	var all: Dictionary = list if list is Dictionary else _read()
	var address := String(all.get("host", ""))
	if address == "":
		return {}
	var same_mode := {}
	for s: Dictionary in all.get("servers", []):
		if String(s.get("match", "")) != match_mode:
			continue
		var found := {"address": address, "port": int(s["port"]), "map": String(s["map"]), "match": match_mode}
		if String(s["map"]) == map:
			return found
		if same_mode.is_empty():
			same_mode = found
	return same_mode
