extends Node
## A soldier standing in the street, close up, for a before/after look at the skin, cloth and gear:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-kit-shots=<dir>[,name[,outfit[,bare]]]
## `outfit` one of Outfits.SETS (worn as the wardrobe would put it on) or of Outfits.BODIES; `bare` without the helmet and
## the vest (as before any are picked up).
## kit_<name>_front.png (three-quarter front, whole body), kit_<name>_back.png (three-quarter back),
## kit_<name>_face.png (head and shoulders), kit_<name>_chest.png (vest, pouches, gloves).

const SPOT := Vector3(-178.9, 0.0, -166.6)
## Camera offset from the feet, the point looked at (from the feet) and the field of view.
const VIEWS := {
	"front": [Vector3(-1.6, 1.3, 2.6), Vector3(0, 1.0, 0), 38.0],
	"back": [Vector3(1.8, 1.5, -2.4), Vector3(0, 1.0, 0), 38.0],
	"face": [Vector3(-0.35, 1.68, 0.9), Vector3(0, 1.6, 0), 30.0],
	"chest": [Vector3(-0.5, 1.35, 1.1), Vector3(0, 1.2, 0), 36.0],
}

var _dir := ""
var _name := "now"
var _set := ""
var _bare := false


func _ready() -> void:
	var arg := String(GameState.cli.get("kit-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	if arg.size() > 2:
		_set = arg[2]
	_bare = arg.size() > 3 and arg[3] == "bare"
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	if _set != "":
		# (A civilian body, Outfits.BODIES, by its top's name.)
		me.set_outfit(Outfits.clean({"top": _set}) if Outfits.BODIES.has(_set) else Outfits.of_set(_set))
	if _bare:
		var sm: Node = me.get("_soldier")
		NimrModel.set_kit(sm.nimr, -1, 0, 0)
		sm.call("_dress_outfit")
	me.global_position = SPOT + Vector3(0, 0.1, 0)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = deg_to_rad(-133.0)
		return f
	var cam := Camera3D.new()
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	await get_tree().create_timer(3.0).timeout
	var yaw := me.global_rotation.y
	for v: String in VIEWS:
		var at: Array = VIEWS[v]
		var base := me.global_position
		cam.fov = at[2]
		cam.global_position = base + (at[0] as Vector3).rotated(Vector3.UP, yaw)
		cam.look_at(base + (at[1] as Vector3))
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("kit_%s_%s.png" % [_name, v]))
	var rs := RenderingServer
	print("KIT draws %d prims %d" % [rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("KIT DONE")
	get_tree().quit()
