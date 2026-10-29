extends Node
## Session state: the active character, the in-game clock, and save/load. The world scene asks
## this node for rules (training, aging) instead of changing character data directly, so the
## same entry points can later be routed through an authoritative server.

signal training_applied(activity: String, result: Dictionary)
signal level_up(level: int)
signal birthday(age: int, deltas: Dictionary)
signal saved(ok: bool)
## Short message for the HUD (already translated/formatted).
signal notice(text: String)

const BALANCE_PATH := "res://data/balance.tres"
const MAIN_MENU := "res://scenes/main_menu/main_menu.tscn"
const CREATION := "res://scenes/character_creation/character_creation.tscn"
const WORLD := "res://scenes/world/test_world.tscn"
const RANGE := "res://scenes/range/range.tscn"
const LOADING := "res://scenes/boot/loading.tscn"
const INTRO := "res://scenes/boot/intro.tscn"
## The loading screen's scene to load and its two lines ({"mode", "place"}).
var loading_target := ""
var loading_lines := {}
## The clip the intro scene plays next ("opening", "battle"; see Intro.CLIPS) and what follows it
## (the main menu when empty).
var intro_clip := "opening"
var after_intro: Callable

var cli: Dictionary = {}
var config: BalanceConfig
var items: ItemCatalog
## Persistent world facts (dates picked today, rations taken, campfire contents), saved with the game.
var world_flags: Dictionary = {}
var saves: SaveService
var character: CharacterData
var calendar: GameCalendar
var wind := Wind.new()
var active_slot: int = 0
## Player transform and camera mode restored when the world loads.
var world_state: Dictionary = {}
## Set by the world scene; returns the current world_state for saving.
var world_state_provider: Callable
var time_running: bool = false
var time_scale: float = 1.0
## How the online world starts: {"mode": "server"|"host"|"client", "address", "port", "map"}.
var net_launch: Dictionary = {}
var _autosave_timer: float = 0.0


func _ready() -> void:
	cli = _parse_cli()
	config = load(BALANCE_PATH) as BalanceConfig
	if config == null:
		push_warning("Balance config missing, using defaults")
		config = BalanceConfig.new()
	items = ItemCatalog.load_default()
	saves = SaveService.new(String(cli.get("save-dir", "user://saves")))
	time_scale = clampf(float(cli.get("timescale", "1")), 0.0, 100000.0)
	InputSetup.ensure()
	if cli.has("intro-shot"):
		intro_clip = String(cli.get("intro-clip", "opening"))
		go_to.call_deferred(INTRO)
	if cli.has("creation-shot"):
		add_child.call_deferred(load("res://tools/creation_shot.gd").new())
	if cli.has("menu-shots"):
		var menu_shots: Node = load("res://tools/menu_showcase.gd").new()
		menu_shots.name = "MenuShowcase"
		add_child.call_deferred(menu_shots)
	if cli.has("server") or cli.has("host") or cli.has("join"):
		net_launch = {
			"mode": "server" if cli.has("server") else ("client" if cli.has("join") else "host"),
			"address": String(cli["join"]) if cli.get("join", "1") != "1" else "127.0.0.1",
			"port": int(cli.get("port", "7777")),
			"map": String(cli.get("map", "range")),
		}
		get_tree().change_scene_to_file.call_deferred(RANGE)
		if cli.has("probe"):
			var probe: Node = load("res://tools/range_probe.gd").new()
			probe.name = "RangeProbe"
			add_child.call_deferred(probe)
		if cli.has("hitch"):
			var hitch: Node = load("res://tools/hitch_log.gd").new()
			hitch.name = "HitchLog"
			add_child.call_deferred(hitch)
		if cli.has("town-shots"):
			var shots: Node = load("res://tools/town_showcase.gd").new()
			shots.name = "TownShowcase"
			add_child.call_deferred(shots)
		if cli.has("city-shots"):
			var city_shots: Node = load("res://tools/city_showcase.gd").new()
			city_shots.name = "CityShowcase"
			add_child.call_deferred(city_shots)
		if cli.has("showcase"):
			var show: Node = load("res://tools/range_showcase.gd").new()
			show.name = "RangeShowcase"
			add_child.call_deferred(show)
		if cli.has("fight-shots"):
			var fight: Node = load("res://tools/fight_showcase.gd").new()
			fight.name = "FightShowcase"
			add_child.call_deferred(fight)
		if cli.has("story-play"):
			var play: Node = load("res://tools/story_play.gd").new()
			play.name = "StoryPlay"
			add_child.call_deferred(play)
		if cli.has("street-walk"):
			var walk: Node = load("res://tools/street_walk.gd").new()
			walk.name = "StreetWalk"
			add_child.call_deferred(walk)
		if cli.has("pause-shots"):
			var pause: Node = load("res://tools/pause_shot.gd").new()
			pause.name = "PauseShot"
			add_child.call_deferred(pause)
		if cli.has("metal-check"):
			var metal: Node = load("res://tools/metal_check.gd").new()
			metal.name = "MetalCheck"
			add_child.call_deferred(metal)
		if cli.has("jump-shots"):
			var jump: Node = load("res://tools/jump_shot.gd").new()
			jump.name = "JumpShot"
			add_child.call_deferred(jump)
		if cli.has("use-shots"):
			var use: Node = load("res://tools/use_button_shot.gd").new()
			use.name = "UseShot"
			add_child.call_deferred(use)
		if cli.has("step-check"):
			var steps: Node = load("res://tools/step_check.gd").new()
			steps.name = "StepCheck"
			add_child.call_deferred(steps)
		if cli.has("cost-probe"):
			var cost: Node = load("res://tools/cost_probe.gd").new()
			cost.name = "CostProbe"
			add_child.call_deferred(cost)
		if cli.has("flash-shots"):
			var flash: Node = load("res://tools/flash_shot.gd").new()
			flash.name = "FlashShot"
			add_child.call_deferred(flash)
		if cli.has("hurt-shots"):
			var hurt: Node = load("res://tools/hurt_shot.gd").new()
			hurt.name = "HurtShot"
			add_child.call_deferred(hurt)
		if cli.has("bag-shots"):
			var bag: Node = load("res://tools/backpack_check.gd").new()
			bag.name = "BackpackCheck"
			add_child.call_deferred(bag)
		if cli.has("match-shots"):
			var match_shots: Node = load("res://tools/match_showcase.gd").new()
			match_shots.name = "MatchShowcase"
			add_child.call_deferred(match_shots)
	if cli.has("autoplay"):
		var bot: Node = load("res://tools/autoplay.gd").new()
		bot.name = "Autoplay"
		add_child.call_deferred(bot)


func _process(delta: float) -> void:
	if not time_running or character == null:
		return
	calendar.advance_real(delta, config, time_scale)
	wind.advance(delta)
	character.stats["play_seconds"] = float(character.stats.get("play_seconds", 0.0)) + delta
	_check_birthdays()
	_autosave_timer += delta
	if config.autosave_interval_sec > 0.0 and _autosave_timer >= config.autosave_interval_sec:
		_autosave_timer = 0.0
		save_game()


func start_new_game(ch: CharacterData, slot: int) -> void:
	character = ch
	calendar = GameCalendar.starting(config)
	active_slot = slot
	world_state = {}
	world_flags = {}
	_autosave_timer = 0.0
	save_game()


## Returns "" on success or a localization key describing why loading failed.
func load_game(slot: int) -> String:
	var r := saves.load_slot(slot)
	if not r["ok"]:
		return r["error"]
	var p: Dictionary = r["payload"]
	var cd: Variant = p.get("character")
	var ch: CharacterData = CharacterData.from_dict(cd, config) if cd is Dictionary else null
	if ch == null:
		return "save.err_corrupt"
	character = ch
	calendar = GameCalendar.new()
	var secs: Variant = p.get("calendar_seconds", 0.0)
	calendar.total_seconds = maxf(0.0, float(secs)) if (secs is float or secs is int) else 0.0
	var ws: Variant = p.get("world", {})
	world_state = ws if ws is Dictionary else {}
	var flags: Variant = world_state.get("flags", {})
	world_flags = flags.duplicate(true) if flags is Dictionary else {}
	active_slot = slot
	_autosave_timer = 0.0
	return ""


func save_game() -> bool:
	if character == null or not saves.is_valid_slot(active_slot):
		saved.emit(false)
		return false
	if world_state_provider.is_valid():
		world_state = world_state_provider.call()
	var err := saves.save_slot(active_slot, build_payload())
	saved.emit(err == OK)
	return err == OK


func build_payload() -> Dictionary:
	return {
		"character": character.to_dict(),
		"calendar_seconds": calendar.total_seconds,
		"world": world_state,
		"summary": {
			"name": character.display_name,
			"level": character.level,
			"age": current_age(),
			"proficiency": character.combat_proficiency(),
		},
	}


func train(activity: String, intensity: float = 1.0) -> Dictionary:
	if character == null:
		return {}
	var res := Progression.train(character, activity, intensity, calendar.day(), config)
	if res["levels"] > 0:
		character.add_history(calendar.day(), "history.level_up", {"level": character.level})
		level_up.emit(character.level)
	training_applied.emit(activity, res)
	return res


func notify(text: String) -> void:
	notice.emit(text)


func eat(id: String) -> Dictionary:
	var r := Needs.eat(character, id, items, config)
	if r["ok"]:
		notify(Loc.fmt("toast.ate_sick" if r["sick"] else "toast.ate", {"item": tr(id)}))
	else:
		notify(tr(r["error"]))
	return r


func drink_flask() -> float:
	var ml := Needs.drink_flask(character, config)
	notify(Loc.fmt("toast.drank", {"ml": int(ml)}) if ml > 0.0 else tr("needs.err_flask_empty"))
	return ml


## Sleeps until the next morning. Returns the hours slept, or 0 if the character is not tired.
func sleep_until_morning() -> float:
	var hour := calendar.hour()
	if not Needs.can_sleep(character, hour, config):
		notify(tr("toast.not_tired"))
		return 0.0
	var hours := Needs.hours_until_wake(hour, config)
	calendar.total_seconds += hours * 3600.0
	Needs.sleep(character, hours, config)
	_check_birthdays()
	character.add_history(calendar.day(), "history.slept", {})
	notify(Loc.fmt("toast.slept", {"hours": roundi(hours)}))
	return hours


func today() -> int:
	return calendar.day()


func wind_vector() -> Vector2:
	return wind.vector(config)


func current_age() -> int:
	return character.age_on_day(calendar.day(), config) if character else config.start_age


func _check_birthdays() -> void:
	var age := current_age()
	while character.last_birthday_age < age:
		var next := character.last_birthday_age + 1
		var deltas := Progression.apply_birthday(character, next, config)
		character.add_history(calendar.day(), "history.birthday", {"age": next})
		birthday.emit(next, deltas)


func go_to(scene_path: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)


## To `scene_path` by way of the loading screen, which shows `lines` ({"mode", "place"}).
func go_loading(scene_path: String, lines: Dictionary) -> void:
	loading_target = scene_path
	loading_lines = lines
	go_to(LOADING)


## Accepts user arguments after "--", e.g. `-- --wow-lang=en --wow-autoplay`.
func _parse_cli() -> Dictionary:
	var out := {}
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--wow-"):
			continue
		var body := arg.substr(6)
		var eq := body.find("=")
		if eq == -1:
			out[body] = "1"
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out
