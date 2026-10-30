extends SceneTree
## Every WeaponIcon id drawn in a slot-sized box, as the weapon bar draws them, for checking the
## icons by eye:  godot --path . --resolution 1280x720 --script res://tools/weapon_icon_sheet.gd -- <out.png>


class Sheet extends Control:
	func _draw() -> void:
		var ids := ["rifle", "dmr", "shotgun", "pistol", "smg", "sniper", "lmg", "launcher", "crossbow", "grenade", "knife", "mortar", "vehicle"]
		for i in ids.size():
			var r := Rect2(Vector2(20 + (i % 4) * 310, 20 + (i / 4) * 150), Vector2(290, 96))
			draw_rect(r, Color(0.05, 0.06, 0.07, 0.62))
			WeaponIcon.draw(self, ids[i], Rect2(r.position + Vector2(r.size.x - 156, 36), Vector2(144, 54)), Color(1, 1, 1, 0.8))
			draw_string(ThemeDB.fallback_font, r.position + Vector2(10, 22), ids[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			WeaponIcon.draw(self, ids[i], Rect2(r.position + Vector2(10, 40), Vector2(72, 27)), Color(1, 1, 1, 0.45), true)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.45, 0.4, 0.33)
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	var sheet := Sheet.new()
	sheet.size = Vector2(1280, 720)
	root.add_child(sheet)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
