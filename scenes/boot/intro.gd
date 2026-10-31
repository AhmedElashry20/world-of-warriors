extends Control
## The owner's videos, with their sound and a title over their last seconds; a tap, a click or a
## key skips them. GameState.intro_clip picks one:
## - "opening", after the splash: soldiers running into line in the desert and saluting, the
##   game's name;
## - "battle", before a battle royale: the drop from the cargo plane over a desert city, the mode's
##   name; then GameState.after_intro (the match's loading);
## - "tdm" before a team mode, "story" before a story mission, the same way.
## Each is a run of pictures (24 a second) and its sound: this engine plays Theora video only, and
## no Theora encoder was at hand.

const DIR := "res://assets/ui/intro/"
const FPS := 24.0
const CLIPS := {
	"opening": {"frames": DIR + "frames/", "sound": DIR + "intro.ogg", "count": 240, "title": "game.title"},
	"battle": {"frames": DIR + "battle/", "sound": DIR + "battle/battle.ogg", "count": 240, "title": "mode.battle"},
	# Before a team mode: two teams fighting through a mud-brick lane in smoke; before a story
	# mission: a soldier with a radio on a rooftop over an old city at sunset (the owner's videos).
	"tdm": {"frames": DIR + "tdm/", "sound": DIR + "tdm/tdm.ogg", "count": 240, "title": "mode.team"},
	"story": {"frames": DIR + "story/", "sound": DIR + "story/story.ogg", "count": 240, "title": "mode.story"},
	# The war mode's, played from its locked card (a column of armour entering a modern city).
	"war": {"frames": DIR + "war/", "sound": DIR + "war/war.ogg", "count": 240, "title": "mode.war"},
}

var FRAMES := 240
var _clip: Dictionary = CLIPS["opening"]
## The name fades in over the last TITLE_FOR seconds.
const TITLE_FOR := 2.5

var _t := 0.0
var _done := false
var _picture: TextureRect
var _title: Label
var _sound: AudioStreamPlayer
var _shown := -1


func _ready() -> void:
	# (The videos have their own sound.)
	GameState.play_music("")
	_clip = CLIPS.get(GameState.intro_clip, CLIPS["opening"])
	FRAMES = int(_clip["count"])
	theme = UITheme.get_theme()
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	add_child(UIKit.full_rect(bg))
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(_picture))
	add_child(OwnerArt.shade(0.6))
	_title = UIKit.label(String(_clip["title"]), &"Title")
	_title.add_theme_font_size_override("font_size", 60)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_title.add_theme_constant_override("outline_size", 10)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.offset_top = -150
	_title.offset_bottom = -70
	_title.modulate.a = 0.0
	add_child(_title)
	var skip := UIKit.label("intro.skip", &"Caption")
	skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip.offset_left = -220
	skip.offset_top = 18
	skip.offset_right = -24
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# (an outline, as the title's: the pale caption was lost on the desert sky of the opening)
	skip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	skip.add_theme_constant_override("outline_size", 6)
	skip.modulate.a = 0.85
	add_child(skip)
	_sound = AudioStreamPlayer.new()
	_sound.stream = load(String(_clip["sound"]))
	_sound.bus = &"UI" if AudioServer.get_bus_index(&"UI") >= 0 else &"Master"
	add_child(_sound)
	_sound.play()
	_show(0)


func _process(dt: float) -> void:
	if _done:
		return
	_t += dt
	var frame := mini(int(_t * FPS), FRAMES - 1)
	_show(frame)
	_title.modulate.a = clampf((_t - (FRAMES / FPS - TITLE_FOR)) / 1.0, 0.0, 1.0)
	# --wow-intro-shot=<dir>: two moments of it photographed, then on.
	if GameState.cli.has("intro-shot") and (absf(_t - 4.0) < dt * 0.5 or absf(_t - 9.5) < dt * 0.5):
		_shot.call_deferred("%s_%d.png" % [GameState.intro_clip, roundi(_t)])
	if _t >= FRAMES / FPS + 0.6:
		_leave()


func _show(frame: int) -> void:
	if frame == _shown:
		return
	_shown = frame
	var path := String(_clip["frames"]) + "f_%03d.jpg" % (frame + 1)
	if ResourceLoader.exists(path):
		_picture.texture = load(path)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(String(GameState.cli["intro-shot"]).path_join(name))


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_leave()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed():
		_leave()


func _leave() -> void:
	if _done:
		return
	_done = true
	_sound.stop()
	if GameState.cli.has("intro-shot"):
		print("INTRO SHOTS DONE")
		get_tree().quit()
		return
	var then := GameState.after_intro
	GameState.intro_clip = "opening"
	GameState.after_intro = Callable()
	if then.is_valid():
		then.call()
	else:
		GameState.go_to(GameState.MAIN_MENU)
