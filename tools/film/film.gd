extends SceneTree
## The opening film's camera ("the night the lights went out", docs/FILM.md): each shot staged in one of
## the game's own cities with its own soldiers, cars and lights, and written out a picture a frame at
## a fixed 24 a second, however long each takes to draw. Nothing in it that the game does not draw.
##   FILM_SHOT=<name>[,<name> in the same city] FILM_OUT=<dir> [FILM_FPS=<n>: fewer pictures a second, for a look] godot --path . \
##     --fixed-fps <the same> --resolution 1920x1080 --script res://tools/film/film.gd -- --wow-host --wow-map=<city> \
##     --wow-match=tdm --wow-time=night --wow-bots=0 --wow-no-capture
## tools/film/shoot.sh runs one shot with its own city; tools/film/cut.py joins them, with the sound.

const Shots := preload("res://tools/film/shots.gd")

var r: Node
var cam: Camera3D
var out := ""
## Pictures a second (24; fewer for a quick look at a shot).
var fps := 24.0


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var s := root.get_node("Settings")
	s.set("auto_graphics", false)
	s.set("graphics", 3)
	s.set("render_scale", 1.0)
	s.set("language", "ar")
	while r == null or r.get("local_player") == null or (r.get("_loading") != null and is_instance_valid(r.get("_loading"))):
		await process_frame
		r = current_scene if current_scene and current_scene.has_method("ping_ms") else null
	for i in 5:
		await process_frame
	(r.get("_hud") as CanvasLayer).visible = false if r.get("_hud") is CanvasLayer else false
	r.get("_hud").set("visible", false)
	for p: Node3D in r.get("players").values():
		p.visible = false
	# The match itself stands still; the city, its effects and the film's own people go on.
	paused = true
	(r.get("map") as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	(r.get("_fx") as Node).process_mode = Node.PROCESS_MODE_ALWAYS
	var set_dressing := Node3D.new()
	set_dressing.name = "Film"
	set_dressing.process_mode = Node.PROCESS_MODE_ALWAYS
	r.add_child(set_dressing)
	cam = Camera3D.new()
	cam.process_mode = Node.PROCESS_MODE_ALWAYS
	set_dressing.add_child(cam)
	var src: Camera3D = r.get("local_player").get("camera")
	cam.far = 700.0
	cam.near = 0.05
	cam.environment = src.environment
	load("res://env/ao_overlay.gd").call("fit", cam, 12)
	cam.make_current()
	out = OS.get_environment("FILM_OUT")
	fps = maxf(1.0, float(OS.get_environment("FILM_FPS"))) if OS.get_environment("FILM_FPS") != "" else 24.0
	for name in OS.get_environment("FILM_SHOT").split(",", false):
		await _shoot(name, set_dressing)
	quit()


func _shoot(name: String, stage: Node3D) -> void:
	for c in stage.get_children():
		if c != cam:
			c.queue_free()
	var shot: RefCounted = Shots.new()
	shot.set("r", r)
	shot.set("cam", cam)
	shot.set("stage", stage)
	shot.set("env", r.get("_env"))
	shot.set("fps", fps)
	shot.call("light_all")
	DirAccess.make_dir_recursive_absolute(out.path_join(name))
	var length: float = await shot.call("set_up", name)
	shot.call("at", 0.0, 0.0)
	for i in 4:
		await process_frame
	var n := roundi(length * fps)
	for f in n:
		shot.call("at", f / fps, 1.0 / fps)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s/%s_%04d.jpg" % [out, name, name, f], 0.96)
	var bangs := FileAccess.open(out.path_join(name).path_join("bangs.json"), FileAccess.WRITE)
	bangs.store_string(JSON.stringify(shot.get("bangs")))
	print("FILM ", name, " ", n, " pictures")
