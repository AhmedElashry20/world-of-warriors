class_name AutoQuality
extends Node
## Lowers the graphics tier by itself when a match runs too slowly (Settings.auto_graphics): after
## the first seconds, any 5-second stretch below SLOW fps drops one tier (down to low), saves it and
## tells the player. Measured on the reference Mac in a Cairo team match: low about 57 fps,
## medium about 41 (with other programs running), so the default medium was not smooth there.

const SLOW := 48.0
const WINDOW := 5.0
## Seconds to wait at the start (shaders compiling) and after each change (settling).
const SETTLE := 8.0

var hud: Node
## Save the lowered tier to the player's settings (tests turn it off).
var persist := true
var _wait := SETTLE
var _time := 0.0
var _frames := 0


func _process(dt: float) -> void:
	if not Settings.auto_graphics or Settings.graphics <= Quality.LOW:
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
	if fps >= SLOW:
		return
	Settings.graphics -= 1
	if persist:
		Settings.save_settings()
	Settings.changed.emit()
	_wait = SETTLE
	print("[auto quality] %.0f fps: graphics lowered to %s" % [fps, Quality.NAMES[Settings.graphics]])
	if hud and hud.has_method("message"):
		hud.message(Loc.fmt("range.gfx_lowered", {"tier": tr(Quality.NAMES[Settings.graphics])}))
