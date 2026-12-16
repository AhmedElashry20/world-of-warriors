extends SceneTree
const Rewards = preload("res://core/story/chapter_rewards.gd")
const Shop = preload("res://scenes/shop/city_badges.gd")
var failures := 0

func check(ok: bool, context: String) -> void:
	if not ok:
		failures += 1
		push_error(context)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var path := "user://chapter_test_%d.cfg" % Time.get_ticks_usec()
	var order: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/order.json"))
	var collected := {}
	var names := {}
	for item in Shop.ITEMS:
		check(not names.has(item[0]),"duplicate SKU")
		names[item[0]] = true
	for i in Rewards.FRAMES.size():
		var id: String = Rewards.FRAMES[i][0]
		var ids: Array = Rewards.MISSIONS[i]
		for mission in ids:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story/%s.json" % mission))
			check(mission in order and int(data.get("chapter",1)) == i+1,mission)
			check(not collected.has(mission),"duplicate objective")
			collected[mission] = true
		for mask in range(1 << ids.size()):
			var done := PackedStringArray(["unknown"])
			for j in ids.size():
				if (mask & (1 << j)) != 0:
					done.append(ids[j])
					done.append(ids[j])
			var csv := ",".join(done)
			var complete := mask == (1 << ids.size()) - 1
			check(Shop.owned(id,csv) == complete,"ownership")
			check(Shop.save_choice(id,path,csv) == complete,"equip")
			if complete:
				check(Shop.current(path,csv) == id,"restore")
				check(Shop.current(path,"") == "classic","missing progress")
			for ar in [true,false]:
				for mission in ids:
					var message := Rewards.result(mission,csv,ar)
					check(message.is_empty() == (mission in done),"replay")
					if not message.is_empty():
						check(message.contains(Rewards.FRAMES[i][1 if ar else 2]),"translation")
						check(message.contains(" / ") == (Rewards.count_done(i,csv) < ids.size()-1),"announcement")
	for ar in [true,false]:
		var panel := Shop.new()
		panel.story_done = ",".join(order)
		panel.ar = ar
		root.add_child(panel)
		for i in Shop.ITEMS.size():
			panel._move(1)
			var id: String = Shop.ITEMS[panel.index][0]
			if Rewards.slot(id) >= 0:
				check(panel.action.disabled == (panel.active == id),"unlocked UI")
			if id in ["cairo","jeddah","riyadh"]:
				check(panel.action.disabled,"preview only")
		panel.queue_free()
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Chapter reward failures: ", failures)
	quit(1 if failures else 0)
