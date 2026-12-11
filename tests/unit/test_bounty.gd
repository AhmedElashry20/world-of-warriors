extends TestCase
## The wanted hunt (core/match/bounty.gd): STREAK kills in a row make a player wanted, one at a
## time; they are shown every PING_EVERY seconds; falling ends the hunt, and so does lasting
## SURVIVE seconds; leaving the match ends it too.


func test_a_streak_makes_one_wanted() -> void:
	var b := Bounty.new()
	check(not b.on_streak(7, Bounty.STREAK - 1), "one kill short: nobody is wanted")
	check(b.on_streak(7, Bounty.STREAK) and b.wanted == 7 and b.left == Bounty.SURVIVE, "a streak of %d: wanted, the clock full" % Bounty.STREAK)
	check(not b.on_streak(9, Bounty.STREAK + 2) and b.wanted == 7, "one wanted at a time")


func test_shown_every_few_seconds_then_lasted() -> void:
	var b := Bounty.new()
	b.on_streak(7, Bounty.STREAK)
	var pings := 0
	var survived := false
	var t := 0.0
	while t < Bounty.SURVIVE + 1.0:
		var said := b.tick(0.5)
		t += 0.5
		if said == "ping":
			pings += 1
		elif said == "survived":
			survived = true
			check_near(t, Bounty.SURVIVE, "lasted at the full time", 0.51)
			break
	check_eq(pings, int(Bounty.SURVIVE / Bounty.PING_EVERY), "shown every %d s while it lasts" % int(Bounty.PING_EVERY))
	check(survived and b.wanted == 0, "lasted: the hunt is over")
	check(Bounty.SHOWN < Bounty.PING_EVERY, "a showing fades before the next: between them nobody knows")


func test_falling_or_leaving_ends_it() -> void:
	var b := Bounty.new()
	b.on_streak(7, Bounty.STREAK)
	check(not b.on_death(9), "someone else falling changes nothing")
	check(b.on_death(7) and b.wanted == 0 and b.tick(10.0) == "", "the wanted falls: over, no more showings")
	check(b.on_streak(9, Bounty.STREAK), "and the next streak can start a new hunt")
	check(b.leave(9) and b.wanted == 0, "the wanted leaves the match: over")
	check(not b.on_death(0), "nobody wanted: nothing to end")


func test_the_hunt_has_challenges() -> void:
	var cat := Challenges.catalog()
	var events: Array = []
	for kind: String in Challenges.KINDS:
		for def: Dictionary in cat[kind]:
			events.append(def["event"])
	check("bounty_claimed" in events and "bounty_survived" in events, "a challenge for bringing down the wanted and one for lasting")
	check(Challenges.clean_event({"kind": "bounty_survived"}).get("kind", "") == "bounty_survived", "the server's word for it gets through")


## The match's tension (AudioMix.tension): calm by default; being wanted, an operation's last few
## and a close match's last seconds beat; the beat quickens with it and stays quieter than a wound's.
func test_tension() -> void:
	check_eq(AudioMix.tension({}), 0.0, "nothing known: calm")
	var base := {"playing": true, "op": false, "standing": 8, "clock": 300.0, "gap": 2, "limit": 30}
	check_eq(AudioMix.tension(base), 0.0, "mid-match: calm")
	var wanted := base.duplicate()
	wanted["wanted_me"] = true
	check(AudioMix.tension(wanted) > 0.0, "wanted: tense")
	var close := base.duplicate()
	close["clock"] = 10.0
	var far := close.duplicate()
	far["gap"] = 12
	check(AudioMix.tension(close) > 0.5 and AudioMix.tension(far) == 0.0, "the last seconds: tense when close, calm when one side is far ahead")
	var op := {"playing": true, "op": true, "standing": 2, "clock": 100.0, "gap": 0, "limit": 0}
	check_eq(AudioMix.tension(op), 1.0, "an operation down to two: as tense as it gets")
	op["standing"] = 9
	check_eq(AudioMix.tension(op), 0.0, "many still up: calm")
	var stopped := wanted.duplicate()
	stopped["playing"] = false
	check_eq(AudioMix.tension(stopped), 0.0, "not in play: calm")
	var slow := AudioMix.tension_beat(0.3)
	var fast := AudioMix.tension_beat(1.0)
	check(fast["period"] < slow["period"] and fast["db"] > slow["db"], "more tension: faster and louder")
	check(AudioMix.tension_beat(0.0).is_empty(), "calm: no beat")
	check(float(fast["db"]) < float(AudioMix.heartbeat(10.0, true)["db"]), "never as loud as a bad wound")
