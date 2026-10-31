extends SceneTree
## A picture of the Living World's talk window with a conversation and a mission offered (for the
## docs and for checking the Arabic layout):  Godot --path . --script res://tools/living_panel_shot.gd -- <out.png> [ar|en]

var _out := ""
var _frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://living_panel.png"
	TranslationServer.set_locale(args[1] if args.size() > 1 else "ar")
	var bg := ColorRect.new()
	bg.color = Color(0.55, 0.47, 0.36)
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	var p := LivingTalkPanel.new()
	root.add_child(p)
	_fill.call_deferred(p)


func _fill(p: LivingTalkPanel) -> void:
	p.open(tr("living.npc.trader_saeed"))
	p.add_line("السلام عليكم، عندك شغل؟", true)
	p.add_line(tr("living.npc.trader_saeed") + ": وعليكم السلام يا ولدي. القافلة اتسرقت امبارح، وعندي لك شغل لو قلبك جامد.", false)
	p.show_card({"id": "living:0f8e2c7a-1b2c-4d5e-8f90-123456789abc", "npc": "trader_saeed", "money": 231, "xp": 120,
		"spec": {"title": "البهارات المسروقة", "brief": "اعرف مين سرق القافلة ورجّع البضاعة.", "steps": [
			{"kind": "talk", "npc": "elder_mansour", "line": "اسأل الشيخ منصور شاف إيه."},
			{"kind": "delivery", "from": "oasis", "to": "village", "line": "رجّع صندوق البهارات من الواحة."},
			{"kind": "talk", "npc": "trader_saeed", "line": "ارجع لي وقول لي مين ورا الموضوع."}]}})
	p.show_abandon(false, false)


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames == 10:
		root.get_texture().get_image().save_png(_out)
		print("saved ", _out)
		return true
	return false
