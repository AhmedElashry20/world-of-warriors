extends TestCase
## The story's checkpoints of a player with no character (StoryKeep): kept in one line of text, signed
## to a name of its own, and only what a server could have issued.


func test_kept_and_dropped() -> void:
	var key := StoryCheckpoint.load_secret("user://test_keep.key")
	var plan := StoryMission.load_mission("m1_dirah_sunset")
	var text := StoryKeep.named("")
	var id := String(StoryKeep.read(text)["id"])
	check_eq(id.length(), 32, "a name is made")
	check_eq(StoryKeep.named(text), text, "once")
	var cp := StoryCheckpoint.issue(key, id, plan, 2, {"hp": 70.0})
	text = StoryKeep.with(text, plan.id, cp)
	var back := StoryKeep.read(text)
	check_eq(String(back["id"]), id, "the name stays")
	check(StoryCheckpoint.verify(key, id, back["at"].get(plan.id), plan), "the server knows its checkpoint again")
	text = StoryKeep.with(text, plan.id, {})
	check((StoryKeep.read(text)["at"] as Dictionary).is_empty(), "a mission won drops it")
	DirAccess.remove_absolute("user://test_keep.key")


func test_what_is_not_right() -> void:
	for bad: String in ["", "x", "[]", "{\"id\":5}", "{\"id\":\"zz\",\"at\":{\"a\":1}}"]:
		var d := StoryKeep.read(bad)
		check(String(d["id"]).is_empty() and (d["at"] as Dictionary).is_empty(), "nothing from %s" % bad)
	var text := StoryKeep.with("", "a", {"m": "b", "s": 1, "n": 3, "hp": 100, "ar": 0, "al": 0, "sig": "ab".repeat(32)})
	check((StoryKeep.read(text)["at"] as Dictionary).is_empty(), "nor another mission's checkpoint under this one")
