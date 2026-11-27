extends TestCase
## The range's bursts (RangeFx): a grenade's blast, a bullet's hit, the dust of a foot. Until
## 2026-11-27 no particle's size reached the picture (their materials turned them to the eye and
## dropped it): a blast's smoke was 36 sheets of 4 m from its first moment to its last, a hit a
## spray of equal discs, and a burst drawn for the first time stood as a black disc.


func test_a_burst_keeps_its_particles_size() -> void:
	for mat: StandardMaterial3D in [RangeFx.burst_material(false, true), RangeFx.burst_material(false, false), RangeFx.burst_material(true, false), RangeFx.puff_material()]:
		check_eq(mat.billboard_mode, BaseMaterial3D.BILLBOARD_PARTICLES, "turned to the eye, each turned its own way")
		check(mat.billboard_keep_scale, "keeping a particle's size: one not born yet has none, and is not drawn")
		check(mat.vertex_color_use_as_albedo, "coloured and faded by the particle")
		check_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "it takes no light")
	check_eq(RangeFx.burst_material(true, false).blend_mode, BaseMaterial3D.BLEND_MODE_ADD, "fire adds its light")
	# Smoke one can stand in thins as the eye comes up to it, as the smoke grenade's does.
	var big := RangeFx.burst_material(false, true)
	check_eq(big.distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA, "a large sheet thins near the eye")
	check_near(big.distance_fade_max_distance, SmokeCloud.NEAR_THICK, "over a step", 0.001)
	check_eq(RangeFx.burst_material(false, false).distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_DISABLED, "a small one does not need to")


func test_a_puff_is_born_small_and_swells() -> void:
	var smoke := RangeFx.swell_curve(0.25, true)
	check_near(smoke.sample(0.0), 0.25, "a quarter of its size at its birth", 0.001)
	check_near(smoke.sample(1.0), 1.0, "its size at its end", 0.001)
	check(smoke.sample(0.08) > 0.65, "most of it within a tenth of its life: it bursts out (%.2f)" % smoke.sample(0.08))
	var last := 0.0
	for i in 21:
		check(smoke.sample(i / 20.0) >= last - 0.001, "never shrinking (at %.2f)" % (i / 20.0))
		last = smoke.sample(i / 20.0)
	var grit := RangeFx.swell_curve(1.0, false)
	check_near(grit.sample(0.0), 1.0, "what is thrown keeps its size", 0.001)
	check_near(grit.sample(0.5), 1.0, "all the way", 0.001)
	# (A curve holds its points to its limit, 1 unless raised: growth meant as 2.2 was 1.)
	var spark := RangeFx.swell_curve(2.5, false)
	check_near(spark.sample(0.0), 2.5, "a spark is born larger", 0.001)
	check_near(spark.sample(1.0), 1.0, "and burns down", 0.001)


func test_a_blast_is_fewer_sheets_born_small() -> void:
	var sheet := 0.0
	var flat := 0
	for l: Array in RangeFx.BLAST_LAYERS:
		check_eq(l.size(), 12, "a layer's twelve numbers")
		var amount: int = l[1]
		var size: float = l[7]
		sheet += amount * size * size
		if l[10] > 0.0:
			flat += 1
		if l[9]:
			check(l[2] <= 0.5, "fire is gone in half a second (%.2f s)" % l[2])
		elif size >= 1.0:
			check(l[11] <= 0.3, "smoke and dust are born small (%.2f of their size)" % l[11])
			check(l[3].a >= 0.6, "and thick")
	check_eq(flat, 1, "one layer rolls out along the ground")
	# (22 sheets of 2.6 m, 36 of 4 m and 24 of 2.6 m before: 887 m2, each at its full size from
	# its first moment.)
	check(sheet < 320.0, "%.0f m2 of sheet at its largest" % sheet)


func test_a_made_burst() -> void:
	var fx := RangeFx.new()
	var smoke: Array = RangeFx.BLAST_LAYERS[1]
	var p: CPUParticles3D = fx._make_burst(smoke[1], smoke[2], smoke[3], smoke[4], smoke[5], smoke[6], smoke[7], smoke[8], smoke[9], smoke[10], smoke[11])
	var quad := p.mesh as QuadMesh
	check_near(quad.size.x, smoke[7], "the sheet is a particle's size at its end", 0.001)
	check((quad.material as StandardMaterial3D).billboard_keep_scale, "its size kept")
	check(p.extra_cull_margin >= smoke[7], "not left out of the picture while its sheets reach into it")
	check_near(p.scale_amount_curve.sample(0.0), smoke[11], "born small", 0.001)
	check_near(p.color_ramp.sample(0.0).a, 0.0, "clear at its birth (the fire shows first)", 0.001)
	check_near(p.color_ramp.sample(1.0).a, 0.0, "and at its end (a dead particle keeps its last colour)", 0.001)
	check(p.color_ramp.sample(RangeFx.THICK_BY / p.lifetime + 0.001).a > 0.8 * (smoke[3] as Color).a, "thick within a fifth of a second")
	# Thrown out hard, stopped by the air, then free to rise and drift.
	check(p.damping_max >= 20.0 and p.damping_curve != null, "stopped within a third of a second")
	check_near(p.damping_curve.sample(0.5), 0.0, "then free", 0.001)
	check(p.initial_velocity_max * p.initial_velocity_max / (2.0 * p.damping_min) < 4.0, "within 4 m of the blast")
	check(p.angle_max - p.angle_min >= 359.0, "each puff turned its own way")
	var ring: Array = RangeFx.BLAST_LAYERS[2]
	var r: CPUParticles3D = fx._make_burst(ring[1], ring[2], ring[3], ring[4], ring[5], ring[6], ring[7], ring[8], ring[9], ring[10], ring[11])
	# (Thrown up, the engine's flattened spread is a fan in one upright plane.)
	check_near(r.direction.y, 0.0, "the ring is thrown along the ground", 0.001)
	check_near(r.spread, 180.0, "all round", 0.001)
	check(r.flatness > 0.8, "and kept flat")
	var fire: Array = RangeFx.BLAST_LAYERS[0]
	var f: CPUParticles3D = fx._make_burst(fire[1], fire[2], fire[3], fire[4], fire[5], fire[6], fire[7], fire[8], fire[9], fire[10], fire[11])
	check(f.color_ramp.sample(0.0).a > 0.5, "the fire is there from the first moment")
	check_near(f.color_ramp.sample(1.0).a, 0.0, "and gone at its end", 0.001)
	p.free()
	r.free()
	f.free()
	fx.free()


func test_a_hit_is_sized_by_the_particle() -> void:
	var fx := RangeFx.new()
	var p := CPUParticles3D.new()
	fx._setup_puff(p, 12, 0.6, Color(0.6, 0.5, 0.4, 0.8), 1.2, 3.4, 0.3, 0.25)
	check_near(p.scale_amount_min, 0.18, "a blot's width at its end, the smallest", 0.001)
	check_near(p.scale_amount_max, 0.42, "and the largest", 0.001)
	check_near(p.scale_amount_curve.sample(0.0), 0.25, "born a quarter of that: dust swells as it thins", 0.001)
	check_near(p.color_ramp.sample(1.0).a, 0.0, "clear at its end", 0.001)
	fx._setup_puff(p, 10, 0.16, Color(1.0, 0.8, 0.4), 3.0, 8.0, RangeFx.SPARK_SIZE, 2.5)
	check(p.scale_amount_max * p.scale_amount_curve.sample(0.0) < 0.08, "a spark is a speck (%.3f m at its birth)" % (p.scale_amount_max * p.scale_amount_curve.sample(0.0)))
	check(p.scale_amount_curve.sample(1.0) < p.scale_amount_curve.sample(0.0), "burning down")
	check(RangeFx.BLOOD_FRONT_SIZE < RangeFx.BLOOD_EXIT_SIZE and RangeFx.BLOOD_EXIT_SIZE < RangeFx.BLOOD_CLOUD_SIZE, "drops, a mist, a haze")
	check(RangeFx.BLOOD_CLOUD.a < 0.35, "the haze is faint")
	p.free()
	fx.free()


## A lumpy blot, soft to its edge: no sheet's square shows.
func test_the_smoke_texture_has_no_edge() -> void:
	var img := RangeFx._billow_texture().get_image()
	var w := img.get_width()
	var most := 0.0
	for i in w:
		for px: Vector2i in [Vector2i(i, 0), Vector2i(i, w - 1), Vector2i(0, i), Vector2i(w - 1, i)]:
			most = maxf(most, img.get_pixelv(px).a)
	check_near(most, 0.0, "clear all along the sheet's edge", 0.01)
	check(img.get_pixel(w / 2, w / 2).a > 0.95, "thick in its middle")
	# Not a disc: its edge is nearer on one side than on another.
	var reach: Array[int] = []
	for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := 0
		while img.get_pixelv(Vector2i(w / 2, w / 2) + dir * (n + 1)).a > 0.5 and n < w / 2 - 2:
			n += 1
		reach.append(n)
	check(reach.max() - reach.min() >= 2, "lumpy (%s)" % str(reach))


func test_the_night_leaves_smoke_its_own_light() -> void:
	var dust := Color(0.74, 0.65, 0.5, 0.7)
	check_eq(RangeFx.lit(dust, 0.0), dust, "by day its own colour")
	var night := RangeFx.lit(dust, 1.0)
	check(night.get_luminance() < 0.55 * dust.get_luminance() and night.get_luminance() > 0.3 * dust.get_luminance(), "by night a shade, neither pale nor black")
	check_near(night.a, dust.a, "as thick", 0.001)
	check(night.b / dust.b > night.r / dust.r, "moonlit: bluer")
	check_eq(RangeFx.lit(dust, 5.0), night, "no darker than night")
	check_eq(SmokeCloud.tone(0.45), RangeFx.lit(SmokeCloud.GREY, 0.45), "the smoke grenade's cloud by the same light")
