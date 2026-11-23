extends TestCase
## The game's spoken lines in Arabic (VoiceLines; the owner, Nov 23: "الكلام بقا والصوت يكون عربي"):
## every line has its Arabic words and a voice, and a line with a recording is heard, a line without
## one only written.


class FakeSession extends Node:
	signal story_line(who: String, say: String)
	var story_view: StoryMission = null
	var sounds: Array = []

	func ui_sound(n: String, _db: float) -> void:
		sounds.append(n)

	func request_story_begin() -> void:
		pass

	func leave() -> void:
		pass


func test_every_line_has_its_words_and_voice() -> void:
	var lines := VoiceLines.lines()
	var ar: Translation = load("res://localization/strings.ar.translation")
	var speakers: Dictionary = VoiceLines.data()["speakers"]
	var no_words: Array = []
	var no_voice: Array = []
	var story := 0
	var shouts := 0
	for l: Array in lines:
		var words := String(ar.get_message(l[1]))
		if words == "" or words == String(l[1]) or not words.unicode_at(0) >= 0x0600:
			no_words.append(l[1])
		if not speakers.has(l[0]) or not String(speakers[l[0]].get("google", "")).begins_with("ar-XA-"):
			no_voice.append(l[0])
		story += 1 if String(l[1]).begins_with("story.") else 0
		shouts += 1 if String(l[1]).begins_with("voice.") else 0
	check(no_words.is_empty(), "every spoken line has its Arabic words (not: %s)" % [no_words])
	check(no_voice.is_empty(), "and its speaker an Arabic voice (not: %s)" % [no_voice])
	check(story >= 30 and shouts == VoiceLines.data()["callouts"].size() * VoiceLines.data()["soldiers"].size(),
		"the three missions' lines and briefings (%d), every shout in every soldier's voice (%d)" % [story, shouts])
	var voices := {}
	for id in [-7, -1, 0, 1, 2, 3, 4, 1001]:
		voices[VoiceLines.soldier(id)] = true
	check(VoiceLines.soldier(5) == VoiceLines.soldier(5) and voices.size() == 4 and not voices.has(""), "a soldier's voice by their id, the four of them")
	check(VoiceLines.speaker_of("story.who.salem") == "salem" and VoiceLines.stream("salem", "story.no_such_line") == null, "no recording: nothing to play")


func test_a_recorded_line_is_spoken() -> void:
	AudioSetup.ensure()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	var pcm := PackedByteArray()
	pcm.resize(16000 * 2 * 3)
	wav.data = pcm
	VoiceLines.override[VoiceLines.path("salem", "story.m1.l1")] = wav
	VoiceLines.override[VoiceLines.path("soldier_2", VoiceLines.GRENADE)] = wav
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var session := FakeSession.new()
	root.add_child(session)
	var hud := StoryHud.new()
	hud.session = session
	root.add_child(hud)
	# (The tests run before the tree's first frame: nothing added gets its _ready by itself.)
	if not hud.is_node_ready():
		hud._ready()
	session.story_line.emit("story.who.salem", "story.m1.l1")
	check(hud.spoken == 1 and hud._radio.stream == wav and hud._radio.bus == AudioSetup.RADIO, "Salem's line with its recording: said on the radio")
	var shown: Array = hud._shown[0]
	check(float(shown[1]) >= 3.0 + 2.9 and float(shown[1]) - float(shown[2]) > 3.0, "and on screen as long as it is said (%.1f s, the squelch's tail after %.1f s)" % [shown[1], float(shown[1]) - float(shown[2])])
	session.story_line.emit("story.who.rashid", "story.m1.l2")
	check(hud.spoken == 1 and hud._shown.size() == 2 and is_equal_approx(float(hud._shown[1][1]), StoryHud.LINE_TIME), "Rashid's, with none: only written, as before")
	var fx := RangeFx.new()
	root.add_child(fx)
	if not fx.is_node_ready():
		fx._ready()
	check(fx.play_voice("soldier_2", VoiceLines.GRENADE, Vector3(4.0, 1.5, 0.0)) and fx.played.get("voice", 0) == 1, "a soldier's shout with its recording is heard from where they are")
	check(fx.play_voice("soldier_2", VoiceLines.GRENADE, Vector3.ZERO, true) and not fx.play_voice("soldier_1", VoiceLines.KILL, Vector3.ZERO), "one's own too; one with none is not")
	VoiceLines.override.clear()
	hud.free()
	session.free()
	fx.free()
