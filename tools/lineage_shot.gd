extends Node
## The heirloom's pictures (docs/IDEAS.md 4), nothing saved:
##   godot --path . --resolution 1280x720 -- --wow-lineage-shots=<dir>[,name] [--wow-lang=ar]
## lineage_<name>_before.png: a new warrior's record (the character sheet); _creation.png: the
## creation screen once Rashid (46, 312 kills, the marksman rifle) has retired: his heir's start;
## _after.png: the heir's record, his line and the engraved weapon.

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("lineage-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var cfg: BalanceConfig = GameState.config
	GameState.calendar = GameCalendar.starting(cfg)
	GameState.active_slot = 0
	var attrs := CharacterData.default_attributes(cfg)
	var fresh := CharacterData.create("Hamad", CharacterData.default_appearance(), attrs, cfg, 0)
	GameState.character = fresh
	await _sheet("before")
	var teacher := CharacterData.create("Rashid", CharacterData.default_appearance(), attrs, cfg, 0)
	teacher.birth_day = -46 * cfg.days_per_year
	teacher.last_birthday_age = 46
	teacher.stats["kills"] = 312.0
	teacher.stats["matches"] = 57.0
	teacher.skills["marksmanship"] = 88.0
	teacher.skills["tactics"] = 79.0
	teacher.level = 24
	var rec := Lineage.retire(teacher, cfg, 0, "dmr")
	print("LINEAGE retired: %s" % rec)
	GameState.character = teacher
	GameState.go_to(GameState.CREATION)
	for i in 120:
		await get_tree().process_frame
	await _save("creation")
	var heir := CharacterData.create("Hamad", CharacterData.default_appearance(), attrs, cfg, 0)
	print("LINEAGE inherited: %s; skills %s" % [Lineage.inherit(heir, teacher, cfg, 0), heir.skills])
	GameState.character = heir
	await _sheet("after")
	get_tree().quit()


func _sheet(which: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	get_tree().root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var m := MarginContainer.new()
	m.theme = UITheme.get_theme()
	m.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 40)
	layer.add_child(m)
	m.add_child(CharacterSheet.new())
	for i in 30:
		await get_tree().process_frame
	await _save(which)
	layer.queue_free()


func _save(which: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("lineage_%s_%s.png" % [_name, which]))
	print("LINEAGE shot %s" % which)
