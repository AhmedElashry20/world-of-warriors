extends Control
## Between the lobby and a match (as Call of Duty Mobile's and PUBG Mobile's loading screens): the
## mode and the place in large letters, a tip, and a bar that fills as the match's scene loads on
## a worker thread; then the match. (The district itself is built once the match starts; the
## screen stays up meanwhile.)

## (Sixteen more on 2026-10-30, the owner: more loading tips; each about something in the game as
## it is: cover, the circle, grenades, healing, the weapons' draw, the map, the houses...)
const TIPS := ["tip.smoke", "tip.crate", "tip.ammo", "tip.plane", "tip.landmark", "tip.lean", "tip.revive",
	"tip.cover", "tip.zone", "tip.flash", "tip.cook", "tip.bandage", "tip.draw", "tip.head", "tip.prone",
	"tip.gunfire", "tip.houses", "tip.no_combat", "tip.car", "tip.bag", "tip.armour", "tip.uav", "tip.map", "tip.falcon", "tip.haboob", "tip.heirloom", "tip.caravan", "tip.districts", "tip.stars"]
var _bar: ProgressBar
var _target := ""
var _done := false


func _ready() -> void:
	GameState.play_music("loading")
	theme = UITheme.get_theme()
	_target = GameState.loading_target if GameState.loading_target != "" else GameState.MAIN_MENU
	# The owner's picture for it (a story mission's own; else his loading picture), darkened under
	# the letters; the drawn backdrop if it is missing.
	var art := OwnerArt.cover(String(GameState.loading_lines.get("art", OwnerArt.LOADING)))
	if art:
		add_child(art)
		add_child(OwnerArt.shade(0.9))
	else:
		add_child(UIKit.full_rect(MenuBackdrop.new()))
	var m := UIKit.full_rect(UIKit.margin(56, 40))
	add_child(m)
	var col := UIKit.vbox(10)
	m.add_child(col)
	col.add_child(UIKit.spacer())
	var mode := UIKit.label(String(GameState.loading_lines.get("mode", "")), &"Eyebrow", false)
	col.add_child(mode)
	var place := UIKit.label(String(GameState.loading_lines.get("place", "")), &"Title", false)
	place.add_theme_font_size_override("font_size", 48)
	col.add_child(place)
	var tip := UIKit.label(TIPS[randi() % TIPS.size()], &"Caption")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tip)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 10
	_bar.show_percentage = false
	_bar.max_value = 1.0
	col.add_child(_bar)
	ResourceLoader.load_threaded_request(_target)


func _process(_dt: float) -> void:
	if _done:
		return
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(_target, progress)
	if not progress.is_empty():
		_bar.value = maxf(_bar.value, float(progress[0]))
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_done = true
		# --wow-boot-shots: the screen with its bar, then quit.
		if GameState.cli.has("boot-shots"):
			_bar.value = 0.85
			await get_tree().create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(String(GameState.cli["boot-shots"]).path_join("boot_loading.png"))
			print("BOOT SHOTS DONE")
			get_tree().quit()
			return
		_bar.value = 1.0
		var scene := ResourceLoader.load_threaded_get(_target) as PackedScene
		# A frame with the full bar before the match takes the screen.
		(func() -> void: get_tree().change_scene_to_packed(scene)).call_deferred()
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		get_tree().change_scene_to_file(_target)
