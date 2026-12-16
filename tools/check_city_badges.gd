extends SceneTree
const Shop = preload("res://scenes/shop/city_badges.gd")
var errors := 0
func check(ok: bool) -> void:
	if not ok:
		errors += 1
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var path := "user://badge_test_%d.cfg" % Time.get_ticks_usec()
	check(Shop.current(path) == "classic")
	check(Shop.save_choice("oasis",path))
	check(Shop.current(path) == "oasis")
	for id in ["riyadh","cairo","jeddah","unknown"]:
		check(not Shop.save_choice(id,path))
		check(Shop.current(path) == "oasis")
	var cfg := ConfigFile.new()
	cfg.set_value("profile","badge","cairo")
	cfg.save(path)
	check(Shop.current(path) == "classic")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for ar in [true,false]:
		var shop := Shop.new()
		shop.ar = ar
		root.add_child(shop)
		for width in [360,640,960,1280]:
			shop.size.x = width
			await process_frame
			check(shop.get_combined_minimum_size().x <= width)
			for i in Shop.ITEMS.size():
				shop._move(1)
				check(shop.preview.get_child_count() == 1)
				if not Shop.owned(Shop.ITEMS[shop.index][0]):
					check(shop.action.disabled)
		shop.queue_free()
		await process_frame
	print("Shop failures: ",errors)
	quit(errors)
