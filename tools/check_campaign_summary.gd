extends SceneTree
const Summary = preload("res://core/story/campaign_summary.gd")
var errors := 0
var chosen := ""

func check(value: bool, name: String) -> void:
	if not value:
		push_error(name)
		errors += 1

func _initialize() -> void:
	var ids: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/order.json"))
	check(ids.size() > 0, "empty order")
	var steps := 0
	for id in ids:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/%s.json" % id))
		check(data.id == id and not data.steps.is_empty(), id)
		steps += data.steps.size()
	for n in range(ids.size() + 1):
		var csv := ",".join(ids.slice(0,n))
		var model := Summary.new(ids,csv,"unknown")
		var expected: String = ids[n] if n < ids.size() else ""
		check(model.next_id == expected and model.completed == n, "next %d" % n)
		check(model.unlocked == ids.slice(0,n+1), "unlocks %d" % n)
		check(model.selected == (expected if expected != "" else ids.back()), "fallback")
		for ar in [true,false]:
			var row := model.progress_row(ar,func(id: String) -> void: chosen = id)
			check(row.get_child(1).value == n, "bar")
			check(row.get_child_count() == (3 if expected else 2), "button count")
			if expected:
				chosen = ""
				row.get_child(2).pressed.emit()
				check(chosen == expected,"selection")
			row.free()
	var replay := Summary.new(["a","b","c"],"a,a,old","a")
	check(replay.selected == "a" and replay.next_id == "b" and replay.completed == 1,"replay")
	check(Summary.new([], "", "").selected == "", "empty")
	check(Summary.new(["a","b","c"],"c","c").unlocked == ["a"],"gap")
	print("Campaign: ",ids.size()," missions, ",steps," steps, errors: ",errors)
	quit(errors)
