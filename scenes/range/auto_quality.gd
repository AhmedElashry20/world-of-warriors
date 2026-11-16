class_name AutoQuality
extends Node
## Lowers the graphics tier by itself when a match runs too slowly (Settings.auto_graphics): after
## the first seconds, any 5-second stretch below SLOW fps drops one tier (down to low), saves it and
## tells the player. Measured on the reference Mac in a Cairo team match: low about 57 fps,
## medium about 41 (with other programs running), so the default medium was not smooth there.

const SLOW := 48.0
## On a phone the line is lower: phone shooters run at 30, and with the computer's 48 every phone
## fell to "low" in its first seconds whatever it could do (the owner's: 26 to 38 at low in Riyadh).
const SLOW_PHONE := 24.0
const WINDOW := 5.0


static func slow_fps() -> float:
	return SLOW_PHONE if OS.has_feature("mobile") else SLOW
## Seconds to wait at the start (shaders compiling) and after each change (settling).
const SETTLE := 8.0

var hud: Node
## Save the lowered tier to the player's settings (tests turn it off).
var persist := true
## With automatic lowering off (the player chose a tier) and the match under HINT_FPS for HINT_FOR
## seconds, a hint once a match to lower the graphics or turn the shadows off, as PUBG Mobile
## warns: their choice is not changed.
const HINT_FPS := 25.0
const HINT_FOR := 12.0
var hinted := false
var _slow_t := 0.0
var _wait := SETTLE
var _time := 0.0
var _frames := 0


func _process(dt: float) -> void:
	if not Settings.auto_graphics:
		_hint_when_slow(dt)
		return
	if Settings.graphics <= Quality.LOW:
		return
	if _wait > 0.0:
		_wait -= dt
		return
	_time += dt
	_frames += 1
	if _time < WINDOW:
		return
	var fps := _frames / _time
	_time = 0.0
	_frames = 0
	if fps >= slow_fps():
		return
	Settings.graphics -= 1
	if persist:
		Settings.save_settings()
	Settings.changed.emit()
	_wait = SETTLE
	print("[auto quality] %.0f fps: graphics lowered to %s" % [fps, Quality.NAMES[Settings.graphics]])
	if hud and hud.has_method("message"):
		hud.message(Loc.fmt("range.gfx_lowered", {"tier": tr(Quality.NAMES[Settings.graphics])}))


func _hint_when_slow(dt: float) -> void:
	if hinted:
		return
	if _wait > 0.0:
		_wait -= dt
		return
	_slow_t = slow_for(_slow_t, dt, 1.0 / maxf(dt, 0.0001))
	if _slow_t >= HINT_FOR:
		hinted = true
		var key := "range.slow_hint_shadows" if Settings.shadows else "range.slow_hint"
		print("[auto quality] slow for %.0f s with automatic lowering off: hinted" % _slow_t)
		if hud and hud.has_method("message"):
			hud.message(tr(key))


## How long the frame rate has stayed under HINT_FPS after a frame of `fps` (back to 0 on a fast
## frame-rate window).
static func slow_for(so_far: float, dt: float, fps: float) -> float:
	return so_far + dt if fps < HINT_FPS else maxf(so_far - dt * 2.0, 0.0)
