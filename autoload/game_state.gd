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
## The squad boarding the plane, between the lobby's Start and the loading screen of a battle
## (the owner, Dec 14: "the lobby, then a moment of them boarding the plane, then the loading, then
## them jumping"). Built by the lead; until it is there, Start goes straight to the loading screen.
## Its scene calls finish_boarding() when it is over; a Skip button (BoardingSkip) is put over it.
const BOARDING := "res://scenes/boarding/boarding.tscn"
## The lead's boarding scene as a script (Dec 14 plan): `start(squad: Array)`, signal `finished`.
const BOARDING_SCENE_TSCN := "res://scenes/range/boarding_scene.tscn"
const BOARDING_SCRIPT := "res://scenes/range/boarding_scene.gd"
## Where the boarding goes on to: {"target": scene, "lines": the loading screen's lines}.
var boarding_next := {}
var _boarding_skip: CanvasLayer
## The loading screen's scene to load and its two lines ({"mode", "place"}).
var loading_target := ""
var loading_lines := {}
## How far the loading line had filled when the match took over (its own screen goes on from there).
var loading_shown := 0.0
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


## The game's music, on the Music bus, fading from one track to the next: "menu" (the lobby), a
## playlist of LOBBY_TRACKS in turn (the owner: one short track looping in the lobby wears thin);
## "loading" and "plane" (the ride before a battle royale's drop) each one track looped; "" none.
## The owner's CC0 download: yd's "War on Water" tracks, Alexander Ehlers's orchestral pack,
## HaelDB's loading loop, cynicmusic's "Battle Theme A". No music in the fighting itself (PUBG's):
## steps and shots must be heard.
const MUSIC := {"loading": "res://assets/audio/music/loading.ogg", "plane": "res://assets/audio/music/plane.ogg"}
const LOBBY_TRACKS := ["res://assets/audio/music/lobby_1.mp3", "res://assets/audio/music/lobby_2.mp3",
	"res://assets/audio/music/lobby_3.mp3", "res://assets/audio/music/lobby_4.mp3", "res://assets/audio/music/lobby_5.mp3",
	"res://assets/audio/music/lobby_6.mp3", "res://assets/audio/music/lobby_7.mp3"]
## The lobby's next track (kept: back from a match it goes on where it was).
var lobby_next := 0
var music_track := ""
var _music: AudioStreamPlayer
var _ui: Array[AudioStreamPlayer] = []
var _ui_i := 0


func play_music(track: String) -> void:
	if track == music_track or cli.has("no-music"):
		return
	music_track = track
	if _music == null:
		_music = AudioStreamPlayer.new()
		_music.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
		add_child(_music)
		_music.finished.connect(_next_lobby_track)
	var tw := create_tween()
	if _music.playing:
		tw.tween_property(_music, "volume_db", -40.0, 0.6)
	tw.tween_callback(func() -> void:
		_music.stop()
		if track == "menu":
			_next_lobby_track()
			return
		if MUSIC.has(track) and ResourceLoader.exists(MUSIC[track]):
			var s: AudioStream = load(MUSIC[track])
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			_music.stream = s
			_music.volume_db = -40.0
			_music.play()
			create_tween().tween_property(_music, "volume_db", 0.0, 0.8))


## The lobby's next track, played once; when it ends (and the lobby's music is still wanted), the
## one after.
func _next_lobby_track() -> void:
	if music_track != "menu":
		return
	var path: String = LOBBY_TRACKS[lobby_next % LOBBY_TRACKS.size()]
	lobby_next = (lobby_next + 1) % LOBBY_TRACKS.size()
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = false
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", 0.0, 0.8)


## A menu sound on the UI bus: "click", "confirm", "back", "toggle" (assets/audio/ui).
func ui_sound(name: String) -> void:
	var path := "res://assets/audio/ui/%s.ogg" % name
	if not ResourceLoader.exists(path):
		return
	if _ui.is_empty():
		for i in 3:
			var p := AudioStreamPlayer.new()
			p.bus = &"UI" if AudioServer.get_bus_index(&"UI") >= 0 else &"Master"
			p.volume_db = -6.0
			add_child(p)
			_ui.append(p)
	var p := _ui[_ui_i]
	_ui_i = (_ui_i + 1) % _ui.size()
	p.stream = load(path)
	p.play()


## The start-up switches (--wow-...) a released game reads: a server's, hosting and joining, the
## language and the saves' folder. Every other one is a development build's (probes, pictures, a
## faster clock, the other players not drawn): on a computer a player types what they like.
const RELEASED_CLI := ["server", "host", "join", "port", "map", "match", "team-size", "op-lobby", "server-fps", "time", "lang", "save-dir"]


static func released_cli(all: Dictionary) -> Dictionary:
	var out := {}
	for key: String in all:
		if key in RELEASED_CLI:
			out[key] = all[key]
	return out


func _ready() -> void:
	cli = _parse_cli()
	if not cli.has("server"):
		ProblemReport.start()
	if not OS.is_debug_build():
		cli = released_cli(cli)
	# (--wow-phone-look: the phones' own tiers on this computer, for measuring them here: Quality.)
	Quality.phone_look = cli.has("phone-look")
	config = load(BALANCE_PATH) as BalanceConfig
	if config == null:
		push_warning("Balance config missing, using defaults")
		config = BalanceConfig.new()
	items = ItemCatalog.load_default()
	saves = SaveService.new(String(cli.get("save-dir", "user://saves")))
	time_scale = clampf(float(cli.get("timescale", "1")), 0.0, 100000.0)
	InputSetup.ensure()
	# Text drawn outside a themed Control (HUD draw_string, 3D labels) used Godot's built-in font,
	# which has no Arabic: on a phone with no system font to borrow from, that read as boxes.
	ThemeDB.fallback_font = UITheme.font()
	# Every list that scrolls follows the finger (the owner, Dec 12: "any place that scrolls, by
	# hand, not only by the bar at the side").
	get_tree().node_added.connect(_on_node_added)
	if cli.has("intro-shot"):
		intro_clip = String(cli.get("intro-clip", "opening"))
		go_to.call_deferred(INTRO)
	if cli.has("creation-shot"):
		add_child.call_deferred(load("res://tools/creation_shot.gd").new())
	if cli.has("lineage-shots"):
		var ln: Node = load("res://tools/lineage_shot.gd").new()
		ln.name = "LineageShot"
		add_child.call_deferred(ln)
	if cli.has("tutorial-shots"):
		var tut: Node = load("res://tools/tutorial_shot.gd").new()
		tut.name = "TutorialShot"
		add_child.call_deferred(tut)
	if cli.has("ui-part-cost"):
		var part_cost: Node = load("res://tools/ui_part_cost.gd").new()
		part_cost.name = "UiPartCost"
		add_child.call_deferred(part_cost)
	if cli.has("bake-icons"):
		var bake: Node = load("res://tools/ui/bake_round_icons.gd").new()
		bake.name = "BakeRoundIcons"
		add_child.call_deferred(bake)
	if cli.has("menu-shots"):
		var menu_shots: Node = load("res://tools/menu_showcase.gd").new()
		menu_shots.name = "MenuShowcase"
		add_child.call_deferred(menu_shots)
	if cli.has("boarding-shots"):
		var boarding_shot: Node = load("res://tools/boarding_shot.gd").new()
		boarding_shot.name = "BoardingShot"
		add_child.call_deferred(boarding_shot)
	if cli.has("lobby-idle-shots"):
		var lobby_shot: Node = load("res://tools/lobby_idle_shot.gd").new()
		lobby_shot.name = "LobbyIdleShot"
		add_child.call_deferred(lobby_shot)
	if cli.has("board-shots"):
		var board_shot: Node = load("res://tools/board_shot.gd").new()
		board_shot.name = "BoardShot"
		add_child.call_deferred(board_shot)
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
		if cli.has("light-probe"):
			var light_probe: Node = load("res://tools/light_probe.gd").new()
			light_probe.name = "LightProbe"
			add_child.call_deferred(light_probe)
		if cli.has("spot-shots"):
			var spots: Node = load("res://tools/spot_shots.gd").new()
			spots.name = "SpotShots"
			add_child.call_deferred(spots)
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
		if cli.has("technical-shots"):
			var tech_shot: Node = load("res://tools/technical_shot.gd").new()
			tech_shot.name = "TechnicalShot"
			add_child.call_deferred(tech_shot)
		if cli.has("sidewalk-shots"):
			var walk_shot: Node = load("res://tools/sidewalk_shot.gd").new()
			walk_shot.name = "SidewalkShot"
			add_child.call_deferred(walk_shot)
		if cli.has("jump-shots"):
			var jump: Node = load("res://tools/jump_shot.gd").new()
			jump.name = "JumpShot"
			add_child.call_deferred(jump)
		if cli.has("hit-shots"):
			var hit_shot: Node = load("res://tools/hit_shot.gd").new()
			hit_shot.name = "HitShot"
			add_child.call_deferred(hit_shot)
		if cli.has("roll-shots"):
			var roll_shot: Node = load("res://tools/roll_shot.gd").new()
			roll_shot.name = "RollShot"
			add_child.call_deferred(roll_shot)
		if cli.has("vault-shots"):
			var vault_shot: Node = load("res://tools/vault_shot.gd").new()
			vault_shot.name = "VaultShot"
			add_child.call_deferred(vault_shot)
		if cli.has("death-shots"):
			var death_shot: Node = load("res://tools/death_shot.gd").new()
			death_shot.name = "DeathShot"
			add_child.call_deferred(death_shot)
		if cli.has("knocked-shots"):
			var knocked_shot: Node = load("res://tools/knocked_shot.gd").new()
			knocked_shot.name = "KnockedShot"
			add_child.call_deferred(knocked_shot)
		if cli.has("swim-shots"):
			var swim_shot: Node = load("res://tools/swim_shot.gd").new()
			swim_shot.name = "SwimShot"
			add_child.call_deferred(swim_shot)
		if cli.has("fists-shots"):
			var fists_shot: Node = load("res://tools/fists_shot.gd").new()
			fists_shot.name = "FistsShot"
			add_child.call_deferred(fists_shot)
		if cli.has("kit-shots"):
			var kit_shot: Node = load("res://tools/kit_shot.gd").new()
			kit_shot.name = "KitShot"
			add_child.call_deferred(kit_shot)
		if cli.has("lod-shots"):
			var lod_shot: Node = load("res://tools/lod_look_shot.gd").new()
			lod_shot.name = "LodShot"
			add_child.call_deferred(lod_shot)
		if cli.has("inside-watch"):
			var watch: Node = load("res://tools/inside_watch.gd").new()
			watch.name = "InsideWatch"
			add_child.call_deferred(watch)
		if cli.has("hint-shots"):
			var hints: Node = load("res://tools/hint_shot.gd").new()
			hints.name = "HintShot"
			add_child.call_deferred(hints)
		if cli.has("blob-probe"):
			var blob: Node = load("res://tools/blob_probe.gd").new()
			blob.name = "BlobProbe"
			add_child.call_deferred(blob)
		if cli.has("scene-cost"):
			var cost_t: Node = load("res://tools/scene_cost.gd").new()
			cost_t.name = "SceneCost"
			add_child.call_deferred(cost_t)
		if cli.has("flat-probe"):
			var flat_t: Node = load("res://tools/flat_probe.gd").new()
			flat_t.name = "FlatProbe"
			add_child.call_deferred(flat_t)
		if cli.has("draw-cost"):
			var draw_t: Node = load("res://tools/draw_cost.gd").new()
			draw_t.name = "DrawCost"
			add_child.call_deferred(draw_t)
		if cli.has("scope-shots"):
			var scope: Node = load("res://tools/scope_shot.gd").new()
			scope.name = "ScopeShot"
			add_child.call_deferred(scope)
		if cli.has("drop-shots"):
			var drop: Node = load("res://tools/drop_shot.gd").new()
			drop.name = "DropShot"
			add_child.call_deferred(drop)
		if cli.has("smoke-shots"):
			var smoke_shot: Node = load("res://tools/smoke_game_shot.gd").new()
			smoke_shot.name = "SmokeShot"
			add_child.call_deferred(smoke_shot)
		if cli.has("cloud-shots"):
			var cloud_shot: Node = load("res://tools/smoke_cloud_game_shot.gd").new()
			cloud_shot.name = "CloudShot"
			add_child.call_deferred(cloud_shot)
		if cli.has("blast-shots"):
			var blast_shot: Node = load("res://tools/blast_game_shot.gd").new()
			blast_shot.name = "BlastShot"
			add_child.call_deferred(blast_shot)
		if cli.has("war-shots"):
			var war_shot: Node = load("res://tools/war_game_shot.gd").new()
			war_shot.name = "WarShot"
			add_child.call_deferred(war_shot)
		if cli.has("ride-shots"):
			var ride: Node = load("res://tools/ride_shot.gd").new()
			ride.name = "RideShot"
			add_child.call_deferred(ride)
		if cli.has("wall-sound-check"):
			var ws: Node = load("res://tools/wall_sound_check.gd").new()
			ws.name = "WallSoundCheck"
			add_child.call_deferred(ws)
		if cli.has("sprint-shots"):
			var sprint: Node = load("res://tools/sprint_shot.gd").new()
			sprint.name = "SprintShot"
			add_child.call_deferred(sprint)
		if cli.has("road-shot"):
			var roads: Node = load("res://tools/road_grid_shot.gd").new()
			roads.name = "RoadGridShot"
			add_child.call_deferred(roads)
		if cli.has("death-probe"):
			var death: Node = load("res://tools/death_probe.gd").new()
			death.name = "DeathProbe"
			add_child.call_deferred(death)
		if cli.has("feel-clip"):
			var feel: Node = load("res://tools/feel_clip.gd").new()
			feel.name = "FeelClip"
			add_child.call_deferred(feel)
		if cli.has("case-shots"):
			var case_shot: Node = load("res://tools/case_shot.gd").new()
			case_shot.name = "CaseShot"
			add_child.call_deferred(case_shot)
		if cli.has("bot-shots"):
			var bots: Node = load("res://tools/bot_shot.gd").new()
			bots.name = "BotShot"
			add_child.call_deferred(bots)
		if cli.has("client-cost"):
			var cc: Node = load("res://tools/client_cost_probe.gd").new()
			cc.name = "ClientCostProbe"
			add_child.call_deferred(cc)
		if cli.has("mem-probe"):
			var mp: Node = load("res://tools/mem_probe.gd").new()
			mp.name = "MemProbe"
			add_child.call_deferred(mp)
		if cli.has("net-size"):
			var ns: Node = load("res://tools/net_size_probe.gd").new()
			ns.name = "NetSizeProbe"
			add_child.call_deferred(ns)
		if cli.has("op-card-shots"):
			var op_card: Node = load("res://tools/op_card_shot.gd").new()
			op_card.name = "OpCardShot"
			add_child.call_deferred(op_card)
		if cli.has("ui-hud-shots"):
			var ui_hud: Node = load("res://tools/ui_hud_shot.gd").new()
			ui_hud.name = "UiHudShot"
			add_child.call_deferred(ui_hud)
		if cli.has("op-loot-shots"):
			var op_loot: Node = load("res://tools/op_loot_shot.gd").new()
			op_loot.name = "OpLootShot"
			add_child.call_deferred(op_loot)
		if cli.has("loot-shots"):
			var loot: Node = load("res://tools/loot_shot.gd").new()
			loot.name = "LootShot"
			add_child.call_deferred(loot)
		if cli.has("shadow-shot"):
			var sh: Node = load("res://tools/shadow_shot.gd").new()
			sh.name = "ShadowShot"
			add_child.call_deferred(sh)
		if cli.has("feel-review"):
			var review: Node = load("res://tools/feel_review.gd").new()
			review.name = "FeelReview"
			add_child.call_deferred(review)
		if cli.has("feel-shots"):
			var hands: Node = load("res://tools/feel_shots.gd").new()
			hands.name = "FeelShots"
			add_child.call_deferred(hands)
		if cli.has("map-shots"):
			var ms: Node = load("res://tools/map_shot.gd").new()
			ms.name = "MapShot"
			add_child.call_deferred(ms)
		if cli.has("look-shots"):
			var look: Node = load("res://tools/look_shot.gd").new()
			look.name = "LookShot"
			add_child.call_deferred(look)
		if cli.has("shutter-shots"):
			var sh: Node = load("res://tools/shutter_shot.gd").new()
			sh.name = "ShutterShot"
			add_child.call_deferred(sh)
		if cli.has("move-clip"):
			var mc: Node = load("res://tools/move_clip.gd").new()
			mc.name = "MoveClip"
			add_child.call_deferred(mc)
		if cli.has("gun-clip"):
			var gc: Node = load("res://tools/gun_clip.gd").new()
			gc.name = "GunClip"
			add_child.call_deferred(gc)
		if cli.has("window-shots"):
			var ws: Node = load("res://tools/window_shot.gd").new()
			ws.name = "WindowShot"
			add_child.call_deferred(ws)
		if cli.has("stars-shots"):
			var ss: Node = load("res://tools/stars_shot.gd").new()
			ss.name = "StarsShot"
			add_child.call_deferred(ss)
		if cli.has("district-shots"):
			var ds: Node = load("res://tools/district_shot.gd").new()
			ds.name = "DistrictShot"
			add_child.call_deferred(ds)
		if cli.has("caravan-shots"):
			var cv: Node = load("res://tools/caravan_shot.gd").new()
			cv.name = "CaravanShot"
			add_child.call_deferred(cv)
		if cli.has("haboob-shots"):
			var hb: Node = load("res://tools/haboob_shot.gd").new()
			hb.name = "HaboobShot"
			add_child.call_deferred(hb)
		if cli.has("falcon-shots"):
			var falcon: Node = load("res://tools/falcon_shot.gd").new()
			falcon.name = "FalconShot"
			add_child.call_deferred(falcon)
		if cli.has("move-shots"):
			var move: Node = load("res://tools/move_showcase.gd").new()
			move.name = "MoveShowcase"
			add_child.call_deferred(move)
		if cli.has("heal-walk-shots"):
			var hw: Node = load("res://tools/heal_walk_shot.gd").new()
			hw.name = "HealWalkShot"
			add_child.call_deferred(hw)
		if cli.has("throw-arc-shots"):
			var ta: Node = load("res://tools/throw_arc_shot.gd").new()
			ta.name = "ThrowArcShot"
			add_child.call_deferred(ta)
		if cli.has("peek-shots"):
			var pk: Node = load("res://tools/peek_shot.gd").new()
			pk.name = "PeekShot"
			add_child.call_deferred(pk)
		if cli.has("run-lock-shots"):
			var rl: Node = load("res://tools/run_lock_shot.gd").new()
			rl.name = "RunLockShot"
			add_child.call_deferred(rl)
		if cli.has("fp-shots"):
			var fp: Node = load("res://tools/fp_shot.gd").new()
			fp.name = "FpShot"
			add_child.call_deferred(fp)
		if cli.has("free-look-shots"):
			var fl: Node = load("res://tools/free_look_shot.gd").new()
			fl.name = "FreeLookShot"
			add_child.call_deferred(fl)
		if cli.has("look-up-shots"):
			var up: Node = load("res://tools/look_up_shot.gd").new()
			up.name = "LookUpShot"
			add_child.call_deferred(up)
		if cli.has("spectate-shots"):
			var spec: Node = load("res://tools/spectate_shot.gd").new()
			spec.name = "SpectateShot"
			add_child.call_deferred(spec)
		if cli.has("house-shots"):
			var houses: Node = load("res://tools/house_shot.gd").new()
			houses.name = "HouseShot"
			add_child.call_deferred(houses)
		if cli.has("use-shots"):
			var use: Node = load("res://tools/use_button_shot.gd").new()
			use.name = "UseShot"
			add_child.call_deferred(use)
		if cli.has("step-check"):
			var steps: Node = load("res://tools/step_check.gd").new()
			steps.name = "StepCheck"
			add_child.call_deferred(steps)
		if cli.has("team-probe"):
			var team: Node = load("res://tools/team_probe.gd").new()
			team.name = "TeamProbe"
			add_child.call_deferred(team)
		if cli.has("bot-walk"):
			var walk: Node = load("res://tools/bot_walk_probe.gd").new()
			walk.name = "BotWalk"
			add_child.call_deferred(walk)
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
		if cli.has("shot-sound-probe"):
			var ssp: Node = load("res://tools/shot_sound_probe.gd").new()
			ssp.name = "ShotSoundProbe"
			add_child.call_deferred(ssp)
		if cli.has("tracer-shots"):
			var trs: Node = load("res://tools/tracer_shot.gd").new()
			trs.name = "TracerShot"
			add_child.call_deferred(trs)
		if cli.has("house-loot-shots"):
			var hos: Node = load("res://tools/house_loot_shot.gd").new()
			hos.name = "HouseLootShot"
			add_child.call_deferred(hos)
		if cli.has("list-shots"):
			var lst: Node = load("res://tools/list_weapon_live_shot.gd").new()
			lst.name = "ListWeaponShot"
			add_child.call_deferred(lst)
		if cli.has("door-shots"):
			var door: Node = load("res://tools/door_live_shot.gd").new()
			door.name = "DoorLiveShot"
			add_child.call_deferred(door)
		if cli.has("med-shots"):
			var med: Node = load("res://tools/med_shot.gd").new()
			med.name = "MedShot"
			add_child.call_deferred(med)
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


## The report of a problem to the clipboard (ProblemReport), without his warriors' names or squad's code.
func copy_report() -> void:
	var names: Array = [Settings.squad_code]
	for s: Dictionary in (saves.list_slots() if saves else []):
		if s["ok"]:
			names.append(str((s["summary"] as Dictionary).get("name", "")))
	ProblemReport.copy(names)


## The phone put the game in the background, where it may be ended without a word: the life saved
## now, not at the next autosave.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and time_running and character != null:
		save_game()


## The heirloom (Lineage, docs/IDEAS.md 4): the warrior played retires today, carrying the long
## gun the lobby has him start with; saved. "" when done (or already), else why not (a key).
func retire_character() -> String:
	if character == null:
		return "lineage.err_none"
	var why := Lineage.can_retire(character, config, today())
	if why != "":
		return why
	var path: String = LoadoutPanel.WEAPONS[clampi(Settings.loadout_primary, 0, LoadoutPanel.WEAPONS.size() - 1)]
	var weapon: WeaponData = load(path)
	Lineage.retire(character, config, today(), weapon.id if weapon else "")
	save_game()
	return ""


## The warrior who retired in this slot, if the next one is to be his heir (else null).
func retired_teacher() -> CharacterData:
	return character if character != null and character.retired_day >= 0 and not character.retired_heirloom.is_empty() else null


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


## To `scene_path` by way of the boarding scene (when there is one) and then the loading screen.
## --wow-no-boarding, or no boarding scene yet: straight to the loading screen.
func go_boarding(scene_path: String, lines: Dictionary, squad: Array = []) -> void:
	if not boarding_ready() or cli.has("no-boarding") or not Settings.boarding_scene:
		go_loading(scene_path, lines)
		return
	boarding_next = {"target": scene_path, "lines": lines}
	get_tree().paused = false
	var path := boarding_path()
	var node: Node = (load(path) as PackedScene).instantiate() if path.ends_with(".tscn") else (load(path) as GDScript).new()
	# Either way the scene ends: it calls finish_boarding() itself, or it sends `finished`.
	if node.has_signal("finished"):
		node.connect("finished", finish_boarding, CONNECT_ONE_SHOT)
	get_tree().change_scene_to_node(node)
	if node.has_method("start"):
		node.call_deferred("start", squad)
	_boarding_skip = BoardingSkip.make(finish_boarding)
	get_tree().root.add_child(_boarding_skip)


## The boarding scene there is: our .tscn, the lead's .tscn, or the lead's script alone; "" if none.
static func boarding_path() -> String:
	for p in [BOARDING, BOARDING_SCENE_TSCN, BOARDING_SCRIPT]:
		if ResourceLoader.exists(p):
			return p
	return ""


static func boarding_ready() -> bool:
	return boarding_path() != ""


## The boarding is over (its scene's end, or Skip): a short fade to black, then the loading screen.
## Once only (a Skip pressed as the scene ends does not load twice).
func finish_boarding() -> void:
	if boarding_next.is_empty():
		return
	var next := boarding_next
	boarding_next = {}
	var skip := _boarding_skip
	_boarding_skip = null
	if skip and is_instance_valid(skip):
		await skip.fade_out()
		skip.queue_free()
	go_loading(String(next["target"]), next["lines"])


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


# --- Daily and weekly challenges -------------------------------------------------------------------
# This player's challenges (Challenges): rolled for this machine's own player id, counted from the
# events the match's server sends (Range._challenge), kept in challenges.json beside the saves.
# (There is no account server yet: the set and the stars live on the player's own device.)

var _challenge_file := {}


func _challenges_path() -> String:
	return String(cli.get("save-dir", "user://saves")).path_join("challenges.json")


## {"player": this machine's own id, "state": Challenges state}, loaded once, a new id the first time.
func _challenge_data() -> Dictionary:
	if _challenge_file.is_empty():
		var parsed: Variant = null
		var f := FileAccess.open(_challenges_path(), FileAccess.READ)
		if f:
			parsed = JSON.parse_string(f.get_as_text())
		var player := ""
		var state: Variant = null
		if parsed is Dictionary:
			player = String((parsed as Dictionary).get("player", ""))
			state = (parsed as Dictionary).get("state")
		if player.length() != 32:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			player = ""
			for i in 16:
				player += "%02x" % rng.randi_range(0, 255)
		var shop: Variant = (parsed as Dictionary).get("shop") if parsed is Dictionary else null
		_challenge_file = {"player": player, "state": Challenges.from_dict(state), "shop": Shop.from_dict(shop)}
		# (Levels reached before they paid anything, and what a season gone still owed.)
		_settle_levels()
	return _challenge_file


## This player's challenges, brought to today's and this week's sets.
func challenges_state() -> Dictionary:
	var d := _challenge_data()
	if Challenges.refresh(d["state"], d["player"], int(Time.get_unix_time_from_system())):
		_save_challenges()
	return d["state"]


## What the challenges screen shows (Challenges.to_client).
func challenges_view() -> Dictionary:
	return Challenges.to_client(challenges_state(), int(Time.get_unix_time_from_system()), {}, _challenge_data()["player"])


## One event from a match's server: counted, saved. Returns the ids finished by it.
func challenge_event(ev: Dictionary) -> Array:
	var state := challenges_state()
	var done := Challenges.record(state, _challenge_data()["player"], ev)
	# A finished challenge also moves the season pass on, by its stars' worth.
	for id: Variant in done:
		Shop.add_pass_xp(shop_state(), int(Challenges.def_of(String(id)).get("reward", 0)))
		_earning += int(Challenges.def_of(String(id)).get("reward", 0))
	for l: Dictionary in _settle_levels():
		_earning += int(l["stars"])
		_ups.append(l)
	_save_challenges()
	return done


## Changes today's challenge at `index` (one free change a day). True when it changed.
func challenge_reroll(index: int) -> bool:
	var state := challenges_state()
	if not Challenges.reroll(state, index, _challenge_data()["player"]):
		return false
	_save_challenges()
	return true


# --- The store and the season pass (Shop) ---------------------------------------------------------
# Kept in the same file as the challenges, so stars spent and pieces unlocked are saved together.

## This player's store state (gold, what is owned, the season pass).
func shop_state() -> Dictionary:
	return _challenge_data()["shop"]


## The warrior stars held (the challenges' own count).
func shop_stars() -> int:
	return int(challenges_state().get("stars", 0))


## Buys store item `id`. "" when bought (and saved), else why not (a strings key).
func shop_buy(id: String) -> String:
	var why := Shop.why_not(shop_state(), shop_stars(), id)
	if why != "":
		return why
	Shop.buy(shop_state(), challenges_state(), id)
	_save_challenges()
	return ""


## Takes a season pass reward. "" when taken (and saved), else why not.
func shop_claim(track: String, tier: int) -> String:
	var why := Shop.why_not_claim(shop_state(), track, tier)
	if why != "":
		return why
	Shop.claim(shop_state(), challenges_state(), track, tier)
	_save_challenges()
	return ""


## Stars paid by challenges, and by the levels they reached, since the last match's pay, and those
## levels (shop_take_match tells them with it).
var _earning := 0
var _ups: Array = []


## The player's level over every mode (WarriorLevel.at).
func warrior_level() -> Dictionary:
	return WarriorLevel.at(int(shop_state()["total_xp"]))


## Levels reached and not yet shown to the player: [{"level", "stars", "grant"}], cleared by the
## lobby when it has shown them (take_level_news).
var level_news: Array = []


func take_level_news() -> Array:
	var out := level_news
	level_news = []
	return out


## Pays every level reached and not yet paid (Shop.settle). Returns them.
func _settle_levels() -> Array:
	var got := Shop.settle(_challenge_file["shop"], _challenge_file["state"])
	level_news.append_array(got)
	return got


## The look saved for (Shop.goal), and setting it ("" for none).
func shop_goal() -> Dictionary:
	return Shop.goal(shop_state(), shop_stars())


func set_shop_goal(id: String) -> void:
	shop_state()["goal"] = id if (Shop.catalog()["by_id"] as Dictionary).has(id) else ""
	_save_challenges()


## Whether the season has a reward ready to take (the lobby's mark on the store).
func shop_waiting() -> int:
	return Shop.claimable(shop_state()).size()


## Opens the pass's paid track with gold. True when opened (and saved).
func shop_unlock_premium() -> bool:
	if not Shop.unlock_premium(shop_state()):
		return false
	_save_challenges()
	return true


## A match's stars and pass experience for this player, once per transaction id. {} on a repeat.
func shop_take_match(txn: String, xp: int) -> Dictionary:
	var got := Shop.take_match(shop_state(), challenges_state(), txn, xp)
	if not got.is_empty():
		# All it brought: its own stars, its challenges' and its levels'.
		var levels := _settle_levels()
		got["earned"] = int(got["stars"]) + _earning
		for l: Dictionary in levels:
			got["earned"] = int(got["earned"]) + int(l["stars"])
		got["levels"] = _ups + levels
		_earning = 0
		_ups = []
		_save_challenges()
	return got


## `o` as this player may wear it: every store piece not owned back to "as issued".
func wearable_outfit(o: Dictionary) -> Dictionary:
	return Shop.wearable(shop_state(), o)


func _save_challenges() -> void:
	var path := _challenges_path()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"player": _challenge_file["player"], "state": Challenges.to_dict(_challenge_file["state"]),
		"shop": Shop.to_dict(_challenge_file["shop"])}))
	f.close()
	# (Windows will not rename over a file.)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(tmp, path)


## A control put inside a scrolling list lets a finger's drag through to the list (it still takes
## its own presses): buttons, rows and pictures pass the drag on; fields, sliders and the like keep
## it. The list starts to follow past 12 px, so a tap is still a tap.
func _on_node_added(n: Node) -> void:
	if n is ScrollContainer:
		var sc := n as ScrollContainer
		if sc.scroll_deadzone < 12:
			sc.scroll_deadzone = 12
	elif n is Control:
		_drag_through.call_deferred(n)


func _drag_through(c: Control) -> void:
	if not is_instance_valid(c) or c.mouse_filter != Control.MOUSE_FILTER_STOP:
		return
	if c is LineEdit or c is TextEdit or c is Range or c is ScrollBar or c is ScrollContainer or c is TouchControls:
		return
	var up := c.get_parent()
	while up != null:
		if up is ScrollContainer:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
			return
		if up is Viewport:
			return
		up = up.get_parent()
