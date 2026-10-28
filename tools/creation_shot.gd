extends Node
## The character creation screen photographed after a moment (its turntable turned a little):
##   godot --path . --resolution 1280x720 -- --wow-creation-shot=<out.png> [--wow-lang=ar]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	GameState.go_to(GameState.CREATION)
	for i in 150:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(GameState.cli["creation-shot"]))
	print("CREATION SHOT DONE")
	get_tree().quit()
