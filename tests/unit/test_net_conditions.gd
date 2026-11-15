extends TestCase
## A bad line for tests (NetConditions): delay, jitter, loss, and no packet after a newer one.


func test_clean_line_passes_everything_in_order() -> void:
	var n := NetConditions.new()
	for i in 5:
		n.offer(10.0, i)
	check(n.due(10.0) == [0, 1, 2, 3, 4], "no delay, no loss: all five at once, in order")
	check(n.held() == 0 and n.lost == 0, "nothing held or lost")


func test_delay_holds_until_its_time() -> void:
	var n := NetConditions.new(0.0, 100.0)
	n.offer(0.0, "a")
	n.offer(16.0, "b")
	check(n.due(99.0).is_empty(), "nothing before 100 ms")
	check(n.due(100.0) == ["a"], "the first at 100 ms")
	check(n.due(116.0) == ["b"] and n.held() == 0, "the second 16 ms later")


func test_loss_share_and_same_seed() -> void:
	var a := NetConditions.new(0.1, 0.0, 0.0, 7)
	var b := NetConditions.new(0.1, 0.0, 0.0, 7)
	for i in 2000:
		a.offer(0.0, i)
		b.offer(0.0, i)
	check(a.lost > 150 and a.lost < 250, "about a tenth of 2000 lost (%d)" % a.lost)
	check(a.due(0.0) == b.due(0.0), "the same seed loses the same packets")
	check(a.offered == 2000 and a.due(0.0).is_empty(), "each packet is given out once")


func test_overtaken_packet_is_dropped() -> void:
	var n := NetConditions.new(0.0, 100.0, 80.0, 3)
	for i in 400:
		n.offer(i * 16.0, i)
	var got: Array = []
	for t in 500:
		got.append_array(n.due(t * 16.0))
	var rising := true
	for i in range(1, got.size()):
		rising = rising and got[i] > got[i - 1]
	check(rising, "never an older packet after a newer one")
	check(n.late > 0 and got.size() + n.late == 400, "the overtaken ones are counted late (%d of 400)" % n.late)


func test_senders_do_not_overtake_each_other() -> void:
	var n := NetConditions.new(0.0, 50.0)
	n.offer(0.0, "a1", NAN, 1)
	n.offer(0.0, "b1", NAN, 2)
	n.offer(0.0, "a2", NAN, 1)
	check(n.due(50.0) == ["a1", "b1", "a2"] and n.late == 0, "two senders' packets all pass")


func test_a_bunch_is_spread_as_it_was_sent() -> void:
	# Packets sent a tick (16 ms) apart, handed over four together (the sender stepped four ticks in
	# a frame). The first bunch teaches the line the two clocks' difference; from then on a bunch
	# comes due a tick apart, its last a full delay after it came.
	var n := NetConditions.new(0.0, 100.0)
	for i in 4:
		n.offer(1000.0, i, 500.0 + i * 16.0)
	check(n.due(1100.0).size() == 4, "the first bunch a delay after it came")
	for i in 4:
		n.offer(1064.0, 4 + i, 564.0 + i * 16.0)
	check(n.due(1115.0).is_empty() and n.due(1116.0) == [4], "the second bunch's first is due as if it had come 48 ms before its last")
	check(n.due(1148.0) == [5, 6] and n.due(1163.0).is_empty() and n.due(1164.0) == [7], "the rest a tick apart, the last a full delay after it came")


func test_blackout_loses_everything_for_its_time() -> void:
	var n := NetConditions.new(0.0, 50.0)
	n.blackout(100.0, 1000.0)
	var got: Array = []
	for i in 100:
		n.offer(i * 16.0, i)
		got.append_array(n.due(i * 16.0))
	got.append_array(n.due(5000.0))
	# (Offered at 0, 16 ... 1584: those from 112 to 1088 fall in it, 62 of them.)
	check(n.lost == 62 and got.size() == 38, "the 62 packets of that second are lost, the other 38 pass (%d, %d)" % [n.lost, got.size()])
	check(got.slice(0, 8) == [0, 1, 2, 3, 4, 5, 6, 69], "those before it and after it, in order (%s)" % [got.slice(0, 8)])
