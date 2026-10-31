extends TestCase
## The test bed's LivingRun plays a Living World mission the way the Unreal rules do
## (unreal/RulesTests/living_tests.cpp): steps in order, the deadline, a lost parcel, saving.

const ID := "living:0f8e2c7a-1b2c-4d5e-8f90-123456789abc"


func _card(steps: Array) -> Dictionary:
	return {"id": ID, "npc": "trader_saeed", "money": 165, "xp": 90.0, "spec": {"title": "t", "steps": steps}}


func test_cards() -> void:
	check(LivingRun.valid_card(_card([{"kind": "delivery", "from": "village", "to": "oasis"}])), "a delivery")
	check(not LivingRun.valid_card(_card([{"kind": "delivery", "from": "camp", "to": "camp"}])), "not to itself")
	check(not LivingRun.valid_card(_card([])), "no steps")
	var six := []
	for i in 6:
		six.append({"kind": "goto", "place": "camp"})
	check(not LivingRun.valid_card(_card(six)), "not six")
	check(not LivingRun.valid_card(_card([{"kind": "escort", "escort": "a"}, {"kind": "escort", "escort": "b"}])), "one escort")
	var bad := _card([{"kind": "goto", "place": "camp"}])
	bad["id"] = "living:nope"
	check(not LivingRun.valid_card(bad), "only the backend's ids")


func test_a_whole_story() -> void:
	var r := LivingRun.new()
	var a := r.accept(_card([{"kind": "talk", "npc": "elder_mansour"}, {"kind": "goto", "place": "oasis"},
		{"kind": "delivery", "from": "oasis", "to": "village"}, {"kind": "talk", "npc": "trader_saeed"}]), 10.0)
	check(a["result"] == "accepted" and a["steps"] == 4, "four steps")
	check(is_equal_approx(r.until, 10.0 + 2.0 + 2.0 + 6.0 + 2.0), "the steps' hours added up")
	check(r.target() == "elder_mansour", "to Mansour first")
	check(r.arrive("oasis").is_empty() and r.talked("trader_saeed").is_empty(), "nothing out of order")
	check(r.talked("elder_mansour")["result"] == "step_done" and r.target() == "oasis", "then the oasis")
	check(r.arrive("oasis")["result"] == "step_done" and r.target() == "oasis", "then the parcel at the oasis")
	check(r.arrive("oasis")["result"] == "picked" and r.target() == "village", "taken: to the village")
	check(r.arrive("village")["result"] == "step_done" and r.target() == "trader_saeed", "brought: tell Saeed")
	var done := r.talked("trader_saeed")
	check(done["result"] == "done" and done["mission"] == ID and not r.active(), "done")
	check(r.accept(_card([{"kind": "goto", "place": "camp"}]), 0.0)["result"] == "accepted", "a new one after")
	check(r.accept(_card([{"kind": "goto", "place": "camp"}]), 0.0)["result"] == "busy", "one at a time")


func test_deadline_death_abandon() -> void:
	var r := LivingRun.new()
	r.accept(_card([{"kind": "delivery", "from": "village", "to": "oasis"}]), 100.0)
	check(r.check(105.9).is_empty(), "in time")
	check(r.check(106.1)["result"] == "failed" and not r.active(), "late")
	r.accept(_card([{"kind": "delivery", "from": "village", "to": "oasis"}]), 0.0)
	check(r.lose().is_empty() and r.active(), "no parcel yet: nothing lost")
	r.arrive("village")
	check(r.lose()["key"] == "living.lost", "the parcel lost with the body")
	r.accept(_card([{"kind": "goto", "place": "camp"}]), 0.0)
	check(r.abandon()["result"] == "failed" and r.abandon().is_empty(), "given up once")


func test_save_restore() -> void:
	var r := LivingRun.new()
	r.accept(_card([{"kind": "talk", "npc": "elder_mansour"}, {"kind": "delivery", "from": "camp", "to": "oasis"}]), 5.0)
	r.talked("elder_mansour")
	r.arrive("camp")
	var back := LivingRun.new()
	back.restore(JSON.parse_string(JSON.stringify(r.save())))
	check(back.active() and back.index == 1 and back.picked and back.target() == "oasis" and is_equal_approx(back.until, r.until),
		"the same mission back (through JSON, as saved)")
	var bad := r.save()
	bad["index"] = 5
	back.restore(bad)
	check(not back.active(), "a step past the last restores nothing")
	back.restore({})
	check(not back.active(), "nothing saved: none")
