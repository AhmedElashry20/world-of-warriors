extends Node3D
## Online range: a small greybox map where players move with server authority.
##
## Modes:
##   server  dedicated, no local player (run with --headless -- --wow-server)
##   host    server plus a local player (listen server)
##   client  connects to a server
##
## Clients send only input frames (NetInput). The server simulates every body at a fixed tick and
## broadcasts snapshots. The owning client predicts its own body and replays unacknowledged
## inputs on top of each snapshot; other bodies are drawn INTERP_DELAY in the past, between two
## snapshots. Survival systems (needs, injury, saves) stay single-player for now.
##
## Shooting: the weapon is part of the same input-driven simulation (WeaponSim). The server alone
## decides hits: it rewinds the other players to the tick the shooter was looking at (lag
## compensation, at most MAX_REWIND_TICKS back), applies damage, and confirms hits to the shooter.
## The shooter's client predicts its own shots so recoil, sound and tracers are instant.
##
## Bots: opponents run by the server (BotBrain). Each is a body like a player's, with a negative
## id, fed one input frame per tick by its brain, so clients see and fight it like any player.

signal status_changed(key: String)
## Server-confirmed hit by the local player (for the hit marker).
signal hit_confirmed(head: bool, killed: bool)
## Kill Confirmed: the local player picked up a tag (true: confirmed, false: denied).
signal tag_taken(confirmed: bool)
## The local player earned `xp` in the match just ended (and gained `levels`).
signal match_xp_earned(xp: int, levels: int)
## A red zone is up in a combat operation (see start_red_zone).
signal red_zone_started
## The local player was put down outside a mosque they had got onto (no one goes in).
signal mosque_closed
## A voice packet passed down to this machine (voice chat): who spoke, on which channel.
signal voice_received(sender: int, channel: int, bytes: PackedByteArray)
## A team's mortar barrage is on its way (see _call_mortar).
signal mortar_called(team: int)
## A team's UAV went up (see _set_uav).
signal uav_started(team: int)
## A falcon went up (see _falcon_added): whose, and on which side.
signal falcon_released(owner_id: int, team: int)
## Server: a falcon was shot down (who by).
signal falcon_shot(id: int, by: int)
## A haboob started (see start_haboob), or ended (`on` false).
signal haboob_changed(on: bool)
## The caravan set out, arrived or was raided (CaravanSim.State), or is gone (-1).
signal caravan_changed(state: int)
## The caravan's news for the HUD: "raided" (by `who`), and this player paid ("escort"/"raid", xp).
signal caravan_news(kind: String, who: int)
signal caravan_paid_here(kind: String, xp: int)
## Team match: someone was killed (for the kill feed); what with is in last_kill_with.
signal kill_feed(killer: int, victim: int, head: bool)
## Combat operation: this player's card came (my_run): their squad is out, or won.
signal run_card_came(card: Dictionary)
## The local player chose a primary weapon (catalog index); `now`: it is in the hands already.
signal primary_chosen(index: int, now: bool)

## Beyond this distance from every player a bot is simulated at half rate (see _run_bots).
const FAR_BOT := 45.0
## ... and beyond this one, on the ground, at a sixth (moving) and a twelfth (thinking): with 100 in
## a match their fights far from every player only need to come out right, not look smooth (100
## bodies were 12 ms a tick on the server's machine, 9 of them the bots).
const VERY_FAR_BOT := 140.0
const PROTOCOL := 41
const MAPS := ["range", "town", "riyadh", "jeddah", "cairo", "damascus", "dubai", "abudhabi", "riyadh_olaya", "jeddah_hamra", "cairo_downtown", "amman", "deira", "baghdad", "tripoli", "algiers", "beirut", "khartoum"]
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 100
const WATER_EVERY := 6
## A combat operation's round (seconds), and its lobby on a server (players gather, then bots fill).
## (25 minutes of circles from the last landing, ShrinkingZone.PHASES, plus the flight and the drop.)
const OP_TIME := 1860.0
const OP_LOBBY := 60.0
## Seconds a lost connection is shown before going back to the menu.
const DROPPED_BACK := 3.0
## Team start points weighed for one respawn.
const TEAM_SPAWN_TRIES := 24
## Each team's size on a dedicated server, bots filling what players leave (on a device, where the
## match runs beside the drawing of it, the rules' team_size): a combat operation, and the rest.
const SERVER_TEAM_OP := 50
## A combat operation on a phone: bodies in all (squads of OP_SQUAD unless the lobby picks 1 or 2).
## 60 (Dec 12; 32 before): with the bots far from every player stepped at a sixth (VERY_FAR_BOT),
## 60 cost the server's tick 5.4 ms on the measuring machine, less than 32 did before. A server's
## match is 100 (SERVER_TEAM_OP each side's worth), the owner's aim ("زي بابجي كده فيه ١٠٠ لاعب").
const OP_DEVICE_BODIES := 60
const OP_SQUAD := 4
const SERVER_TEAM := 8
const SNAPSHOT_EVERY := 2
## Players farther than FAR_PLAYER metres from a client go to it once in FAR_EVERY snapshots, a
## FAR_EVERY-th of them in each; who is in the match goes in every ROSTER_EVERY-th (BriefState holds
## no roster, and the far ones are not in every one); the match's state (score, clock, the circle) in
## every MATCH_EVERY-th; its table (each one's team, kills, deaths, points) once a second on its own,
## reliably (_rpc_board: in the snapshots, 100 players' rows made them 5-8 KB, split in four to six).
const FAR_PLAYER := 120.0
const FAR_EVERY := 6
## In every snapshot, at most this many of the near players (the nearest); the others near go at
## their turn with the far ones. (A crowd: a lobby, a landing, 100 near made 4.7 KB a snapshot.)
const NEAR_MOST := 10
const FAR_TURN_MOST := 11
## On a client, and on a host that plays, other players farther than DETAIL_FAR from the camera are
## drawn as FarCrowd's plain figures, their own models hidden.
const DETAIL_FAR := 70.0
## On a client, other players farther than this from the camera are not animated (metres).
const ANIMATE_FAR := 90.0
const FAR_MOVE_EVERY := 3
const ROSTER_EVERY := 30
const MATCH_EVERY := 5
const INTERP_DELAY := 0.1
## Inputs re-sent in each packet so one lost packet costs nothing.
const REDUNDANT_INPUTS := 3
const MAX_FRAMES_PER_PACKET := 8
const MAX_QUEUE := 30
## Input budget per player: one frame per tick, at most BURST_TICKS banked after a stall, so a
## modified client cannot move faster by sending more frames.
const BURST_TICKS := 15.0
const MAX_STEPS_PER_TICK := 4
const MAX_PENDING := 120
## ENet drops a peer that stays silent for timeout_min ms (5 s by default). A first launch on this
## Mac can freeze for seconds while shaders compile, which dropped clients right after joining.
const PEER_TIMEOUT_MIN_MS := 15000
const PEER_TIMEOUT_MAX_MS := 30000
## Server: a connection that has not said hello after this long is dropped (a client says it once
## its map is built, up to a minute on a slow phone; a connection that never does only holds one
## of the server's MAX_PLAYERS places).
var hello_wait := 120.0
## ... and no more than this many such connections from one address at a time (a house's players
## join one after the other; a hundred at once from one address is someone filling the server).
var waiting_per_address := 4
## The calls a client may make of the server besides its inputs and its voice (choose, drop, pick
## up, mute...): this many a second, with a burst of twice that; more are dropped, and a client
## that has had CALLS_REFUSED_MOST dropped is disconnected. (Each drop and pick-up is told to
## everyone: without a limit one client made the server send a hundred packets for each of its own.)
const CALLS_A_SECOND := 20.0
const CALLS_REFUSED_MOST := 400
## Seconds a client waits for its server to answer before taking it as down (_give_up_connecting).
const CONNECT_WAIT := 8.0
const MAP_HALF := 75.0
## The weapon catalog (Loadout): entry 1 is the pistol everyone carries; the others are the
## primary weapons a player chooses from (the rifle by default).
const WEAPONS := ["res://data/weapons/rifle.tres", "res://data/weapons/pistol.tres", "res://data/weapons/dmr.tres", "res://data/weapons/shotgun.tres"]
const RESPAWN_TIME := 3.0
const MATCH_RULES := "res://data/modes/tdm.tres"
## "cp": the owner's control point, one zone held at the district's landmark (CityMap.landmark),
## scored as Hardpoint but never moving.
## "story": a story mission (StoryDirector, StoryMission) against the bots it sends, with the
## player's team and checkpoints; --wow-story=<id> (default STORY_DEFAULT).
## "case": World of Warriors' own Case Run (CaseRun): one case at the landmark, carried home for a point.
const MATCH_MODES := ["ffa", "tdm", "op", "dom", "kc", "hp", "cp", "story", "case"]
const STORY_DEFAULT := "m1_dirah_sunset"
## The mercenaries' uniform in a story (SoldierModel texture set `_team2`).
const MERC_LOOK := 2
## Weapons on the ground: reach to pick one up (metres), how long one lies there (msec), and how
## many at most (the oldest goes first).
const PICKUP_REACH := 2.0
const PICKUP_LIFE := 90000
## Things placed in a combat operation (see _place_loot): at most, and of those along the streets.
## (60 in all left most open houses empty; the owner, Nov 4: "every house with resources in it".)
const LOOT_MAX := 2200
## The share of the loot places left bare each match (which ones, the match's seed).
const LOOT_BARE := 0.10
const LOOT_STREET := 600
## How far off a thing on the ground is drawn (metres; hundreds lie in the houses).
const PICKUP_SEEN := 70.0
## ... within how far a model is kept at all, and how many are built in one go (each 0.3 s).
const PICKUP_DRAWN := 75.0
const PICKUP_BUILDS := 6
## Things sent to clients in one message.
const PICKUP_BATCH := 48
## Things on the ground are kept by cells this wide (metres), so that everyone looks only at what
## lies near them (going through all of them for every player took 28 ms of a tick with 48 players).
const PICKUP_CELL := 12.0
const LOOT_LOOK := [40.0, 110.0, INF]
const LOOT_LOOK_EVERY := 30
## Pickup kinds that are not weapons (weapon kinds are catalog indices), and a kit's healing.
const KIND_VEST := 100
const KIND_MEDKIT := 101
const KIND_HELMET := 104
## Kill Confirmed: the tag a fallen player of team 0 / team 1 drops.
const KIND_TAG0 := 102
const KIND_TAG1 := 103
## A combat operation: the crate a killed player's things lie round (PUBG's death crate). Not
## taken itself; it goes once nothing lies round it (CRATE_REACH metres).
const KIND_CRATE := 105
const CRATE_REACH := 1.5
## An ammo box (PUBG's ammo, taken by walking over it): AMMO_MAGS magazines of the long gun in the
## hands' spare rounds, up to what it can carry; within AMMO_REACH metres.
const KIND_AMMO := 106
const AMMO_MAGS := 3
const AMMO_REACH := 1.2
## Bandages (PUBG's): BANDAGE_PACK of them, carried (Loadout.bandages) and put on with HEAL. A
## first-aid kit (KIND_MEDKIT) is carried too now, not used where it lies.
const KIND_BANDAGE := 107
const BANDAGE_PACK := 3
## Pills found in a bottle.
const PILL_PACK := 2
## Every pickup kind that is not a weapon (weapon kinds are catalog indices).
## Grenades lying as loot (a combat operation's, as PUBG's): a frag, a smoke, a flash, one each.
const KIND_FRAG := 108
const KIND_SMOKE := 109
const KIND_FLASH := 110
const THROWABLE_KINDS := [KIND_FRAG, KIND_SMOKE, KIND_FLASH]
## A backpack (three levels: carries more, Loadout.PACK_EXTRA), a syringe (HEAL: up to full
## health) and pills (BOOST: energy). A vest's, a helmet's and a backpack's level rides in the
## pickup's "reserve" (1..3; 0 read as 1), a vest's or helmet's condition in "ammo" (0: new).
const KIND_BACKPACK := 111
const KIND_SYRINGE := 112
const KIND_PILLS := 113
const LEVELED_KINDS := [KIND_VEST, KIND_HELMET, KIND_BACKPACK]
## The share of each level among the vests, helmets and backpacks found: level 1 below the first,
## level 2 below the second, the rest level 3 (PUBG's: the strongest are rare).
const LEVEL_ODDS := [0.55, 0.88]
## A compass (navigating by the stars: SkyNav): found in a few open houses in free play; taken, it
## is the player's for good (item.compass on his character): at night he does not lose his way.
const KIND_COMPASS := 114
const COMPASSES := 3
## A weapon attachment (Attachments: a suppressor, a compensator, an extended magazine, a vertical
## grip), its bit in the pickup's "reserve". Taken, it goes on a carried long gun that has that slot
## free (the one in the hands first); none free: left lying (PUBG's).
const KIND_ATTACH := 115
const ATTACH_BITS := Attachments.BITS
const ITEM_KINDS := [KIND_VEST, KIND_MEDKIT, KIND_HELMET, KIND_TAG0, KIND_TAG1, KIND_CRATE, KIND_AMMO, KIND_BANDAGE, KIND_FRAG, KIND_SMOKE, KIND_FLASH,
	KIND_BACKPACK, KIND_SYRINGE, KIND_PILLS, KIND_COMPASS, KIND_ATTACH]
const MEDKIT_HEAL := 60.0
## How high an operation's round starts, under parachutes (metres).
## (260 m: room to fall free first, as in PUBG, before the parachute opens 80 m up.)
const DROP_HEIGHT := 260.0
## The plane a combat operation's round starts in (PUBG's): its speed, how far past the area's
## edges its path runs, and where a rider is carried: at its open rear ramp, so a jump is seen
## leaving by the door (the owner, Dec 12: "the jump from the door, seen as he jumps"). It was
## 38 m behind and 9 m over it, from the days of a first-person view aboard; the view aboard
## is now the camera round the plane, and the body is hidden there till it jumps.
const PLANE_SPEED := 32.0
const PLANE_OVERRUN := 40.0
## Anyone still aboard is put out this far before the plane crosses the area's far edge.
const PLANE_LAST_OUT := 170.0
## The flight in from far off (the owner, Dec 14: "a while away from the city first, the players
## seated inside, the rear door opening, seen as it opens, and they run and jump as we come near"):
## the plane starts PLANE_APPROACH seconds of flight before its path's start (share 0, PLANE_OVERRUN
## short of the area), the rear doors opening over DOOR_TIME seconds DOOR_LEAD before it; jumping
## is open from share 0 on.
const PLANE_APPROACH := 18.0
const DOOR_LEAD := 6.0
const DOOR_TIME := 4.0
## A client's plane drawn by its rider's time (_show_plane): kept that long after the jump, the
## last PLANE_LEAD_EASE seconds of it eased back.
const PLANE_LEAD_KEEP := 5.0
const PLANE_LEAD_EASE := 2.5
var _plane_lead := Vector3.ZERO
var _plane_lead_t := 0.0
## The operation's supply drop: seconds into play before it comes, and how long it falls.
const AIRDROP_AFTER := 50.0
const AIRDROP_FALL := 22.0
## The smoke standing where the airdrop will land: red, to be found from afar.
const AIRDROP_SMOKE := Color(0.85, 0.15, 0.1, 0.8)
## Knocked down in an operation: the bleeding pool, how fast it runs out, how near and how long a
## teammate must be to revive, and the health they come back with.
const BLEED_HP := 100.0
const BLEED_RATE := 4.0
const REVIVE_REACH := 1.6
const REVIVE_TIME := 5.0
const REVIVED_HP := 25.0
## Kills in a row that call a UAV, and how long it stays up (seconds).
const UAV_STREAK := 3
## Five kills in a row: a mortar barrage on where the enemies stand (up to MORTAR_SHELLS shells,
## the first MORTAR_WARN seconds after the call, MORTAR_GAP apart, each within MORTAR_SPREAD m).
const MORTAR_STREAK := 5
const MORTAR_SHELLS := 3
const MORTAR_WARN := 3.5
const MORTAR_GAP := 0.7
const MORTAR_SPREAD := 2.5
## The whistle starts this long before a shell lands (its recording's length); the shell is seen
## for its last SHELL_SEEN_MS, coming down from SHELL_DROP metres.
const WHISTLE_MS := 1600
const SHELL_SEEN_MS := 450
const SHELL_DROP := 90.0
const UAV_TIME := 20.0
## Domination: the score that wins.
const DOM_LIMIT := 150
## Seconds of overtime a level team match plays on for (the next kill wins).
const TDM_OVERTIME := 90.0
## Case Run: a run home takes most of a minute; four of five home is the match point.
const CASE_OVERTIME := 120.0
const CASE_STRETCH := 0.8
## The last stretch of Domination, Hardpoint and the landmark: from two thirds of the score on.
const STRETCH := 0.66
## Domination in a city: the flags' distance along the line between the sides, round the landmark.
const DOM_GAP := 80.0
## Hardpoint: the score that wins.
const HP_LIMIT := 150
## Kill Confirmed: the score that wins, and how near a tag must be to be picked up (metres).
## The red zone (combat operations): first after RED_FIRST s of play, then every RED_EVERY s.
const RED_FIRST := 75.0
const RED_EVERY := 90.0
const RED_RADIUS := 35.0
const RED_SHELLS := 14
## A red zone's shells bring down what they hit (CityMap.collapse): a building up to FALL_TALL
## metres at the first shell on its roof, a taller one at the second; RED_FALLS_MOST a red zone.
## Whoever is inside one as it comes down is hurt FALL_HURT (as a near shell: the red zone warned).
const FALL_TALL := 12.0
const RED_FALLS_MOST := 5
const FALL_HURT := 70.0
const RED_ON_BUILDINGS := 0.35
var _red_falls := 0
var _fall_hits := {}
const RED_WARN := 8.0
const RED_SPAN := 10.0
const KC_LIMIT := 25
const TAG_REACH := 1.4
const PICKUPS_MAX := 20
## Dust: a fall faster than this (m/s) lands with a cloud; running faster than this kicks some up.
const LANDING_FALL := 3.0
## Rising faster than this (m/s) on leaving the ground is a jump (its push-off is heard).
const JUMP_HEARD_UP := 2.0
const RUN_DUST_SPEED := 4.0
## Ticks an own grenade flies on the client before the server's copy must have arrived.
const PREDICTED_GRENADE_TICKS := 90
## Doors: reach to open or shut one, and how far from its doorway everyone must be to shut it.
const DOOR_REACH := 1.8
const DOOR_CLEAR := 0.6
## A primary weapon chosen this soon after a spawn is handed over at once (msec).
const CHOOSE_GRACE_MS := 6000
## Spawning: enemies further than this count as far enough; a point with someone within
## SPAWN_ROOM is taken.
const SPAWN_SAFE := 60.0
const SPAWN_ROOM := 1.2
## Team spawn areas per map: [team 0 points, team 1 points]. Each team starts at its own end; a
## respawn picks the point furthest from the nearest living enemy.
const TEAM_SPAWNS := {
	"town": [[Vector3(-62, 0.1, -1), Vector3(-62, 0.1, 1.5), Vector3(-55, 0.1, 0), Vector3(-48, 0.1, -1.5), Vector3(-1.5, 0.1, -62), Vector3(1.5, 0.1, -55)],
		[Vector3(62, 0.1, 1), Vector3(62, 0.1, -1.5), Vector3(55, 0.1, 0), Vector3(48, 0.1, 1.5), Vector3(1.5, 0.1, 62), Vector3(-1.5, 0.1, 55)]],
	"range": [[Vector3(-6, 0.5, 26), Vector3(0, 0.5, 28), Vector3(6, 0.5, 26), Vector3(-14, 0.5, 30), Vector3(14, 0.5, 30)],
		[Vector3(-8, 0.5, -50), Vector3(6, 0.5, -48), Vector3(30, 0.5, -40), Vector3(-32, 0.5, -40), Vector3(0, 0.5, -44)]],
}
## Half a second: shots are checked against where targets were up to this far in the past.
const MAX_REWIND_TICKS := 30
## Practice targets: steel silhouettes with the same hitboxes as a standing player.
const TARGETS: Array[Vector3] = [Vector3(-3, 0, 6), Vector3(5, 0, -12), Vector3(0, 2.5, -31),
	Vector3(8, 0, 3.5), Vector3(-8, 0, -19), Vector3(4.5, 2.5, -29)]
## Bots on the range when nothing else is asked (--wow-bots=N); the town is peaceful by default.
const RANGE_BOTS := 5
## The training round, on the machine that runs the range (null in every match).
var drill: DrillPlay
## Range: bots start and come back near the fort in the north, and patrol between the cover.
const BOT_SPAWNS: Array[Vector3] = [Vector3(-20, 0.5, -48), Vector3(-8, 0.5, -50), Vector3(6, 0.5, -48),
	Vector3(18, 0.5, -46), Vector3(30, 0.5, -40), Vector3(-32, 0.5, -40)]
const RANGE_PATROL: Array[Vector3] = [Vector3(-13, 0, -8), Vector3(14, 0, -9), Vector3(17, 0, 5),
	Vector3(22, 0, -19), Vector3(-29, 0, -9), Vector3(32, 0, 13), Vector3(0, 0, -28), Vector3(-20, 0, 14),
	Vector3(27, 0, 24), Vector3(-26, 0, 26), Vector3(4, 0, -44), Vector3(-15, 0, -45), Vector3(-8, 0, 4),
	Vector3(9, 0, 3)]

## "server", "host" or "client". Empty means: read GameState.net_launch.
@export var mode := ""
## Which map the server runs: "range" or "town". Clients learn it from the server on connect.
@export var map_name := ""
## Light preset (TimeOfDay.NAMES), chosen by the server (--wow-time=...) and sent to clients.
var time_of_day := "noon"
## The rain falling round the view when the time of day is a rain (client only).
var rain: RainFx
## "ffa" (everyone against everyone, the default) or "tdm" (team deathmatch, --wow-match=tdm),
## chosen by the server and sent to clients.
## Combat operation: the safe circle (server-decided, copied to clients); null otherwise or before
## play starts.
var zone: ShrinkingZone
## Who last killed the local player (0: nobody yet / the circle), for the death screen.
var killed_by := 0
## Whether that was a mortar shell (the death screen names it instead of the killer's gun).
var killed_by_mortar := false
## What the latest kill in the feed was made with: a weapon id ("rifle", "pistol" ...),
## "grenade", "mortar", or "" (the circle, a red zone, bleeding out); set before kill_feed.
var last_kill_with := ""
## The experience the last match gave the local player, and the levels it brought (results screen).
var last_match_xp := -1
## What the last match paid in the store's coin and the season pass ({"stars", "pass_xp", "tiers"}).
var last_match_shop: Dictionary = {}
var last_match_levels := 0
## Server: the match phase at the last tick (to see play turn to results).
var _phase_last := -1
## Server: this run's id for the matches' experience payments (TdmMatch.match_txn).
var _match_session := "%x%04x" % [int(Time.get_unix_time_from_system()), randi() & 0xffff]
## Kills in a row per player (since their last death), and when each team's UAV ends (msec).
var _streaks := {}
var uav_until := PackedInt64Array([0, 0])
## The wanted hunt's news for the HUD (MatchHud's banner), in the player's language.
signal bounty_said(text: String)
## Case Run: what happened to the case, said on this machine's screen (a line of text).
signal case_said(text: String)
## Server: the "wanted" hunt (Bounty). Every side: who is wanted (0: nobody), where they were last
## shown, when (msec), and the seconds they had left then.
var bounty := Bounty.new()
var wanted_id := 0
## The player's own marker, set by a tap on the open map (Vector3.INF: none); shown on the map,
## the minimap and the compass, with the distance to it.
var waypoint := Vector3.INF
var wanted_at := Vector3.INF
var wanted_seen := 0
var wanted_left := 0.0
## Mortar shells on their way, on every side: [where (Vector3), lands at (msec), calling team,
## whistle started, the falling shell's node (or null)].
var strikes: Array = []
## Server: the same shells with who called them: [where, seconds left, caller id].
var _shells: Array = []
## Server: true while a mortar shell's blast is being dealt (its kills are not streak kills).
var _streak_blast := false
## A combat operation's red zone, on every side: [centre (Vector2), radius, ends at (msec)], or [].
var red_zone: Array = []
## Server: seconds to the next red zone.
var _red_left := 0.0
## Domination's flags (null outside that mode or before play).
var dom: Domination
## Hardpoint's moving zone (null in other modes, and before play starts).
var hardpoint: Hardpoint
## Case Run (match_mode "case"): the case, on the server (decided) and on clients (as sent).
var case_run: CaseRun
var _case_sent := 0.0
var _case_node: Node3D
## Server, a story match: the mission's director (null otherwise).
var story: StoryDirector
## Clients, a story match: the mission as the server last told it (null otherwise), the place its
## step leads to, and the radio lines heard (emitted for the HUD).
var story_view: StoryMission
var story_target := Vector3.INF
## Clients, a story match: its places by name (start, landmark, landmark_approach, extract), for
## the briefing's map.
var story_places := {}
## Clients, a story match: the friendly soldiers' ids, in the order of the mission's allies.
var story_friends: Array = []
## Clients, a story match: the points of the search in play (empty otherwise); which are collected
## is in story_view.found.
var story_points := PackedVector3Array()
signal story_line(who: String, say: String)
## Bots stand still and hold their fire (for tests that need a quiet match).
var bots_passive := false
## Bots move as usual but never fire or throw (for tests of where they go).
var bots_hold_fire := false
## Test only: an objective every bot pushes for (as a hardpoint's zone does), INF for none.
var bots_objective := Vector3.INF
## Tests only: the bots see no enemy at all (they walk their way and never turn to a fight), for the
## checks that measure where bots go while `bots_hold_fire` keeps a fight from ever being won.
var bots_oblivious := false
## After falling in an operation: the camera following a teammate (UI runs only).
var spectate: SpectateCam
## Killed in a team match: the last seconds again from over the killer's shoulder (UI runs only).
var killcam: Killcam
## The round's supply drop: where it comes down (Vector3.INF: none yet), and the server's clock.
var airdrop_at := Vector3.INF
var _airdrop_clock := 0.0
var _airdrop_left := -1.0
var _airdrop_done := false
## The "killer" in the kill feed of someone the circle killed.
const ZONE_KILLER := 0
var match_mode := "ffa"
## The war's chapter this cp match is (1..WarCampaign.CHAPTERS; 0: not the war).
var war_chapter := 0
## A room opened for a friend on the same Wi-Fi (LanRoom): the host says so on the network, and a
## battle waits for the friend (LAN_LOBBY seconds at most) before it fills with bots.
var lan := false
var _lan_room: LanRoom
## A friend's room: the battle's wait for the friend (s), and the players it waits for.
const LAN_LOBBY := 90.0
const LAN_PLAYERS := 2
## The war's line on the end screen (MatchHud), set when the chapter is won.
var war_result := ""
## Team match state (server: authoritative; clients: copied from snapshots). Null in ffa.
var tdm: TdmMatch
## Server: this match's own seed, drawn as the world is built (--wow-seed=N fixes it, for a test or
## a replay). The plane's path, the loot, the circles, the airdrop and the bots' minds were seeded by
## the round alone, so every match's first round was the same drop ("every time I land there it
## should be different", the owner); now each mixes it in (round_seed).
var match_seed := 0
@export var address := "127.0.0.1"
@export var port := DEFAULT_PORT
## Scripted runs and tests: returns a NetInput (seq ignored) instead of reading the keyboard.
var input_source: Callable
## A bad line on this side's incoming inputs (the server) or snapshots (a client): delay, jitter,
## loss. Null on a real line. Set by tests, and in a debug build by --wow-net-delay= (ms, one way),
## --wow-net-jitter= (ms) and --wow-net-loss= (percent).
var net_conditions: NetConditions
## The bad line's clock: this side's physics ticks (not the wall's: ticks run in a bunch after a
## slow frame, and each must see its own time).
var _line_ticks := 0


func _line_ms() -> float:
	return _line_ticks * 1000.0 / Engine.physics_ticks_per_second
## Phones (or --wow-touch): on-screen controls instead of keyboard and mouse.
var touch: TouchControls
## False in tests: no HUD, no mouse capture, and no bots unless bot_count asks for them.
var ui_enabled := true
## Bots to run on the server; -1: --wow-bots, or the map's default.
var bot_count := -1

var cfg: BalanceConfig
var weapon_datas: Array[WeaponData] = []
## Keyboard and pad: the pistol in the hands (1, 2, the wheel and Y set it).
## The weapon chosen: 0 the first long gun, 1 the pistol, 2 the second long gun.
var _weapon_slot := 0
## The long guns carried when last looked at: a gun picked up comes into the hands (the server put
## it there), so the choice sent from here follows it instead of taking it straight back out.
var _carry_seen := [-1, -1]
func _follow_pickup() -> void:
	if local_player == null:
		return
	var lo := local_player.loadout
	var now := [lo.primary, lo.primary2]
	if now != _carry_seen:
		if _carry_seen != [-1, -1]:
			_weapon_slot = lo.slot
			if touch:
				touch.secondary = lo.slot == 1
				touch.weapon2 = lo.slot == 2
		_carry_seen = now
## The weapon put away from the keyboard (NetInput.HOLSTER).
var _holster_on := false
## The primary weapon last chosen here (catalog index).
var chosen_primary := 0
var _loadout_applied := false
## The built map (RangeMap or TownMap); null on a client until the server has said which.
var map: Node3D
## Townspeople on the town map (server-simulated).
var townsfolk: Townsfolk
var status := "range.connecting"
## peer id -> NetPlayer, on every machine.
var players: Dictionary = {}
var local_player: NetPlayer
## Client: where the last shot that ended on our own body came from, and when (msec), for the
## HUD's damage direction.
var hurt_from := Vector3.INF
var hurt_at := 0
## Every recent hit's source, [where from, when (ms)], one a place (as Call of Duty's: two
## shooters, two arcs): the HUD draws them for RangeHud.HURT_ARC_TIME.
var hurt_marks: Array = []
## When each player's gunfire was last heard here (msec): the minimap shows them for a moment.
var shot_seen := {}
## Sounds the local player hears from enemies, for the marks round the crosshair (the owner, Dec
## 12: footsteps never show on the map; the direction alone, for those playing without headphones):
## id -> [when (ms), where, 0 a step or 1 a shot, loudness 0..1].
var sound_marks := {}
## How far an enemy's steps are heard, by how they move (sprinting, walking, crouched, prone), and
## a shot.
const STEPS_HEARD := {2.0: 32.0, -3.0: 22.0, -8.0: 12.0, -14.0: 6.0}
## A step on a rug carries this share as far (RangeFx.STEP_GROUNDS "rug").
const RUG_HEARD := 0.45
const SHOT_HEARD := 120.0
## Largest prediction correction seen (metres). Near zero means prediction agrees with the server.
var max_correction := 0.0
## Largest distance between an own predicted grenade and the server's copy when it arrived (m).
var predicted_gap := 0.0
## Key of the last predicted own grenade (counts down from 0).
var _predicted_grenade := 0
## Server side, peer id -> _Peer.
var _peers: Dictionary = {}
## Server: player id -> squad code (Squads), for those who brought one.
var _squads := {}
var _tick := 0
## The plane: [from, velocity, the tick it set off, the tick it leaves the area] ([] none). Sent to
## clients with the match state.
var plane: Array = []
## Combat operation, server: each one's run this round, for the card their squad gets when it is
## out or wins: [damage dealt to enemies, metres on foot or wheels, seconds alive in play, last x,
## last z]; and how many squads the round started with.
var _runs := {}
## Combat operation: how many started this round (players and bots).
var _op_lobby := 0
var _squads_in_round := 0
## Client: this player's card ({place, of, kills, damage, seconds, metres}; empty until it comes).
var my_run := {}
## Combat operation: the squads' bots kept together (drop, landing, by their leader).
var squad_play := SquadPlay.new(self)
var _plane_node: Node3D
var _was_in_plane := false
## Boarding, the view looks the way the plane flies and a little down, as PUBG's start.
const PLANE_LOOK_PITCH := -0.3
var _next_seq := 1
var _pending: Array[NetInput] = []
## Client: our own snapshot() after each pending input (by its seq), what the server should send back.
var _predicted := {}
## Server: the match's phase when its table last went out (a new phase sends it at once: the
## results show the last kills).
var _board_phase := -1
## Client (--wow-client-cost): each snapshot's size measured (the largest kept in `cost`).
var _measuring_packets := GameState.cli.has("client-cost")
## Latest server state for our own body, waiting for the next physics tick.
var _own_state: Array = []
## Client: the far players' figures (FarCrowd).
var _crowd: FarCrowd
## Ids of the things on the ground with a model, and the time to the next look round.
var _pickups_drawn := {}
var _pickups_look := 0.0
## The patrol points inside the circle, and the tick to work them out again at.
var _circle_patrol := PackedVector3Array()
var _circle_patrol_until := 0
## Ids of the things on the ground by cell (see PICKUP_CELL).
var _pickup_cells := {}
## Snapshots sent so far (server).
var _snapshots := 0
var _sent: Array[NetInput] = []
var _look_yaw := 0.0
## Breathing through a scope (ScopeBreath): the owner's own look drifts; Shift standing still steadies it.
var _breath := ScopeBreath.new()
var _breath_off := Vector2.ZERO
var breath_state := ""
var _was_capturing := false
var _prone_on := false
var _hold_fire := false
var _look_pitch := 0.0
## Where our player was last frame, to notice a respawn (see _face_after_spawn).
var _spawn_seen := Vector3.INF
## When the local player was last seen coming (back) to life (msec), and whether alive then.
var _spawn_seen_at := 0
var _was_alive := false
## Client side interpolation: peer id -> Array of [server_time, state].
var _history: Dictionary = {}
var _latest_server_time := -1.0
var _render_time := 0.0
var _players_root: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _hud: RangeHud
var _fx: RangeFx
## Heat shimmer over the far desert (High tier only).
var _haze: HeatHaze
## Client footsteps: player id -> [last position, distance walked since the last step].
var _strides: Dictionary = {}
## Practice targets, the same on every machine: [feet, hp, alive, respawn_left, visual node].
var _targets: Array = []
## Server: bot id (negative) -> BotBrain.
var _bots: Dictionary = {}
## Team match patrol points per team (see _push_patrol).
var _push_cache := {}
## The loading screen shown while a city district is built.
var _loading: CanvasLayer
## Time spent in server ticks so far (microseconds), for measuring (tools/hitch_log.gd).
var server_tick_usec := 0
## The longest server tick since it was last set to 0, and how many took over 16 ms (a whole
## frame at 60 fps: a hitch the player sees), for measuring (tools/cost_probe.gd).
var server_tick_worst_usec := 0
var server_ticks_over_16ms := 0
## Grenades in flight: id -> {"sim": GrenadeSim, "owner": peer id, "node": the drawn grenade or
## null}. The server's explode; clients' are only drawn until the server says where it went off.
var _grenades := {}
## Smoke clouds (PUBG's smoke grenade): [centre, msec it clears]. Bots cannot see through them
## (bullets go through). Kept on every machine.
var smokes: Array = []
const SMOKE_TIME := 25000
const SMOKE_RADIUS := 3.2
## Seconds a smoke takes to spread to its full size.
const SMOKE_SPREAD := 2.5
## The local player's throwable on a keyboard (T goes round them): GRENADE_FRAG, _SMOKE, _FLASH.
var _throw_choice := 0
const GRENADE_FRAG := 0
const GRENADE_SMOKE := 1
const GRENADE_FLASH := 2
## A stun grenade (Call of Duty's flashbang): nobody hurt; whoever sees it go off within FLASH_RANGE
## is blinded and deafened for up to FLASH_MAX seconds, the more the nearer and the more they face it
## (see flash_strength). Bots blinded neither see nor shoot.
const FLASH_RANGE := 20.0
const FLASH_MAX := 4.5
## The local player's last blinding: how strong (0..1), when (msec), for how long (s).
var flash_strength := 0.0
var flash_at := 0
var flash_for := 0.0
var _next_grenade := 1
## Weapons lying on the ground: id -> {"kind": catalog index, "ammo", "reserve", "pos", "born"
## (msec, server), "node" (drawn, clients)}. Dropped by the dead, swapped for with USE.
var _pickups := {}
## Cars to drive (Vehicle), by id; placed by the server once the map is up, drawn on clients.
var vehicles := {}
var _next_vehicle := 1
var _vehicles_placed := false
## Paints of the cars placed, in turn.
const VEHICLE_PAINTS := [Color(0.92, 0.92, 0.9), Color(0.5, 0.12, 0.1), Color(0.2, 0.26, 0.38), Color(0.8, 0.74, 0.6)]
var _next_pickup := 1


class _Peer:
	var player: NetPlayer
	var queue: Array[NetInput] = []
	var last_queued := 0
	var last_done := 0
	var tokens := 0.0
	## Diagnostics: frames lost before reaching the server, and frames dropped from a full queue.
	var gaps := 0
	var dropped := 0
	## The server's tick it connected at, and its address (see hello_wait, waiting_per_address).
	var since := 0
	var address := ""
	## Its allowance of calls (CALLS_A_SECOND), the tick it was last topped up, and how many were dropped.
	var calls := CALLS_A_SECOND * 2.0
	var calls_at := 0
	var refused := 0


func _ready() -> void:
	# No music in a match (the loading screen's fades out); the plane's comes in aboard.
	if not is_server_only():
		GameState.play_music("")
	cfg = GameState.config if GameState.config else BalanceConfig.new()
	if OS.is_debug_build() and (GameState.cli.has("net-delay") or GameState.cli.has("net-loss")):
		net_conditions = NetConditions.new(float(GameState.cli.get("net-loss", 0.0)) / 100.0,
			float(GameState.cli.get("net-delay", 0.0)), float(GameState.cli.get("net-jitter", 0.0)))
	for path: String in WEAPONS:
		weapon_datas.append(load(path))
	# Then the owner's list (WeaponCatalog): its firearms we have models for, after the four
	# built-in ones (whose places, 0 the rifle and 1 the pistol, the rest of the game counts on).
	weapon_datas.append_array(WeaponCatalog.weapons())
	if mode == "":
		var l: Dictionary = GameState.net_launch
		mode = String(l.get("mode", "host"))
		address = String(l.get("address", address))
		port = int(l.get("port", port))
		if map_name == "":
			map_name = String(l.get("map", "range"))
	if map_name == "":
		map_name = "range"
	lan = bool(GameState.net_launch.get("lan", false)) or GameState.cli.has("lan")
	Engine.physics_ticks_per_second = world_ticks(mode, OS.has_feature("mobile"), Settings.graphics, "tick30" in Settings.perf_off, _phone_cpu())
	# (After the mode is known: only a dedicated server is held to its tick; see server_frame_cap.)
	if is_server_only():
		Engine.max_fps = server_frame_cap(Engine.physics_ticks_per_second, cfg.server_frame_cap_ratio, GameState.cli.get("server-fps", ""))
	var t := String(GameState.cli.get("time", GameState.net_launch.get("time", time_of_day)))
	if t in TimeOfDay.NAMES:
		time_of_day = t
	var mm := String(GameState.cli.get("match", GameState.net_launch.get("match", match_mode)))
	if mm in MATCH_MODES:
		match_mode = mm
	# The war of armies: a control-point fight at its chapter's landmark (WarCampaign).
	war_chapter = clampi(int(GameState.cli.get("war-chapter", GameState.net_launch.get("war_chapter", 0))), 0, WarCampaign.CHAPTERS) if match_mode == "cp" else 0
	# A story is played on its own map under its own light, whatever the lobby had chosen.
	if match_mode == "story" and mode != "client":
		var sm := StoryMission.load_mission(_story_id())
		if sm:
			map_name = sm.map_name
			time_of_day = sm.time_name if sm.time_name in TimeOfDay.NAMES else time_of_day
	# A client builds the world once the server has told it which map is running.
	if mode != "client":
		# (The tests' worlds, with no screen and not a dedicated server, keep seed 0: the fixed layout.)
		match_seed = int(GameState.cli.get("seed", 1 + randi() % 1000000007 if ui_enabled or is_server_only() else 0))
		await _loading_screen()
		_build_world()
		await _hide_loading()
	if not is_server_only():
		voice = Voice.new()
		voice.name = "Voice"
		add_child(voice)
		voice_mic = VoiceMic.new()
		voice_mic.name = "VoiceMic"
		voice_mic.send = send_voice
		add_child(voice_mic)
		if ui_enabled:
			app_pause = AppPause.new()
			app_pause.session = self
			add_child(app_pause)
			ProblemReport.playing({"map": map_name, "match": match_mode, "mode": mode})
	if not is_server_only():
		_fx = RangeFx.new()
		add_child(_fx)
		# The falcon's parts made now, while the match loads, not at the first release mid-fight.
		FalconModel.new().free()
		_fx.darkness = RangeFx.DARKNESS.get(time_of_day, 0.0)
		# Rounds stop on a city's river or sea (whichever map is up when they fly).
		_fx.water_height = func(x: float, z: float) -> float:
			return (map as CityMap).water_surface_at(x, z) if map is CityMap else -INF
		var amb := Ambience.new()
		amb.session = self
		add_child(amb)
		_fx.ambience = amb
		var sky_audio := SkyAudio.new()
		sky_audio.session = self
		add_child(sky_audio)
		add_child(AirFx.new())
		_haze = HeatHaze.new()
		add_child(_haze)
		var dust := HaboobView.new()
		dust.session = self
		add_child(dust)
		var camels := CaravanView.new()
		camels.session = self
		add_child(camels)
		var sky := NightSky.new()
		sky.session = self
		add_child(sky)
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	if ui_enabled and not is_server_only():
		add_child(FilmLayer.new())
		_hud = RangeHud.new()
		_hud.session = self
		add_child(_hud)
		var auto := AutoQuality.new()
		auto.hud = _hud
		add_child(auto)
		var zone_view := ZoneView.new()
		zone_view.session = self
		add_child(zone_view)
		spectate = SpectateCam.new()
		spectate.session = self
		add_child(spectate)
		killcam = Killcam.new()
		killcam.session = self
		add_child(killcam)
		var flag_view := FlagView.new()
		flag_view.session = self
		add_child(flag_view)
		var hp_view := HardpointView.new()
		hp_view.session = self
		add_child(hp_view)
		if TouchControls.wanted():
			touch = TouchControls.new()
			_hud.add_child(touch)
			touch.pause_pressed.connect(func() -> void: _hud._set_paused(true))
			touch.map_pressed.connect(func() -> void: _hud.toggle_map())
			touch.view_pressed.connect(func() -> void: _hud.toggle_view())
			touch.bag_pressed.connect(func() -> void: _hud.toggle_bag())
			touch.talk_changed.connect(_touch_talk)
			# The HUD's own tappable parts, and the whole map moved and zoomed by fingers.
			touch.tap_handler = _hud.touch_tap
			touch.map_drag.connect(func(rel: Vector2) -> void: _hud._minimap.drag_map(rel))
			touch.map_pinch.connect(func(ratio: float, at: Vector2) -> void: _hud._minimap.zoom_map(ratio, at - _hud._minimap.global_position))
			touch.map_tap.connect(func(at: Vector2) -> void: _hud._minimap.tap_map(at - _hud._minimap.global_position))
	Settings.changed.connect(_apply_graphics)
	_apply_graphics()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	if mode == "client":
		_start_client()
	else:
		_start_server()


## A client's connection did not come up. The game's own server down or full: the same match here,
## with bots, rather than a dead end.
func _on_connection_failed() -> void:
	# (Once: given up on after CONNECT_WAIT, the closed peer reports it failed too.)
	if status == "range.failed":
		return
	_set_status("range.failed")
	if GameState.net_launch.get("official", false):
		GameState.net_launch["mode"] = "host"
		GameState.net_launch["official"] = false
		get_tree().reload_current_scene.call_deferred()


## A client's server went away: said, then back to the menu after DROPPED_BACK seconds (it stayed on a
## grey, empty screen, its HUD asking a closed connection who it was every frame; the owner's phone).
func _on_server_lost() -> void:
	_set_status("range.disconnected")
	if ui_enabled:
		get_tree().create_timer(DROPPED_BACK).timeout.connect(func() -> void:
			if is_inside_tree():
				leave())


func is_server_only() -> bool:
	return mode == "server"


## Whether a battle opens with a wait for players before the bots come in: a dedicated server's,
## and a friend's room on this phone (LanRoom).
func _waits_for_players() -> bool:
	return is_server_only() or (lan and mode == "host")


## The squad code this player brings: a friend's room's (both on one team), else the lobby's.
static func _squad_code() -> String:
	return Squads.clean(GameState.cli.get("squad-code", GameState.net_launch.get("squad_code", Settings.squad_code)))


## The host's line while its friend's room has nobody else in it: the room is open, and this
## phone's address for a friend whose network keeps the room from showing. "" otherwise.
func lan_line() -> String:
	if _lan_room == null or _humans() >= LAN_PLAYERS:
		return ""
	var ip := LanRoom.own_address()
	return Loc.fmt("lan.open", {"ip": ip}) if ip != "" else tr("lan.open_no_ip")


## The frame-rate cap (Engine.max_fps) of a dedicated server: its idle frames headless ran about
## 145 a second against 60 ticks (Godot's low-processor sleep), each reading the sockets and
## running every script's _process. `cli` is --wow-server-fps ("" when not given; 0 = no cap), else
## the balance's ratio x the tick rate, rounded up so it never falls below the tick. 0 = no cap.
## Called for a dedicated server only: a host or a client keeps the player's own setting.
static func server_frame_cap(tick_rate: int, ratio: float, cli: Variant = "") -> int:
	if str(cli) != "":
		return maxi(int(str(cli)), 0)
	if ratio <= 0.0:
		return 0
	return ceili(tick_rate * ratio)


func leave() -> void:
	if app_pause:
		app_pause.release()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.net_launch = {}
	get_tree().change_scene_to_file(GameState.MAIN_MENU)


## A client: the line counts as weak once nothing has come from the server for this long (30 of
## its snapshots missed), and the HUD says so.
const WEAK_LINE := 0.5
## Seconds with no snapshot after which the player is told the server is not answering.
const LINE_LOST := 4.0
## Physics ticks since the server's last snapshot.
var _silent_ticks := 0


## Seconds since the server was last heard, on a client in a match (0 otherwise).
func line_silent() -> float:
	return float(_silent_ticks) / Engine.physics_ticks_per_second if mode == "client" and status == "range.connected" else 0.0


## Round-trip time to the server in milliseconds, or -1 when unknown.
func ping_ms() -> int:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or mode != "client" or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1
	return int(peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func ui_sound(sound: String, volume_db: float = 0.0) -> void:
	if _fx:
		_fx.play_ui(sound, volume_db)


## A match's call (MatchCalls): on a voice of the world's 2D ones, so a hit marker does not cut it.
func call_sound(sound: String) -> void:
	if _fx:
		_fx.play_2d(sound, -5.0)


## A city district takes seconds to build (Cairo: about 6 s on this Mac): the same screen as the
## loading before it (LoadingView: the city's picture and the thin line, on from where it was), up
## before the build starts. Nothing on a dedicated server or without a UI.
var _loading_view: LoadingView


func _loading_screen() -> void:
	if not (map_name in CityMap.CITIES) or is_server_only() or not ui_enabled:
		return
	_loading = CanvasLayer.new()
	_loading.layer = 100
	var lines: Dictionary = GameState.loading_lines
	var place := String(lines.get("place", ""))
	if place == "" or String(lines.get("map", map_name)) != map_name:
		place = LoadingView.city_place(map_name)
	_loading_view = LoadingView.make(LoadingView.picture_for(map_name, String(lines.get("art", ""))), place, String(lines.get("mode", "")), lines.get("brief", {}) if String(lines.get("map", map_name)) == map_name else {})
	_loading_view.shown = maxf(GameState.loading_shown, LoadingView.SCENE_SHARE * 0.5)
	_loading_view.progress = LoadingView.SCENE_SHARE
	_loading.add_child(_loading_view)
	add_child(_loading)
	await get_tree().process_frame
	await get_tree().process_frame


## The line's real progress while the district is finished: its facades on worker threads (to 0.9),
## then the look round (to 0.97).
func _loading_progress(p: float) -> void:
	if _loading_view and is_instance_valid(_loading_view):
		_loading_view.progress = maxf(_loading_view.progress, p)


func _hide_loading() -> void:
	# A district's facades are still being drawn (on worker threads): keep the screen up until
	# they are there; the game goes on underneath, answering the server.
	var district := map as CityMap
	if _loading and district and district.facades_pending:
		_loading_progress(0.55)
		if not district.facades_done.is_connected(_hide_loading):
			district.facades_done.connect(_hide_loading, CONNECT_ONE_SHOT)
			_follow_facades(district)
		return
	if _loading:
		_loading_progress(0.9)
		# The ground grid for the surface underfoot (RoadGrid: 0.3 s in Riyadh), under the screen.
		if map is CityMap and roads == null:
			roads = (map as CityMap).ground_grid()
		await _warm_view()
	if _loading:
		# The line full for a moment, then the match.
		_loading_progress(1.0)
		await RenderingServer.frame_post_draw
		_loading.queue_free()
		_loading = null
		_loading_view = null


## The facades' share of the line: 0.55 to 0.9 as their chunks are made.
func _follow_facades(district: CityMap) -> void:
	while _loading and district.facades_pending and is_inside_tree():
		_loading_progress(0.55 + 0.35 * district.facades_progress())
		await get_tree().process_frame


## Behind the loading screen, a look round from where play starts (WARM_TURNS ways, two frames
## each), so the map's shaders are compiled under the screen, not in the first second of play:
## that second ran 15 frames of 40-140 ms with nothing new on screen (`--wow-hitch`, Riyadh).
const WARM_TURNS := 8
func _warm_view() -> void:
	if is_server_only() or map == null or not is_inside_tree():
		return
	var before := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	# (In a city out to the far towers, pulled in to 3.5 km: their shader compiled here too.)
	cam.far = CityMap.SKY_SEEN if map is CityMap and (map as CityMap).has_skyline() else 1500.0
	add_child(cam)
	cam.global_position = (local_player.global_position if local_player else _spawn_point(0)) + Vector3(0.0, 1.6, 0.0)
	cam.current = true
	for i in WARM_TURNS:
		cam.rotation = Vector3(-0.08, TAU * i / WARM_TURNS, 0.0)
		for f in 2:
			await RenderingServer.frame_post_draw
	await _warm_materials(cam)
	cam.queue_free()
	if before and is_instance_valid(before):
		before.current = true


## And every other look of the map's things (each material with each kind of mesh: plain or many
## at once, its vertex layout, shadows or none), WARM_BATCH at a time, small, in front of the
## warm-up camera: the look round shows only what is near the start, and the phone's renderer
## (gl_compatibility) builds a shader the first time it draws it; met later, at a landing spot or
## round a corner, each one froze the game for a moment (the owner: most cities stutter).
const WARM_BATCH := 40
func _warm_materials(cam: Camera3D) -> void:
	# (And the props' squares a collapse looks in, made now under the loading screen: the first
	# building to fall made them, 23 ms in Jeddah on the cloud machine.)
	if map is CityMap:
		(map as CityMap)._props_index()
	var looks := warm_looks(map)
	# A match the night will fall on (Nightfall): its lamps, neon and night sky too, built here.
	var night_to_come: bool = nightfall.may() and not nightfall.turned
	if night_to_come:
		(map as CityMap).set_night(true)
		Grade._city_sky(_env, true)
		var seen := {}
		for look: Dictionary in looks:
			seen[_look_key(look)] = true
		looks.append_array(warm_looks(map).filter(func(look: Dictionary) -> bool: return not seen.has(_look_key(look))))
	# And the townsfolk's (their clothes' shader met first in a street, 1.2 s on a Jeddah walk),
	# drawn unskinned: the phone's renderer skins in a pass of its own, so a body's look is its
	# material's alone.
	if townsfolk and is_instance_valid(townsfolk):
		looks.append_array(warm_looks(townsfolk, true))
	# And the soldiers' (body, kit, guns and their far stand-ins: the gun past 8 m on low) and the
	# far crowd's figures: met first when the bots land round the player, each froze the phone a
	# moment, as the townsfolk's did (Dec 16). The player's own and one other's: every soldier
	# wears copies of the same materials (all 30 bots: 629 looks more, 15 s more under the screen
	# on the cloud machine), and the copies share their shaders.
	if _crowd == null:
		_crowd = FarCrowd.new()
		add_child(_crowd)
	var soldiers: Array[Node] = [_crowd]
	if local_player and is_instance_valid(local_player):
		soldiers.append(local_player)
	for id in players:
		if players[id] != local_player and is_instance_valid(players[id]):
			soldiers.append(players[id])
			break
	looks = merge_looks(looks, soldiers)
	# And a gun in a city's pattern (GunPaint): another player may come in with one mid-match.
	if local_player and is_instance_valid(local_player) and local_player.get("_soldier"):
		var body: Node = local_player.get("_soldier")
		looks.append_array(GunPaint.warm_looks([body.get("_rifle"), body.get("_pistol")]))
	if looks.is_empty():
		return
	var rig := Node3D.new()
	add_child(rig)
	rig.global_transform = cam.global_transform
	# By night a point light over the looks as well: the phone's renderer builds each material's
	# shader again the first time an omni light falls on it, and a burning wreck's glow
	# (WarDressing) froze the first frame it lit (tools/light_probe.gd, Jeddah cold: 1153 ms
	# against 486, Dec 14). By day the wrecks have no glow, so the lit looks are not built.
	var glow: OmniLight3D = null
	if TimeOfDay.is_night(time_of_day):
		glow = OmniLight3D.new()
		glow.omni_range = 8.0
		glow.light_energy = 0.05
		glow.shadow_enabled = false
		add_child(glow)
		glow.global_position = cam.global_transform * Vector3(0.0, 0.0, -2.0)
	var t0 := Time.get_ticks_msec()
	var at := 0
	while at < looks.size():
		for c in rig.get_children():
			c.queue_free()
		var n := mini(WARM_BATCH, looks.size() - at)
		for k in n:
			var look: Dictionary = looks[at + k]
			var node: GeometryInstance3D
			var mesh: Mesh = look["mesh"]
			if look["multi"]:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = look["colors"]
				mm.use_custom_data = look["custom"]
				mm.mesh = mesh
				mm.instance_count = 1
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				node = mmi
			else:
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				node = mi
			if look["material"]:
				node.material_override = look["material"]
			node.cast_shadow = look["shadow"]
			# Eight across, five up, three metres off, each in a 0.35 m box.
			var aabb := mesh.get_aabb()
			var size := maxf(maxf(aabb.size.x, aabb.size.y), maxf(aabb.size.z, 0.001))
			var sc := 0.35 / size
			var cell := Vector3(float(k % 8) - 3.5, float(k / 8) - 2.0, 0.0) * 0.42 + Vector3(0.0, 0.0, -3.0)
			node.transform = Transform3D(Basis.from_scale(Vector3.ONE * sc), cell - (aabb.get_center() * sc))
			rig.add_child(node)
		for f in 2:
			await RenderingServer.frame_post_draw
		at += n
	rig.queue_free()
	if night_to_come:
		(map as CityMap).set_night(false)
		Grade._city_sky(_env, false)
	if glow:
		glow.queue_free()
	print("[range:%s] warmed %d looks in %d ms" % [mode, looks.size(), Time.get_ticks_msec() - t0])


## The map's looks for _warm_materials: one per material, kind of mesh (plain, or a MultiMesh with
## or without colours and custom data), vertex layout and shadow setting; skinned meshes and
## things that are not meshes left out. [{mesh, material (or null: the mesh's own), multi, colors,
## custom, shadow}].
static func warm_looks(root: Node, skinned := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if root == null:
		return out
	var seen := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mesh: Mesh = null
		var multi := false
		var colors := false
		var custom := false
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if not skinned and (mi.skin or mi.get_parent() is Skeleton3D or mi.is_inside_tree() and not mi.skeleton.is_empty() and mi.get_node_or_null(mi.skeleton) is Skeleton3D):
				continue
			mesh = mi.mesh
		elif n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm == null:
				continue
			mesh = mm.mesh
			multi = true
			colors = mm.use_colors
			custom = mm.use_custom_data
		if mesh == null or not (mesh is ArrayMesh or mesh is PrimitiveMesh):
			continue
		var gi := n as GeometryInstance3D
		var shadow := gi.cast_shadow
		for si in mesh.get_surface_count():
			var mat: Material = gi.material_override
			if mat == null and n is MeshInstance3D:
				mat = (n as MeshInstance3D).get_surface_override_material(si)
			if mat == null:
				mat = mesh.surface_get_material(si)
			var fmt := 0
			if mesh is ArrayMesh:
				fmt = (mesh as ArrayMesh).surface_get_format(si) & (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_CUSTOM0 | Mesh.ARRAY_FORMAT_CUSTOM1)
			var key := [mat.get_instance_id() if mat else 0, multi, colors, custom, fmt, shadow]
			if seen.has(key):
				continue
			seen[key] = true
			# (A mesh of many surfaces is drawn whole with this one's material on all of them.)
			out.append({"mesh": mesh, "material": mat,
				"multi": multi, "colors": colors, "custom": custom, "shadow": shadow})
	return out


## `looks` and the skinned looks of each of `roots`, each material and mesh once (thirty bots wear
## the same few).
static func merge_looks(looks: Array[Dictionary], roots: Array[Node]) -> Array[Dictionary]:
	var seen := {}
	for look: Dictionary in looks:
		seen[_look_key(look)] = true
	for root: Node in roots:
		for look: Dictionary in warm_looks(root, true):
			var key := _look_key(look)
			if not seen.has(key):
				seen[key] = true
				looks.append(look)
	return looks


static func _look_key(look: Dictionary) -> Array:
	var mat: Material = look["material"]
	return [mat.get_instance_id() if mat else (look["mesh"] as Mesh).get_instance_id(), look["multi"], look["colors"], look["custom"], look["shadow"]]


func _set_status(key: String) -> void:
	status = key
	print("[range:%s] %s" % [mode, key])
	status_changed.emit(key)


# --- Server -----------------------------------------------------------------

## How many ports from the game's own a host tries before giving up (another copy of the game, or
## another app, holding the port left the player in an empty world with no way back: the
## playtest, Dec 19). A friend's room says which one it took (LanRoom.room_info).
const HOST_PORT_TRIES := 6
func _start_server() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	# (A host on a phone: the next ports; a dedicated server keeps its own.)
	if err != OK and mode == "host":
		for k in range(1, HOST_PORT_TRIES):
			peer = ENetMultiplayerPeer.new()
			err = peer.create_server(port + k, MAX_PLAYERS)
			if err == OK:
				print("[range:%s] port %d taken, listening on %d" % [mode, port, port + k])
				port += k
				break
	if err == OK:
		peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	if err != OK:
		push_error("Range server could not listen on port %d (error %d)" % [port, err])
		_set_status("range.failed")
		# Said, then back to the menu, as a lost server is.
		if ui_enabled:
			get_tree().create_timer(DROPPED_BACK).timeout.connect(func() -> void:
				if is_inside_tree():
					leave())
		return
	# Clients talk to the server only: it does not tell them of each other's connections, nor pass
	# one's calls on to another (the engine's default does both; everything a client needs to know
	# of the others is in the server's own snapshots and events).
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.multiplayer_peer = peer
	print("[range:%s] listening on port %d" % [mode, port])
	_caravan_schedule()
	_districts_load()
	_place_compasses()
	if match_mode in ["tdm", "op", "dom", "kc", "hp", "cp", "story", "case"]:
		tdm = TdmMatch.new(load(MATCH_RULES))
		_apply_mode_rules()
	if match_mode == "story":
		story = StoryDirector.new(self, _story_id())
	if tdm == null:
		# (A world with no match: its one haboob counts from the start. With a match, each match's play
		# starts its own, see _server_tick.)
		_haboob_schedule()
	if mode == "host":
		var p := _spawn(1, true)
		_peers[1] = _Peer.new()
		_peers[1].player = p
		if tdm:
			var code := _squad_code()
			if code != "":
				_squads[1] = code
			tdm.join(1, Squads.team_for(code, 1, _squads, tdm.teams))
			p.global_position = _team_spawn(tdm.team_of(1))
			_send_squad_mates()
	if lan and mode == "host":
		_lan_room = LanRoom.new()
		_lan_room.name = "LanRoom"
		add_child(_lan_room)
		_lan_room.count = _humans
		_lan_room.start_host(LanRoom.room_info(PROTOCOL, port, map_name, match_mode, _squad_code(), OS.get_model_name()))
	if tdm:
		_balance_bots()
		_set_status("range.connected")
		return
	if bot_count < 0:
		bot_count = int(GameState.cli.get("bots", RANGE_BOTS if map_name == "range" else 0)) if ui_enabled else 0
		# Training: a round with an end (steel, then the raid), not bots about for ever.
		# (--wow-bots=N asks for the old free range.)
		if map_name == "range" and ui_enabled and match_mode == "ffa" and not GameState.cli.has("bots"):
			drill = DrillPlay.new(self)
			bot_count = 0
	for i in bot_count:
		_add_bot(-(i + 1))
	_set_status("range.connected")


func _add_bot(id: int) -> void:
	var p := _spawn(id, false)
	p.global_position = _team_spawn(tdm.team_of(id)) if tdm else _ffa_spawn(id)
	p.yaw = PI
	_peers[id] = _Peer.new()
	_peers[id].player = p
	_bots[id] = BotBrain.new(p, 9001 + id if match_seed == 0 else hash([match_seed, 9001 + id]))
	# The match's bot level (Settings, or --wow-bots-level): most bots weak, a few better.
	var level := String(GameState.cli.get("bots-level", Settings.bot_difficulty))
	var roll := float(hash([match_seed, id, "skill"]) % 1000) / 1000.0
	(_bots[id] as BotBrain).skill = BotBrain.skill_for(level, roll)
	# One bot in four carries the marksman rifle.
	if -id % 4 == 3 and weapon_datas.size() > 2:
		p.loadout.choose_primary(2)
		p.loadout.refill()


## Free for all (as Call of Duty's): of SPAWN_TRIES places a player or bot could start at, the one
## farthest from the nearest living other body. Picked by number alone, a respawn in a city came
## 3.7-10 m from a bot five times in eight (`--wow-hitch`, Riyadh, 6 bots): killed every 7 s.
const SPAWN_TRIES := 12
func _ffa_spawn(id: int) -> Vector3:
	var places := PackedVector3Array()
	for k in SPAWN_TRIES:
		places.append(_bot_spawn(randi() % 8) if id < 0 else _spawn_point(randi() % 64))
	var others := PackedVector3Array()
	for o in players:
		if o != id and (players[o] as NetPlayer).alive:
			others.append((players[o] as Node3D).global_position)
	return farthest(places, others)


## Of `places`, the one whose nearest of `others` is farthest (the first, with no others).
static func farthest(places: PackedVector3Array, others: PackedVector3Array) -> Vector3:
	var best := places[0]
	var best_gap := -1.0
	for at in places:
		var gap := INF
		for o in others:
			gap = minf(gap, at.distance_to(o))
		if gap > best_gap:
			best_gap = gap
			best = at
	return best


func _bot_spawn(i: int) -> Vector3:
	if map_name == "range":
		return BOT_SPAWNS[i % BOT_SPAWNS.size()]
	if map is CityMap:
		return (map as CityMap).spawn_point(i * 7 + randi() % 5)
	# Town: the four gates.
	var gates := [Vector3(0, 0.1, 70), Vector3(0, 0.1, -70), Vector3(70, 0.1, 0), Vector3(-70, 0.1, 0)]
	return gates[i % gates.size()] + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))


## Players (not bots) on the server now.
func _humans() -> int:
	var n := 0
	for id in players:
		n += 1 if id > 0 else 0
	return n


## Team match: adds and removes bots so both teams have the rules' team size.
func _balance_bots() -> void:
	var lowest := -1
	for id in players:
		lowest = mini(lowest, id - 1)
	var change := tdm.balance_bots(lowest)
	for id: int in change["added"]:
		_add_bot(id)
	for id: int in change["removed"]:
		_bots.erase(id)
		_bot_last.erase(id)
		_peers.erase(id)
		_despawn(id)


## Server, a team match: everyone to a start place of their team (a new match, the start of play).
## Dealt out, not each chosen against everyone: 100 players by hundreds of points froze the server
## 2 to 6 s at every round's start. A team with more members than points has the rest beside the
## points (SpawnDeal), not two on one: they started inside each other.
func _deal_start_places() -> void:
	var dealt := [_team_points(0).duplicate(), _team_points(1).duplicate()]
	for pts: Array in dealt:
		pts.shuffle()
	var next := [0, 0]
	var placed := [[], []]
	for id in players:
		var team := tdm.team_of(id)
		var side := team % 2 if team >= 0 else -1
		var pts: Array = dealt[side] if side >= 0 else []
		# (A story's own places, not the map's team points: a player who had joined before
		# play started was dealt one of those, 200 m from the mission's start.)
		if story or pts.is_empty():
			(players[id] as NetPlayer).respawn(_team_spawn(team))
			continue
		var at := SpawnDeal.place_for(pts, next[side], placed[side], _spawn_room)
		(placed[side] as Array).append(at)
		(players[id] as NetPlayer).respawn(war_fight.start(id, at) if war_fight else at)
		next[side] += 1
		if match_mode == "op":
			(players[id] as NetPlayer).loadout.strip_primary()


## Whether a player can start at `at`, beside the spawn point `pt`: nothing solid between the two
## at chest height, and ground under it within a step (not inside a wall, not over a drop).
func _spawn_room(pt: Vector3, at: Vector3) -> bool:
	var chest := Vector3(0.0, 1.0, 0.0)
	if not _clear_way(pt + chest, at + chest):
		return false
	var down := PhysicsRayQueryParameters3D.create(at + chest, at - chest, 1)
	return not get_world_3d().direct_space_state.intersect_ray(down).is_empty()


## A free spawn point of `team`, as far as possible from the nearest living enemy (no
## spawn-trapping). A point someone already stands on is taken only when all are, so a whole team
## spawning at once gets one point each.
func _team_spawn(team: int) -> Vector3:
	if story:
		return story.spawn_for(team)
	var points: Array = _team_points(team)
	# (Someone not on a team yet, team -1, has no points: on the Riyadh operation's server a bot was
	# placed before its team was set, and points[0] stopped the script, 2026-12-12.)
	if points.is_empty():
		return _ffa_spawn(-1)
	# (A sample of them, not all: hundreds in an operation's area, each weighed against everyone.)
	if points.size() > TEAM_SPAWN_TRIES:
		points = points.duplicate()
		points.shuffle()
		points.resize(TEAM_SPAWN_TRIES)
	# (The case lying where a new one does counts as a zone.)
	var goal_at := hardpoint.position() if hardpoint else (case_run.start if case_run else Vector2.INF)
	var to_zone := goal_at != Vector2.INF and tdm != null and tdm.phase == TdmMatch.Phase.PLAYING \
			and team in [0, 1] and tdm.scores[team] - tdm.scores[1 - team] < tdm.limit() * TdmMatch.BEHIND
	if to_zone and map is CityMap and (tdm.scores[1 - team] - tdm.scores[team] >= tdm.limit() * TdmMatch.BEHIND
			or zone_starts.worse_off(goal_at, points, _team_points(1 - team))):
		points = points + zone_starts.close_to(goal_at, (map as CityMap).waypoints)
	var best: Vector3 = points[0]
	var best_score := -INF
	for pt: Vector3 in points:
		var nearest := SPAWN_SAFE
		var taken := false
		for id in players:
			var p: NetPlayer = players[id]
			var d := p.global_position.distance_to(pt)
			taken = taken or (p.alive and d < SPAWN_ROOM)
			if p.alive and tdm and tdm.team_of(id) != team:
				nearest = minf(nearest, d)
		# (Hardpoint, Landmark, Case Run: the shortest walk back to the zone, for a side not well ahead.)
		if to_zone:
			nearest = zone_starts.score(goal_at, pt, nearest)
		var score := nearest - (1000.0 if taken else 0.0) + randf() * 0.5
		if score > best_score:
			best = pt
			best_score = score
	return best


## Every start point of `team` on this map (a control point match: the landmark's own).
func _team_points(team: int) -> Array:
	if team < 0:
		return []
	# (A combat operation's many squads stand at the two sides' points before the plane: team % 2.)
	var side := team % 2
	var points: Array = TEAM_SPAWNS.get(map_name, TEAM_SPAWNS["range"])[side]
	if map is CityMap and not (map as CityMap).team_spawns[side].is_empty():
		points = (map as CityMap).team_spawns[side]
	# (Case Run's homes as the control point's: as long a walk from the landmark on both sides.
	# Team matches too: from the districts' ends the two sides started 550 to 600 m apart in Riyadh,
	# and 4 against 4 had not met after 90 s, the probe, Dec 19; round a landmark they start 110 to
	# 220 m apart.)
	# (Hardpoint too: from the districts' ends one side reached the first point long before the other
	# and held it, Cairo 122 to 0, the tester, Dec 19.)
	if match_mode in ["cp", "case", "tdm", "kc", "hp", "dom"] and map is CityMap:
		var near: Array = _cp_spawns()[side]
		if near.size() >= 3:
			points = near
	return points


## The bots' ways round where the match is fought, walked once a map, WAYS_USEC of it a tick (from
## the warm-up on).
const WAYS_REACH := 420.0
const WAYS_USEC := 1500
func _clear_ways() -> void:
	var graph: AStar3D = (map as CityMap)._open_graph
	if graph == null:
		return
	if _ways == null or _ways.graph != graph:
		var skip: Array[RID] = []
		for vid: int in vehicles:
			skip.append((vehicles[vid] as Vehicle).get_rid())
		for id: int in players:
			skip.append((players[id] as NetPlayer).get_rid())
		var centre: Vector2 = landmark().get("pos", fight_area().get_center())
		_ways = ClearWays.new(graph, get_world_3d().direct_space_state, centre, WAYS_REACH, skip)
	_ways.step(WAYS_USEC)


## A bot's way from where it stands, begun round whatever is parked or standing in front of it.
func _bot_way(from: Vector3, to: Vector3) -> Array:
	var way := (map as CityMap).route_open(from, to)
	return _ways.start(from, way, (map as CityMap).route_open.bind(to)) if _ways else way


## The middle (X/Z) of where `team` starts.
func _side_middle(team: int) -> Vector2:
	var pts: Array = _team_points(team)
	var c := Vector2.ZERO
	for q: Vector3 in pts:
		c += Vector2(q.x, q.z)
	return c / maxf(pts.size(), 1.0)


## The control point's spawns: the landmark's own (CityMap.landmark_sides: as long a walk to it on
## both sides, or as the crow flies where no such split exists; the districts' spawns are at their
## ends, 300 m and more from a landmark in the middle: over a minute's run).
const CP_SPAWN_FAR := CityMap.LANDMARK_FAR
func _cp_spawns() -> Array:
	var lm := landmark()
	return lm["spawns"] if lm.has("spawns") else [[], []]


## Who a bot fights: the other team in a team match, the humans otherwise.
## Server: bot `from_id` tells its teammates (other bots on its team; none without teams) that an
## enemy is at `at`. Counts the teammates who went to see (bot_reports).
var bot_reports := 0
func _bot_report(from_id: int, at: Vector3) -> void:
	if tdm == null:
		return
	for id: int in _bots:
		if id == from_id or tdm.enemies(from_id, id):
			continue
		if (_bots[id] as BotBrain).hear_report(at):
			bot_reports += 1


## A team's UAV (Call of Duty's: its sweep shows the enemy on the team's map) tells its bots too:
## every UAV_PING seconds while it is up, each of them not fighting goes to see its nearest enemy
## within UAV_REACH (further than a teammate's report carries).
const UAV_PING := 2.0
const UAV_REACH := 100.0
var _uav_ping_left := 0.0
var uav_reports := 0


func _uav_sweep(dt: float) -> void:
	_uav_ping_left -= dt
	if tdm == null or _uav_ping_left > 0.0:
		return
	_uav_ping_left = UAV_PING
	for id: int in _bots:
		var brain: BotBrain = _bots[id]
		if brain.target or not brain.body.alive or not uav_up(tdm.team_of(id)):
			continue
		var best := Vector3.INF
		for o in players:
			var p: NetPlayer = players[o]
			if not p.alive or not tdm.enemies(id, o):
				continue
			if best == Vector3.INF or p.global_position.distance_to(brain.body.global_position) < best.distance_to(brain.body.global_position):
				best = p.global_position
		if best != Vector3.INF and brain.hear_report(best, UAV_REACH):
			uav_reports += 1


# --- The falcon (docs/IDEAS.md, 1) -------------------------------------------------------

## Server and clients: the falcons in the air, by id (FalconSim: one message places each alike
## everywhere).
var falcons := {}
var _falcon_next := 1
## Server: when each player may release his falcon again (msec, Time.get_ticks_msec()).
var falcon_ready := {}
## Server: seconds to each falcon's next look, and how many looks found enemies (the tests).
var _falcon_ping := {}
var falcon_reports := 0
## Client (and a host): where our side's falcons saw enemies, [place, when (msec)]. The minimap
## shows each FALCON_SHOWN msec (a look every FalconSim.PING keeps them up while they stay out).
var falcon_marks: Array = []
const FALCON_SHOWN := 1600
var _falcon_nodes := {}


## Whether `id` is on the side of `bird`'s owner (himself, or his team in a team match).
func _falcon_friend(bird: FalconSim, id: int) -> bool:
	if id == bird.owner_id:
		return true
	return bird.team >= 0 and tdm != null and tdm.team_of(id) == bird.team


func _falcon_foe(bird: FalconSim, id: int) -> bool:
	return not _falcon_friend(bird, id)


## Server: `p` pressed FALCON. Released (true) when he stands on the ground, alive, out of a car,
## in a match that is playing, and his last one went COOLDOWN seconds ago; it goes to where his
## look meets the world (the ground under it when he looks at the sky), within REACH.
func _server_release_falcon(p: NetPlayer) -> bool:
	if not p.alive or p.knocked or p.in_vehicle != 0 or p.in_plane or p.freefall or p.chute:
		return false
	if tdm and tdm.phase != TdmMatch.Phase.PLAYING:
		return false
	var now := Time.get_ticks_msec()
	if now < int(falcon_ready.get(p.peer_id, 0)):
		return false
	var eye := p.eye_position()
	var dir := Hitscan.direction(p.yaw, p.pitch)
	var aim := eye + dir * float(_world_ray(eye, dir, FalconSim.REACH)["dist"])
	var down := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(aim + Vector3.UP, aim + Vector3.DOWN * 200.0, 1))
	aim.y = (down["position"] as Vector3).y if not down.is_empty() else p.global_position.y
	var bird := FalconSim.new()
	bird.id = _falcon_next
	_falcon_next += 1
	bird.owner_id = p.peer_id
	bird.team = tdm.team_of(p.peer_id) if tdm else -1
	bird.from = p.global_position + Vector3(0.0, FalconSim.ARM_UP, 0.0)
	bird.target = FalconSim.clamp_target(p.global_position, aim)
	bird.tick = _tick
	falcon_ready[p.peer_id] = now + int(FalconSim.COOLDOWN * 1000.0)
	falcons[bird.id] = bird
	_falcon_ping[bird.id] = 0.0
	_rpc_falcon.rpc(bird.to_array())
	_falcon_added(bird)
	return true


## Server: each falcon flies on; round its circle it looks every PING seconds, and the enemies in
## the open under it go to its side's maps (to those players only: the others are not sent them)
## and send its side's bots that are not fighting to look (as a UAV does).
func _falcon_step(dt: float) -> void:
	for fid: int in falcons.keys():
		var bird: FalconSim = falcons[fid]
		bird.t += dt
		if bird.done():
			_falcon_end(fid, false)
			continue
		if not bird.circling():
			continue
		_falcon_ping[fid] = float(_falcon_ping.get(fid, 0.0)) - dt
		if _falcon_ping[fid] > 0.0:
			continue
		_falcon_ping[fid] = FalconSim.PING
		var at := bird.position_at(bird.t)
		var seen := PackedVector3Array()
		for id in players:
			var o: NetPlayer = players[id]
			if o.alive and not o.in_plane and _falcon_foe(bird, id) and FalconSim.watches(bird.target, at, o.global_position, _falcon_clear):
				seen.append(o.global_position)
		if seen.is_empty():
			continue
		falcon_reports += 1
		_challenge(bird.owner_id, "falcon_spot")
		for peer: int in multiplayer.get_peers():
			if _falcon_friend(bird, peer):
				_rpc_falcon_seen.rpc_id(peer, seen)
		if local_player and _falcon_friend(bird, local_player.peer_id):
			_falcon_seen_here(seen)
		for id: int in _bots:
			var brain: BotBrain = _bots[id]
			if brain.target or not brain.body.alive or not _falcon_friend(bird, id):
				continue
			var best := seen[0]
			for v in seen:
				if v.distance_to(brain.body.global_position) < best.distance_to(brain.body.global_position):
					best = v
			brain.hear_report(best, FalconSim.REACH + FalconSim.SIGHT)


## A clear line for the falcon's eye: no wall, no roof, no smoke and no haboob's dust between.
func _falcon_clear(a: Vector3, b: Vector3) -> bool:
	if haboob and maxf(haboob.density_at(a, haboob.t), haboob.density_at(b, haboob.t)) > 0.3:
		return false
	return not smoke_between(a, b) and _clear_way(a, b)


# --- The town that remembers (docs/IDEAS.md 6) --------------------------------------------

## Server and clients: each quarter's standing (DistrictMemory: the server decides, clients read).
var districts := DistrictMemory.new()
## Server: whether it is kept with the world (a real game's server, not the tests'), and when its
## changes were last sent and it was last saved.
var _districts_kept := false
var _district_send := 0.0
var _district_save := 0.0
const DISTRICT_SEND := 2.0
const DISTRICT_SAVE := 60.0


## Free play in a town or a city: the streets remember (a team match's fighting is not held
## against them).
func _town_remembers() -> bool:
	return tdm == null and (map is CityMap or map is TownMap or GameState.cli.has("districts"))


func _districts_path() -> String:
	return "user://world/districts_%s.json" % map_name


## Server: the town's memory from the world it keeps (a real game's: not the tests' worlds unless
## asked for with --wow-districts).
func _districts_load() -> void:
	_districts_kept = (ui_enabled or GameState.cli.has("districts")) and not GameState.cli.has("no-districts")
	if townsfolk:
		townsfolk.standing_at = districts.standing_at
	if not _districts_kept or not FileAccess.file_exists(_districts_path()):
		return
	var m := DistrictMemory.from_dict(JSON.parse_string(FileAccess.get_file_as_string(_districts_path())), map_name)
	if m:
		districts = m
		if townsfolk:
			townsfolk.standing_at = districts.standing_at
		_show_districts()


## Written whole to a new file, then put in place of the old (never half a memory).
func _districts_save() -> void:
	DirAccess.make_dir_recursive_absolute("user://world")
	var tmp := _districts_path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(districts.to_dict(map_name), "\t"))
	f.close()
	DirAccess.rename_absolute(tmp, _districts_path())


func _district_step(dt: float) -> void:
	districts.step(dt)
	_district_send -= dt
	if _district_send <= 0.0:
		_district_send = DISTRICT_SEND
		var ch: Array = districts.take_changes()
		if not (ch[1] as PackedFloat32Array).is_empty():
			_rpc_districts.rpc(ch[0], ch[1])
			_show_districts()
	if _districts_kept:
		_district_save -= dt
		if _district_save <= 0.0:
			_district_save = DISTRICT_SAVE
			_districts_save()


@rpc("authority", "call_remote", "reliable")
func _rpc_districts(keys: PackedInt32Array, values: PackedFloat32Array) -> void:
	districts.apply(keys, values)
	_show_districts()


## Where there is a screen: the shops' shutters down or up by each quarter's mood.
func _show_districts() -> void:
	if is_server_only() or not (map is CityMap):
		return
	(map as CityMap).set_shutters(func(q: Vector2i) -> String: return DistrictMemory.mood(float(districts.cells.get(q, DistrictMemory.START))))


# --- A compass to find (navigating by the stars, docs/IDEAS.md 7) ------------------------------

## Client: whether this player has found a compass in this world (his character keeps one for good).
var compass_carried := false
signal compass_found


## Server: free play in a town or a city: COMPASSES compasses in open houses (the same houses each
## time: the map's own order), each on the spot one stands at inside (--wow-compass for others).
func _place_compasses() -> void:
	if tdm != null or not (map is CityMap or map is TownMap or GameState.cli.has("compass")):
		return
	var spots: Array[Vector3] = []
	if map is CityMap:
		for hs: Dictionary in (map as CityMap).house_spots:
			if not hs.get("roof", false):
				spots.append(hs["to"])
	elif map is TownMap:
		var tw: PackedVector3Array = (map as TownMap).waypoints
		for i in range(0, tw.size(), 5):
			spots.append(tw[i])
	else:
		spots = [Vector3(6, 0, -6), Vector3(-6, 0, 6), Vector3(12, 0, 12)]
	if spots.is_empty():
		return
	var laid: Array = []
	var step := maxi(1, spots.size() / COMPASSES)
	for k in mini(COMPASSES, spots.size()):
		var at: Vector3 = spots[(k * step + step / 2) % spots.size()]
		var pid := _next_pickup
		_next_pickup += 1
		var pos := Vector3(at.x, at.y - 0.05 if map is CityMap else _ground_y(at.x, at.z), at.z)
		_add_pickup(pid, KIND_COMPASS, 0, 0, pos, float(k) * 1.7)
		# (Placed, not dropped: it lies there until someone takes it.)
		_pickups[pid]["loot"] = true
		laid.append([pid, KIND_COMPASS, 0, 0, pos, float(k) * 1.7])
	_send_pickups(laid)


@rpc("authority", "call_remote", "reliable")
func _rpc_compass_found() -> void:
	_compass_found()


## This player has a compass now: on his character for good (saved), and the HUD says so.
func _compass_found() -> void:
	compass_carried = true
	var ch: CharacterData = GameState.character
	if ch and not ch.inventory.has("item.compass"):
		ch.inventory.append("item.compass")
		GameState.save_game()
	compass_found.emit()


# --- The caravan (docs/IDEAS.md 5) ---------------------------------------------------------

## Server and clients: the caravan on the road (CaravanSim), or null.
var caravan: CaravanSim
var _caravan_next := 1
## Server: the tick the match's caravan sets out (-1: none to come), its guards (bot ids), who
## has attacked it, the tick it is taken off the road (after it arrived or was raided), the
## payments made (transaction ids), and when its place was last sent.
var _caravan_due := -1
var _caravan_guards: Array[int] = []
var _caravan_hostile := {}
var _caravan_end_at := -1
var caravan_paid := {}
var _caravan_sync := 0.0
## Server: who is hunted, until when (msec); clients: where each was last seen, [place, msec].
var hunted := {}
var hunted_marks := {}
var _hunted_ping := 0.0
const CARAVAN_FROM := 60.0
const CARAVAN_TO := 180.0
const CARAVAN_GUARDS := 3
## Seconds it stays on the road after it arrived or was raided, and between its place's updates.
const CARAVAN_LINGER := 15.0
const CARAVAN_SYNC := 2.0


## Server: one caravan a match where there are roads to walk (a town, a city: free play, not a
## team match), at a time no one knows (--wow-caravan=S: S seconds in; --wow-no-caravan: none).
## Not in the tests' worlds unless asked for.
func _caravan_schedule() -> void:
	if tdm or GameState.cli.has("no-caravan") or (not ui_enabled and not GameState.cli.has("caravan")):
		return
	if not (map is CityMap or map is TownMap) and not GameState.cli.has("caravan"):
		return
	var secs := float(GameState.cli.get("caravan", randf_range(CARAVAN_FROM, CARAVAN_TO)))
	_caravan_due = _tick + int(secs * Engine.physics_ticks_per_second)


## The ground's height at (x, z) (the world's first surface down from high up).
func _ground_y(x: float, z: float) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -50.0, z), 1))
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0


## A road for it: from a street point to the furthest one within the play area, along the
## streets (a town's or a city's); on the range, across it.
func _caravan_road() -> Array:
	var pts := PackedVector3Array()
	var way := Callable()
	var centre := Vector2.ZERO
	var half := MAP_HALF
	if map is CityMap:
		pts = (map as CityMap).waypoints
		way = (map as CityMap).route
		centre = (map as CityMap).play_centre()
		half = (map as CityMap).area_half
	elif map is TownMap:
		pts = (map as TownMap).waypoints
		way = Townsfolk.route
		half = TownMap.HALF
	var inside: Array = []
	for p in pts:
		if Vector2(p.x, p.z).distance_to(centre) < half * 0.85:
			inside.append(p)
	if inside.size() < 2:
		return [Vector3(-MAP_HALF * 0.8, 0.0, 20.0), Vector3(MAP_HALF * 0.8, 0.0, 20.0)]
	var a: Vector3 = inside[randi() % inside.size()]
	var b: Vector3 = a
	for p: Vector3 in inside:
		if p.distance_to(a) > b.distance_to(a):
			b = p
	return [a] + way.call(a, b)


## Server: a caravan sets out along `points` (the road chosen here when none is given), with its
## guards. Every client is told.
func start_caravan(points: Array = []) -> void:
	var pts := points if not points.is_empty() else _caravan_road()
	if pts.size() < 2:
		return
	_end_caravan()
	caravan = CaravanSim.make(_caravan_next, CaravanSim.densify(pts, _ground_y))
	_caravan_next += 1
	caravan.tick = _tick
	_caravan_hostile.clear()
	_caravan_end_at = -1
	for i in CARAVAN_GUARDS:
		var gid := -1
		while _peers.has(gid):
			gid -= 1
		_add_bot(gid)
		_caravan_guards.append(gid)
		var cam: Array = caravan.camel(mini(i, CaravanSim.CAMELS - 1))
		var side := Basis(Vector3.UP, float(cam[1])) * Vector3(2.5 if i % 2 == 0 else -2.5, 0.0, 0.0)
		(players[gid] as NetPlayer).global_position = (cam[0] as Vector3) + side + Vector3(0.0, 0.3, 0.0)
	_rpc_caravan.rpc(caravan.to_array())
	caravan_changed.emit(caravan.state)


## Server and clients: each camel solid (a capsule along its body, its legs' height clear under
## it is not: one cannot walk under or through), moved with the caravan's place here. Bullets stop
## in them too.
var _camel_bodies: Array[AnimatableBody3D] = []


func _camel_colliders() -> void:
	if caravan == null:
		for b in _camel_bodies:
			b.queue_free()
		_camel_bodies.clear()
		return
	if _camel_bodies.is_empty():
		for i in CaravanSim.CAMELS:
			var b := AnimatableBody3D.new()
			b.sync_to_physics = false
			b.collision_layer = 1
			b.collision_mask = 0
			b.set_meta("surface", RangeFx.Surface.FLESH)
			var cs := CollisionShape3D.new()
			var cap := CapsuleShape3D.new()
			cap.radius = 0.55
			cap.height = 2.7
			cs.shape = cap
			cs.rotation.x = PI * 0.5
			cs.position = Vector3(0.0, 1.5, -0.25)
			b.add_child(cs)
			# The legs: one cannot walk under it.
			var legs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.7, 1.1, 1.5)
			legs.shape = box
			legs.position = Vector3(0.0, 0.55, 0.0)
			b.add_child(legs)
			add_child(b)
			_camel_bodies.append(b)
	for i in _camel_bodies.size():
		var cam: Array = caravan.camel(i)
		_camel_bodies[i].global_transform = Transform3D(Basis(Vector3.UP, float(cam[1])), cam[0])


## Where guard `id` keeps: beside the camel it walks with, on its side.
func _guard_post(id: int) -> Vector3:
	var i := _caravan_guards.find(id)
	var cam: Array = caravan.camel(mini(i, CaravanSim.CAMELS - 1))
	return (cam[0] as Vector3) + Basis(Vector3.UP, float(cam[1])) * Vector3(2.5 if i % 2 == 0 else -2.5, 0.0, 0.0)


## The guards' enemies: those who have attacked the caravan, alive.
func _caravan_enemies() -> Array:
	var out := []
	for id: int in _caravan_hostile:
		if players.has(id) and (players[id] as NetPlayer).alive:
			out.append(players[id])
	return out


func _caravan_step(dt: float) -> void:
	_hunted_step(dt)
	if caravan == null:
		if _caravan_due >= 0 and _tick >= _caravan_due:
			_caravan_due = -1
			start_caravan()
		return
	if _caravan_end_at >= 0:
		if _tick >= _caravan_end_at:
			_end_caravan()
		return
	var arrived := caravan.step(dt)
	caravan.tick = _tick
	var lead := caravan.lead()
	var guards_up := _caravan_guards.any(func(g: int) -> bool: return players.has(g) and (players[g] as NetPlayer).alive)
	# At the lead camel: while it is guarded, an attacker; once its guards are down, its raider.
	for id: int in players:
		var p: NetPlayer = players[id]
		if not p.alive or _caravan_guards.has(id) or p.global_position.distance_to(lead) > CaravanSim.RAID_REACH:
			continue
		if guards_up:
			_caravan_hostile[id] = true
		elif caravan.state == CaravanSim.State.MOVING:
			_caravan_raid(id)
			return
	if arrived:
		for id: int in players:
			var p: NetPlayer = players[id]
			if id > 0 and p.alive and not _caravan_hostile.has(id) and p.global_position.distance_to(lead) <= CaravanSim.ESCORT_RANGE:
				_caravan_pay(id, "escort", CaravanSim.ESCORT_XP)
				_challenge(id, "caravan_saved")
		if _town_remembers():
			districts.change(lead, DistrictMemory.ESCORT)
		_caravan_end_at = _tick + int(CARAVAN_LINGER * Engine.physics_ticks_per_second)
		_rpc_caravan.rpc(caravan.to_array())
		caravan_changed.emit(caravan.state)
		return
	_caravan_sync -= dt
	if _caravan_sync <= 0.0:
		_caravan_sync = CARAVAN_SYNC
		_rpc_caravan_at.rpc(caravan.distance, caravan.state, _tick)


## Server: `id` has stopped the caravan: its cargo his, and he is hunted.
func _caravan_raid(id: int) -> void:
	caravan.state = CaravanSim.State.RAIDED
	_caravan_end_at = _tick + int(CARAVAN_LINGER * Engine.physics_ticks_per_second)
	if _town_remembers():
		districts.change(caravan.lead(), DistrictMemory.RAID)
	_caravan_pay(id, "raid", CaravanSim.RAID_XP)
	hunted[id] = Time.get_ticks_msec() + int(CaravanSim.HUNTED * 1000.0)
	_hunted_ping = 0.0
	_rpc_caravan.rpc(caravan.to_array())
	_rpc_caravan_news.rpc("raided", id)
	caravan_changed.emit(caravan.state)
	caravan_news.emit("raided", id)


## Server: pays `id` once for this caravan (its transaction id), on his own side.
func _caravan_pay(id: int, kind: String, xp: int) -> void:
	var t := CaravanSim.txn(caravan.id, id, kind)
	if caravan_paid.has(t) or id <= 0:
		return
	caravan_paid[t] = true
	if local_player and id == local_player.peer_id:
		_take_payment(t, xp, kind)
	else:
		_rpc_caravan_reward.rpc_id(id, t, xp, kind)


## Takes a caravan's payment on this side (once: the character keeps the ids it has taken).
func _take_payment(t: String, xp: int, kind: String) -> void:
	var ch: CharacterData = GameState.character
	var fresh := true
	if ch and GameState.config:
		fresh = ch.take_payment(t, float(xp), GameState.config)
		if fresh:
			GameState.save_game()
	if fresh:
		caravan_paid_here.emit(kind, xp)


func _end_caravan() -> void:
	for g: int in _caravan_guards:
		if _bots.has(g):
			_remove_bot(g)
	_caravan_guards.clear()
	_caravan_hostile.clear()
	_caravan_end_at = -1
	if caravan:
		caravan = null
		_rpc_caravan.rpc([])
		caravan_changed.emit(-1)


## Server: once a second, where each hunted player is goes to everyone.
func _hunted_step(dt: float) -> void:
	_hunted_ping -= dt
	if hunted.is_empty() or _hunted_ping > 0.0:
		return
	_hunted_ping = 1.0
	var now := Time.get_ticks_msec()
	var ids := PackedInt32Array()
	var at := PackedVector3Array()
	for id: int in hunted.keys():
		if now > int(hunted[id]) or not players.has(id):
			hunted.erase(id)
			continue
		if (players[id] as NetPlayer).alive:
			ids.append(id)
			at.append((players[id] as NetPlayer).global_position)
	if ids.is_empty():
		return
	_rpc_hunted.rpc(ids, at)
	if local_player:
		_hunted_here(ids, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_caravan(a: Array) -> void:
	caravan = CaravanSim.from_array(a) if not a.is_empty() else null
	caravan_changed.emit(caravan.state if caravan else -1)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_caravan_at(distance: float, state: int, at_tick: int) -> void:
	if caravan == null:
		return
	var was := caravan.state
	caravan.distance = clampf(distance, 0.0, caravan.length())
	caravan.state = clampi(state, 0, 2)
	caravan.tick = at_tick
	if was != caravan.state:
		caravan_changed.emit(caravan.state)


@rpc("authority", "call_remote", "reliable")
func _rpc_caravan_news(kind: String, who: int) -> void:
	caravan_news.emit(kind, who)


@rpc("authority", "call_remote", "reliable")
func _rpc_caravan_reward(t: String, xp: int, kind: String) -> void:
	if t.length() <= 80:
		_take_payment(t, clampi(xp, 0, 10000), kind)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_hunted(ids: PackedInt32Array, at: PackedVector3Array) -> void:
	_hunted_here(ids, at)


func _hunted_here(ids: PackedInt32Array, at: PackedVector3Array) -> void:
	var now := Time.get_ticks_msec()
	for i in mini(ids.size(), at.size()):
		hunted_marks[ids[i]] = [at[i], now]


# --- The city's light in your hand (docs/IDEAS.md 8) -----------------------------------------

## The city's lamps and quarters by night (CityLights, on the map), or null: by day, in the desert, in a
## mode whose rules switch it off, with --wow-no-lights.
func city_lights() -> CityLights:
	if not map is CityMap or not (map as CityMap).night or GameState.cli.has("no-lights") or (tdm and not tdm.rules.lights):
		return null
	return (map as CityMap).lights


## Someone who has just fired is seen by his own flash (server: the tick of each one's last shot).
const FLASH_SEEN := 1.2
var _fired_at := {}
func lit_share(p: NetPlayer) -> float:
	var l := city_lights()
	if l == null:
		return 1.0
	if _tick - int(_fired_at.get(p.peer_id, -100000)) < FLASH_SEEN * Engine.physics_ticks_per_second:
		return AiSenses.light_sight(1.0)
	return AiSenses.light_sight(l.light_at(p.global_position))


## Server: a round from `from` along `dir` that flew `dist`: the lamp it went through goes out.
func _lights_hit(from: Vector3, dir: Vector3, dist: float) -> void:
	if radios():
		var set_hit := radios().hit(from, dir, dist)
		if set_hit >= 0:
			_break_radios(PackedInt32Array([set_hit]))
	var l := city_lights()
	if l == null:
		return
	var i := l.hit(from, dir, dist)
	if i >= 0:
		_put_out(PackedInt32Array([i]))


func _put_out(which: PackedInt32Array) -> void:
	_rpc_lights_out.rpc(which)
	_rpc_lights_out(which)


@rpc("authority", "call_remote", "reliable")
func _rpc_lights_out(which: PackedInt32Array) -> void:
	if not map is CityMap or (map as CityMap).lights == null:
		return
	var city := map as CityMap
	for i in which:
		if i < 0 or i >= city.lights.broken.size() or city.lights.broken[i]:
			continue
		city.lights.broken[i] = 1
		city.show_light(i)
		if _fx and not is_server_only():
			_fx.glass_out(city.lights.spots[i])
	city.repaint_lights(which)


## Server: `p` at a power box: his quarter goes dark, or is lit again.
func _server_use_power(p: NetPlayer) -> bool:
	var l := city_lights()
	var q := l.box_near(p.global_position) if l else -1
	if q < 0:
		return false
	_set_power(q, not l.power[q], p.peer_id)
	return true


func _set_power(q: int, on: bool, by: int) -> void:
	_rpc_power.rpc(q, on, by)
	_rpc_power(q, on, by)


@rpc("authority", "call_remote", "reliable")
func _rpc_power(q: int, on: bool, by: int) -> void:
	if not map is CityMap or (map as CityMap).lights == null or q < 0 or q > 3:
		return
	var city := map as CityMap
	city.lights.set_power(q, on)
	city.show_lights()
	if is_server_only():
		return
	var box: Array = city.lights.boxes[q]
	if _fx and not box.is_empty():
		_fx.play_3d("power_on" if on else "power_off", box[0], 6.0, 0.0)
	if _hud:
		var place := tr("lights.quarter_%d" % q)
		if by == 0 and nightfall.t >= 0.0 and nightfall.t < Nightfall.NIGHT:
			# (The lamps coming on at dusk, one quarter after another: said once, Nightfall.)
			pass
		elif by == 0:
			_hud.message(Loc.fmt("lights.back", {"place": place}))
		else:
			_hud.message(Loc.fmt("lights.on_by" if on else "lights.off_by", {"name": _hud._name_of(by), "place": place}), "" if on else "warn")


## The whole of it: a new match, or one who has just joined.
@rpc("authority", "call_remote", "reliable")
func _rpc_lights(state: Array) -> void:
	if map is CityMap and (map as CityMap).lights and state.size() == 2:
		(map as CityMap).lights.from_array(state)
		(map as CityMap).show_lights()


func _lights_step(dt: float) -> void:
	var l := city_lights()
	if l:
		for q in l.tick(dt):
			_set_power(q, true, 0)


## Server: a new match starts with every lamp whole.
func _lights_restore() -> void:
	var l := city_lights()
	if l and not l.is_whole():
		var whole := [PackedInt32Array(), 0]
		_rpc_lights.rpc(whole)
		_rpc_lights(whole)


## The power box the local player could use: {"on"} (empty: none in reach).
func power_in_reach() -> Dictionary:
	var l := city_lights()
	if l == null or local_player == null or not local_player.alive:
		return {}
	var q := l.box_near(local_player.global_position)
	return {} if q < 0 else {"on": l.power[q]}


# --- The one under protection (docs/IDEAS.md 9) ------------------------------------------------

## The houses that take a wounded player in (Havens, on the map; HavenPlay the session's side), or null:
## in the desert, in a story, in a mode whose rules switch it off, with --wow-no-havens.
var haven_play := HavenPlay.new(self)
func havens() -> Havens:
	if not map is CityMap or story or GameState.cli.has("no-havens") or (tdm and not tdm.rules.havens):
		return null
	var h := (map as CityMap).havens
	return null if h.houses.is_empty() else h


## The prints in the sand (Trail; docs/IDEAS.md 10; --wow-no-trails), and who reads them.
var trail_play := TrailPlay.new(self)


## The pigeons that whoever runs into them puts up (Flocks; docs/IDEAS.md 11; --wow-no-flocks).
var flock_play := FlockPlay.new(self)


## The radios by the doors (Radios; --wow-no-radios), or null off the cities.
func radios() -> Radios:
	return (map as CityMap).radios if map is CityMap and not GameState.cli.has("no-radios") else null


## Server: these radios are shot to pieces.
func _break_radios(which: PackedInt32Array) -> void:
	if which.is_empty():
		return
	var now := radios().broken.duplicate()
	for i in which:
		now[i] = 1
	_rpc_radios.rpc(now)
	_rpc_radios(now)


## Which are broken now: after a shot, at a new match, or for one who has just joined.
@rpc("authority", "call_remote", "reliable")
func _rpc_radios(broken: PackedByteArray) -> void:
	var r := radios()
	if r == null or broken.size() != r.broken.size():
		return
	var was := r.broken
	r.broken = broken
	var view := (map as CityMap).radio_view
	for i in broken.size():
		if was[i] == broken[i]:
			continue
		if view:
			view.show_set(i)
		if broken[i] and _fx and not is_server_only():
			_fx.glass_out(r.places[i][0])


## Whether radio `i` has its power: by night its quarter's.
func _radio_live(i: int) -> bool:
	var l := city_lights()
	var at: Vector3 = radios().places[i][0]
	return l == null or l.power[l.quarter_of(Vector2(at.x, at.z))]


## Server: these flocks go up, for everyone.
func tell_flocks(which: PackedInt32Array) -> void:
	_rpc_flocks.rpc(which)
	_rpc_flocks(which)


@rpc("authority", "call_remote", "reliable")
func _rpc_flocks(which: PackedInt32Array) -> void:
	flock_play.told(which)


## Server: something happened at house `i`: "knock", "in" (taken in; its lantern goes out) or "out" (by
## door `d`), to `id`.
func tell_haven(what: String, i: int, d: int, id: int) -> void:
	_rpc_haven.rpc(what, i, d, id)
	_rpc_haven(what, i, d, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_haven(what: String, i: int, d: int, id: int) -> void:
	var h := havens()
	if h == null or i < 0 or i >= h.houses.size() or d < 0 or d > 1:
		return
	var me := local_player != null and local_player.peer_id == id
	var at := h.step_of(i, d, 0.2)
	if what == "in":
		h.used[i] = 1
		(map as CityMap).show_haven(i)
	if me:
		haven_play.told(what, i)
	if is_server_only():
		return
	if _fx:
		_fx.play_3d("knock" if what == "knock" else "haven_door", Vector3(at.x, 1.3, at.y), 7.0 if what == "knock" else 0.0)
	if me and _hud and what == "in":
		_hud.message(tr("haven.welcome"), "good")


## All of them: a new match, or one who has just joined.
@rpc("authority", "call_remote", "reliable")
func _rpc_havens(used: PackedByteArray) -> void:
	var h := havens()
	if h == null or used.size() != h.used.size():
		return
	h.restore()
	h.used = used
	haven_play.clear()
	(map as CityMap).show_havens()


## Server: a new match starts with every lantern lit.
func _havens_restore() -> void:
	haven_play.clear()
	var h := havens()
	if h and not h.is_whole():
		var none := PackedByteArray()
		none.resize(h.used.size())
		_rpc_havens.rpc(none)
		_rpc_havens(none)


# --- The haboob (docs/IDEAS.md 2) ---------------------------------------------------------

## Server and clients: the haboob on its way or here (HaboobSim), or null.
var haboob: HaboobSim
## Server: the tick the match's haboob starts at (-1: none to come).
var _haboob_due := -1
## When in a match it comes (seconds after the server starts), at random: no one knows.
const HABOOB_FROM := 180.0
const HABOOB_TO := 420.0


## Server: whether this world may have a haboob: not with --wow-no-haboob, not in the tests' worlds
## (ui_enabled false) unless asked for with --wow-haboob, and not in a mode whose rules switch it off.
func _haboob_wanted() -> bool:
	if GameState.cli.has("no-haboob") or (not ui_enabled and not GameState.cli.has("haboob")):
		return false
	return tdm == null or tdm.rules.haboob


## Server: one haboob this match, at a time no one knows (--wow-haboob=S: S seconds in): called as
## each match starts play (and once at the start of a world with no match). It came once per server
## run before, counted from the server's start, whatever the match was doing then.
func _haboob_schedule() -> void:
	_haboob_due = -1
	if not _haboob_wanted():
		return
	var secs := float(GameState.cli.get("haboob", randf_range(HABOOB_FROM, HABOOB_TO)))
	_haboob_due = _tick + int(secs * Engine.physics_ticks_per_second)


## Server: a new match starts with clear air: none to come, and one still about is gone.
func _haboob_end() -> void:
	_haboob_due = -1
	if haboob != null:
		haboob = null
		_rpc_haboob.rpc([])
		haboob_changed.emit(false)


## The ground a haboob crosses here: [centre, half its width].
func _haboob_area() -> Array:
	if map is CityMap:
		return [(map as CityMap).play_centre(), (map as CityMap).area_half]
	if map is TownMap:
		return [Vector2.ZERO, TownMap.HALF]
	return [Vector2.ZERO, MAP_HALF]


## Server: a haboob travelling `travel` across the map, `at_t` seconds along already (tests and
## pictures start one part way). Every client is told.
func start_haboob(travel: Vector2, at_t := 0.0) -> void:
	var area := _haboob_area()
	haboob = HaboobSim.across(area[0], area[1], travel)
	haboob.t = at_t
	haboob.tick = _tick - int(at_t * Engine.physics_ticks_per_second)
	_rpc_haboob.rpc(haboob.to_array())
	haboob_changed.emit(true)


func _haboob_step(dt: float) -> void:
	if haboob == null:
		if _haboob_due >= 0 and _tick >= _haboob_due:
			_haboob_due = -1
			start_haboob(HaboobSim.travel_dir(_wind_now, randf() * TAU))
		return
	haboob.t += dt
	if haboob.done():
		haboob = null
		_rpc_haboob.rpc([])
		haboob_changed.emit(false)


@rpc("authority", "call_remote", "reliable")
func _rpc_haboob(a: Array) -> void:
	haboob = HaboobSim.from_array(a)
	haboob_changed.emit(haboob != null)


## Server: a falcon is gone (its time up, or `shot` down).
func _falcon_end(fid: int, shot: bool) -> void:
	falcons.erase(fid)
	_falcon_ping.erase(fid)
	_rpc_falcon_gone.rpc(fid, shot)
	_falcon_gone_here(fid, shot)


@rpc("authority", "call_remote", "reliable")
func _rpc_falcon(a: Array) -> void:
	var bird := FalconSim.from_array(a)
	if bird.alive:
		falcons[bird.id] = bird
		_falcon_added(bird)


@rpc("authority", "call_remote", "reliable")
func _rpc_falcon_gone(fid: int, shot: bool) -> void:
	falcons.erase(fid)
	_falcon_gone_here(fid, shot)


@rpc("authority", "call_remote", "unreliable")
func _rpc_falcon_seen(seen: PackedVector3Array) -> void:
	_falcon_seen_here(seen)


func _falcon_seen_here(seen: PackedVector3Array) -> void:
	var now := Time.get_ticks_msec()
	for v in seen:
		falcon_marks.append([v, now])
	while falcon_marks.size() > 64 or (not falcon_marks.is_empty() and now - int(falcon_marks[0][1]) > FALCON_SHOWN):
		falcon_marks.pop_front()


## A falcon went up: drawn where there is a screen, and told to the HUD.
func _falcon_added(bird: FalconSim) -> void:
	if _fx != null:
		var model := FalconModel.new(bird)
		model.name = "Falcon%d" % bird.id
		add_child(model)
		model.place(bird.t, 0.0)
		_falcon_nodes[bird.id] = model
	falcon_released.emit(bird.owner_id, bird.team)


func _falcon_gone_here(fid: int, shot: bool) -> void:
	var model: FalconModel = _falcon_nodes.get(fid)
	_falcon_nodes.erase(fid)
	if model == null:
		return
	if shot and _fx:
		_fx.impact(model.global_position, Vector3.UP, RangeFx.Surface.FLESH)
	model.queue_free()


## Client: the falcons fly on between the server's messages, at the time this client shows the
## others (FalconSim.tick); a lost "gone" ends them a little after their time is up.
func _falcon_client_step(dt: float) -> void:
	for fid: int in falcons.keys():
		var bird: FalconSim = falcons[fid]
		bird.t = maxf(_render_time - float(bird.tick) * dt, 0.0)
		if bird.t > bird.out_time() + FalconSim.CIRCLE_TIME + 2.0:
			falcons.erase(fid)
			_falcon_gone_here(fid, false)


func _falcon_draw(dt: float) -> void:
	for fid: int in _falcon_nodes:
		var bird: FalconSim = falcons.get(fid)
		if bird:
			(_falcon_nodes[fid] as FalconModel).place(bird.t, dt)


## (`cache`: the lists already made this tick, by team. Made for each bot as it thought, 100
## players asked of each, it was 4.7 ms of a 100-player server's tick, more than the thinking.)
func _bot_enemies(bot_id: int, cache := {}) -> Array:
	if bots_oblivious:
		return []
	# A stealth step of a story (StoryMission "unseen"): the allies hold their fire (they see no one),
	# and the sentries read only the player, never the allies: it is the player who must stay unseen.
	var stealth := story != null and story.is_stealth()
	if stealth and bot_id in story.friends:
		return []
	var team := tdm.team_of(bot_id) if tdm else -2
	if cache.has(team):
		return cache[team]
	var out := []
	for id in players:
		if stealth and team == 1 and id in story.friends:
			continue
		var their := tdm.team_of(id) if tdm else -2
		if (tdm and team >= 0 and their >= 0 and their != team) or (tdm == null and id > 0):
			out.append(players[id])
	cache[team] = out
	return out


## In a team match a bot's patrol points are the ones nearer the enemy's spawns than its own
## team's (cached per team): the teams push towards each other instead of wandering, so on a
## big map they meet in about the time they would in the town.
func _push_patrol(patrol: PackedVector3Array, team: int) -> PackedVector3Array:
	# (A bot with no team yet, -1, keeps its own patrol: 1 - team was index 2, 2026-12-12.)
	if team < 0:
		return patrol
	# (A combat operation's squads: the side its points are on.)
	team = team % 2
	var key := "%d_%d" % [team, patrol.size()]
	if _push_cache.has(key):
		return _push_cache[key]
	var mine := Vector3.ZERO
	var theirs := Vector3.ZERO
	var own_pts: Array = TEAM_SPAWNS.get(map_name, TEAM_SPAWNS["range"])[team]
	var foe_pts: Array = TEAM_SPAWNS.get(map_name, TEAM_SPAWNS["range"])[1 - team]
	if map is CityMap:
		own_pts = (map as CityMap).team_spawns[team]
		foe_pts = (map as CityMap).team_spawns[1 - team]
	for q: Vector3 in own_pts:
		mine += q / own_pts.size()
	for q: Vector3 in foe_pts:
		theirs += q / foe_pts.size()
	var out := PackedVector3Array()
	for q in patrol:
		if q.distance_to(theirs) < q.distance_to(mine):
			out.append(q)
	if out.is_empty():
		out = patrol
	_push_cache[key] = out
	return out


## Team matches where a bot on patrol is sent towards the nearest enemy every HUNT_EVERY s.
const HUNT_MODES := ["tdm", "kc"]
const HUNT_EVERY := 8.0
const HUNT_MISS := 12.0
## Nearer than this the hunt goes to the enemy's own spot (no miss) and is asked again every
## HUNT_NEAR_EVERY s: sent 12 m off, two bots 4 to 9 m apart stood a wall apart for a minute,
## each looking round where it was sent (the probe, Dec 19).
const HUNT_NEAR := 40.0
const HUNT_NEAR_EVERY := 3.0
## The nearest living enemy of bot `id` (INF: none).
## Kill Confirmed: who runs for which tag.
var tag_run := TagRun.new(self)
var flag_run := FlagRun.new(self)
var zone_starts := ZoneStarts.new()
## Server: a chapter of the war's own (null: no chapter).
var war_fight: WarFight
## The bots' ways of this map being walked and mended.
var _ways: ClearWays


## How far off a hunt is sent: none within HUNT_NEAR, up to HUNT_MISS each way from twice that.
static func hunt_miss(d: float, rng: RandomNumberGenerator) -> Vector3:
	var k := clampf((d - HUNT_NEAR) / HUNT_NEAR, 0.0, 1.0) * HUNT_MISS
	if k <= 0.0:
		return Vector3.ZERO
	return Vector3(rng.randf_range(-k, k), 0.0, rng.randf_range(-k, k))


func _nearest_enemy(id: int, at: Vector3) -> Vector3:
	var mine := tdm.team_of(id)
	var best := Vector3.INF
	for pid: int in players:
		var p: NetPlayer = players[pid]
		if pid == id or not p.alive or tdm.team_of(pid) == mine:
			continue
		if best == Vector3.INF or p.global_position.distance_to(at) < best.distance_to(at):
			best = p.global_position
	return best


## One tick of every bot: its brain decides an input frame, simulated like a player's. In a team
## match they stand still outside play (warm-up, results).
func _run_bots(dt: float) -> void:
	var patrol := PackedVector3Array(RANGE_PATROL)
	var route := Callable()
	if map is TownMap:
		patrol = (map as TownMap).waypoints
		route = Townsfolk.route
	elif map is CityMap:
		# The streets, and the places inside the open houses (a bot may go and hold one).
		patrol = (map as CityMap).bot_patrol()
		route = (map as CityMap).route_open
		if not _bots.is_empty():
			_clear_ways()
			route = _bot_way
	var clear := func(from: Vector3, to: Vector3) -> bool:
		if smoke_between(from, to):
			return false
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var dangers := PackedVector3Array()
	for gid: int in _grenades:
		if not _grenades[gid].get("smoke", false):
			dangers.append((_grenades[gid]["sim"] as GrenadeSim).position)
	# A combat operation: patrol only inside the circle the safe area is closing to.
	# (Worked out once a second: over every street point and house place each tick, it was most of
	# what the bots cost.)
	if zone and zone.state != ShrinkingZone.State.DONE:
		if _tick >= _circle_patrol_until or _circle_patrol.is_empty():
			_circle_patrol_until = _tick + Engine.physics_ticks_per_second
			_circle_patrol = _inside_circle(patrol, zone.next_centre if zone.state == ShrinkingZone.State.WAITING else zone.centre,
				zone.next_radius if zone.state == ShrinkingZone.State.WAITING else zone.radius)
		patrol = _circle_patrol
	var humans := PackedVector3Array()
	for pid in players:
		if pid > 0:
			humans.append((players[pid] as Node3D).global_position)
	var enemies_by_team := {}
	var all_near := GameState.cli.has("bots-near")
	# The bots' light and air, from the server's time of day: at night they see less far and less
	# wide, in rain less far (AiSenses, the Unreal rules' sight).
	var bots_night := TimeOfDay.is_night(time_of_day)
	var bots_air := AiSenses.rain_sight(TimeOfDay.rain_of(time_of_day), cfg)
	var bots_hearing := AiSenses.rain_hearing(TimeOfDay.rain_of(time_of_day), cfg)
	if match_mode == "kc" and tdm and tdm.phase == TdmMatch.Phase.PLAYING:
		tag_run.step()
	if dom and tdm and tdm.phase == TdmMatch.Phase.PLAYING:
		flag_run.step()
	if war_chapter > 0 and tdm:
		if war_fight == null:
			war_fight = WarFight.new(self, war_chapter)
		war_fight.step()
	var stride := far_bot_stride(_phone_cpu(), "bots_half" in Settings.perf_off)
	for id in _bots:
		var brain: BotBrain = _bots[id]
		brain.dangers = dangers
		brain.night = bots_night
		brain.sight_scale = bots_air
		brain.hear_scale = bots_hearing
		brain.lit = lit_share if bots_night and city_lights() else Callable()
		# In a haboob's dust: SIGHT_IN metres of sight, the world's sounds a share of their range.
		if haboob:
			var d := haboob.density_at(brain.body.global_position, haboob.t)
			if d > 0.0:
				brain.sight_scale = minf(bots_air, HaboobSim.sight(d, AiSenses.SIGHT_RANGE) / AiSenses.SIGHT_RANGE)
				brain.hear_scale = bots_hearing * HaboobSim.hearing(d)
		brain.hurry = match_mode in ["dom", "op", "hp", "cp", "case", "tdm", "kc"]
		# Team matches: a bot with nothing to do hears now and then where the nearest enemy is (as a
		# squad's radio would say), within HUNT_MISS of it. Patrolling their half of a 900 m city at
		# a walk, a team match in Cairo went 300 s with one kill, the two sides 400 to 530 m apart
		# (the playtest, Dec 19).
		# (Kill Confirmed: not while running for a tag: sent after the enemy every 3 s, the bots ran
		# past them, Cairo 0 to 0 after 2,000 points of damage, the tester, Dec 19.)
		if tdm and match_mode in HUNT_MODES and tdm.phase == TdmMatch.Phase.PLAYING and brain.state != BotBrain.State.COMBAT \
				and brain.target == null and not (match_mode == "kc" and tag_run.goal(id) != Vector3.INF) \
				and _tick >= int(brain.body.get_meta("hunt_at", posmod(id * 7, int(HUNT_EVERY * Engine.physics_ticks_per_second)))):
			var hunt := _nearest_enemy(id, brain.body.global_position)
			var d := brain.body.global_position.distance_to(hunt) if hunt != Vector3.INF else INF
			brain.body.set_meta("hunt_at", _tick + int((HUNT_NEAR_EVERY if d < HUNT_NEAR else HUNT_EVERY) * Engine.physics_ticks_per_second))
			if hunt != Vector3.INF:
				brain.hunt(hunt + hunt_miss(d, brain._rng))
		var ps: _Peer = _peers[id]
		# A bot's body moves every BOT_MOVES ticks (that many ticks' worth at a time) and it thinks
		# every BOT_THINKS, keeping its last decision between; far from every player, the _FAR ones
		# (its model is drawn between its steps, see NetPlayer._between_steps). Each at its own turn
		# (by its id), so their cost is spread over the ticks. (Thinking and moving every tick: 20
		# players were 13.7 fps on the owner's phone, 21.0 with the whole world stepped half as often.
		# Moving every other tick too walked them more clumsily: the landmark test's bots fell short.)
		# (--wow-bots-near: every bot as if a player stood by it, for measuring a server whose
		# players are spread over the whole map.)
		var far := not all_near and _far_from(brain.body.global_position, humans)
		var aloft := brain.body.freefall or brain.body.chute or brain.body.in_plane
		var very_far := far and not aloft and _far_from(brain.body.global_position, humans, VERY_FAR_BOT)
		# (Aboard the plane, unseen in its hold, with nothing to decide but when to jump: as the
		# farthest, even beside a player. 59 bots there thought and stepped as if beside the eye:
		# some 6 ms of every tick on the cloud machine, Dec 15.)
		very_far = very_far or (brain.body.in_plane and brain.body.plane_run <= 0.0)
		var every := BOT_MOVES_VERY_FAR if very_far else ((BOT_MOVES_FAR_AIR if aloft else BOT_MOVES_FAR) if far else BOT_MOVES)
		var thinks := BOT_THINKS_VERY_FAR if very_far else ((BOT_THINKS_FAR_AIR if aloft else BOT_THINKS_FAR) if far else BOT_THINKS)
		# (A phone held by its processor: the far ones step and think half as often again; their
		# models are drawn across the longer gap, see NetPlayer.step_every.)
		if far and not aloft:
			every *= stride
			thinks *= stride
		brain.body.step_every = every
		if (_tick + id) % every != 0:
			continue
		var cls := "very far" if very_far else ("far" if far else "near")
		var step := dt * every
		if (_tick + id) % thinks != 0 and _bot_last.has(id) and brain.body.alive:
			var again := _bot_last[id] as NetInput
			var kept := NetInput.new()
			kept.move = again.move
			kept.yaw = again.yaw
			kept.pitch = again.pitch
			# (Held buttons go on; a jump or a USE is not pressed twice.)
			kept.buttons = again.buttons & ~(NetInput.JUMP | NetInput.USE)
			if tdm and tdm.phase != TdmMatch.Phase.PLAYING or brain.body.in_plane:
				kept = NetInput.new()
				kept.yaw = brain.body.yaw
			kept.seq = ps.last_done + 1
			var t_kept := Time.get_ticks_usec()
			_run_server_input(brain.body, kept, step, float(_tick))
			cost["bots: kept steps"] = int(cost.get("bots: kept steps", 0)) + Time.get_ticks_usec() - t_kept
			ps.last_done = kept.seq
			continue
		var bot_patrol := _push_patrol(patrol, tdm.team_of(id)) if tdm else patrol
		# Domination: the flag it was sent to (FlagRun), under fire too.
		var dom_objective := Vector3.INF
		if dom:
			dom_objective = flag_run.goal(id)
			if dom_objective != Vector3.INF:
				brain.objective_radius = Domination.RADIUS
				bot_patrol = PackedVector3Array([dom_objective])
				if brain._goal.distance_to(dom_objective) > 1.0:
					brain._route = []
					brain._goal = dom_objective
					brain._wait = 0.0
		# Hardpoint: everyone heads for the zone and stays in it, fighting on the way.
		brain.objective = dom_objective
		if bots_objective != Vector3.INF:
			brain.objective = bots_objective
			brain.objective_radius = 6.0
		if story and story.mission and story.mission.state == StoryMission.State.PLAYING:
			bot_patrol = story.steer(id, brain)
		# Kill Confirmed: the tag this one runs for (TagRun), under fire too.
		if match_mode == "kc":
			var tag := tag_run.goal(id)
			if tag != Vector3.INF:
				brain.objective = tag
				brain.objective_radius = 1.2
				bot_patrol = PackedVector3Array([tag])
				if brain._goal.distance_to(tag) > 1.0:
					brain._route = []
					brain._goal = tag
					brain._wait = 0.0
		if case_run and tdm.phase == TdmMatch.Phase.PLAYING:
			var cgoal := _case_goal(id, brain.body)
			if cgoal != Vector3.INF:
				brain.objective = cgoal
				# (At a place to lie in wait or to cut a carrier off it stands and fights.)
				brain.objective_radius = 1.5 if case_run.holder == id or cgoal == case_run.pos else 9.0
				bot_patrol = PackedVector3Array([cgoal])
				if brain._goal.distance_to(cgoal) > 4.0:
					brain._route = []
					brain._goal = cgoal
		if hardpoint:
			var hpos := hardpoint.position()
			var goal := Vector3(hpos.x, 0.1, hpos.y)
			brain.objective = goal
			brain.objective_radius = Hardpoint.RADIUS
			brain.post = war_fight.post(id) if war_fight else Vector3.INF
			if brain.post != Vector3.INF:
				brain.objective = Vector3.INF
				goal = brain.post
			bot_patrol = PackedVector3Array([goal])
			if brain._goal.distance_to(goal) > 1.0:
				brain._route = []
				brain._goal = goal
		# A combat operation: a bot at ease keeps by its squad's leader (its player, else its first
		# bot up), near enough to fight beside them and to pick them up.
		if match_mode == "op" and brain.body.alive and not brain.body.knocked and not brain.target \
				and not brain.body.in_plane and not brain.body.freefall and not brain.body.chute and zone:
			var by := squad_play.keep_by(id, brain.body)
			if by != Vector3.INF:
				var off := brain.body.global_position.distance_to(by)
				bot_patrol = PackedVector3Array([by])
				if off > SquadPlay.KEEP and brain.state == BotBrain.State.PATROL and brain._goal.distance_to(by) > SquadPlay.NEAR:
					brain._route = []
					brain._wait = 0.0
		# A combat operation: an unarmed bot (pistol only) heads for the guns lying nearest, and
		# picks one up when it passes over it.
		# A teammate knocked down nearby and nobody to fight: go to them (standing next to them
		# revives, see _tick_knocked).
		if match_mode == "op" and brain.body.alive and not brain.body.knocked and not brain.target:
			var downed := _knocked_mate_near(brain.body, 40.0)
			if downed != Vector3.INF:
				bot_patrol = PackedVector3Array([downed])
		# A combat operation, armed but without a vest, a helmet or anything to heal with, and not
		# fighting: the nearest of the missing ones lying within ARMOUR_REACH (PUBG's bots kit
		# themselves out; walking over it takes it, as a player's walk does).
		var kitting := false
		if match_mode == "op" and brain.body.alive and not brain.target and not brain.body.loadout.primary_empty():
			var wear := _armour_near(brain.body)
			kitting = wear != Vector3.INF
			if kitting:
				bot_patrol = PackedVector3Array([wear])
				# Straight there and a metre past, so it walks over it (it is near and in clear
				# view, see _armour_near), set every tick: the map's way between two points ended
				# elsewhere, round the circle's middle; and a way's point counts as reached 1.2 m
				# short, just out of reach of taking it.
				# (Past it by more than a patrol's end counts as there, BotBrain.PATROL_THERE: 1 m past,
				# since that was raised to 2.6 m on Dec 19 it stood 1.3 to 2 m short of the vest, out of
				# AMMO_REACH, and never took it: the operation's kit checks failed one run in two.)
				var flat := Vector3(wear.x - brain.body.global_position.x, 0.0, wear.z - brain.body.global_position.z)
				brain._route = [wear + flat.normalized() * (BotBrain.PATROL_THERE + 0.4) if flat.length() > 0.01 else wear]
				brain._goal = wear
		trail_play.bot_reads(id, brain)
		# Hurt, with nothing to bind itself with, and no one in sight: to a house that takes it in.
		var roof := haven_play.bot_goal(brain) if brain.body.alive else Vector3.INF
		if roof != Vector3.INF:
			bot_patrol = PackedVector3Array([roof])
			if brain._goal.distance_to(roof) > 1.0 or brain.state != BotBrain.State.PATROL:
				brain._set_state(BotBrain.State.PATROL)
				brain._route = []
				brain._wait = 0.0
			if brain.body.global_position.distance_to(roof) < 9.0:
				brain._route = [roof]
				brain._goal = roof
			brain.hurry = true
			brain.set_meta("to_a_roof", true)
		elif brain.has_meta("to_a_roof"):
			brain.remove_meta("to_a_roof")
			brain.hurry = false
		# The technicals' guns (the owner, Nov 2): a bot not fighting goes to an unmanned gun within
		# BOT_GUN_REACH and gets up behind it; at it, the brain's fight fires it (the gun is what it
		# holds); BOT_GUN_IDLE seconds with no one to fight, it gets down. (Not before it has put on
		# the vest or helmet it is going for: sent to the gun instead, it never wore one, the town.)
		if not kitting or brain.body.at_mounted_gun():
			bot_patrol = _bot_technical(id, brain, bot_patrol)
		if match_mode == "op" and brain.body.loadout.primary_empty() and brain.body.alive and not brain.body.in_plane \
				and not brain.body.freefall and not brain.body.chute:
			# (A gun: taking the nearest thing took a dead player's helmet off their crate.)
			if not _server_pick_up(brain.body, -1, true):
				# (Looked for again every LOOT_LOOK_EVERY ticks only, and not from the air: each of
				# 100 bots asked every tick, through all 1,800 things when few lay near, 35 ms a tick.)
				var loot: PackedVector3Array = brain.body.get_meta("loot_near", PackedVector3Array())
				if _tick >= int(brain.body.get_meta("loot_look", 0)):
					brain.body.set_meta("loot_look", _tick + LOOT_LOOK_EVERY)
					loot = _loot_near(brain.body.global_position, 4)
					brain.body.set_meta("loot_near", loot)
				if not loot.is_empty():
					bot_patrol = loot
		var t_think := Time.get_ticks_usec()
		# (The brain is given the time since it last thought, BOT_THINKS ticks: given one move's
		# worth, every clock in it ran at half speed: its turning, its waits, a flash's blindness.)
		var thought := dt * thinks
		# A caravan's guard: keeping its post beside its camel (straight to it, no waiting there:
		# between waits on patrol they fell behind), hurrying when it has fallen back; fighting
		# only who has attacked the caravan.
		if caravan and _caravan_guards.has(id):
			var post := _guard_post(id)
			bot_patrol = PackedVector3Array([post])
			if brain.target == null and caravan.state == CaravanSim.State.MOVING:
				brain._wait = 0.0
				brain._route = [post]
				brain.hurry = brain.body.global_position.distance_to(post) > 4.0
		var f := brain.think(thought, _caravan_enemies() if _caravan_guards.has(id) else _bot_enemies(id, enemies_by_team), clear, bot_patrol, route)
		cost["bots: thinking"] = int(cost.get("bots: thinking", 0)) + Time.get_ticks_usec() - t_think
		if brain.report_due():
			_bot_report(id, brain.last_known)
		# (perf_off "bots": they stand still, for measuring what their thinking and moving cost.)
		if "bots" in Settings.perf_off:
			f = NetInput.new()
			f.yaw = brain.body.yaw
		# Under the chute over a building: steered to the street nearest (a bot landing on a roof
		# with no way down stayed there all match: 6 of 30 in Baghdad, QA Dec 20).
		if match_mode == "op" and (brain.body.freefall or brain.body.chute):
			squad_play.steer(id, brain.body, f)
		if brain.body.chute:
			var to := _chute_street(brain.body)
			if to != Vector3.INF:
				var d := to - brain.body.global_position
				f.yaw = atan2(-d.x, -d.z)
				f.move = Vector2(0.0, -1.0)
		elif brain.body.has_meta("chute_to"):
			brain.body.remove_meta("chute_to")
		# Aboard the plane: nothing but sitting (they jump at their point, see _tick_plane).
		if brain.body.in_plane:
			f = NetInput.new()
			f.yaw = brain.body.yaw
		if tdm and tdm.phase != TdmMatch.Phase.PLAYING:
			f = NetInput.new()
			f.yaw = brain.body.yaw
		# Pushing against a shut door: open it (as a player would with F).
		if f.move != Vector2.ZERO and brain.is_blocked() and _door_map():
			var door: int = _door_map().door_near(brain.body.global_position, DOOR_REACH)
			if door >= 0 and not _door_map().doors_list[door]["open"]:
				_server_set_door(door, true)
		if bots_passive:
			f.buttons = 0
			f.move = Vector2.ZERO
		elif bots_hold_fire:
			f.buttons &= ~(NetInput.FIRE | NetInput.GRENADE)
		f.seq = ps.last_done + 1
		_bot_last[id] = f
		var t_body := Time.get_ticks_usec()
		_run_server_input(brain.body, f, step, float(_tick))
		cost["bots: bodies"] = int(cost.get("bots: bodies", 0)) + Time.get_ticks_usec() - t_body
		cost["bots t: " + cls] = int(cost.get("bots t: " + cls, 0)) + Time.get_ticks_usec() - t_body
		ps.last_done = f.seq


## A vest (olive plates front and back with straps) or a first-aid kit (a white case with a red
## crescent), lying flat; built from boxes.
func _kit_visual(root: Node3D, kind: int, bit := 0) -> void:
	var add_box := func(size: Vector3, at: Vector3, col: Color) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = 0.8
		mi.material_override = m
		mi.position = at
		root.add_child(mi)
	if kind == KIND_COMPASS:
		# A brass pocket compass, its lid open: a round case, the dial's face, its needle.
		var disc := func(r: float, h: float, at: Vector3, col: Color, metal: float) -> MeshInstance3D:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = h
			cm.radial_segments = 20
			mi.mesh = cm
			var m := StandardMaterial3D.new()
			m.albedo_color = col
			m.metallic = metal
			m.roughness = 0.35
			mi.material_override = m
			mi.position = at
			root.add_child(mi)
			return mi
		disc.call(0.035, 0.016, Vector3(0, 0.008, 0), Color(0.72, 0.56, 0.25), 0.9)
		disc.call(0.03, 0.002, Vector3(0, 0.017, 0), Color(0.92, 0.9, 0.84), 0.0)
		var lid := disc.call(0.035, 0.006, Vector3(0, 0.03, -0.034), Color(0.72, 0.56, 0.25), 0.9) as MeshInstance3D
		lid.rotation.x = PI * 0.5 - 0.35
		add_box.call(Vector3(0.006, 0.003, 0.05), Vector3(0, 0.019, 0), Color(0.75, 0.12, 0.1))
		return
	if kind == KIND_ATTACH:
		# The attachment itself, lying on its side (AttachmentModel.on_floor).
		root.add_child(AttachmentModel.on_floor(bit))
		return
	if kind in THROWABLE_KINDS:
		# The grenade itself, lying on its side (the models the hands throw: GrenadeModel).
		var g := GrenadeModel.build_kind(root, {KIND_FRAG: "frag", KIND_SMOKE: "smoke", KIND_FLASH: "flash"}[kind])
		if g:
			g.rotation.z = PI * 0.5
			g.position.y = 0.04
		return
	if kind == KIND_AMMO:
		# Poly Haven's ammo box (CC0, see docs/ASSETS.md).
		var m := MapKit.mesh("ammo_box", "ammo_box")
		if m:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			root.add_child(mi)
		else:
			add_box.call(Vector3(0.45, 0.25, 0.2), Vector3(0, 0.125, 0), Color(0.3, 0.36, 0.22))
		return
	if kind == KIND_BANDAGE:
		# A few rolls of white gauze.
		for k in BANDAGE_PACK:
			var roll := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.045
			cyl.bottom_radius = 0.045
			cyl.height = 0.09
			roll.mesh = cyl
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.93, 0.92, 0.88)
			gm.roughness = 0.95
			roll.material_override = gm
			roll.position = Vector3(-0.1 + k * 0.1, 0.045, 0.02 * (k % 2))
			root.add_child(roll)
		return
	if kind == KIND_CRATE:
		# A wooden crate, its lid's edge darker.
		add_box.call(Vector3(0.62, 0.36, 0.42), Vector3(0, 0.18, 0), Color(0.45, 0.32, 0.18))
		add_box.call(Vector3(0.66, 0.05, 0.46), Vector3(0, 0.38, 0), Color(0.32, 0.22, 0.12))
		return
	if kind == KIND_TAG0 or kind == KIND_TAG1:
		# A dog tag standing up, in the colour of the fallen's side as the viewer sees it (blue:
		# a teammate's, to deny; red: an enemy's, to confirm), glowing so it is seen.
		var mine := tdm.team_of(my_id()) if tdm else 0
		var col := Color("5aa0d8") if kind - KIND_TAG0 == mine else Color("d0614b")
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.32, 0.02)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 1.5
		mi.material_override = m
		mi.position.y = 0.16
		root.add_child(mi)
		return
	if kind == KIND_HELMET:
		# A combat helmet: an olive dome with a dark rim.
		var dome := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.15
		sm.height = 0.3
		sm.is_hemisphere = true
		dome.mesh = sm
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.3, 0.32, 0.21)
		hm.roughness = 0.8
		dome.material_override = hm
		dome.scale = Vector3(1.0, 0.85, 1.15)
		root.add_child(dome)
		add_box.call(Vector3(0.31, 0.015, 0.36), Vector3(0, 0.005, 0), Color(0.18, 0.18, 0.13))
		return
	if kind == KIND_VEST:
		add_box.call(Vector3(0.42, 0.05, 0.55), Vector3.ZERO, Color(0.33, 0.34, 0.22))
		add_box.call(Vector3(0.34, 0.03, 0.4), Vector3(0, 0.035, 0), Color(0.27, 0.28, 0.18))
		add_box.call(Vector3(0.06, 0.02, 0.6), Vector3(-0.15, 0.06, 0), Color(0.2, 0.2, 0.14))
		add_box.call(Vector3(0.06, 0.02, 0.6), Vector3(0.15, 0.06, 0), Color(0.2, 0.2, 0.14))
	else:
		add_box.call(Vector3(0.36, 0.12, 0.26), Vector3.ZERO, Color(0.92, 0.92, 0.9))
		add_box.call(Vector3(0.12, 0.01, 0.04), Vector3(0, 0.065, 0), Color(0.8, 0.12, 0.1))
		add_box.call(Vector3(0.04, 0.01, 0.12), Vector3(0, 0.065, 0), Color(0.8, 0.12, 0.1))


## The `n` guns lying nearest `at` (their places), inside the circle if there is one.
## How far a bot goes for a vest or a helmet it does not wear (metres).
const ARMOUR_REACH := 25.0


## The nearest vest or helmet within ARMOUR_REACH of `p` that it does not wear, or bandages or a
## first-aid kit when it has none, or an attachment that fits one of its guns, inside the circle
## and in clear view (INF: none).
func _armour_near(p: NetPlayer) -> Vector3:
	var best := Vector3.INF
	for pid: int in _pickups_near(p.global_position, ARMOUR_REACH):
		var kind := int(_pickups[pid]["kind"])
		# (Bandages and first-aid kits too, with none of them: an operation starts without, and a
		# bot with none could not heal behind its smoke.)
		var lv := pickup_level(_pickups[pid])
		var lacks := (kind == KIND_VEST and gear_better(lv, 100.0, p.armor_level, p.armor) and p.armor_level < lv) \
			or (kind == KIND_HELMET and gear_better(lv, 100.0, p.helmet_level, p.helmet) and p.helmet_level < lv) \
			or ((kind == KIND_BANDAGE or kind == KIND_MEDKIT) and p.loadout.bandages == 0 and p.loadout.kits == 0) \
			or (kind == KIND_ATTACH and attach_target(p.loadout, int(_pickups[pid]["reserve"])) != null)
		if not lacks:
			continue
		var at: Vector3 = _pickups[pid]["pos"]
		var d := at.distance_to(p.global_position)
		if d >= ARMOUR_REACH:
			continue
		# (Not a dead player's, round their crate: those are taken from the crate, not walked over.)
		if (zone and not zone.contains(Vector2(at.x, at.z))) or _by_a_crate(at):
			continue
		if best == Vector3.INF or d < best.distance_to(p.global_position):
			# In clear view from the chest (it walks straight there).
			var from := p.global_position + Vector3(0.0, 1.0, 0.0)
			var to := at + Vector3(0.0, 0.3, 0.0)
			if _world_ray(from, (to - from).normalized(), from.distance_to(to))["dist"] >= from.distance_to(to) - 0.2:
				best = at
	return best


## The `n` guns on the ground nearest `at` inside the circle, nearest first. (Kept as it goes, not
## all sorted: each unarmed bot asks every tick, of hundreds with the houses stocked.)
func _loot_near(at: Vector3, n: int) -> PackedVector3Array:
	# (Close by first: the whole ground only when too few lie near.)
	for reach: float in LOOT_LOOK:
		var near := PackedVector3Array()
		var dists := PackedFloat32Array()
		for pid: int in (_pickups_near(at, reach) if reach < INF else _pickups.keys()):
			var p: Vector3 = _pickups[pid]["pos"]
			if int(_pickups[pid]["kind"]) >= weapon_datas.size() or (zone != null and not zone.contains(Vector2(p.x, p.z))):
				continue
			var d := p.distance_squared_to(at)
			if near.size() == n and d >= dists[n - 1]:
				continue
			var k := dists.bsearch(d)
			near.insert(k, p)
			dists.insert(k, d)
			if near.size() > n:
				near.resize(n)
				dists.resize(n)
		if near.size() == n or reach == INF:
			return near
	return PackedVector3Array()


## The points of `pts` within `r` (less a margin) of `c`; or the centre itself when none are.
static func _inside_circle(pts: PackedVector3Array, c: Vector2, r: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in pts:
		if Vector2(p.x, p.z).distance_to(c) < r * 0.85:
			out.append(p)
	if out.is_empty():
		out.append(Vector3(c.x, 0.1, c.y))
	return out


## Further than FAR_BOT metres from all of `humans` (none: far).
static func _far_from(at: Vector3, humans: PackedVector3Array, beyond := FAR_BOT) -> bool:
	for h in humans:
		if h.distance_squared_to(at) < beyond * beyond:
			return false
	return true


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# The player body is created after the hello with a matching protocol.
		var ps := _Peer.new()
		ps.since = _tick
		ps.calls_at = _tick
		var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if enet and enet.get_peer(id):
			ps.address = enet.get_peer(id).get_remote_address()
		# Too many connections from this address still waiting to say hello: not this one too.
		var waiting := 0
		for other: _Peer in _peers.values():
			if other.player == null and other.address == ps.address and ps.address != "":
				waiting += 1
		if waiting >= waiting_per_address and enet:
			print("[range:%s] peer %d refused: %d connections from its address have not joined yet" % [mode, id, waiting])
			_kick(id)
			return
		_peers[id] = ps
		_relax_timeout(id, true)
		_rpc_welcome.rpc_id(id, PROTOCOL, map_name, time_of_day, match_mode, war_chapter, Engine.physics_ticks_per_second)


## Server: whether peer `id` may make another call now (CALLS_A_SECOND); one refused too often is
## disconnected. The server's own calls (a host's player) always may.
func _call_allowed(id: int) -> bool:
	if id == 0 or id == multiplayer.get_unique_id():
		return true
	var ps: _Peer = _peers.get(id)
	if ps == null:
		return false
	ps.calls = minf(ps.calls + float(_tick - ps.calls_at) * CALLS_A_SECOND / Engine.physics_ticks_per_second, CALLS_A_SECOND * 2.0)
	ps.calls_at = _tick
	if ps.calls >= 1.0:
		ps.calls -= 1.0
		return true
	ps.refused += 1
	if ps.refused == CALLS_REFUSED_MOST:
		print("[range:%s] peer %d disconnected: %d calls over its allowance" % [mode, id, ps.refused])
		_kick(id)
	return false


## Server: peer `id` is put out. Through the multiplayer itself where it can (it forgets the peer at
## once: put out at the socket only, the peer stayed on its list until the socket had closed, and
## every packet sent to everyone meanwhile was an engine error).
func _kick(id: int) -> void:
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).disconnect_peer(id)
		# (It does not say so itself when asked to: the leaving is done here.)
		if _peers.has(id) or players.has(id):
			_on_peer_disconnected(id)
	elif multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.disconnect_peer(id)


## Server, once a second: connections that have not said hello within hello_wait are dropped.
func _drop_silent_connections() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	for id: int in _peers.keys():
		var ps: _Peer = _peers[id]
		if ps.player == null and id != multiplayer.get_unique_id() and float(_tick - ps.since) / Engine.physics_ticks_per_second > hello_wait:
			print("[range:%s] peer %d dropped: no hello in %.0f s" % [mode, id, hello_wait])
			_kick(id)


## `loading`: a client that has not said hello yet is building its map and answers nothing
## meanwhile (the build holds its only thread): it is given hello_wait, not the 30 s of play. (A
## released client on a slow machine took longer than that to build Tripoli: the server dropped it
## as silent, and it came out of its loading screen into a closed connection.)
func _relax_timeout(id: int, loading := false) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer and peer.get_peer(id):
		var wait := int(hello_wait * 1000.0) if loading else 0
		peer.get_peer(id).set_timeout(32, maxi(PEER_TIMEOUT_MIN_MS, wait), maxi(PEER_TIMEOUT_MAX_MS, wait + PEER_TIMEOUT_MIN_MS))


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_peers.erase(id)
	_outfits.erase(id)
	var had_squad := _squads.has(id)
	_squads.erase(id)
	if had_squad:
		_send_squad_mates()
	_despawn(id)
	# (Whom it muted, and its place in the others' lists.)
	reports.forget(id)
	_voice_muted.erase(id)
	for by: int in _voice_muted:
		(_voice_muted[by] as Dictionary).erase(id)
	if bounty.leave(id):
		_bounty_say("clear", id, Vector3.INF, 0)
	if tdm:
		tdm.leave(id)
		_balance_bots()
	print("[range:%s] peer %d left (%d players)" % [mode, id, players.size()])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(version: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var ps: _Peer = _peers.get(id)
	if ps == null or ps.player != null:
		return
	if typeof(version) != TYPE_INT or version != PROTOCOL:
		_rpc_rejected.rpc_id(id, "range.version_mismatch")
		_kick(id)
		return
	# (In now: the timeout of play.)
	_relax_timeout(id)
	ps.player = _spawn(id, false)
	if tdm:
		tdm.join(id, Squads.team_for(_squads.get(id, ""), id, _squads, tdm.teams))
		ps.player.global_position = _team_spawn(tdm.team_of(id))
		_balance_bots()
		if _squads.has(id):
			_send_squad_mates()
	if _outfits.has(id):
		ps.player.set_outfit(_outfits[id])
	_send_outfits()
	print("[range:%s] peer %d joined (%d players)" % [mode, id, players.size()])
	if lan and tdm:
		print("[range:%s] friend's room: peer %d on team %d, host on team %d" % [mode, id, tdm.team_of(id), tdm.team_of(1)])
	# (Its table at the next snapshot, not up to a second later.)
	_board_phase = -1
	var lying: Array = []
	for pid: int in _pickups:
		var pk: Dictionary = _pickups[pid]
		lying.append([pid, pk["kind"], pk["ammo"], pk["reserve"], pk["pos"], pk["yaw"]])
	_send_pickups(lying, id)
	# Doors as they stand now (a client's town was built with every door open, a city's shut).
	var dm: Variant = _door_map()
	if dm:
		for i in (dm.doors_list as Array).size():
			var shut_at_first: bool = map is CityMap
			if bool(dm.doors_list[i]["open"]) == shut_at_first:
				_rpc_door.rpc_id(id, i, shut_at_first)
	# The lamps already out and the quarters in the dark.
	if city_lights() and not city_lights().is_whole():
		_rpc_lights.rpc_id(id, city_lights().to_array())
	if havens() and not havens().is_whole():
		_rpc_havens.rpc_id(id, havens().used)
	if nightfall.t >= 0.0 and not nightfall.turned:
		_rpc_nightfall.rpc_id(id, nightfall.t)
	if radios() and not radios().is_whole():
		_rpc_radios.rpc_id(id, radios().broken)
	# A haboob already on its way; a caravan on the road.
	if haboob:
		_rpc_haboob.rpc_id(id, haboob.to_array())
	if caravan:
		_rpc_caravan.rpc_id(id, caravan.to_array())
	# What the town remembers.
	var dall: Array = districts.all()
	if not (dall[1] as PackedFloat32Array).is_empty():
		_rpc_districts.rpc_id(id, dall[0], dall[1])


## Server: a client's squad code (Squads), sent just before its hello; kept for the match so its
## mates land on one team. Ignored once the player is in, and when it is not a code.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_squad(code: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var ps: _Peer = _peers.get(id)
	if ps == null or ps.player != null:
		return
	var clean := Squads.clean(code)
	if clean != "":
		_squads[id] = clean


## Peer id -> what that player wears (Outfits): on the server as each client sent it, on a
## client as the server passed them on.
var _outfits := {}


## Server: a client's outfit (Outfits.pack), sent just before its hello (or again later).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_outfit(packed: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var ps: _Peer = _peers.get(id)
	if ps == null:
		return
	_outfits[id] = Outfits.unpack(packed)
	if ps.player != null:
		ps.player.set_outfit(_outfits[id])
		_send_outfits()


## Server: everyone's outfit to every client (on a join; a few bytes a player). The host's own
## player, if it plays, too.
func _send_outfits() -> void:
	var ids := PackedInt32Array()
	var flat := PackedInt32Array()
	for id: int in players:
		var p: NetPlayer = players[id]
		if id < 0 or p == null or Outfits.is_default(p.outfit):
			continue
		ids.append(id)
		flat.append_array(Outfits.pack(p.outfit))
	for id: int in _peers:
		var ps: _Peer = _peers[id]
		# (Bots are kept among the peers under their own negative ids: no one on the line to tell.)
		if id > 0 and ps != null and ps.player != null and id != multiplayer.get_unique_id():
			_rpc_outfits.rpc_id(id, ids, flat)


## Client: the server's word on what the others wear (_send_outfits).
@rpc("authority", "call_remote", "reliable")
func _rpc_outfits(ids: Variant, flat: Variant) -> void:
	if typeof(ids) != TYPE_PACKED_INT32_ARRAY or typeof(flat) != TYPE_PACKED_INT32_ARRAY:
		return
	var n := Outfits.SLOTS.size()
	if (flat as PackedInt32Array).size() != (ids as PackedInt32Array).size() * n or (ids as PackedInt32Array).size() > 128:
		return
	for i in (ids as PackedInt32Array).size():
		var id: int = (ids as PackedInt32Array)[i]
		var o := Outfits.unpack((flat as PackedInt32Array).slice(i * n, i * n + n))
		_outfits[id] = o
		var p: NetPlayer = players.get(id)
		if p and not p.is_local:
			p.set_outfit(o)


## This machine's squad mates (peer ids, Squads), as the server last told it: marked apart on the
## screen and the map, and the ones VoiceCodec.SQUAD talk reaches.
var squad_mates: Array[int] = []


## Server: tells everyone in a squad who their mates in this match are (on a join or a leave).
## Only peers whose player is in; the host keeps its own list without a call.
func _send_squad_mates() -> void:
	for id: int in _squads:
		var ps: _Peer = _peers.get(id)
		if ps == null or ps.player == null:
			continue
		var mates: Array[int] = []
		for m: int in Squads.mates(id, _squads):
			var mp: _Peer = _peers.get(m)
			if mp != null and mp.player != null:
				mates.append(m)
		if id == multiplayer.get_unique_id():
			squad_mates = mates
		else:
			_rpc_squad_mates.rpc_id(id, mates)


## Client: the server's word on this machine's squad mates (_send_squad_mates).
@rpc("authority", "call_remote", "reliable")
func _rpc_squad_mates(ids: Variant) -> void:
	if typeof(ids) != TYPE_ARRAY:
		return
	var out: Array[int] = []
	for v: Variant in ids:
		if typeof(v) == TYPE_INT and out.size() < 16:
			out.append(v)
	squad_mates = out


## Whether `id` is in this machine's squad (Squads).
func is_squad_mate(id: int) -> bool:
	return squad_mates.has(id)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(frames: Variant) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if net_conditions:
		# (Its time of sending: its newest frame's number, one a tick.)
		var newest: Variant = (frames as Array).back() if frames is Array and not (frames as Array).is_empty() else null
		var sent := float((newest as Array)[0]) * 1000.0 / Engine.physics_ticks_per_second \
				if newest is Array and not (newest as Array).is_empty() and typeof((newest as Array)[0]) in [TYPE_INT, TYPE_FLOAT] else NAN
		net_conditions.offer(_line_ms(), [sender, frames], sent, sender)
		return
	_take_input(sender, frames)


func _take_input(sender: int, frames: Variant) -> void:
	var ps: _Peer = _peers.get(sender)
	if ps == null or ps.player == null or not frames is Array or (frames as Array).size() > MAX_FRAMES_PER_PACKET:
		return
	for raw in frames:
		var f := NetInput.from_array(raw)
		if f == null or f.seq <= ps.last_queued:
			continue
		if ps.last_queued > 0 and f.seq > ps.last_queued + 1:
			ps.gaps += f.seq - ps.last_queued - 1
		ps.queue.append(f)
		ps.last_queued = f.seq
	while ps.queue.size() > MAX_QUEUE:
		ps.queue.pop_front()
		ps.dropped += 1


## How often a bot moves and thinks, in ticks: near a player, and far from every one (FAR_BOT).
## (Far: 2 and 4 until Nov 7; with 100 in an operation, most of them bots nobody sees, the bots
## took 20 ms of a 16.7 ms tick on this Mac.)
## How many times less often than the BOT_*_FAR rates a far bot (not aloft) steps and thinks: twice on
## a phone held by its processor (Quality.slow_cpu; the owner's v28, Dec 17: 26 ms a world step, the
## bots most of it), else as listed. `half`: perf_off "bots_half", to measure it anywhere.
static func far_bot_stride(cpu_usec: int, half := false) -> int:
	return 2 if half or Quality.slow_cpu(cpu_usec) else 1


const BOT_MOVES := 1
const BOT_MOVES_FAR := 3
const BOT_THINKS := 2
const BOT_THINKS_FAR := 6
## ... and far but in the air (out of the plane, falling, under the parachute): 3 and 6 there left
## seven of eight still coming down after 70 s over Riyadh.
const BOT_MOVES_FAR_AIR := 2
const BOT_THINKS_FAR_AIR := 4
const BOT_MOVES_VERY_FAR := 6
const BOT_THINKS_VERY_FAR := 12
## Each bot's last decision (its input), kept between its thinking ticks.
var _bot_last := {}
## --wow-cost-probe: microseconds spent in each part of the server's tick, summed (cost_probe.gd).
var cost := {}
var _cost_at := 0


func _lap(part: String) -> void:
	var now := Time.get_ticks_usec()
	cost[part] = int(cost.get(part, 0)) + now - _cost_at
	_cost_at = now


## Server: nobody stands in a mosque (the owner, Nov 22: no one goes into the mosques): someone who
## got onto one (from the next roof, by parachute) is put down in the street outside it
## (CityMap.out_of_mosque) and told why. (A river is swum, NetPlayer.swimming; until Dec 4 whoever
## was in it was put on the bank.)
func _keep_out() -> void:
	var city := map as CityMap
	for id in players:
		var p: NetPlayer = players[id]
		# (Not aboard or in the air: `grounded` stays as it was at the start, and a rider over a
		# mosque was put down in the street out of the plane, Dec 12.)
		if p.alive and p.grounded and p.in_vehicle == 0 and not (p.in_plane or p.freefall or p.chute):
			var to: Vector3 = city.out_of_mosque(p.global_position)
			if to != Vector3.INF:
				kept_out += 1
				if id == multiplayer.get_unique_id():
					mosque_closed.emit()
				elif not _bots.has(id) and id > 0:
					_rpc_mosque_closed.rpc_id(id)
				p.global_position = to
				p.velocity = Vector3.ZERO


## How many times someone was put down outside a mosque (for the tests).
var kept_out := 0


@rpc("authority", "call_remote", "reliable")
func _rpc_mosque_closed() -> void:
	mosque_closed.emit()


## The wind the server's bodies feel (Wind.vector at the last WIND_STEP_TICKS), the same for all.
## Held for WIND_STEP_TICKS between changes: a client predicting with the wind it last heard is
## wrong only in the moment it changes, not on every state.
const WIND_STEP_TICKS := 120
var _wind_sim := Wind.new()
var _wind_now := Vector2.ZERO


## The wind the bodies feel now: the server's own, a client's as last heard with its state (for the
## dust and the cloth to blow the same way).
func sim_wind() -> Vector2:
	if local_player == null or mp_live() and multiplayer.is_server():
		return _wind_now
	return local_player.wind


## Whether this side's network is up (a client whose server has gone is not: asking it for an id
## then logs an error each frame, QA Dec 20).
func mp_live() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Whether this side runs the match: the server's answer while the line is up; once it is down
## (a client whose server went, before the menu), by the side's mode (asking the closed connection
## raised an engine error four times a frame over an operation's plane: the QA pass, Dec 20).
func serving() -> bool:
	return multiplayer.is_server() if mp_live() else mode != "client"


## This side's peer id (1 offline, or once the network is down).
func my_id() -> int:
	return multiplayer.get_unique_id() if mp_live() else 1


func _server_tick(dt: float) -> void:
	_wind_sim.advance(dt)
	if _tick % WIND_STEP_TICKS == 0:
		_wind_now = _wind_sim.vector(cfg)
	var costing := GameState.cli.has("cost-probe")
	if costing:
		_cost_at = Time.get_ticks_usec()
	for id in _peers:
		var ps: _Peer = _peers[id]
		if ps.player == null or id == multiplayer.get_unique_id():
			continue
		ps.tokens = minf(ps.tokens + 1.0, BURST_TICKS)
		var steps := 0
		while ps.tokens >= 1.0 and not ps.queue.is_empty() and steps < MAX_STEPS_PER_TICK:
			var f: NetInput = ps.queue.pop_front()
			_run_server_input(ps.player, f, dt, f.view_tick)
			ps.last_done = f.seq
			ps.tokens -= 1.0
			steps += 1
	if mode == "host" and local_player:
		var f := _sample_input()
		f.seq = _next_seq
		_next_seq += 1
		_local_effects(_run_server_input(local_player, f, dt, float(_tick)))
	if costing:
		_lap("players")
	_run_bots(dt)
	if costing:
		_lap("bots")
	_tick_vehicles(dt)
	_tick_rockets(dt)
	_tick += 1
	if _tick % Engine.physics_ticks_per_second == 0:
		_drop_silent_connections()
		for pid: int in _pickups.keys():
			if not _pickups[pid].get("loot", false) and not _pickups[pid].get("kept", false) and Time.get_ticks_msec() - int(_pickups[pid]["born"]) > PICKUP_LIFE:
				_remove_pickup(pid)
				_rpc_pickup_remove.rpc(pid)
	# (In every mode: it was the combat operation's only.)
	_walk_over_ammo()
	if _tick % WATER_EVERY == 0 and map is CityMap:
		_keep_out()
	if costing:
		_lap("vehicles, pickups")
	if tdm:
		# (Playing here alone, the countdown waits for the loading screen to go: on a slow phone the
		# match had begun, the plane half across the city, before the player saw anything.)
		var waits := _loading != null and mode == "host" and tdm.phase == TdmMatch.Phase.WARMUP and _humans() <= 1
		var started := tdm.tick(0.0 if waits else dt)
		# A combat operation on a server opens with a lobby of players only (OP_LOBBY seconds, or
		# until it is full); the bots fill the empty places when it ends (the owner, Nov 7: "as
		# PUBG: 100 players within a minute, if not full the rest are bots"). (Before the circle's
		# tick: there a team with nobody left loses, and with the bots not yet in, every round
		# ended as it began.)
		if match_mode == "op" and _waits_for_players():
			# (A later round's lobby keeps the bots it has: each player who joins takes one's place.)
			if started == TdmMatch.Phase.PLAYING:
				tdm.fill_bots = true
				_balance_bots()
			if tdm.phase == TdmMatch.Phase.WARMUP and _humans() >= (LAN_PLAYERS if lan else tdm.rules.team_size * 2):
				tdm.clock = minf(tdm.clock, 3.0)
		if costing:
			_lap("match: clock")
		_tick_zone(dt, started)
		if costing:
			_lap("match: circle")
		_tick_dom(dt, started)
		_tick_hardpoint(dt, started)
		_tick_bounty(dt, started)
		_tick_case(dt, started)
		if story and tdm.phase == TdmMatch.Phase.PLAYING:
			story.tick(dt)
			# --wow-story-auto: the briefing taken as read after a moment (videos, tests).
			if story.mission and story.mission.state == StoryMission.State.BRIEFING and GameState.cli.has("story-auto") and tdm.clock < tdm.rules.time_limit - 2.0:
				story.begin()
		if started == TdmMatch.Phase.WARMUP:
			_lights_restore()
			if nightfall.t >= 0.0:
				tell_nightfall(-1.0)
			_havens_restore()
			flock_play.clear()
			if radios() and not radios().is_whole():
				var whole := PackedByteArray()
				whole.resize(radios().broken.size())
				_rpc_radios.rpc(whole)
				_rpc_radios(whole)
			_clear_tags()
			_haboob_end()
		elif started == TdmMatch.Phase.PLAYING:
			_haboob_schedule()
		_tick_tags()
		_tick_shells(dt)
		_award_on_results()
		# A new match and the start of play put everyone back at their team's end; a combat
		# operation's riders are aboard the plane all through the lobby (_keep_aboard).
		if match_mode == "op":
			if started == TdmMatch.Phase.WARMUP:
				plane = []
			elif started == TdmMatch.Phase.PLAYING:
				_place_loot()
				_plane_on_time()
			_keep_aboard()
		elif started == TdmMatch.Phase.WARMUP or started == TdmMatch.Phase.PLAYING:
			_deal_start_places()
	if costing:
		_lap("match")
	for id in players:
		var p: NetPlayer = players[id]
		if not p.alive:
			p.respawn_left -= dt
			if p.respawn_left <= 0.0:
				var t_spawn := Time.get_ticks_usec()
				if tdm:
					var back := _team_spawn(tdm.team_of(id))
					p.respawn(war_fight.start(id, back) if war_fight else back)
				else:
					p.respawn(_ffa_spawn(id))
				cost["respawns"] = int(cost.get("respawns", 0)) + Time.get_ticks_usec() - t_spawn
		p.history.record(_tick, p.drawn_position(), p.stance(), p.alive, p.yaw, p.lean)
	if costing:
		_lap("respawns, history")
	if townsfolk:
		var bodies := PackedVector3Array()
		for id in players:
			bodies.append((players[id] as Node3D).global_position)
		# (Every other tick: nobody can tell, and they cost as much as a dozen bots.)
		if _tick % 2 == 0:
			townsfolk.tick(dt * 2.0, bodies)
		if _tick % Townsfolk.SEND_EVERY == 0:
			_rpc_npcs.rpc(_tick, townsfolk.snapshot())
	if costing:
		_lap("townsfolk")
	if drill:
		drill.tick(dt)
	for t in _targets:
		if not t[2]:
			t[3] -= dt
			if t[3] <= 0.0:
				t[1] = NetPlayer.MAX_HP
				t[2] = true
	if _tick % SNAPSHOT_EVERY == 0:
		_send_snapshots()
		if not vehicles.is_empty():
			var cars := []
			for vid: int in vehicles:
				cars.append((vehicles[vid] as Vehicle).to_array())
			_rpc_vehicles.rpc(cars)
		_update_target_visuals()
	if costing:
		_lap("snapshots")
		cost["ticks"] = int(cost.get("ticks", 0)) + 1


## Simulates one input frame on the server and resolves any shots it fired.
## Server: which human players fire from a touch screen (their last input's NetInput.TOUCH), by
## peer. Bots fire as they do (bot_input): the owner's rule, Dec 13: "a bot's strength is my
## strength" (the same weapon's damage, rate and recoil). On a touch screen a player's kick and
## spread are NetPlayer.TOUCH_KICK and TOUCH_SPREAD of a mouse's, and the bots kicked a mouse's
## full kick: a third more than the player they fought.
var _touch_humans := {}


## Server: a bot's input `f` as it is stepped: with NetInput.TOUCH when a human player fires from a
## touch screen (`touch_humans`: by peer, whether each does), so its weapon kicks and spreads as
## theirs; without it when all of them use a mouse.
static func bot_input(f: NetInput, touch_humans: Dictionary) -> NetInput:
	if true in touch_humans.values():
		f.buttons |= NetInput.TOUCH
	else:
		f.buttons &= ~NetInput.TOUCH
	return f


func _run_server_input(p: NetPlayer, f: NetInput, dt: float, view_tick: float) -> Dictionary:
	if _bots.has(p.peer_id):
		bot_input(f, _touch_humans)
	else:
		_touch_humans[p.peer_id] = f.has(NetInput.TOUCH)
	# Driving: the stick drives the car (forward throttle, back brake / reverse, sideways steer);
	# USE gets out. No moving on foot nor shooting.
	if p.in_vehicle != 0 and vehicles.has(p.in_vehicle):
		var car: Vehicle = vehicles[p.in_vehicle]
		if car.seat_of(p.peer_id) == 0:
			car.set_meta("throttle", -f.move.y)
			car.set_meta("steer", f.move.x)
		p.yaw = f.yaw
		p.pitch = f.pitch
		var use_now := f.has(NetInput.USE)
		if use_now and not p.get_meta("use_held", false):
			_server_leave_vehicle(p)
		p.set_meta("use_held", use_now)
		# At a technical's gun: on to the step below, which fires it (NetPlayer.simulate).
		if not p.at_mounted_gun():
			return {"shots": []}
	var t_sim := Time.get_ticks_usec()
	p.wind = _wind_now
	var res := p.simulate(f, dt)
	cost["body: simulate"] = int(cost.get("body: simulate", 0)) + Time.get_ticks_usec() - t_sim
	# A hard landing hurts (a jump off a roof): the circle's way, past any armour, its own name
	# in the kill feed.
	if p.alive and p.landed_at > 0.0 and not p.chute:
		var pc: BalanceConfig = p.cfg if p.cfg else cfg
		var hurt: float = pc.fall_damage(p.landed_at)
		# Landing harder still breaks a leg (Wow::Wounds::Fall).
		if p.landed_at > pc.fall_fracture_speed:
			p.leg_wound = true
		if hurt > 0.0:
			_damage(ZONE_KILLER, null, p, hurt, false, "fall", true)
			_rpc_hard_landing.rpc(p.peer_id, hurt)
	# A first-aid kit used mends the leg; it, a bandage or a syringe stops a bleeding.
	var healed := String(res.get("healed", ""))
	if healed == "kit":
		p.leg_wound = false
		p.arm_wound = false
	if healed in ["kit", "bandage", "syringe"]:
		p.bleed_rate = 0.0
	# An open wound bleeds (not while knocked down: that has its own bleeding out).
	if p.alive and not p.knocked and p.bleed_rate > 0.0:
		var bled: Array = (p.cfg if p.cfg else cfg).bleed_step(p.bleed_rate, dt)
		p.bleed_rate = bled[1]
		if float(bled[0]) > 0.0:
			_damage(ZONE_KILLER, null, p, bled[0], false, "bleeding")
	# No breath left in deep water: drowning, past any armour.
	if p.drowning():
		_damage(ZONE_KILLER, null, p, (p.cfg if p.cfg else cfg).drown_damage_per_sec * dt, false, "drowned")
	var use := f.has(NetInput.USE)
	if use and not p.get_meta("use_held", false) and p.alive:
		# A weapon in reach first, else a door.
		# (Hurt at a guest house's door: he knocks, before all else. Inside: he asks to go.)
		if p.haven_left > 0.0:
			haven_play.ask_out(p)
		elif not haven_play.knock(p) and not _server_pick_up(p) and not _server_enter_vehicle(p) and not _server_use_power(p):
			_server_use_door(p)
	p.set_meta("use_held", use)
	var falcon_now := f.has(NetInput.FALCON)
	if falcon_now and not p.get_meta("falcon_held", false):
		_server_release_falcon(p)
	p.set_meta("falcon_held", falcon_now)
	# One shot is `pellets` aims (a shotgun's): one sound and one hit marker for them all.
	var per: int = maxi(res.get("pellets", 1), 1)
	var shots: Array = res["shots"]
	var t_shots := Time.get_ticks_usec()
	for i in range(0, shots.size(), per):
		var hit := {}
		for k in range(i, mini(i + per, shots.size())):
			var r := _server_shot(p, shots[k], view_tick, k == i, false)
			if not r.is_empty():
				hit["head"] = hit.get("head", false) or r["head"]
				hit["killed"] = hit.get("killed", false) or r["killed"]
		if not hit.is_empty():
			_notify_hit(p.peer_id, hit["head"], hit["killed"])
	if not shots.is_empty():
		cost["body: shots"] = int(cost.get("body: shots", 0)) + Time.get_ticks_usec() - t_shots
	if res.has("throw"):
		_server_throw(p, f, res["throw"], throw_kind(res))
	if res.get("punch", false):
		_server_punch(p)
	return res


## A punch thrown (Loadout.punch_*; the weapon put away): the nearest other player square in front
## within reach and in sight, not a teammate, takes Loadout.PUNCH_DAMAGE (a hit on the body, which a
## vest eases). Returns the one hit, or null.
func _server_punch(p: NetPlayer) -> NetPlayer:
	var eye := p.eye_position()
	var look := Hitscan.direction(p.yaw, p.pitch)
	var best: NetPlayer = null
	var best_d := Loadout.PUNCH_REACH
	for id: int in players:
		var q: NetPlayer = players[id]
		if q == p or not q.alive or (tdm and tdm.team_of(id) == tdm.team_of(p.peer_id)):
			continue
		# The body's middle (lower lying or crouched: its eye less a little).
		var body := q.eye_position() - Vector3(0.0, 0.35 if q.stance() == 0 else 0.15, 0.0)
		var to := body - eye
		var d := to.length()
		if d > best_d or d < 0.01 or look.dot(to / d) < Loadout.PUNCH_CONE:
			continue
		var ray := PhysicsRayQueryParameters3D.create(eye, body)
		ray.exclude = [p.get_rid(), q.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		best = q
		best_d = d
	if best:
		var killed := _damage(p.peer_id, p, best, Loadout.PUNCH_DAMAGE, false, "fists")
		_notify_hit(p.peer_id, false, killed)
	return best


## One bullet (or pellet). `loud`: it carries the shot's sound and flash (the first pellet);
## `notify`: tell the shooter about a hit here (else the caller does, once per shot). Returns
## {"head", "killed"} when it hit a player or a target, else {}.
func _server_shot(shooter: NetPlayer, aim: Vector2, view_tick: float, loud := true, notify := true) -> Dictionary:
	var data := shooter.weapon.data
	if data.id == "rockets":
		_launch_rocket(shooter, aim)
		return {}
	if data.bullet_speed > 0.0:
		_fire_bullet(shooter, aim, view_tick, loud)
		return {}
	var origin := shooter.eye_position()
	var dir := Hitscan.direction(aim.x, aim.y)
	var world := _world_ray(origin, dir, data.max_range)
	var max_d: float = world["dist"]
	var vt := clampf(view_tick, float(_tick - MAX_REWIND_TICKS), float(_tick))
	var best := _bullet_best(shooter, origin, dir, max_d, vt)
	var surface: int = world["surface"]
	var normal: Vector3 = world["normal"]
	var dist := max_d
	var result := {}
	if not best.is_empty():
		dist = best["dist"]
		normal = -dir
		var applied := _apply_bullet(shooter, data, best, dist, notify)
		surface = applied["surface"]
		result = applied["result"]
	var end := origin + dir * dist
	_lights_hit(origin, dir, dist)
	_heard_shot(shooter)
	_rpc_shot_fx.rpc(shooter.peer_id, origin, end, surface, normal, shooter.loadout.held_index(), loud)
	if mode == "host" and shooter != local_player:
		_show_remote_shot(shooter.peer_id, origin, end, surface, normal, shooter.loadout.held_index(), loud)
	return result


## The bots and the townspeople who hear `shooter` fire.
func _heard_shot(shooter: NetPlayer) -> void:
	_fired_at[shooter.peer_id] = _tick
	flock_play.bang(shooter.global_position, Flocks.SHOT_QUIET if shooter.loadout.current() and shooter.loadout.current().mods & Attachments.SUPPRESSOR else Flocks.SHOT)
	if _town_remembers() and shooter.peer_id > 0:
		districts.change(shooter.global_position, DistrictMemory.SHOT)
	for id in _bots:
		if tdm.enemies(id, shooter.peer_id) if tdm else shooter.peer_id > 0:
			_bots[id].hear_shot(shooter.global_position, shooter)
	if townsfolk:
		townsfolk.hear_shot(shooter.global_position)


## The nearest player or practice target a bullet from `origin` along `dir` meets within `max_d`,
## the players as they stood at `vt` (lag compensation): {"dist", "head", "legs", "player" or
## "target"}, or {}.
func _bullet_best(shooter: NetPlayer, origin: Vector3, dir: Vector3, max_d: float, vt: float) -> Dictionary:
	var best := {}
	for id in players:
		var p: NetPlayer = players[id]
		if p == shooter or not p.alive or p.haven_left > 0.0:
			continue
		# Team match: bullets pass teammates. Free-for-all: bots do not shoot each other.
		if (tdm and not tdm.can_damage(shooter.peer_id, id)) or (tdm == null and shooter.peer_id < 0 and id < 0):
			continue
		var pose := p.history.sample(vt)
		if pose.is_empty() or not pose[2]:
			continue
		var h := Hitscan.hit_pose(origin, dir, pose[0], pose[1], pose[3], pose[4], max_d)
		if not h.is_empty() and (best.is_empty() or h["dist"] < best["dist"]):
			best = h
			best["player"] = p
	for i in _targets.size():
		var t: Array = _targets[i]
		if not t[2]:
			continue
		var h := Hitscan.hit_player(origin, dir, t[0], false, max_d)
		if not h.is_empty() and (best.is_empty() or h["dist"] < best["dist"]):
			best = h
			best["target"] = i
	# An enemy falcon, where the shooter saw it (`vt`: it flies 22 m/s, a tenth of a second is 2 m).
	for fid: int in falcons:
		var bird: FalconSim = falcons[fid]
		if not _falcon_foe(bird, shooter.peer_id):
			continue
		var at := bird.position_at(maxf(bird.t - (float(_tick) - vt) * _tick_dt(), 0.0))
		var d := FalconSim.hit(origin, dir, at, max_d)
		if d >= 0.0 and (best.is_empty() or d < best["dist"]):
			best = {"dist": d, "head": false, "falcon": fid}
	return best


## A bullet's hit on `best` (from _bullet_best) after `dist` metres: the damage done (by the
## weapon's fall-off) and the hit marker. Returns {"result": {"head", "killed"}, "surface"}.
func _apply_bullet(shooter: NetPlayer, data: WeaponData, best: Dictionary, dist: float, notify: bool) -> Dictionary:
	var surface: int
	var dmg := data.damage_at(dist, best["head"], best.get("legs", false))
	var killed := false
	if best.has("player"):
		killed = _damage(shooter.peer_id, shooter, best["player"], dmg, best["head"], data.id, best.get("legs", false), best.get("arm", false), data.armor_piercing)
		surface = RangeFx.Surface.FLESH
	elif best.has("falcon"):
		killed = falcons.has(best["falcon"])
		if killed:
			falcon_shot.emit(best["falcon"], shooter.peer_id)
			_falcon_end(best["falcon"], true)
		surface = RangeFx.Surface.FLESH
	else:
		var t: Array = _targets[best["target"]]
		t[1] = maxf(t[1] - dmg, 0.0)
		killed = t[1] <= 0.0
		if killed:
			t[2] = false
			t[3] = RESPAWN_TIME
			if drill:
				drill.target_down(shooter.peer_id)
				t[3] = drill.target_back(RESPAWN_TIME)
		surface = RangeFx.Surface.CONCRETE
	if notify:
		_notify_hit(shooter.peer_id, best["head"], killed)
	return {"result": {"head": best["head"], "killed": killed}, "surface": surface}


# --- Bullets in flight (a weapon with a bullet_speed) ------------------------------

## Gravity on a bullet (m/s^2) and the most it flies (seconds).
const BULLET_GRAVITY := 9.8
const BULLET_LIFE := 2.0
## Server: bullets in flight, each {"shooter", "data", "pos", "vel", "vt" (the view tick it was
## fired at), "age" (ticks), "run" (metres flown)}.
var _bullets: Array = []


## Server: a bullet leaves `shooter`'s eye along `aim`. Its sound, flash and the first stretch of
## its tracer now; where it lands, and what it does there, when it gets there (_step_bullets).
func _fire_bullet(shooter: NetPlayer, aim: Vector2, view_tick: float, loud: bool) -> void:
	var data := shooter.weapon.data
	var origin := shooter.eye_position()
	var dir := Hitscan.direction(aim.x, aim.y)
	_bullets.append({"shooter": shooter, "data": data, "pos": origin, "vel": dir * data.bullet_speed,
		"vt": clampf(view_tick, float(_tick - MAX_REWIND_TICKS), float(_tick)), "age": 0, "run": 0.0})
	# The tracer to where the bullet comes down on the world (players aside: the landing says those).
	var end: Vector3 = bullet_path(origin, dir, data)["end"]
	_heard_shot(shooter)
	_rpc_shot_fx.rpc(shooter.peer_id, origin, end, RangeFx.Surface.NONE, -dir, shooter.loadout.held_index(), loud)
	if mode == "host" and shooter != local_player:
		_show_remote_shot(shooter.peer_id, origin, end, RangeFx.Surface.NONE, -dir, shooter.loadout.held_index(), loud)


## Where a bullet fired from `origin` along `dir` comes down on the world (walls and ground, not
## players), falling as _step_bullets flies it: {"end", "surface", "normal"}. For its tracer, the
## same on every machine.
func bullet_path(origin: Vector3, dir: Vector3, data: WeaponData) -> Dictionary:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var pos := origin
	var vel := dir * data.bullet_speed
	var run := 0.0
	var t := 0.0
	while run < data.max_range and t < BULLET_LIFE:
		var to := pos + vel * dt + Vector3(0.0, -0.5 * BULLET_GRAVITY * dt * dt, 0.0)
		vel.y -= BULLET_GRAVITY * dt
		var seg := to - pos
		var length := seg.length()
		var hit := _world_ray(pos, seg / maxf(length, 0.0001), length)
		if float(hit["dist"]) < length:
			return {"end": pos + seg / maxf(length, 0.0001) * float(hit["dist"]), "surface": hit["surface"], "normal": hit["normal"]}
		pos = to
		run += length
		t += dt
	return {"end": pos, "surface": RangeFx.Surface.NONE, "normal": -dir}


## Server, each tick: every bullet flies one tick's stretch, falling; on the way it meets a wall or
## a player as they stood that moment of its flight (its view tick plus its age: a player who moves
## while it flies has to be led), hurts them by the distance flown, and is gone.
func _step_bullets(dt: float) -> void:
	for b: Dictionary in _bullets.duplicate():
		var shooter: NetPlayer = b["shooter"]
		var data: WeaponData = b["data"]
		var from: Vector3 = b["pos"]
		var vel: Vector3 = b["vel"]
		var to := from + vel * dt + Vector3(0.0, -0.5 * BULLET_GRAVITY * dt * dt, 0.0)
		b["vel"] = vel + Vector3(0.0, -BULLET_GRAVITY * dt, 0.0)
		var seg := to - from
		var length := seg.length()
		var dir := seg / maxf(length, 0.0001)
		var world := _world_ray(from, dir, length)
		_lights_hit(from, dir, world["dist"])
		var best := {}
		if is_instance_valid(shooter):
			best = _bullet_best(shooter, from, dir, world["dist"], minf(float(b["vt"]) + float(b["age"]), float(_tick)))
		if not best.is_empty() or float(world["dist"]) < length:
			var d: float = best["dist"] if not best.is_empty() else world["dist"]
			var surface: int = world["surface"]
			var normal: Vector3 = world["normal"]
			if not best.is_empty():
				var applied := _apply_bullet(shooter, data, best, float(b["run"]) + d, true)
				surface = applied["surface"]
				normal = -dir
			var at := from + dir * d
			_rpc_bullet_lands.rpc(at, surface, normal)
			if mode == "host":
				_bullet_lands(at, surface, normal)
			_bullets.erase(b)
			continue
		b["pos"] = to
		b["age"] = int(b["age"]) + 1
		b["run"] = float(b["run"]) + length
		if float(b["run"]) > data.max_range or float(b["age"]) * dt > BULLET_LIFE or not is_instance_valid(shooter):
			_bullets.erase(b)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_bullet_lands(at: Vector3, surface: int, normal: Vector3) -> void:
	_bullet_lands(at, surface, normal)


## Where a bullet in flight landed: its impact (dust, sparks or blood).
func _bullet_lands(at: Vector3, surface: int, normal: Vector3) -> void:
	if _fx and surface != RangeFx.Surface.NONE:
		_fx.impact(at, normal, surface)


## Simple fire: the trigger pulls itself while the crosshair is on an enemy. Only the trigger:
## the aim is the player's own, and the server judges the shots as any others.
func auto_trigger(buttons: int) -> int:
	if Settings.touch_fire_mode == 1 and crosshair_on_enemy():
		buttons |= NetInput.FIRE
	return buttons


## Whether the local player's crosshair is on an enemy they could hit now: one standing within
## the weapon's range, its body (as the server's hit test shapes it, where this client draws it)
## on the line of sight before any wall. For simple fire.
func crosshair_on_enemy() -> bool:
	var me := local_player
	if me == null or not me.alive or me.weapon == null:
		return false
	var origin := me.eye_position()
	# Where the crosshair is on screen: the look plus the weapon's recoil, which moves the camera
	# and the bullets alike (left out, a long burst's climb kept it firing over a head).
	var r := me.weapon.recoil
	var dir := Hitscan.direction(wrapf(_look_yaw + deg_to_rad(r.y), -PI, PI), _look_pitch + deg_to_rad(r.x))
	var reach: float = _world_ray(origin, dir, me.weapon.data.max_range)["dist"]
	for id in players:
		var p: NetPlayer = players[id]
		if p == me or not p.alive or p.replay_hidden:
			continue
		if tdm and not tdm.enemies(me.peer_id, id):
			continue
		if not Hitscan.hit_pose(origin, dir, p.global_position, p.stance(), p.yaw, p.lean, reach).is_empty():
			return true
	return false


## Server: `dmg` to `v` from `attacker_id` (`attacker` may be gone: null), made `with` a weapon
## id, "grenade" or "mortar" ("" for none). Returns whether it killed; a kill scores in a team
## match and goes to the kill feed.
## Bots are exactly as strong as the player they fight (the owner, Dec 13: "البوت قوته تكون نفس
## قوتي، انا ضعيف هو ضعيف، انا قوي هو قوي"). Same health, same rules of every gun; on top, a bot's
## shot at a player hurts at most what the player's own best loaded gun would (damage a second),
## and a player's shot at a bot meets no better vest or helmet than the player's own. How hard the
## bots are (Settings.bot_difficulty) is only in how they play: reaction, aim, awareness
## (BotBrain.skill), never in their numbers.
const PARITY_FLOOR := 0.45


## The damage a second of `l`'s best gun with rounds left (0: none).
static func gun_power(l: Loadout) -> float:
	var best := 0.0
	if l == null:
		return best
	for w: WeaponSim in l.weapons:
		if w == null or w.data == null or w.ammo + w.reserve <= 0:
			continue
		best = maxf(best, w.data.damage * float(w.data.pellets) / maxf(w.data.fire_interval(), 0.01))
	return best


## What a bot's hit on a player is worth: the player's best gun over the bot's (at most 1; with
## no gun the player still gets hurt, PARITY_FLOOR).
static func parity_factor(bot: Loadout, human: Loadout) -> float:
	var b := gun_power(bot)
	if b <= 0.0:
		return 1.0
	return clampf(gun_power(human) / b, PARITY_FLOOR, 1.0)


## The level index (0-based) of a worn vest or helmet, -1 for none.
static func gear_cap(left: float, level: int) -> int:
	return NetPlayer.level_of(level) - 1 if left > 0.0 else -1


## What a vest's or helmet's `share` takes off a hit whose round goes through `piercing` of it.
static func armour_share(share: float, piercing: float) -> float:
	return share * (1.0 - clampf(piercing, 0.0, 1.0))


func _damage(attacker_id: int, attacker: NetPlayer, v: NetPlayer, dmg: float, head: bool, with := "", legs := false, arm := false, piercing := 0.0) -> bool:
	# A story's captive, not yet reached, cannot be hurt.
	if story and story.is_shielded(v.peer_id):
		return false
	# Under someone's roof no one touches him.
	if v.haven_left > 0.0:
		return false
	# A story at a level: what a mercenary's hit does to the player (1.0 at Normal).
	if story and attacker_id != ZONE_KILLER:
		dmg *= story.damage_factor(attacker_id, v.peer_id)
	# Bots as strong as the player they fight (parity_factor): a bot's shot at a player hurts no
	# more than the player's own best gun would.
	var parity := story == null and attacker != null and attacker_id != ZONE_KILLER and attacker_id != v.peer_id
	var bot_shoots := parity and _bots.has(attacker_id) and not _bots.has(v.peer_id)
	var shot_at_bot := parity and _bots.has(v.peer_id) and not _bots.has(attacker_id)
	if bot_shoots:
		dmg *= parity_factor(attacker.loadout, v.loadout)
	# Whoever hurts a caravan's guard is its enemy.
	if caravan and attacker and _caravan_guards.has(v.peer_id) and not _caravan_guards.has(attacker_id):
		_caravan_hostile[attacker_id] = true
	# (Who last hurt whom, with what: read by tests tracing an unexpected hit.)
	v.set_meta("last_hit_by", [attacker_id, with, snappedf(dmg, 0.1)])
	# A vest takes its share off a hit on the body from a weapon (not the circle), a helmet off a
	# headshot, each wearing with it (as in PUBG: the vest covers neither the head nor the legs).
	if attacker_id != ZONE_KILLER:
		# (Each level its own share and wear: NetPlayer.VEST_SHARES; worn out, it is gone.)
		if head and v.helmet > 0.0:
			var hl := NetPlayer.level_of(v.helmet_level) - 1
			# (A bot's helmet keeps off no more than the shooting player's own would.)
			var hk := mini(hl, gear_cap(attacker.helmet, attacker.helmet_level)) if shot_at_bot else hl
			dmg *= 1.0 - (armour_share(float(NetPlayer.HELMET_SHARES[hk]), piercing) if hk >= 0 else 0.0)
			v.helmet = maxf(v.helmet - float(NetPlayer.HELMET_WEARS[hl]), 0.0)
			if v.helmet <= 0.0:
				v.helmet_level = 0
		elif not head and not legs and v.armor > 0.0:
			var al := NetPlayer.level_of(v.armor_level) - 1
			var ak := mini(al, gear_cap(attacker.armor, attacker.armor_level)) if shot_at_bot else al
			dmg *= 1.0 - (armour_share(float(NetPlayer.VEST_SHARES[ak]), piercing) if ak >= 0 else 0.0)
			v.armor = maxf(v.armor - float(NetPlayer.VEST_WEARS[al]), 0.0)
			if v.armor <= 0.0:
				v.armor_level = 0
	var hp_before := v.hp
	v.hp = maxf(v.hp - dmg, 0.0)
	# (A combat operation counts the damage each deals to enemies, for the card at the end.)
	if match_mode == "op" and attacker and attacker_id != v.peer_id and _runs.has(attacker_id) and tdm and tdm.enemies(attacker_id, v.peer_id):
		_runs[attacker_id][0] += hp_before - v.hp
	# A hard hit from a weapon (not the head) opens a wound that bleeds (Wow::Wounds::OnHit).
	if attacker_id != ZONE_KILLER and v.hp > 0.0:
		v.bleed_rate = (v.cfg if v.cfg else cfg).bleed_after_hit(v.bleed_rate, dmg, head, legs or arm)
	# A hard hit in the leg from a weapon hurts it (a limp until a kit mends it: Wow::Wounds's LimbFrom).
	if legs and attacker_id != ZONE_KILLER and dmg >= (v.cfg.limb_from if v.cfg else cfg.limb_from):
		v.leg_wound = true
	# One in an arm: the aim shakes until a kit mends it.
	if arm and attacker_id != ZONE_KILLER and dmg >= (v.cfg.limb_from if v.cfg else cfg.limb_from):
		v.arm_wound = true
	if _bots.has(v.peer_id) and attacker:
		# A bot that is hit knows where it came from (and may turn to it from another fight).
		_bots[v.peer_id].was_hit(attacker.global_position, attacker)
	if v.hp > 0.0:
		return false
	# A combat operation: the first fall knocks down instead of killing, while a teammate still
	# stands to come and revive (as in PUBG's squads); bleeding out from there.
	if match_mode == "op" and tdm and tdm.phase == TdmMatch.Phase.PLAYING and not v.knocked and _standing_mates(v) > 0:
		v.knocked = true
		v.hp = BLEED_HP
		v.revive = 0.0
		return false
	v.knocked = false
	v.alive = false
	# The wanted down: the hunt is over, and an enemy who did it claims the bounty.
	if bounty.on_death(v.peer_id):
		var claimer := attacker_id if tdm and attacker and tdm.enemies(attacker_id, v.peer_id) else 0
		if claimer != 0:
			tdm.add_score(claimer, Bounty.CLAIM_POINTS)
			_challenge(claimer, "bounty_claimed")
		_bounty_say("claimed", v.peer_id, v.global_position, claimer)
	# Kill streaks (as in Call of Duty): kills in a row without dying; three in a row gives the
	# killer's team a UAV that shows the enemies on the minimap for UAV_TIME seconds.
	_streaks[v.peer_id] = 0
	if v.in_vehicle != 0:
		_server_leave_vehicle(v)
	# (A kill by a streak's own reward, the mortar, does not count towards the next one.)
	if tdm and attacker and tdm.enemies(attacker_id, v.peer_id) and not _streak_blast:
		_streaks[attacker_id] = int(_streaks.get(attacker_id, 0)) + 1
		if int(_streaks[attacker_id]) == UAV_STREAK:
			var team := tdm.team_of(attacker_id)
			_set_uav(team, UAV_TIME)
			_rpc_uav.rpc(team, UAV_TIME)
		elif int(_streaks[attacker_id]) == MORTAR_STREAK:
			_call_mortar(attacker_id)
		if match_mode != "story" and bounty.on_streak(attacker_id, int(_streaks[attacker_id])):
			_bounty_say("new", attacker_id, attacker.global_position, 0)
	v.respawn_left = tdm.respawn_wait(tdm.team_of(v.peer_id)) if tdm else RESPAWN_TIME
	var war_wait := war_fight.wait(v.peer_id) if war_fight else -1.0
	if war_wait >= 0.0:
		v.respawn_left = war_wait
	# A caravan's guard down stays down (it is taken away with the caravan).
	if _caravan_guards.has(v.peer_id):
		v.respawn_left = INF
	# The town remembers a killing by a player in its streets (a caravan's guard the more).
	if _town_remembers() and attacker_id > 0 and attacker_id != v.peer_id:
		districts.change(v.global_position, DistrictMemory.GUARD if _caravan_guards.has(v.peer_id) else DistrictMemory.KILL)
	if drill:
		drill.on_down(v, attacker_id, head)
	# A story's enemy stays down (taken away later); nobody comes back for it.
	if story and story.is_enemy(v.peer_id):
		v.respawn_left = INF
		story.on_down(v.peer_id)
	elif story:
		story.on_friend_down(v.peer_id)
	# A combat operation: one life a round (everyone comes back when the next one starts).
	if match_mode == "op" and tdm.phase == TdmMatch.Phase.PLAYING:
		v.respawn_left = INF
	var gun: WeaponSim = v.loadout.weapons[v.loadout.primary]
	if match_mode == "op":
		# PUBG's death crate: everything they had round a crate where they fell, the vest and the
		# helmet as worn as they were.
		var at := v.global_position
		# (Killed in the air or over a drop: the crate lies on what is under them, not in the air.)
		if not v.grounded:
			var below := v.height_over_ground()
			if below < 1000.0:
				at.y -= below
		var facing := Basis(Vector3.UP, v.yaw)
		var things := death_crate_things(v.loadout, gun, v.armor, v.helmet, v.armor_level, v.helmet_level)
		if not things.is_empty():
			_drop_pickup(KIND_CRATE, 0, 0, at, true)
		# Round the crate, a ring of them inside its reach (taken from the crate's list).
		for i in things.size():
			var a := TAU * float(i) / float(things.size())
			var ring := 0.55 if things.size() <= 8 else 0.55 + 0.3 * float(i % 2)
			var t: Array = things[i]
			_drop_pickup(int(t[0]), int(t[1]), int(t[2]), at + facing * Vector3(cos(a) * ring, 0.0, sin(a) * ring), true)
		v.loadout.bandages = 0
		v.loadout.kits = 0
		v.loadout.grenades = 0
		v.loadout.smokes = 0
		v.loadout.flashes = 0
		v.loadout.syringes = 0
		v.loadout.pills = 0
		v.loadout.pack = 0
		v.armor = 0.0
		v.helmet = 0.0
		v.armor_level = 0
		v.helmet_level = 0
	else:
		_drop_pickup(v.loadout.primary, gun.ammo, gun.reserve, v.global_position)
		if v.loadout.primary2 >= 0:
			var gun2: WeaponSim = v.loadout.weapons[v.loadout.primary2]
			_drop_pickup(v.loadout.primary2, gun2.ammo, gun2.reserve, v.global_position + Vector3(0.6, 0, 0))
	# Kill Confirmed (Call of Duty): the fallen drop their tag; an enemy picking it up confirms the
	# kill (a point), a teammate picking it up denies it.
	if match_mode == "kc" and tdm and tdm.phase == TdmMatch.Phase.PLAYING and tdm.team_of(v.peer_id) >= 0:
		_drop_pickup(KIND_TAG0 + tdm.team_of(v.peer_id), 0, 0, v.global_position + Vector3(0, 0.6, 0))
	# Daily and weekly challenges: a person's kill of an enemy (a story's enemy, a team match's
	# other side, anyone in a free-for-all), with the weapon's kind and the distance.
	if attacker_id > 0 and attacker and attacker_id != v.peer_id and (story.is_enemy(v.peer_id) if story else (tdm == null or tdm.enemies(attacker_id, v.peer_id))):
		var kill_info := {"weapon": _weapon_category(with), "distance": attacker.global_position.distance_to(v.global_position)}
		_challenge(attacker_id, "kill", kill_info)
		if head:
			_challenge(attacker_id, "headshot", kill_info)
	if tdm:
		tdm.on_kill(attacker_id, v.peer_id, head)
		_rpc_kill.rpc(attacker_id, v.peer_id, head, with)
		if mode == "host":
			_note_killer(attacker_id, v.peer_id)
			last_kill_with = with
			kill_feed.emit(attacker_id, v.peer_id, head)
	return true


# --- Primary weapon choice ----------------------------------------------------

## Catalog indices a player can take as primary (all but the pistol).
func primary_choices() -> Array[int]:
	var out: Array[int] = []
	for i in weapon_datas.size():
		if i != 1:
			out.append(i)
	return out


## The local player takes catalog entry `index` as primary: at once if they have only just
## (re)spawned, else from the next life.
func choose_primary(index: int) -> void:
	if not index in primary_choices():
		return
	chosen_primary = index
	if multiplayer.is_server():
		var now := _apply_choice(local_player, index)
		primary_chosen.emit(index, now)
	else:
		_rpc_choose.rpc_id(1, index)
		primary_chosen.emit(index, local_player != null and Time.get_ticks_msec() - _spawn_seen_at < CHOOSE_GRACE_MS)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_choose(index: Variant) -> void:
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()) or typeof(index) != TYPE_INT or not index in primary_choices():
		return
	var p: NetPlayer = players.get(multiplayer.get_remote_sender_id())
	if p:
		_apply_choice(p, index)


## Server: the choice holds from the next respawn; within CHOOSE_GRACE_MS of a spawn it applies
## at once (with full ammo), as picking a kit at the start point. Returns whether it applied now.
func _apply_choice(p: NetPlayer, index: int) -> bool:
	if p == null:
		return false
	p.loadout.choose_primary(index)
	# (And through a team match's warm-up, when nobody can fight yet: a player who joins with a
	# loadout from the lobby took longer than the grace to load the map.)
	var warmup := tdm != null and tdm.phase == TdmMatch.Phase.WARMUP and match_mode != "op"
	if p.alive and (warmup or Time.get_ticks_msec() - p.spawned_at < CHOOSE_GRACE_MS):
		p.loadout.refill()
		return true
	return false


# --- Weapons on the ground ---------------------------------------------------

## Server: a weapon left on the ground at `at` (catalog `kind`, with its ammo); tells everyone.
func _drop_pickup(kind: int, ammo: int, reserve: int, at: Vector3, kept := false) -> int:
	if kind == 1 or kind < 0 or (kind >= weapon_datas.size() and not kind in ITEM_KINDS):
		return -1
	var pid := _next_pickup
	_next_pickup += 1
	var yaw := randf() * TAU
	_add_pickup(pid, kind, ammo, reserve, at, yaw)
	_rpc_pickup_add.rpc(pid, kind, ammo, reserve, at, yaw)
	# (A death crate and what lies round it are `kept`: out of the PICKUPS_MAX count, which let only
	# the newest 20 things dropped lie about. With a hundred in a round, a crate was gone again as
	# soon as a few others fell anywhere on the map, before its killer got to it: the owner's phone,
	# Dec 14, "after I killed a player no loot button showed".)
	if kept:
		_pickups[pid]["kept"] = true
		return pid
	var dropped_ids: Array = _pickups.keys().filter(func(i: int) -> bool: return not _pickups[i].get("loot", false) and not _pickups[i].get("kept", false))
	if dropped_ids.size() > PICKUPS_MAX:
		var oldest: int = dropped_ids.min()
		_remove_pickup(oldest)
		_rpc_pickup_remove.rpc(oldest)
	return pid


## The backpack: the local player leaves `what` on the ground (see Loadout.drop).
func drop_item(what: String) -> void:
	if multiplayer.is_server():
		_server_drop(local_player, what)
	else:
		_rpc_drop.rpc_id(1, what)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_drop(what: Variant) -> void:
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()) or typeof(what) != TYPE_STRING:
		return
	_server_drop(players.get(multiplayer.get_remote_sender_id()), what)


## Server: `p` leaves `what` a step in front of it; it is not taken again by walking over it (by
## `p`: USE still takes it back). Returns the pickup's id, -1 for nothing.
func _server_drop(p: NetPlayer, what: String) -> int:
	if p == null or not p.alive or p.knocked or p.in_vehicle != 0:
		return -1
	var got := p.loadout.drop(what)
	if got.is_empty():
		return -1
	var at := p.global_position + Basis(Vector3.UP, p.yaw) * Vector3(0.0, 0.0, -0.9)
	var pid := -1
	if got[0] is String:
		var as_kind: int = {"bandage": KIND_BANDAGE, "kit": KIND_MEDKIT, "syringe": KIND_SYRINGE, "pills": KIND_PILLS}[got[0]]
		pid = _drop_pickup(as_kind, int(got[1]) if got[0] != "kit" else 0, 0, at)
	else:
		pid = _drop_pickup(int(got[0]), int(got[1]), int(got[2]), at)
	if pid >= 0:
		_pickups[pid]["left_by"] = p.peer_id
	return pid


## Server: `p` pressed USE: the nearest weapon on the ground in reach comes into the hands, and
## the one carried is left in its place.
func _server_pick_up(p: NetPlayer, want := -1, guns_only := false) -> bool:
	var best := -1
	var best_d := PICKUP_REACH
	for pid: int in _pickups_near(p.global_position, PICKUP_REACH):
		var at: Vector3 = _pickups[pid]["pos"]
		var d := Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length()
		var kind := int(_pickups[pid]["kind"])
		if d < best_d and absf(at.y - p.global_position.y) < 1.5 and (want < 0 or pid == want) and kind != KIND_CRATE \
				and (not guns_only or (kind >= 0 and kind < weapon_datas.size())):
			best = pid
			best_d = d
	if best < 0:
		return false
	var pk: Dictionary = _pickups[best]
	if int(pk["kind"]) == KIND_AMMO:
		return _take_ammo(p, best)
	if int(pk["kind"]) == KIND_ATTACH:
		var w := attach_target(p.loadout, int(pk["reserve"]))
		if w == null:
			return false
		w.mods = Attachments.fit(w.mods, int(pk["reserve"]))
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		_clear_empty_crates(pk["pos"])
		return true
	if int(pk["kind"]) == KIND_COMPASS:
		# One is enough: a second is left for someone else.
		if p.get_meta("compass", false):
			return false
		p.set_meta("compass", true)
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		if local_player and p == local_player:
			_compass_found()
		elif p.peer_id > 0:
			_rpc_compass_found.rpc_id(p.peer_id)
		return true
	# A vest or a helmet is put on (a fresh one; a worn one is left), a first-aid kit used at once.
	# Bandages and first-aid kits go with the player (up to what can be carried), for HEAL.
	if int(pk["kind"]) in [KIND_BANDAGE, KIND_MEDKIT, KIND_SYRINGE, KIND_PILLS]:
		var lo := p.loadout
		if int(pk["kind"]) == KIND_SYRINGE or int(pk["kind"]) == KIND_PILLS:
			# (One someone left holds what they left; one found: a syringe, or PILL_PACK pills.)
			var pills := int(pk["kind"]) == KIND_PILLS
			var have := lo.pills if pills else lo.syringes
			var most := lo.max_of("pills" if pills else "syringes")
			if have >= most:
				return false
			var n := mini(have + (int(pk["ammo"]) if int(pk["ammo"]) > 0 else (PILL_PACK if pills else 1)), most)
			if pills:
				lo.pills = n
			else:
				lo.syringes = n
		elif int(pk["kind"]) == KIND_BANDAGE:
			if lo.bandages >= lo.max_of("bandages"):
				return false
			# (A roll someone left holds what they left; one found, BANDAGE_PACK.)
			lo.bandages = mini(lo.bandages + (int(pk["ammo"]) if int(pk["ammo"]) > 0 else BANDAGE_PACK), lo.max_of("bandages"))
		else:
			if lo.kits >= lo.max_of("kits"):
				return false
			lo.kits += 1
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		_clear_empty_crates(pk["pos"])
		return true
	# A grenade: one more of its kind, up to what can be carried.
	if int(pk["kind"]) in THROWABLE_KINDS:
		var lo := p.loadout
		match int(pk["kind"]):
			KIND_FRAG:
				if lo.grenades >= lo.max_of("grenades"):
					return false
				lo.grenades += 1
			KIND_SMOKE:
				if lo.smokes >= lo.max_of("smokes"):
					return false
				lo.smokes += 1
			KIND_FLASH:
				if lo.flashes >= lo.max_of("flashes"):
					return false
				lo.flashes += 1
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		_clear_empty_crates(pk["pos"])
		return true
	if int(pk["kind"]) == KIND_BACKPACK:
		# A bigger one only; the one worn is left where it was (PUBG's).
		var lv := pickup_level(pk)
		if lv <= p.loadout.pack:
			return false
		var old := p.loadout.pack
		p.loadout.pack = lv
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		_clear_empty_crates(pk["pos"])
		if old > 0:
			_drop_left(p, KIND_BACKPACK, 0, old)
		return true
	if int(pk["kind"]) in [KIND_VEST, KIND_HELMET, KIND_MEDKIT]:
		# (One from a death crate is as worn as it was: its condition rides in "ammo"; 0: new.)
		var cond: float = float(pk["ammo"]) if int(pk["ammo"]) > 0 else 100.0
		# A higher level is better however worn; the same level only in better condition. The
		# one worn is left on the ground (PUBG's).
		var lv := pickup_level(pk)
		if int(pk["kind"]) == KIND_VEST:
			if not gear_better(lv, cond, p.armor_level, p.armor):
				return false
			if p.armor > 0.0:
				_drop_left(p, KIND_VEST, ceili(p.armor), NetPlayer.level_of(p.armor_level))
			p.armor = cond
			p.armor_level = lv
		elif int(pk["kind"]) == KIND_HELMET:
			if not gear_better(lv, cond, p.helmet_level, p.helmet):
				return false
			if p.helmet > 0.0:
				_drop_left(p, KIND_HELMET, ceili(p.helmet), NetPlayer.level_of(p.helmet_level))
			p.helmet = cond
			p.helmet_level = lv
		else:
			if p.hp >= NetPlayer.MAX_HP:
				return false
			p.hp = minf(p.hp + MEDKIT_HEAL, NetPlayer.MAX_HP)
		_remove_pickup(best)
		_rpc_pickup_remove.rpc(best)
		_clear_empty_crates(pk["pos"])
		return true
	var dropped := p.loadout.take(pk["kind"], pk["ammo"], pk["reserve"])
	_remove_pickup(best)
	_rpc_pickup_remove.rpc(best)
	_clear_empty_crates(pk["pos"])
	# An empty gun is not left lying about.
	if int(dropped[1]) + int(dropped[2]) > 0:
		_drop_pickup(dropped[0], dropped[1], dropped[2], p.global_position + Basis(Vector3.UP, p.yaw) * Vector3(0.3, 0.0, -0.5))
	return true


## Whether a vest or helmet of `level` in `cond` is better than the one worn (`worn_level`,
## `worn`; 0: none): a higher level, or the same in better condition.
static func gear_better(level: int, cond: float, worn_level: int, worn: float) -> bool:
	if worn <= 0.0:
		return true
	var a := NetPlayer.level_of(level)
	var b := NetPlayer.level_of(worn_level)
	return a > b or (a == b and cond > worn)


## Server: the gear `p` took another in place of is left at its feet, not taken again by walking
## over it (USE still takes it back).
func _drop_left(p: NetPlayer, kind: int, ammo: int, level: int) -> void:
	var pid := _drop_pickup(kind, ammo, level, p.global_position + Basis(Vector3.UP, p.yaw) * Vector3(-0.35, 0.0, -0.35))
	if pid >= 0:
		_pickups[pid]["left_by"] = p.peer_id


## Server: `p` takes ammo box `pid` into the long gun's spare rounds (not with only a pistol, nor
## when it carries all it can). Returns whether it was taken.
func _take_ammo(p: NetPlayer, pid: int) -> bool:
	# (Into the long gun in the hands, the second one if it is that.)
	var lo := p.loadout
	var into := lo.primary2 if lo.slot == 2 and lo.primary2 >= 0 else lo.primary
	if lo._empty(into):
		return false
	var gun: WeaponSim = lo.weapons[into]
	if gun.reserve >= gun.data.reserve:
		return false
	gun.reserve = mini(gun.reserve + gun.data.magazine * AMMO_MAGS, gun.data.reserve)
	_remove_pickup(pid)
	_rpc_pickup_remove.rpc(pid)
	return true


## Server: anyone standing on an ammo box takes it (as PUBG's walking over ammo), each tick.
## As PUBG's auto pick-up, also: a vest or helmet better than the one worn, and a long gun when a
## long-gun slot is free (the first has nothing to fire, or there is no second) and it is not the
## same gun as one carried; bandages and first-aid kits while there is room for them; an attachment
## that fits a gun carried, where that gun has nothing in its place (Dec 13). With both
## slots full a gun is still taken only with USE (it would leave one on the ground).
func _walk_over_ammo() -> void:
	# (Each player over what lies in their own cells: going through each thing near anyone and then
	# every player for it took 25 ms of a tick with 100 players.)
	for id in players:
		var p: NetPlayer = players[id]
		if not p.alive or p.knocked or p.in_plane:
			continue
		for pid: int in _pickups_near(p.global_position, AMMO_REACH):
			if not _pickups.has(pid):
				continue
			var kind := int(_pickups[pid]["kind"])
			var gun := kind >= 0 and kind < weapon_datas.size() and kind != 1
			if kind != KIND_AMMO and kind != KIND_VEST and kind != KIND_HELMET and kind != KIND_BANDAGE and kind != KIND_MEDKIT and not kind in THROWABLE_KINDS and not gun \
					and kind != KIND_BACKPACK and kind != KIND_SYRINGE and kind != KIND_PILLS and kind != KIND_ATTACH:
				continue
			var at: Vector3 = _pickups[pid]["pos"]
			if Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() >= AMMO_REACH \
					or absf(at.y - p.global_position.y) >= 1.5 or int(_pickups[pid].get("left_by", 0)) == id:
				continue
			# A death crate's things are taken from the crate (USE or the nearby list), as PUBG's: a
			# teammate kneeling by the fallen emptied it without a look.
			if kind != KIND_AMMO and _by_a_crate(at):
				continue
			if kind == KIND_AMMO:
				_take_ammo(p, pid)
				continue
			if gun:
				var lo := p.loadout
				if kind == lo.primary or kind == lo.primary2 or not (lo.primary_empty() or lo.primary2 < 0):
					continue
			_server_pick_up(p, pid)


## Server: a death crate lies within CRATE_REACH of `at`.
func _by_a_crate(at: Vector3) -> bool:
	for cid: int in _pickups_near(at, CRATE_REACH):
		if int(_pickups[cid]["kind"]) == KIND_CRATE and (_pickups[cid]["pos"] as Vector3).distance_to(at) < CRATE_REACH:
			return true
	return false


## What a killed player's death crate holds (PUBG's: everything they had), as [kind, ammo,
## reserve] rows: their long guns with their rounds, the vest and helmet as worn, the backpack, and
## every bandage, first-aid kit, syringe, pill and grenade they carried (before Dec 14 only the
## guns, vest, helmet, pack, syringes and pills went in: a player killed with the round's starting
## kit left an empty crate, and no loot button came up by it: the owner's phone, Dec 14, "after I
## killed a player no loot button showed").
static func death_crate_things(lo: Loadout, gun: WeaponSim, armor: float, helmet: float, armor_level: int, helmet_level: int) -> Array:
	var out: Array = []
	# (Not an empty gun: everyone starts the round with one.)
	if gun and gun.ammo + gun.reserve > 0:
		out.append([lo.primary, gun.ammo, gun.reserve])
	if lo.primary2 >= 0:
		var gun2: WeaponSim = lo.weapons[lo.primary2]
		if gun2.ammo + gun2.reserve > 0:
			out.append([lo.primary2, gun2.ammo, gun2.reserve])
	if armor > 0.0:
		out.append([KIND_VEST, ceili(armor), NetPlayer.level_of(armor_level)])
	if helmet > 0.0:
		out.append([KIND_HELMET, ceili(helmet), NetPlayer.level_of(helmet_level)])
	if lo.pack > 0:
		out.append([KIND_BACKPACK, 0, lo.pack])
	if lo.bandages > 0:
		out.append([KIND_BANDAGE, lo.bandages, 0])
	for k in mini(lo.kits, 3):
		out.append([KIND_MEDKIT, 0, 0])
	if lo.syringes > 0:
		out.append([KIND_SYRINGE, lo.syringes, 0])
	if lo.pills > 0:
		out.append([KIND_PILLS, lo.pills, 0])
	for pair: Array in [[lo.grenades, KIND_FRAG], [lo.smokes, KIND_SMOKE], [lo.flashes, KIND_FLASH]]:
		for k in mini(int(pair[0]), 3):
			out.append([pair[1], 0, 0])
	return out


## Server: a death crate near `at` with nothing left round it goes.
func _clear_empty_crates(at: Vector3) -> void:
	for cid: int in _pickups.keys():
		var c: Dictionary = _pickups[cid]
		if int(c["kind"]) != KIND_CRATE or (c["pos"] as Vector3).distance_to(at) > CRATE_REACH * 2.0:
			continue
		var left := false
		for pid: int in _pickups:
			if pid != cid and int(_pickups[pid]["kind"]) != KIND_CRATE and (_pickups[pid]["pos"] as Vector3).distance_to(c["pos"]) < CRATE_REACH:
				left = true
				break
		if not left:
			_remove_pickup(cid)
			_rpc_pickup_remove.rpc(cid)


## Server, combat operation: everyone starts the round high over the fighting area under a
## parachute, each team spread over the half of the area on its side, and steers down to where
## they want to land (as in PUBG's drop).
## A seed for this match's round and use `k` (the plane, the loot, the circles, the airdrop): the
## same on a re-run with the same --wow-seed, another every match.
## Seed 0 (--wow-seed=0, the tests) keeps the fixed layout of before: the same every match.
const FIXED_SEEDS := {3: 15485863, 7: 104729, 13: 7919, 5: 32452843}
func round_seed(k: int) -> int:
	var r := tdm.round if tdm else 0
	if match_seed == 0:
		return int(FIXED_SEEDS.get(k, 1)) * r + k
	return hash([match_seed, r, k])


func _drop_in(lead := PLANE_APPROACH) -> void:
	var area := fight_area()
	var rng := _plane_rng
	rng.seed = round_seed(3)
	# The plane's path: across the area in a direction of the round's, passing near its middle.
	var dir2 := Vector2.from_angle(rng.randf() * TAU)
	var mid := area.get_center() + dir2.orthogonal() * rng.randf_range(-0.15, 0.15) * area.size.length() * 0.5
	var half := absf(dir2.x) * area.size.x * 0.5 + absf(dir2.y) * area.size.y * 0.5 + PLANE_OVERRUN
	var from := Vector3(mid.x - dir2.x * half, DROP_HEIGHT, mid.y - dir2.y * half)
	var vel := Vector3(dir2.x, 0.0, dir2.y) * PLANE_SPEED
	var tps := Engine.physics_ticks_per_second
	var t0 := _tick + int(lead * tps)
	plane = [from, vel, t0, t0 + int(half * 2.0 / PLANE_SPEED * tps)]
	_plane_path = half * 2.0
	_run_since.clear()
	squad_play.clear()
	for id in players:
		_seat(id)


var _plane_rng := RandomNumberGenerator.new()
## The plane's path this round (m), for the bots' jumping points (_seat).
var _plane_path := 0.0


## Server, combat operation: `id` in their seat aboard the plane where it is now, alive and with
## no gun of their own yet. (When the bots jump and where to: SquadPlay.)
func _seat(id: int) -> void:
	var p: NetPlayer = players[id]
	var vel: Vector3 = plane[1]
	var seat := Basis.looking_at(vel.normalized(), Vector3.UP) * NetPlayer.plane_spot(0.0)
	var at: Vector3 = (plane[0] as Vector3) + vel * (float(_tick - int(plane[2])) / Engine.physics_ticks_per_second) + seat
	p.respawn(at)
	p.loadout.strip_primary()
	p.global_position = at
	p.velocity = vel
	p.chute = false
	p.freefall = false
	p.in_plane = true
	p.plane_run = 0.0
	p.ramp_down = false


## Server, combat operation, through the lobby: everyone aboard from the moment they come in (the
## owner, Dec 15: "I boarded the plane, then found myself on the ground before the jump"; the five
## seconds' lobby stood them in the street first). The plane flies in from far enough off to reach
## the area as play starts; whoever joins, a bot filling a place included, takes their seat in it.
func _keep_aboard() -> void:
	if tdm == null or tdm.phase != TdmMatch.Phase.WARMUP and not (tdm.phase == TdmMatch.Phase.PLAYING and plane_share() < 0.0):
		return
	if plane.is_empty():
		_drop_in((tdm.clock if tdm.phase == TdmMatch.Phase.WARMUP else 0.0) + PLANE_APPROACH)
		return
	for id in players:
		if not (players[id] as NetPlayer).in_plane:
			_seat(id)


## Server, combat operation, as play starts: a lobby cut short (full early) brings the plane in
## PLANE_APPROACH seconds out, riders and all, not as far as its whole lobby had it.
func _plane_on_time() -> void:
	if plane.is_empty():
		_drop_in()
		return
	var tps := Engine.physics_ticks_per_second
	var early := int(plane[2]) - _tick - int(PLANE_APPROACH * tps)
	if early <= 0:
		return
	plane[2] = int(plane[2]) - early
	plane[3] = int(plane[3]) - early
	var gain: Vector3 = (plane[1] as Vector3) * (float(early) / tps)
	for id in players:
		var p: NetPlayer = players[id]
		if p.in_plane:
			p.global_position += gain


## Server: the plane's riders: bots jump at their point, and anyone still aboard is put out
## PLANE_LAST_OUT metres before the plane crosses the area's far edge (at the end of its path,
## PLANE_OVERRUN past the edge, they fell beyond the map's ground); the plane is gone a while after.
func _tick_plane() -> void:
	if plane.is_empty():
		return
	var share := plane_share()
	var last_out := _plane_last_out((int(plane[3]) - int(plane[2])) / float(Engine.physics_ticks_per_second) * PLANE_SPEED)
	for id in players:
		var p: NetPlayer = players[id]
		if not p.in_plane:
			continue
		p.ramp_down = share >= 0.0
		if share >= last_out or (id < 0 and squad_play.jumps(id, share)):
			p.start_run()
		# (A run the body's own steps did not finish, a connection gone quiet: out all the same.)
		if p.plane_run > 0.0:
			if not _run_since.has(id):
				_run_since[id] = _tick
			elif _tick - int(_run_since[id]) > int((NetPlayer.PLANE_RUN + 1.0) * Engine.physics_ticks_per_second):
				p.leave_plane()
	if share > 1.5:
		plane = []


var _run_since := {}


## How far open the plane's rear doors are (0 shut, 1 open) by its time now.
func plane_door() -> float:
	if plane.is_empty():
		return 0.0
	return clampf((plane_seconds() + DOOR_LEAD) / DOOR_TIME, 0.0, 1.0)


## Seconds from the start of the plane's path (share 0): negative on the way in.
func plane_seconds() -> float:
	if plane.is_empty():
		return 0.0
	var now := float(_tick) / Engine.physics_ticks_per_second if serving() else _render_time + INTERP_DELAY
	return now - float(int(plane[2])) / Engine.physics_ticks_per_second


## The share of the plane's path (`path` metres) at which anyone still aboard is put out.
static func _plane_last_out(path: float) -> float:
	# (A quarter of the way across at most: over the small town the path is short.)
	var margin := minf(PLANE_LAST_OUT, maxf(path - PLANE_OVERRUN * 2.0, 0.0) * 0.25)
	return clampf((path - PLANE_OVERRUN - margin) / maxf(path, 1.0), 0.05, 1.0)


## High up (aboard, falling free, under the canopy), the ground's haze thinned: 250 m up the
## streets below were seen through 300 m and more of the dust that hangs over a street, and the
## whole city was milky (the owner, Dec 12: "the city from the plane realistic"). The air clears
## from AIR_CLEAR_FROM to AIR_CLEAR_TO metres over the ground, down to AIR_CLEAR of the haze; the
## haze as set (by the time of day, the weather, a haboob) is kept and given back on the ground.
const AIR_CLEAR := 0.3
const AIR_CLEAR_FROM := 25.0
const AIR_CLEAR_TO := 160.0
## The shade's fill up there (a share of the ground's): the fill is strong for the lanes (a wall in
## shade beside a sunlit street, TimeOfDay.shade_energy), and seen from 200 m it lifted every shadow
## to the roofs' own cream, the whole city one flat tone (Riyadh drop, Dec 14). From the air a real
## noon city has its shadows at about a third of the lit roofs.
const AIR_SHADE := 0.45
## And a little less exposure: the frame from 200 m was nearly all bright cream (its middle at
## sRGB 205 of 255, its darkest twentieth at 165), where the street level is set for lanes in shade.
const AIR_EXPOSURE := 0.88
var _air_k := 0.0
var _air_fog := [-1.0, -1.0, -1.0, -1.0]
func _clear_air(dt: float) -> void:
	if _env == null or local_player == null or is_server_only():
		return
	var p := local_player
	var want := 0.0
	if p.in_plane:
		want = 1.0
	elif p.freefall or p.chute:
		want = smoothstep(AIR_CLEAR_FROM, AIR_CLEAR_TO, p.height_over_ground())
	var was := _air_k
	_air_k = move_toward(_air_k, want, dt * 0.5)
	if _air_k <= 0.0:
		if was > 0.0 and _air_fog[0] >= 0.0:
			_env.fog_density = _air_fog[0]
			_env.fog_height_density = _air_fog[1]
			_env.ambient_light_energy = _air_fog[2]
			_env.tonemap_exposure = _air_fog[3]
			_air_shadows(0.0)
		_air_fog = [_env.fog_density, _env.fog_height_density, _env.ambient_light_energy, _env.tonemap_exposure]
		return
	var k := lerpf(1.0, AIR_CLEAR, _air_k)
	_env.fog_density = float(_air_fog[0]) * k
	_env.fog_height_density = float(_air_fog[1]) * k
	_env.ambient_light_energy = float(_air_fog[2]) * lerpf(1.0, AIR_SHADE, _air_k)
	_env.tonemap_exposure = float(_air_fog[3]) * lerpf(1.0, AIR_EXPOSURE, _air_k)
	# (The shadows follow the height itself: on the slow ease of the haze they were still reaching
	# 300 m on the ground a few seconds after landing, 870 draw calls against 645.)
	_air_shadows(minf(_air_k, want))


## From the air the city had no shadows at all on the phone's tier: the sun's shadows reach 40 m
## (Low) or 60 m (Medium) from the eye, and 250 m up that is nothing, so every roof and street came
## out the same flat cream (the owner, Dec 14: "the improvement isn't noticeable"). Aboard, falling
## and under the canopy the shadows reach AIR_SHADOWS metres instead, coarse but over the whole
## city below; back on the ground the tier's own distance. (The frame up there carries half the
## ground's primitives: tools/drop_shot.gd.)
const AIR_SHADOWS := 520.0
func _air_shadows(k: float) -> void:
	if _sun == null:
		return
	var t := Quality.tier(Settings.graphics)
	var own := maxf(float(t["shadows"]), 1.0)
	var allowed := float(t["shadows"]) > 0.0 and Settings.shadows and not "shadows" in Settings.perf_off
	_sun.directional_shadow_max_distance = lerpf(own, maxf(own, AIR_SHADOWS), k) if allowed else own
	if map is CityMap:
		(map as CityMap).proxy_shadows(allowed and k > 0.05)


## Draws the plane where it is now (and takes it away when it has gone).
func _show_plane() -> void:
	if is_server_only():
		return
	if plane.is_empty():
		if _plane_node:
			_plane_node.queue_free()
			_plane_node = null
		return
	if _plane_node == null:
		_plane_node = PlaneModel.new()
		add_child(_plane_node)
	var vel: Vector3 = plane[1]
	var turn := Basis.looking_at(vel.normalized(), Vector3.UP)
	var at := plane_position()
	# On a client the rider's own body runs ahead of the plane drawn by the server's time (its
	# prediction, by the line's delay and the interpolation's): the jump would start metres in
	# front of the door. So aboard, and for a few seconds after the jump, the plane is drawn by the
	# rider's time, then eased back to the server's (where the others' jumps are seen).
	if not serving() and local_player:
		if local_player.in_plane:
			_plane_lead = local_player.global_position - turn * NetPlayer.plane_spot(local_player.plane_run) - at
			_plane_lead_t = PLANE_LEAD_KEEP
		elif _plane_lead_t > 0.0:
			_plane_lead_t -= get_process_delta_time()
		at += _plane_lead * clampf(_plane_lead_t / PLANE_LEAD_EASE, 0.0, 1.0)
	_plane_node.global_transform = Transform3D(turn, at)
	(_plane_node as PlaneModel).open(plane_door())
	# The local rider: the ramp down once the path starts (the client's own guess; the server's says).
	if local_player and local_player.in_plane and not serving():
		local_player.ramp_down = plane_seconds() >= 0.0
	_show_hold()


## The hold seen from inside while the local player rides (PlaneHold): built on boarding, gone
## once out; its seats filled with the riders still seated, the running ones down the hold.
var _hold: PlaneHold
func _show_hold() -> void:
	var aboard := local_player != null and local_player.in_plane and _plane_node != null
	if local_player:
		local_player.hold_frame = _plane_node.global_transform if aboard else Transform3D()
		local_player.hold_on = aboard
	if not aboard:
		if _hold:
			_hold.queue_free()
			_hold = null
		return
	if _hold == null:
		_hold = PlaneHold.new()
		_plane_node.add_child(_hold)
	var seated := 0
	var runs := []
	for id in players:
		var p: NetPlayer = players[id]
		if not p.in_plane:
			continue
		if p.plane_run > 0.0:
			if runs.size() < PlaneHold.RUNNERS_MAX:
				runs.append(clampf(p.plane_run / NetPlayer.PLANE_RUN, 0.0, 1.0))
		else:
			seated += 1
	_hold.show_riders(seated, runs, local_player.ramp_down)


## How far along its path the plane is (0 at the start, 1 leaving the area).
func plane_share() -> float:
	if plane.is_empty():
		return 0.0
	return float(_tick - int(plane[2])) / maxf(float(int(plane[3]) - int(plane[2])), 1.0)


## Where the plane is now (on a client, by the server's time it has reached).
func plane_position() -> Vector3:
	if plane.is_empty():
		return Vector3.INF
	var now := float(_tick) / Engine.physics_ticks_per_second if serving() else _render_time + INTERP_DELAY
	return (plane[0] as Vector3) + (plane[1] as Vector3) * (now - float(int(plane[2])) / Engine.physics_ticks_per_second)


## The street points people can walk to (a battle's landings, a squad keeping together).
func squad_places() -> PackedVector3Array:
	return (map as CityMap).waypoints if map is CityMap else ((map as TownMap).waypoints if map is TownMap else PackedVector3Array())


## Server, combat operation: when play starts, things lie in every open house of the fighting area
## (one in its room and more in a big one, CityMap._loot_places; upstairs by the windows; on every
## other roof), in a town's houses and fort courtyards, and at some street corners; a gun with a
## full magazine and two more. Last round's are cleared. The same round gives the same places on
## every run.
func _place_loot() -> void:
	var gone := PackedInt32Array(_pickups.keys())
	for pid: int in gone:
		_remove_pickup(pid)
	_rpc_pickups_gone.rpc(gone)
	var laid: Array = []
	var spots: Array[Vector3] = []
	if map is CityMap:
		var roofs := 0
		for hs: Dictionary in (map as CityMap).house_spots:
			if hs.has("loot"):
				spots.append_array(hs["loot"])
			elif hs.get("roof", false):
				roofs += 1
				if roofs % 2 == 0:
					spots.append(hs["to"])
			else:
				spots.append(hs["to"])
		# Street spots spread over the whole fighting area (they were the first 60 waypoints in it,
		# all in one corner; the owner found no loot in the street, Dec 13).
		var w: PackedVector3Array = (map as CityMap).waypoints
		var fa := fight_area().grow(-2.0)
		var inside: Array[Vector3] = []
		for i in w.size():
			if fa.has_point(Vector2(w[i].x, w[i].z)):
				inside.append(w[i])
		var every := maxf(1.0, float(inside.size()) / LOOT_STREET)
		var f := 0.0
		while int(f) < inside.size():
			spots.append(inside[int(f)])
			f += every
	elif map is TownMap:
		var tw: PackedVector3Array = (map as TownMap).waypoints
		for i in range(0, tw.size(), 2):
			spots.append(tw[i])
	var rng := RandomNumberGenerator.new()
	rng.seed = round_seed(7)
	var area := fight_area().grow(-2.0)
	var kinds := primary_choices()
	var placed := 0
	for at in spots:
		if placed >= LOOT_MAX or not area.has_point(Vector2(at.x, at.z)):
			continue
		# Of a hundred places about 10 hold a vest, 10 a helmet, 6 a backpack (each of the three
		# levels, LEVEL_ODDS), 4 a first-aid kit, 2 a syringe, 4 pills, 6 bandages, 9 ammunition,
		# 10 a grenade (frag, smoke or flash), 6 an attachment (each of the four alike), the rest (33)
		# a gun.
		# Some places left bare (LOOT_BARE of them, which ones the match's): the loot is not in the
		# same rooms every drop.
		if match_seed != 0 and rng.randf() < LOOT_BARE:
			continue
		var roll := rng.randf()
		var kind: int = kinds[rng.randi() % kinds.size()]
		for pair: Array in [[0.10, KIND_VEST], [0.20, KIND_HELMET], [0.26, KIND_BACKPACK], [0.30, KIND_MEDKIT], [0.32, KIND_SYRINGE],
				[0.36, KIND_PILLS], [0.42, KIND_BANDAGE], [0.51, KIND_AMMO], [0.55, KIND_FRAG], [0.58, KIND_SMOKE], [0.61, KIND_FLASH],
				[0.67, KIND_ATTACH]]:
			if roll < float(pair[0]):
				kind = pair[1]
				break
		var mag: int = weapon_datas[kind].magazine if kind < weapon_datas.size() else 0
		if kind == KIND_ATTACH:
			var bit: int = ATTACH_BITS[rng.randi() % ATTACH_BITS.size()]
			var apid := _next_pickup
			_next_pickup += 1
			var ayaw := rng.randf() * TAU
			var apos := Vector3(at.x, at.y - 0.05, at.z)
			_add_pickup(apid, kind, 0, bit, apos, ayaw)
			_pickups[apid]["loot"] = true
			laid.append([apid, kind, 0, bit, apos, ayaw])
			placed += 1
			continue
		if kind in LEVELED_KINDS:
			var lr := rng.randf()
			var lv := 1 if lr < float(LEVEL_ODDS[0]) else (2 if lr < float(LEVEL_ODDS[1]) else 3)
			var lpid := _next_pickup
			_next_pickup += 1
			var lyaw := rng.randf() * TAU
			var lpos := Vector3(at.x, at.y - 0.05, at.z)
			_add_pickup(lpid, kind, 0, lv, lpos, lyaw)
			_pickups[lpid]["loot"] = true
			laid.append([lpid, kind, 0, lv, lpos, lyaw])
			placed += 1
			continue
		var pid := _next_pickup
		_next_pickup += 1
		var yaw := rng.randf() * TAU
		var pos := Vector3(at.x, at.y - 0.05, at.z)
		_add_pickup(pid, kind, mag, mag * 2, pos, yaw)
		_pickups[pid]["loot"] = true
		laid.append([pid, kind, mag, mag * 2, pos, yaw])
		placed += 1
	_send_pickups(laid)


# --- Doors -------------------------------------------------------------------

## The map with doors that open and shut (TownMap's, or a city district's open houses': both
## have doors_list, door_near, door_middle and set_door), or null.
func _door_map() -> Variant:
	if map is TownMap or (map is CityMap and not (map as CityMap).doors_list.is_empty()):
		return map
	return null

## Server: `p` pressed USE by a door: it opens or shuts (not shut on someone in the doorway).
func _server_use_door(p: NetPlayer) -> void:
	var town: Variant = _door_map()
	if town == null:
		return
	var i: int = town.door_near(p.global_position, DOOR_REACH)
	if i < 0:
		return
	var open := not bool(town.doors_list[i]["open"])
	if not open:
		var mid: Vector3 = town.door_middle(i)
		for id in players:
			var o: NetPlayer = players[id]
			if o.alive and Vector2(o.global_position.x - mid.x, o.global_position.z - mid.z).length() < DOOR_CLEAR:
				return
	_server_set_door(i, open)


func _server_set_door(i: int, open: bool) -> void:
	_door_map().set_door(i, open, not is_server_only())
	_door_sound(i, open)
	_note_door_push(i)
	_rpc_door.rpc(i, open)


@rpc("authority", "call_remote", "reliable")
func _rpc_door(i: int, open: bool) -> void:
	var town: Variant = _door_map()
	if town:
		town.set_door(i, open, true)
		_door_sound(i, open)
		_note_door_push(i)


## Who is reviving whom (presentation only: the server keeps no reviver): a knocked body whose revive
## is going up has its nearest standing teammate in reach at work on it, kneeling over it, the hands
## on its chest (NetPlayer.reviving_spot). Nothing drawn on a bare server.
var _revive_was := {}
func _note_revivers() -> void:
	for id in players:
		var p: NetPlayer = players[id]
		var was: float = _revive_was.get(id, 0.0)
		_revive_was[id] = p.revive
		if not p.alive or not p.knocked or p.revive <= was:
			continue
		var best: NetPlayer = null
		var best_d := REVIVE_REACH + 0.4
		for jd in players:
			var m: NetPlayer = players[jd]
			if m == p or not m.alive or m.knocked or tdm.team_of(jd) != tdm.team_of(id):
				continue
			var d := m.global_position.distance_to(p.global_position)
			if d < best_d:
				best_d = d
				best = m
		if best:
			best.reviving_spot = p.global_position
			best.reviving_at = Time.get_ticks_msec()


## Who took a thing off the ground at `at` (presentation only): the nearest body standing in reach of
## it bends for it, the hand down to it (NetPlayer.pick_at). (Gone with nobody by it, nobody moves.)
func _note_pick(at: Vector3) -> void:
	var best: NetPlayer = null
	var best_d := PICKUP_REACH + 0.3
	for id in players:
		var o: NetPlayer = players[id]
		var d := Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length()
		if o.alive and absf(o.global_position.y - at.y) < 1.5 and d < best_d:
			best = o
			best_d = d
	if best:
		best.pick_at = Time.get_ticks_msec()
		best.pick_spot = at


## Who pushed door `i`: the nearest body within reach of it (as the server took it), for the hand going
## out to the door (presentation only; nothing drawn on a bare server).
func _note_door_push(i: int) -> void:
	if is_server_only():
		return
	var mid: Vector3 = _door_map().door_middle(i)
	var best: NetPlayer = null
	var best_d := DOOR_REACH + 0.4
	for id in players:
		var o: NetPlayer = players[id]
		var d := Vector2(o.global_position.x - mid.x, o.global_position.z - mid.z).length()
		if o.alive and d < best_d:
			best = o
			best_d = d
	if best:
		best.door_push_at = Time.get_ticks_msec()
		best.door_push_spot = mid + Vector3(0.0, 1.05, 0.0)


## The hinge creak or the thud, at the doorway (only where something is drawn and heard).
func _door_sound(i: int, open: bool) -> void:
	if _fx and not is_server_only():
		_fx.play_3d("door_open" if open else "door_shut", (_door_map().door_middle(i) as Vector3) + Vector3(0, 1.2, 0), -2.0, 0.06)


## The door the local player could open or shut, as {"i", "open"} (empty: none in reach).
func door_in_reach() -> Dictionary:
	var town: Variant = _door_map()
	if town == null or local_player == null or not local_player.alive:
		return {}
	var i: int = town.door_near(local_player.global_position, DOOR_REACH)
	return {} if i < 0 else {"i": i, "open": town.doors_list[i]["open"]}


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Builds the model of thing `pid`; with `drop`, it falls from the hands to the ground, turning over.
func _draw_pickup(pid: int, drop: bool) -> void:
	var pk: Dictionary = _pickups[pid]
	var kind: int = pk["kind"]
	var node := _pickup_visual(kind, NetPlayer.level_of(pk["reserve"]) if kind in LEVELED_KINDS else (int(pk["reserve"]) if kind == KIND_ATTACH else 0))
	var rest: Vector3 = pk["pos"] + Vector3(0, 0.05, 0)
	# (A weapon lies on its side; a vest, a helmet, a kit or a tag the right way up: turned on
	# its side too, a vest stood on its edge and a helmet on its rim.)
	var lay := Basis(Vector3.FORWARD, PI * 0.5) if kind >= 0 and kind < weapon_datas.size() else Basis.IDENTITY
	node.global_transform = Transform3D(Basis(Vector3.UP, pk["yaw"]) * lay, rest + (Vector3(0, 1.0, 0) if drop else Vector3.ZERO))
	if drop:
		var tw := node.create_tween()
		tw.tween_property(node, "global_position", rest, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var seen := minf(PICKUP_SEEN, Quality.loot_far(Settings.graphics))
	for mi: Node in node.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).visibility_range_end = seen
	# The ring of light under it (not the airdrop's crate or a tag), in its level's colour.
	if kind != KIND_CRATE and kind != KIND_TAG0 and kind != KIND_TAG1:
		var ring: MeshInstance3D = LootRing.make(pk["pos"], LootRing.color_for(kind >= 0 and kind < weapon_datas.size(), pickup_level(pk) if kind in LEVELED_KINDS else 0))
		ring.visibility_range_end = minf(ring.visibility_range_end, seen)
		node.add_child(ring)
		ring.global_position = pk["pos"] + Vector3(0, 0.03, 0)
	pk["node"] = node
	_pickups_drawn[pid] = true


## Client: the models of the things near the player come and go with them, a few at a time (a
## model for each of 1,500 things in a city's houses would not fit a phone).
func _draw_near_pickups() -> void:
	if local_player == null:
		return
	var at := local_player.global_position
	for pid: int in _pickups_drawn.keys():
		var pk: Dictionary = _pickups.get(pid, {})
		if pk.is_empty():
			_pickups_drawn.erase(pid)
			continue
		if _flat_distance(pk["pos"], at) > PICKUP_DRAWN + 20.0:
			(pk["node"] as Node).queue_free()
			pk["node"] = null
			_pickups_drawn.erase(pid)
	var built := 0
	for pid: int in _pickups_near(at, PICKUP_DRAWN):
		if not _pickups.has(pid):
			continue
		if _pickups[pid]["node"] == null and _flat_distance(_pickups[pid]["pos"], at) < PICKUP_DRAWN:
			_draw_pickup(pid, false)
			built += 1
			if built >= PICKUP_BUILDS:
				return


## The places of the loot lying within `reach` of `at` (the map's gold dots), at most LOOT_DOTS.
const LOOT_DOTS := 40
func loot_near(at: Vector3, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for pid: int in _pickups_near(at, reach):
		var pk: Dictionary = _pickups.get(pid, {})
		if pk.get("loot", false) and _flat_distance(pk["pos"], at) < reach:
			out.append(pk["pos"])
			if out.size() >= LOOT_DOTS:
				break
	return out


## The long guns with rounds lying within `reach` of `at` (the lesson that points a new player at one).
func guns_near(at: Vector3, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for pid: int in _pickups_near(at, reach):
		var pk: Dictionary = _pickups.get(pid, {})
		var kind := int(pk.get("kind", 1 << 20))
		if kind != 1 and kind < weapon_datas.size() and _flat_distance(pk["pos"], at) < reach:
			out.append(pk["pos"])
	return out


static func _pickup_cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / PICKUP_CELL), floori(at.z / PICKUP_CELL))


## The ids of the things lying in the cells within `reach` of `at` (some may be a little farther).
func _pickups_near(at: Vector3, reach: float) -> Array:
	var out: Array = []
	var low := _pickup_cell(at - Vector3(reach, 0.0, reach))
	var high := _pickup_cell(at + Vector3(reach, 0.0, reach))
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var there: Variant = _pickup_cells.get(Vector2i(x, z))
			if there != null:
				out.append_array(there)
	return out


func _add_pickup(pid: int, kind: int, ammo: int, reserve: int, at: Vector3, yaw: float) -> void:
	# A joiner can hear of the same thing twice (the join list, then a broadcast while it loads):
	# the second one takes the first's place, so the id is listed once.
	if _pickups.has(pid):
		_forget_pickup(pid)
	_pickups[pid] = {"kind": kind, "ammo": ammo, "reserve": reserve, "pos": at, "yaw": yaw, "born": Time.get_ticks_msec(), "node": null}
	# (Only near the player: the rest are drawn as they come near, see _draw_near_pickups.)
	if not is_server_only() and local_player and _flat_distance(at, local_player.global_position) < PICKUP_DRAWN:
		_draw_pickup(pid, true)
	var cell := _pickup_cell(at)
	if not _pickup_cells.has(cell):
		_pickup_cells[cell] = []
	(_pickup_cells[cell] as Array).append(pid)


func _remove_pickup(pid: int) -> void:
	var pk: Dictionary = _pickups.get(pid, {})
	if not pk.is_empty() and not is_server_only():
		_note_pick(pk["pos"])
	_forget_pickup(pid)


## Drops a thing from the lists and the world, with no pick-up mark.
func _forget_pickup(pid: int) -> void:
	var pk: Dictionary = _pickups.get(pid, {})
	_pickups.erase(pid)
	_pickups_drawn.erase(pid)
	if not pk.is_empty():
		var cell := _pickup_cell(pk["pos"])
		if _pickup_cells.has(cell):
			(_pickup_cells[cell] as Array).erase(pid)
			if (_pickup_cells[cell] as Array).is_empty():
				_pickup_cells.erase(cell)
	if pk.get("node"):
		(pk["node"] as Node).queue_free()


## The weapon model as it lies on the ground: the rifle (the marksman rifle with its scope) or
## the shotgun, on its side.
func _pickup_visual(kind: int, level := 0) -> Node3D:
	var root := Node3D.new()
	# In the tree before it is built: the rifle's parts are measured in world space.
	add_child(root)
	if GearModel.build_pickup(root, kind, level):
		return root
	if kind in ITEM_KINDS:
		_kit_visual(root, kind, level)
		return root
	var data := weapon_datas[kind]
	if data.id == "shotgun" or data.model == "Shotgun":
		ShotgunModel.build(root)
	elif ClassicGun.FOR_WEAPON.has(data.id) or data.model in ClassicGun.NAMES:
		ClassicGun.on_ground(root, String(ClassicGun.FOR_WEAPON.get(data.id, data.model)), data.scope)
	else:
		var built := Viewmodel.build_rifle(root, 0.84)
		if weapon_datas[kind].scope:
			(built["scope_mesh"] as Node3D).visible = false
			var sc: AABB = built["scope"]
			Viewmodel.build_scope(root, Vector3(sc.get_center().x, sc.position.y + sc.size.y * 0.55, sc.get_center().z + 0.02))
	return root


## Server: many things at once to `peer` (0: everyone), in messages of PICKUP_BATCH (one each, a
## round's 1,500 went out as 1,500 reliable messages to everyone).
func _send_pickups(list: Array, peer := 0) -> void:
	for k in range(0, list.size(), PICKUP_BATCH):
		var part := list.slice(k, k + PICKUP_BATCH)
		if peer != 0:
			_rpc_pickups_add.rpc_id(peer, part)
		else:
			_rpc_pickups_add.rpc(part)


@rpc("authority", "call_remote", "reliable")
func _rpc_pickups_add(list: Array) -> void:
	for a: Array in list:
		_rpc_pickup_add(a[0], a[1], a[2], a[3], a[4], a[5])


@rpc("authority", "call_remote", "reliable")
func _rpc_pickups_gone(ids: PackedInt32Array) -> void:
	for pid: int in ids:
		_remove_pickup(pid)


@rpc("authority", "call_remote", "reliable")
func _rpc_pickup_add(pid: int, kind: int, ammo: int, reserve: int, at: Vector3, yaw: float) -> void:
	# (Weapons, and the kinds that are not: vests and kits were left off clients before.)
	if (kind >= 0 and kind < weapon_datas.size()) or kind in ITEM_KINDS:
		_add_pickup(pid, kind, ammo, reserve, at, yaw)


## Everyone: player `id` landed hard and lost `hurt` health: a heavy thud where it landed; our
## own landing jolts the view too.
@rpc("authority", "call_local", "reliable")
func _rpc_hard_landing(id: int, hurt: float) -> void:
	var p: NetPlayer = players.get(id)
	if p == null or _fx == null:
		return
	_fx.play_3d("impact_flesh_%d" % (randi() % 2 + 1), p.global_position, clampf(-8.0 + hurt * 0.15, -8.0, 2.0), 0.05, 0.7)
	_fx.play_3d(RangeFx.step_sound(_ground_hard(p.global_position + Vector3.UP * 0.2), _indoors(p.global_position)), p.global_position, 0.0, 0.05, 0.8)
	if p == local_player:
		local_player.kick(deg_to_rad(clampf(hurt * 0.25, 2.0, 12.0)))


@rpc("authority", "call_remote", "reliable")
func _rpc_pickup_remove(pid: int) -> void:
	_remove_pickup(pid)


## The name (string key) of what a pickup of `kind` is: a weapon, a vest or a first-aid kit.
func pickup_name_key(kind: int, bit := 0) -> String:
	if kind == KIND_ATTACH:
		return "item." + String(Attachments.IDS.get(bit, "attachment"))
	if kind == KIND_VEST:
		return "item.vest"
	if kind == KIND_MEDKIT:
		return "item.medkit"
	if kind == KIND_HELMET:
		return "item.helmet"
	if kind == KIND_TAG0 or kind == KIND_TAG1:
		return "item.tag"
	if kind == KIND_CRATE:
		return "item.crate"
	if kind == KIND_AMMO:
		return "item.ammo"
	if kind == KIND_BANDAGE:
		return "item.bandages"
	if kind == KIND_FRAG:
		return "item.frag"
	if kind == KIND_SMOKE:
		return "item.smoke"
	if kind == KIND_FLASH:
		return "item.flash"
	if kind == KIND_BACKPACK:
		return "item.backpack"
	if kind == KIND_SYRINGE:
		return "item.syringe"
	if kind == KIND_PILLS:
		return "item.pills"
	if kind == KIND_COMPASS:
		return "item.compass"
	return weapon_datas[kind].name_key


## The carried long gun attachment `bit` would go on: the one in the hands, else the other, when
## that slot is free on it (a muzzle on a gun with neither muzzle); null when none has it free.
static func attach_target(lo: Loadout, bit: int) -> WeaponSim:
	var order: Array[int] = []
	var held := lo.held_index()
	if held != 1 or lo.weapons.size() == 1:
		order.append(held)
	for i: int in [lo.primary, lo.primary2]:
		if i >= 0 and i != 1 and not i in order:
			order.append(i)
	var slot_bits := Attachments.slot_bits(bit)
	for i in order:
		if i < lo.weapons.size() and lo.weapons[i].mods & slot_bits == 0:
			return lo.weapons[i]
	return null


## The level of a pickup (a row of pickups_in_reach or a _pickups entry): 1..3 for a vest, a
## helmet or a backpack (one without a level is the standard one, 2: NetPlayer.level_of), 0 for
## anything else.
func pickup_level(it: Dictionary) -> int:
	if not int(it.get("kind", -1)) in LEVELED_KINDS:
		return 0
	return NetPlayer.level_of(int(it.get("reserve", 0)))


## A phone's Back button: the pause menu (or back out of it), not leaving the game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _hud:
		_hud.back_pressed()
	# Gone: what the town remembers kept.
	if what == NOTIFICATION_PREDELETE and _districts_kept:
		_districts_save()
	# Gone: the shaders dry again (the menus' scenes are dry).
	if what == NOTIFICATION_PREDELETE and not is_server_only():
		TimeOfDay.apply_weather("noon")


## Killed (Call of Duty's death screen): the view turns to face whoever did it, while down.
## A story's briefing: a camera of its own circling slowly over the place the mission is about,
## high and looking down at it, as a campaign opens on its scene; the player's own once it starts.
const BRIEF_CAM_RADIUS := 38.0
const BRIEF_CAM_HEIGHT := 22.0
const BRIEF_CAM_TURN := 0.06
var _brief_camera: Camera3D
var _brief_angle := 0.0
func _brief_cam(dt: float) -> void:
	var on: bool = story_view != null and story_view.state == StoryMission.State.BRIEFING and story_places.has("landmark") and local_player != null
	if not on:
		if _brief_camera:
			_brief_camera.queue_free()
			_brief_camera = null
			if local_player and local_player.camera:
				local_player.camera.current = true
		return
	if _brief_camera == null:
		_brief_camera = Camera3D.new()
		_brief_camera.fov = 55.0
		_brief_camera.far = CityMap.SKY_SEEN if map is CityMap and (map as CityMap).has_skyline() else 2000.0
		add_child(_brief_camera)
		var start: Vector3 = story_places.get("start", Vector3.ZERO)
		var lm0: Vector3 = story_places["landmark"]
		# From the start's side, so the first look is the way the player will come.
		_brief_angle = atan2(start.x - lm0.x, start.z - lm0.z)
	_brief_angle += BRIEF_CAM_TURN * dt
	var lm: Vector3 = story_places["landmark"]
	_brief_camera.global_position = lm + Vector3(sin(_brief_angle), 0.0, cos(_brief_angle)) * BRIEF_CAM_RADIUS + Vector3(0, BRIEF_CAM_HEIGHT, 0)
	_brief_camera.look_at(lm + Vector3(0, 3.0, 0))
	_brief_camera.current = true


func _death_cam(dt: float) -> void:
	if local_player == null or local_player.alive or killed_by == 0 or not players.has(killed_by):
		return
	if spectate and spectate.watching != 0:
		return
	var k: NetPlayer = players[killed_by]
	var to := k.global_position + Vector3(0, k.eye_height(), 0) - local_player.eye_position()
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := atan2(to.y, Vector2(to.x, to.z).length())
	_look_yaw = lerp_angle(_look_yaw, want_yaw, 1.0 - exp(-4.0 * dt))
	_look_pitch = lerpf(_look_pitch, clampf(want_pitch, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT), 1.0 - exp(-4.0 * dt))


## Everything on the ground within reach of the local player, nearest first, as {"pid", "kind",
## "ammo", "reserve"} (as PUBG's "nearby" list).
func pickups_in_reach() -> Array:
	var out: Array = []
	if local_player == null or not local_player.alive:
		return out
	for pid: int in _pickups_near(local_player.global_position, PICKUP_REACH):
		var at: Vector3 = _pickups[pid]["pos"]
		var d := Vector2(at.x - local_player.global_position.x, at.z - local_player.global_position.z).length()
		if d < PICKUP_REACH and absf(at.y - local_player.global_position.y) < 1.5 and int(_pickups[pid]["kind"]) != KIND_CRATE:
			out.append({"pid": pid, "kind": _pickups[pid]["kind"], "ammo": _pickups[pid].get("ammo", 0), "reserve": _pickups[pid].get("reserve", 0), "d": d})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	return out


## What the use button (F) would do for the local player now, as PUBG's buttons that come up only
## at the thing: "pickup" (something on the ground in reach), "car" (a free seat in reach), "exit"
## (in a vehicle), "door" (a town door in reach), "revive" (a knocked teammate close by), or ""
## (nothing: the touch button is not shown). The same order the server takes them in.
func use_context() -> String:
	var p := local_player
	if p == null or not p.alive:
		return ""
	if p.in_vehicle != 0:
		return "exit"
	if p.haven_left > 0.0:
		return "haven_out" if Havens.STAY - p.haven_left > Havens.LEAST else ""
	if haven_play.in_reach() >= 0:
		return "haven"
	if p.in_plane or p.freefall or p.chute or p.knocked:
		return ""
	if not pickups_in_reach().is_empty():
		return "pickup"
	for vid: int in vehicles:
		var car: Vehicle = vehicles[vid]
		if car.free_seat() >= 0 and car.global_position.distance_to(p.global_position) < Vehicle.REACH + car.half_length() * 0.5:
			return "car"
	# (A knocked teammate before a door: a city's houses have doors now, and one by a doorway
	# showed the door's button where the revive's was wanted.)
	if tdm and _knocked_mate_near(p, REVIVE_REACH) != Vector3.INF:
		return "revive"
	if not power_in_reach().is_empty():
		return "power"
	if _door_map() and int(_door_map().door_near(p.global_position, DOOR_REACH)) >= 0:
		return "door"
	return ""


## Take pickup `pid` (a row of the nearby list tapped): the server checks it is still in reach.
func request_pickup(pid: int) -> void:
	if multiplayer.is_server():
		if local_player:
			_server_pick_up(local_player, pid)
	else:
		_rpc_pick.rpc_id(1, pid)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pick(pid: Variant) -> void:
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()) or typeof(pid) != TYPE_INT:
		return
	var p: NetPlayer = players.get(multiplayer.get_remote_sender_id())
	if p and p.alive and not p.knocked:
		_server_pick_up(p, pid)


# --- Vehicles ------------------------------------------------------------------

## Server: once the map is up, a car near each team's start (on a street point clear of the
## spawns, along the street) or, on the range, one on open ground.
## Client, or a host that plays: the far players as FarCrowd's figures, their own models hidden; the
## near ones as they are.
func _far_figures() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or is_server_only():
		return
	if _crowd == null:
		_crowd = FarCrowd.new()
		add_child(_crowd)
	# (Not while the server is gone: the client waits to go back to the menu, and asking for its id
	# then logs an error each frame, QA Dec 20.)
	if not multiplayer.has_multiplayer_peer() or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var eye := cam.global_position
	var me := multiplayer.get_unique_id()
	var far: Array = []
	# (Nearer on the lower tiers: Quality.crowd_from.)
	var near := minf(DETAIL_FAR, Quality.crowd_from(Settings.graphics))
	var near_sq := near * near
	for id in players:
		var p: NetPlayer = players[id]
		if id == me or p == local_player:
			continue
		var away := p.global_position.distance_squared_to(eye) > near_sq
		var shown := not away and not GameState.cli.has("others-hidden")
		if p.visible != shown:
			p.visible = shown
		if away and p.alive and not p.in_plane:
			far.append([p.global_position, p.yaw, p.stance(), tdm.team_of(id) if tdm else 0])
	_crowd.show_bodies(far)


## Every team start point of both teams on this map.
func _all_starts() -> Array:
	var out: Array = []
	for t in 2:
		var starts: Array = TEAM_SPAWNS.get(map_name, TEAM_SPAWNS["range"])[t]
		if map is CityMap and not (map as CityMap).team_spawns[t].is_empty():
			starts = (map as CityMap).team_spawns[t]
		out.append_array(starts)
	return out


func _place_vehicles() -> void:
	_vehicles_placed = true
	var spots: Array = []
	var pts: PackedVector3Array = map.get("waypoints") if map and map.get("waypoints") != null else PackedVector3Array()
	if pts.is_empty():
		spots.append([Vector3(-30.0, 0.0, 40.0), 0.0])
	else:
		for t in 2:
			var home := _team_spawn(t)
			for w in pts:
				var clear := w.distance_to(home) > 8.0 and w.distance_to(home) < 45.0
				# Off every start point of both teams (a car on one would hold a player in it).
				for sp: Vector3 in _all_starts():
					clear = clear and Vector2(w.x - sp.x, w.z - sp.z).length() > 5.0
				for s: Array in spots:
					clear = clear and w.distance_to(s[0]) > 8.0
				if not clear:
					continue
				if not _room_to_pass(w):
					continue
				# Along the street: towards the nearest other street point.
				var along := Vector3.ZERO
				for w2 in pts:
					if w2 != w and (along == Vector3.ZERO or w2.distance_to(w) < along.length()) and w2.distance_to(w) > 1.0:
						along = w2 - w
				spots.append([w, atan2(-along.x, -along.z) if along != Vector3.ZERO else 0.0])
				break
	# Four technicals, somewhere else every match (the owner, Nov 2): three with the heavy machine
	# gun, one (any of them) with rockets.
	var techs := _technical_spots(pts, spots)
	var rocket_one := randi() % maxi(techs.size(), 1)
	for k in techs.size():
		(techs[k] as Array).append(Vehicle.Kind.TECHNICAL_ROCKETS if k == rocket_one else Vehicle.Kind.TECHNICAL_MG)
		spots.append(techs[k])
	for s: Array in spots:
		var vid := _next_vehicle
		_next_vehicle += 1
		var kind: int = s[2] if s.size() > 2 else Vehicle.Kind.CAR
		var car := _add_vehicle(vid, _vehicle_paint(vid, kind), kind)
		var at: Vector3 = s[0]
		car.yaw = s[1]
		car.global_transform = Transform3D(Basis(Vector3.UP, car.yaw), Vector3(at.x, car.ground_at(at, at.y), at.z))


## Bots and the technicals' guns.
const BOT_GUN_REACH := 90.0
const BOT_GUN_IDLE := 20.0
const BOT_GUN_REST := 30.0
const BOT_GUN_WORTH := 60.0
## Every other bot cares for the guns (not all of them running to the same pickup).
const BOT_GUN_SHARE := 2
func _bot_technical(id: int, brain: BotBrain, patrol: PackedVector3Array) -> PackedVector3Array:
	var b := brain.body
	if not b.alive or b.knocked or b.in_plane or b.chute or b.freefall:
		return patrol
	if b.at_mounted_gun():
		# (By whether it is fighting: sent after someone out of sight it still had the last one it
		# fought for a target; and by the match's ticks, since a bot far from every player thinks
		# seldom and counted slowly: it sat behind the gun for minutes, the mode probe, Baghdad.)
		if brain.state == BotBrain.State.COMBAT or not b.has_meta("gun_since"):
			b.set_meta("gun_since", _tick)
		if _tick - int(b.get_meta("gun_since")) > int((BOT_GUN_IDLE if brain.objective == Vector3.INF else BOT_GUN_IDLE * 0.3) * Engine.physics_ticks_per_second):
			b.remove_meta("gun_since")
			b.set_meta("gun_rest", Time.get_ticks_msec())
			_server_leave_vehicle(b)
		return patrol
	if b.in_vehicle != 0 or brain.target or posmod(id, BOT_GUN_SHARE) != 0:
		return patrol
	# (Sent to a flag, a zone, a tag or the case: that first. Sent to both at once it turned round
	# at every thought and stood between them all match: the mode probe, 2026-12-25.)
	if brain.objective != Vector3.INF:
		return patrol
	# (Off a gun for want of anyone to fight: not straight back onto it.)
	if Time.get_ticks_msec() - int(b.get_meta("gun_rest", -100000)) < int(BOT_GUN_REST * 1000.0):
		return patrol
	var best: Vehicle = null
	for vid: int in vehicles:
		var car: Vehicle = vehicles[vid]
		if not car.is_technical() or car.seats[Vehicle.GUNNER_SEAT] != 0:
			continue
		var d := car.global_position.distance_to(b.global_position)
		if d < BOT_GUN_REACH and (best == null or d < best.global_position.distance_to(b.global_position)):
			best = car
	if best == null:
		return patrol
	# (In a team match a gun is worth it with someone to fire at: half of a side stood at two of them
	# with the fight 100 m off.)
	if match_mode in HUNT_MODES and _nearest_enemy(id, best.global_position).distance_to(best.global_position) > BOT_GUN_WORTH:
		return patrol
	if best.global_position.distance_to(b.global_position) < Vehicle.REACH + best.half_length() * 0.5:
		_server_enter_seat(b, best, Vehicle.GUNNER_SEAT)
		return patrol
	var to := best.global_transform * Vector3(best.half_width() + 1.0, 0.0, 1.5)
	if brain._goal.distance_to(to) > 1.0:
		brain._route = []
		brain._goal = to
		brain._wait = 0.0
	# Near and in clear view: straight there (the streets' graph went round about, and stood a
	# bot 12 m off still).
	var near := b.global_position.distance_to(to) < 30.0 and _clear_way(b.global_position + Vector3.UP * 1.0, to + Vector3.UP * 1.0)
	if near and (brain._route.size() != 1 or (brain._route[0] as Vector3).distance_to(to) > 0.5):
		brain._route = [to]
		brain._wait = 0.0
	# (At a run: walking as on patrol, 75 m took most of a minute.)
	brain.hurry = true
	return PackedVector3Array([to])


## Whether nothing solid stands between `a` and `b` (the vehicles aside).
func _clear_way(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var skip: Array[RID] = []
	for vid: int in vehicles:
		skip.append((vehicles[vid] as Vehicle).get_rid())
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Server: `p` into seat `s` of `car` (free), as _server_enter_vehicle does for the first free one.
func _server_enter_seat(p: NetPlayer, car: Vehicle, s: int) -> void:
	if car.seats[s] != 0:
		return
	car.seats[s] = p.peer_id
	p.in_vehicle = car.id
	p.seat = s
	p.vehicle_node = car
	p.global_position = car.seat_position(s)


## The technicals' paints: desert sand, white, olive, rust.
const TECHNICAL_PAINTS := [Color(0.76, 0.66, 0.48), Color(0.88, 0.88, 0.85), Color(0.36, 0.38, 0.26), Color(0.5, 0.28, 0.18)]
func _vehicle_paint(vid: int, kind: int) -> Color:
	if kind != Vehicle.Kind.CAR:
		return TECHNICAL_PAINTS[(vid - 1) % TECHNICAL_PAINTS.size()]
	return VEHICLE_PAINTS[(vid - 1) % VEHICLE_PAINTS.size()]


## Server: TECHNICALS spots ([position, yaw]) picked at random among the street points (a new draw
## every match), each TECHNICAL_APART from the others and from `taken`, and TECHNICAL_FROM_START
## from both teams' starts; on the range (no street points), round its open ground.
const TECHNICALS := 4
const TECHNICAL_APART := 35.0
const TECHNICAL_FROM_START := 25.0
func _technical_spots(pts: PackedVector3Array, taken: Array) -> Array:
	var out: Array = []
	if pts.is_empty():
		# (Apart from the car too: one stood right in front of it on the range and held it still.)
		for k in 40:
			if out.size() >= TECHNICALS:
				break
			var ang := randf() * TAU
			var at := Vector3(cos(ang), 0.0, sin(ang)) * randf_range(30.0, 60.0)
			var clear := true
			for s: Array in taken + out:
				clear = clear and at.distance_to(s[0]) > TECHNICAL_APART * 0.5
			# (Off the start points too: one stood on the range's (14, 30).)
			for sp: Vector3 in _all_starts():
				clear = clear and Vector2(at.x - sp.x, at.z - sp.z).length() > 6.0
			if clear:
				out.append([at, randf() * TAU])
		return out
	var order := Array(pts)
	order.shuffle()
	for w: Vector3 in order:
		if out.size() >= TECHNICALS:
			break
		var clear := true
		# (From every start point of both teams, not only the one each was given: one stood on a
		# start point of Baghdad's and held a player in it.)
		for sp: Vector3 in _all_starts():
			clear = clear and w.distance_to(sp) > TECHNICAL_FROM_START
		for s: Array in taken + out:
			clear = clear and w.distance_to(s[0]) > TECHNICAL_APART
		if not clear or not _room_to_pass(w):
			continue
		var along := Vector3.ZERO
		for w2 in pts:
			if w2 != w and (along == Vector3.ZERO or w2.distance_to(w) < along.length()) and w2.distance_to(w) > 1.0:
				along = w2 - w
		out.append([w, atan2(-along.x, -along.z) if along != Vector3.ZERO else 0.0])
	return out


## Whether a car standing at `at` leaves room to walk by: the walls either side of it, whichever way
## they run, ROOM_ACROSS m apart or more. (One parked where two alleys meet in Baghdad shut one side
## off from the landmark all match, 0 to 149: the mode probe, 2026-12-25.)
const ROOM_ACROSS := 7.0
func _room_to_pass(at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var from := at + Vector3(0.0, 0.8, 0.0)
	for k in 6:
		var dir := Vector3(cos(PI * k / 6.0), 0.0, sin(PI * k / 6.0))
		var across := 0.0
		for s: float in [1.0, -1.0]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * ROOM_ACROSS * s, 1))
			across += from.distance_to(hit["position"]) if not hit.is_empty() else ROOM_ACROSS
		if across < ROOM_ACROSS:
			return false
	return true


func _add_vehicle(vid: int, paint: Color, kind := Vehicle.Kind.CAR) -> Vehicle:
	var car := Vehicle.new()
	car.id = vid
	car.kind = kind
	add_child(car)
	if not is_server_only():
		car.dress(paint)
	vehicles[vid] = car
	return car


## Server: each tick every car is driven by its driver's last input (or coasts to a stop), and
## its driver sits in it.
func _tick_vehicles(dt: float) -> void:
	# (Not in a story: its cars stood on the street points its player is led along, and one held
	# the player at the start of the first mission.)
	if not _vehicles_placed and (map != null or map_name == "range") and players.size() > 0 and match_mode != "story":
		_place_vehicles()
	for vid: int in vehicles:
		var car: Vehicle = vehicles[vid]
		var driving := car.driver != 0 and players.has(car.driver)
		car.step(float(car.get_meta("throttle", 0.0)) if driving else 0.0, float(car.get_meta("steer", 0.0)) if driving else 0.0, dt)
		for s in car.seats.size():
			var who: int = car.seats[s]
			if who != 0 and players.has(who):
				var p: NetPlayer = players[who]
				# Killed or knocked down in it (a gunner in the open bed is shot often): the seat is
				# free and the body stays where it fell (it was pulled back into the seat every
				# tick, after the respawn too).
				if not p.alive or p.knocked or p.in_vehicle != car.id:
					car.seats[s] = 0
					if p.in_vehicle == car.id:
						p.in_vehicle = 0
						p.vehicle_node = null
					continue
				p.global_position = car.seat_position(s)
				p.velocity = Vector3.ZERO
			elif who != 0:
				car.seats[s] = 0
		_run_over(car)


## Server: a car going faster than Vehicle.HIT_SPEED hits whoever is in its way (by the driver's
## team rules; a driverless one rolling hits anyone): damage by its speed, thrown off its side.
func _run_over(car: Vehicle) -> void:
	if absf(car.speed) < Vehicle.HIT_SPEED:
		return
	var driver: NetPlayer = players.get(car.driver)
	var now := Time.get_ticks_msec()
	for id in players:
		var v: NetPlayer = players[id]
		if v == driver or not v.alive or v.in_vehicle != 0 or not car.in_way(v.global_position):
			continue
		if tdm and driver and not tdm.can_damage(car.driver, id):
			continue
		if now - int(v.get_meta("run_over_at", -100000)) < int(Vehicle.HIT_EVERY * 1000.0):
			continue
		v.set_meta("run_over_at", now)
		var local := car.global_transform.affine_inverse() * v.global_position
		var aside := car.global_basis * Vector3(signf(local.x) if absf(local.x) > 0.01 else 1.0, 0.0, 0.0)
		v.global_position += aside * (car.half_width() + 0.6 - absf(local.x))
		v.velocity = aside * 4.0 + Vector3.UP * 2.5
		_damage(car.driver if driver else ZONE_KILLER, driver, v, absf(car.speed) * Vehicle.HIT_DAMAGE, false, "vehicle")


## Server: `p` pressed USE by a free car: in, as its driver. Returns whether they got in.
func _server_enter_vehicle(p: NetPlayer) -> bool:
	if p.knocked or p.in_plane or p.chute or p.freefall:
		return false
	for vid: int in vehicles:
		var car: Vehicle = vehicles[vid]
		var s := car.free_seat()
		if s >= 0 and car.global_position.distance_to(p.global_position) < Vehicle.REACH + car.half_length() * 0.5:
			car.seats[s] = p.peer_id
			if s == 0:
				car.set_meta("throttle", 0.0)
				car.set_meta("steer", 0.0)
			p.in_vehicle = vid
			p.seat = s
			p.vehicle_node = car
			p.global_position = car.seat_position(s)
			return true
	return false


## Server: `p` gets out on the car's left (or right, or behind, whichever is clear).
func _server_leave_vehicle(p: NetPlayer) -> void:
	var car: Vehicle = vehicles.get(p.in_vehicle)
	p.in_vehicle = 0
	p.vehicle_node = null
	if car == null:
		return
	var s := car.seat_of(p.peer_id)
	if s >= 0:
		car.seats[s] = 0
	if s == 0:
		car.set_meta("throttle", 0.0)
	var space := get_world_3d().direct_space_state
	# Out on the seat's own side first (left seats left, right seats right), else the other, else
	# behind.
	var own: Vector3 = car.seat_spots()[maxi(s, 0)]
	var near_side := Vector3((signf(own.x) if absf(own.x) > 0.01 else -1.0) * (car.half_width() + 1.1), Vehicle.EXIT.y, own.z)
	var out := car.global_transform * near_side
	for side: Vector3 in [near_side, Vector3(-near_side.x, near_side.y, near_side.z), Vector3(0.0, 0.05, car.half_length() + 1.2)]:
		var cand := car.global_transform * side
		var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 1.0, cand + Vector3.UP * 1.0, 1)
		q.exclude = [car.get_rid()]
		if space.intersect_ray(q).is_empty():
			out = cand
			break
	out.y = car.ground_at(out, out.y) + 0.05
	p.global_position = out
	p.velocity = Vector3.ZERO


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_vehicles(cars: Array) -> void:
	for a: Array in cars:
		var vid: int = a[0]
		var car: Vehicle = vehicles.get(vid)
		if car == null:
			car = _add_vehicle(vid, _vehicle_paint(vid, a[5] if a.size() > 5 else 0), a[5] if a.size() > 5 else 0)
		car.set_state(a)
	# Who is in which car, in which seat.
	for pid in players:
		var p: NetPlayer = players[pid]
		var in_car := 0
		var in_seat := 0
		for vid: int in vehicles:
			var s := (vehicles[vid] as Vehicle).seat_of(pid)
			if s >= 0:
				in_car = vid
				in_seat = s
		p.in_vehicle = in_car
		p.seat = in_seat
		p.vehicle_node = vehicles.get(in_car)


## A car with a free seat within reach of the local player (null: none).
func vehicle_in_reach() -> Vehicle:
	if local_player == null or not local_player.alive or local_player.in_vehicle != 0:
		return null
	for vid: int in vehicles:
		var car: Vehicle = vehicles[vid]
		if car.free_seat() >= 0 and car.global_position.distance_to(local_player.global_position) < Vehicle.REACH + car.half_length() * 0.5:
			return car
	return null


## The weapon on the ground within reach of the local player, as {"pid", "kind"} (empty: none).
func pickup_in_reach() -> Dictionary:
	if local_player == null or not local_player.alive:
		return {}
	for pid: int in _pickups_near(local_player.global_position, PICKUP_REACH):
		var at: Vector3 = _pickups[pid]["pos"]
		if Vector2(at.x - local_player.global_position.x, at.z - local_player.global_position.z).length() < PICKUP_REACH \
				and absf(at.y - local_player.global_position.y) < 1.5 and int(_pickups[pid]["kind"]) != KIND_CRATE:
			return {"pid": pid, "kind": _pickups[pid]["kind"]}
	return {}


# --- Grenades ---------------------------------------------------------------

## Server: a grenade leaves `p`'s hand with `cooked` seconds of its fuse gone.
## Which grenade a step's throw was (Loadout.step's "throw_smoke", "throw_flash").
static func throw_kind(res: Dictionary) -> int:
	return GRENADE_FLASH if res.get("throw_flash", false) else (GRENADE_SMOKE if res.get("throw_smoke", false) else GRENADE_FRAG)


func _server_throw(p: NetPlayer, f: NetInput, cooked: float, kind := GRENADE_FRAG) -> void:
	var start := _throw_start(p, f)
	var gid := _next_grenade
	_next_grenade += 1
	var fuse := GrenadeSim.FUSE - cooked
	_add_grenade(gid, p.peer_id, start[0], start[1], fuse, kind)
	_rpc_grenade.rpc(gid, p.peer_id, start[0], start[1], fuse, kind)


## The throw's way drawn while a grenade is in hand (PUBG's line and landing ring): from where the
## throw would leave the hand at the look now, stepped as the grenade itself is (bounces, rolling),
## until it rests or its fuse would run out, by the same ticks as the grenade (by 1/30 s it came
## to rest up to 1.8 m from where the thrown one did). Ours only, never others'.
var _arc: MeshInstance3D
const ARC_WIDTH := 0.05
const ARC_CLEAR := 2.5


func _show_throw_arc() -> void:
	var p := local_player
	var holding: bool = p != null and p.alive and not p.in_plane and not p.freefall and not p.chute \
			and (p.loadout.cook > 0.0 or (touch != null and touch.visible and touch.grenade_ready))
	if not holding:
		if _arc:
			_arc.visible = false
		return
	if _arc == null:
		_arc = MeshInstance3D.new()
		_arc.mesh = ImmediateMesh.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_arc.material_override = m
		_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_arc)
	_arc.visible = true
	var f := NetInput.new()
	f.yaw = wrapf(_look_yaw, -PI, PI)
	f.pitch = _look_pitch
	var start := _throw_start(p, f)
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var sim := GrenadeSim.new(start[0], start[1], GrenadeSim.FUSE - p.loadout.cook, gravity)
	var pts := PackedVector3Array([sim.position])
	var steps := 0
	while not sim.resting and steps < 400:
		if sim.step(_tick_dt(), _grenade_ray):
			break
		steps += 1
		# Every other tick is enough for the line.
		if steps % 2 == 0:
			pts.append(sim.position)
	pts.append(sim.position)
	var im := _arc.mesh as ImmediateMesh
	im.clear_surfaces()
	# Dashes along the way, a ribbon ARC_WIDTH wide turned to the camera (lines are one pixel:
	# lost on a phone), fading out along it.
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam else pts[0]
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, pts.size() - 1, 2):
		var a := pts[i]
		var b := pts[i + 1]
		# Not the first stretch out of the hand: right by the lens it filled the view.
		if a.distance_to(eye) < ARC_CLEAR:
			continue
		var side := (b - a).cross(eye - a).normalized() * ARC_WIDTH * 0.5
		im.surface_set_color(Color(1.0, 0.85, 0.35, 0.9 * (1.0 - 0.5 * float(i) / pts.size())))
		for v: Vector3 in [a - side, b - side, b + side, a - side, b + side, a + side]:
			im.surface_add_vertex(v)
	# Where it comes to rest (or would go off): a ring on the ground.
	var end := pts[pts.size() - 1]
	im.surface_set_color(Color(1.0, 0.4, 0.2, 0.95))
	for k in 24:
		var a0 := TAU * k / 24.0
		var a1 := TAU * (k + 1) / 24.0
		var i0 := end + Vector3(cos(a0), 0.0, sin(a0)) * 0.5 + Vector3.UP * 0.05
		var i1 := end + Vector3(cos(a1), 0.0, sin(a1)) * 0.5 + Vector3.UP * 0.05
		var o0 := end + Vector3(cos(a0), 0.0, sin(a0)) * 0.65 + Vector3.UP * 0.05
		var o1 := end + Vector3(cos(a1), 0.0, sin(a1)) * 0.65 + Vector3.UP * 0.05
		for v: Vector3 in [i0, o0, o1, i0, o1, i1]:
			im.surface_add_vertex(v)
	im.surface_end()
	throw_arc_end = end


## Where the throw drawn now would end (for tools and tests).
var throw_arc_end := Vector3.INF


## Where and how fast a grenade leaves `p`'s hand for input `f`: [from, velocity]. From the
## throwing hand, a little ahead and to the right; from the eye if a wall is there.
func _throw_start(p: NetPlayer, f: NetInput) -> Array:
	var eye := p.eye_position()
	var from := eye + Hitscan.direction(f.yaw, f.pitch) * 0.35 + Basis(Vector3.UP, f.yaw) * Vector3(0.15, -0.1, 0.0)
	if not _grenade_ray(eye, from + (from - eye).normalized() * GrenadeSim.RADIUS).is_empty():
		from = eye
	return [from, GrenadeSim.throw_velocity(f.yaw, f.pitch, p.velocity)]


## Client: our own throw flies at once, from the same start the server will use; the server's
## grenade takes its place when it arrives (see _rpc_grenade). Keyed below every server id.
func _predict_throw(f: NetInput, cooked: float, kind := GRENADE_FRAG) -> void:
	var start := _throw_start(local_player, f)
	_predicted_grenade -= 1
	_add_grenade(_predicted_grenade, local_player.peer_id, start[0], start[1], GrenadeSim.FUSE - cooked, kind)
	_grenades[_predicted_grenade]["predicted"] = 0


func _add_grenade(gid: int, owner: int, from: Vector3, vel: Vector3, fuse: float, kind := GRENADE_FRAG) -> void:
	var node: Node3D = null
	if not is_server_only():
		node = GrenadeModel.build_kind(self, ["frag", "smoke", "flash"][clampi(kind, 0, 2)])
		node.global_position = from
	# The thrower shouts it (a frag only: the smoke and the flash are no warning to run).
	if not is_server_only() and kind == GRENADE_FRAG:
		shout(owner, VoiceLines.GRENADE, from)
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var sim := GrenadeSim.new(from, vel, fuse, gravity)
	sim.waits_to_land = kind == GRENADE_SMOKE
	_grenades[gid] = {"sim": sim, "owner": owner, "node": node, "smoke": kind == GRENADE_SMOKE, "flash": kind == GRENADE_FLASH}


@rpc("authority", "call_remote", "reliable")
func _rpc_grenade(gid: int, owner: int, from: Vector3, vel: Vector3, fuse: float, kind: int) -> void:
	_add_grenade(gid, owner, from, vel, fuse, kind)
	# Our own throw, already flying here: the server's copy carries on from where ours is (stepped
	# as far as ours has flown) in our grenade's body, and ours is dropped.
	if local_player and owner == local_player.peer_id:
		# The oldest of ours still waiting (keys count down: the largest one).
		var oldest := 0
		for k: int in _grenades:
			if _grenades[k].has("predicted") and (oldest == 0 or k > oldest):
				oldest = k
		if oldest < 0:
			var mine: Dictionary = _grenades[oldest]
			var sim: GrenadeSim = _grenades[gid]["sim"]
			for i in int(mine["predicted"]):
				sim.step(_tick_dt(), _grenade_ray)
			(_grenades[gid]["node"] as Node).queue_free()
			_grenades[gid]["node"] = mine["node"]
			_grenades.erase(oldest)
			predicted_gap = maxf(predicted_gap, sim.position.distance_to((mine["sim"] as GrenadeSim).position))


func _grenade_ray(from: Vector3, to: Vector3) -> Dictionary:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if r.is_empty():
		return {}
	# (What it struck, for the knock's sound: the last hit of the tick is the bounce.)
	var col := r["collider"] as Node
	_grenade_struck = int(col.get_meta("surface", RangeFx.Surface.CONCRETE)) if col else RangeFx.Surface.CONCRETE
	return {"position": r["position"], "normal": r["normal"]}


## The surface a grenade's ray last struck (RangeFx.Surface), for the bounce's sound.
var _grenade_struck: int = RangeFx.Surface.CONCRETE


## Moves every grenade one tick; on the server a spent fuse is an explosion.
func _step_grenades(dt: float) -> void:
	var server := multiplayer.is_server()
	for gid: int in _grenades.keys():
		var g: Dictionary = _grenades[gid]
		var sim: GrenadeSim = g["sim"]
		var before := sim.velocity
		var boom := sim.step(dt, _grenade_ray)
		if g.has("predicted"):
			g["predicted"] = int(g["predicted"]) + 1
			# The server never threw it (it said no, or the word was lost): take it away.
			if int(g["predicted"]) > PREDICTED_GRENADE_TICKS:
				_explode_fx(gid, Vector3.INF)
				continue
		var node: Node3D = g["node"]
		if node:
			node.global_position = sim.position
			if not sim.resting:
				node.rotate_object_local(Vector3.RIGHT, -dt * 14.0)
		# A knock on each hard bounce.
		if _fx and before.length() > 2.5 and sim.velocity.dot(before) < before.length_squared() * 0.6:
			var struck := _grenade_struck
			# (Ground tagged sand may be a road or rock by the city's grid: the can knocks there.)
			if struck == RangeFx.Surface.SAND and roads != null and String(roads.surface_at(sim.position.x, sim.position.z)) in ["road", "rock"]:
				struck = RangeFx.Surface.CONCRETE
			_fx.grenade_bounce(sim.position, struck, before.length())
		if boom:
			if server and g.get("smoke", false):
				_server_smoke(gid)
			elif server and g.get("flash", false):
				_server_flash(gid)
			elif server:
				_server_explode(gid)
			elif sim.fuse < -2.0:
				# The server's word never came (lost connection): just take it away.
				_explode_fx(gid, Vector3.INF)


## Server: a stun grenade goes off: a white flash and a bang on every machine, and everyone who
## sees it (a clear line from it to the eyes, no smoke between) blinded as flash_strength says;
## friend or foe, as Call of Duty's. Returns {peer id: strength} for those blinded (tests).
func _server_flash(gid: int) -> Dictionary:
	var at: Vector3 = (_grenades[gid]["sim"] as GrenadeSim).position
	_rpc_flash_fx.rpc(gid, at)
	_flash_fx(gid, at)
	var out := {}
	for id in players:
		var v: NetPlayer = players[id]
		if not v.alive:
			continue
		var eye := v.eye_position()
		if not _grenade_ray(at + Vector3.UP * 0.15, eye).is_empty() or smoke_between(at + Vector3.UP * 0.15, eye):
			continue
		var forward := Basis(Vector3.UP, v.yaw) * Basis(Vector3.RIGHT, v.pitch) * Vector3.FORWARD
		var k := flash_strength_at(eye, forward, at + Vector3.UP * 0.15)
		if k <= 0.0:
			continue
		out[id] = k
		if _bots.has(id):
			_bots[id].blind(FLASH_MAX * k)
		elif id == multiplayer.get_unique_id():
			_flashed(k)
		else:
			_rpc_flashed.rpc_id(id, k)
	return out


## How blinding a stun grenade going off at `at` is for eyes at `eye` looking along `forward`:
## 0 beyond FLASH_RANGE, up to 1 close and looking at it; looking away still takes a quarter.
static func flash_strength_at(eye: Vector3, forward: Vector3, at: Vector3) -> float:
	var to := at - eye
	var d := to.length()
	if d >= FLASH_RANGE:
		return 0.0
	var facing := forward.normalized().dot(to / maxf(d, 0.001))
	return pow(1.0 - d / FLASH_RANGE, 0.7) * lerpf(0.25, 1.0, clampf((facing + 0.2) / 1.2, 0.0, 1.0))


@rpc("authority", "call_remote", "reliable")
func _rpc_flash_fx(gid: int, at: Vector3) -> void:
	_flash_fx(gid, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_flashed(strength: float) -> void:
	_flashed(clampf(strength, 0.0, 1.0))


## The local player is blinded: white over everything, a ringing in the ears (RangeHud draws it).
func _flashed(strength: float) -> void:
	flash_strength = strength
	flash_at = Time.get_ticks_msec()
	flash_for = FLASH_MAX * strength
	if _fx:
		_fx.play_2d("flash_ring", lerpf(-14.0, -2.0, strength))


## Removes stun grenade `gid` and shows its going off at `at`.
func _flash_fx(gid: int, at: Vector3) -> void:
	var g: Dictionary = _grenades.get(gid, {})
	_grenades.erase(gid)
	if g.get("node"):
		(g["node"] as Node).queue_free()
	if _fx:
		_fx.flashbang(at)


## Server: a smoke grenade goes off: a cloud there for SMOKE_TIME, on every machine.
func _server_smoke(gid: int) -> void:
	var at: Vector3 = (_grenades[gid]["sim"] as GrenadeSim).position
	_rpc_smoke.rpc(gid, at)
	_smoke_fx(gid, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_smoke(gid: int, at: Vector3) -> void:
	_smoke_fx(gid, at)


## Removes smoke grenade `gid` and lets its cloud out at `at` (kept in `smokes` for SMOKE_TIME;
## drawn as soft grey puffs that swell and later thin out).
func _smoke_fx(gid: int, at: Vector3) -> void:
	var g: Dictionary = _grenades.get(gid, {})
	_grenades.erase(gid)
	if g.get("node"):
		(g["node"] as Node).queue_free()
	smokes.append([at, Time.get_ticks_msec() + SMOKE_TIME, Time.get_ticks_msec()])
	if is_server_only():
		return
	SmokeCloud.spawn(self, at, SMOKE_RADIUS, SMOKE_SPREAD, SMOKE_TIME / 1000.0, _fx.darkness if _fx else 0.0)
	if _fx:
		_fx.play_3d("grenade_bounce_1", at, -6.0, 0.05)


## The local player's throwable is a smoke grenade (the touch button, or T).
func smoke_chosen() -> bool:
	return throwable() == GRENADE_SMOKE


## The local player's throwable: GRENADE_FRAG, _SMOKE or _FLASH (the touch button, or T, goes round).
func throwable() -> int:
	if touch and touch.visible:
		return GRENADE_FLASH if touch.flash else (GRENADE_SMOKE if touch.smoke else GRENADE_FRAG)
	return _throw_choice


## Whether a smoke cloud stands between `a` and `b` (the line passes within its radius, grown as
## it spreads); the clouds that have cleared are let go here.
func smoke_between(a: Vector3, b: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	var i := 0
	while i < smokes.size():
		if now > int(smokes[i][1]):
			smokes.remove_at(i)
			continue
		var c: Vector3 = smokes[i][0] + Vector3.UP * 1.2
		var r := SMOKE_RADIUS * clampf(float(now - int(smokes[i][2])) / (SMOKE_SPREAD * 1000.0), 0.15, 1.0)
		if c.distance_to(Geometry3D.get_closest_point_to_segment(c, a, b)) < r:
			return true
		i += 1
	return false


# --- Rockets (the rocket technical) ----------------------------------------------

## A rocket flies ROCKET_SPEED m/s from its launcher along the aim, falling a little (ROCKET_DROP of
## gravity), and bursts as a grenade does (_blast) where it meets a wall, the ground or a body
## (ROCKET_NEAR), or after ROCKET_LIFE seconds.
const ROCKET_SPEED := 75.0
const ROCKET_DROP := 0.25
const ROCKET_NEAR := 1.2
const ROCKET_LIFE := 6.0
## Server: [position, velocity, owner, age] by id; clients: [node, velocity] by id.
var _rockets := {}
var _next_rocket := 1


func _launch_rocket(shooter: NetPlayer, aim: Vector2) -> void:
	var car := shooter.vehicle_node as Vehicle
	var dir := Hitscan.direction(aim.x, aim.y)
	var from := shooter.eye_position() + dir * 1.2
	if car:
		from = car.global_transform * Vehicle.GUN_PIVOT + Vector3.UP * 0.3 + dir * 1.3
	var rid := _next_rocket
	_next_rocket += 1
	_rockets[rid] = [from, dir * ROCKET_SPEED, shooter.peer_id, 0.0]
	_heard_shot(shooter)
	_rpc_rocket.rpc(rid, from, dir * ROCKET_SPEED)
	if mode == "host":
		_show_rocket(rid, from, dir * ROCKET_SPEED)


func _tick_rockets(dt: float) -> void:
	var done: Array = []
	var space := get_world_3d().direct_space_state
	for rid: int in _rockets:
		var r: Array = _rockets[rid]
		var at: Vector3 = r[0]
		var vel: Vector3 = r[1]
		vel += Vector3.DOWN * 9.8 * ROCKET_DROP * dt
		var to := at + vel * dt
		var hit_at := Vector3.INF
		var q := PhysicsRayQueryParameters3D.create(at, to, 1)
		var shooter: NetPlayer = players.get(r[2])
		if shooter and shooter.vehicle_node:
			q.exclude = [(shooter.vehicle_node as Vehicle).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_at = hit["position"]
		for id in players:
			var v: NetPlayer = players[id]
			if v.alive and id != r[2] and v.in_vehicle == 0:
				var c := v.global_position + Vector3.UP * 1.0
				if c.distance_to(Geometry3D.get_closest_point_to_segment(c, at, to)) < ROCKET_NEAR:
					hit_at = Geometry3D.get_closest_point_to_segment(c, at, to)
		r[3] = float(r[3]) + dt
		if hit_at == Vector3.INF and float(r[3]) < ROCKET_LIFE:
			r[0] = to
			r[1] = vel
			continue
		var burst: Vector3 = hit_at if hit_at != Vector3.INF else to
		_blast(burst, r[2])
		_rpc_rocket_burst.rpc(rid, burst)
		if mode == "host":
			_rocket_burst_fx(rid, burst)
		done.append(rid)
	for rid in done:
		_rockets.erase(rid)


@rpc("authority", "call_remote", "reliable")
func _rpc_rocket(rid: int, from: Vector3, vel: Vector3) -> void:
	_show_rocket(rid, from, vel)


@rpc("authority", "call_remote", "reliable")
func _rpc_rocket_burst(rid: int, at: Vector3) -> void:
	_rocket_burst_fx(rid, at)


## Clients: the rocket seen: a dark body with a glowing tail, flown along the same path (the server
## says where it bursts).
func _show_rocket(rid: int, from: Vector3, vel: Vector3) -> void:
	if is_server_only():
		return
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.045
	c.bottom_radius = 0.045
	c.height = 0.8
	body.mesh = c
	body.rotation.x = PI * 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.22, 0.18)
	body.material_override = m
	node.add_child(body)
	var tail := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.24
	tail.mesh = s
	tail.position = Vector3(0, 0, 0.45)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.7, 0.3)
	tail.material_override = glow
	node.add_child(tail)
	add_child(node)
	node.global_position = from
	node.look_at(from + vel, Vector3.UP)
	_rockets_seen[rid] = [node, vel]


var _rockets_seen := {}


func _rocket_burst_fx(rid: int, at: Vector3) -> void:
	var seen: Array = _rockets_seen.get(rid, [])
	_rockets_seen.erase(rid)
	if not seen.is_empty():
		(seen[0] as Node).queue_free()
	_explode_fx(-rid, at)


## Clients: the rockets seen fly on (gravity as the server's).
func _fly_rockets(dt: float) -> void:
	for rid: int in _rockets_seen:
		var r: Array = _rockets_seen[rid]
		var node: Node3D = r[0]
		var vel: Vector3 = r[1]
		vel += Vector3.DOWN * 9.8 * ROCKET_DROP * dt
		r[1] = vel
		node.global_position += vel * dt
		node.look_at(node.global_position + vel, Vector3.UP)


## Server: blast damage with falloff to everyone with a clear line to the grenade.
func _server_explode(gid: int) -> void:
	var g: Dictionary = _grenades[gid]
	var at: Vector3 = (g["sim"] as GrenadeSim).position
	_blast(at, g["owner"])
	_rpc_explode.rpc(gid, at)
	_explode_fx(gid, at)


## Server: a blast at `at` set off by `owner` (a grenade or a mortar shell): damage with falloff to
## everyone with a clear line to it, under the same rules as bullets; heard by bots and townsfolk.
func _blast(at: Vector3, owner: int) -> void:
	flock_play.bang(at, Flocks.BLAST)
	if radios():
		_break_radios(radios().around(at, Radios.BLAST))
	if city_lights():
		var near := city_lights().around(at, CityLights.BLAST)
		if not near.is_empty():
			_put_out(near)
	var thrower: NetPlayer = players.get(owner)
	var hit_any := false
	var killed_any := false
	for id in players:
		var v: NetPlayer = players[id]
		if not v.alive:
			continue
		# The same rules as bullets, and your own grenade hurts you; a red zone's shells (owner
		# ZONE_KILLER) hurt everyone.
		if tdm and owner != ZONE_KILLER and not tdm.can_damage(owner, id):
			continue
		if tdm == null and owner < 0 and id < 0 and owner != id:
			continue
		var centre := v.global_position + Vector3.UP * (v.eye_height() * 0.6)
		var dmg := GrenadeSim.damage_at(at.distance_to(centre))
		if dmg <= 0.0 or not _grenade_ray(at + Vector3.UP * 0.15, centre).is_empty():
			continue
		var killed := _damage(owner, thrower, v, dmg, false, "" if owner == ZONE_KILLER else ("mortar" if _streak_blast else "grenade"))
		if id != owner:
			hit_any = true
			killed_any = killed_any or killed
	for t: Array in _targets:
		var centre: Vector3 = t[0] + Vector3.UP * 1.0
		var dmg := GrenadeSim.damage_at(at.distance_to(centre))
		if t[2] and dmg > 0.0 and _grenade_ray(at + Vector3.UP * 0.15, centre).is_empty():
			t[1] = maxf(t[1] - dmg, 0.0)
			hit_any = true
			if t[1] <= 0.0:
				t[2] = false
				t[3] = RESPAWN_TIME
				if drill:
					drill.target_down(owner)
					t[3] = drill.target_back(RESPAWN_TIME)
				killed_any = true
	if hit_any and owner != ZONE_KILLER:
		_notify_hit(owner, false, killed_any)
	for id in _bots:
		_bots[id].hear_shot(at, thrower)
	if townsfolk:
		townsfolk.hear_shot(at)


## Server: `caller` reached MORTAR_STREAK: shells are aimed at the enemies standing in the open
## (never at a mosque), and everyone is told where and when they land.
func _call_mortar(caller: int) -> void:
	var team := tdm.team_of(caller)
	var aims := PackedVector3Array()
	var ids: Array = players.keys().filter(func(i: int) -> bool:
		var p: NetPlayer = players[i]
		return p.alive and tdm.team_of(i) >= 0 and tdm.team_of(i) != team)
	ids.shuffle()
	for id: int in ids:
		if aims.size() >= MORTAR_SHELLS:
			break
		var at := (players[id] as NetPlayer).global_position
		at += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).limit_length(1.0) * MORTAR_SPREAD
		if map is CityMap and (map as CityMap).in_no_combat(at):
			continue
		aims.append(at)
	if aims.is_empty():
		return
	for i in aims.size():
		_shells.append([aims[i], MORTAR_WARN + i * MORTAR_GAP, caller])
	_rpc_mortar.rpc(team, aims)
	_show_mortar(team, aims)


@rpc("authority", "call_remote", "reliable")
func _rpc_mortar(team: int, aims: PackedVector3Array) -> void:
	_show_mortar(team, aims)


## Every side: the shells are on their way (for the minimap and the warning).
func _show_mortar(team: int, aims: PackedVector3Array) -> void:
	var delays := PackedFloat32Array()
	for i in aims.size():
		delays.append(MORTAR_WARN + i * MORTAR_GAP)
	_show_shells(aims, delays, team)
	mortar_called.emit(team)


## Every side: shells landing at `aims` after `delays` seconds (whistles, falling shells, marks).
func _show_shells(aims: PackedVector3Array, delays: PackedFloat32Array, team: int) -> void:
	var now := Time.get_ticks_msec()
	for i in aims.size():
		strikes.append([aims[i], now + int(delays[i] * 1000.0), team, false, null])


## Server, combat operation (PUBG's red zone): every RED_EVERY seconds of play, a circle of
## RED_RADIUS m inside the safe one is marked and RED_SHELLS shells fall at random in it over
## RED_SPAN seconds, from RED_WARN seconds after the mark. Anyone in the open is hit (a roof keeps
## the people under it safe, as for the mortar).
func _tick_red_zone(dt: float) -> void:
	_red_left -= dt
	if _red_left > 0.0:
		return
	_red_left = RED_EVERY
	start_red_zone()


func start_red_zone() -> void:
	_red_falls = 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var c := zone.centre + Vector2.from_angle(rng.randf() * TAU) * zone.radius * 0.6 * sqrt(rng.randf())
	var aims := PackedVector3Array()
	var delays := PackedFloat32Array()
	# (Some of the shells on the buildings in it: those that can fall, RED_ON_BUILDINGS of them.)
	var roofs: Array = []
	if map is CityMap:
		for k in (map as CityMap).falls.size():
			if not (map as CityMap).falls[k][7] and ((map as CityMap).falls[k][4] as Vector2).distance_to(c) < RED_RADIUS:
				roofs.append((map as CityMap).falls[k][4])
	for i in RED_SHELLS:
		var p := c + Vector2.from_angle(rng.randf() * TAU) * RED_RADIUS * sqrt(rng.randf())
		if not roofs.is_empty() and rng.randf() < RED_ON_BUILDINGS:
			p = roofs[rng.randi() % roofs.size()] + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		if map is CityMap and (map as CityMap).in_no_combat(Vector3(p.x, 0, p.y)):
			continue
		aims.append(Vector3(p.x, 0.0, p.y))
		delays.append(RED_WARN + rng.randf() * RED_SPAN)
	for i in aims.size():
		_shells.append([aims[i], delays[i], ZONE_KILLER])
	_rpc_red_zone.rpc(c, RED_WARN + RED_SPAN + 1.0, aims, delays)
	_show_red_zone(c, RED_WARN + RED_SPAN + 1.0, aims, delays)


@rpc("authority", "call_remote", "reliable")
func _rpc_red_zone(c: Vector2, secs: float, aims: PackedVector3Array, delays: PackedFloat32Array) -> void:
	_show_red_zone(c, secs, aims, delays)


## Every side: the red zone is up (for the minimap and the warning) and its shells on their way.
func _show_red_zone(c: Vector2, secs: float, aims: PackedVector3Array, delays: PackedFloat32Array) -> void:
	red_zone = [c, RED_RADIUS, Time.get_ticks_msec() + int(secs * 1000.0)]
	_show_shells(aims, delays, -1)
	red_zone_started.emit()


## Every side: the shells' last moments: the whistle WHISTLE_MS before each lands, the shell seen
## falling for its last SHELL_SEEN_MS; landed ones are forgotten a second later.
func _shells_falling() -> void:
	var now := Time.get_ticks_msec()
	for s: Array in strikes:
		var left := int(s[1]) - now
		if _fx and not s[3] and left <= WHISTLE_MS:
			s[3] = true
			_fx.play_3d("mortar_whistle", (s[0] as Vector3) + Vector3.UP * 12.0, 4.0, 0.04)
		if _fx and left <= SHELL_SEEN_MS and left > 0:
			if s[4] == null:
				var mi := MeshInstance3D.new()
				var cm := CapsuleMesh.new()
				cm.radius = 0.07
				cm.height = 0.5
				mi.mesh = cm
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(0.16, 0.17, 0.14)
				mi.material_override = mat
				add_child(mi)
				s[4] = mi
			(s[4] as Node3D).global_position = (s[0] as Vector3) + Vector3.UP * (SHELL_DROP * float(left) / SHELL_SEEN_MS)
		elif s[4] != null and left <= 0:
			(s[4] as Node).queue_free()
			s[4] = null
	for s: Array in strikes:
		if int(s[1]) <= now - 1000 and s[4] != null:
			(s[4] as Node).queue_free()
	strikes = strikes.filter(func(s: Array) -> bool: return int(s[1]) > now - 1000)


## Server: shells whose time is up come down; one that meets a roof bursts there (a roof keeps
## the people under it safe).
func _tick_shells(dt: float) -> void:
	for s: Array in _shells.duplicate():
		s[1] -= dt
		if s[1] > 0.0:
			continue
		_shells.erase(s)
		var at: Vector3 = s[0]
		var hit := _grenade_ray(at + Vector3.UP * 40.0, at + Vector3.DOWN * 2.0)
		if not hit.is_empty():
			at = (hit["position"] as Vector3) + Vector3.UP * 0.1
			if s[2] == ZONE_KILLER:
				_shell_on_building(at)
		_streak_blast = true
		_blast(at, s[2])
		_streak_blast = false
		_rpc_explode.rpc(-1, at)
		_explode_fx(-1, at)


@rpc("authority", "call_remote", "reliable")
func _rpc_explode(gid: int, at: Vector3) -> void:
	_explode_fx(gid, at)


## Removes grenade `gid` and, unless `at` is INF, shows its explosion there: flash, smoke, sound,
## and the view shaken when it was close.
func _explode_fx(gid: int, at: Vector3) -> void:
	var g: Dictionary = _grenades.get(gid, {})
	_grenades.erase(gid)
	if g.get("node"):
		(g["node"] as Node).queue_free()
	if at == Vector3.INF or _fx == null:
		return
	_fx.explosion(at)
	if local_player and local_player.alive:
		var d := local_player.global_position.distance_to(at)
		_blast_rings(d)
		if d < 25.0:
			Haptics.play("blast", lerpf(1.0, 0.25, d / 25.0))
		if d < 30.0 and Settings.screen_shake:
			local_player.kick(deg_to_rad(lerpf(7.0, 0.4, d / 30.0)))
		if d < GrenadeSim.OUTER + 1.0:
			_note_hurt(at)


## The local player was hurt from `from`: the newest mark, the one from the same place (within
## 3 m) renewed, the oldest dropped past four.
func _note_hurt(from: Vector3) -> void:
	if local_player:
		shout(local_player.peer_id, VoiceLines.HIT, local_player.global_position)
	hurt_from = from
	hurt_at = Time.get_ticks_msec()
	hurt_marks = hurt_marks.filter(func(m: Array) -> bool: return (m[0] as Vector3).distance_to(from) > 3.0 and hurt_at - int(m[1]) < 3000)
	hurt_marks.append([from, hurt_at])
	if hurt_marks.size() > 4:
		hurt_marks.pop_front()


## {"dist", "normal", "surface"} for the first static surface along the ray (or max range).
func _world_ray(origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return {"dist": max_range, "normal": -dir, "surface": RangeFx.Surface.NONE}
	var col: Object = r["collider"]
	return {"dist": origin.distance_to(r["position"]), "normal": r["normal"],
		"surface": col.get_meta("surface", RangeFx.Surface.CONCRETE) if col else RangeFx.Surface.NONE}


func _notify_hit(peer: int, head: bool, killed: bool) -> void:
	if peer < 0:
		return
	if peer == multiplayer.get_unique_id():
		hit_confirmed.emit(head, killed)
	else:
		_rpc_hit.rpc_id(peer, head, killed)


## Team match state for snapshots: TdmMatch.to_array() + [[id, team, kills, deaths], ...], and
## in a combat operation the circle (ShrinkingZone.to_array(), empty before it starts); empty in
## free-for-all.
func _match_state() -> Array:
	if tdm == null:
		return []
	var pl := [] if plane.is_empty() else [plane[0], plane[1], plane[2], plane[3]]
	# (The table goes in _rpc_board; its place kept, empty.)
	return tdm.to_array() + [[], zone.to_array() if zone else [], dom.to_array() if dom else [], hardpoint.to_array() if hardpoint else [], pl]


## The match mode's own rules on `tdm`, the same on the server and on clients (a client builds its
## match from snapshots, which carry the score but not the rules): Domination and Kill Confirmed
## score from their objectives, not kills, and have their own limits.
func _apply_mode_rules() -> void:
	# Measuring on a device ([debug] team_size): bigger teams, story missions aside.
	var size := int(GameState.cli.get("team-size", Settings.debug_team_size))
	if size <= 0 and is_server_only():
		size = SERVER_TEAM_OP if match_mode == "op" else SERVER_TEAM
	if match_mode == "op":
		_apply_squads(size)
	elif size > 0 and match_mode != "story":
		tdm.rules = tdm.rules.duplicate()
		tdm.rules.team_size = size
	match match_mode:
		"tdm":
			tdm.double_last = true
			tdm.overtime = TDM_OVERTIME
		# Long enough for the whole circle (ShrinkingZone.PHASES, about 14 minutes) after the drop:
		# the 8 minutes of a team match ended a round with the circle still wide.
		"op":
			tdm.rules = tdm.rules.duplicate()
			tdm.rules.time_limit = OP_TIME
			if _waits_for_players():
				tdm.rules.warmup = float(GameState.cli.get("op-lobby", LAN_LOBBY if lan else OP_LOBBY))
				tdm.clock = tdm.rules.warmup
				tdm.fill_bots = false
		"dom":
			tdm.kills_score = false
			tdm.score_limit = DOM_LIMIT
			tdm.stretch_from = STRETCH
			tdm.overtime = TDM_OVERTIME
		"kc":
			tdm.kills_score = false
			tdm.score_limit = KC_LIMIT
			tdm.double_last = true
			tdm.overtime = TDM_OVERTIME
		"hp", "cp":
			tdm.kills_score = false
			tdm.score_limit = HP_LIMIT if war_chapter == 0 else WarRules.limit(war_chapter)
			tdm.stretch_from = STRETCH
			tdm.overtime = TDM_OVERTIME
		"case":
			tdm.kills_score = false
			tdm.score_limit = CaseRun.LIMIT
			# (A side behind is back sooner; the match point is called.)
			tdm.stretch_from = CASE_STRETCH
			tdm.overtime = CASE_OVERTIME
		"story":
			# No teams filled with bots, no clock: the mission sends whom it needs and ends itself.
			tdm.rules = tdm.rules.duplicate()
			tdm.rules.team_size = 0
			# (A mission's sight and sound are the mission's: no dust over a story's briefing.)
			tdm.rules.haboob = false
			tdm.rules.warmup = 0.5
			tdm.rules.time_limit = 36000.0
			tdm.clock = tdm.rules.warmup
			tdm.kills_score = false
			tdm.score_limit = 1 << 30


## A combat operation is many squads against each other (the owner, Dec 12: "اللعب بقا داخل الجيم
## شوف هتلاقي فيه نقص كتير"; until then two teams of four on a phone): one alone, a pair or four, as
## chosen in the lobby (GameState.net_launch "squad", or --wow-squad), each its own team, as many as
## make OP_DEVICE_BODIES on a phone or two sides' worth (2 x size) on a server. `size` is the old
## team size (both sides together: 2 x size bodies) when the server or [debug] sets one.
func _apply_squads(size: int) -> void:
	var squad := int(GameState.cli.get("squad", GameState.net_launch.get("squad", OP_SQUAD)))
	squad = squad if squad in [1, 2, 4] else OP_SQUAD
	var bodies := int(GameState.cli.get("op-bodies", size * 2 if size > 0 else OP_DEVICE_BODIES))
	bodies = clampi(bodies, squad * 2, 100)
	tdm.rules = tdm.rules.duplicate()
	tdm.rules.team_size = squad
	tdm.set_team_count(ceili(float(bodies) / squad))


## Server, combat operation: a new circle when play starts (over the fighting area, seeded by the
## round), closed tick by tick while playing; everyone alive outside it loses health.
func _tick_zone(dt: float, started: int) -> void:
	if match_mode != "op":
		return
	if started == TdmMatch.Phase.WARMUP:
		_fall_hits.clear()
		# (A new round: every building stands again.)
		if map is CityMap and not ((map as CityMap).fallen.is_empty() and (map as CityMap)._falling.is_empty()):
			_rpc_raise_all.rpc()
			_raise_all()
		zone = null
		_airdrop_left = -1.0
		_red_left = RED_FIRST
		_airdrop_done = false
		_airdrop_clock = 0.0
		airdrop_at = Vector3.INF
	if started == TdmMatch.Phase.PLAYING or (zone == null and tdm.phase == TdmMatch.Phase.PLAYING):
		zone = ShrinkingZone.new(fight_area(), round_seed(13))
		for bid in _bots:
			(_bots[bid] as BotBrain)._route = []
		_runs = {}
		var in_round := {}
		for t: int in tdm.teams.values():
			in_round[t] = true
		_squads_in_round = in_round.size()
		_op_lobby = tdm.teams.size()
	if zone == null or tdm.phase != TdmMatch.Phase.PLAYING:
		plane = []
		return
	_tick_plane()
	var t_kn := Time.get_ticks_usec()
	_tick_knocked(dt)
	cost["circle: knocked"] = int(cost.get("circle: knocked", 0)) + Time.get_ticks_usec() - t_kn
	_tick_runs(dt)
	# The last squad with anyone alive wins the round (nobody left: a draw); each squad that falls
	# before gets its place (the squads still in, plus one), as a battle royale counts it.
	var alive := alive_per_team()
	var left := 0
	var last := TdmMatch.DRAW
	for t in alive.size():
		if alive[t] > 0:
			left += 1
			last = t
	for t in alive.size():
		if alive[t] == 0 and tdm.place_of(t) == 0 and tdm.teams.values().has(t):
			tdm.team_out(t, left)
			_send_runs(t)
	if left <= 1:
		tdm.end_round(last if left == 1 else TdmMatch.DRAW)
		if left == 1:
			_send_runs(last)
		return
	# (Out of time with squads still in: the one with the most standing; kills never decide it.)
	if tdm.clock <= dt * 1.5:
		var most := TdmMatch.DRAW
		for t in alive.size():
			if alive[t] > 0 and (most < 0 or alive[t] > alive[most]):
				most = t
		for t in alive.size():
			if alive[t] > 0 and t != most:
				tdm.team_out(t, 1)
				_send_runs(t)
		tdm.end_round(most)
		if most >= 0:
			_send_runs(most)
		return
	# (The first wait runs from the last landing: nobody aboard, falling or under a canopy.)
	zone.hold = players.values().any(func(q: NetPlayer) -> bool:
		return q.alive and (q.in_plane or q.freefall or q.chute))
	# (Fewer standing than a full match has by now: the waits are cut, ShrinkingZone.pace.)
	var up := 0
	for n in alive:
		up += n
	zone.pace(up, _op_lobby)
	zone.tick(dt)
	# (The supply crate and the red zone count from the last landing too.)
	_tick_airdrop(dt)
	var t_red := Time.get_ticks_usec()
	if not zone.hold:
		_tick_red_zone(dt)
	cost["circle: red zone"] = int(cost.get("circle: red zone", 0)) + Time.get_ticks_usec() - t_red
	var hurt := zone.damage_per_second() * dt
	for id in players:
		var p: NetPlayer = players[id]
		# (Not aboard, in the fall or under a parachute: the circle counts from the ground, as PUBG's.)
		if p.alive and not (p.in_plane or p.freefall or p.chute) and not zone.contains(Vector2(p.global_position.x, p.global_position.z)):
			_damage(ZONE_KILLER, null, p, hurt, false)


## Server, combat operation: once a round, AIRDROP_AFTER seconds into play, a supply crate comes
## down under a parachute at an open street point inside the circle being closed to; where it
## lands it leaves a marksman rifle, a vest and a first-aid kit.
func _tick_airdrop(dt: float) -> void:
	if _airdrop_done:
		return
	if _airdrop_left < 0.0:
		# (Its clock runs from the last landing; a crate already coming down keeps falling.)
		_airdrop_clock += 0.0 if zone.hold else dt
		if _airdrop_clock < AIRDROP_AFTER:
			return
		var rng := RandomNumberGenerator.new()
		rng.seed = round_seed(5)
		var c := zone.next_centre if zone.state == ShrinkingZone.State.WAITING else zone.centre
		var r := (zone.next_radius if zone.state == ShrinkingZone.State.WAITING else zone.radius) * 0.6
		var want := c + Vector2.from_angle(rng.randf() * TAU) * r * sqrt(rng.randf())
		var best := Vector3(want.x, 0.0, want.y)
		var pts: PackedVector3Array = (map as CityMap).waypoints if map is CityMap else ((map as TownMap).waypoints if map is TownMap else PackedVector3Array())
		for q in pts:
			if Vector2(q.x, q.z).distance_to(want) < Vector2(best.x, best.z).distance_to(want) or best.y == 0.0:
				best = q
		airdrop_at = Vector3(best.x, 0.0, best.z)
		_airdrop_left = AIRDROP_FALL
		_rpc_airdrop.rpc(airdrop_at, AIRDROP_FALL)
		_show_airdrop(airdrop_at, AIRDROP_FALL)
		return
	_airdrop_left -= dt
	if _airdrop_left > 0.0:
		return
	_airdrop_done = true
	var marksman := 0
	for i in weapon_datas.size():
		if weapon_datas[i].scope:
			marksman = i
	var gear := [[marksman, Vector3(0.9, 0, 0)], [KIND_VEST, Vector3(-0.8, 0, 0.4)], [KIND_MEDKIT, Vector3(0, 0, -0.9)], [KIND_HELMET, Vector3(-0.3, 0, 0.9)]]
	for g: Array in gear:
		var kind: int = g[0]
		var mag: int = weapon_datas[kind].magazine if kind < weapon_datas.size() else 0
		var pid := _next_pickup
		_next_pickup += 1
		var pos: Vector3 = airdrop_at + (g[1] as Vector3)
		_add_pickup(pid, kind, mag, mag * 3, pos, 0.0)
		_pickups[pid]["loot"] = true
		_rpc_pickup_add.rpc(pid, kind, mag, mag * 3, pos, 0.0)


@rpc("authority", "call_remote", "reliable")
func _rpc_airdrop(at: Vector3, fall: float) -> void:
	airdrop_at = at
	_show_airdrop(at, fall)


## Everyone who can see: the crate coming down under its canopy, red smoke where it will land,
## and a word on the HUD.
func _show_airdrop(at: Vector3, fall: float) -> void:
	if is_server_only():
		return
	var drop := Node3D.new()
	add_child(drop)
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 0.9, 1.2)
	crate.mesh = bm
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.36, 0.22)
	crate.material_override = wood
	crate.position = Vector3(0, 0.45, 0)
	drop.add_child(crate)
	var canopy := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.6
	sm.height = 2.2
	sm.is_hemisphere = true
	canopy.mesh = sm
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.85, 0.3, 0.15)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopy.material_override = cloth
	canopy.position = Vector3(0, 4.5, 0)
	drop.add_child(canopy)
	drop.global_position = at + Vector3(0, 110.0, 0)
	var tw := drop.create_tween()
	tw.tween_property(drop, "global_position", at, fall)
	tw.tween_callback(func() -> void: canopy.visible = false)
	var smoke := RangeFx.signal_smoke(AIRDROP_SMOKE, GameState.wind_vector(), _fx.darkness if _fx else 0.0)
	add_child(smoke)
	smoke.global_position = at + Vector3(0, 0.3, 0)
	if _hud and _hud.has_method("message"):
		_hud.message(tr("range.airdrop"))


## The nearest knocked-down teammate of `v` within `reach` metres (INF: none).
func _knocked_mate_near(v: NetPlayer, reach: float) -> Vector3:
	var best := Vector3.INF
	for id in players:
		var p: NetPlayer = players[id]
		if p != v and p.alive and p.knocked and tdm.team_of(id) == tdm.team_of(v.peer_id):
			var d := p.global_position.distance_to(v.global_position)
			if d < reach and (best == Vector3.INF or d < best.distance_to(v.global_position)):
				best = p.global_position
	return best


## A team's UAV: its players see every enemy on the minimap for `secs` seconds.
func _set_uav(team: int, secs: float) -> void:
	if team >= 0 and team < 2:
		uav_until[team] = Time.get_ticks_msec() + int(secs * 1000.0)
		uav_started.emit(team)


@rpc("authority", "call_remote", "reliable")
func _rpc_uav(team: int, secs: float) -> void:
	_set_uav(team, secs)


## Story: the mission's state ([state, step, seconds held]) and the place its step leads to.
@rpc("authority", "call_local", "reliable")
func _rpc_story(id: String, state: Array, target: Vector3) -> void:
	if story_view == null or story_view.id != id:
		story_view = StoryMission.load_mission(id)
	if story_view:
		story_view.set_from_array(state)
	story_target = target


@rpc("authority", "call_local", "reliable")
func _rpc_story_friends(ids: Array) -> void:
	story_friends = ids


@rpc("authority", "call_local", "reliable")
func _rpc_story_points(points: PackedVector3Array) -> void:
	story_points = points if points.size() <= StoryMission.SEARCH_MAX else PackedVector3Array()


@rpc("authority", "call_local", "reliable")
func _rpc_story_places(places: Dictionary) -> void:
	story_places = places


@rpc("authority", "call_local", "reliable")
func _rpc_story_line(who: String, say: String) -> void:
	story_line.emit(who, say)


## The briefing's Start (a client asks; the server begins the mission). `resume`: from the
## checkpoint the player holds for this mission, if any (the server checks it is its own).
func request_story_begin(resume := false, difficulty := "") -> void:
	var ch: CharacterData = GameState.character
	var level := ch.level if ch else 1
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	if ch == null and settings:
		settings.set_value("story_kept", StoryKeep.named(String(settings.story_kept)))
	var char_id := ch.id if ch else (String(StoryKeep.read(String(settings.story_kept))["id"]) if settings else "")
	var mid := story.mission.id if story and story.mission else (story_view.id if story_view else "")
	var cp := story_kept(mid) if resume else {}
	# The level: the one given, else the one remembered in the Settings (the server checks either).
	var lv := difficulty if not difficulty.is_empty() else (String(settings.get("story_difficulty")) if settings else "normal")
	if story:
		story.begin(level, char_id, cp, lv)
	else:
		_rpc_story_begin.rpc_id(1, level, char_id, cp, lv)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_story_begin(level := 1, char_id := "", cp := {}, difficulty := "normal") -> void:
	# (On the server only: with the server passing calls on, a client could send this to another.)
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()):
		return
	if story and multiplayer.get_remote_sender_id() in players:
		story.begin(level if typeof(level) == TYPE_INT else 1, char_id if typeof(char_id) == TYPE_STRING else "", cp if typeof(cp) == TYPE_DICTIONARY else {}, difficulty if typeof(difficulty) == TYPE_STRING else "normal")


## A checkpoint the server issued for this player (or {}: drop it): kept on the character and
## saved, so a quit does not lose the progress.
@rpc("authority", "call_remote", "reliable")
func _rpc_story_checkpoint(mission_id: String, cp: Dictionary) -> void:
	if mission_id.length() <= 64:
		_take_story_checkpoint(mission_id, cp)


func _take_story_checkpoint(mission_id: String, cp: Dictionary) -> void:
	var ch: CharacterData = GameState.character
	if ch == null:
		# (No character: in the settings, StoryKeep.)
		var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
		if settings:
			settings.set_value("story_kept", StoryKeep.with(String(settings.story_kept), mission_id, cp))
		return
	if cp.is_empty():
		ch.story_checkpoints.erase(mission_id)
	else:
		var c := StoryCheckpoint.clean(cp)
		if c.is_empty() or String(c["m"]) != mission_id:
			return
		ch.story_checkpoints[mission_id] = c
	if GameState.saves != null and GameState.saves.is_valid_slot(GameState.active_slot):
		GameState.save_game()


## The checkpoint this player holds for a mission ({}: none): the character's, or the one in the settings.
func story_kept(mission_id: String) -> Dictionary:
	var ch: CharacterData = GameState.character
	if ch:
		return ch.story_checkpoints.get(mission_id, {})
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	return (StoryKeep.read(String(settings.story_kept))["at"] as Dictionary).get(mission_id, {}) if settings else {}


## The story mission to play: `story_id` if set (tests), --wow-story=<id>, else the next one the
## player has not finished (Settings.story_done).
var story_id := ""
func _story_id() -> String:
	if not story_id.is_empty():
		return story_id
	# The end screen's Next mission names it (before a --wow-story that started the first).
	if GameState.net_launch.has("story"):
		return String(GameState.net_launch["story"])
	if GameState.cli.has("story"):
		return String(GameState.cli["story"])
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var next := StoryMission.next_id(String(settings.story_done).split(",", false) if settings else PackedStringArray())
	return next if not next.is_empty() else STORY_DEFAULT


## Server: a bot the story sent, taken away.
func _remove_bot(id: int) -> void:
	_bots.erase(id)
	_peers.erase(id)
	if tdm:
		tdm.leave(id)
	_despawn(id)


## True while `team` has a UAV up.
func uav_up(team: int) -> bool:
	return team >= 0 and team < 2 and Time.get_ticks_msec() < uav_until[team]


## Teammates of `v` alive and not knocked down.
func _standing_mates(v: NetPlayer) -> int:
	var n := 0
	for id in players:
		var p: NetPlayer = players[id]
		if p != v and p.alive and not p.knocked and tdm.team_of(id) == tdm.team_of(v.peer_id):
			n += 1
	return n


## Server: the knocked bleed out; a standing teammate holding USE next to one revives them over
## REVIVE_TIME; a knocked player with no standing teammate left is out.
func _tick_knocked(dt: float) -> void:
	var down: Array[NetPlayer] = []
	for id in players:
		var k: NetPlayer = players[id]
		if k.alive and k.knocked:
			down.append(k)
	if down.is_empty():
		return
	# Who stands, by team, found once (each knocked player went through everyone twice: with 100
	# players and bots fighting all over the map it was 4 ms of the server's tick).
	var standing := {}
	for id in players:
		var s: NetPlayer = players[id]
		if s.alive and not s.knocked:
			var team := tdm.team_of(id)
			if not standing.has(team):
				standing[team] = []
			(standing[team] as Array).append(s)
	for p in down:
		var mates: Array = standing.get(tdm.team_of(p.peer_id), [])
		if mates.is_empty():
			_damage(ZONE_KILLER, null, p, 999.0, false)
			continue
		var helper: NetPlayer = null
		for m: NetPlayer in mates:
			if m.global_position.distance_to(p.global_position) < REVIVE_REACH and (m.get_meta("use_held", false) or (_bots.has(m.peer_id) and not _bots[m.peer_id].target)):
				helper = m
				break
		if helper:
			p.revive += dt / REVIVE_TIME
			if p.revive >= 1.0:
				p.knocked = false
				p.revive = 0.0
				p.hp = REVIVED_HP
				_challenge(helper.peer_id, "revive")
			continue
		# A revive let go of slips back (not all at once: a hand lifted for a moment, or a late
		# packet, does not lose it).
		p.revive = maxf(p.revive - dt / REVIVE_TIME * 2.0, 0.0)
		_damage(ZONE_KILLER, null, p, BLEED_RATE * dt, false)


## Server, Domination: flags set out when play starts; each tick everyone alive (and standing)
## counts at the flag they are by, and the flags held earn their teams points.
func _tick_dom(dt: float, started: int) -> void:
	if match_mode != "dom":
		return
	if started == TdmMatch.Phase.PLAYING or (dom == null and tdm.phase == TdmMatch.Phase.PLAYING):
		dom = Domination.new(fight_area())
		# (In a city, along the line between the sides' starts round the landmark, DOM_GAP apart: down
		# the 900 m fighting area they stood 270 m apart, and the first was taken a minute in and more.)
		if map is CityMap and landmark().has("pos"):
			var spots := Domination.line(landmark()["pos"], _side_middle(0), _side_middle(1), DOM_GAP)
			for i in 3:
				dom.flags[i][0] = spots[i].x
				dom.flags[i][1] = spots[i].y
		# Each flag on the open street point nearest its place (the area's line may cross houses,
		# where nobody can stand by it).
		var pts: PackedVector3Array = (map as CityMap).waypoints if map is CityMap else ((map as TownMap).waypoints if map is TownMap else PackedVector3Array())
		for i in 3:
			var want := dom.position(i)
			var best := Vector3.INF
			for q in pts:
				if best == Vector3.INF or Vector2(q.x, q.z).distance_to(want) < Vector2(best.x, best.z).distance_to(want):
					best = q
			if best != Vector3.INF:
				dom.flags[i][0] = best.x
				dom.flags[i][1] = best.z
		# The bots drop the ways they were walking in the warm-up and head for the flags.
		for bid in _bots:
			(_bots[bid] as BotBrain)._route = []
	if dom == null or tdm.phase != TdmMatch.Phase.PLAYING:
		return
	var at: Array = [[0, 0], [0, 0], [0, 0]]
	for id in players:
		var p: NetPlayer = players[id]
		var t := tdm.team_of(id)
		if not p.alive or p.knocked or t < 0:
			continue
		for i in 3:
			if Vector2(p.global_position.x, p.global_position.z).distance_to(dom.position(i)) < Domination.RADIUS:
				at[i][t] += 1
	var owners: Array = dom.flags.map(func(f: Array) -> int: return int(f[2]))
	var got := dom.tick(dt, at, Domination.MIDDLE if tdm.in_stretch() else -1)
	if tdm.is_overtime():
		# (Level at the end of the time: the first side holding two flags has it.)
		got = PackedInt32Array([1 if dom.held(0) >= Domination.TO_CLOSE else 0, 1 if dom.held(1) >= Domination.TO_CLOSE else 0])
	else:
		got = dom.closing(got, tdm.scores, tdm.limit())
	tdm.add_points(got)
	# A flag just taken: everyone of the taking side standing at it scores for it.
	for i in 3:
		var now_owner := int(dom.flags[i][2])
		if now_owner >= 0 and now_owner != owners[i]:
			for id in players:
				var p: NetPlayer = players[id]
				if p.alive and not p.knocked and tdm.team_of(id) == now_owner and Vector2(p.global_position.x, p.global_position.z).distance_to(dom.position(i)) < Domination.RADIUS:
					tdm.add_score(id, TdmMatch.CAPTURE_POINTS)
					_challenge(id, "flag_captured")


## Server: when play turns to results, each human player is told the experience earned (their own
## score / 10, plus a bonus for the result: TdmMatch.match_xp); the player's own side adds it to
## the character.
func _award_on_results() -> void:
	var now_phase := tdm.phase
	if now_phase == TdmMatch.Phase.RESULTS and _phase_last == TdmMatch.Phase.PLAYING:
		for id: int in tdm.stats:
			if id <= 0:
				continue
			var xp := TdmMatch.match_xp(int(tdm.stats[id][2]), tdm.winner, tdm.team_of(id))
			var kills := int(tdm.stats[id][0])
			_challenge(id, "match_played")
			if tdm.winner >= 0 and tdm.winner == tdm.team_of(id):
				_challenge(id, "match_won")
				if war_chapter > 0 and id == my_id():
					_war_won()
				if match_mode == "op":
					_challenge(id, "last_squad")
			var txn := TdmMatch.match_txn(_match_session, tdm.round)
			if id == my_id() and local_player:
				_take_match_xp(xp, kills, txn)
			else:
				_rpc_match_xp.rpc_id(id, xp, kills, txn)
	_phase_last = now_phase


## The war's chapter won on this machine: the next one opens (Settings.war_progress), and the end
## screen says so (the city freed after the last).
func _war_won() -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings == null:
		return
	settings.set_value("war_progress", WarCampaign.after_win(String(settings.war_progress), map_name, war_chapter))
	settings.save_settings()
	war_result = tr("war.won")
	if WarCampaign.liberated(String(settings.war_progress), map_name):
		var data := CityMap.load_data(map_name)
		var city := String(data.get("city_ar" if TranslationServer.get_locale().begins_with("ar") else "city", map_name))
		war_result = Loc.fmt("war.city_free", {"city": city})


@rpc("authority", "call_remote", "reliable")
func _rpc_match_xp(xp: int, kills := 0, txn := "") -> void:
	if txn.length() <= 80:
		_take_match_xp(clampi(xp, 0, 10000), clampi(kills, 0, 1000), txn)


@rpc("authority", "call_remote", "reliable")
func _rpc_story_xp(xp: int, txn: String) -> void:
	if txn.begins_with("story:") and txn.length() <= 80:
		_take_story_xp(clampi(xp, 0, 10000), txn)


## A story mission's reward, taken once per transaction id ("story:<mission>"; the character keeps
## the ids it has taken, across a save and load). Shown on the end screen (last_story_xp).
var last_story_xp := 0
func _take_story_xp(xp: int, txn: String) -> void:
	var ch: CharacterData = GameState.character
	if ch == null or GameState.config == null:
		return
	# What the level pays beyond the best one already paid (StoryMission.reward_due); the id is taken
	# whatever the amount, so it pays once.
	var due := StoryMission.reward_due(txn, xp, ch.txns)
	if ch.take_match_xp(txn, float(due), GameState.config) >= 0:
		last_story_xp = due


## The local player's side: kept on the character when a game is loaded (shared with every mode);
## the results screen shows it either way.
func _take_match_xp(xp: int, kills := 0, txn := "") -> void:
	var ch: CharacterData = GameState.character
	# (Once per transaction id: the character keeps the ids it has taken, as for the caravan's pay.)
	if ch and GameState.config and txn != "" and ch.txns.has(txn):
		return
	last_match_xp = xp
	last_match_levels = 0
	if ch and GameState.config:
		last_match_levels = maxi(ch.take_match_xp(txn, float(xp), GameState.config), 0) if txn != "" else Progression.add_xp(ch, float(xp), GameState.config)
		# His record, for the heirloom's engraving (Lineage).
		ch.stats["kills"] = float(ch.stats.get("kills", 0.0)) + kills
		ch.stats["matches"] = float(ch.stats.get("matches", 0.0)) + 1.0
		GameState.save_game()
	# The store's pay (Shop): a few warrior stars and the season pass's experience, once per match.
	last_match_shop = GameState.shop_take_match(txn if txn != "" else "local:%d" % Time.get_ticks_usec(), xp)
	match_xp_earned.emit(xp, last_match_levels)


## The control point's landmark (cp): CityMap.landmark, or the fighting area's middle with the
## place's name there when the map has none. The same on every machine (it comes from the map).
var _fallback_landmark: Dictionary = {}
## Said in every mode fought there, so said as people say them: the survey had a carpet shop's name for
## the Khan in Cairo, and a theatre's in English for downtown.
const LANDMARK_NAMES := {
	"cairo": ["Khan el-Khalili", "خان الخليلي"],
	"cairo_downtown": ["the theatre", "مسرح وسط البلد"],
}
func landmark() -> Dictionary:
	var lm: Dictionary = (map as CityMap).landmark() if map is CityMap else {}
	if LANDMARK_NAMES.has(map_name) and not lm.is_empty():
		lm["en"] = LANDMARK_NAMES[map_name][0]
		lm["ar"] = LANDMARK_NAMES[map_name][1]
	if lm.is_empty() and not _fallback_landmark.is_empty():
		return _fallback_landmark
	if lm.is_empty():
		var c := fight_area().get_center()
		var name: String = (map as CityMap).place_name(c, true) if map is CityMap else ""
		# Never named after a mosque, church, school or hospital (Damascus's middle is by the
		# Umayyad Mosque).
		if CityMap._never_fought_in(name.to_lower()):
			name = ""
		lm = {"pos": c, "ar": name if name != "" else "الساحة", "en": name if name != "" else "the square"}
		# Its spawns as a landmark's: as long a walk on both sides, else as the crow flies.
		if map is CityMap:
			var city := map as CityMap
			var sides := city.landmark_sides(c)
			lm["balanced"] = (sides[0] as Array).size() >= 3 and (sides[1] as Array).size() >= 3
			lm["spawns"] = sides if lm["balanced"] else city.landmark_sides_straight(c)
		# (Once the map is built: the walk needs its streets.)
		if not (map is CityMap) or not (map as CityMap).waypoints.is_empty():
			_fallback_landmark = lm
	return lm


## Server, Hardpoint: a new zone when play starts (its places on the open street points nearest
## where Hardpoint puts them); while playing, whoever stands in it alone earns the team a point a
## second, and each of them HOLD_POINTS of their own for it.
const HP_REACH := 90.0
func _tick_hardpoint(dt: float, started: int) -> void:
	if match_mode not in ["hp", "cp"]:
		return
	if started == TdmMatch.Phase.WARMUP:
		hardpoint = null
		zone_starts = ZoneStarts.new()
	if started == TdmMatch.Phase.PLAYING or (hardpoint == null and tdm.phase == TdmMatch.Phase.PLAYING):
		# (In a city, its places round the landmark the teams start round, HP_REACH each way: over
		# the whole 600 m fighting area a place was 180 to 270 m from both sides, a minute's run,
		# and it moved on before most got there; Cairo 29 to 0, the probe, Dec 19.)
		var area := fight_area()
		if match_mode == "hp" and map is CityMap and landmark().has("pos"):
			var lm: Vector2 = landmark()["pos"]
			area = Rect2(lm - Vector2(HP_REACH, HP_REACH), Vector2(HP_REACH, HP_REACH) * 2.0)
		hardpoint = Hardpoint.new(area)
		# The control point: one place, the landmark's (or the middle, without one), held all match.
		if match_mode == "cp":
			hardpoint.places.clear()
			hardpoint.places.append(landmark()["pos"])
			hardpoint.clock = INF
		var pts: PackedVector3Array = (map as CityMap).waypoints if map is CityMap else ((map as TownMap).waypoints if map is TownMap else PackedVector3Array())
		# (The control point's spot is already one to stand on, perhaps in a fort's courtyard.)
		for i in (hardpoint.places.size() if match_mode != "cp" else 0):
			var want := hardpoint.places[i]
			var best := Vector3.INF
			for q in pts:
				if best == Vector3.INF or Vector2(q.x, q.z).distance_to(want) < Vector2(best.x, best.z).distance_to(want):
					best = q
			if best != Vector3.INF:
				hardpoint.places[i] = Vector2(best.x, best.z)
	if hardpoint == null or tdm.phase != TdmMatch.Phase.PLAYING:
		return
	if map is CityMap:
		zone_starts.step(hardpoint.position(), _team_points(0) + _team_points(1), _bot_way)
	var inside: Array[int] = []
	var n := [0, 0]
	for id in players:
		var p: NetPlayer = players[id]
		var t := tdm.team_of(id)
		if p.alive and not p.knocked and t >= 0 and Vector2(p.global_position.x, p.global_position.z).distance_to(hardpoint.position()) < Hardpoint.RADIUS:
			n[t] += 1
			inside.append(id)
	var was_at := hardpoint.index
	var earned := hardpoint.tick(dt, n[0], n[1])
	if hardpoint.index != was_at and tdm.scores[0] != tdm.scores[1]:
		# (The one after this nearer the side behind.)
		hardpoint.choose_next(_side_middle(0 if tdm.scores[0] < tdm.scores[1] else 1))
	var paid := earned.duplicate()
	if tdm.in_stretch():
		for i in 2:
			paid[i] *= 2
	tdm.add_points(paid)
	for id in inside:
		var got: int = earned[tdm.team_of(id)]
		if got > 0:
			tdm.add_score(id, got * TdmMatch.HOLD_POINTS)
			# (A point a second held: each is a second towards a "hold the hardpoint" challenge.)
			for i in got:
				_challenge(id, "hardpoint_held")


## Server, Kill Confirmed: anyone alive walking over a tag picks it up (no button): an enemy of
## the fallen confirms the kill and scores a point for the team, a teammate denies it.
func _tick_tags() -> void:
	if match_mode != "kc" or tdm.phase != TdmMatch.Phase.PLAYING:
		return
	for pid: int in _pickups.keys():
		var pk: Dictionary = _pickups[pid]
		var kind: int = pk["kind"]
		if kind != KIND_TAG0 and kind != KIND_TAG1:
			continue
		var at: Vector3 = pk["pos"]
		for id in players:
			var p: NetPlayer = players[id]
			if not p.alive or p.knocked or Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() > TAG_REACH:
				continue
			var tag_team := kind - KIND_TAG0
			var team := tdm.team_of(id)
			if team < 0:
				continue
			_remove_pickup(pid)
			_rpc_pickup_remove.rpc(pid)
			var confirmed := team != tag_team
			tdm.add_score(id, TdmMatch.TAG_POINTS)
			if confirmed:
				var earned := PackedInt32Array([0, 0])
				earned[team] = tdm.worth()
				tdm.add_points(earned)
			_rpc_tag.rpc(id, confirmed)
			if id == my_id():
				tag_taken.emit(confirmed)
			break


## Server: a new match starts with no tags on the ground. (A tag dropped in the last seconds of a
## match lives PICKUP_LIFE, longer than the results screen and warm-up: it was confirmed in the next
## match for a point no kill of that match had earned.)
func _clear_tags() -> void:
	for pid: int in _pickups.keys():
		var kind: int = _pickups[pid]["kind"]
		if kind == KIND_TAG0 or kind == KIND_TAG1:
			_remove_pickup(pid)
			_rpc_pickup_remove.rpc(pid)


@rpc("authority", "call_remote", "reliable")
func _rpc_tag(id: int, confirmed: bool) -> void:
	if id == multiplayer.get_unique_id():
		tag_taken.emit(confirmed)


## How many players and bots are alive on each team.
func alive_per_team() -> PackedInt32Array:
	var out := PackedInt32Array([0, 0])
	if tdm == null:
		return out
	out.resize(maxi(tdm.team_count, 2))
	for id in players:
		var t := tdm.team_of(id)
		if t >= out.size():
			out.resize(t + 1)
		if t >= 0 and (players[id] as NetPlayer).alive:
			out[t] += 1
	return out


## Server, combat operation: each one standing gets their seconds in play, and their metres on the
## ground (on foot or on wheels: not aboard the plane, falling or under the canopy; a jump of more
## than a fast car's step is a respawn or a teleport, not counted).
func _tick_runs(dt: float) -> void:
	for id in players:
		var p: NetPlayer = players[id]
		if not p.alive:
			continue
		var at := p.global_position
		var r: Array = _runs.get(id, [])
		if r.is_empty():
			r = [0.0, 0.0, 0.0, at.x, at.z]
			_runs[id] = r
		r[2] += dt
		if not (p.in_plane or p.freefall or p.chute):
			var step := Vector2(at.x - float(r[3]), at.z - float(r[4])).length()
			if step < 45.0 * dt + 0.5:
				r[1] += step
		r[3] = at.x
		r[4] = at.z


## Server, combat operation: the cards of a squad that is out (or won), one to each of its people.
func _send_runs(team: int) -> void:
	var place := tdm.place_of(team)
	if place <= 0:
		return
	for id: int in tdm.teams:
		if tdm.teams[id] != team or id <= 0:
			continue
		var r: Array = _runs.get(id, [0.0, 0.0, 0.0, 0.0, 0.0])
		var st: Array = tdm.stats.get(id, [0, 0, 0])
		var card := [place, maxi(_squads_in_round, place), int(st[0]), roundi(r[0]), roundi(r[2]), roundi(r[1])]
		if multiplayer.has_multiplayer_peer() and id == multiplayer.get_unique_id():
			_rpc_run_card(card)
		elif multiplayer.has_multiplayer_peer() and multiplayer.get_peers().has(id):
			_rpc_run_card.rpc_id(id, card)


## Client: this player's card from the server (or the host's own, called directly).
@rpc("authority", "call_remote", "reliable")
func _rpc_run_card(card: Array) -> void:
	if card.size() != 6:
		return
	for v: Variant in card:
		if not (v is int):
			return
	my_run = {"place": clampi(card[0], 1, 100), "of": clampi(card[1], 1, 100), "kills": maxi(card[2], 0),
		"damage": maxi(card[3], 0), "seconds": maxi(card[4], 0), "metres": maxi(card[5], 0)}
	run_card_came.emit(my_run)


## Combat operation: how many squads still have someone alive.
func squads_left() -> int:
	var n := 0
	for c in alive_per_team():
		if c > 0:
			n += 1
	return n


## The fighting area (X/Z): a district's square, or the town's streets.
func fight_area() -> Rect2:
	if map is CityMap:
		var c: Vector2 = (map as CityMap).play_centre()
		var h: Vector2 = (map as CityMap).play_half()
		return Rect2(c - h, h * 2.0)
	return Rect2(-60, -60, 120, 120)


@rpc("authority", "call_remote", "reliable")
func _rpc_kill(killer: int, victim: int, head: bool, with: String) -> void:
	_note_killer(killer, victim)
	last_kill_with = with
	kill_feed.emit(killer, victim, head)


func _note_killer(killer: int, victim: int) -> void:
	if victim == my_id():
		killed_by = killer if killer != ZONE_KILLER and killer != victim else 0
		# A shell that just came down near: the mortar did it, not the killer's gun.
		killed_by_mortar = false
		var now := Time.get_ticks_msec()
		for s: Array in strikes:
			if absi(int(s[1]) - now) < 1000 and local_player and local_player.global_position.distance_to(s[0]) < GrenadeSim.OUTER + MORTAR_SPREAD:
				killed_by_mortar = true
		# The killcam, in the modes with a respawn (an operation watches a teammate instead).
		if killcam and killed_by != 0 and not killed_by_mortar and tdm and match_mode != "op":
			killcam.start(killed_by, victim)


func _target_states() -> Array:
	var out := []
	for t in _targets:
		out.append([t[1], 1 if t[2] else 0])
	return out


func _spawn(id: int, local: bool) -> NetPlayer:
	var p := NetPlayer.new()
	p.setup(id, cfg, weapon_datas, local)
	# A city's ground underfoot: streets road, parks and the grass patches grass, the banks'
	# shallows water, the rest sand (see RoadGrid; built under the loading screen, here only if
	# there was none).
	if map is CityMap:
		if roads == null:
			roads = (map as CityMap).ground_grid()
		p.ground_at = roads.surface_at
		p.water_at = (map as CityMap).in_deep_water
		p.house_at = (map as CityMap)._in_building
	p.drop_home = fight_area().get_center()
	p.show_kit = match_mode == "op"
	if _fx:
		p.on_sound = func(sound: String, at: Vector3) -> void: _fx.play_3d(sound, at, -4.0)
	p.position = _spawn_point(players.size())
	_players_root.add_child(p)
	players[id] = p
	# Their clothes (the wardrobe): the player's own, a bot's by its id, another's as the server
	# passed them on (_rpc_outfits; the uniform as it comes until then).
	p.set_outfit(GameState.wearable_outfit(Settings.outfit) if local else (Outfits.for_seed(id) if id < 0 else _outfits.get(id, {})))
	if local:
		local_player = p
		# Third person over the shoulder unless the player chose first (Settings.third_person).
		if Settings.third_person and not is_server_only():
			p.set_third_person(true)
		if _fx and p.camera:
			_fx.warm_up.call_deferred(p.camera)
		# The tier's view distance needs the camera.
		_apply_graphics.call_deferred()
	return p


func _spawn_point(i: int) -> Vector3:
	if map and map.has_method("spawn_point"):
		return map.spawn_point(i)
	var a := float(i) * 2.399
	return Vector3(sin(a) * 4.0, 0.05, 20.0 + cos(a) * 4.0)


func _despawn(id: int) -> void:
	var p: NetPlayer = players.get(id)
	if p:
		players.erase(id)
		_history.erase(id)
		_touch_humans.erase(id)
		p.queue_free()


# --- Client -----------------------------------------------------------------

func _start_client() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err == OK:
		peer.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	if err != OK:
		push_error("Range client could not start (error %d)" % err)
		_set_status("range.failed")
		return
	multiplayer.multiplayer_peer = peer
	_set_status("range.connecting")
	get_tree().create_timer(CONNECT_WAIT).timeout.connect(_give_up_connecting.bind(peer))


## A server that does not answer: ENet gave up only after about 34 s (measured, a client to an address
## that never answers), "connecting" on the screen all that while. After CONNECT_WAIT it is taken as
## down, as a failed connection (the game's own: the match here with bots).
func _give_up_connecting(peer: ENetMultiplayerPeer) -> void:
	if not is_inside_tree() or multiplayer.multiplayer_peer != peer:
		return
	if peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTING:
		return
	peer.close()
	_on_connection_failed()


func _on_connected() -> void:
	_relax_timeout(1)
	_set_status("range.loading")


## The server's first message: which map to build. The hello goes out once it is built.
@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(version: int, server_map: String, server_time: String, server_match: String, server_chapter := 0, server_ticks := 60) -> void:
	if version != PROTOCOL or not server_map in MAPS or not server_time in TimeOfDay.NAMES or not server_match in MATCH_MODES \
			or not server_ticks in [30, 60]:
		_set_status("range.version_mismatch")
		multiplayer.multiplayer_peer.close()
		return
	# (The host's own rate: a phone hosting on the low tier steps 30 times a second, Quality.)
	Engine.physics_ticks_per_second = server_ticks
	if map == null:
		map_name = server_map
		time_of_day = server_time
		match_mode = server_match
		# (The war's chapter: its place on this district, the same on every machine.)
		war_chapter = clampi(server_chapter, 0, WarCampaign.CHAPTERS) if match_mode == "cp" else 0
		await _loading_screen()
		_build_world()
		await _hide_loading()
		_apply_graphics()
	# The server may have gone while the map was being built (it happened: a slow machine dropped as
	# silent): then this is a lost server, not a match begun on a closed connection (which said
	# "connected" and raised an engine error every tick).
	var line := multiplayer.multiplayer_peer
	if line == null or line.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		if status != "range.disconnected":
			_on_server_lost()
		return
	# A squad's code first (the same reliable channel: it is there before the hello that joins).
	var squad := _squad_code()
	if squad != "":
		_rpc_squad.rpc_id(1, squad)
	# What this player wears (the wardrobe), before the hello that spawns him.
	var worn := GameState.wearable_outfit(Settings.outfit)
	if not Outfits.is_default(worn):
		_rpc_outfit.rpc_id(1, Outfits.pack(worn))
	_rpc_hello.rpc_id(1, PROTOCOL)
	_set_status("range.connected")


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_set_status(reason)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_npcs(tick: int, data: PackedFloat32Array) -> void:
	if townsfolk:
		townsfolk.apply(float(tick) / Engine.physics_ticks_per_second, data)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(head: bool, killed: bool) -> void:
	hit_confirmed.emit(head, killed)


@rpc("authority", "call_remote", "unreliable")
func _rpc_shot_fx(shooter: int, origin: Vector3, end: Vector3, surface: int, normal: Vector3, slot: int, loud: bool) -> void:
	if shooter != multiplayer.get_unique_id():
		_show_remote_shot(shooter, origin, end, surface, normal, slot, loud)


## Server: each client gets its own player's whole state and the others' brief ones (BriefState),
## the far ones less often. (Everyone's whole state to everyone came to 5.7 KB thirty times a second
## with 8 players, over the 1.4 KB a packet carries: split, and lost when any piece was.)
func _send_snapshots() -> void:
	_snapshots += 1
	# The far players a sixth at a time (all at once made 4.6 KB with 100: split in four packets,
	# lost with any one), and who is in the match in a list of its own now and then.
	# (At most FAR_TURN_MOST a turn: with 100, a sixth was 17 brief states, and with the 12 nearest
	# and one's own a crowd's snapshot was 1,399 bytes.)
	var every := far_every(_peers.size())
	var far_turn := _snapshots % every
	# Who is in the match, once a second on its own (in a snapshot its 100 ids were 400 of
	# the bytes; with the match state and a crowd over the 1,392 a packet carries).
	if _snapshots % ROSTER_EVERY == 3:
		var roster := PackedInt32Array()
		for id in _peers:
			if (_peers[id] as _Peer).player:
				roster.append(id)
		_rpc_roster.rpc(roster)
	# (In Compact's bytes: 252 in var_to_bytes, with a crowd's snapshot 1,439 in all.)
	var match_state := Compact.pack(_match_state()) if _snapshots % MATCH_EVERY == 0 else PackedByteArray()
	if tdm and (_snapshots % ROSTER_EVERY == 0 or int(tdm.phase) != _board_phase):
		_board_phase = int(tdm.phase)
		_rpc_board.rpc(pack_board(tdm.teams, tdm.stats))
	var targets := _target_states()
	var brief := {}
	var turn := {}
	var k := 0
	for id in _peers:
		var body: NetPlayer = (_peers[id] as _Peer).player
		if body:
			brief[id] = BriefState.encode(body)
			turn[id] = k % every == far_turn
			k += 1
	for peer: int in multiplayer.get_peers():
		var ps: _Peer = _peers.get(peer)
		var own: Array = []
		var me: NetPlayer = ps.player if ps else null
		if me:
			own = me.snapshot()
			own.append(ps.last_done)
			own.append(me.wind.x)
			own.append(me.wind.y)
		var others := PackedByteArray()
		var near: Array = []
		for id in brief:
			if id == peer:
				continue
			# (Those still in the plane are not drawn: at their turn only. All 100 aboard near
			# each other made each packet 5.4 KB, split in four over the 1.4 KB a packet carries.)
			var other: NetPlayer = (_peers[id] as _Peer).player
			# (One with no body yet, just joined, gets them at their turns too: all 99 at once made
			# its first snapshot 4.7 KB.)
			if turn[id]:
				others.append_array(brief[id])
			elif me and not other.in_plane:
				var d2 := other.global_position.distance_squared_to(me.global_position)
				if d2 < FAR_PLAYER * FAR_PLAYER:
					near.append([d2, id])
		for id: int in nearest(near, NEAR_MOST):
			others.append_array(brief[id])
		_rpc_snapshot.rpc_id(peer, _tick, Compact.pack(own), others, targets, match_state)


## In how many turns the far players go round, `players` in all: FAR_EVERY, more when a turn
## would hold over FAR_TURN_MOST.
static func far_every(players: int) -> int:
	return maxi(FAR_EVERY, ceili(players / float(FAR_TURN_MOST)))


## The ids of the `most` nearest of `near` ([squared distance, id] pairs), all when no more.
static func nearest(near: Array, most: int) -> Array:
	if near.size() > most:
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		near.resize(most)
	return near.map(func(n: Array) -> int: return n[1])


## The match's table, five numbers a row: id, team, kills, deaths, points.
static func pack_board(teams: Dictionary, stats: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: int in teams:
		var st: Array = stats.get(id, [0, 0, 0])
		out.append_array([id, int(teams[id]), int(st[0]), int(st[1]), int(st[2])])
	return out


## Fills `teams` and `stats` (cleared first) from a packed table.
static func unpack_board(board: PackedInt32Array, teams: Dictionary, stats: Dictionary) -> void:
	teams.clear()
	stats.clear()
	for i in range(0, board.size() - 4, 5):
		teams[board[i]] = board[i + 1]
		stats[board[i]] = [board[i + 2], board[i + 3], board[i + 4]]


## Client: a table that came before the match did (kept for the first match state).
var _board := PackedInt32Array()


## Client: who is in the match; the others' bodies go. (In order with the snapshots, on their
## channel: a list older than a snapshot that brought someone new would take them away.)
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_roster(roster: PackedInt32Array) -> void:
	if roster.is_empty():
		return
	for id in players.keys():
		if not id in roster:
			_despawn(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_board(board: PackedInt32Array) -> void:
	if tdm:
		unpack_board(board, tdm.teams, tdm.stats)
	else:
		_board = board


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(tick: int, own_bytes: PackedByteArray, others: PackedByteArray, targets: Array, match_bytes: PackedByteArray) -> void:
	if net_conditions:
		net_conditions.offer(_line_ms(), [tick, own_bytes, others, targets, match_bytes], tick * 1000.0 / Engine.physics_ticks_per_second)
		return
	_snapshot_in(tick, own_bytes, others, targets, match_bytes)


func _snapshot_in(tick: int, own_bytes: PackedByteArray, others: PackedByteArray, targets: Array, match_bytes: PackedByteArray) -> void:
	_silent_ticks = 0
	var t4 := Time.get_ticks_usec()
	if _measuring_packets:
		cost["client: largest snapshot bytes"] = maxi(int(cost.get("client: largest snapshot bytes", 0)), var_to_bytes([tick, own_bytes, others, targets, match_bytes]).size())
	var ms: Variant = Compact.unpack(match_bytes) if not match_bytes.is_empty() else []
	var match_state: Array = ms if ms is Array else []
	var roster := PackedInt32Array()
	# (Our own state in Compact's bytes: in var_to_bytes it was 656 of the 1,495 a snapshot took at
	# 100 players, over the 1,392 a packet carries.)
	var unpacked: Variant = Compact.unpack(own_bytes)
	var own: Array = unpacked if unpacked is Array else []
	_take_snapshot(tick, own, others, roster, targets, match_state)
	cost["client: snapshots"] = int(cost.get("client: snapshots", 0)) + Time.get_ticks_usec() - t4


func _take_snapshot(tick: int, own: Array, others: PackedByteArray, roster: PackedInt32Array, targets: Array, match_state: Array) -> void:
	if match_state.size() == 11:
		if tdm == null:
			tdm = TdmMatch.new(load(MATCH_RULES))
			_apply_mode_rules()
		tdm.from_array(match_state.slice(0, 6))
		if not _board.is_empty():
			unpack_board(_board, tdm.teams, tdm.stats)
			_board = PackedInt32Array()
		var za: Array = match_state[7]
		zone = ShrinkingZone.from_array(za) if za.size() == 12 else null
		if zone == null:
			airdrop_at = Vector3.INF
		var da: Array = match_state[8]
		if da.size() == 3:
			if dom == null:
				dom = Domination.from_array(da)
			else:
				dom.flags = da
			if match_mode != "dom":
				match_mode = "dom"
				_apply_mode_rules()
		var ha: Array = match_state[9]
		hardpoint = Hardpoint.from_array(ha) if ha.size() >= 5 else null
		plane = match_state[10]
	var server_time := float(tick) / Engine.physics_ticks_per_second
	if server_time <= _latest_server_time:
		return
	if _latest_server_time < 0.0:
		_render_time = server_time - INTERP_DELAY
	_latest_server_time = server_time
	var me := multiplayer.get_unique_id()
	var seen := {}
	var states := BriefState.decode_all(others)
	if not own.is_empty():
		states.append(own)
	for s in states:
		var id: int = s[0]
		seen[id] = true
		var p: NetPlayer = players.get(id)
		if p == null:
			p = _spawn(id, id == me)
			p.set_state(s)
		if id == me:
			# Applied in the next physics tick: move_and_slide() outside a physics frame uses the
			# variable render delta, and the replay would no longer match the server.
			_own_state = s
		else:
			if not _history.has(id):
				_history[id] = []
			_history[id].append([server_time, s])
	if not roster.is_empty():
		for id in players.keys():
			if not id in roster:
				_despawn(id)
	for i in mini(targets.size(), _targets.size()):
		_targets[i][1] = targets[i][0]
		_targets[i][2] = targets[i][1] == 1
	_update_target_visuals()


## Effects of our own freshly predicted step (never of replays): shots, reload and dry-fire sounds.
func _local_effects(res: Dictionary) -> void:
	if _fx == null or local_player == null:
		return
	# Our spent cases are heard where they land.
	if local_player.med_view and not local_player.med_view.on_sound.is_valid():
		local_player.med_view.on_sound = func(sound: String) -> void: _fx.play_2d(sound, -3.0)
	if local_player.viewmodel and not local_player.viewmodel.on_land.is_valid():
		# A spent case rings on stone, tile and metal and dies in sand (RangeFx.case_sound); a house's
		# floor is hard.
		local_player.viewmodel.on_land = func(what: String, at: Vector3, db: float) -> void:
			_fx.play_3d(RangeFx.case_sound(what, _ground_hard(at + Vector3.UP * 0.1) or _indoors(at)), at, db, 0.05)
	var w := local_player.weapon
	# (A magazine's sounds fall with its steps: _reload_sounds. A shell at a time: shell_in below.)
	if res.get("reload_started", false) and w.data.reload_per_round:
		_fx.play_2d("mag_out", -4.0)
	if res.get("dry", false):
		_fx.play_2d("dry_fire", -6.0)
		Haptics.play("dry")
	# The fire-mode selector turned: a small, higher click.
	if res.has("mode"):
		_fx.play_2d("dry_fire", -10.0, 0.0, 1.45)
	# Another weapon drawn: its handling (a recording, the owner's download).
	if res.get("switched", false):
		_fx.play_2d("weapon_draw", -8.0, 0.05)
	if res.get("pin", false):
		_fx.play_2d("pin_pull", -6.0)
	var per: int = maxi(res.get("pellets", 1), 1)
	if res.get("round_in", false):
		_fx.play_2d("shell_in", -6.0, 0.05)
	var shot_i := -1
	for aim: Vector2 in res["shots"]:
		shot_i += 1
		var origin := local_player.eye_position()
		var dir := Hitscan.direction(aim.x, aim.y)
		var world := _world_ray(origin, dir, w.data.max_range)
		var dist: float = world["dist"]
		var surface: int = world["surface"]
		var normal: Vector3 = world["normal"]
		# A bullet that flies: its tracer to where it comes down on the world; the server says what
		# it hit and where (its impact comes from there).
		if w.data.bullet_speed > 0.0:
			dist = origin.distance_to(bullet_path(origin, dir, w.data)["end"])
			surface = RangeFx.Surface.NONE
		# Predicted against what we see; the server's answer decides damage and the hit marker.
		for id in players:
			if w.data.bullet_speed > 0.0:
				break
			var p: NetPlayer = players[id]
			if p == local_player or not p.alive:
				continue
			var h := Hitscan.hit_pose(origin, dir, p.global_position, p.stance(), p.yaw, p.lean, dist)
			if not h.is_empty():
				dist = h["dist"]
				surface = RangeFx.Surface.FLESH
				normal = -dir
				p.hit_dir = dir
				p.hit_at = Time.get_ticks_msec()
				p.hit_in_head = bool(h.get("head", false))
		for t in _targets:
			if t[2]:
				var h := Hitscan.hit_player(origin, dir, t[0], false, dist)
				if not h.is_empty():
					dist = h["dist"]
					surface = RangeFx.Surface.CONCRETE
					normal = -dir
		var vm := local_player.viewmodel
		_fx.shot(vm.muzzle_global() if vm else origin, origin + dir * dist, surface, normal, local_player.peer_id, shot_i % per)
		_note_ducks(origin, origin + dir * dist, local_player.peer_id)
		if shot_i % per != 0:
			continue
		# Through a suppressor (Attachments): no flash lighting the ground, the can's quiet take.
		var canned := w.mods & Attachments.SUPPRESSOR != 0
		if not canned:
			_fx.light_pool(vm.muzzle_global() if vm else origin)
		_fx.gunshot(w.data.sound_kind(), Vector3.ZERO, true, w.data.sound_pitch, canned)
		if vm:
			vm.fire(w.data, w.ads)
		local_player.kick(deg_to_rad(w.data.camera_punch))
		local_player.shot_beat(w.data.camera_punch)
		Haptics.shot(w.data.sound_kind(), w.data.camera_punch, canned)
		local_player.shot_at = Time.get_ticks_msec()
		if w.data.reload_per_round:
			# Pump action: the slide goes back and forward after each shot.
			get_tree().create_timer(0.28).timeout.connect(func() -> void: _fx.play_2d("pump", -5.0, 0.04))


## Others under fire (seen from outside): a round cracking past a body's head makes it duck a moment
## (NetPlayer.duck_at). Presentation only, each client from the shots it draws (ours too).
func _note_ducks(origin: Vector3, end: Vector3, shooter: int) -> void:
	if is_server_only():
		return
	var seg := end - origin
	for id in players:
		var o: NetPlayer = players[id]
		if o == local_player or not o.alive or o.peer_id == shooter:
			continue
		var head := o.global_position + Vector3(0.0, 1.5, 0.0)
		var t := clampf((head - origin).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		var gap := (origin + seg * t).distance_to(head)
		if t > 0.05 and t < 0.98 and gap < NetPlayer.DUCK_NEAR and gap > 0.25:
			o.duck_at = Time.get_ticks_msec()


## Each other shooter's pellets of the shot last seen, counted (`_show_remote_shot`).
var _pellets_seen := {}


func _show_remote_shot(shooter: int, origin: Vector3, end: Vector3, surface: int, normal: Vector3, slot := 0, loud := true) -> void:
	if loud:
		shot_seen[shooter] = Time.get_ticks_msec()
		_heard(shooter, origin, 1, SHOT_HEARD)
	if _fx == null:
		return
	var p: NetPlayer = players.get(shooter)
	if p:
		p.shot_at = Time.get_ticks_msec()
	var muzzle := p.muzzle_position() if p else origin
	if killcam:
		killcam.note_shot(shooter, muzzle, end, slot, loud)
	for id in players:
		var hit: NetPlayer = players[id]
		if hit != p and end.distance_to(hit.global_position + Vector3(0, 1.0, 0)) < 1.2:
			hit.hit_dir = (end - origin).normalized()
			hit.hit_at = Time.get_ticks_msec()
			# (In the head? The shot's line against the body's pose, as the server saw it.)
			var hp := Hitscan.hit_pose(origin, hit.hit_dir, hit.global_position, hit.stance(), hit.yaw, hit.lean, origin.distance_to(end) + 0.5)
			hit.hit_in_head = bool(hp.get("head", false))
	if local_player and end.distance_to(local_player.global_position + Vector3(0, 1.0, 0)) < 1.5:
		_note_hurt(origin)
		# Hit on our own body: the red at the screen edges says it, not a blood puff in our face.
		surface = RangeFx.Surface.NONE
	elif local_player and local_player.alive:
		# A near miss cracks past our head.
		var eye := local_player.eye_position()
		var seg := end - origin
		var t := clampf((eye - origin).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		var closest := origin + seg * t
		if t > 0.05 and t < 0.999 and closest.distance_to(eye) < 2.5:
			_fx.play_3d("crack_%d" % (randi() % 3 + 1), closest, 0.0, 0.08)
			# Under fire: the view narrows a moment and flinches a little.
			if _hud:
				_hud.suppressed()
			local_player.kick(deg_to_rad(0.6))
	_note_ducks(origin, end, shooter)
	# A shotgun's pellets after its first (the quiet ones) count on from it (RangeFx.shot).
	var pellet := 0 if loud else int(_pellets_seen.get(shooter, 0)) + 1
	_pellets_seen[shooter] = pellet
	_fx.shot(muzzle, end, surface, normal, shooter, pellet)
	if loud:
		_fx.muzzle_flash(muzzle, (end - origin).normalized())
		var data := weapon_datas[clampi(slot, 0, weapon_datas.size() - 1)]
		_fx.gunshot(data.sound_kind(), muzzle, false, data.sound_pitch)


func _update_target_visuals() -> void:
	for t in _targets:
		var n: Node3D = t[4]
		if n:
			n.set_meta("down", not t[2])


## Accept the server's state for our body, then replay the inputs it has not processed yet.
## Must run inside a physics tick.
func _reconcile(s: Array) -> void:
	var ack: int = s[NetPlayer.S_ACK]
	# The server's wind, for the inputs predicted from here on (the state compared below was made with it).
	if s.size() > NetPlayer.S_ACK + 2:
		local_player.wind = Vector2(float(s[NetPlayer.S_ACK + 1]), float(s[NetPlayer.S_ACK + 2]))
	var guess: Variant = _predicted.get(ack)
	while not _pending.is_empty() and _pending[0].seq <= ack:
		_predicted.erase(_pending.pop_front().seq)
	# The server ended where we predicted: the replay would only bring us back here. (Replaying every
	# pending input through the movement on each state was 96 ms a second of a 100-player client's
	# 120 for its tick, ~700 replays a second.) A hit, a wall or a body we did not see: rewound.
	if guess != null and NetPlayer.same_state(guess, s):
		return
	cost["client: replayed inputs"] = int(cost.get("client: replayed inputs", 0)) + _pending.size()
	var before := local_player.global_position
	local_player.set_state(s)
	for f in _pending:
		local_player.simulate(f, _tick_dt())
		_predicted[f.seq] = local_player.snapshot()
	max_correction = maxf(max_correction, (before - local_player.global_position).length())
	local_player.settle_from(before)


func _client_tick(dt: float) -> void:
	if local_player == null:
		return
	_silent_ticks += 1
	if not _own_state.is_empty():
		var tr := Time.get_ticks_usec()
		_reconcile(_own_state)
		_own_state = []
		cost["client: tick reconcile"] = int(cost.get("client: tick reconcile", 0)) + Time.get_ticks_usec() - tr
	var ts := Time.get_ticks_usec()
	var f := _sample_input()
	f.seq = _next_seq
	_next_seq += 1
	f.view_tick = _render_time * Engine.physics_ticks_per_second
	# Stepped as the server will read it (yaw wrapped, pitch clamped...): a turned player's yaw of 31.96
	# came back 0.54, the same look, and every own state was rewound for it.
	var wire := NetInput.from_array(f.to_array())
	if wire:
		f = wire
	var res := local_player.simulate(f, dt)
	cost["client: tick own step"] = int(cost.get("client: tick own step", 0)) + Time.get_ticks_usec() - ts
	_local_effects(res)
	if res.has("throw"):
		_predict_throw(f, res["throw"], throw_kind(res))
	_pending.append(f)
	_predicted[f.seq] = local_player.snapshot()
	if _pending.size() > MAX_PENDING:
		_predicted.erase(_pending.pop_front().seq)
	_sent.append(f)
	while _sent.size() > REDUNDANT_INPUTS:
		_sent.pop_front()
	var frames := []
	for x in _sent:
		frames.append(x.to_array())
	_rpc_input.rpc_id(1, frames)


func _interpolate_remotes(dt: float) -> void:
	if _latest_server_time < 0.0:
		return
	_far_figures()
	_render_time += dt
	var target := _latest_server_time - INTERP_DELAY
	if absf(_render_time - target) > 0.25:
		_render_time = target
	else:
		_render_time = lerpf(_render_time, target, 1.0 - exp(-2.0 * dt))
	# Far from the camera, another player's model stands still (its animation, the engine's and its
	# scripts'): with 99 others, animating every one every frame was most of a phone's frame. It is
	# still moved to where they are.
	var cam := get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam else Vector3.INF
	for id in _history:
		var h: Array = _history[id]
		while h.size() > 2 and h[1][0] <= _render_time:
			h.pop_front()
		var p: NetPlayer = players.get(id)
		if p == null or h.is_empty():
			continue
		var still := eye != Vector3.INF and p.global_position.distance_squared_to(eye) > ANIMATE_FAR * ANIMATE_FAR
		# (--wow-others-still / --wow-others-hidden: for measuring what the others cost a client.)
		still = still or GameState.cli.has("others-still") or GameState.cli.has("others-hidden")
		var want := Node.PROCESS_MODE_DISABLED if still else Node.PROCESS_MODE_INHERIT
		if p.process_mode != want:
			p.process_mode = want
		# (And moved every third frame only, a third of them each frame: 99 others each frame were
		# 140 ms a second of a client's time.)
		if still and (Engine.get_process_frames() + id) % FAR_MOVE_EVERY != 0:
			continue
		var a: Array = h[0]
		var b: Array = h[1] if h.size() > 1 else a
		var t := 0.0 if b[0] == a[0] else clampf((_render_time - a[0]) / (b[0] - a[0]), 0.0, 1.0)
		var sa: Array = a[1]
		var sb: Array = b[1]
		p.global_position = Vector3(sa[1], sa[2], sa[3]).lerp(Vector3(sb[1], sb[2], sb[3]), t)
		p.yaw = lerp_angle(sa[7], sb[7], t)
		p.pitch = lerpf(sa[8], sb[8], t)
		p.set_stance((sb if t > 0.5 else sa)[NetPlayer.S_STANCE])
		p.lean = lerpf(sa[NetPlayer.S_LEAN], sb[NetPlayer.S_LEAN], t)
		p.slide_left = sb[NetPlayer.S_SLIDE]
		p.alive = sb[NetPlayer.S_ALIVE] == 1
		p.hp = sb[NetPlayer.S_HP]
		# Which weapon they hold (and how far it is drawn), for their model.
		p.loadout.from_brief(sb[NetPlayer.S_WEAPON])
		# What they wear, and whether they are down or in the air.
		var gear: Array = sb[NetPlayer.S_ARMOR]
		p.armor = gear[0]
		p.helmet = gear[1]
		p.armor_level = gear[2]
		p.helmet_level = gear[3]
		p.knocked = sb[NetPlayer.S_KNOCK][0] == 1
		p.haven_left = float(sb[NetPlayer.S_KNOCK][2])
		var drop := NetPlayer.read_drop(sb[NetPlayer.S_CHUTE])
		p.in_plane = drop[0]
		p.chute = drop[1]
		p.freefall = drop[2]
		p.plane_run = drop[3]
		# A climb or a dive in progress (for the arms of their model).
		var v: Array = sb[NetPlayer.S_VAULT]
		p.vault_left = v[0] if v.size() == 6 else 0.0
		if v.size() == 6:
			p.vault_dive = v[4] == 1
			p.vault_total = v[5]


# --- Shared -----------------------------------------------------------------

## The whole of the range's own physics callback, for the cost probe (against the engine's step).
var physics_usec := 0
func _physics_process(_dt: float) -> void:
	if not _online():
		return
	var t_all := Time.get_ticks_usec()
	if net_conditions:
		_line_ticks += 1
		for held: Array in net_conditions.due(_line_ms()):
			if multiplayer.is_server():
				_take_input(held[0], held[1])
			else:
				_snapshot_in(held[0], held[1], held[2], held[3], held[4])
	if multiplayer.is_server():
		var t0 := Time.get_ticks_usec()
		_server_tick(_tick_dt())
		_step_bullets(_tick_dt())
		_uav_sweep(_tick_dt())
		_falcon_step(_tick_dt())
		_haboob_step(_tick_dt())
		_lights_step(_tick_dt())
		haven_play.step(_tick_dt())
		flock_play.step(_tick_dt())
		nightfall.step(_tick_dt())
		if is_server_only():
			trail_play.step(_tick_dt())
		_caravan_step(_tick_dt())
		_district_step(_tick_dt())
		var spent := Time.get_ticks_usec() - t0
		server_tick_usec += spent
		server_tick_worst_usec = maxi(server_tick_worst_usec, spent)
		if spent > 16000:
			server_ticks_over_16ms += 1
	elif status == "range.connected":
		var t1 := Time.get_ticks_usec()
		_falcon_client_step(_tick_dt())
		if haboob:
			haboob.t = maxf(_render_time - float(haboob.tick) * _tick_dt(), 0.0)
		if caravan:
			caravan.step(_tick_dt())
		_client_tick(_tick_dt())
		cost["client: tick"] = int(cost.get("client: tick", 0)) + Time.get_ticks_usec() - t1
	_camel_colliders()
	var t2 := Time.get_ticks_usec()
	_step_grenades(_tick_dt())
	cost["client: grenades"] = int(cost.get("client: grenades", 0)) + Time.get_ticks_usec() - t2
	if not _falcon_nodes.is_empty():
		_falcon_draw(_tick_dt())
	cost["client: physics ticks"] = int(cost.get("client: physics ticks", 0)) + 1
	physics_usec += Time.get_ticks_usec() - t_all


## The magazine's sounds as the reload goes (ReloadAnim, the same steps the first-person view
## shows): out, in with a click, and after an empty one the bolt run home. Nothing more is heard
## once it stops (a weapon switched or a sprint): timers set at its start kept going before.
var _rl_total := 0.0
var _rl_was := 0.0
var _rl_empty := false
func _reload_sounds() -> void:
	if _fx == null or local_player == null or not local_player.alive:
		return
	var w := local_player.weapon
	if w == null or w.data.reload_per_round or not w.is_reloading():
		_rl_total = 0.0
		return
	if _rl_total <= 0.0:
		_rl_empty = w.ammo == 0
		_rl_was = -0.001
		shout(local_player.peer_id, VoiceLines.RELOADING, local_player.global_position)
	_rl_total = maxf(_rl_total, w.reload_left)
	var t := 1.0 - w.reload_left / maxf(_rl_total, 0.01)
	for snd in ReloadAnim.sounds_between(_rl_was, t, _rl_empty):
		_fx.play_2d(snd, -3.0, 0.0, w.data.reload_pitch)
		Haptics.play(snd)
	_rl_was = t


## Another soldier reloading near us is heard where they stand (the magazine out, in, the bolt),
## and marked round the crosshair as a step is: a cue to push them. How far and how loud:
## data/weapons/handling_sounds.json. Client only, from the reload each soldier's state carries.
## id -> [reload time seen, progress last frame, from empty]
var _remote_rl := {}
## Remote reload sounds played (for tests): [id, sound].
var remote_reload_heard: Array = []
func _remote_reload_sounds() -> void:
	if _fx == null or local_player == null:
		return
	var cfg := WeaponCatalog.handling_sounds()
	var reach := float(cfg.get("remote_reload_reach", 22.0))
	var db := float(cfg.get("remote_reload_db", -7.0))
	var me := local_player.global_position
	for id in players:
		var p: NetPlayer = players[id]
		if p == local_player:
			continue
		# (The distance first: it rules out most of a big match before its weapon is looked at.)
		if p.global_position.distance_squared_to(me) > reach * reach or not p.alive:
			if not _remote_rl.is_empty():
				_remote_rl.erase(id)
			continue
		var w := p.weapon
		if w == null or w.data.reload_per_round or not w.is_reloading():
			_remote_rl.erase(id)
			continue
		var s: Array = _remote_rl.get(id, [])
		if s.is_empty():
			s = [w.reload_left, -0.001, w.ammo == 0]
			_remote_rl[id] = s
		s[0] = maxf(float(s[0]), w.reload_left)
		var t := 1.0 - w.reload_left / maxf(float(s[0]), 0.01)
		var hands := p.global_position + Vector3.UP * (0.5 if p.prone else (0.9 if p.crouching else 1.2))
		for snd in ReloadAnim.sounds_between(float(s[1]), t, bool(s[2])):
			_fx.play_3d(snd, hands, db, 0.04, w.data.reload_pitch)
			remote_reload_heard.append([id, snd])
			if remote_reload_heard.size() > 32:
				remote_reload_heard.pop_front()
			_heard(id, hands, 0, reach)
		s[1] = t


## The soldiers' shouts in the fight, in Arabic (VoiceLines; the owner, Nov 23): reloading, a frag
## thrown, hit, an enemy down. Each soldier in their own voice (VoiceLines.soldier by their id),
## heard from where they are, one's own as one's own voice; one shout a soldier every SHOUT_GAP ms
## at most. Client only, from what the client already sees (a reload, a grenade, a hit), nothing
## sent for it; no shout when its line has no recording.
const SHOUT_GAP := 3500
var _shout_at := {}
## Shouts heard (for tests): [id, key].
var shouts: Array = []
func shout(id: int, key: String, at: Vector3) -> bool:
	if is_server_only() or _fx == null:
		return false
	var now := Time.get_ticks_msec()
	if _shout_at.has(id) and now - int(_shout_at[id]) < SHOUT_GAP:
		return false
	_shout_at[id] = now
	var own := local_player != null and id == local_player.peer_id
	var heard := _fx.play_voice(VoiceLines.soldier(id), key, at + Vector3(0.0, 1.5, 0.0), own)
	if heard:
		shouts.append([id, key])
	return heard


## The others' reloads as they start (their weapon's state, as their hands show it).
var _reload_seen := {}
## (Looked at SHOUTS_EVERY seconds apart, not every frame: a reload lasts seconds, and going over
## all 60 players each frame was 0.23 ms of the frame here, a millisecond or so on a phone.)
const SHOUTS_EVERY := 0.1
var _shouts_wait := 0.0
func _others_shouts(dt := SHOUTS_EVERY) -> void:
	_shouts_wait -= dt
	if _shouts_wait > 0.0:
		return
	_shouts_wait = SHOUTS_EVERY
	for id: int in players:
		var p: NetPlayer = players[id]
		if p == local_player or p == null:
			continue
		var w := p.weapon if p.alive else null
		var r := w != null and w.is_reloading()
		if r and not bool(_reload_seen.get(id, false)):
			shout(id, VoiceLines.RELOADING, p.global_position)
		_reload_seen[id] = r


## An enemy down by our hand: we say so.
func _on_hit_for_shout(_head: bool, killed: bool) -> void:
	if killed and local_player:
		shout(local_player.peer_id, VoiceLines.KILL, local_player.global_position)


## Out of breath (NetPlayer.winded) or nearly so: the player hears their own hard breathing, a
## breath every BREATH_EVERY seconds, until the breath is back.
const BREATH_EVERY := 1.35
var _breath_t := 0.0
func _hard_breathing(dt: float) -> void:
	if _fx == null or local_player == null or not local_player.alive:
		return
	var short := local_player.winded or local_player.stamina < cfg.fight_stamina_shaky
	if not short:
		_breath_t = 0.0
		return
	_breath_t -= dt
	if _breath_t <= 0.0:
		_breath_t = BREATH_EVERY
		_fx.play_2d("breath_heavy_%d" % (randi() % 2 + 1), -6.0, 0.05)


## A wounded player hears their own heart: a beat that speeds up and loudens as health falls
## below AudioMix "heartbeat" hp_start (the same curve as the red edges of the view).
var _heart_t := 0.0
func _heartbeat(dt: float) -> void:
	if _fx == null or local_player == null:
		return
	var beat := AudioMix.heartbeat(local_player.hp, local_player.alive)
	if beat.is_empty() and local_player.alive:
		beat = AudioMix.tension_beat(AudioMix.tension(_tension_state()))
	if beat.is_empty():
		_heart_t = 0.0
		return
	_heart_t -= dt
	if _heart_t <= 0.0:
		_heart_t = float(beat["period"])
		_fx.play_2d("heartbeat", float(beat["db"]))


## After a blast close by: a ringing, and the world's sounds ducked, coming back over a few seconds
## (AudioMix "blast"). Presentation only.
var _deaf := 0.0
func _blast_deafness(dt: float) -> void:
	if _deaf <= 0.0 and AudioSetup.duck <= 0.0:
		return
	_deaf = maxf(_deaf - dt / maxf(AudioMix.num("blast", "duck_seconds", 2.5), 0.1), 0.0)
	AudioSetup.set_blast_duck(_deaf)


## An explosion `distance` m from the local player: the ringing (louder the closer) and the duck.
func _blast_rings(distance: float) -> void:
	var db := AudioMix.blast_ring_db(distance)
	if db == -INF or _fx == null:
		return
	_fx.play_2d("flash_ring", db)
	_deaf = maxf(_deaf, clampf(1.0 - distance / AudioMix.num("blast", "ring_radius", 14.0), 0.2, 1.0))
	AudioSetup.set_blast_duck(_deaf)


## What the bodies in the water sound like (SwimAudio, one per body): a splash going in and out, a
## stroke now and then, bubbles for a drowning player; our own are close and flat, the others'
## placed where they swim. The local player's ears muffle at the waterline (AudioSetup.set_underwater).
## Others' swimming is read from the water under them, as the server decides it (presentation only).
var _swimmers: Dictionary = {}
func _swim_sounds(dt: float) -> void:
	if _fx == null:
		return
	var cam := get_viewport().get_camera_3d()
	var hear := AudioMix.num("swim", "hear_distance", 28.0)
	for id in players:
		var p: NetPlayer = players[id]
		var local := p == local_player
		var wet := p.alive and not (p.in_plane or p.freefall or p.chute) and (p.swimming or (not local and p.water_at.is_valid() and bool(p.water_at.call(p.global_position.x, p.global_position.z))))
		var tracker: SwimAudio = _swimmers.get(id)
		if tracker == null:
			if not wet:
				continue
			tracker = SwimAudio.new()
			_swimmers[id] = tracker
		var speed := Vector2(p.velocity.x, p.velocity.z).length()
		var due := tracker.update(wet, local and p.drowning(), speed, dt)
		if local:
			if absf(AudioSetup.underwater - tracker.underwater) > 0.005 or (tracker.underwater == 0.0 and AudioSetup.underwater != 0.0):
				AudioSetup.set_underwater(tracker.underwater)
		elif not wet and not tracker.was_swimming and due.is_empty():
			_swimmers.erase(id)
		if not p.alive and not local:
			continue
		for sound in due:
			var db := SwimAudio.level_db(sound)
			if local:
				_fx.play_2d(sound, db, 0.05)
			elif cam and cam.global_position.distance_to(p.global_position) < hear:
				_fx.play_3d(sound, p.global_position, db, 0.05)


## The view under the surface of a city's raised water (CityMap.water_surface_at): the screen tinted
## deep blue-green, eased in and out. Presentation only (swimming is decided by the body).
var _water_tint_rect: ColorRect
var _water_tint_amount := 0.0
func _water_tint(dt: float) -> void:
	var city := map as CityMap
	var cam := get_viewport().get_camera_3d()
	if city == null or cam == null or is_server_only():
		return
	var under := city.water_surface_at(cam.global_position.x, cam.global_position.z) > cam.global_position.y
	_water_tint_amount = move_toward(_water_tint_amount, 1.0 if under else 0.0, dt * 6.0)
	if _water_tint_rect == null:
		if _water_tint_amount <= 0.0:
			return
		var layer := CanvasLayer.new()
		layer.layer = 0
		_water_tint_rect = ColorRect.new()
		_water_tint_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_water_tint_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_water_tint_rect)
		add_child(layer)
	_water_tint_rect.color = Color(0.02, 0.2, 0.24, 0.62 * _water_tint_amount)
	_water_tint_rect.visible = _water_tint_amount > 0.0


func _exit_tree() -> void:
	if app_pause:
		ProblemReport.forget()
	Outfits.city = ""
	AudioSetup.set_underwater(0.0)
	AudioSetup.set_blast_duck(0.0)
	haven_play.close()


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_lay_fallen()
	_heap_rescue(dt)
	_process_timed(dt)
	FrameCost.add("range", frame_t0)


func _process_timed(dt: float) -> void:
	if not _rockets_seen.is_empty():
		_fly_rockets(dt)
	if not is_server_only():
		_note_revivers()
		_others_shouts(dt)
		_pickups_look -= dt
		if _pickups_look <= 0.0:
			_pickups_look = 0.3
			_draw_near_pickups()
	if _online() and not multiplayer.is_server():
		var t3 := Time.get_ticks_usec()
		_interpolate_remotes(dt)
		cost["client: interpolate"] = int(cost.get("client: interpolate", 0)) + Time.get_ticks_usec() - t3
		cost["client: frames"] = int(cost.get("client: frames", 0)) + 1
	elif not is_server_only():
		# A host that plays (the phone's own match with its bots) draws the far ones as FarCrowd's
		# figures too: only clients did, so on the owner's phone every bot in sight was its full
		# body, kit and guns, 30 bots from the plane 168 draws of bodies alone (Dec 16).
		_far_figures()
	_show_plane()
	_show_case(dt)
	_clear_air(dt)
	if local_player:
		local_player.ride_anchor = plane_position() if local_player.in_plane and not plane.is_empty() else Vector3.INF
		# The plane's music aboard (a battle royale's ride), none once out (the fight is heard).
		if local_player.in_plane != _was_in_plane and not is_server_only():
			GameState.play_music("plane" if local_player.in_plane else "")
		if local_player.in_plane and not _was_in_plane and not plane.is_empty():
			var pv: Vector3 = plane[1]
			_look_yaw = atan2(-pv.x, -pv.z)
			_look_pitch = PLANE_LOOK_PITCH
		_was_in_plane = local_player.in_plane
	_step_free_look(dt)
	_hard_breathing(dt)
	_heartbeat(dt)
	_blast_deafness(dt)
	_swim_sounds(dt)
	_water_tint(dt)
	_reload_sounds()
	_remote_reload_sounds()
	_show_throw_arc()
	_death_cam(dt)
	_brief_cam(dt)
	if not is_server_only():
		haven_play.show(_look_yaw, _look_pitch)
		trail_play.step(dt)
		flock_play.show(dt)
		nightfall.show(dt)
		if radios() and (map as CityMap).radio_view and get_viewport().get_camera_3d():
			(map as CityMap).radio_view.step(get_viewport().get_camera_3d().global_position, _radio_live)
	_shells_falling()
	if _fx:
		var steps_t0 := Time.get_ticks_usec()
		_footsteps()
		_punches()
		FrameCost.add("range: steps", steps_t0)
	_face_after_spawn()
	if local_player:
		if local_player.alive and not _was_alive:
			_spawn_seen_at = Time.get_ticks_msec()
			# The lobby's loadout, on the first life (a combat operation's long guns are found).
			if not _loadout_applied:
				_loadout_applied = true
				if match_mode != "op" and Settings.loadout_primary in primary_choices() and Settings.loadout_primary != chosen_primary:
					choose_primary(Settings.loadout_primary)
		_was_alive = local_player.alive
	if tdm:
		var my_team := tdm.team_of(local_player.peer_id) if local_player else -1
		for id in players:
			var np := players[id] as NetPlayer
			np.set_side(side_seen(match_mode, my_team, tdm.team_of(id)))
			# A story's enemies are the mercenaries, in their own dark uniform.
			np.set_look(MERC_LOOK if match_mode == "story" and tdm.team_of(id) == 1 else -1)
			np.set_team(tdm.team_of(id))
	for t in _targets:
		var n: Node3D = t[4]
		if n:
			n.rotation.x = lerpf(n.rotation.x, -1.45 if n.get_meta("down", false) else 0.0, 1.0 - exp(-12.0 * dt))


## After a spawn (back alive, or moved far in one frame) our view turns to the middle of the map
## in a team match instead of whatever wall the last life ended facing, and in any match away from
## a wall close in front (open_facing).
func _face_after_spawn() -> void:
	var p := local_player
	if p == null:
		return
	var at := p.global_position if p.alive else Vector3.INF
	# Not on the way down, aboard or driving: falling free on the phone (13 fps) went over 4 m a
	# frame, was taken for a respawn, and turned the view back to the map's middle each time the
	# owner looked round (Oct 31: "the camera goes back to where it was").
	if p.in_plane or p.freefall or p.chute or p.in_vehicle != 0:
		_spawn_seen = at
		return
	# (Not on the shooting range: its targets stand close in front on purpose.)
	if tdm == null and not map is CityMap:
		return
	if p.alive and (_spawn_seen == Vector3.INF or at.distance_to(_spawn_seen) > 4.0):
		var to := Vector3(-at.x, 0.0, -at.z)
		var want := atan2(-to.x, -to.z) if tdm and to.length() > 1.0 else _look_yaw
		_look_yaw = open_facing(get_world_3d().direct_space_state, at + Vector3(0.0, 1.6, 0.0), want, [p.get_rid()])
		_look_pitch = 0.0
	_spawn_seen = at


## The way to face from `eye`: `want` (a yaw), unless something solid stands within FACE_CLEAR
## metres that way; then the open way nearest to it of FACE_WAYS round about, or the most open of
## them when none is (the owner's phone, Nov 24, Jeddah: a life began facing a wall a metre off).
const FACE_CLEAR := 12.0
const FACE_WAYS := 16
const FACE_LOOK := 40.0
static func open_facing(space: PhysicsDirectSpaceState3D, eye: Vector3, want: float, exclude: Array[RID] = []) -> float:
	var best := want
	var best_free := -1.0
	for k in FACE_WAYS:
		# (Nearest to `want` first: 0, +1, -1, +2, -2 ...)
		var step := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
		var yaw := want + TAU * step / FACE_WAYS
		var q := PhysicsRayQueryParameters3D.create(eye, eye + Vector3(-sin(yaw), 0.0, -cos(yaw)) * FACE_LOOK, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		var free := FACE_LOOK if hit.is_empty() else eye.distance_to(hit["position"])
		if free >= FACE_CLEAR:
			return wrapf(yaw, -PI, PI)
		if free > best_free:
			best_free = free
			best = yaw
	return wrapf(best, -PI, PI)


## A step sound each stride for everyone on the ground: sand or stone from the ground under
## them, quieter crouched or walking, louder sprinting; our own steps quieter still.
## Client: each player's punches heard (RangeFx.punch): a new one is the time left of a punch
## (Loadout.punch_left) gone up since the last frame; on a body in reach, its thump too.
var _punch_seen := {}
func _punches() -> void:
	for id in players:
		var p: NetPlayer = players[id]
		var left := p.loadout.punch_left if p.loadout.holstered and p.alive else 0.0
		var before: float = _punch_seen.get(id, 0.0)
		_punch_seen[id] = left
		if left <= before + 0.05:
			continue
		var eye := p.eye_position()
		var look := Hitscan.direction(p.yaw, p.pitch)
		var on := Vector3.INF
		for qid in players:
			var q: NetPlayer = players[qid]
			if q == p or not q.alive:
				continue
			var body := q.eye_position() - Vector3(0.0, 0.35 if q.stance() == 0 else 0.15, 0.0)
			if RangeFx.punch_lands(eye, look, body) and (not on.is_finite() or eye.distance_to(body) < eye.distance_to(on)):
				on = body
		_fx.punch(eye + look * 0.6, p == local_player, on)


## Others' steps and jumps are heard out to STEPS_HEARD's farthest (32 m sprinting) and their
## dust is a small puff: past STEP_FAR from the camera neither is played (each step was a ray for
## its ground, one for indoors, one through the walls and one for the dust's light, for every
## running bot on the map: 99 in an operation). A landing's thump and its cloud are bigger, out to
## LAND_FAR. Their strides are still counted, so a step comes on time once in reach.
const STEP_FAR := 45.0
const LAND_FAR := 90.0
func _footsteps() -> void:
	var cam := get_viewport().get_camera_3d()
	var ear := cam.global_position if cam else Vector3.INF
	for id in players:
		var p: NetPlayer = players[id]
		var pos := p.global_position
		var away := ear.distance_squared_to(pos) if ear.is_finite() and p != local_player else 0.0
		# [last place, distance since the last step, fastest fall since leaving the ground, on the
		# ground last frame]
		var s: Array = _strides.get_or_add(id, [pos, 0.0, 0.0, true])
		var moved := Vector2(pos.x - s[0].x, pos.z - s[0].z).length()
		s[0] = pos
		var was_down: bool = s[3]
		s[3] = p.grounded
		if p.alive and not p.grounded:
			# Pushing off in a jump (not walking off a ledge, nor a drop from the plane): the kit's rustle.
			if was_down and p.velocity.y > JUMP_HEARD_UP and moved <= 2.0 and away < STEP_FAR * STEP_FAR:
				_fx.jump(pos, -6.0 if p != local_player else -14.0)
			s[2] = maxf(s[2], -p.velocity.y)
			continue
		# Back on the ground after a jump, a drop or a dive: a thump and a cloud of sand.
		if p.alive and s[2] > LANDING_FALL and moved <= 2.0 and away < LAND_FAR * LAND_FAR:
			var land_on := _ground_name(pos)
			var own_db := 0.0 if p != local_player else -6.0
			_fx.step(pos, land_on, own_db, _indoors(pos))
			_fx.land(pos, s[2], own_db - 2.0)
			var land_dust := RangeFx.step_dust(land_on)
			if land_dust > 0.0:
				_fx.dust(pos, clampf(s[2] / 6.0, 0.8, 1.6) * (0.4 + 0.6 * land_dust), p.velocity, dust_light(pos))
		s[2] = 0.0
		if not p.alive or moved > 2.0:
			continue
		s[1] += moved
		var speed := Vector2(p.velocity.x, p.velocity.z).length()
		var stride := 0.7 + 0.08 * speed
		if s[1] < stride:
			continue
		s[1] -= stride
		if away > STEP_FAR * STEP_FAR:
			continue
		var on := _ground_name(pos)
		var indoor := _indoors(pos)
		if indoor and map is CityMap and (map as CityMap).on_rug(pos):
			on = "rug"
		# Running in sand kicks a little of it up (less on gravel, rock and grass, none on stone, road or in water).
		var kick := RangeFx.step_dust(on)
		if kick > 0.0 and speed > RUN_DUST_SPEED and not p.crouching and not p.prone:
			_fx.dust(pos, (0.75 if p.sprinting else 0.5) * kick, p.velocity * 0.5, dust_light(pos))
		var db := -14.0 if p.prone else (-8.0 if p.crouching else (2.0 if p.sprinting else -3.0))
		# Our own steps under the others': an enemy's are what matters to hear. (They sound 1.6 m
		# under the camera, well inside the steps' unit size, where the 3D voice boosts them.)
		if p == local_player:
			db -= 18.0
		else:
			_heard(id, pos, 0, float(STEPS_HEARD.get(db, 20.0)) * (RUG_HEARD if on == "rug" else 1.0))
		_fx.step(pos, on, db, indoor)


## An enemy's sound at `at` heard by the local player within `reach` metres: kept for the marks
## round the crosshair (direction only; never on the map).
func _heard(id: int, at: Vector3, kind: int, reach: float) -> void:
	var me := local_player
	if me == null or not me.alive or id == multiplayer.get_unique_id():
		return
	var mine := my_id()
	if tdm and not tdm.enemies(mine, id):
		return
	var d := Vector2(at.x - me.global_position.x, at.z - me.global_position.z).length()
	if d > reach or d < 1.5:
		return
	var was: Array = sound_marks.get(id, [])
	# A shot outranks steps heard in the same moment.
	if not was.is_empty() and int(was[2]) == 1 and kind == 0 and Time.get_ticks_msec() - int(was[0]) < 600:
		return
	sound_marks[id] = [Time.get_ticks_msec(), at, kind, clampf(1.15 - d / reach, 0.3, 1.0)]


## Inside a house (CityMap.indoors); only a city district has them.
func _indoors(pos: Vector3) -> bool:
	return map is CityMap and (map as CityMap).indoors(pos)


## How brightly sand thrown up at `pos` is lit: the sun's strength, much less where a wall or roof
## shades the spot from it.
func dust_light(pos: Vector3) -> float:
	if _sun == null or not _sun.visible:
		return 0.35
	var day := clampf(_sun.light_energy, 0.15, 1.0)
	var to_sun := _sun.global_basis.z
	var from := pos + Vector3(0, 0.4, 0)
	var shaded := not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + to_sun * 60.0, 1)).is_empty()
	return day * (0.5 if shaded else 1.0)


## What the ground under `pos` is for the ears and the dust: "metal" on a metal floor, "stone" on
## stone, else on ground tagged sand what the city's ground grid says (road, gravel, grass, rock,
## water, sand: the same query the movement rules use), "sand" elsewhere. One ray down.
func _ground_name(pos: Vector3) -> String:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -0.5, 0), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or not r["collider"]:
		return "sand"
	var surface: int = r["collider"].get_meta("surface", 1)
	if surface == RangeFx.Surface.METAL:
		return "metal"
	if surface == RangeFx.Surface.CONCRETE:
		return "stone"
	if surface == RangeFx.Surface.WOOD:
		return "wood"
	if surface == RangeFx.Surface.SAND and roads != null:
		return roads.surface_at(pos.x, pos.z)
	return "sand"


## True when the ground under `pos` is stone (not sand).
func _ground_hard(pos: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -0.5, 0), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return not r.is_empty() and r["collider"] and r["collider"].get_meta("surface", 1) in [RangeFx.Surface.CONCRETE, RangeFx.Surface.METAL, RangeFx.Surface.WOOD]


func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _tick_dt() -> float:
	return 1.0 / Engine.physics_ticks_per_second


## Free look (PUBG's eye button, Alt on the computer): while held, the view turns round without
## turning the player (in third person, aboard, falling and under the parachute, in a car); let
## go, it comes back in about a third of a second. At most FREE_LOOK_MOST round each way.
var free_look := Vector2.ZERO
const FREE_LOOK_MOST := Vector2(2.4, 1.0)


func _free_look_allowed() -> bool:
	var p := local_player
	return p != null and p.alive and (p.third_person or p.in_plane or p.freefall or p.chute or p.in_vehicle != 0)


func _free_look_held() -> bool:
	return (touch != null and touch.visible and touch.free_looking) or Input.is_key_pressed(KEY_ALT)


func _step_free_look(dt: float) -> void:
	if local_player == null:
		return
	if not (_free_look_held() and _free_look_allowed()):
		free_look = free_look.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * dt))
		if free_look.length() < 0.001:
			free_look = Vector2.ZERO
	free_look = free_look.clamp(-FREE_LOOK_MOST, FREE_LOOK_MOST)
	local_player.look_free = free_look


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("loadout_next") and local_player:
		var choices := primary_choices()
		choose_primary(choices[(choices.find(chosen_primary) + 1) % choices.size()])
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := Settings.mouse_sensitivity * 0.01
		if local_player:
			# Zoomed in, the same hand movement turns the view less (matches the FOV change).
			s *= lerpf(1.0, local_player.weapon.data.ads_fov_factor, local_player.weapon.ads)
		var d := Vector2(-event.relative.x * s, -event.relative.y * s * (-1.0 if Settings.invert_y else 1.0))
		# Alt held: free look (the view turns, the player does not).
		if Input.is_key_pressed(KEY_ALT) and _free_look_allowed():
			free_look += d
			return
		_look_yaw += d.x
		_look_pitch = clampf(_look_pitch + d.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)


## The side a soldier wears for this screen's player (SoldierModel.set_side): 1 a teammate's, -1 an
## enemy's, 0 none. In the combat operation an enemy wears none: there, being hard to see is the game.
static func side_seen(mode_now: String, mine: int, theirs: int) -> int:
	if mine < 0 or theirs < 0:
		return 0
	if mine == theirs:
		return 1
	return 0 if mode_now == "op" else -1


## Aim assist on touch (AimAssist, Settings.aim_assist): the nearest enemy to the crosshair that
## can be seen slows the look, and aiming down the sights draws the aim onto them. Returns the look
## to use; the pull turns _look_yaw and _look_pitch here.
var _assist_ads := false
var assist_target: NetPlayer = null
func _aim_assist(look: Vector2, ads: bool) -> Vector2:
	var began := ads and not _assist_ads
	_assist_ads = ads
	assist_target = null
	var lp := local_player
	if not Settings.aim_assist or lp == null or not lp.alive or lp.in_vehicle != 0 or lp.in_plane or lp.freefall or lp.chute:
		return look
	var me_id := lp.peer_id
	var eye := lp.eye_position()
	var best: NetPlayer = null
	var best_off := Vector2.INF
	var best_d := 0.0
	for id: int in players:
		var p: NetPlayer = players[id]
		if p == lp or not p.alive or (tdm and tdm.team_of(id) == tdm.team_of(me_id)):
			continue
		var to := p.global_position + Vector3(0.0, p.eye_height() - 0.35, 0.0) - eye
		var d := to.length()
		if d < 0.5 or d > AimAssist.REACH:
			continue
		var off := Vector2(wrapf(atan2(-to.x, -to.z) - _look_yaw, -PI, PI), atan2(to.y, Vector2(to.x, to.z).length()) - _look_pitch)
		if off.length() < maxf(2.0 * AimAssist.radius(d), AimAssist.SNAP_WITHIN) and off.length() < best_off.length():
			best = p
			best_off = off
			best_d = d
	if best == null:
		return look
	var chest := best.global_position + Vector3(0.0, best.eye_height() - 0.35, 0.0)
	var q := PhysicsRayQueryParameters3D.create(eye, chest)
	q.exclude = [lp.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var blocked: bool = not hit.is_empty() and hit["collider"] != best and not (hit["collider"] is Node and best.is_ancestor_of(hit["collider"]))
	if blocked or smoke_between(eye, chest):
		return look
	assist_target = best
	var pulled := AimAssist.pull(best_off, best_d, began, ads, _tick_dt())
	_look_yaw += pulled.x
	_look_pitch = clampf(_look_pitch + pulled.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
	return look * AimAssist.slow_factor(best_off.length(), best_d)


## True when the middle of the screen is on an enemy in sight (not a teammate), up to
## CROSSHAIR_REACH metres: the crosshair turns red then (RangeHud).
const CROSSHAIR_REACH := 300.0
func enemy_under_crosshair() -> bool:
	var lp := local_player
	if lp == null or not lp.alive or lp.camera == null:
		return false
	var from := lp.camera.global_position
	var to := from - lp.camera.global_basis.z * CROSSHAIR_REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [lp.get_rid()]
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit["collider"] is Node:
		return false
	var n: Node = hit["collider"]
	while n != null and not n is NetPlayer:
		n = n.get_parent()
	if n == null or n == lp or not (n as NetPlayer).alive:
		return false
	var id := (n as NetPlayer).peer_id
	if tdm and tdm.team_of(id) == tdm.team_of(lp.peer_id):
		return false
	return not smoke_between(from, hit["position"])


func _sample_input() -> NetInput:
	_follow_pickup()
	if input_source.is_valid():
		return input_source.call()
	var f := NetInput.new()
	if touch:
		if touch.visible:
			free_look += touch.take_free_look() if _free_look_allowed() else Vector2.ZERO
			touch.scoped = local_player != null and local_player.weapon.data.scope
			var look := touch.take_look()
			f.move = touch.move
			f.buttons = touch.buttons()
			f.buttons |= NetInput.SMOKE if touch.smoke else 0
			f.buttons |= NetInput.FLASH if touch.flash else 0
			f.buttons = auto_trigger(f.buttons) | NetInput.TOUCH
			look = _aim_assist(look, f.buttons & NetInput.AIM != 0)
			_look_yaw += look.x
			_look_pitch = clampf(_look_pitch + look.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		f.yaw = wrapf(_look_yaw, -PI, PI)
		f.pitch = _look_pitch
		return f
	var capturing := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# The click that captures the mouse (or closes the pause panel) is not a shot: the trigger
	# counts again only once it has been released.
	if capturing and not _was_capturing and Input.is_action_pressed("attack"):
		_hold_fire = true
	if not Input.is_action_pressed("attack"):
		_hold_fire = false
	_was_capturing = capturing
	if capturing:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_look_yaw -= look.x * Settings.stick_sensitivity * _tick_dt()
		_look_pitch = clampf(_look_pitch - look.y * Settings.stick_sensitivity * _tick_dt() * (-1.0 if Settings.invert_y else 1.0), -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		f.move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		# Through a scope the aim drifts with the breath; the sprint key held standing still holds it
		# (and is then not a sprint). Only this machine's look moves: the server takes it as any look.
		var lp := local_player
		var scoped := lp != null and lp.alive and lp.weapon.data.scope and lp.viewmodel != null and lp.viewmodel.aim_shown > RangeHud.SCOPE_IN
		var hold := scoped and f.move.length() < 0.1 and Input.is_action_pressed("sprint")
		var off := _breath.step(_tick_dt(), scoped, hold, 0.0)
		_look_yaw += off.x - _breath_off.x
		_look_pitch = clampf(_look_pitch + off.y - _breath_off.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		_breath_off = off
		breath_state = _breath.state()
		f.buttons |= NetInput.JUMP if Input.is_action_just_pressed("jump") else 0
		f.buttons |= NetInput.SPRINT if Input.is_action_pressed("sprint") and not hold else 0
		# Tactical sprint: Shift tapped twice within TAC_TAP_MS, held on the second.
		if Input.is_action_just_pressed("sprint"):
			var now := Time.get_ticks_msec()
			_tac_held = now - _sprint_tapped_at < TAC_TAP_MS
			_sprint_tapped_at = now
		if not Input.is_action_pressed("sprint"):
			_tac_held = false
		f.buttons |= NetInput.TAC_SPRINT if _tac_held else 0
		f.buttons |= NetInput.CROUCH if Input.is_action_pressed("crouch") else 0
		# Prone is a toggle (Z); crouching or jumping gets up from it.
		if Input.is_action_just_pressed("prone"):
			_prone_on = not _prone_on
		if Input.is_action_pressed("crouch") or Input.is_action_pressed("jump") or Input.is_action_pressed("sprint"):
			_prone_on = false
		f.buttons |= NetInput.PRONE if _prone_on else 0
		f.buttons |= NetInput.LEAN_LEFT if Input.is_action_pressed("lean_left") else 0
		f.buttons |= NetInput.LEAN_RIGHT if Input.is_action_pressed("lean_right") else 0
		f.buttons |= NetInput.WALK if Input.is_action_pressed("walk") else 0
		f.buttons |= NetInput.FIRE if Input.is_action_pressed("attack") and not _hold_fire else 0
		f.buttons |= NetInput.AIM if Input.is_action_pressed("aim") else 0
		f.buttons |= NetInput.RELOAD if Input.is_action_pressed("reload") else 0
		f.buttons |= NetInput.FIRE_MODE if Input.is_action_pressed("fire_mode") else 0
		f.buttons |= NetInput.HEAL if Input.is_action_pressed("heal") else 0
		f.buttons |= NetInput.BOOST if Input.is_action_pressed("boost") else 0
		f.buttons |= NetInput.FALCON if Input.is_action_pressed("falcon") else 0
		# 1 the first long gun, 2 the pistol, 3 the second long gun; the switch key goes round them.
		var carry2 := local_player != null and local_player.loadout.primary2 >= 0
		if Input.is_action_just_pressed("weapon_primary"):
			_weapon_slot = 0
		elif Input.is_action_just_pressed("weapon_secondary"):
			_weapon_slot = 1
		elif Input.is_action_just_pressed("weapon_third") and carry2:
			_weapon_slot = 2
		elif Input.is_action_just_pressed("weapon_switch"):
			_weapon_slot = {0: 2 if carry2 else 1, 2: 1, 1: 0}[_weapon_slot]
		if _weapon_slot == 2 and not carry2:
			_weapon_slot = 0
		# The weapon put away (the fists up) with its key; any weapon key draws one again.
		if Input.is_action_just_pressed("holster"):
			_holster_on = not _holster_on
		elif Input.is_action_just_pressed("weapon_primary") or Input.is_action_just_pressed("weapon_secondary") \
				or Input.is_action_just_pressed("weapon_third") or Input.is_action_just_pressed("weapon_switch"):
			_holster_on = false
		f.buttons |= NetInput.HOLSTER if _holster_on else 0
		f.buttons |= NetInput.SECONDARY if _weapon_slot == 1 else 0
		f.buttons |= NetInput.WEAPON2 if _weapon_slot == 2 else 0
		f.buttons |= NetInput.GRENADE if Input.is_action_pressed("grenade") else 0
		if Input.is_action_just_pressed("throwable"):
			_throw_choice = (_throw_choice + 1) % 3
		f.buttons |= NetInput.SMOKE if _throw_choice == GRENADE_SMOKE else 0
		f.buttons |= NetInput.FLASH if _throw_choice == GRENADE_FLASH else 0
		f.buttons |= NetInput.USE if Input.is_action_pressed("use") else 0
	f.yaw = wrapf(_look_yaw, -PI, PI)
	f.pitch = _look_pitch
	return f


# --- World ------------------------------------------------------------------

## Static geometry must be identical on every machine, or prediction will disagree with the server.
## A dedicated server builds only the colliders.
func _build_world() -> void:
	NimrModel.side_night = TimeOfDay.is_night(time_of_day)
	# Soldiers in "as issued" clothes wear this city's camouflage (Outfits.CITY_CAMO).
	Outfits.city = map_name
	if map_name == "town":
		var town := TownMap.new()
		town.name = "Map"
		add_child(town)
		town.build(is_server_only())
		map = town
		townsfolk = Townsfolk.new()
		townsfolk.name = "Townsfolk"
		add_child(townsfolk)
		var spots: Array[Vector3] = []
		spots.assign(town.waypoints)
		townsfolk.setup(mode != "client", not is_server_only(), spots, town.stall_spots, town.bench_spots, 99)
	elif map_name in CityMap.CITIES:
		# A real district of an Arab city from its map file (OpenStreetMap and building footprints).
		var district := CityMap.new()
		district.name = "Map"
		add_child(district)
		if match_mode == "op":
			district.area_half = CityMap.OP_HALF
		# (The pictures' tools look down on it in any match.)
		district.seen_from_air = match_mode == "op" or GameState.cli.has("spot-shots")
		if war_chapter > 0:
			district.landmark_index = WarCampaign.landmark_index(war_chapter)
		district.build(map_name, is_server_only())
		map = district
		district.building_falls.connect(_on_building_falls)
		district.heap_solid.connect(_on_heap_solid)
		# (A client joining a round under way: the buildings already down, from the server.)
		if mode == "client":
			_rpc_ask_fallen.rpc_id(1)
		# People in its streets, dressed as in that city, walking the street graph.
		townsfolk = Townsfolk.new()
		townsfolk.name = "Townsfolk"
		townsfolk.wardrobe = {"cairo": "cairo", "cairo_downtown": "cairo", "damascus": "levant", "amman": "levant", "baghdad": "levant", "tripoli": "levant", "algiers": "levant", "beirut": "levant", "khartoum": "cairo"}.get(map_name, "gulf")
		townsfolk.router = district.route
		add_child(townsfolk)
		var city_spots: Array[Vector3] = []
		city_spots.assign(district.waypoints)
		townsfolk.setup(mode != "client", not is_server_only(), city_spots, [], [], 99)
		townsfolk.shelters = district.shelters()
		townsfolk.clear_walk = district.clear_walk
		townsfolk.depth_at = district.inside_depth
		# (The lamps are the server's too: who stands in their light, which are out. Drawn with the light.)
		if is_server_only():
			nightfall.make_ready()
			district.set_night(TimeOfDay.is_night(time_of_day))
	else:
		_build_range()
	if not is_server_only():
		_build_lighting()
		# Tracers and muzzle light by how dark it is.
		if _fx:
			_fx.darkness = RangeFx.DARKNESS.get(time_of_day, 0.0)
		# Rain: the shaders' wet ground and walls, and the rain falling round the view (RainFx).
		TimeOfDay.apply_weather(time_of_day)
		if TimeOfDay.rain_of(time_of_day) > 0.0:
			rain = RainFx.new()
			rain.name = "Rain"
			rain.amount = TimeOfDay.rain_of(time_of_day)
			rain.night = TimeOfDay.is_night(time_of_day)
			rain.ambience = _fx.ambience if _fx else null
			add_child(rain)
		# A city at night: its lamps and some windows lit; the haze over its towers the fog's; on
		# a wet night the lamps' light on the streets.
		if map is CityMap:
			nightfall.make_ready()
			(map as CityMap).set_night(TimeOfDay.is_night(time_of_day))
			(map as CityMap).set_haze(_env, _sun)
			(map as CityMap).set_wet(TimeOfDay.wet_of(time_of_day), TimeOfDay.is_night(time_of_day))
		if not hit_confirmed.is_connected(_on_hit_for_shout):
			hit_confirmed.connect(_on_hit_for_shout)
		# Smoke from fires standing over the horizon (the owner's clips: a war is on round it).
		var dressing := WarDressing.new()
		dressing.name = "WarDressing"
		add_child(dressing)
		var reach := RangeMap.HALF
		if map is CityMap:
			var ph: Vector2 = (map as CityMap).play_half()
			reach = maxf(ph.x, ph.y)
		dressing.build(Vector3.ZERO, reach, GameState.wind_vector(), TimeOfDay.is_night(time_of_day), RangeFx.DARKNESS.get(time_of_day, 0.0))


func _build_range() -> void:
	var range_map := RangeMap.new()
	range_map.name = "Map"
	add_child(range_map)
	range_map.build(is_server_only())
	map = range_map
	# Raised platform with a ramp (target 3 stands on it). Its base reaches below the ground.
	var concrete := _pbr_material("concrete_wall_008", 3.0)
	_box(Vector3(0, 0.75, -30), Vector3(12, 3.5, 8), concrete)
	var ramp := _box(Vector3(0, 1.25, -22.5), Vector3(4, 0.4, 7.4), concrete)
	ramp.rotation.x = atan2(2.5, 7.0)
	for pos in TARGETS:
		_targets.append([pos, NetPlayer.MAX_HP, true, 0.0, null])
	if is_server_only():
		return
	for t in _targets:
		t[4] = _target_visual(t[0])


func _build_lighting() -> void:
	_sun = DirectionalLight3D.new()
	# More shadow resolution near the player; soft edges; less acne on the scanned rocks.
	_sun.directional_shadow_split_1 = 0.18
	_sun.directional_shadow_split_2 = 0.38
	_sun.directional_shadow_split_3 = 0.65
	_sun.shadow_blur = 1.3
	_sun.shadow_normal_bias = 1.4
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_sun)
	_env = TimeOfDay.environment(sky_preset(), _sun)
	var bounce := DirectionalLight3D.new()
	bounce.name = "Bounce"
	TimeOfDay.set_bounce(sky_preset(), _sun, bounce)
	add_child(bounce)
	_sky_node = WorldEnvironment.new()
	_sky_node.environment = _env
	add_child(_sky_node)


## The sun going down on a match that begins at sunset (Nightfall; docs/IDEAS.md 12; --wow-no-nightfall).
var nightfall := Nightfall.new(self)
var _sky_node: WorldEnvironment


## Server: the dusk begins, `at` seconds in; or (under 0) a new match begins at sunset again.
func tell_nightfall(at: float) -> void:
	_rpc_nightfall.rpc(at)
	_rpc_nightfall(at)


@rpc("authority", "call_remote", "reliable")
func _rpc_nightfall(at: float) -> void:
	if map is CityMap:
		nightfall.told(at)


## The sky and light of `time_of_day` in place of those there now, with all that goes by them, in the
## middle of a match.
func set_sky() -> void:
	var night := TimeOfDay.is_night(time_of_day)
	_env = TimeOfDay.environment(sky_preset(), _sun)
	_sky_node.environment = _env
	TimeOfDay.set_bounce(sky_preset(), _sun, get_node("Bounce"))
	TimeOfDay.apply_weather(time_of_day)
	_apply_graphics()
	NimrModel.side_night = night
	if _fx:
		_fx.darkness = RangeFx.DARKNESS.get(time_of_day, 0.0)
		if _fx.ambience:
			_fx.ambience.new_time()
	if map is CityMap:
		(map as CityMap).set_haze(_env, _sun)
		(map as CityMap).set_wet(TimeOfDay.wet_of(time_of_day), night)


## This phone's processor test (Settings.cpu_test_usec), 0 on a computer.
static func _phone_cpu() -> int:
	return Settings.cpu_test_usec if OS.has_feature("mobile") else 0


## Direction towards the sun of the current sky (tools/range_probe.gd aims the camera at it).
func sun_direction() -> Vector3:
	return TimeOfDay.panorama_direction(TimeOfDay.PRESETS[sky_preset()]["sun_uv"])


## The sky for the time of day here: a city's noon has no mountains on its horizon (the range's
## desert keeps them).
func sky_preset() -> String:
	return "noon_city" if time_of_day == "noon" and map_name in CityMap.CITIES else time_of_day


## Quality tiers (env/quality.gd): render scale, shadows, MSAA, glow, haze, LOD, view distance.
## The world's steps a second for a match in `mode` (Quality.PHONE_HOST_TICKS): a phone hosting on
## the low tier 30, and on any tier when its processor is slow (`cpu_usec`, Quality.slow_cpu); a
## client takes the host's own when welcomed; everyone else 60. `half` (perf_off "tick30") halves it
## anywhere, for measuring on one machine alone.
static func world_ticks(mode_now: String, phone: bool, tier: int, half: bool, cpu_usec := 0) -> int:
	if half:
		return 30
	if mode_now == "host" and phone:
		return Quality.phone_host_ticks(tier, cpu_usec)
	return 60


const CityHighProfile = preload("res://env/city_high.gd")
const UltraNight = preload("res://env/ultra_night.gd")


func _apply_graphics() -> void:
	if is_server_only() or not is_inside_tree() or _sun == null:
		return
	# (A phone's 3D resolution lowered while it runs slow, DynRes: from the tier's own in each match.)
	if not has_node("DynRes"):
		Quality.dyn_scale = 1.0
		var dyn := DynRes.new()
		dyn.name = "DynRes"
		add_child(dyn)
	# (A tier picked by hand, or automatic switched off, runs at the tier's own resolution: DynRes
	# no longer runs then, so a lowered scale would have stayed for the rest of the match.)
	if not Settings.auto_graphics:
		Quality.dyn_scale = 1.0
	Quality.apply(Settings.graphics, get_viewport(), _sun, _env, _haze, local_player.camera if local_player else null)
	if _env and map is CityMap:
		Grade.apply_riyadh(_env, map_name, sky_preset(), Settings.graphics)
	if map is CityMap and _env and Quality.is_phone():
		# (High's city look on a phone, and on "فائقة" too: its own tier on top of High's.)
		var high := Settings.graphics >= Quality.HIGH
		if high or _env.has_meta("city_base"):
			var district := map as CityMap
			CityHighProfile.apply(_env, _sun, sky_preset(), high)
			district.set_haze(_env, _sun)
			if TimeOfDay.is_night(time_of_day):
				var wetness := CityHighProfile.road_wet(time_of_day, TimeOfDay.wet_of(time_of_day), high)
				district.set_high_sheen(UltraNight.road_wet(Settings.graphics, sky_preset(), wetness), high)
	# The night on "فائقة": its haze, glow and damp streets (UltraNight; the other tiers as they were),
	# after High's city profile, which keeps its own base.
	UltraNight.apply(_env, Settings.graphics, sky_preset())
	if _env:
		Grade.give_room(_env, not _env.glow_enabled and not Quality.rich())
		if _air_k > 0.0:
			_air_fog[3] = _env.tonemap_exposure
	# (Not headless: tests and servers keep the engine's own catching up.)
	if DisplayServer.get_name() != "headless":
		Engine.max_physics_steps_per_frame = Quality.catch_up(Settings.graphics, _phone_cpu())
	# A city: seen to the city round it, the tier's distance its own buildings' full detail.
	if map is CityMap and local_player and local_player.camera:
		(map as CityMap).fit_view(local_player.camera)


func _box(pos: Vector3, size: Vector3, mat: Material, surface: int = RangeFx.Surface.CONCRETE) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.set_meta("surface", surface)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	if mat == null:
		return body
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	return body


## Steel silhouette on a stand, shaped like the player hitboxes; it tips back when knocked down.
func _target_visual(feet: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = feet
	add_child(pivot)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("c4692f")
	steel.metallic = 0.4
	steel.roughness = 0.55
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = Hitscan.BODY_RADIUS
	cap.height = Hitscan.BODY_TOP_STAND - Hitscan.BODY_BOTTOM + Hitscan.BODY_RADIUS * 2.0
	body.mesh = cap
	body.position.y = (Hitscan.BODY_TOP_STAND + Hitscan.BODY_BOTTOM) * 0.5
	body.scale.z = 0.35
	body.material_override = steel
	pivot.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = Hitscan.HEAD_RADIUS
	sph.height = Hitscan.HEAD_RADIUS * 2.0
	head.mesh = sph
	head.position.y = Hitscan.HEAD_STAND
	head.material_override = steel
	pivot.add_child(head)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.08, 0.4)
	base.mesh = bm
	base.position.y = 0.04
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("2b2b2b")
	base.material_override = dark
	add_child(base)
	base.global_position = feet + Vector3(0, 0.04, 0)
	return pivot


## Poly Haven PBR set (albedo, OpenGL normal, roughness), world-aligned so the scale is true on
## every surface. Null on a dedicated server, which has nothing to draw.
func _pbr_material(set_name: String, metres: float) -> StandardMaterial3D:
	if is_server_only():
		return null
	var path := "res://assets/textures/%s/%s_%%s_2k.jpg" % [set_name, set_name]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(MobileRes.pick(path % "diff"))
	m.normal_enabled = true
	m.normal_texture = load(MobileRes.pick(path % "nor_gl"))
	m.roughness_texture = load(MobileRes.pick(path % "rough"))
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


# --- Voice chat -----------------------------------------------------------------

## Voice chat (the owner: by voice, to the team and to everyone, as PUBG's). A client sends its
## microphone's packets up (send_voice); the server passes each only to those VoiceCodec.route
## says may hear it (its team, or everyone; not who muted the sender); each client plays what
## comes down (Voice). The server checks every packet and keeps each sender to VOICE_PER_SECOND.
const VOICE_PER_SECOND := 30
var voice: Voice
## Keyboard tactical sprint: the second tap of Shift within TAC_TAP_MS of the first, held.
const TAC_TAP_MS := 300
var _sprint_tapped_at := -10000
var _tac_held := false
## Where a city's streets are, for the ground's speed underfoot (built under the loading screen).
var roads: RoadGrid
## This machine's talking side (VoiceMic: push to talk, the microphone when turned on).
var voice_mic: VoiceMic
## Server: peer id -> [the second, packets in it]; peer id -> {peer ids they muted: true}.
var _voice_count := {}
var _voice_muted := {}


## This machine's player says `bytes` (VoiceCodec packet) on `channel` (VoiceCodec.TEAM / ALL).
func send_voice(channel: int, bytes: PackedByteArray) -> void:
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		_server_voice(multiplayer.get_unique_id(), channel, bytes)
	else:
		_rpc_voice_up.rpc_id(1, channel, bytes)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_voice_up(channel: Variant, bytes: Variant) -> void:
	if not multiplayer.is_server() or typeof(channel) != TYPE_INT or typeof(bytes) != TYPE_PACKED_BYTE_ARRAY:
		return
	_server_voice(multiplayer.get_remote_sender_id(), channel, bytes)


func _server_voice(sender: int, channel: int, bytes: PackedByteArray) -> void:
	if not players.has(sender) or not VoiceCodec.valid_packet(bytes):
		return
	var second := Time.get_ticks_msec() / 1000
	var count: Array = _voice_count.get(sender, [second, 0])
	if int(count[0]) != second:
		count = [second, 0]
	count[1] = int(count[1]) + 1
	_voice_count[sender] = count
	if int(count[1]) > VOICE_PER_SECOND:
		return
	# People only (bots have negative ids and no ears); their teams from the match, none outside one.
	var teams := {}
	for id: int in players:
		if id > 0:
			teams[id] = tdm.team_of(id) if tdm else -1
	for id: int in VoiceCodec.route(sender, channel, teams, _voice_muted, _squads):
		if id == multiplayer.get_unique_id():
			_voice_heard(sender, channel, bytes)
		else:
			_rpc_voice_down.rpc_id(id, sender, channel, bytes)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_voice_down(sender: int, channel: int, bytes: PackedByteArray) -> void:
	_voice_heard(sender, channel, bytes)


func _voice_heard(sender: int, channel: int, bytes: PackedByteArray) -> void:
	voice_received.emit(sender, channel, bytes)
	if voice:
		voice.play_packet(sender, bytes)


## This machine's player stops (or starts again) hearing `peer`: here at once, and the server no
## longer sends their voice.
func set_voice_muted(peer: int, muted: bool) -> void:
	if voice:
		voice.set_muted(peer, muted)
	if multiplayer.multiplayer_peer == null:
		return
	if multiplayer.is_server():
		_server_mute(multiplayer.get_unique_id(), peer, muted)
	else:
		_rpc_voice_mute.rpc_id(1, peer, muted)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_voice_mute(peer: Variant, muted: Variant) -> void:
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()) or typeof(peer) != TYPE_INT or typeof(muted) != TYPE_BOOL:
		return
	_server_mute(multiplayer.get_remote_sender_id(), peer, muted)


func _server_mute(by: int, peer: int, muted: bool) -> void:
	var set: Dictionary = _voice_muted.get(by, {})
	# (Only someone in the match: any number at all was kept, a list a client could grow for ever.)
	if muted and not players.has(peer):
		return
	if muted:
		set[peer] = true
	else:
		set.erase(peer)
	_voice_muted[by] = set


func is_voice_muted(peer: int) -> bool:
	return voice != null and voice.muted.has(peer)


## The other people (not the bots) in this match, by their number.
func other_people() -> Array:
	if multiplayer.multiplayer_peer == null:
		return []
	var me := my_id()
	var out: Array = players.keys().filter(func(id: int) -> bool: return id > 0 and id != me)
	out.sort()
	return out


## Server: the reports kept (ReportLog). On this machine: whom its player reported.
var reports := ReportLog.new()
var _reported := {}


## This machine's player reports `peer` (a ReportLog.REASONS): told to whoever runs the match, and
## silenced here.
func report_player(peer: int, reason: String) -> void:
	if multiplayer.multiplayer_peer == null or not peer in other_people() or _reported.has(peer):
		return
	_reported[peer] = true
	set_voice_muted(peer, true)
	if multiplayer.is_server():
		_server_report(my_id(), peer, reason)
	else:
		_rpc_report.rpc_id(1, peer, reason)


func has_reported(peer: int) -> bool:
	return _reported.has(peer)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_report(peer: Variant, reason: Variant) -> void:
	if not multiplayer.is_server() or not _call_allowed(multiplayer.get_remote_sender_id()) or typeof(peer) != TYPE_INT or typeof(reason) != TYPE_STRING:
		return
	_server_report(multiplayer.get_remote_sender_id(), peer, reason)


func _server_report(by: int, peer: int, reason: String) -> void:
	if not players.has(by) or not players.has(peer):
		return
	if reports.add(by, peer, reason, {"map": map_name, "match": match_mode}):
		print("[range:%s] report: player %d reported player %d (%s)" % [mode, by, peer, reason])


# --- The phone taking the player away (AppPause) ----------------------------------------------------

var app_pause: AppPause


## Whether this match can stop and wait for its player: it runs on this device, its doors are not
## open to friends (LanRoom), and nobody else is in it or on the way in.
func can_wait() -> bool:
	return mode == "host" and not lan and local_player != null and _peers.keys().all(func(id: int) -> bool: return id < 0 or id == my_id()) and other_people().is_empty()


## What is only written now and then, written now.
func keep_now() -> void:
	if _districts_kept:
		_districts_save()


## The match menu up, saying the match waited.
func show_waiting() -> void:
	if _hud:
		_hud.show_waiting()


# --- Daily and weekly challenges -------------------------------------------------------------------

## Fired on this machine when challenges are finished (ids), for the screen to say so.
signal challenges_finished(ids: Array)


## Server: something that counts towards challenges (Challenges.EVENTS) happened to person `id`
## (bots and nobody count for nothing). The fields every event carries are added here: the mode,
## the map, the light, whether a haboob blows and whether another person is on their team. The
## person's own machine counts it (GameState.challenge_event); a client never reports one.
func _challenge(id: int, kind: String, extra := {}) -> void:
	if id <= 0 or not players.has(id) or multiplayer.multiplayer_peer == null:
		return
	var ev := _challenge_event(id, kind, extra)
	if id == my_id():
		_take_challenge(ev)
	else:
		_rpc_challenge.rpc_id(id, ev)


## The event as sent: `kind`, the match's fields, then `extra` (weapon, distance, difficulty).
func _challenge_event(id: int, kind: String, extra := {}) -> Dictionary:
	var ev := {"kind": kind, "mode": match_mode, "map": map_name, "time": time_of_day,
		"haboob": haboob != null and not haboob.done(), "squad": _with_people(id)}
	ev.merge(extra, true)
	return ev


## Whether another person (not a bot) is on `id`'s team now (a challenge's "squad").
func _with_people(id: int) -> bool:
	if tdm == null or tdm.team_of(id) < 0:
		return false
	for other: int in players:
		if other > 0 and other != id and tdm.team_of(other) == tdm.team_of(id):
			return true
	return false


## A weapon id's kind in the catalog ("pistol", "sniper", ...; "" for a grenade, a car, the zone).
func _weapon_category(with: String) -> String:
	for d: WeaponData in weapon_datas:
		if d and d.id == with:
			return d.category
	return ""


@rpc("authority", "call_remote", "reliable")
func _rpc_challenge(ev: Variant) -> void:
	_take_challenge(Challenges.clean_event(ev))


func _take_challenge(ev: Dictionary) -> void:
	if ev.is_empty():
		return
	var done := GameState.challenge_event(ev)
	if not done.is_empty():
		challenges_finished.emit(done)


## A phone's talk button held (or let go): the voice goes to the squad, the team or everyone
## (VoiceMic.phone_channel). With voice chat off in Settings, it says where to turn it on.
func _touch_talk(held: bool) -> void:
	if voice_mic == null:
		return
	if held and not Settings.voice_mic:
		_hud.message(tr("voice.mic_off"))
		return
	var my_team: int = tdm.team_of(multiplayer.get_unique_id()) if tdm and multiplayer.multiplayer_peer != null else -1
	voice_mic.touch_talk(VoiceMic.phone_channel(not squad_mates.is_empty(), my_team >= 0) if held else -1)


## Whether another person (not a bot) is in this match to hear the voice. (--wow-touch-talk
## shows the talk button anyway, to try it with --wow-touch alone.)
func has_people_to_hear() -> bool:
	if GameState.cli.has("touch-talk"):
		return true
	if multiplayer.multiplayer_peer == null:
		return false
	var me := multiplayer.get_unique_id()
	for id: int in players:
		if id > 0 and id != me:
			return true
	return false


## Server: the wanted hunt's clock. A new match or round ends any hunt; in play, the wanted is
## shown every Bounty.PING_EVERY seconds (the enemy's bots near go to look) until they fall or last.
func _tick_bounty(dt: float, started: int) -> void:
	if started >= 0 or tdm.phase != TdmMatch.Phase.PLAYING:
		if bounty.wanted != 0:
			var was := bounty.wanted
			bounty.clear()
			_bounty_say("clear", was, Vector3.INF, 0)
		return
	var who := bounty.wanted
	var said := bounty.tick(dt)
	if said == "" or not players.has(who):
		return
	var at: Vector3 = (players[who] as NetPlayer).global_position
	if said == "ping":
		for bid: int in _bots:
			if tdm.enemies(bid, who):
				(_bots[bid] as BotBrain).hear_report(at, Bounty.HUNT_REACH)
	else:
		tdm.add_score(who, Bounty.SURVIVE_POINTS)
		_challenge(who, "bounty_survived")
	_bounty_say(said, who, at, 0)


## Server: tells everyone about the hunt ("new", "ping", "claimed", "survived" or "clear").
func _bounty_say(kind: String, id: int, at: Vector3, by: int) -> void:
	if multiplayer.multiplayer_peer == null:
		_rpc_bounty(kind, id, at, by, bounty.left)
	else:
		_rpc_bounty.rpc(kind, id, at, by, bounty.left)


@rpc("authority", "call_local", "reliable")
func _rpc_bounty(kind: String, id: int, at: Vector3, by: int, left: float) -> void:
	if kind == "new" or kind == "ping":
		wanted_id = id
		wanted_at = at
		wanted_seen = Time.get_ticks_msec()
		wanted_left = left
	else:
		wanted_id = 0
		wanted_at = Vector3.INF
	if _hud == null:
		return
	var me := my_id()
	var text := ""
	match kind:
		"new":
			text = tr("bounty.you") % roundi(left) if id == me else tr("bounty.new") % _hud._name_of(id)
		"ping":
			if id == me:
				text = tr("bounty.seen") % roundi(left)
		"claimed":
			if by == me:
				text = tr("bounty.you_claimed") % Bounty.CLAIM_POINTS
			elif by != 0:
				text = tr("bounty.claimed") % [_hud._name_of(by), _hud._name_of(id)]
			else:
				text = tr("bounty.down") % _hud._name_of(id)
		"survived":
			text = tr("bounty.you_survived") % Bounty.SURVIVE_POINTS if id == me else tr("bounty.survived") % _hud._name_of(id)
	if text != "":
		bounty_said.emit(text)


## What the HUD knows of the match's tension (AudioMix.tension): the hunt on this player, an
## operation's last few standing, a close team match's clock.
func _tension_state() -> Dictionary:
	if tdm == null or story:
		return {}
	var me := my_id()
	var up := alive_per_team()
	return {"playing": tdm.phase == TdmMatch.Phase.PLAYING, "wanted_me": wanted_id != 0 and wanted_id == me,
		"op": match_mode == "op", "standing": Array(up).reduce(func(a: int, b: int) -> int: return a + b, 0), "clock": tdm.clock,
		"gap": tdm.scores[0] - tdm.scores[1], "limit": tdm.limit()}


## Server, Case Run: a new case at the landmark when play starts; carried, dropped, brought home
## (a point for the side, CaseRun.RUN_POINTS for the runner) or back to the landmark after lying
## untouched; everyone told of each, and of the state once a second (a client joining late).
func _tick_case(dt: float, started: int) -> void:
	if match_mode != "case":
		return
	if started == TdmMatch.Phase.WARMUP:
		case_run = null
	if started == TdmMatch.Phase.PLAYING or (case_run == null and tdm.phase == TdmMatch.Phase.PLAYING):
		var homes: Array[Vector2] = []
		for side in 2:
			homes.append(_street_near(_side_middle(side)))
		# (On the open street point nearest the landmark: its middle can be inside it, as
		# Riyadh's, Al-Masmak, where nobody could reach it.)
		var at: Vector2 = landmark()["pos"]
		if map is CityMap:
			var from := _street_near(at)
			var mid := Vector3(from.x, 0.1, from.y)
			homes = CaseRun.fair_homes(mid, _bot_way(mid, Vector3(homes[0].x, 0.1, homes[0].y)), _bot_way(mid, Vector3(homes[1].x, 0.1, homes[1].y)))
		_case_first = at
		case_run = CaseRun.new(_street_near(at), homes[0], homes[1])
		_case_watch.clear()
		zone_starts = ZoneStarts.new()
		_case_say("new", 0)
	if case_run == null or tdm.phase != TdmMatch.Phase.PLAYING:
		return
	if map is CityMap:
		zone_starts.step(case_run.start, _team_points(0) + _team_points(1), _bot_way)
	var bodies: Array = []
	for id: int in players:
		var p: NetPlayer = players[id]
		bodies.append([id, tdm.team_of(id), p.global_position, p.alive and not p.knocked])
	var dropped_by := case_run.holder
	var ev := case_run.tick(dt, bodies)
	tdm.last_run = case_run.holds_time(tdm.team_of(case_run.holder), tdm.scores)
	if ev.has("home"):
		var who: int = ev["home"][0]
		var earned := PackedInt32Array([0, 0])
		earned[int(ev["home"][1])] = 1
		tdm.add_points(earned)
		case_run.start = _street_near(case_run.next_start(_case_first, tdm.scores))
		case_run.reset()
		tdm.add_score(who, CaseRun.RUN_POINTS)
		_case_say("home", who)
	elif ev.has("picked"):
		_case_say("picked", int(ev["picked"]))
	elif ev.has("dropped"):
		# (Whoever downed the carrier stopped the run.)
		var hit: Array = (players[dropped_by] as NetPlayer).get_meta("last_hit_by", [0]) if players.has(dropped_by) else [0]
		var by := int(hit[0])
		if by != 0 and players.has(by) and tdm.enemies(by, dropped_by):
			tdm.add_score(by, CaseRun.STOP_POINTS)
		_case_say("dropped", dropped_by)
	elif ev.has("back"):
		_case_say("back", 0)
	elif ev.has("ping"):
		# (The bots of the other side hear where the carrier is, as a shown wanted player.)
		for bid: int in _bots:
			if tdm.enemies(bid, case_run.holder):
				(_bots[bid] as BotBrain).hear_report(case_run.pos, 400.0)
	_case_sent -= dt
	if _case_sent <= 0.0:
		_case_sent = 1.0
		_case_say("", 0)


## Where a bot in Case Run goes: the case (lying anywhere), home (carrying it), beside the
## carrier (a teammate has it), at the carrier (an enemy has it). INF: nothing to do.
func _case_goal(id: int, body: NetPlayer) -> Vector3:
	if not body.alive or body.knocked:
		return Vector3.INF
	var team := tdm.team_of(id)
	if team < 0 or team > 1:
		return Vector3.INF
	if case_run.holder == id:
		var h: Vector2 = case_run.homes[team]
		return Vector3(h.x, 0.1, h.y)
	if case_run.holder != 0 and players.has(case_run.holder):
		var carrier: NetPlayer = players[case_run.holder]
		if tdm.enemies(id, case_run.holder):
			return _case_cut_off(carrier) if posmod(id, 2) == 0 else carrier.global_position
		# (Escorting: a few metres off the carrier, each bot to its own side.)
		var off := Vector3(cos(id * 1.7), 0.0, sin(id * 1.7)) * 5.0
		return carrier.global_position + off
	# (One of a side's four lies in wait on the other side's way home: with everyone after the case
	# itself, whoever got it first walked home unseen, a match in Baghdad without one fall.)
	if posmod(id, 4) == 0:
		return _case_ambush(1 - team)
	return case_run.pos


## Where the way from the case home is watched from, `team`'s way.
func _case_ambush(team: int) -> Vector3:
	var key := [team, case_run.start]
	if not _case_watch.has(key):
		var home: Vector2 = case_run.homes[team]
		var from := Vector3(case_run.start.x, 0.1, case_run.start.y)
		var to := Vector3(home.x, 0.1, home.y)
		_case_watch[key] = CaseRun.cut_off(from, _bot_way(from, to) if map is CityMap else [to])
	return _case_watch[key]


## Server: half of those after a carrier go for a place on the way to the carrier's home, made again
## every second.
var _case_cut := Vector3.INF
## Where this match's first case waited.
var _case_first := Vector2.ZERO
## [side, the case's place] -> where that side's way home is watched from.
var _case_watch := {}
var _case_cut_until := 0
func _case_cut_off(carrier: NetPlayer) -> Vector3:
	if _tick >= _case_cut_until or _case_cut == Vector3.INF:
		_case_cut_until = _tick + Engine.physics_ticks_per_second
		var home: Vector2 = case_run.homes[tdm.team_of(case_run.holder)]
		var to := Vector3(home.x, 0.1, home.y)
		_case_cut = CaseRun.cut_off(carrier.global_position, _bot_way(carrier.global_position, to) if map is CityMap else [to])
	return _case_cut


## The street point nearest `at` (itself where the map has none): the middle of a side's starts can
## fall inside a house, and the case carried there never came home (Riyadh, 90 s in hand, the mode
## probe, 2026-12-25).
func _street_near(at: Vector2) -> Vector2:
	var pts: PackedVector3Array = (map as CityMap).waypoints if map is CityMap else ((map as TownMap).waypoints if map is TownMap else PackedVector3Array())
	var best := at
	var best_d := INF
	for q in pts:
		var d := Vector2(q.x, q.z).distance_to(at)
		if d < best_d:
			best_d = d
			best = Vector2(q.x, q.z)
	return best


## Server: tells everyone the case's state and, with `kind`, what just happened ("new", "picked",
## "dropped", "home", "back"; "" only the state).
func _case_say(kind: String, who: int) -> void:
	var a := case_run.to_array()
	if multiplayer.multiplayer_peer == null:
		_rpc_case(a, kind, who)
	else:
		_rpc_case.rpc(a, kind, who)


@rpc("authority", "call_local", "unreliable_ordered")
func _rpc_case(a: Array, kind: String, who: int) -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		case_run = CaseRun.from_array(a)
	if kind == "" or _hud == null or tdm == null:
		return
	var me := my_id()
	var mine := tdm.team_of(me)
	var ours := who != 0 and tdm.team_of(who) == mine
	var text := ""
	match kind:
		"new":
			text = Loc.fmt("case.new", {"name": String(landmark().get(Settings.language, landmark().get("ar", "")))})
		"picked":
			text = tr("case.you_have") if who == me else (Loc.fmt("case.ours_has", {"name": _hud._name_of(who)}) if ours else tr("case.theirs_has"))
		"dropped":
			text = tr("case.dropped")
		"home":
			text = tr("case.home_ours") if ours else tr("case.home_theirs")
		"back":
			text = tr("case.back")
	if text != "":
		case_said.emit(text)


## Every side but a dedicated server: the case drawn where it is: on the ground, a locked case
## under a pillar of light seen over the roofs; carried, on the carrier's back (the light stays,
## shorter, so the carrier is seen coming).
func _show_case(dt: float) -> void:
	if is_server_only():
		return
	var on := case_run != null and match_mode == "case" and tdm != null and tdm.phase == TdmMatch.Phase.PLAYING
	if not on:
		if _case_node:
			_case_node.visible = false
		return
	if _case_node == null:
		_case_node = CaseModel.build()
		add_child(_case_node)
	_case_node.visible = true
	var at := case_run.pos
	var carried := case_run.holder != 0 and players.has(case_run.holder)
	if carried:
		var c: NetPlayer = players[case_run.holder]
		at = c.global_position + c.global_transform.basis.z * 0.35 + Vector3.UP * 1.25
		_case_node.global_position = at
		_case_node.global_rotation = c.global_rotation
	else:
		_case_node.global_position = _case_node.global_position.lerp(at, minf(dt * 12.0, 1.0)) if _case_node.global_position.distance_to(at) < 3.0 else at
		_case_node.rotation.y += dt * 0.8
	CaseModel.set_beam(_case_node, 14.0 if carried else 60.0)
	# Your own carry stays out of your own first-person view, its light too (you'd stand inside it);
	# the banner and the minimap say you have it.
	if carried and case_run.holder == my_id():
		_case_node.visible = false


# --- The shelling's collapses ---------------------------------------------------

## Server: a red zone's shell burst at `at` (on a roof, or on the ground): the building under it
## comes down at its first or second (FALL_TALL), RED_FALLS_MOST a red zone.
func _shell_on_building(at: Vector3) -> void:
	var city := map as CityMap
	if city == null or _red_falls >= RED_FALLS_MOST:
		return
	var id := city.fall_at(Vector2(at.x, at.z))
	if id < 0 or at.y < 1.0:
		return
	_fall_hits[id] = int(_fall_hits.get(id, 0)) + 1
	if int(_fall_hits[id]) >= (2 if float(city.falls[id][1]) > FALL_TALL else 1):
		_red_falls += 1
		bring_down(id)


## Server: building `id` (CityMap.falls) brought down, every side seeing it fall; whoever is in it
## hurt (FALL_HURT), and lifted onto its heap when it lies there.
func bring_down(id: int) -> void:
	var city := map as CityMap
	if city == null or id < 0 or id >= city.falls.size() or city.fallen.has(id) or city._falling.has(id):
		return
	var lean := randf() * TAU
	_rpc_collapse.rpc(id, lean, 0.0)
	city.collapse(id, lean)
	_fall_hits.erase(id)
	print("[range:%s] building %d (%.0f m) brought down at %s" % [mode, id, float(city.falls[id][1]), city.falls[id][4]])
	for pid in players:
		var v: NetPlayer = players[pid]
		if v.alive and city.inside_fall(id, v.global_position):
			_damage(ZONE_KILLER, null, v, FALL_HURT, false, "")


## Server: a building's heap is solid now: whoever stands in it is put on top of it.
func _on_heap_solid(id: int) -> void:
	var city := map as CityMap
	if city == null or not multiplayer.is_server():
		return
	for pid in players:
		var v: NetPlayer = players[pid]
		# (Anyone the heap's spill reaches, not only who was inside its walls: lifted over it, it
		# drops onto the slope where it stood.)
		if v.alive and (city.inside_fall(id, v.global_position) or city.heap_under(id, v.global_position)):
			v.global_position.y = maxf(v.global_position.y, city.heap_top(id) + 0.3)


@rpc("authority", "call_remote", "reliable")
func _rpc_collapse(id: int, lean: float, already: float) -> void:
	var city := map as CityMap
	if city == null:
		return
	# (One already lying there, as a player joining late gets them all at once: laid one a frame,
	# _lay_fallen. Fourteen at once froze a joining client 2.4 s on the cloud machine, QA Dec 20.)
	if already >= CityMap.FALL_SECS:
		_fallen_to_lay.append([id, lean])
		return
	city.collapse(id, lean, already)


## Server, once a second while heaps lie: anyone under the ground in a heap's outline (pushed
## through it, as a bot inside a house as it came down was, QA Dec 20) is put back on top of it.
var _rescue_t := 0.0
func _heap_rescue(dt: float) -> void:
	var city := map as CityMap
	if city == null or city.fallen.is_empty() or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	_rescue_t += dt
	if _rescue_t < 1.0:
		return
	_rescue_t = 0.0
	for pid in players:
		var v: NetPlayer = players[pid]
		if not v.alive or v.global_position.y > -0.4:
			continue
		var id := city.heap_at(Vector2(v.global_position.x, v.global_position.z))
		if id >= 0:
			v.global_position.y = city.heap_top(id) + 0.3
			v.velocity = Vector3.ZERO


## Where a bot under its chute steers: the street point (on the ground) nearest when it first finds
## itself over a building, kept till it lands; Vector3.INF over open ground, where it steers as it
## would.
const CHUTE_STREET_REACH := 90.0
func _chute_street(body: NetPlayer) -> Vector3:
	if body.has_meta("chute_to"):
		var kept: Vector3 = body.get_meta("chute_to")
		if Vector2(kept.x - body.global_position.x, kept.z - body.global_position.z).length() > 1.5:
			return kept
		return Vector3.INF
	var city := map as CityMap
	if city == null:
		return Vector3.INF
	var at := body.global_position
	if not city._in_building(Vector2(at.x, at.z)):
		return Vector3.INF
	var best := Vector3.INF
	var best_d := CHUTE_STREET_REACH
	for w: Vector3 in city.waypoints:
		if w.y > 1.0:
			continue
		var d := Vector2(w.x - at.x, w.z - at.z).length()
		if d < best_d and not city._in_building(Vector2(w.x, w.z)):
			best_d = d
			best = w
	if best != Vector3.INF:
		body.set_meta("chute_to", best)
	return best


## The buildings a late joiner is told lie fallen, still to lay ([id, lean]): one a frame.
var _fallen_to_lay: Array = []
func _lay_fallen() -> void:
	if _fallen_to_lay.is_empty():
		return
	var city := map as CityMap
	var next: Array = _fallen_to_lay.pop_front()
	if city:
		city.collapse(int(next[0]), float(next[1]), CityMap.FALL_SECS)


## Server: a client has built its map: the buildings already down (lying there) or coming down.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_ask_fallen() -> void:
	var from := multiplayer.get_remote_sender_id()
	var city := map as CityMap
	if not multiplayer.is_server() or city == null or not _call_allowed(from):
		return
	for id: int in city.fallen:
		_rpc_collapse.rpc_id(from, id, 0.0, CityMap.FALL_SECS)
	for id: int in city._falling:
		_rpc_collapse.rpc_id(from, id, float(city._falling[id][1]), float(city._falling[id][0]))


@rpc("authority", "call_remote", "reliable")
func _rpc_raise_all() -> void:
	_raise_all()


func _raise_all() -> void:
	_fallen_to_lay.clear()
	if map is CityMap:
		(map as CityMap).raise_all()


## Every side: a building starts to come down: its dust and rumble (not for one seen already down).
func _on_building_falls(id: int, centre: Vector3, height: float) -> void:
	var city := map as CityMap
	if city == null or not city._falling.has(id) or float(city._falling[id][0]) >= CityMap.FALL_SECS or city.falls[id][7]:
		return
	if _fx:
		var poly: PackedVector2Array = city.falls[id][0]
		var r := 0.0
		for p in poly:
			r = maxf(r, p.distance_to(Vector2(centre.x, centre.z)))
		_fx.collapse_dust(centre, r, height)
