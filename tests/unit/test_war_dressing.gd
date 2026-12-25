extends TestCase
## The war's dressing (WarDressing: columns of smoke over the horizon, a fire at each one's foot)
## and an airdrop's marker smoke (RangeFx.signal_smoke). Until 2026-11-27 no particle's size
## reached the picture: a column was 70 sheets of 13 m of one width from the fire to its top, a
## flame 3 m all its life, the marker 40 bare red squares.


func test_the_sheets_keep_a_particles_size() -> void:
	var tex := WarDressing._soft_texture()
	for additive: bool in [false, true]:
		var mat := WarDressing._quad(1.0, tex, additive).material as StandardMaterial3D
		check_eq(mat.billboard_mode, BaseMaterial3D.BILLBOARD_PARTICLES, "turned to the eye, each turned its own way")
		check(mat.billboard_keep_scale, "keeping a particle's size: one not born yet has none, and is not drawn")
		check(mat.vertex_color_use_as_albedo, "coloured and faded by the particle")
		check(not mat.disable_fog, "seen through the haze like everything far off")
	check_eq((WarDressing._quad(3.0, tex, true).material as StandardMaterial3D).blend_mode, BaseMaterial3D.BLEND_MODE_ADD, "fire adds its light")


func test_a_column_is_narrow_at_the_fire_and_widens() -> void:
	var grow := WarDressing.puff_growth()
	check_near(grow.sample(0.0), WarDressing.PUFF_BORN, "its width at the fire", 0.001)
	check_near(grow.sample(1.0), 1.0, "its full width at its top", 0.001)
	check(WarDressing.PUFF_SIZE * WarDressing.PUFF_BORN < 6.0, "a fire's width at its foot (%.1f m)" % (WarDressing.PUFF_SIZE * WarDressing.PUFF_BORN))
	var last := 0.0
	var squares := 0.0
	for i in 41:
		var w := grow.sample(i / 40.0)
		check(w >= last - 0.001, "widening all the way (at %.2f)" % (i / 40.0))
		last = w
		squares += pow(WarDressing.PUFF_SIZE * w, 2.0) / 41.0
	# What a column is to blend: its puffs by a puff's mean square (70 of 13 m before: 11830 m2).
	var sheet := WarDressing.PUFFS * squares * 1.03
	check(sheet < 9500.0, "%.0f m2 of sheet a column of strength 1" % sheet)
	check(WarDressing.RISE_SPREAD <= 7.0 and WarDressing.RISE.y / WarDressing.RISE.x < 1.5, "its puffs keep together to the top")
	# By the top a puff has drifted no farther from the column's line than its own width.
	var height := WarDressing.RISE.y * WarDressing.PUFF_LIFE
	check(height * tan(deg_to_rad(WarDressing.RISE_SPREAD)) < WarDressing.PUFF_SIZE * 0.7, "scattered %.1f m at the top, under a puff's width" % (height * tan(deg_to_rad(WarDressing.RISE_SPREAD))))


func test_the_smoke_is_black_over_the_fire_and_thins() -> void:
	var day := WarDressing.smoke_ramp(0.0, false)
	check_near(day.sample(0.0).a, 0.0, "clear at its birth", 0.001)
	check_near(day.sample(1.0).a, 0.0, "clear at its end (a dead particle keeps its last colour)", 0.001)
	check(day.sample(0.05).get_luminance() < 0.1 and day.sample(0.05).a > 0.95, "black and thick over the fire")
	check(day.sample(0.9).get_luminance() > day.sample(0.2).get_luminance(), "greying as it climbs")
	var night := WarDressing.smoke_ramp(1.0, true)
	check_near(night.sample(0.0).a, 0.0, "by night clear at its birth", 0.001)
	check_near(night.sample(1.0).a, 0.0, "and at its end", 0.001)
	check(night.sample(0.9).get_luminance() < 0.6 * day.sample(0.9).get_luminance(), "its top has the night's light only (it stood pale against the sky)")
	# The fire's own light does not reach a sheet that takes none: it is painted on the foot.
	var foot := night.sample(0.04)
	check(foot.r > 2.0 * foot.b and foot.r > 0.25, "its foot is lit by its fire (%s)" % foot)
	check(night.sample(0.2).get_luminance() < 0.1, "and dark above it")
	check(day.sample(0.04).r < 0.1, "not by day")


func test_the_columns_are_built_past_the_fighting() -> void:
	var dressing := WarDressing.new()
	dressing.build(Vector3.ZERO, 180.0, Vector2(-4.6, 2.5), true, 1.0)
	check_eq(dressing.plumes.size(), WarDressing.PLUMES.size(), "a column for each place")
	for i in dressing.plumes.size():
		var plume := dressing.plumes[i]
		var strength: float = WarDressing.PLUMES[i][2]
		check(Vector2(plume.position.x, plume.position.z).length() > 180.0 + 10.0, "column %d stands past the fighting" % i)
		var smoke := plume.get_node("Smoke") as CPUParticles3D
		check_eq(smoke.amount, int(WarDressing.PUFFS * strength), "its puffs by its strength")
		check_near(smoke.scale_amount_min, 0.7 * WarDressing.PUFF_SIZE * strength, "a puff's width at its end, the narrowest", 0.01)
		check_near((smoke.mesh as QuadMesh).size.x, 1.0, "on a sheet of 1 m", 0.001)
		check_near(smoke.preprocess, smoke.lifetime, "standing when the map opens", 0.001)
		check(smoke.gravity.x < 0.0 and smoke.gravity.z > 0.0, "leaning down the wind")
		var fire := plume.get_node("Fire") as CPUParticles3D
		check(fire.scale_amount_curve.sample(1.0) < 0.3, "a flame shrinks as it licks up")
		check(fire.extra_cull_margin >= WarDressing.FLAME_SIZE, "not left out of the picture while its flames reach into it")
	dressing.free()


func test_an_airdrops_smoke_is_smoke() -> void:
	var red := Color(0.85, 0.15, 0.1, 0.55)
	var p := RangeFx.signal_smoke(red, Vector2(3.0, -1.0), 0.0)
	check_eq(p.amount, RangeFx.SIGNAL_PUFFS, "its puffs")
	var mat := (p.mesh as QuadMesh).material as ShaderMaterial
	check(mat.shader == RangeFx.BURST_SHADER and mat.get_shader_parameter("sheet") == RangeFx.FX_SMOKE, "drawn billows sized by the particle (they were bare squares)")
	check((mat.get_shader_parameter("near") as Vector2).y > 0.0, "thinning near the eye: a player stands in it")
	check_near(p.scale_amount_curve.sample(0.0), RangeFx.SIGNAL_BORN, "born half its size: a column from the ground up", 0.001)
	check_near(p.scale_amount_max, 1.3 * RangeFx.SIGNAL_SIZE, "its widest puff at its end", 0.001)
	check_near(p.color_ramp.sample(0.0).a, 0.0, "clear at its birth", 0.001)
	check_near(p.color_ramp.sample(1.0).a, 0.0, "and at its end", 0.001)
	check_near(p.color_ramp.sample(0.06).a, red.a, "thick just over the ground", 0.01)
	check(p.initial_velocity_max / p.initial_velocity_min < 1.6 and p.spread <= 8.0, "rising in one body")
	check_near(p.preprocess, p.lifetime, "standing from the moment it is made", 0.001)
	check(p.gravity.x > 0.0 and p.gravity.z < 0.0 and p.gravity.y > 0.0, "rising and leaning down the wind")
	# A marker has to be found by night too.
	var night := RangeFx.signal_smoke(red, Vector2.ZERO, 1.0)
	var seen := night.color_ramp.sample(0.06)
	var half := RangeFx.lit(red, 0.5)
	check(absf(seen.r - half.r) < 0.002 and absf(seen.g - half.g) < 0.002 and absf(seen.b - half.b) < 0.002, "by night it keeps half the light other smoke loses (%s)" % seen)
	check(seen.r > RangeFx.lit(red, 1.0).r, "brighter than other smoke by night")
	p.free()
	night.free()
