extends TestCase
## The range's bursts (RangeFx): a grenade's blast, a bullet's hit, the dust of a foot. Until
## 2026-11-27 no particle's size reached the picture (their materials turned them to the eye and
## dropped it): a blast's smoke was 36 sheets of 4 m from its first moment to its last, a hit a
## spray of equal discs, and a burst drawn for the first time stood as a black disc.


func test_a_burst_keeps_its_particles_size() -> void:
	var code := RangeFx.BURST_SHADER.code
	check(code.contains("unshaded"), "it takes no light")
	check(code.contains("length(MODEL_MATRIX[0].xyz)"), "keeping a particle's size: one not born yet has none, and is not drawn")
	check(code.contains("INSTANCE_CUSTOM.x"), "each turned its own way")
	check(code.contains("COLOR.a <= 0.004"), "one that shows nothing fills nothing")
	var pictures := {}
	for kind: int in [RangeFx.Burst.SMOKE, RangeFx.Burst.DUST, RangeFx.Burst.FIRE, RangeFx.Burst.GRIT]:
		var mat := RangeFx.burst_material(kind, false) as ShaderMaterial
		check_eq(mat.shader, RangeFx.BURST_SHADER, "one shader for every sheet, compiled once")
		pictures[mat.get_shader_parameter("sheet")] = true
		check((mat.get_shader_parameter("near") as Vector2).x < 0.0, "a small one does not thin near the eye")
	check_eq(pictures.size(), 4, "a picture for each kind")
	# Smoke one can stand in thins as the eye comes up to it, as the smoke grenade's does.
	var near: Vector2 = (RangeFx.burst_material(RangeFx.Burst.SMOKE, true) as ShaderMaterial).get_shader_parameter("near")
	check_near(near.y, SmokeCloud.NEAR_THICK, "a large sheet thins near the eye, over a step", 0.001)
	check(RangeFx.burst_material(RangeFx.Burst.FIRE, false).render_priority > RangeFx.burst_material(RangeFx.Burst.SMOKE, false).render_priority, "the fire burns through its smoke")


## A spark: a streak along its flight, no picture and no more than two triangles.
func test_a_spark_is_a_streak() -> void:
	var m := RangeFx.streak_mesh(0.5)
	check_eq(m, RangeFx.streak_mesh(0.5), "made once")
	check_near(m.get_aabb().size.y, 0.5, "as long as asked", 0.001)
	check_eq((m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 6, "two slivers")
	check_eq((m.surface_get_material(0) as StandardMaterial3D).billboard_mode, BaseMaterial3D.BILLBOARD_DISABLED, "lying along its flight, not to the eye")
	var fx := RangeFx.new()
	var p := CPUParticles3D.new()
	fx._setup_puff(p, 8, 0.3, Color.WHITE, 1.0, 2.0, 0.2, 1.0, RangeFx.Throw.STREAKS)
	check(p.particle_flag_align_y, "turned along its flight")
	fx._setup_puff(p, 8, 0.3, Color.WHITE, 1.0, 2.0, 0.2)
	check(not p.particle_flag_align_y, "and the pool's next use, dust, is not")
	p.free()
	fx.free()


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
		if l[9] == RangeFx.Burst.FIRE:
			check(l[2] * RangeFx.FIRE_BURNS <= 0.5, "fire is gone in half a second (%.2f s)" % (l[2] * RangeFx.FIRE_BURNS))
		elif l[9] == RangeFx.Burst.SMOKE:
			check(l[11] <= 0.3, "smoke and dust are born small (%.2f of their size)" % l[11])
			check(l[3].a >= 0.6, "and thick")
	check_eq(flat, 1, "one layer rolls out along the ground")
	# (22 sheets of 2.6 m, 36 of 4 m and 24 of 2.6 m before: 887 m2, each at its full size from
	# its first moment.)
	check(sheet < 320.0, "%.0f m2 of sheet at its largest" % sheet)
	var low := 0.0
	for l: Array in RangeFx.BLAST_LAYERS:
		if l[9] != RangeFx.Burst.SPARK:
			low += RangeFx.blast_amount(l, Quality.LOW) * float(l[7]) * float(l[7])
		check_eq(RangeFx.blast_amount(l, Quality.MEDIUM), l[1], "all of it from the medium tier up")
	check(low < 0.75 * sheet, "%.0f m2 of it on the low tier" % low)


func test_a_made_burst() -> void:
	var fx := RangeFx.new()
	var smoke: Array = RangeFx.BLAST_LAYERS[1]
	var p: CPUParticles3D = fx._make_burst(smoke[1], smoke[2], smoke[3], smoke[4], smoke[5], smoke[6], smoke[7], smoke[8], smoke[9], smoke[10], smoke[11])
	var quad := p.mesh as QuadMesh
	check_near(quad.size.x, smoke[7], "the sheet is a particle's size at its end", 0.001)
	check_eq((quad.material as ShaderMaterial).shader, RangeFx.BURST_SHADER, "its size kept")
	check(p.extra_cull_margin >= smoke[7], "not left out of the picture while its sheets reach into it")
	check_near(p.scale_amount_curve.sample(0.0), smoke[11], "born small", 0.001)
	check_near(p.color_ramp.sample(0.0).a, 0.0, "clear at its birth (the fire shows first)", 0.001)
	check_near(p.color_ramp.sample(1.0).a, 0.0, "and at its end (a dead particle keeps its last colour)", 0.001)
	check(p.color_ramp.sample(RangeFx.THICK_BY / p.lifetime + 0.001).a > 0.8 * (smoke[3] as Color).a, "thick within a third of a second, after the fire")
	# Thrown out hard, stopped by the air, then free to rise and drift.
	check(p.damping_max >= 20.0 and p.damping_curve != null, "stopped within a third of a second")
	check_near(p.damping_curve.sample(0.5), 0.0, "then free", 0.001)
	check(p.initial_velocity_max * p.initial_velocity_max / (2.0 * p.damping_min) < 4.0, "within 4 m of the blast")
	check(p.angle_max - p.angle_min > 30.0 and p.angle_max <= 45.0, "each puff turned a little its own way, its lit side up")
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
	check(p.scale_amount_max * p.scale_amount_curve.sample(0.0) * RangeFx.STREAK_WIDE < 0.03, "a spark is a sliver (%.3f m wide out of %.2f m)" % [p.scale_amount_max * p.scale_amount_curve.sample(0.0) * RangeFx.STREAK_WIDE, p.scale_amount_max * p.scale_amount_curve.sample(0.0)])
	check(p.scale_amount_curve.sample(1.0) < p.scale_amount_curve.sample(0.0), "burning down")
	check(RangeFx.BLOOD_FRONT_SIZE < RangeFx.BLOOD_EXIT_SIZE and RangeFx.BLOOD_EXIT_SIZE < RangeFx.BLOOD_CLOUD_SIZE, "drops, a mist, a haze")
	check(RangeFx.BLOOD_CLOUD.a < 0.35, "the haze is faint")
	p.free()
	fx.free()


## The drawn sheets: no picture's square shows, nor its neighbour's edge.
func test_no_sheets_square_shows() -> void:
	for sheet: Array in [[RangeFx.FX_SMOKE, 2], [RangeFx.FX_DUST, 2], [RangeFx.FX_FIRE, 4], [RangeFx.FX_CHIPS, 2], [RangeFx.FX_FLASH, 2], [RangeFx.FX_SCORCH, 1]]:
		var img := Image.load_from_file(ProjectSettings.globalize_path((sheet[0] as Texture2D).resource_path))
		var w: int = img.get_width() / int(sheet[1])
		var most := 0.0
		var fullest := 0.0
		for cy in int(sheet[1]):
			for cx in int(sheet[1]):
				var at := Vector2i(cx, cy) * w
				for i in w:
					for px: Vector2i in [Vector2i(i, 0), Vector2i(i, w - 1), Vector2i(0, i), Vector2i(w - 1, i)]:
						most = maxf(most, img.get_pixelv(at + px).a)
				fullest = maxf(fullest, img.get_pixelv(at + Vector2i(w / 2, w / 2)).a)
		check(most < 0.03, "%s: clear along each picture's edge (%.3f)" % [(sheet[0] as Texture2D).resource_path.get_file(), most])
		check(fullest > 0.6, "%s: thick in its middle (%.2f)" % [(sheet[0] as Texture2D).resource_path.get_file(), fullest])


## A billow is lit from above: its upper half is brighter than its lower.
func test_smoke_is_lit_from_above() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(RangeFx.FX_SMOKE.resource_path))
	for k in 4:
		var top := Vector2.ZERO
		var foot := Vector2.ZERO
		for y in range(0, 256, 8):
			for x in range(0, 256, 8):
				var c := img.get_pixel(256 * (k % 2) + x, 256 * int(k * 0.5) + y)
				if y < 128:
					top += Vector2(c.r * c.a, c.a)
				else:
					foot += Vector2(c.r * c.a, c.a)
		check(top.x / top.y > foot.x / foot.y + 0.15, "billow %d: %.2f over %.2f" % [k, top.x / top.y, foot.x / foot.y])


func test_the_night_leaves_smoke_its_own_light() -> void:
	var dust := Color(0.74, 0.65, 0.5, 0.7)
	check_eq(RangeFx.lit(dust, 0.0), dust, "by day its own colour")
	var night := RangeFx.lit(dust, 1.0)
	check(night.get_luminance() < 0.55 * dust.get_luminance() and night.get_luminance() > 0.3 * dust.get_luminance(), "by night a shade, neither pale nor black")
	check_near(night.a, dust.a, "as thick", 0.001)
	check(night.b / dust.b > night.r / dust.r, "moonlit: bluer")
	check_eq(RangeFx.lit(dust, 5.0), night, "no darker than night")
	check_eq(SmokeCloud.tone(0.45), RangeFx.lit(SmokeCloud.GREY, 0.45), "the smoke grenade's cloud by the same light")
