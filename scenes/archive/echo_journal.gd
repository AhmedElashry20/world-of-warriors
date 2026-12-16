extends RefCounted
## Separate offline side story. Never authorizes paid products.
const PATH := "user://city_echoes.cfg"
const FINAL := 3

static func read(path := PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	var state := {"page":0, "earned":false}
	if cfg.load(path) != OK:
		return state
	var n: Variant = cfg.get_value("echo","page",0)
	if n is int and n >= 0 and n <= FINAL:
		state.page = n
	state.earned = cfg.get_value("echo","earned",false) == true
	return state

static func write(page: int, path := PATH) -> bool:
	if page < 0 or page > FINAL:
		return false
	var cfg := ConfigFile.new()
	cfg.set_value("echo","page",page)
	cfg.set_value("echo","earned",page == FINAL or bool(read(path).earned))
	return cfg.save(path) == OK
