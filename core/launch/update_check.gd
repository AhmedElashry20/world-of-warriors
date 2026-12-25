class_name UpdateCheck
extends Node
## Whether a newer version of the game is out, where no store says so. data/online/update.json holds the
## address to ask ("" : never asked), a small file its owner keeps up:
##   {"version": "0.2.0", "protocol": 39, "page": "https://...", "ar": "...", "en": "..."}
## The player is told once a version, and taken to the page if he wants; nothing is downloaded or installed
## by the game itself.

signal found(news: Dictionary)

const FILE := "res://data/online/update.json"


func _ready() -> void:
	var address := address_of(JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null)
	if address != "":
		ask(address)


static func address_of(conf: Variant) -> String:
	var a := String((conf as Dictionary).get("check", "")) if conf is Dictionary else ""
	return a if a.begins_with("https://") else ""


func ask(address: String) -> void:
	var req := HTTPRequest.new()
	req.timeout = 8.0
	req.body_size_limit = 8192
	add_child(req)
	if req.request(address) != OK:
		return
	var out: Array = await req.request_completed
	if int(out[0]) != HTTPRequest.RESULT_SUCCESS or int(out[1]) != 200:
		return
	var news := read((out[3] as PackedByteArray).get_string_from_utf8(), String(ProjectSettings.get_setting("application/config/version", "0")))
	if not news.is_empty():
		found.emit(news)


## What the file says when it is of a newer version than `mine`: {"version", "page", "ar", "en",
## "must" (online play needs it)}, else {}.
static func read(text: String, mine: String, protocol := 0) -> Dictionary:
	var d: Variant = JSON.parse_string(text)
	if not d is Dictionary or not newer(String(d.get("version", "")), mine):
		return {}
	var page := String(d.get("page", ""))
	return {"version": String(d["version"]).left(16), "page": page if page.begins_with("https://") else "",
		"ar": String(d.get("ar", "")).left(200), "en": String(d.get("en", "")).left(200),
		"must": protocol > 0 and int(d.get("protocol", 0)) > protocol}


## Whether version `a` comes after `b` ("0.10.1" after "0.9").
static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false
