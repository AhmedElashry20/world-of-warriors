extends TestCase
## The goggles' picture as the Unreal rules have it (unreal/RulesTests/view_tests.cpp, night_vision):
## the same numbers for the same light.


func test_owned_only_while_carried() -> void:
	var ch := CharacterData.new()
	check(not NightVision.owns(ch), "a new character has none")
	Needs.add_item(ch, NightVision.ITEM, 1)
	check(NightVision.owns(ch), "bought: owned")
	ch.supplies[NightVision.ITEM] = 0
	check(not NightVision.owns(ch), "none left: not owned")


func test_the_picture_for_the_light() -> void:
	var cfg := BalanceConfig.new()
	var moon := NightVision.look(cfg.sun_night_light, cfg)
	check(absf(moon["stops"] - log(cfg.nvg_target_light / cfg.sun_night_light) / log(2.0)) < 1e-9, "under the moon: x10")
	check(moon["grain"] > 0.5 and moon["grain"] <= cfg.nvg_grain_max and moon["wash"] == 0.0, "grainy, no wash")
	var dusk := NightVision.look(0.1, cfg)
	check(absf(dusk["stops"] - 2.0) < 1e-9 and dusk["grain"] > 0.0 and dusk["grain"] < moon["grain"], "a tenth of daylight: two stops, less grain")
	var noon := NightVision.look(1.0, cfg)
	check(absf(noon["stops"]) < 1e-9 and absf(noon["grain"]) < 1e-9 and absf(noon["wash"] - 1.0) < 1e-9, "daylight: no gain, washed out")
	var odd := NightVision.look(NAN, cfg)
	check(is_finite(odd["stops"]) and is_finite(odd["grain"]) and is_finite(odd["wash"]), "no number: sane")
	check(absf(NightVision.look(0.0, cfg)["stops"] - log(cfg.nvg_gain_max) / log(2.0)) < 1e-9, "pitch dark: the most gain")
