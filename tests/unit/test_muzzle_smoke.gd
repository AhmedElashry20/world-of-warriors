extends TestCase
## The smoke off the muzzle after a shot (Viewmodel.muzzle_smoke). It stood at the muzzle as a
## black ball after every shot (2026-11-27): its material did not keep a particle's size, so the
## particles not born yet (no size, the default colour: opaque black) were drawn at the quad's size
## where the emitter stood, as were all the others whatever their size.


func test_unborn_particles_are_not_drawn() -> void:
	var p := Viewmodel.muzzle_smoke()
	var quad := p.mesh as QuadMesh
	var mat := quad.material as StandardMaterial3D
	check_eq(mat.billboard_mode, BaseMaterial3D.BILLBOARD_PARTICLES, "its puffs face the eye")
	check(mat.billboard_keep_scale, "and keep their size: one not born yet has none, and is not drawn")
	check(mat.vertex_color_use_as_albedo and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "coloured and faded by the particle")
	check(not p.emitting, "made only after a shot (Viewmodel sets it for SMOKE_AFTER)")
	# After a shot's smoke most of its particles are not born: that is when they showed.
	var born := p.amount * Viewmodel.SMOKE_AFTER / p.lifetime
	check(born < p.amount * 0.5, "a shot's smoke is a few of them (%.1f of %d)" % [born, p.amount])
	check(born >= 3.0, "but a wisp, not one puff")
	p.free()


func test_a_puff_swells_and_thins() -> void:
	var p := Viewmodel.muzzle_smoke()
	var size := (p.mesh as QuadMesh).size.x
	var at_birth := size * p.scale_amount_max * p.scale_amount_curve.sample(0.0)
	var at_end := size * p.scale_amount_min * p.scale_amount_curve.sample(1.0)
	check(at_birth < 0.05, "a few centimetres at the muzzle (%.3f m at most)" % at_birth)
	check(at_end > 0.12 and at_end < 0.4, "a hand or two across as it ends (%.3f m at least)" % at_end)
	var ramp := p.color_ramp
	check_near(ramp.sample(0.0).a, 0.0, "clear as it is born", 0.001)
	check_near(ramp.sample(1.0).a, 0.0, "and as it ends (a dead particle keeps its last colour)", 0.001)
	var thickest := 0.0
	for i in 21:
		thickest = maxf(thickest, ramp.sample(i / 20.0).a)
	check(thickest > 0.2 and thickest < 0.6, "thin smoke between (%.2f at its thickest)" % thickest)
	check(ramp.sample(0.2).r > 0.5, "light grey, not dark")
	p.free()


## A phone's plain puffs (Viewmodel._muzzle_puff): sized on their nodes (puff_look), which reaches
## the picture only if their material keeps it. It did not: each was drawn a metre wide.
func test_a_phone_puff_keeps_its_size() -> void:
	var mat := Viewmodel.puff_material()
	check(mat.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED and mat.billboard_keep_scale, "turned to the eye, its size kept")
	check_near(mat.albedo_color.a, 0.0, "clear until it is aged", 0.001)
	check(Viewmodel.puff_look(Viewmodel.PUFF_LIFE * 0.5).x < 0.25, "a puff is a hand or two across, not a metre")
	check(Viewmodel.PUFF_ALPHA > 0.2 and Viewmodel.PUFF_ALPHA < 0.5, "thin smoke")
