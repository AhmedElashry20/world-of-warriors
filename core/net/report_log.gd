class_name ReportLog
extends RefCounted
## Reports of players (a voice that insults, a cheat), kept by the machine that runs the match: a
## line of JSON each in user://reports/reports.jsonl, for whoever runs the server to read. The stores
## ask for a way to report where people talk to each other (docs/LAUNCH.md, Apple's guideline 1.2).
## Only what the report needs: no address, no recording. Players have no accounts yet, so a line
## names them by their number in that match only.

const REASONS: Array[String] = ["voice", "cheat", "other"]
const DIR := "user://reports"
## The file is put aside (one old one kept) past this size, so reports never fill a disk.
const MAX_BYTES := 1000000

var dir := DIR
## Who reported whom in this match ("by>who"): once each.
var _seen := {}


## Whether this report is a new one worth keeping; kept when it is.
func add(by: int, who: int, reason: String, where: Dictionary) -> bool:
	if by == who or by <= 0 or who <= 0 or not reason in REASONS:
		return false
	var key := "%d>%d" % [by, who]
	if _seen.has(key):
		return false
	var line := where.duplicate()
	line.merge({"at": Time.get_datetime_string_from_system(true), "by": by, "who": who, "reason": reason}, true)
	if not _write(JSON.stringify(line)):
		return false
	_seen[key] = true
	return true


## Someone who left: their number may be given to another person.
func forget(id: int) -> void:
	for key: String in _seen.keys():
		var pair := key.split(">")
		if int(pair[0]) == id or int(pair[1]) == id:
			_seen.erase(key)


func path() -> String:
	return dir.path_join("reports.jsonl")


func _write(text: String) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(path(), FileAccess.READ_WRITE) if FileAccess.file_exists(path()) else FileAccess.open(path(), FileAccess.WRITE)
	if f and f.get_length() > MAX_BYTES:
		f.close()
		DirAccess.rename_absolute(path(), dir.path_join("reports.old.jsonl"))
		f = FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(text)
	f.close()
	return true
