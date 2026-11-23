class_name VoiceLines
extends RefCounted
## The game's spoken lines, in Arabic whatever language the text is shown in (the owner, Nov 23:
## "الكلام بقا والصوت يكون عربي"): the story's radio lines in each speaker's own voice, its briefings
## in the commander's, and the soldiers' shouts in the fight (CALLOUTS), as recordings at
## assets/audio/voice/ar/<speaker>/<line key>.wav. Made by tools/audio/bake_voice.py with the
## owner's text-to-speech service (each speaker's voice in data/voice/voices.json), or recorded and
## put there by hand under the same names. A line with no recording is only written, as before.

const DATA := "res://data/voice/voices.json"
const DIR := "res://assets/audio/voice/ar/"
const STORY := "res://data/story/"
const RELOADING := "voice.reloading"
const GRENADE := "voice.grenade"
const HIT := "voice.hit"
const KILL := "voice.kill"

static var _data := {}
static var _cache := {}
## Recordings put in by hand ({path: AudioStream}), before the files (for tests).
static var override := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {"speakers": {}, "soldiers": [], "callouts": []}
	return _data


## The speaker of a story line's "who" (story.who.salem -> salem).
static func speaker_of(who: String) -> String:
	return who.trim_prefix("story.who.")


## The voice a soldier shouts in: one of the data's soldiers, by their id (the same on every machine).
static func soldier(id: int) -> String:
	var all: Array = data().get("soldiers", [])
	return String(all[posmod(id, all.size())]) if not all.is_empty() else ""


static func path(speaker: String, key: String) -> String:
	return DIR + speaker + "/" + key + ".wav"


## The recording of `key` in `speaker`'s voice, or null when there is none.
static func stream(speaker: String, key: String) -> AudioStream:
	var p := path(speaker, key)
	if override.has(p):
		return override[p]
	if _cache.has(p):
		return _cache[p]
	var s: AudioStream = load(p) if speaker != "" and ResourceLoader.exists(p) else null
	_cache[p] = s
	return s


## Every line the game speaks: [speaker, key] (each story mission's lines by who says them, its
## briefing by the data's "briefing" speaker, every callout in every soldier's voice). The bake
## tool reads the same files to the same list.
static func lines() -> Array:
	var out: Array = []
	var seen := {}
	var add := func(speaker: String, key: String) -> void:
		var k := speaker + "|" + key
		if speaker != "" and key != "" and not seen.has(k):
			seen[k] = true
			out.append([speaker, key])
	var names := Array(DirAccess.get_files_at(STORY))
	names.sort()
	for f: String in names:
		if not f.begins_with("m") or not f.ends_with(".json"):
			continue
		var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(STORY + f))
		if not m is Dictionary:
			continue
		for key: Variant in (m as Dictionary).get("briefing", []):
			add.call(String(data().get("briefing", "")), String(key))
		for line: Dictionary in _said(m):
			add.call(speaker_of(String(line["who"])), String(line["say"]))
	for key: Variant in data().get("callouts", []):
		for s: Variant in data().get("soldiers", []):
			add.call(String(s), String(key))
	return out


## Every {"who", "say"} anywhere in `v` (a mission's steps, its end and its fail lines).
static func _said(v: Variant) -> Array:
	var out: Array = []
	if v is Dictionary:
		if (v as Dictionary).has("who") and (v as Dictionary).has("say"):
			out.append(v)
		for x: Variant in (v as Dictionary).values():
			out.append_array(_said(x))
	elif v is Array:
		for x: Variant in v:
			out.append_array(_said(x))
	return out
