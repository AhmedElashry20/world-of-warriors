extends TestCase
## The reload's steps (ReloadAnim): tactical and empty, the hand's path, the magazine, the bolt and
## when each sound falls.


func _weights_sum(w: Dictionary) -> float:
	var s := 0.0
	for k: String in w:
		s += float(w[k])
	return s


func test_phases_cover_the_reload() -> void:
	for empty in [false, true]:
		var ph: Array = ReloadAnim.phases(empty)
		check_near(float(ph[0][1]), 0.0, "%s: starts at 0" % ("empty" if empty else "tactical"))
		check_near(float(ph[ph.size() - 1][2]), 1.0, "and ends at 1")
		for i in range(1, ph.size()):
			check_near(float(ph[i][1]), float(ph[i - 1][2]), "%s follows %s without a gap" % [ph[i][0], ph[i - 1][0]])
	check(ReloadAnim.phase_at(0.65, true)[0] == "reach" and ReloadAnim.phase_at(0.75, true)[0] == "pull",
		"an empty one works the charging handle after the magazine")
	for p: Array in ReloadAnim.TACTICAL:
		check(not (String(p[0]) in ["reach", "pull", "release"]), "a tactical one does not touch the bolt (%s)" % p[0])


func test_hand_and_magazine_move_smoothly() -> void:
	# Sampled finely, nothing jumps: the hand's weights and the magazine's drop change a little each
	# step (a jump would be a hand or a magazine teleporting on screen).
	for empty in [false, true]:
		var was := ReloadAnim.pose(0.0, empty)
		var worst_hand := 0.0
		var worst_mag := 0.0
		var t := 0.0
		while t <= 1.0:
			var p := ReloadAnim.pose(t, empty)
			check_near(_weights_sum(p["hand"]), 1.0, "the hand's weights add to 1 at %.3f" % t, 1e-4)
			for k: String in ["fore", "mag", "pouch", "handle"]:
				worst_hand = maxf(worst_hand, absf(float(p["hand"][k]) - float(was["hand"][k])))
			if bool(p["mag_shown"]) and bool(was["mag_shown"]) and not bool(p["mag_with_hand"]) and not bool(was["mag_with_hand"]):
				worst_mag = maxf(worst_mag, absf(float(p["mag"]) - float(was["mag"])))
			was = p
			t += 0.002
		var kind := "empty" if empty else "tactical"
		check(worst_hand < 0.06, "%s: the left hand moves smoothly (largest step %.3f)" % [kind, worst_hand])
		check(worst_mag < 0.05, "%s: the magazine moves smoothly (largest step %.3f m)" % [kind, worst_mag])
	# At rest, before and after: hand on the handguard, magazine seated, nothing canted.
	for t in [-1.0, 0.0, 1.0]:
		var p := ReloadAnim.pose(t, true)
		check(float(p["hand"]["fore"]) > 0.99 and absf(float(p["mag"])) < 1e-4 and float(p["tilt"]) < 1e-4,
			"at %.0f: the hand on the handguard, the magazine in, level" % t)


func test_what_each_kind_does() -> void:
	# Tactical: the magazine comes out in the hand (not dropped) and a full one goes in.
	var out := ReloadAnim.pose(0.3, false)
	check(bool(out["mag_shown"]) and float(out["mag"]) > 0.1 and float(out["hand"]["mag"]) > 0.9, "tactical: pulled down in the hand")
	check(float(ReloadAnim.pose(0.45, false)["hand"]["pouch"]) > 0.9, "then the hand at the pouch")
	check(float(ReloadAnim.pose(0.45, false)["tilt"]) > 0.99, "the weapon canted to show the magwell meanwhile")
	# Empty: the spent one falls out of sight; then the bolt is pulled back and let go.
	check(not bool(ReloadAnim.pose(0.235, true)["mag_shown"]), "empty: the spent magazine falls away")
	check(float(ReloadAnim.pose(0.8, true)["handle"]) > 0.99 and float(ReloadAnim.pose(0.8, true)["hand"]["handle"]) > 0.99,
		"the left hand pulls the charging handle all the way back")
	check(float(ReloadAnim.pose(0.86, true)["handle"]) < 0.01, "and lets it run home")


func test_sounds_fall_with_the_steps() -> void:
	# Over a whole reload in frames, each sound once, in order; after a stop, none.
	for empty in [false, true]:
		var heard: Array[String] = []
		var was := -0.001
		for i in 61:
			var t := i / 60.0
			heard.append_array(ReloadAnim.sounds_between(was, t, empty))
			was = t
		var want: Array[String] = []
		want.assign(["mag_out", "mag_in", "bolt"] if empty else ["mag_out", "mag_in"])
		check(heard == want, "%s: %s heard (%s)" % ["empty" if empty else "tactical", want, heard])
	# The click as the magazine seats: at the end of "in".
	check(ReloadAnim.phase_at(0.72, false)[0] == "in", "the click falls while the magazine goes in")
	check(ReloadAnim.phase_at(0.82, true)[0] == "release", "the bolt sounds as it is let go")
