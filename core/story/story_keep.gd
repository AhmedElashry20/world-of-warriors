class_name StoryKeep
extends RefCounted
## Where the story's checkpoints are kept for a player with no character: most of the phone game's
## players never make one, and leaving a mission half way lost them all of it. One line of text in
## the settings: a name of its own for the server to sign the checkpoints to (random, made once, says
## nothing of the player), and the last checkpoint of each mission. The server checks each one when it is
## handed back, as it does a character's (StoryCheckpoint).

const MOST := 16


## The text as kept, read back: {"id", "at": {mission: checkpoint}}; whatever is not right is left out.
static func read(text: String) -> Dictionary:
	var out := {"id": "", "at": {}}
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK or not json.data is Dictionary:
		return out
	var d: Dictionary = json.data
	if d.get("id") is String and (d["id"] as String).length() == 32 and (d["id"] as String).is_valid_hex_number(false):
		out["id"] = d["id"]
	var at: Variant = d.get("at")
	if at is Dictionary and not String(out["id"]).is_empty():
		for mid: Variant in at:
			var c := StoryCheckpoint.clean((at as Dictionary)[mid])
			if mid is String and not c.is_empty() and String(c["m"]) == String(mid) and (out["at"] as Dictionary).size() < MOST:
				(out["at"] as Dictionary)[mid] = c
	return out


## The text with a name in it: `text` itself when it has one.
static func named(text: String) -> String:
	var d := read(text)
	if not String(d["id"]).is_empty():
		return text
	d["id"] = Crypto.new().generate_random_bytes(16).hex_encode()
	return JSON.stringify(d)


## The text with `mid`'s checkpoint changed for `cp` ({}: dropped).
static func with(text: String, mid: String, cp: Dictionary) -> String:
	var d := read(named(text))
	var at: Dictionary = d["at"]
	at.erase(mid)
	var c := StoryCheckpoint.clean(cp)
	if not c.is_empty() and String(c["m"]) == mid and at.size() < MOST:
		at[mid] = c
	return JSON.stringify(d)
