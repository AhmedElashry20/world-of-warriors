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
