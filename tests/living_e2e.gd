extends SceneTree
## End to end, the test bed's Living World against a running backend (backend/tests/test_godot_living.py
## starts one, with the stand-in model): connect a character, ask a person for work in Arabic, take
## the mission, play every step the way the world does (LivingRun), and read the money the backend
## paid. Prints one line "E2E {json}". Needs WOW_BACKEND_URL, WOW_SERVICE_TOKEN, WOW_ADMIN_TOKEN.

var link: LivingLink


func _initialize() -> void:
	link = LivingLink.new()
	root.add_child(link)
	_run.call_deferred()


func _run() -> void:
	var out := {"ok": false}
	var ch := CharacterData.new()
	ch.id = "e2e-%d" % Time.get_ticks_usec()
	ch.display_name = "Godot Tester"
	out["connected"] = await link.connect_character(ch)
	var before := await link.money()
	# Streamed, as the world talks: the words so far each time, then the checked answer.
	var pieces: Array[String] = []
	var reply := await link.talk_stream("trader_saeed", "عندك شغل لي؟", "ar", {"place": "village"}, LivingWorld.CAN,
		func(words: String) -> void: pieces.append(words))
	out["say"] = reply.get("say", reply.get("error", ""))
	out["streamed"] = pieces.size()
	out["streamed_last"] = pieces[-1] if not pieces.is_empty() else ""
	var card: Variant = reply.get("mission")
	if not card is Dictionary or not LivingRun.valid_card(card):
		print("E2E " + JSON.stringify(out))
		quit(1)
		return
	var run := LivingRun.new()
	out["accepted"] = run.accept(card, 0.0)["result"]
	out["told_accepted"] = await link.mission_state(String(card["id"]), "accepted")
	var played := []
	var last := {}
	while run.active():
		var s := run.now()
		played.append(String(s["kind"]))
		match String(s["kind"]):
			"talk":
				last = run.talked(String(s["npc"]))
			"goto":
				last = run.arrive(String(s["place"]))
			"delivery":
				run.arrive(String(s["from"]))
				last = run.arrive(String(s["to"]))
			_:
				break
		if last.is_empty():
			break
	out["steps"] = played
	out["result"] = last.get("result", "")
	out["told_done"] = await link.mission_state(String(last.get("mission", "")), "done") if last.get("result") == "done" else false
	out["paid"] = (await link.money()) - before
	out["money"] = int(card.get("money", 0))
	out["ok"] = out["result"] == "done" and out["told_done"] and out["paid"] == out["money"] and out["money"] > 0
	print("E2E " + JSON.stringify(out))
	quit(0 if out["ok"] else 1)
