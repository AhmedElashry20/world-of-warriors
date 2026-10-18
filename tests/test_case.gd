class_name TestCase
extends RefCounted
## Minimal assertion base for the headless test runner (tests/run_tests.gd).

var failures: PackedStringArray = []
var current := ""


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append("%s: %s" % [current, msg])


func check_eq(a: Variant, b: Variant, msg: String) -> void:
	check(a == b, "%s (expected %s, got %s)" % [msg, str(b), str(a)])


func check_near(a: float, b: float, msg: String, eps: float = 0.0001) -> void:
	check(absf(a - b) <= eps, "%s (expected %.5f, got %.5f)" % [msg, b, a])


func cfg() -> BalanceConfig:
	return BalanceConfig.new()


func make_character(c: BalanceConfig = null) -> CharacterData:
	var conf := c if c else cfg()
	return CharacterData.create("Saif", CharacterData.default_appearance(), CharacterData.default_attributes(conf), conf, 0)
