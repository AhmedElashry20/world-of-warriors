extends Control
## Between the lobby and a match (as PUBG Mobile's loading screen): the city's picture over the
## whole screen and a thin line along the bottom that fills as the match's scene loads on a worker
## thread (LoadingView); then the match. (The district itself is built once the match starts; the
## screen stays up meanwhile.)

## (Sixteen more on 2026-10-30, the owner: more loading tips; each about something in the game as
## it is: cover, the circle, grenades, healing, the weapons' draw, the map, the houses...)
## (The owner, Dec 14: no "loading" written on it; the picture of the city and a thin line that
## fills. The tips went with the words.)
## The opening's screen stays up at least this long (the lobby loads in a moment on a computer: a
## flash of a picture otherwise).
const START_MIN := 2.0
var _view: LoadingView
var _min_until := 0
var _target := ""
var _done := false


func _ready() -> void:
	GameState.play_music("loading")
	theme = UITheme.get_theme()
	_target = GameState.loading_target if GameState.loading_target != "" else GameState.MAIN_MENU
	var lines: Dictionary = GameState.loading_lines
	var map := String(lines.get("map", ""))
	# A story mission's own picture when it has one ("art"), else the city's; with neither (the game
	# opening), the cities' pictures in turn.
	var art := String(lines.get("art", ""))
	var picture: Variant = LoadingView.slideshow() if map == "" and art == "" else LoadingView.picture_for(map, art)
	_view = LoadingView.make(picture, String(lines.get("place", "")), String(lines.get("mode", "")), lines.get("brief", {}))
	_min_until = Time.get_ticks_msec() + int(START_MIN * 1000.0) if lines.get("start", false) else 0
	add_child(_view)
	ResourceLoader.load_threaded_request(_target)


func _process(_dt: float) -> void:
	if _done:
		return
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(_target, progress)
	if not progress.is_empty():
		_view.progress = maxf(_view.progress, float(progress[0]) * LoadingView.SCENE_SHARE)
	if status == ResourceLoader.THREAD_LOAD_LOADED and Time.get_ticks_msec() < _min_until:
		_view.progress = maxf(_view.progress, LoadingView.SCENE_SHARE)
		return
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_done = true
		# --wow-boot-shots: the screen with its bar, then quit.
		if GameState.cli.has("boot-shots"):
			_view.progress = LoadingView.SCENE_SHARE
			_view.shown = 0.62
			await get_tree().create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			var file := "boot_loading.png" if not GameState.cli.has("boot-map") else "boot_loading_%s.png" % String(GameState.cli["boot-map"])
			get_viewport().get_texture().get_image().save_png(String(GameState.cli["boot-shots"]).path_join(file))
			print("BOOT SHOTS DONE")
			get_tree().quit()
			return
		_view.progress = LoadingView.SCENE_SHARE
		GameState.loading_shown = _view.shown
		var scene := ResourceLoader.load_threaded_get(_target) as PackedScene
		# A frame with the full bar before the match takes the screen.
		(func() -> void: get_tree().change_scene_to_packed(scene)).call_deferred()
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		get_tree().change_scene_to_file(_target)
