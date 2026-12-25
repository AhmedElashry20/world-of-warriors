class_name ProblemReport
extends RefCounted
## What went wrong, for a player to send to whoever gave him the game (there is no store behind the
## first release to gather crashes). Nothing is sent by the game: the report is text the player reads and
## copies himself, and it holds no name, no code and no address.
##
## Whether the last run ended badly: a small file says a match was on in front of the player; it is cleared
## when the game goes to the background or is left. Found still there at the next start, the game had gone
## in his hands.

const MARK := "user://running.json"
const LOGS := "user://logs"
const LINES := 70

## What was on when the last run went down ({} when it ended well), and its log's file.
static var last_fall := {}
static var last_log := ""
static var _on := {}


## At the start of the game.
static func start() -> void:
	last_fall = {}
	last_log = ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MARK)) if FileAccess.file_exists(MARK) else null
	if parsed is Dictionary:
		last_fall = parsed
		last_log = _log_before()
	forget()


## A match came to the front (`what`: "map", "match", "mode"), or back to it.
static func playing(what: Dictionary) -> void:
	_on = what.duplicate()
	_on["at"] = int(Time.get_unix_time_from_system())
	_mark()


## In the background, where a phone may end it as it likes, and back.
static func away(gone: bool) -> void:
	if _on.is_empty():
		return
	if gone:
		_unmark()
	else:
		_mark()


## The match is over or left.
static func forget() -> void:
	_on = {}
	_unmark()


static func _mark() -> void:
	var f := FileAccess.open(MARK, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_on))


static func _unmark() -> void:
	if FileAccess.file_exists(MARK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MARK))


## The log of the run before this one (the engine keeps the newest as godot.log, the older by date).
static func _log_before() -> String:
	var dir := DirAccess.open(LOGS)
	if dir == null:
		return ""
	var old: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".log") and f != "godot.log":
			old.append(f)
	old.sort()
	return LOGS + "/" + old[-1] if not old.is_empty() else ""


## The report's text. `names`: words to leave out (the player's name, his squad's code).
static func text(protocol: int, names: Array = [], with_log := true) -> String:
	var size := DisplayServer.screen_get_size()
	var lines := ["World of Warriors %s (%d)" % [ProjectSettings.get_setting("application/config/version", "?"), protocol],
		"%s | %s %s" % [OS.get_model_name(), OS.get_distribution_name(), OS.get_version()],
		"%s | %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method()],
		"%d x %d | %d MB" % [size.x, size.y, int(OS.get_memory_info().get("physical", 0)) / 1048576]]
	if not last_fall.is_empty():
		lines.append("ended in: %s %s (%s) %s" % [last_fall.get("map", "?"), last_fall.get("match", "?"), last_fall.get("mode", "?"),
			Time.get_datetime_string_from_unix_time(int(last_fall.get("at", 0)), true)])
	if with_log:
		var from := last_log if last_log != "" else LOGS + "/godot.log"
		var log := tail(FileAccess.get_file_as_string(from) if FileAccess.file_exists(from) else "", LINES)
		if log != "":
			lines.append("---")
			lines.append(log)
	return clean("\n".join(lines), names)


## To the phone's clipboard, for him to paste where he likes.
static func copy(names: Array) -> void:
	DisplayServer.clipboard_set(text(LanRoom.protocol(), names))


## The last `n` lines, one said over and over counted once.
static func tail(log: String, n: int) -> String:
	var out: Array[String] = []
	var times := 1
	for l in log.split("\n", false):
		if not out.is_empty() and out[-1].trim_suffix(" (x%d)" % times) == l:
			times += 1
			out[-1] = "%s (x%d)" % [l, times]
			continue
		times = 1
		out.append(l.left(240))
	return "\n".join(out.slice(-n))


## Without addresses, `names`, or the folders of the one who built or plays it.
static func clean(s: String, names: Array) -> String:
	var ip := RegEx.create_from_string("\\b\\d{1,3}(\\.\\d{1,3}){3}\\b")
	s = ip.sub(s, "x.x.x.x", true)
	var home := RegEx.create_from_string("(/home/|/Users/|[A-Z]:\\\\Users\\\\)[^/\\\\\\s]+")
	s = home.sub(s, "~", true)
	for n: Variant in names:
		if String(n).length() > 1:
			s = s.replace(String(n), "***")
	return s
