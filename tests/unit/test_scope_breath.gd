extends TestCase
## Holding the breath through a scope: steadier for a while, then a gasp, then the breath back.


func _drift(b: ScopeBreath, seconds: float, scoped: bool, hold: bool) -> float:
	var most := 0.0
	var last := Vector2.ZERO
	var first := true
	var n := int(seconds / 0.02)
	for i in n:
		var off := b.step(0.02, scoped, hold, 0.0)
		if i > n / 2:
			most = maxf(most, off.length())
		last = off
	return most


func test_held_breath_steadies_then_gasps() -> void:
	var b := ScopeBreath.new()
	var rested := _drift(b, 6.0, true, false)
	check(rested > ScopeBreath.SWAY * 0.3, "scoped, the aim drifts")
	var b2 := ScopeBreath.new()
	_drift(b2, 3.0, true, false)
	var held := _drift(b2, 2.0, true, true)
	check(held < rested * 0.5, "held: steadier (%.5f < %.5f)" % [held, rested])
	_drift(b2, 2.6, true, true)
	check(b2.state() == "gasp", "after the breath runs out: a gasp")
	var gasping := _drift(b2, 1.6, true, true)
	check(gasping > rested, "gasping sways wider")
	check(b2.state() == "", "then rested")
	var refill := ScopeBreath.new()
	refill.breath = 0.0
	_drift(refill, 4.0, true, false)
	check(refill.breath > 2.0 and refill.breath <= ScopeBreath.BREATH, "the breath comes back slowly")


func test_no_drift_unscoped() -> void:
	var b := ScopeBreath.new()
	check(_drift(b, 3.0, false, false) < ScopeBreath.SWAY * 0.05, "not scoped: the aim stays")
