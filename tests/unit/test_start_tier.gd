extends TestCase
## The tier a device starts on before any choice is saved (Quality.start_tier).


func test_desktops_start_high_unless_they_draw_in_software() -> void:
	check_eq(Quality.start_tier(false, "NVIDIA GeForce RTX 3060", 16.0, 12), Quality.HIGH, "a desktop GPU: High")
	check_eq(Quality.start_tier(false, "llvmpipe (LLVM 15.0.7, 256 bits)", 32.0, 16), Quality.LOW, "software drawing: Low")


func test_phones_start_medium_at_most_and_weak_ones_low() -> void:
	check_eq(Quality.start_tier(true, "Adreno (TM) 740", 12.0, 8), Quality.MEDIUM, "a flagship: Medium, never above")
	check_eq(Quality.start_tier(true, "Mali-G710 MC10", 8.0, 8), Quality.MEDIUM, "Mali-G710: Medium")
	check_eq(Quality.start_tier(true, "Adreno (TM) 610", 4.0, 8), Quality.LOW, "4 GB: Low")
	check_eq(Quality.start_tier(true, "Mali-G57 MC2", 6.0, 8), Quality.LOW, "an entry Mali: Low")
	check_eq(Quality.start_tier(true, "PowerVR Rogue GE8320", 8.0, 8), Quality.LOW, "PowerVR: Low")
	check_eq(Quality.start_tier(true, "Adreno (TM) 660", 8.0, 4), Quality.LOW, "four cores: Low")
	check_eq(Quality.start_tier(true, "Some New GPU", 8.0, 8), Quality.MEDIUM, "an unknown chip with 8 GB: Medium")
	check_eq(Quality.start_tier(true, "Some New GPU", 6.0, 8), Quality.LOW, "an unknown chip with 6 GB: Low")
	check_eq(Quality.start_tier(true, "Adreno (TM) 650", 0.0, 0), Quality.MEDIUM, "memory unknown, a strong chip: Medium")


func test_chip_numbers_read() -> void:
	check(Quality.strong_phone_chip("adreno (tm) 640") and not Quality.strong_phone_chip("adreno (tm) 618"), "Adreno 640 strong, 618 not")
	check(Quality.weak_phone_chip("adreno (tm) 506") and not Quality.weak_phone_chip("adreno (tm) 619"), "Adreno 506 weak, 619 not")
	check(Quality.strong_phone_chip("mali-g78 mp14") and Quality.weak_phone_chip("mali-g52 mc2"), "Mali-G78 strong, G52 weak")


func test_soldier_body_detail_by_tier() -> void:
	# The phone's tiers pick the soldier body's simpler levels sooner (82k triangles up close);
	# the top tiers keep NIMR's own bias, and no tier goes above it.
	check(Quality.body_lod_bias(Quality.LOW) < Quality.body_lod_bias(Quality.MEDIUM), "low simpler than medium")
	check(is_equal_approx(Quality.body_lod_bias(Quality.ULTRA), NimrModel.LOD_BIAS), "the top tier as NIMR's own")
	for level in 4:
		check(Quality.body_lod_bias(level) <= NimrModel.LOD_BIAS + 0.00001, "tier %d not above NIMR's own" % level)
	check(PlaneHold.SITTER_LOD_BIAS < Quality.body_lod_bias(Quality.LOW), "the plane's seated riders simplest of all")


func test_soldiers_lighter_on_the_low_tiers() -> void:
	# The phone's tiers show other soldiers as the far crowd's plain figures sooner, their kit and
	# their shadows only nearer; the top tiers as before; every tier in order low <= medium <= high.
	for level in 3:
		check(Quality.crowd_from(level) <= Quality.crowd_from(level + 1), "crowd from %d in order" % level)
		check(Quality.kit_far(level) <= Quality.kit_far(level + 1), "kit %d in order" % level)
		check(Quality.soldier_shadow_from(level) <= Quality.soldier_shadow_from(level + 1), "shadow %d in order" % level)
	check(Quality.crowd_from(Quality.HIGH) >= (load("res://scenes/range/range.gd").DETAIL_FAR as float), "high draws bodies as far as before")
	check(is_equal_approx(Quality.kit_far(Quality.ULTRA), Quality.KIT_FAR), "ultra's kit as before")
	check(Quality.crowd_from(Quality.LOW) < (load("res://scenes/range/range.gd").DETAIL_FAR as float), "low hands them to the crowd nearer")
	# Kit and shadows never reach past where the body itself goes to the crowd.
	for level in 4:
		check(Quality.kit_far(level) <= Quality.crowd_from(level) or level >= Quality.HIGH, "kit %d within the body's reach" % level)
		check(Quality.soldier_shadow_from(level) <= Quality.crowd_from(level), "shadow %d within the body's reach" % level)


func test_small_gear_only_near_on_the_low_tiers() -> void:
	# A pistol, a magazine, a sight: drawn only near on low and medium; a gun's body, and every
	# tier above medium, as before.
	check(Quality.gear_far(Quality.LOW) > 0.0 and Quality.gear_far(Quality.LOW) <= Quality.gear_far(Quality.MEDIUM), "low nearer than medium")
	check(Quality.gear_far(Quality.LOW) <= Quality.crowd_from(Quality.LOW), "within the body's reach")
	check(Quality.gear_far(Quality.HIGH) == 0.0 and Quality.gear_far(Quality.ULTRA) == 0.0, "high and ultra as before")
	var root := Node3D.new()
	var small := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.03, 0.2, 0.05)
	small.mesh = box
	root.add_child(small)
	var big := MeshInstance3D.new()
	var long_box := BoxMesh.new()
	long_box.size = Vector3(0.06, 0.2, 0.9)
	big.mesh = long_box
	root.add_child(big)
	var nearer := MeshInstance3D.new()
	nearer.mesh = box
	nearer.visibility_range_end = 8.0
	root.add_child(nearer)
	check_eq(SoldierModel.cap_gear(root, 20.0), 2, "the two small parts")
	check(is_equal_approx(small.visibility_range_end, 20.0), "a magazine only near (%.1f)" % small.visibility_range_end)
	check(big.visibility_range_end == 0.0, "the gun's body as before")
	check(is_equal_approx(nearer.visibility_range_end, 8.0), "a nearer range of its own kept")
	check_eq(SoldierModel.cap_gear(root, 0.0), 0, "no cap: nothing changed")
	root.free()


func test_slow_phones_step_the_world_less() -> void:
	check(Quality.catch_up(Quality.LOW) < Quality.catch_up(Quality.MEDIUM) and Quality.catch_up(Quality.HIGH) < 8,
		"fewer catch-up steps a frame than the engine's 8, fewest on low (%d, %d, %d)" % [Quality.catch_up(0), Quality.catch_up(1), Quality.catch_up(2)])
	var rng: GDScript = load("res://scenes/range/range.gd")
	check(rng.world_ticks("host", true, Quality.LOW, false) == 30, "a phone hosting on low: 30 steps a second")
	check(rng.world_ticks("host", true, Quality.MEDIUM, false) == 60, "a phone hosting on medium: 60")
	check(rng.world_ticks("host", false, Quality.LOW, false) == 60, "a computer hosting on low: 60")
	check(rng.world_ticks("server", true, Quality.LOW, false) == 60 and rng.world_ticks("client", true, Quality.LOW, false) == 60,
		"a server, and a client before the host's welcome: 60")
	check(rng.world_ticks("host", false, Quality.HIGH, true) == 30, "perf_off tick30 halves it anywhere")


func test_a_slow_processor_steps_the_world_as_low_on_any_tier() -> void:
	var slow := Quality.CPU_SLOW_USEC + 1
	var rng: GDScript = load("res://scenes/range/range.gd")
	for tier in [Quality.MEDIUM, Quality.HIGH, Quality.ULTRA]:
		check_eq(rng.world_ticks("host", true, tier, false, slow), 30, "slow phone hosting on tier %d: 30 steps a second" % tier)
		check_eq(Quality.catch_up(tier, slow), Quality.catch_up(Quality.LOW), "slow phone on tier %d: Low's catch-up" % tier)
		check_eq(rng.world_ticks("host", true, tier, false, 2300), 60, "fast phone on tier %d: 60" % tier)
		check_eq(Quality.catch_up(tier, 2300), Quality.catch_up(tier), "fast phone: its tier's catch-up")
	check_eq(rng.world_ticks("host", false, Quality.ULTRA, false, 0), 60, "a computer: 60")
	check_eq(Quality.catch_up(Quality.ULTRA, 0), Quality.catch_up(Quality.ULTRA), "a computer: its tier's catch-up")


func test_a_slow_processor_starts_a_phone_on_low() -> void:
	check_eq(Quality.start_tier(true, "Adreno (TM) 650", 12.0, 8, 2300), Quality.MEDIUM, "a fast processor: the chip decides")
	check_eq(Quality.start_tier(true, "Adreno (TM) 740", 12.0, 8, 2300), Quality.ULTRA, "a fast processor and a flagship chip: Ultra")
	check_eq(Quality.start_tier(true, "Adreno (TM) 740", 12.0, 8, Quality.CPU_SLOW_USEC), Quality.LOW, "a slow processor: Low, even with a strong chip")
	check_eq(Quality.start_tier(false, "NVIDIA GeForce RTX 3060", 16.0, 12, 99999), Quality.HIGH, "the desktop is not held by the test")
	var took := Quality.cpu_test(2)
	check(took > 0 and took < 200000, "the processor test runs and takes a measurable time (%d us)" % took)


func test_a_saved_tier_drops_to_low_on_a_slow_phone_left_on_automatic() -> void:
	var was: int = Settings.cpu_test_usec
	Settings.cpu_test_usec = Quality.CPU_SLOW_USEC + 1
	check_eq(Settings.slow_phone_tier(Quality.MEDIUM, true, true), Quality.LOW, "slow phone on automatic: Low")
	check_eq(Settings.slow_phone_tier(Quality.MEDIUM, false, true), Quality.MEDIUM, "a tier the player chose stays")
	check_eq(Settings.slow_phone_tier(Quality.MEDIUM, true, false), Quality.MEDIUM, "not a phone: stays")
	Settings.cpu_test_usec = 1000
	check_eq(Settings.slow_phone_tier(Quality.MEDIUM, true, true), Quality.MEDIUM, "a fast phone keeps its tier")
	Settings.cpu_test_usec = was


func test_a_phone_goes_back_to_automatic_once() -> void:
	check(Settings.back_to_auto(0, true), "a phone saved by an earlier build: back to automatic")
	check(not Settings.back_to_auto(Settings.AUTO_RESET, true), "once only: a choice made after it stays")
	check(not Settings.back_to_auto(0, false), "a computer keeps its choice")


func test_ultra_only_for_flagship_phones_with_a_quick_processor() -> void:
	# "فائقة" on a phone (the owner, Dec 19): the newest chip, 8 GB, eight cores and a processor twice
	# as quick as the slow line; a measured slow processor, or none measured, stays on Medium.
	var quick := Quality.CPU_SLOW_USEC / 2 - 100
	check_eq(Quality.start_tier(true, "Adreno (TM) 750", 12.0, 8, quick), Quality.ULTRA, "Adreno 750, 12 GB, quick: Ultra")
	check_eq(Quality.start_tier(true, "Mali-G720-Immortalis MC12", 12.0, 8, quick), Quality.ULTRA, "Immortalis: Ultra")
	check_eq(Quality.start_tier(true, "Adreno (TM) 750", 12.0, 8, Quality.CPU_SLOW_USEC - 100), Quality.MEDIUM, "not quick enough: Medium")
	check_eq(Quality.start_tier(true, "Adreno (TM) 750", 6.0, 8, quick), Quality.MEDIUM, "6 GB: Medium")
	check_eq(Quality.start_tier(true, "Adreno (TM) 650", 12.0, 8, quick), Quality.MEDIUM, "Adreno 650: Medium")
	check_eq(Quality.start_tier(true, "Mali-G710 MC10", 12.0, 8, quick), Quality.MEDIUM, "Mali-G710: Medium")
	check(Quality.flagship_chip("xclipse 940") and not Quality.flagship_chip("xclipse 530"), "Xclipse 940 flagship, 530 not")


func test_phone_ultra_lighter_than_the_desktop_ultra() -> void:
	# The phone's Ultra: no screen-space effects and no volumetric fog, at most 2 shadow splits.
	var was := Quality.phone_look
	Quality.phone_look = true
	var t := Quality.tier(Quality.ULTRA)
	check(not t.ssao and not t.ssil and not t.sdfgi and not t.vfog and not t.ssr, "no screen-space work on a phone")
	check(int(t.splits) <= 2 and t.glow, "two splits, glow on")
	check(Quality.tier(Quality.HIGH) == Quality.TIERS[Quality.HIGH], "High as before")
	Quality.phone_look = false
	check(Quality.tier(Quality.ULTRA) == Quality.TIERS[Quality.ULTRA], "the desktop's Ultra as before")
	Quality.phone_look = was


func test_ultra_night_changes_only_ultra_at_night_and_puts_it_back() -> void:
	var un = load("res://env/ultra_night.gd")
	var env := Environment.new()
	env.fog_density = 0.002
	env.glow_hdr_threshold = 1.2
	env.glow_intensity = 0.3
	un.apply(env, Quality.HIGH, "night")
	check(is_equal_approx(env.glow_intensity, 0.3), "High at night unchanged")
	un.apply(env, Quality.ULTRA, "noon")
	check(is_equal_approx(env.glow_intensity, 0.3), "Ultra by day unchanged")
	un.apply(env, Quality.ULTRA, "night")
	check(is_equal_approx(env.glow_intensity, un.GLOW_INTENSITY) and env.fog_density > 0.002, "Ultra at night: glow and haze")
	un.apply(env, Quality.ULTRA, "night")
	check(is_equal_approx(env.fog_density, 0.002 * un.FOG_DENSITY_K), "applied twice, not compounded")
	un.apply(env, Quality.MEDIUM, "night")
	check(is_equal_approx(env.glow_intensity, 0.3) and is_equal_approx(env.fog_density, 0.002) and is_equal_approx(env.glow_hdr_threshold, 1.2), "put back")
	check(is_equal_approx(un.road_wet(Quality.ULTRA, "night", 0.1), un.ROAD_WET), "wet streets on Ultra at night")
	check(is_equal_approx(un.road_wet(Quality.HIGH, "night", 0.1), 0.1), "High's own wetness")


func test_phone_ultra_keeps_the_riyadh_grade() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("night", sun)
	var before := env.adjustment_saturation
	var was := Quality.phone_look
	Quality.phone_look = true
	Grade.apply_riyadh(env, "riyadh", "night", Quality.ULTRA)
	check(env.has_meta("riyadh_grade"), "a phone's Ultra graded as High")
	Quality.phone_look = false
	Grade.apply_riyadh(env, "riyadh", "night", Quality.ULTRA)
	check(not env.has_meta("riyadh_grade") and is_equal_approx(env.adjustment_saturation, before), "the computer's Ultra as before")
	Quality.phone_look = was
	sun.free()
