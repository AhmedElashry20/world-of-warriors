extends TestCase
## A dedicated server's frame-rate cap (Range.server_frame_cap): near its tick, switchable.

var _range: Script = load("res://scenes/range/range.gd")


func test_follows_the_tick_rate() -> void:
	check_eq(_range.server_frame_cap(60, 1.0, ""), 60, "60 Hz tick: 60 frames a second")
	check_eq(_range.server_frame_cap(30, 1.0, ""), 30, "the tick30 rate: 30 frames a second")
	check_eq(_range.server_frame_cap(60, 1.5, ""), 90, "the ratio scales it")
	check_eq(_range.server_frame_cap(45, 1.01, ""), 46, "rounded up: never below the tick")


func test_can_be_turned_off() -> void:
	check_eq(_range.server_frame_cap(60, 0.0, ""), 0, "ratio 0: no cap")
	check_eq(_range.server_frame_cap(60, 1.0, "0"), 0, "--wow-server-fps=0: no cap")
	check_eq(_range.server_frame_cap(60, 1.0, "90"), 90, "--wow-server-fps=90: that rate")
	check_eq(_range.server_frame_cap(60, 0.0, "75"), 75, "the switch wins over the ratio")
	check_eq(_range.server_frame_cap(60, 1.0, "-5"), 0, "a negative rate is no cap")


func test_balance_default_is_on() -> void:
	var cfg := BalanceConfig.new()
	check_eq(cfg.server_frame_cap_ratio, 1.0, "default: one frame a tick")
	var shipped: BalanceConfig = load("res://data/balance.tres")
	check_eq(shipped.server_frame_cap_ratio, 1.0, "the shipped balance holds it")
