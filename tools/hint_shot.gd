extends Node
## The keys' help line: over the weapon slots for the first minute, then gone:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-hint-shots=<dir>
## hint_start.png a few seconds in, hint_later.png past the minute; the line's place against the
## slots' top, and how visible it is, printed each time.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("hint-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("_hud") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	await _shot("start", r)
	await get_tree().create_timer(58.0).timeout
	await _shot("later", r)
	print("HINT DONE")
	get_tree().quit()


func _shot(name: String, r: Node) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("hint_%s.png" % name))
	var hint: Label = r._hud._hint
	var view := get_viewport().get_visible_rect().size
	var s := view.y / 720.0
	var slots_top := view.y - (HudWeaponBar.BOTTOM + HudWeaponBar.HEALTH_H + 10.0 + HudWeaponBar.SLOT.y) * s
	var rect := hint.get_global_rect()
	print("HINT %s at %.0f s: shown %s, alpha %.2f, bottom %.0f, slots' top %.0f, clear of the slots %s" % [name, r._hud._hint_t,
		hint.visible, hint.modulate.a, rect.end.y, slots_top, rect.end.y <= slots_top])
