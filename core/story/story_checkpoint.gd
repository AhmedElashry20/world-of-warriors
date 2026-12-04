class_name StoryCheckpoint
extends RefCounted
## A story mission's checkpoint: where the player had got to (the step) and what they carried in
## (health, armour), issued and signed by the server that ran the mission. The player's side keeps
## it with the character (so a quit does not lose the progress) and offers it back at the briefing;
## the server resumes from it only if it is one it signed for this character and this mission, with
## nothing changed. A client cannot skip steps by editing it: the signature covers every field.
##
## Limit: the key is the server's own (user://story_checkpoint.key on whatever machine runs the
## match). On a dedicated server a client cannot forge a token. When the player hosts their own
## mission the key sits on their machine, so a determined player could sign one for themselves:
## acceptable for a single-player campaign, not a defence against that. A campaign record kept by
## the backend (not built) would replace this.

const KEY_FILE := "user://story_checkpoint.key"
const VERSION := "v1"
## Health a resumed player is given at least (a checkpoint taken at 4 hp would be a trap).
const MIN_HP := 50.0


## The server's key: read from KEY_FILE, made there (32 random bytes) when there is none.
static func load_secret(path := KEY_FILE) -> PackedByteArray:
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var hex := f.get_as_text().strip_edges()
			if hex.length() == 64 and hex.is_valid_hex_number(false):
				return hex.hex_decode()
	var key := Crypto.new().generate_random_bytes(32)
	var w := FileAccess.open(path, FileAccess.WRITE)
	if w:
		w.store_string(key.hex_encode())
	return key


## A checkpoint for `char_id` at step `step` of `mission` (its step count is signed too, so a
## changed mission does not honour an old token). `carry`: {"hp", "armor", "armor_level"}.
static func issue(secret: PackedByteArray, char_id: String, mission: StoryMission, step: int, carry: Dictionary) -> Dictionary:
	var cp := {
		"m": mission.id, "s": step, "n": mission.steps.size(),
		"hp": roundi(clampf(float(carry.get("hp", 100.0)), 1.0, 1000.0)),
		"ar": roundi(clampf(float(carry.get("armor", 0.0)), 0.0, 1000.0)),
		"al": clampi(int(carry.get("armor_level", 0)), 0, 10),
	}
	cp["sig"] = _sign(secret, char_id, cp)
	return cp


## True only for a checkpoint this server signed for `char_id`, for `mission`, at a step that can
## be resumed (not the first: that is just starting; not past the last), unchanged.
static func verify(secret: PackedByteArray, char_id: String, cp: Variant, mission: StoryMission) -> bool:
	if not cp is Dictionary or mission == null or char_id.is_empty():
		return false
	var d: Dictionary = cp
	for k: String in ["s", "n", "hp", "ar", "al"]:
		if not (d.get(k) is int or d.get(k) is float):
			return false
	if not d.get("m") is String or not d.get("sig") is String:
		return false
	var step := int(d["s"])
	if String(d["m"]) != mission.id or int(d["n"]) != mission.steps.size() or step < 1 or step >= mission.steps.size():
		return false
	var d_int := {"m": d["m"], "s": step, "n": int(d["n"]), "hp": int(d["hp"]), "ar": int(d["ar"]), "al": int(d["al"])}
	return _same(_sign(secret, char_id, d_int), String(d["sig"]))


## The shape a save may hold (no signature check here: that is the server's): the fields it
## needs with the right types, else {}.
static func clean(cp: Variant) -> Dictionary:
	if not cp is Dictionary:
		return {}
	var d: Dictionary = cp
	if not (d.get("m") is String and d.get("sig") is String and (d["m"] as String).length() <= 64 and (d["sig"] as String).length() == 64):
		return {}
	for k: String in ["s", "n", "hp", "ar", "al"]:
		if not (d.get(k) is int or d.get(k) is float):
			return {}
	return {"m": d["m"], "s": int(d["s"]), "n": int(d["n"]), "hp": int(d["hp"]), "ar": int(d["ar"]), "al": int(d["al"]), "sig": d["sig"]}


## What a verified checkpoint hands the player: health (at least MIN_HP) and armour.
static func carry_of(cp: Dictionary) -> Dictionary:
	return {"hp": maxf(float(cp.get("hp", 100)), MIN_HP), "armor": float(cp.get("ar", 0)), "armor_level": int(cp.get("al", 0))}


static func _sign(secret: PackedByteArray, char_id: String, d: Dictionary) -> String:
	var msg := "%s|%s|%s|%d|%d|%d|%d|%d" % [VERSION, char_id, String(d["m"]), int(d["s"]), int(d["n"]), int(d["hp"]), int(d["ar"]), int(d["al"])]
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, secret, msg.to_utf8_buffer()).hex_encode()


static func _same(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var diff := 0
	for i in a.length():
		diff |= a.unicode_at(i) ^ b.unicode_at(i)
	return diff == 0
