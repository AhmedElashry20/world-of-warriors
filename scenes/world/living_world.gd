class_name LivingWorld
extends Node3D
## The Living World in the test bed's Life world (docs/LIVING_WORLD.md): its people stand at the
## camp, the village and the oasis; Use (E) near one opens the talk window; what they say comes
## from the backend (LivingLink), and a mission they give is played here step by step (LivingRun)
## with the world's own places: delivery (pick the parcel up, hand it over: by walking there), go
## somewhere, talk to someone. The money is the backend's to pay, once, when told it is done.
## This machine is the test bed's game server, so it decides what the backend is told, as the
## Unreal Life mode does (AWowLifeGameMode::LivingSay).

## The people, where they stand (from their home's middle), who they look like (a Rocketbox avatar,
## as the townspeople) and what they wear (Townsfolk.look's dress: thobe, headwear, bisht).
const PEOPLE := [
	{"id": "trader_saeed", "home": "village", "offset": Vector3(3.5, 0, 4.0), "avatar": "male_adult_03",
		"dress": {"robe": Color(0.42, 0.33, 0.25), "head": "ghutra", "bisht": Color(0.22, 0.14, 0.08)}},
	{"id": "elder_mansour", "home": "oasis", "offset": Vector3(-9.0, 0, -2.0), "avatar": "male_adult_05",
		"dress": {"robe": Color(0.86, 0.86, 0.84), "head": "ghutra", "bisht": Color(0.035, 0.03, 0.028)}},
	{"id": "hunter_dhafer", "home": "camp", "offset": Vector3(7.0, 0, 4.0), "avatar": "male_adult_02",
		"dress": {"robe": Color(0.62, 0.57, 0.48), "head": "shemagh"}},
]
## The kinds of steps this world can play (no animals, raiders or caravans here yet).
const CAN := ["delivery", "goto", "talk"]
const TALK_RANGE := 3.5
const ARRIVE_RANGE := 9.0
const COOLDOWN := 2.0
const ABANDON_CONFIRM := 4.0

var link: LivingLink
var run := LivingRun.new()
var panel: LivingTalkPanel
var places: Dictionary = {}       # place id -> Vector3
var people: Dictionary = {}       # person id -> Node3D
var _player: Node3D
var _talking := ""
var _waiting := false
var _last_line := -100.0
var _offer: Dictionary = {}
var _visit := {}                  # a talk step just done: {"npc", "from", "why"}
var _abandon_at := -100.0
var _tick := 0.0
var _hud: Label
var _marker: Label3D
var _connecting := false


## `places`: the world's place ids to their middles; `player`: the body that walks and talks.
func setup(world_places: Dictionary, player: Node3D) -> void:
	places = world_places
	_player = player


func _ready() -> void:
	link = LivingLink.new()
	add_child(link)
	for p: Dictionary in PEOPLE:
		if places.has(p["home"]):
			_place_person(p)
	panel = LivingTalkPanel.new()
	add_child(panel)
	panel.said.connect(_say)
	panel.answered.connect(_answer)
	panel.abandon_pressed.connect(_abandon_pressed)
	panel.closed.connect(func() -> void:
		_talking = ""
		_set_input(true)
		if not GameState.cli.has("no-capture"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	_hud = Label.new()
	_hud.theme = UITheme.get_theme()
	_hud.position = Vector2(20, 150)
	_hud.add_theme_color_override("font_color", Color(1.0, 0.85, 0.45))
	_hud.add_theme_constant_override("outline_size", 6)
	_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	layer.add_child(_hud)
	_marker = Label3D.new()
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.no_depth_test = true
	_marker.font = UITheme.font(true)
	_marker.font_size = 48
	_marker.modulate = Color(1.0, 0.85, 0.35)
	_marker.outline_size = 10
	_marker.visible = false
	add_child(_marker)
	run.restore(GameState.world_flags.get("living", {}))
	_publish()
	_stand_on_ground.call_deferred()


## Each person on the ground under them (the dunes rise and fall).
func _stand_on_ground() -> void:
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for body: Node3D in people.values():
		var q := PhysicsRayQueryParameters3D.create(body.global_position + Vector3(0, 30, 0), body.global_position - Vector3(0, 30, 0))
		var hit := space.intersect_ray(q)
		if hit:
			body.global_position.y = (hit["position"] as Vector3).y


func _place_person(p: Dictionary) -> void:
	var body := Node3D.new()
	body.name = String(p["id"])
	body.position = places[p["home"]] + p["offset"]
	# A real person (a Rocketbox avatar in the townspeople's dress), standing and, when talked to,
	# talking (SoldierModel's civilian actions, stepped here).
	var model := SoldierModel.new()
	model.avatar_name = String(p["avatar"])
	model.female = false
	model.dress = p["dress"]
	model.armed = false
	model.manual_animation = true
	body.add_child(model)
	body.set_meta("model", model)
	var mouth := AudioStreamPlayer3D.new()
	mouth.position.y = 1.6
	mouth.unit_size = 4.0
	body.add_child(mouth)
	body.set_meta("mouth", mouth)
	var tag := Label3D.new()
	tag.text = tr("living.npc." + String(p["id"]))
	tag.font = UITheme.font(true)
	tag.font_size = 40
	tag.outline_size = 8
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position.y = 2.3
	body.add_child(tag)
	var shape := CylinderShape3D.new()
	shape.radius = 1.6
	shape.height = 2.2
	var id := String(p["id"])
	var use := Interactable.make("living:" + id, shape,
		func() -> String: return tr("living.talk_prompt").format({"name": tr("living.npc." + id)}),
		func(_who: Node) -> void: open_talk(id))
	use.position.y = 1.0
	body.add_child(use)
	add_child(body)
	people[id] = body


## Use at a person: a talk step to them is done by coming (they then know who sent the player and
## why), and the window opens.
func open_talk(npc: String) -> void:
	var step := run.now()
	if String(step.get("kind", "")) == "talk" and String(step.get("npc", "")) == npc:
		_visit = {"npc": npc, "from": String(run.card.get("npc", "")), "why": String(step.get("line", ""))}
		_outcome(run.talked(npc))
	_talking = npc
	_set_input(false)
	panel.open(tr("living.npc." + npc))
	panel.show_card(_offer if String(_offer.get("npc", "")) == npc else {})
	_publish()
	if not link.configured():
		panel.add_line(tr("living.err_offline"), false)
	elif not link.connected() and not _connecting:
		_connecting = true
		panel.set_waiting(true)
		var ok := await link.connect_character(GameState.character)
		_connecting = false
		panel.set_waiting(false)
		if not ok:
			panel.add_line(tr("living.npc_busy"), false)


func _say(text: String) -> void:
	if _talking == "" or _waiting:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var person: Node3D = people.get(_talking)
	if person and _player and _player.global_position.distance_to(person.global_position) > TALK_RANGE:
		panel.add_line(tr("living.err_far"), false)
		return
	if now - _last_line < COOLDOWN:
		panel.add_line(tr("living.err_wait"), false)
		return
	_last_line = now
	var npc := _talking
	panel.add_line(text, true)
	_waiting = true
	panel.set_waiting(true)
	var facts := {"place": _home_of(npc), "hour": int(GameState.calendar.hour())}
	if run.active():
		facts["players_mission_step"] = String(run.now().get("kind", ""))
		facts["mission_from"] = String(run.card.get("npc", ""))
		var story := String(run.now().get("line", ""))
		if story != "":
			facts["step_story"] = story.left(120)
	if String(_visit.get("npc", "")) == npc:
		facts["player_sent_by"] = _visit["from"]
		if String(_visit["why"]) != "":
			facts["why_sent"] = String(_visit["why"]).left(120)
		_visit = {}
	# The words show as they are written; the checked answer replaces them at the end.
	var who := tr("living.npc." + npc)
	var reply := await link.talk_stream(npc, text, _language_of(text), facts, CAN, func(words: String) -> void:
		if _talking == npc:
			panel.set_live("%s: %s" % [who, words]))
	_waiting = false
	panel.set_live("")
	panel.set_waiting(false)
	if _talking != npc:
		return  # closed or another person meanwhile
	if reply.has("error"):
		panel.add_line(tr(String(reply["error"])), false)
		return
	var said_text := tr(String(reply.get("say", ""))) if bool(reply.get("canned", false)) else String(reply.get("say", ""))
	panel.add_line("%s: %s" % [tr("living.npc." + npc), said_text], false)
	var m: Variant = reply.get("mission")
	if m is Dictionary and LivingRun.valid_card(m):
		_offer = m
		panel.show_card(m)
	# The line spoken, when the people are voiced (the backend's text-to-speech service).
	var line_id: Variant = reply.get("voice")
	if line_id is String and (line_id as String) != "":
		_speak(npc, await link.voice(line_id))


func _speak(npc: String, audio: PackedByteArray) -> void:
	var body: Node3D = people.get(npc)
	var sound := LivingVoice.stream(audio) if not audio.is_empty() else null
	if body == null or sound == null:
		return
	var mouth: AudioStreamPlayer3D = body.get_meta("mouth")
	mouth.stream = sound
	mouth.play()


func _answer(accept: bool) -> void:
	if _offer.is_empty():
		return
	var card := _offer
	_offer = {}
	panel.show_card({})
	if not accept:
		link.mission_state(String(card["id"]), "failed")
		GameState.notify(tr("living.declined"))
		return
	var o := run.accept(card, _hours())
	if o["result"] != "accepted":
		link.mission_state(String(card["id"]), "failed")
		GameState.notify(tr(String(o["key"])))
		return
	link.mission_state(String(card["id"]), "accepted")
	_outcome(o)


func _abandon_pressed() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _abandon_at > ABANDON_CONFIRM:
		_abandon_at = now
		_publish()
		return
	_abandon_at = -100.0
	_outcome(run.abandon())


## What a step's outcome means: the toast, the backend told when it ends, saved, the HUD.
func _outcome(o: Dictionary) -> void:
	if o.is_empty():
		return
	var key := String(o.get("key", ""))
	if key != "":
		GameState.notify(tr(key).format({"n": int(o.get("got", 0))}))
	var result := String(o.get("result", ""))
	if result in ["done", "failed"]:
		link.mission_state(String(o["mission"]), "done" if result == "done" else "failed")
	_publish()


## The run saved with the world, the HUD's line, the marker and the window's give-up button.
func _publish() -> void:
	GameState.world_flags["living"] = run.save()
	if panel:
		panel.show_abandon(run.active(), Time.get_ticks_msec() / 1000.0 - _abandon_at < ABANDON_CONFIRM)
	if _hud == null:
		return
	if not run.active():
		_hud.text = ""
		_marker.visible = false
		return
	var s := run.now()
	var kind := String(s.get("kind", ""))
	var target := run.target()
	var args := {"place": tr("place." + target), "name": tr("living.npc." + target), "got": run.count,
		"need": int(s.get("count", 1)), "hours": maxi(0, ceili(run.until - _hours()))}
	var key := ("living.hud_deliver" if run.picked else "living.hud_pick") if kind == "delivery" else "living.hud_" + kind
	var line := tr(key).format(args)
	if run.steps().size() > 1:
		line += " (%d/%d)" % [run.index + 1, run.steps().size()]
	_hud.text = line


func _process(dt: float) -> void:
	for id: String in people:
		var body: Node3D = people[id]
		var model: SoldierModel = body.get_meta("model")
		if model and model.is_inside_tree():
			var talking := id == _talking
			model.act(0.0, "talk" if talking else "wait")
			if talking and _player:
				var to := _player.global_position - body.global_position
				body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 4.0))
			model.step_animation(dt)
	_tick -= dt
	if _tick > 0.0 or _player == null:
		return
	_tick = 0.5
	if run.active():
		_outcome(run.check(_hours()))
	if not run.active():
		_marker.visible = false
		return
	# Walking there is arriving (the test bed's places have no job points).
	for id: String in places:
		if _player.global_position.distance_to(places[id]) <= ARRIVE_RANGE:
			_outcome(run.arrive(id))
	_point_marker()


func _point_marker() -> void:
	var target := run.target()
	var at: Variant = null
	if places.has(target):
		at = places[target] + Vector3(0, 6, 0)
	elif people.has(target):
		at = (people[target] as Node3D).global_position + Vector3(0, 3.2, 0)
	if at == null or not run.active():
		_marker.visible = false
		return
	_marker.visible = true
	_marker.global_position = at
	_marker.text = "▼ %d m" % roundi(_player.global_position.distance_to(at))


func _hours() -> float:
	return GameState.calendar.day() * 24.0 + GameState.calendar.hour()


func _home_of(npc: String) -> String:
	for p: Dictionary in PEOPLE:
		if p["id"] == npc:
			return String(p["home"])
	return "unknown"


func _set_input(on: bool) -> void:
	if _player and "input_enabled" in _player:
		_player.set("input_enabled", on)


static func _language_of(text: String) -> String:
	for ch in text:
		var c := ch.unicode_at(0)
		if c >= 0x0600 and c <= 0x06FF:
			return "ar"
	return "en"
