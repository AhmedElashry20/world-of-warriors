extends RefCounted
## The first facade pass can finish while Range still draws a temporary
## camera and batches of materials behind its loading screen.


static func ready(scene: Node) -> bool:
	if not is_instance_valid(scene) or not scene.has_method("ping_ms"):
		return false
	if not is_instance_valid(scene.get("local_player")) or scene.get("_loading") != null:
		return false
	var city := scene.get("map") as CityMap
	return city == null or not city.facades_pending


static func wait_for_play(tree: SceneTree) -> Node:
	var deadline := Time.get_ticks_msec() + 300000
	while not ready(tree.current_scene):
		if Time.get_ticks_msec() >= deadline:
			push_error("Match not ready for capture after five minutes")
			tree.quit(1)
			return null
		await tree.process_frame
	return tree.current_scene
