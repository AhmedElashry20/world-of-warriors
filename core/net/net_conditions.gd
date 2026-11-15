class_name NetConditions
extends RefCounted
## A bad line, for tests and for trying the game as a far player has it: packets held for a delay
## with jitter, and some lost. Put on a side's incoming unreliable packets (inputs on the server,
## snapshots on a client), so two sides with the same numbers make a round trip of twice the delay.
## Seeded: the same seed loses the same packets.
## As ENet's unreliable ordered channel: a packet that comes after a newer one is thrown away.
## (Unreal has its own, PktLag / PktLagVariance / PktLoss: nothing of this is ported.)

## Share of packets lost, 0 to 1.
var loss := 0.0
## One way, milliseconds: every packet is held this long...
var delay_ms := 0.0
## ... plus or minus up to this much.
var jitter_ms := 0.0

## Counted, for a test's report.
var offered := 0
var lost := 0
var late := 0

var _rng := RandomNumberGenerator.new()
## Held packets: [due (ms), number, payload, source], in the order they were offered.
var _held: Array = []
var _next := 0
## The newest packet given out, by sender.
var _last_out := {}
var _dead_from := INF
var _dead_to := -INF
## The receiver's clock less each sender's, by its quickest packet so far.
var _ahead := {}


func _init(p_loss := 0.0, p_delay_ms := 0.0, p_jitter_ms := 0.0, p_seed := 1) -> void:
	loss = clampf(p_loss, 0.0, 1.0)
	delay_ms = maxf(p_delay_ms, 0.0)
	jitter_ms = maxf(p_jitter_ms, 0.0)
	_rng.seed = p_seed


## A packet arrives at `now_ms`: lost, or held until its time.
## `sent_ms`, when the packet says when it was sent (its tick, on the sender's own clock): it is
## held from then and not from `now_ms`, by the quickest crossing seen so far. A side that steps
## several ticks in one frame (the tests, three sides in one process; a phone that stutters) hands
## over its packets in a bunch: held from their arrival they would all come due together and
## overtake each other, which a real line, spreading them as they were sent, does not do.
## (The quickest crossing is learnt as packets come: the very first bunch is not spread.)
## `source`: who sent it. Each sender has its own clock and its own order (a server's line takes
## every client's packets: one client's packet is never late for another's).
func offer(now_ms: float, payload: Variant, sent_ms := NAN, source := 0) -> void:
	offered += 1
	if not is_nan(sent_ms):
		_ahead[source] = minf(_ahead.get(source, INF), now_ms - sent_ms)
		now_ms = sent_ms + _ahead[source]
	var number := _next
	_next += 1
	if now_ms >= _dead_from and now_ms < _dead_to:
		lost += 1
		return
	if loss > 0.0 and _rng.randf() < loss:
		lost += 1
		return
	var wait := delay_ms
	if jitter_ms > 0.0:
		wait = maxf(wait + _rng.randf_range(-jitter_ms, jitter_ms), 0.0)
	_held.append([now_ms + wait, number, payload, source])


## Nothing passes for `ms` from `now_ms` (a phone changing cell, a lift): every packet whose time
## of arrival falls in it is lost.
func blackout(now_ms: float, ms: float) -> void:
	_dead_from = now_ms
	_dead_to = now_ms + ms


## The packets whose time has come, soonest first; one overtaken by a newer packet is dropped.
func due(now_ms: float) -> Array:
	var ready: Array = []
	var keep: Array = []
	for h: Array in _held:
		if h[0] <= now_ms:
			ready.append(h)
		else:
			keep.append(h)
	_held = keep
	ready.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for h: Array in ready:
		if h[1] < _last_out.get(h[3], -1):
			late += 1
			continue
		_last_out[h[3]] = h[1]
		out.append(h[2])
	return out


func held() -> int:
	return _held.size()
