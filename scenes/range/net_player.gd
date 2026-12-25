class_name NetPlayer
extends CharacterBody3D
## A player body in the online range. On the server it is simulated from the owner's input
## frames. On the owning client it runs the same simulation ahead of the server (prediction) and
## is corrected by snapshots. Other clients only interpolate it between snapshots.

const HEIGHT := 1.8
const RADIUS := 0.35
const EYE_STAND := 1.62
const EYE_CROUCH := 1.1
const EYE_PRONE := 0.42
## Prone, the eye sits ahead of the body centre, where the head lies.
const PRONE_EYE_AHEAD := 0.6
## Others' shots seen in third person: this much of the weapon's own kick back (m) and up (its kick_rot).
const TP_KICK_BACK := 0.7
const TP_KICK_ROT := 0.6
## Where the left hand goes down on the ground going prone (from the feet, facing -Z; metres).
const PRONE_HAND := Vector3(-0.18, 0.04, -0.75)
## Players block the world but not each other for now; bullets use Hitscan, not physics.
const LAYER_PLAYERS := 2
## 80 + 4 x Endurance; range players have the default Endurance 5 (PROJECT_NOTES.md section 4).
const MAX_HP := 100.0

## Snapshot layout: [id, px, py, pz, vx, vy, vz, yaw, pitch, grounded, stance, hp, alive, loadout,
## slide_left, lean, vault [left, from, to, peak, dive, total] or [], [armour, helmet], chute,
## [knocked, revive], ack]
## Third person: where the camera sits from the eyes (right, up, back), in the view's frame.
## (Further back, higher and more to the side since Nov 16: at (0.55, 0.25, 2.5) the soldier filled
## the bottom middle of the owner's phone, the legs under the screen's edge and the weapon bar;
## now the whole body shows left of the middle, as the phone shooters frame it.)
## (Still cut at the hips in the phone's pictures at (0.7, 0.35, 3.4): on its wide screen the view
## is only some 47 degrees tall. Further back again, a little lower, and the view a tenth wider in
## third person, TPP_FOV, so the feet are in it.)
const TPP_OFFSET := Vector3(0.75, 0.28, 4.0)
const TPP_FOV := 1.1
## Radians up the third-person camera's spot follows the look (see _place_tpp_camera).
const TPP_UP_SWING := 0.2
## Third person crouched: the camera this much higher at a full crouch (see tpp_lift). At TPP_OFFSET
## alone, 0.28 m over the crouched eyes, the line to the head crossed the pack's top (the second
## and the biggest pack, tools/tpp_crouch_probe.gd); with it the face shows over the first two
## packs and the helmet over the third, still and walking.
const TPP_CROUCH_LIFT := 0.18


## How much higher than TPP_OFFSET the third-person camera sits at `crouch` (0 standing, 1 down).
static func tpp_lift(crouch: float) -> float:
	return TPP_CROUCH_LIFT * clampf(crouch, 0.0, 1.0)
## How far the knees are drawn up in a jump, as a share of the crouch (seen from outside).
const JUMP_TUCK := 0.5
## ... and the legs long again at this many m/s up or down.
const JUMP_LONG_AT := 4.5
## The body tips forward going up and back coming down, this much at 6 m/s (radians).
const JUMP_PITCH := 0.1
var _jump_pitch := 0.0


## How far the knees are drawn up in the air moving at `vy` m/s up (down negative): most over the
## top of the jump, a fifth of that leaving the ground or falling fast.
static func jump_tuck(vy: float) -> float:
	return JUMP_TUCK * lerpf(1.0, 0.2, smoothstep(0.8, JUMP_LONG_AT, absf(vy)))
## How far the body leans forward at a full sprint, seen from outside (radians: about 9 degrees).
const RUN_LEAN := 0.16
var _run_lean := 0.0
const S_STANCE := 10
const S_HP := 11
const S_ALIVE := 12
const S_WEAPON := 13
const S_SLIDE := 14
const S_LEAN := 15
const S_VAULT := 16
const S_ARMOR := 17
const S_CHUTE := 18
const S_KNOCK := 19
const S_TAC := 20
const S_ACK := 21
## Tactical sprint (Call of Duty's): TAC_SPEED times the sprint for TAC_TIME seconds, then
## TAC_REST seconds before the next.
const TAC_SPEED := 1.25
const TAC_TIME := 3.0
const TAC_REST := 6.0
## Injured, walking: the head drops this much (metres) on the hurt leg's step and leans to it.
const LIMP_DIP := 0.05
const LIMP_ROLL := 0.035
## The same seen from outside: the body's dip (metres) and lean (radians) on the hurt leg's step,
## and the length of a stride (two steps, metres).
const LIMP_BODY_DIP := 0.06
const LIMP_BODY_ROLL := 0.07
const LIMP_STRIDE := 1.6
## Under a parachute (a combat operation's drop): falling speed, and the speed steered across.
## (The drop slowed on Oct 31, the owner: "the coming down is very fast": 5.5 → 3.5 m/s under the
## parachute, the free fall 22-48 → 12-30, the parachute opening at 80 m, not 55; from the plane to
## the ground about 21-38 s, from 15-18.)
const CHUTE_FALL := 3.5
const CHUTE_SPEED := 7.0
## The view through a vault: down to the hands (radians) at its middle, and rolled to the side.
const VAULT_HEAD_DOWN := 0.14
const VAULT_HEAD_ROLL := 0.07
## Under the parachute with the stick forward (full) and back: coming down faster, and slower.
const CHUTE_FALL_FAST := 7.0
const CHUTE_FALL_SLOW := 2.4
## The flare (how a square canopy is landed, PUBG's and a real one's): from FLARE_HEIGHT metres over
## whatever is below, both brakes pulled, the canopy pitches back (FLARE_PITCH radians) and turns
## its speed into lift: the feet touch at FLARE_SINK m/s down and FLARE_ACROSS of the speed across,
## not at the full 3.5-7 m/s (the owner, Nov 27: the parachute landing must look right). The sink
## eases out at FLARE_BRAKE m/s².
const FLARE_HEIGHT := 5.0
const FLARE_SINK := 1.0
const FLARE_ACROSS := 0.45
const FLARE_BRAKE := 14.0
const FLARE_PITCH := 0.35
## Steering under the canopy, as drawn: the line on the side of the turn pulled down (SoldierModel
## .STEER_PULL) and the canopy banked into it (CANOPY_BANK radians at a full pull), from the body's
## own drift sideways (at CHUTE_SPEED a full pull) and its turning (STEER_TURN_RATE rad/s a full
## pull), so every peer draws it from what it sees (until Nov 27 the hands stayed up, the canopy
## level, whichever way it went).
const CANOPY_BANK := 0.22
## Where the canopy turns about (pitch, bank): where its lines meet over the shoulders (ChuteModel
## .RISERS, feet at 0).
const CANOPY_PIVOT := Vector3(0.0, 1.55, 0.0)
## In a turn under the canopy the body swings out on its lines: rolled into the turn about the
## risers, BODY_SWING radians at a full pull (canopy and body bank together; until Nov 27 the body
## hung plumb under a banked canopy).
const BODY_SWING := 0.22
const STEER_TURN_RATE := 1.2
## Before it opens, the free fall (PUBG's): looking level it glides across fast and falls slower;
## looking down it dives (m/s, from level to FALL_DIVE_PITCH down). The parachute opens by itself
## CHUTE_OPEN metres over whatever is below, or on JUMP once below CHUTE_EARLIEST over it.
const FALL_SLOW := 12.0
const FALL_FAST := 30.0
const FALL_GLIDE := 24.0
const FALL_GLIDE_DIVING := 10.0
const FALL_DIVE_PITCH := 1.2
const CHUTE_OPEN := 80.0
const CHUTE_EARLIEST := 170.0
## An armour vest: the share of each hit it takes off while it lasts, and what each hit costs it
## (out of 100), as in PROJECT_NOTES.md (vest -35% damage, losing condition per hit).
const VEST_SHARE := 0.35
const VEST_WEAR := 12.0
## Vests and helmets come in three levels (the owner: "from the weakest to the strongest", as
## PUBG's): index 0 for level 1. Level 2 is the vest and helmet above (VEST_SHARE, HELMET_SHARE).
const VEST_SHARES := [0.25, 0.35, 0.5]
const VEST_WEARS := [15.0, 12.0, 9.0]
const HELMET_SHARES := [0.2, 0.3, 0.45]
const HELMET_WEARS := [30.0, 25.0, 18.0]
const GEAR_LEVELS := 3


## The level whose numbers a vest or helmet of `level` uses: 1..3, anything else the standard
## one, 2 (gear from before the levels; Wow::Armour::LevelOf in the Unreal rules).
static func level_of(level: int) -> int:
	return level if level >= 1 and level <= GEAR_LEVELS else 2
## A helmet (PUBG): the share of a headshot it takes off while it lasts, and what each one costs
## it (out of 100): four headshots wear one out.
const HELMET_SHARE := 0.3
const HELMET_WEAR := 25.0
## A weapon stays raised this long after a shot before it comes down to the low ready.
const RAISED_FOR_MS := 1600

var peer_id: int = 0
var cfg: BalanceConfig
## The rifle and the pistol; `weapon` is the one in the hands.
var loadout: Loadout
var weapon: WeaponSim:
	get:
		return loadout.current() if loadout else null
## True on the client that controls this body (it owns the camera).
var is_local := false
var yaw: float = 0.0
var pitch: float = 0.0
var crouching := false
var prone := false
var sprinting := false
## Seconds of slide left (0: not sliding).
var slide_left := 0.0
## -1 (left) .. 1 (right).
var lean := 0.0
## Seconds of vault left, and where it goes from and to.
var vault_left := 0.0
var vault_from := Vector3.ZERO
var vault_to := Vector3.ZERO
## How high the path rises above the straight line (a small bump over a vault; over the sill for
## a window), and whether it is a dive through a window (body level, eye low).
var vault_peak := 0.12
var vault_dive := false
## Seconds the whole vault, climb or dive takes.
var vault_total := FpsMovement.VAULT_TIME
## Floor state from the last simulated step, kept separately so a snapshot can restore it.
var grounded := true
var hp := MAX_HP
## The armour vest's condition (0: none worn), out of 100.
var armor := 0.0
## The helmet's condition (0: none).
var helmet := 0.0
## Their levels (1..GEAR_LEVELS; 0: none worn).
var armor_level := 0
var helmet_level := 0
## The body shows the helmet, vest and backpack worn by their levels (a combat operation: the
## session sets it); otherwise its full kit as drawn.
var show_kit := false
## Plays a sound at a place (the session's 3D sounds), for what others are heard doing.
var on_sound := Callable()
var _heard_kind := ""
## A hurt or broken leg (a hard landing, a bullet in the leg): a limp, slower (BalanceConfig.
## wound_leg_speed), until a first-aid kit mends it. The server's; sent in the snapshot.
var leg_wound := false
## Health lost a second to an open wound (0: none): BalanceConfig.bleed_*. The server's; sent.
var bleed_rate := 0.0
## A hurt arm: the aim shakes (BalanceConfig.wound_arm_aim) until a first-aid kit mends it. Sent.
var arm_wound := false
## The speed (m/s down) it landed at in the last simulated step, 0 when it did not land (the server
## reads it for a fall's damage).
var landed_at := 0.0
## The speed of its last landing, kept (landed_at lasts one step: a test reading it once a frame
## missed it when frames came slower than steps, and the 10 m drop's check failed under load).
var last_landing := 0.0
## Coming down under a parachute (until the feet touch something).
var chute := false
## Falling free out of the plane, before the parachute opens.
var freefall := false
## Driving a car (its id; 0 on foot) and the car (for the camera behind it).
var in_vehicle := 0
var vehicle_node: Node3D
## Seated in a car, the model is lowered by this so its pelvis is on the seat (SoldierModel's
## seated clips sit about this high).
const SEAT_DROP := 0.72
## Which seat (0 drives).
var seat := 0
## Riding the plane over a combat operation's area (PUBG's start): carried along at its velocity,
## unseen; JUMP leaves it under a parachute.
## A guest under someone's roof (Havens): seconds of the stay left, nothing can reach him; the
## server ends it (a client's own count stops just short of the end).
var haven_left := 0.0
var in_plane := false
## Aboard: where the plane is (set by the session each frame for the local player; INF elsewhere).
var ride_anchor := Vector3.INF
## Aboard, seen from inside the hold (PlaneHold): the plane's transform as drawn, set by the
## session each frame for the local player, and whether the hold is shown.
var hold_frame := Transform3D()
var hold_on := false
## Where the eye sits in the hold (plane-local): standing at its front, looking aft down the seats
## to the ramp.
const HOLD_EYE := Vector3(0.0, -2.85, -10.2)
## Free look (PUBG's eye): the view turned this far (x yaw, y pitch, radians) from where the player
## faces, without turning the player; set by the Range for the local player.
var look_free := Vector2.ZERO
## How far from the plane its watching camera sits.
const PLANE_VIEW := 46.0
## How much of the plane's speed is kept on jumping out.
const PLANE_CARRY := 0.25
## Out of the door: a small leap up and out first (m/s), and how long the jump is shown (the body
## upright at the ramp's edge tipping into the dive, the camera drawn back to show it and the
## plane flying on).
const EXIT_LEAP := 2.2
const EXIT_SHOW := 1.6
var _exit_seen := 0.0
var _was_aboard := false
## Aboard, the run down the hold to the jump (PUBG's ride as the owner asked, Dec 14: "the player
## runs and jumps"): seconds run so far (0 seated in the hold), out at PLANE_RUN at the ramp's lip.
## In the plane's own frame (nose to -Z: PlaneModel) the body goes from RUN_FROM, by the seats, to
## RUN_TO, the end of the ramp let down. JUMP starts it only once the ramp is down (`ramp_down`,
## set by the session from the plane's time); the session starts it for bots and for anyone still
## aboard at the last point.
const PLANE_RUN := 1.1
const RUN_FROM := Vector3(0.0, -4.55, -1.0)
const RUN_TO := Vector3(0.0, -4.55, 8.6)
var plane_run := 0.0
var ramp_down := true


## Where a rider is in the plane's frame `run` seconds into their run (0: seated).
static func plane_spot(run: float) -> Vector3:
	return RUN_FROM.lerp(RUN_TO, ease(clampf(run / PLANE_RUN, 0.0, 1.0), 1.4))


## The drop's state as sent: 0 on the ground, 1 under the canopy, 3 falling free, and aboard
## 2 + 0.9 x the share of the run down the hold done (2 seated).
func drop_code() -> float:
	if in_plane:
		return 2.0 + 0.9 * clampf(plane_run / PLANE_RUN, 0.0, 1.0)
	return 1.0 if chute else (3.0 if freefall else 0.0)


## [in_plane, chute, freefall, plane_run] from a sent drop state.
static func read_drop(c: Variant) -> Array:
	var f := float(c)
	var aboard := f >= 1.99 and f < 2.95
	return [aboard, absf(f - 1.0) < 0.01, absf(f - 3.0) < 0.01, (f - 2.0) / 0.9 * PLANE_RUN if aboard else 0.0]


## Aboard and seated: off down the hold to the ramp (the jump at its end).
func start_run() -> void:
	if in_plane and plane_run <= 0.0:
		plane_run = 0.0001
## Knocked down (a combat operation, with teammates still standing): crawling, unable to shoot,
## bleeding out (hp then counts down the bleeding) until a teammate revives or it runs out.
var knocked := false
## How far a teammate's revive has got (0..1), for both their HUDs.
var revive := 0.0
var _canopy: Node3D
## The flare as drawn (eased).
var _flare_seen := 0.0
## The steering pull as drawn (eased; steer_pull), and the facing it last saw.
var _steer_seen := 0.0
var _steer_yaw := 0.0
var alive := true
## Team match: 0 or 1 (which camo the soldier wears), -1 outside one.
var team := -1
## Server only.
var respawn_left := 0.0
## Server: when this body last came back (msec), so bots give a fresh player a moment.
var spawned_at := 0
var history := PoseHistory.new()
var camera: Camera3D
var viewmodel: Viewmodel
## The meds in first person (the local player's own).
var med_view: MedView
## Short visual camera kick in radians (x = up), springs back; does not change the aim.
var punch := Vector2.ZERO
## Client: direction of the last bullet seen hitting this body and when (msec), so a killed
## soldier falls away from the shot.
var hit_dir := Vector3.ZERO
var hit_at := 0
## (The last hit was in the head: the body's hit_head clip then.)
var hit_in_head := false
## Client: when this body last pushed a door open or shut (msec) and the door's middle (world), for
## the hand going out to it (Range._note_door_push).
var door_push_at := -100000
## Took something off the ground at `pick_spot` (Range._note_pick), when (ms): bent for it, the hand
## down to it and back.
var pick_at := -100000
var pick_spot := Vector3.ZERO
## Reviving a knocked teammate at `reviving_spot` (set while their revive goes up: Range._note_revivers),
## as of `reviving_at` (ms); kneeling over them, the weapon down, the hands on their chest.
var reviving_spot := Vector3.ZERO
var reviving_at := -100000
var _revive_seen := 0.0
var _wall_seen := 0.0
var _land_y_was := 0.0
var _ride_was := false
var _ride_off := Vector3.ZERO
var _ride_at := -100000
var _vis_world_was := Vector3.INF
## A round cracked past the head (Range, presentation): when (ms), for a duck.
var duck_at := -100000
var _fall_seen := 0.0
var _land_amount := 0.0
## How hard the last landing was (hard_landing), for the hand down and the pitch forward.
var _land_hard := 0.0
## Whether the last landing broke a leg (the long crumple, broken_curve).
var _land_broken := false
## When the last roll began (ms; rolls_on_landing), and its running.
var _roll_at := -100000
var _land_at := -100000
## The landing clip's strength for the last touch-down (land_clip_strength).
var _land_clip_weight := 0.0
## Running on from a landing the clip's knees give way to the run's steps: this much less at a run.
const LAND_CLIP_RUN_CUT := 0.6


## The landing clip's share (SoldierModel's jump) for a fall at `speed` m/s: a step down hardly,
## a jump's own landing (about 3 m/s) most of it, a long fall all of it.
static func land_clip_strength(speed: float) -> float:
	return 0.0 if speed < 1.2 else clampf(remap(speed, 1.2, 6.0, 0.45, 1.0), 0.45, 1.0)
var door_push_spot := Vector3.ZERO

var _visual: Node3D
var _soldier: SoldierModel
## Kept out of sight while a killcam replays (stand-ins show the players then).
var replay_hidden := false
## When this body last fired, as this machine saw it (msec): its rifle is raised for a while after.
var shot_at := -100000
## How far its weapon is raised from the low ready (0) to the aim (1), eased.
var _raised := 0.0
## The camera is placed by someone else (the killcam) and left alone here.
var camera_held := false
## Third-person view (PUBG's): the camera over the right shoulder with the player's own soldier in
## view; aiming pulls it into the eyes. Presentation only: shots still leave from the eyes.
var third_person := false
var _tpp := 0.0
## The free fall's dive, eased (0 upright .. 1 belly down, PUBG's spread-out fall).
var _dive_seen := 0.0
## In the air (a jump, the fall, the parachute), eased: the legs leave the walk for the standing
## pose (they ran in the air, "walking on nothing").
var _air := 0.0
## Third person with the camera pulled in to the head by a wall behind: shown as first person
## (the own body hidden, the weapon in view) rather than from inside the head.
var _tpp_close := false
## The third-person camera stands where it wants to, pulled in by nothing (no wall within its reach):
## its near clip can move out to TPP_NEAR.
var _tpp_open := false
var _last_pos := Vector3.ZERO
## The body's own ground motion seen (m/s, x and z), for the legs' turn (StrafeLegs).
var _leg_pos := Vector3.ZERO
var _move_seen := Vector2.ZERO
var _backward := false
var _speed := 0.0
var _smooth := Vector3.ZERO
## Bodies simulated on this machine but not ours (the host's bots and remote players) move only
## when the server steps them, every tick or every other tick for far bots, while frames come at
## another rate: their model is drawn between the last two steps, one step behind ([position,
## time in physics ticks] of each).
## This frame's _between_steps (the model, and the own camera, drawn between the last two steps).
var _between := Vector3.ZERO
var _step_prev := [Vector3.ZERO, 0.0]
var _step_cur := [Vector3.ZERO, 0.0]
var _step_lag := Vector3.ZERO
var _eye := EYE_STAND
## The upright eye (standing or crouched), eased; lying down is blended over it by prone_view.
var _eye_up := EYE_STAND
## 0 upright .. 1 lying, through the move down or up (ProneDrop), as the view shows it.
var prone_view := 0.0
var _punch_vel := Vector2.ZERO
## Drawn as a ragdoll (killed, not yet respawned).
var _down := false
## Local camera feel (presentation only): step bob phase, landing dip spring, strafe roll,
## sprint widening, and the health seen last frame (a hit makes the view flinch).
var _bob_t := 0.0
## The own body drawn only into the shadows (first person).
var _shadow_only := false
## The legs' facing (turning on the spot: the chest turns first, TurnTwist) and whether they are
## stepping round to the chest; past TURN_FEET_AT radians of twist the feet follow.
const TURN_FEET_AT := 0.85
var _leg_yaw := 0.0
var _feet_turning := true
## Stepping round (still, the legs following the chest): the feet stepped nowhere, the legs turned
## on the spot over planted feet, as if on a turntable. With the tactical clips, the sidestep of the
## way they turn plays for as long as they turn, at the pace the feet go round the body at
## TURN_STEP_REACH m from its middle (at most TURN_STEP_MOST m/s); its way (+ left).
const TURN_STEP_REACH := 0.15
const TURN_STEP_MOST := 1.0
var _turn_step := 0.0
var _turn_way := 0.0
var _land := 0.0
var _land_vel := 0.0
var _was_grounded := true
var _fall_speed := 0.0
var _roll := 0.0
## The speed share of the ground last stood on (FpsMovement.surface_speed): sand is slower than
## stone. Read from the floor's collider after each move, the same on the server and the client.
var ground_speed := 1.0
## The wind now (m/s, the way it blows to): the server's, set on every body it steps and sent to its
## own player with its state; 0 until there is one. A body out in the open going into it is slower
## (FpsMovement.wind_share).
var wind := Vector2.ZERO
## The extra effort of the wind on the step just taken (1 with none), for the stamina.
var _wind_effort := 1.0
## The same ground's stamina share (FpsMovement.surface_stamina): a sprint over sand tires more.
var ground_stamina := 1.0
## The floor's normal last stood on, natural ground only (for the slope's share of the speed,
## FpsMovement.slope_speed): dunes and hills; a stair's sloped collider is not a hill (counted, it
## left a house's stair unclimbable).
var floor_normal := Vector3.UP
## The third-person limp's step phase (radians).
var _limp_t := 0.0
## Seconds of tactical sprint left (0: none), and of rest before the next may start.
var tac_left := 0.0
var tac_rest := 0.0
## Breath (BalanceConfig.fight_stamina): spent sprinting and jumping; run dry, no sprint until it is
## back to fight_stamina_back. Sent in the snapshot (the client predicts its own).
var stamina := 100.0
var winded := false
var _stamina_wait := 0.0
## Set by the Range on a city map: (x, z) -> true on a street (RoadGrid.is_road). The city's
## ground is one collider tagged sand under its streets.
var road_at: Callable
## Set by the Range on a city map: (x, z) -> the ground's surface name ("sand", "road", "gravel",
## "grass", "rock", "water"; RoadGrid.surface_at) on ground tagged sand. Wins over road_at.
var ground_at: Callable
## Whether a place (x, z) is deep water (a map with a river: CityMap.in_deep_water); unset, none is.
var water_at: Callable
## Set by the Range on a city map: whether a place (x, z) is inside a house's footprint
## (CityMap._in_building). The third-person camera stays out of them (tpp_reach).
var house_at: Callable
## In deep water: swimming (PROJECT_NOTES.md section 4), set by simulate from where the body is.
var swimming := false
## Into and out of the water, the body's swim eased over SWIM_IN_TIME s (SoldierModel.swim).
var _swim_seen := 0.0
const SWIM_IN_TIME := 0.5
## Set by the Range: the fighting area's middle (x, z). Falling or under the parachute with no
## ground below (past the map's edge), the body drifts back towards it at full glide (the owner,
## Oct 31: the last one put out of the plane fell past the ground's edge and never landed).
var drop_home := Vector2.INF
## The view's roll into a turn (radians) and the yaw last frame.
var _turn_roll := 0.0
var _yaw_was := INF
## The body's facing as drawn (eased towards yaw).
var _yaw_seen := 0.0
var _sprint_fov := 0.0
## The weapon in the hands' own field of view (vertical degrees: the one it was laid out at), and
## the node between it and the camera that keeps it so.
const VIEWMODEL_FOV := 64.0
var _vm_holder: Node3D
var _cam_hp := MAX_HP
## Lean and prone as drawn (eased), for the camera and the third-person model.
var _lean_seen := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


## `weapons`: the WeaponData of each slot (or one WeaponData).
func setup(id: int, config: BalanceConfig, weapons: Variant, local: bool) -> void:
	peer_id = id
	cfg = config
	loadout = Loadout.new(weapons if weapons is Array else [weapons])
	is_local = local
	name = "P%d" % id


func _ready() -> void:
	collision_layer = 1 << (LAYER_PLAYERS - 1)
	collision_mask = 1
	floor_snap_length = 0.3
	# A house's flight to the roof rises up to 4.4 m in 4 m (44-48 degrees): over the default 45
	# a body could only get up it by speed, and at a jog's 3.8 m/s it stopped near the top.
	floor_max_angle = deg_to_rad(50.0)
	var shape := CapsuleShape3D.new()
	shape.height = HEIGHT
	shape.radius = RADIUS
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = HEIGHT * 0.5
	add_child(col)
	if DisplayServer.get_name() == "headless" and not is_local:
		return
	_build_visual()
	if is_local:
		camera = Camera3D.new()
		# Settings.fov is across the width (as PUBG's and Call of Duty's).
		camera.keep_aspect = Camera3D.KEEP_WIDTH
		camera.fov = Settings.fov
		camera.near = NEAR
		camera.current = true
		add_child(camera)
		viewmodel = Viewmodel.new()
		# The weapon in the hands is drawn as at VIEWMODEL_FOV whatever the view's own field of
		# view (as shooters keep it): its holder squeezes or stretches it across the screen.
		_vm_holder = Node3D.new()
		camera.add_child(_vm_holder)
		_vm_holder.add_child(viewmodel)
		viewmodel.warm_up.call_deferred()
		_sleeves()
		# The syringe and the pills in the hands (MedView).
		med_view = MedView.new()
		_vm_holder.add_child(med_view)
		_visual.visible = false


## Microseconds spent in move_and_slide, every body together (the cost probe's).
static var slide_usec := 0
## Bots' steps standing still on the ground that skipped move_and_slide, and all bots' steps (the
## cost probe's).
static var still_steps := 0
static var bot_steps := 0
## A bot standing still on the ground (velocity under STILL_SPEED, no slide) skips move_and_slide:
## its floor tests, for a body that does not move, were a share of every bot's step (a match's bots
## are mostly holding a spot, looting or aiming). Every STILL_CHECK still steps it slides anyway,
## so a floor taken away under it is still found.
const STILL_SPEED := 0.05
const STILL_CHECK := 8
var _still := 0


## Whether this step may skip move_and_slide: a bot (peer_id < 0: no player predicts it), on the
## ground, barely moving, not sliding, and not due its every-STILL_CHECK slide.
static func may_skip_slide(bot: bool, on_ground: bool, vel: Vector3, sliding: bool, still: int) -> bool:
	return bot and on_ground and not sliding and vel.length_squared() < STILL_SPEED * STILL_SPEED and still % STILL_CHECK != 0


## move_and_slide over `dt` (it moves by the physics tick's time: a bot far from everyone, stepped
## every few ticks with a few ticks' dt, went a third or a sixth of its speed, 5 m/s on its
## velocity and under 1 m/s over the ground, and Riyadh's Hardpoint bots never reached the zone).
func _slide(dt: float) -> void:
	var tick := get_physics_process_delta_time()
	var k := dt / tick if tick > 0.0 else 1.0
	if absf(k - 1.0) < 0.001:
		move_and_slide()
		return
	velocity *= k
	move_and_slide()
	velocity /= k


## Coming down faster than this (m/s) a landing is looked at (_out_of_the_floor).
const LAND_SINK_FROM := 1.0


## A landing's last step put right: it carries the body into the ground (4 m/s over a tick: 6 cm at
## 60 ticks a second, 13 at a phone host's 30, more from a height), and the engine lets it out over
## the next ticks, so after every jump the view sank through the street and popped back up. Lifted
## onto the floor in the same tick instead. (Found Dec 25; the same world and the same answer on the
## server and in the client's prediction. Standing on a slope or an edge the ray under the middle
## meets the floor below the feet, and nothing is moved.)
func _out_of_the_floor() -> void:
	var feet := global_position
	var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.9, feet, collision_mask, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or (hit["normal"] as Vector3).y < cos(floor_max_angle):
		return
	global_position.y = (hit["position"] as Vector3).y


## One fixed tick from one input frame: movement, then the weapon. Used by the server and by
## client prediction. Returns the weapon step result (shots are aim angles in radians).
func simulate(input: NetInput, dt: float) -> Dictionary:
	yaw = input.yaw
	pitch = input.pitch
	# (Healing reads the health, and raises it when a bandage or kit is done.)
	loadout.hp_now = hp
	loadout.limb_hurt = (leg_wound or arm_wound) and alive
	loadout.bleeding = bleed_rate > 0.0 and alive
	if not loadout.on_heal.is_valid():
		loadout.on_heal = func(to: float) -> void: hp = maxf(hp, to)
	# The pills' energy gives a little health back as it runs down.
	if alive and not knocked and hp > 0.0:
		hp = minf(hp + loadout.step_boost(dt), MAX_HP)
	if not alive:
		velocity = Vector3.ZERO
		sprinting = false
		return {"shots": []}
	# Out of breath: the sprint is not there (the input is the same, its sprint dropped).
	if winded and stamina >= cfg.fight_stamina_back:
		winded = false
	if winded and input.has(NetInput.SPRINT):
		var tired := NetInput.from_array(input.to_array())
		if tired:
			tired.buttons &= ~(NetInput.SPRINT | NetInput.TAC_SPRINT)
			input = tired
	var thumb := input.has(NetInput.TOUCH)
	loadout.kick_factor = (cfg.wound_arm_kick if arm_wound else 1.0) * (TOUCH_KICK if thumb else 1.0)
	loadout.aim_factor = (cfg.wound_arm_aim if arm_wound else 1.0) * (cfg.fight_stamina_aim if stamina < cfg.fight_stamina_shaky else 1.0) \
			* (TOUCH_SPREAD if thumb else 1.0)
	if haven_left > 0.0:
		haven_left = maxf(haven_left - dt, 0.01)
		hp = Havens.mend(hp, dt)
		velocity = Vector3.ZERO
		sprinting = false
		slide_left = 0.0
		return {"shots": []}
	if vault_left > 0.0:
		_vault_step(dt)
		# No shooting while climbing: the weapon counts it as sprinting.
		return loadout.step(input, dt, 0.0, false, true, cfg.run_speed, peer_id * 1000003 + input.seq)
	if knocked:
		# Down: crawling only (at half the prone pace), no firing, aiming, reloading or jumping.
		var crawl := NetInput.from_array(input.to_array())
		crawl.buttons = NetInput.PRONE
		velocity = FpsMovement.step_velocity(velocity, crawl, grounded, dt, cfg, _gravity, 1.0) * Vector3(0.5, 1.0, 0.5)
		prone = true
		_slide(dt)
		grounded = is_on_floor()
		return {"shots": []}
	if in_vehicle != 0:
		# In a car: the server moves the body with it (Range._tick_vehicles).
		velocity = Vector3.ZERO
		# At a technical's gun: it is in the hands, and fires (Loadout.mounted).
		if at_mounted_gun():
			loadout.mounted = (vehicle_node as Vehicle).gun
			return loadout.step(input, dt, 0.0, true, false, cfg.run_speed, peer_id * 1000003 + input.seq)
		loadout.mounted = null
		return {"shots": []}
	loadout.mounted = null
	if in_plane:
		global_position += velocity * dt
		if input.has(NetInput.JUMP) and ramp_down:
			start_run()
		# Running down the hold: along it, by the plane's own heading.
		if plane_run > 0.0:
			var ahead := Vector3(velocity.x, 0.0, velocity.z)
			var turn := Basis.looking_at(ahead.normalized(), Vector3.UP) if ahead.length() > 0.1 else Basis(Vector3.UP, yaw)
			var before := plane_spot(plane_run)
			plane_run += dt
			global_position += turn * (plane_spot(plane_run) - before)
			if plane_run >= PLANE_RUN:
				leave_plane()
		return loadout.step(input, dt, 0.0, false, true, cfg.run_speed, peer_id * 1000003 + input.seq)
	if freefall:
		var below := height_over_ground()
		if below <= CHUTE_OPEN or (input.has(NetInput.JUMP) and below <= CHUTE_EARLIEST):
			freefall = false
			chute = true
		else:
			# Diving: looking down, or the stick pushed forward (PUBG's; the owner, Nov 1: "I cannot
			# control how fast I come down").
			var steep := maxf(fall_steepness(pitch), clampf(-input.move.y, 0.0, 1.0))
			var dir := Basis(Vector3.UP, yaw) * Vector3(input.move.x, 0.0, input.move.y)
			var across := Vector2(velocity.x, velocity.z).move_toward(_drop_steer(dir, lerpf(FALL_GLIDE, FALL_GLIDE_DIVING, steep)), 12.0 * dt)
			var down := move_toward(velocity.y, -lerpf(FALL_SLOW, FALL_FAST, steep), 20.0 * dt)
			velocity = Vector3(across.x, down, across.y)
			_slide(dt)
			grounded = is_on_floor()
			if grounded:
				freefall = false
			return loadout.step(input, dt, 0.0, false, true, cfg.run_speed, peer_id * 1000003 + input.seq)
	if chute:
		# Coming down slowly, steered across with the movement keys; no shooting until landed.
		var dir := Basis(Vector3.UP, yaw) * Vector3(input.move.x, 0.0, input.move.y)
		# The last metres flared (FLARE_*): slower across and down.
		var below := height_over_ground()
		var f := flare(below)
		var across := Vector2(velocity.x, velocity.z).move_toward(_drop_steer(dir, CHUTE_SPEED * lerpf(1.0, FLARE_ACROSS, f)), lerpf(6.0, 10.0, f) * dt)
		# The stick forward comes down faster (CHUTE_FALL_FAST), back slower (CHUTE_FALL_SLOW).
		var sink := lerpf(CHUTE_FALL, CHUTE_FALL_FAST, clampf(-input.move.y, 0.0, 1.0)) if input.move.y < 0.0 else lerpf(CHUTE_FALL, CHUTE_FALL_SLOW, clampf(input.move.y, 0.0, 1.0))
		velocity = Vector3(across.x, chute_down(velocity.y, sink, below, _gravity, dt), across.y)
		_slide(dt)
		grounded = is_on_floor()
		if grounded:
			chute = false
		return loadout.step(input, dt, 0.0, false, true, cfg.run_speed, peer_id * 1000003 + input.seq)
	# In deep water (PROJECT_NOTES.md): swimming at swim_speed_factor of a run, no weapons, jumping or
	# sprinting, the stamina draining; drawn and hit as lying (the body is mostly under).
	swimming = grounded and water_at.is_valid() and bool(water_at.call(global_position.x, global_position.z))
	if swimming:
		var wet := NetInput.from_array(input.to_array())
		if wet:
			wet.buttons &= NetInput.USE
			input = wet
	var was_sprinting := sprinting
	var flat := Vector2(velocity.x, velocity.z).length()
	prone = (input.has(NetInput.PRONE) and grounded and slide_left <= 0.0) or swimming
	# Crouching from a sprint starts a slide.
	if slide_left <= 0.0 and was_sprinting and input.has(NetInput.CROUCH) and grounded and flat > cfg.run_speed:
		slide_left = FpsMovement.SLIDE_TIME
		velocity.x *= FpsMovement.SLIDE_BOOST
		velocity.z *= FpsMovement.SLIDE_BOOST
	if slide_left > 0.0:
		slide_left = maxf(slide_left - dt, 0.0)
		velocity = FpsMovement.slide_velocity(velocity, grounded, dt, _gravity)
		if Vector2(velocity.x, velocity.z).length() < FpsMovement.SLIDE_MIN_SPEED or not input.has(NetInput.CROUCH):
			slide_left = 0.0
		sprinting = false
	elif input.has(NetInput.JUMP) and (grounded or velocity.y > -1.0) and not input.has(NetInput.CROUCH) and not prone and (_try_vault() or _try_window()):
		return loadout.step(input, dt, 0.0, false, true, cfg.run_speed, peer_id * 1000003 + input.seq)
	else:
		# A hurt leg cannot run: it hobbles at the run's pace at best (no sprint, no tactical sprint),
		# as the owner asked ("a shot in the leg, he limps").
		# Healing: a push to sprint is a walk (heal_slow), and the bandage goes on.
		var healing := loadout.heal_left > 0.0
		if healing and FpsMovement.is_sprinting(input):
			var walk := NetInput.from_array(input.to_array())
			walk.buttons &= ~(NetInput.SPRINT | NetInput.TAC_SPRINT)
			input = walk
		sprinting = FpsMovement.is_sprinting(input) and input.move.length() > 0.1 and not leg_wound
		_step_tactical(input, dt)
		var slope := FpsMovement.slope_speed(cfg, floor_normal, FpsMovement.wish_dir(input)) if grounded else 1.0
		# The wind, out in the open and on the ground.
		var blow := _wind_share(input) if grounded else [1.0, 1.0]
		_wind_effort = blow[1]
		# Injured (PROJECT_NOTES.md: below injury_health_fraction of full health): injury_speed_penalty slower.
		var hurt := 1.0 - cfg.injury_speed_penalty if injured() else 1.0
		# A hurt leg: a limp, slower (the Unreal rules' WoundLegSpeed).
		if leg_wound:
			hurt *= cfg.wound_leg_speed
			if FpsMovement.is_sprinting(input):
				hurt *= cfg.run_speed / maxf(cfg.sprint_speed, 0.01)
		velocity = FpsMovement.step_velocity(velocity, input, grounded, dt, cfg, _gravity, weapon.data.ads_move_factor, ground_speed * slope * float(blow[0]) * (cfg.swim_speed_factor if swimming else 1.0) * hurt * heal_slow(cfg, loadout.heal_left > 0.0, input.move.length()) * loadout.boost_speed() * (HOLSTER_SPEED if loadout.holstered else 1.0), TAC_SPEED if tac_left > 0.0 else 1.0)
	crouching = (input.has(NetInput.CROUCH) or slide_left > 0.0) and not prone
	_step_stamina(dt, grounded)
	# (How fast it was coming down, for a hard landing: BalanceConfig.fall_damage.)
	var coming_down := maxf(-velocity.y, 0.0) if not grounded else 0.0
	if peer_id < 0:
		bot_steps += 1
	_still = _still + 1 if grounded and Vector2(velocity.x, velocity.z).length_squared() < STILL_SPEED * STILL_SPEED else 0
	if may_skip_slide(peer_id < 0, grounded, Vector3(velocity.x, maxf(velocity.y, 0.0), velocity.z), slide_left > 0.0, _still):
		still_steps += 1
		velocity = Vector3.ZERO
	else:
		var t_slide := Time.get_ticks_usec()
		_slide(dt)
		slide_usec += Time.get_ticks_usec() - t_slide
	grounded = is_on_floor()
	# (Before the engine calls it the floor too: it can be a tick late, the feet under it already.)
	if coming_down > LAND_SINK_FROM:
		_out_of_the_floor()
	landed_at = coming_down if grounded and coming_down > 0.0 else 0.0
	if landed_at > 0.0:
		last_landing = landed_at
	_read_ground()
	lean = FpsMovement.lean_toward(lean, input, dt, not sprinting and slide_left <= 0.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	return loadout.step(input, dt, speed, grounded, sprinting, cfg.run_speed, peer_id * 1000003 + input.seq)


## Jumping at a low wall or obstacle climbs onto it (also while still rising from the jump, so a
## jump a step too early still catches the edge): something solid at knee height ahead, a top
## between VAULT_MIN and VAULT_MAX up, and room to stand on it. Same world, same answer on the
## server and in the client's prediction.
func _try_vault() -> bool:
	var space := get_world_3d().direct_space_state
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var base := global_position
	var ray := func(a: Vector3, b: Vector3) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
	var knee := base + Vector3(0, FpsMovement.VAULT_MIN - 0.05, 0)
	var face: Dictionary = ray.call(knee, knee + fwd * FpsMovement.VAULT_REACH)
	if face.is_empty():
		return false
	var probe: Vector3 = face["position"] + fwd * 0.35
	probe.y = base.y + FpsMovement.CLIMB_MAX + 0.3
	var top: Dictionary = ray.call(probe, Vector3(probe.x, base.y + 0.1, probe.z))
	if top.is_empty() or (top["position"] as Vector3).y - base.y < FpsMovement.VAULT_MIN:
		# Nothing to stand on just past it at that height: a thin low wall with a drop or the
		# same ground beyond (a roof's parapet, a garden wall). Over it (PUBG's): the wall's top
		# found by rays ahead going up, the body set down just beyond it, falling from there (the
		# owner, Nov 1: "I cannot jump off the roof": the 0.7 m parapet is above a jump's 0.52 m).
		return _vault_over(base, fwd, face["position"], ray)
	var at: Vector3 = top["position"]
	var h := at.y - base.y
	if h < FpsMovement.VAULT_MIN or h > FpsMovement.CLIMB_MAX:
		return false
	# Room to stand on top, and a clear way over the edge at that height.
	if not (ray.call(at + Vector3(0, 0.05, 0), at + Vector3(0, HEIGHT, 0)) as Dictionary).is_empty():
		return false
	if not (ray.call(base + Vector3(0, h + 0.3, 0), Vector3(at.x, at.y + 0.3, at.z)) as Dictionary).is_empty():
		return false
	vault_from = base
	vault_to = at + Vector3(0, 0.02, 0)
	# Above VAULT_MAX it is a climb: hands on the edge, pulled up.
	vault_total = FpsMovement.VAULT_TIME if h <= FpsMovement.VAULT_MAX else FpsMovement.CLIMB_TIME
	vault_left = vault_total
	vault_peak = 0.12
	vault_dive = false
	velocity = Vector3.ZERO
	return true


func _vault_over(base: Vector3, fwd: Vector3, face: Vector3, ray: Callable) -> bool:
	var wall_top := -1.0
	var y := FpsMovement.VAULT_MIN
	while y <= FpsMovement.VAULT_MAX + 0.05:
		var at := base + Vector3(0, y, 0)
		if (ray.call(at, at + fwd * FpsMovement.VAULT_REACH) as Dictionary).is_empty():
			wall_top = y
			break
		y += 0.1
	if wall_top < 0.0:
		return false
	# Clear over the top and beyond, a body's height up.
	var over := Vector3(face.x, base.y + wall_top + 0.1, face.z) + fwd * 0.55
	if not (ray.call(base + Vector3(0, wall_top + 0.1, 0), over) as Dictionary).is_empty():
		return false
	if not (ray.call(over, over + Vector3(0, HEIGHT, 0)) as Dictionary).is_empty():
		return false
	vault_from = base
	vault_to = over
	# (Longer than VAULT_TIME, so the third-person model shows it as a climb: hands on the edge.)
	vault_total = FpsMovement.VAULT_OVER_TIME
	vault_left = vault_total
	vault_peak = 0.15
	vault_dive = false
	velocity = Vector3.ZERO
	return true


## Jumping at a window: a wall at knee height ahead, an opening at chest height, the sill between
## WINDOW_SILL_MIN and WINDOW_SILL_MAX up with WINDOW_ROOM over it, and ground to land on beyond
## the wall: a dive through it, body level, landing as far past the wall as it started before it.
func _try_window() -> bool:
	var space := get_world_3d().direct_space_state
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var base := global_position
	var ray := func(a: Vector3, b: Vector3) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))
	var knee := base + Vector3(0, 0.6, 0)
	var wall: Dictionary = ray.call(knee, knee + fwd * FpsMovement.VAULT_REACH)
	if wall.is_empty():
		return false
	var near := knee.distance_to(wall["position"])
	var chest := base + Vector3(0, 1.6, 0)
	if not (ray.call(chest, chest + fwd * (near + 1.4)) as Dictionary).is_empty():
		return false
	var probe: Vector3 = wall["position"] + fwd * 0.1
	var sill: Dictionary = ray.call(Vector3(probe.x, base.y + 1.6, probe.z), Vector3(probe.x, base.y + 0.3, probe.z))
	if sill.is_empty():
		return false
	var sill_y: float = (sill["position"] as Vector3).y
	if sill_y - base.y < FpsMovement.WINDOW_SILL_MIN or sill_y - base.y > FpsMovement.WINDOW_SILL_MAX:
		return false
	var lintel: Dictionary = ray.call(sill["position"] + Vector3.UP * 0.05, sill["position"] + Vector3.UP * 2.0)
	if not lintel.is_empty() and (lintel["position"] as Vector3).y - sill_y < FpsMovement.WINDOW_ROOM:
		return false
	# The far face of the wall: back from beyond it at knee height.
	var beyond := knee + fwd * (near + 1.5)
	var back: Dictionary = ray.call(beyond, knee + fwd * near)
	var far := near + 1.5 - (beyond.distance_to(back["position"]) if not back.is_empty() else 1.0)
	var land_xz := base + fwd * (far + maxf(near, 0.5))
	var ground: Dictionary = ray.call(land_xz + Vector3.UP * 1.5, land_xz + Vector3.DOWN * 2.0)
	if ground.is_empty() or absf((ground["position"] as Vector3).y - base.y) > 1.0:
		return false
	var at: Vector3 = ground["position"]
	if not (ray.call(at + Vector3(0, 0.05, 0), at + Vector3(0, HEIGHT, 0)) as Dictionary).is_empty():
		return false
	vault_from = base
	vault_to = at + Vector3(0, 0.02, 0)
	vault_total = FpsMovement.WINDOW_TIME
	vault_left = vault_total
	vault_peak = sill_y + 0.25 - (base.y + vault_to.y) * 0.5
	vault_dive = true
	velocity = Vector3.ZERO
	return true


## One tick of a vault: up first, then over, along a short arc.
func _vault_step(dt: float) -> void:
	vault_left = maxf(vault_left - dt, 0.0)
	var t := 1.0 - vault_left / maxf(vault_total, 0.01)
	if vault_dive:
		# Straight through, the path arched over the sill at the middle; the body level.
		var p := vault_from.lerp(vault_to, smoothstep(0.0, 1.0, t))
		p.y = lerpf(vault_from.y, vault_to.y, t)
		global_position = p + Vector3(0, sin(t * PI) * vault_peak, 0)
	else:
		var up := smoothstep(0.0, 0.6, t)
		var over := smoothstep(0.25, 1.0, t)
		var p := Vector3(lerpf(vault_from.x, vault_to.x, over), lerpf(vault_from.y, vault_to.y, up), lerpf(vault_from.z, vault_to.z, over))
		global_position = p + Vector3(0, sin(t * PI) * vault_peak, 0)
	velocity = Vector3.ZERO
	crouching = false
	prone = vault_dive and vault_left > 0.0
	sprinting = false
	grounded = vault_left <= 0.0
	if vault_left <= 0.0:
		global_position = vault_to
		# Carry on forward a little, as you would off a vault.
		velocity = Basis(Vector3.UP, yaw) * Vector3.FORWARD * 1.5


## Whether this player stands at a technical's gun.
func at_mounted_gun() -> bool:
	var car := vehicle_node as Vehicle
	return in_vehicle != 0 and car != null and car.gun != null and seat == car.gunner_seat()


func stance() -> int:
	if prone:
		return FpsMovement.PRONE
	# (Sliding is crouched for the movement; its own stance only for where it can be hit.)
	if slide_left > 0.0:
		return FpsMovement.SLIDE
	return FpsMovement.CROUCH if crouching else FpsMovement.STAND


func eye_height() -> float:
	if prone:
		return EYE_PRONE
	return EYE_CROUCH if crouching else EYE_STAND


## The eye relative to the body origin: up, ahead when prone, sideways when leaning.
func eye_offset() -> Vector3:
	var o := Vector3(0.0, eye_height(), 0.0)
	if prone:
		return o + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -PRONE_EYE_AHEAD)
	return o + FpsMovement.lean_offset(yaw, lean)


## Where bullets start: the eye, as the server sees it.
func eye_position() -> Vector3:
	return global_position + eye_offset()


func current_spread() -> float:
	return weapon.spread(Vector2(velocity.x, velocity.z).length(), grounded, crouching or prone, cfg.run_speed, 0.7 if prone else 1.0)


func snapshot() -> Array:
	var p := global_position
	return [peer_id, p.x, p.y, p.z, velocity.x, velocity.y, velocity.z, yaw, pitch,
		1 if grounded else 0, stance(), hp, 1 if alive else 0, loadout.to_array(),
		slide_left, lean, [vault_left, vault_from, vault_to, vault_peak, 1 if vault_dive else 0, vault_total] if vault_left > 0.0 else [], [armor, helmet, armor_level, helmet_level, 1 if leg_wound else 0, bleed_rate, 1 if arm_wound else 0], drop_code(), [1 if knocked else 0, revive, haven_left], [tac_left, tac_rest, stamina, 1 if winded else 0, _stamina_wait]]


## Whether a server's state `server` (a snapshot, perhaps with the ack after it) is the one this client
## predicted, `guess` (its own snapshot() then): every field the same, numbers within `tol`.
static func same_state(guess: Array, server: Array, tol := 0.001) -> bool:
	if server.size() < guess.size():
		return false
	for i in guess.size():
		var a: Variant = guess[i]
		var b: Variant = server[i]
		if a is Array:
			if not (b is Array) or (b as Array).size() != (a as Array).size() or not same_state(a, b, tol):
				return false
		elif (a is float or a is int) and (b is float or b is int):
			if absf(float(a) - float(b)) > tol:
				return false
		elif a != b:
			return false
	return true


## Moves the body to an authoritative state from a snapshot.
func set_state(s: Array) -> void:
	# (Its own state ends with the ack, then the server's wind.)
	if s.size() > S_ACK + 2:
		wind = Vector2(float(s[S_ACK + 1]), float(s[S_ACK + 2]))
	global_position = Vector3(s[1], s[2], s[3])
	velocity = Vector3(s[4], s[5], s[6])
	yaw = s[7]
	pitch = s[8]
	grounded = s[9] == 1
	set_stance(s[S_STANCE])
	hp = s[S_HP]
	alive = s[S_ALIVE] == 1
	loadout.from_array(s[S_WEAPON])
	slide_left = s[S_SLIDE]
	lean = s[S_LEAN]
	var gear: Array = s[S_ARMOR]
	armor = gear[0]
	helmet = gear[1]
	armor_level = int(gear[2]) if gear.size() > 3 else 0
	helmet_level = int(gear[3]) if gear.size() > 3 else 0
	leg_wound = gear.size() > 4 and int(gear[4]) == 1
	bleed_rate = float(gear[5]) if gear.size() > 5 else 0.0
	arm_wound = gear.size() > 6 and int(gear[6]) == 1
	var drop := read_drop(s[S_CHUTE])
	in_plane = drop[0]
	chute = drop[1]
	freefall = drop[2]
	plane_run = drop[3]
	var tac: Array = s[S_TAC]
	tac_left = tac[0]
	tac_rest = tac[1]
	if tac.size() > 4:
		stamina = float(tac[2])
		winded = int(tac[3]) == 1
		_stamina_wait = float(tac[4])
	var kn: Array = s[S_KNOCK]
	knocked = kn[0] == 1
	revive = kn[1]
	haven_left = float(kn[2]) if kn.size() > 2 else 0.0
	var v: Array = s[S_VAULT]
	vault_left = v[0] if v.size() == 6 else 0.0
	if v.size() == 6:
		vault_from = v[1]
		vault_to = v[2]
		vault_peak = v[3]
		vault_dive = v[4] == 1
		vault_total = v[5]


## Healing (a bandage or a kit under way), at most a walk (PUBG's): the share of the speed kept.
## (Sprinting or jumping stops the healing; walking and crouching kept their full pace before.)
## `stick`: how far the stick is pushed (0..1). Already at a walk or slower, nothing is taken off:
## a slow walk while healing went at half its pace (the playtest, Dec 19: 1.05 to 0.53 m/s).
static func heal_slow(cfg: BalanceConfig, healing: bool, stick := 1.0) -> float:
	if not healing:
		return 1.0
	return minf(1.0, cfg.walk_speed / (cfg.run_speed * clampf(stick, 0.01, 1.0)))


## Below the injury share of full health (BalanceConfig.injury_health_fraction, 30%).
func injured() -> bool:
	return alive and hp < MAX_HP * cfg.injury_health_fraction


## In the water with no stamina left: drowning (the server takes cfg.drown_damage_per_sec of health).
func drowning() -> bool:
	return alive and swimming and stamina <= 0.0


## Walks with a limp: badly hurt (injured) or with a hurt leg.
func limping() -> bool:
	return injured() or (alive and leg_wound)


## Starts a tactical sprint (asked for while sprinting, rested), runs it down, and rests after it
## (cut short by stopping the sprint, it rests all the same).
## Spends breath sprinting (by the ground's effort) and on a jump just made (`was_grounded` and
## now going up), and gives it back after a pause, faster with the pills' energy.
## The wind's share of the speed and effort for the way `input` moves (FpsMovement.wind_share), 1 and
## 1 with a roof over the head: a ray up from it, only asked while it would matter.
func _wind_share(input: NetInput) -> Array:
	if wind == Vector2.ZERO or input.move.length() < 0.1:
		return [1.0, 1.0]
	var share := FpsMovement.wind_share(cfg, wind, FpsMovement.wish_dir(input))
	if is_equal_approx(float(share[0]), 1.0) and is_equal_approx(float(share[1]), 1.0):
		return share
	if _roofed():
		return [1.0, 1.0]
	return share


## How far over the head a roof still keeps the wind off.
const WIND_COVER_HEIGHT := 12.0
## The ground and the roof over it are read once per metre walked: for the middle of the metre
## (Dec 18: a ray up and a read of the map on every step of every body cost a phone about 1 ms a
## tick in a full match). The server and the client's prediction read the same middle: they agree.
var _roof_cell := Vector3i(1 << 30, 0, 0)
var _roof_over := false
var _ground_cell := Vector2i(1 << 30, 0)
var _ground_name := ""
var _ground_of := Callable()


## Whether a roof stands over the metre the body is in (see _roof_cell).
func _roofed() -> bool:
	var p := global_position
	var cell := Vector3i(floori(p.x), floori(p.y), floori(p.z))
	if cell != _roof_cell:
		_roof_cell = cell
		var up := Vector3(cell.x + 0.5, cell.y + 1.7, cell.z + 0.5)
		_roof_over = not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(up, up + Vector3(0.0, WIND_COVER_HEIGHT, 0.0), 1)).is_empty()
	return _roof_over


## The map's ground (`ground_at`) under the metre the body is in (see _roof_cell).
func _ground_here() -> String:
	var cell := Vector2i(floori(global_position.x), floori(global_position.z))
	if cell != _ground_cell or _ground_of != ground_at:
		_ground_cell = cell
		_ground_of = ground_at
		_ground_name = String(ground_at.call(cell.x + 0.5, cell.y + 0.5))
	return _ground_name


func _step_stamina(dt: float, was_grounded: bool) -> void:
	var most := cfg.fight_stamina
	# The ground's share of the effort, and the climb's (BalanceConfig.surfaces, uphill_stamina).
	var effort := ground_stamina * FpsMovement.slope_effort(cfg, floor_normal, Vector3(velocity.x, 0.0, velocity.z)) * _wind_effort
	var spent := 0.0
	if swimming:
		spent += cfg.swim_stamina_per_sec * (1.0 if Vector2(velocity.x, velocity.z).length() > 0.3 else cfg.swim_tread_share) * dt
	if sprinting and Vector2(velocity.x, velocity.z).length() > 1.0:
		spent += cfg.fight_sprint_per_sec * effort * dt * (1.3 if tac_left > 0.0 else 1.0)
	if was_grounded and velocity.y > 2.0:
		spent += cfg.fight_jump_cost
	if spent > 0.0:
		stamina = maxf(stamina - spent, 0.0)
		_stamina_wait = cfg.fight_regen_delay
		if stamina <= 0.0:
			winded = true
		return
	_stamina_wait = maxf(_stamina_wait - dt, 0.0)
	if _stamina_wait <= 0.0:
		stamina = minf(stamina + cfg.fight_regen_per_sec * (1.5 if loadout.boost > 0.0 else 1.0) * dt, most)


func _step_tactical(input: NetInput, dt: float) -> void:
	if tac_left > 0.0:
		tac_left = maxf(tac_left - dt, 0.0) if sprinting else 0.0
		if tac_left == 0.0:
			tac_rest = TAC_REST
		return
	tac_rest = maxf(tac_rest - dt, 0.0)
	if sprinting and input.has(NetInput.TAC_SPRINT) and tac_rest == 0.0:
		tac_left = TAC_TIME


## The floor just stood on: its collider's surface (RangeFx.Surface, "surface" meta) as a speed
## and stamina share. Ground tagged sand is what ground_at says it is (a city: road, gravel, grass,
## rock, shallow water, else sand); stone and metal (and anything untagged) are road.
func _read_ground() -> void:
	if not grounded:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.7:
			continue
		var col := c.get_collider() as Node
		var kind: int = col.get_meta("surface", RangeFx.Surface.CONCRETE) if col else RangeFx.Surface.CONCRETE
		floor_normal = c.get_normal() if kind == RangeFx.Surface.SAND else Vector3.UP
		var name := "road"
		if kind == RangeFx.Surface.SAND:
			name = "sand"
			if ground_at.is_valid():
				name = _ground_here()
			elif road_at.is_valid() and road_at.call(global_position.x, global_position.z):
				name = "road"
		ground_speed = FpsMovement.surface_speed(cfg, name)
		ground_stamina = FpsMovement.surface_stamina(cfg, name)
		return


func set_stance(st: int) -> void:
	prone = st == FpsMovement.PRONE
	crouching = st == FpsMovement.CROUCH or st == FpsMovement.SLIDE


## After a prediction correction the visible model keeps its old place and eases into the new
## one, so small corrections do not show as a jump. Large ones (teleports) snap.
func settle_from(before: Vector3) -> void:
	var err := before - global_position
	_smooth = (_smooth + err) if err.length() < 2.0 else Vector3.ZERO


## Out of the plane: falling free from here (the parachute opens lower down), keeping a little of
## its speed.
func leave_plane() -> void:
	in_plane = false
	plane_run = 0.0
	freefall = true
	chute = false
	velocity = Vector3(velocity.x, 0.0, velocity.z) * PLANE_CARRY + Vector3.UP * EXIT_LEAP


## How steeply the free fall dives for a look `p` (radians, down negative): 0 level, 1 down.
static func fall_steepness(p: float) -> float:
	return clampf(-p / FALL_DIVE_PITCH, 0.0, 1.0)


## Whether anything (the ground, a roof) is under the body, within 1 km.
func ground_below() -> bool:
	if not is_inside_tree():
		return true
	return not _below().is_empty()


## The ray straight down from the body to the ground or a roof, up to 1 km, through other players
## (everyone put out of the plane at once fell in a stack: the one above opened its parachute
## at 260 m over the one under it, and hung there 75 s).
func _below() -> Dictionary:
	var exclude: Array[RID] = [get_rid()]
	var space := get_world_3d().direct_space_state
	for k in 8:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 1000.0)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not hit["collider"] is NetPlayer:
			return hit
		exclude.append(hit["rid"])
	return {}


## The way across a fall or a parachute takes: the steering `dir` (x, z) at `speed`, or, with no
## ground below, back towards drop_home at that speed.
func _drop_steer(dir: Vector3, speed: float) -> Vector2:
	if drop_home != Vector2.INF and not ground_below():
		var home := drop_home - Vector2(global_position.x, global_position.z)
		if home.length() > 0.01:
			return home.normalized() * speed
	return Vector2(dir.x, dir.z) * speed


## The steering pull under the canopy (-1 the left line full down .. 1 the right): the drift
## `move_seen` (x, z m/s) to the right of the facing `yaw`, and the turn `yaw_rate` (rad/s, positive
## to the left).
static func steer_pull(move_seen: Vector2, yaw_now: float, yaw_rate: float) -> float:
	var right := Basis(Vector3.UP, yaw_now) * Vector3.RIGHT
	var side := (move_seen.x * right.x + move_seen.y * right.z) / CHUTE_SPEED
	return clampf(side - yaw_rate / STEER_TURN_RATE, -1.0, 1.0)


## The body's roll (radians, about its own front) and the shift of its feet (its own frame) to
## turn it by that roll about the risers (CANOPY_PIVOT), for a steering pull `pull` (-1..1).
static func body_swing(pull: float) -> Array:
	var roll := -BODY_SWING * clampf(pull, -1.0, 1.0)
	var turned := Basis(Vector3.BACK, roll)
	return [roll, CANOPY_PIVOT - turned * CANOPY_PIVOT]


## How far into the flare `below` metres over the ground is: 0 above FLARE_HEIGHT, 1 touching.
static func flare(below: float) -> float:
	return clampf(1.0 - below / FLARE_HEIGHT, 0.0, 1.0)


## The speed up (m/s, down negative) under the canopy after `dt`: from `vy` towards `-sink`, the
## sink eased out to FLARE_SINK through the flare `below` metres over the ground.
static func chute_down(vy: float, sink: float, below: float, gravity: float, dt: float) -> float:
	var f := flare(below)
	var target := lerpf(sink, FLARE_SINK, f)
	if vy < -target:
		return move_toward(vy, -target, lerpf(4.0, FLARE_BRAKE, f) * dt)
	return maxf(vy - gravity * dt, -target)


## Metres down to whatever is below (the ground, a roof), up to 1 km.
## The eye's near clip plane (m), and the drop's: rising from DROP_NEAR_FROM metres over the ground
## to DROP_NEAR_MOST (depth precision for the ground's layers seen from high up).
const NEAR := 0.03
## Third person, the camera clear of walls (_tpp_open): 12 cm. With the eye's 3 cm, a 24-bit depth
## buffer tells surfaces apart by about 2 cm at 100 m and the road paint and kerbs flickered against
## the asphalt down a long street; at 12 cm, about 0.5 cm. (A wall it is pulled in against keeps
## NEAR: the 12 cm plane's corners, about 0.2 m out, would cut it open: tools/tpp_wall_check.gd's NEAR
## line, Damascus: 1 of 2514 clear views had anything within 0.2 m, 50 of 8256 in all.)
const TPP_NEAR := 0.12


## The camera's near clip: the drop's (drop_near) high up with no hands drawn; TPP_NEAR for a
## third-person camera clear of walls (`tpp_clear`) with no hands drawn; else the eye's own NEAR.
static func eye_near(dropping: bool, over_ground: float, hands: bool, tpp_clear: bool) -> float:
	if hands:
		return NEAR
	if dropping:
		return drop_near(over_ground)
	return TPP_NEAR if tpp_clear else NEAR
const DROP_NEAR_FROM := 50.0
const DROP_NEAR_RATE := 0.0015
const DROP_NEAR_MOST := 0.45


static func drop_near(over_ground: float) -> float:
	return clampf(NEAR + (over_ground - DROP_NEAR_FROM) * DROP_NEAR_RATE, NEAR, DROP_NEAR_MOST)


func height_over_ground() -> float:
	if not is_inside_tree():
		return INF
	var hit := _below()
	return global_position.y - (hit["position"] as Vector3).y if not hit.is_empty() else global_position.y


## The parachute's canopy over the body while coming down (seen by everyone, and by the player
## looking up), built the first time it is needed.
func _show_canopy() -> void:
	if not chute:
		_flare_seen = move_toward(_flare_seen, 0.0, get_process_delta_time() * 2.5)
		_steer_seen = 0.0
		_steer_yaw = _yaw_seen
		if _canopy:
			_canopy.visible = false
		return
	if _canopy == null:
		# A square parachute (ChuteModel), as PUBG's: an arched canopy of cells and its lines.
		_canopy = ChuteModel.build(String(outfit.get("chute", "default")))
		add_child(_canopy)
	_canopy.visible = true
	# Pitched back through the flare (the same height on every peer, so everyone sees it), and
	# banked into a turn.
	var dt := get_process_delta_time()
	_flare_seen = lerpf(_flare_seen, flare(height_over_ground()), 1.0 - exp(-8.0 * dt))
	var turn := wrapf(_yaw_seen - _steer_yaw, -PI, PI) / maxf(dt, 0.001)
	_steer_yaw = _yaw_seen
	_steer_seen = lerpf(_steer_seen, steer_pull(_move_seen, _yaw_seen, turn), 1.0 - exp(-6.0 * dt))
	# (Turned about where the lines meet over the shoulders: turned about the feet, the bank and
	# the flare's pitch carried the lines' ends 0.3-0.5 m off the body.)
	var turned := Basis.from_euler(Vector3(FLARE_PITCH * _flare_seen, yaw, -CANOPY_BANK * _steer_seen))
	_canopy.transform = Transform3D(turned, CANOPY_PIVOT - turned * CANOPY_PIVOT)


## Server: back to full health and ammo at a spawn point.
func respawn(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	hp = MAX_HP
	armor = 0.0
	helmet = 0.0
	armor_level = 0
	helmet_level = 0
	leg_wound = false
	bleed_rate = 0.0
	arm_wound = false
	stamina = cfg.fight_stamina if cfg else 100.0
	winded = false
	chute = false
	freefall = false
	in_plane = false
	haven_left = 0.0
	plane_run = 0.0
	in_vehicle = 0
	vehicle_node = null
	knocked = false
	revive = 0.0
	alive = true
	respawn_left = 0.0
	spawned_at = Time.get_ticks_msec()
	loadout.refill()
	history.clear()


## Client: visual kick for one of our own shots (the camera only; the aim's recoil is WeaponSim's).
## SHOT_KICK turns a weapon's camera_punch into the spring's push: at 9 a rifle's shot moved the
## view 0.1 degree at most, too little to feel; now about 0.27 (the owner, Dec 13: the fire button felt weak).
const SHOT_KICK := 30.0


func kick(strength: float) -> void:
	_punch_vel += Vector2(strength * 1.0, randf_range(-0.5, 0.5) * strength) * SHOT_KICK


## The view's beat on a shot and on a kill: it opens by a hair as the weapon goes off (SHOT_OPEN by
## its camera_punch) and closes in on the target as they fall (KILL_CLOSE), gone in a tenth and a
## quarter of a second. A share of the field of view: the aim does not move.
const SHOT_OPEN := 0.008
const KILL_CLOSE := 0.035
const SHOT_OPEN_RATE := 22.0
const KILL_CLOSE_RATE := 9.0
var _shot_open := 0.0
var _kill_close := 0.0


func shot_beat(camera_punch: float) -> void:
	_shot_open = minf(_shot_open + SHOT_OPEN * clampf(camera_punch, 0.5, 2.0), SHOT_OPEN * 2.5)


func kill_beat() -> void:
	_kill_close = KILL_CLOSE


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	# Others aboard the plane are not drawn (_process_timed hides them the first frame): nothing to
	# pose until they are out of it. (Posed every frame as if beside the eye, 59 bodies in the hold
	# took some 12 ms of every frame on the cloud machine, Dec 15: the phone's 10 fps on the plane.)
	if not is_local and in_plane and _visual != null and not _visual.visible:
		_vis_dt = 0.0
		FrameCost.add("players", frame_t0)
		return
	# Nor those drawn as the far crowd (Range._far_figures hides the body itself): their clips wait
	# already (SoldierModel._process), their pose was worked out for nothing every few frames (on the
	# low tier from 35 m, most of the 60; Dec 16). Only what is heard of them.
	# (The time kept, to half a second: back in view, the turns and steps eased toward where it
	# now is catch up at once, not swinging round from where it was last posed.)
	if not is_local and not visible and _visual != null:
		_vis_dt = minf(_vis_dt + dt, 0.5)
		_hear_heals()
		FrameCost.add("players", frame_t0)
		return
	# Others' bodies far off or behind the camera are posed less often (their time added up): with
	# 60 in a combat operation the bodies took 11-13 ms of every frame on the cloud machine, Dec 13,
	# twice that and more on a phone, and the frame waited on them (the owner's stutter in every city).
	if not is_local and _visual != null and alive and not _down:
		_vis_dt += dt
		var every := pose_every()
		if every > 1 and (Engine.get_process_frames() + peer_id) % every != 0:
			FrameCost.add("players", frame_t0)
			return
		dt = _vis_dt
	_vis_dt = 0.0
	_process_timed(dt)
	FrameCost.add("players", frame_t0)


## Time gathered while a far body was not posed.
var _vis_dt := 0.0
## How many frames a far body waits between poses (POSE_NEAR in full; then by the camera's distance,
## behind it as though far).
const POSE_NEAR := 35.0
## On the low tier (the slow phones) every frame only within this: from here every other frame, as
## the clips (SoldierModel.ANIM_HALF_FROM) and the copy onto NIMR (RigCopy) already go. 15 bodies
## posed in full took some 3.3 ms of every frame on the cloud machine, Dec 15.
const POSE_NEAR_LOW := 20.0
const POSE_STEPS := [[80.0, 2], [160.0, 3], [INF, 5]]
func pose_every() -> int:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return 1
	var to := global_position - cam.global_position
	var d := to.length()
	if d < (POSE_NEAR_LOW if Settings.graphics <= Quality.LOW else POSE_NEAR):
		return 1
	# (Behind the camera: as the farthest; its shadow may still be seen, a pose a sixth of a second old.)
	if to.dot(-cam.global_basis.z) < 0.0:
		return int(POSE_STEPS[-1][1])
	for step: Array in POSE_STEPS:
		if d < float(step[0]):
			return int(step[1])
	return 1


func _process_timed(dt: float) -> void:
	_hear_heals()
	if _visual == null:
		return
	_process_body(dt)


## Others heard (even with no body drawn: a headless test listens too) taking a syringe or pills (our own are heard through MedView).
func _hear_heals() -> void:
	if not is_local and on_sound.is_valid():
		var kind := loadout.heal_kind if loadout.heal_left > 0.0 else ""
		if kind != _heard_kind:
			_heard_kind = kind
			if kind == "syringe":
				on_sound.call("syringe_inject", global_position + Vector3(0, 1.2, 0))
			elif kind == "pills":
				on_sound.call("pills_shake", global_position + Vector3(0, 1.4, 0))


func _process_body(dt: float) -> void:
	_between = _between_steps()
	_show_canopy()
	_smooth = _smooth.lerp(Vector3.ZERO, 1.0 - exp(-15.0 * dt))
	# Down into a crouch and back up eased (quick to start, settling in), as a body does: it moved
	# at a steady 4 m/s and stopped dead.
	var upright := EYE_CROUCH if crouching else EYE_STAND
	_eye_up = lerpf(_eye_up, upright, 1.0 - exp(-12.0 * dt))
	if absf(_eye_up - upright) < 0.002:
		_eye_up = upright
	# Down onto the ground or up from it in two moves (ProneDrop), not straight down like a lift.
	prone_view = move_toward(prone_view, 1.0 if prone else 0.0, dt / (ProneDrop.DOWN_TIME if prone else ProneDrop.UP_TIME))
	_eye = lerpf(_eye_up, EYE_PRONE, ProneDrop.height(prone_view))
	_lean_seen = lerpf(_lean_seen, lean, 1.0 - exp(-14.0 * dt))
	if _soldier and alive == _down:
		_set_down(not alive)
	# The kit worn shown on the body by its level (a combat operation, where gear is found).
	if _soldier and show_kit:
		_soldier.set_kit(level_of(helmet_level) if helmet > 0.0 else 0, level_of(armor_level) if armor > 0.0 else 0, loadout.pack)
	# In a car the rider is drawn in their seat (seen through its glass), the local one too: the car
	# is always watched from behind.
	var riding := in_vehicle != 0 and vehicle_node != null
	_visual.visible = (alive or _down) and (not is_local or riding or (_tpp > 0.5 and not _tpp_close)) and not replay_hidden and not in_plane and haven_left <= 0.0 \
			and (in_vehicle == 0 or riding)
	# Seen from the eyes, the own body is not drawn (the camera is inside the head), but it still
	# throws its shadow on the ground and the walls, walking, crouching and turning with the player
	# (it had none: a body with no shadow in the sun).
	# (From the medium graphics tier up, with shadows on: the body is animated for its shadow, a
	# cost the lowest tier is spared.)
	var shadow_only := is_local and alive and not _visual.visible and not replay_hidden and not in_plane and haven_left <= 0.0 and in_vehicle == 0 \
			and Settings.graphics >= Quality.MEDIUM and Settings.shadows
	if shadow_only:
		_visual.visible = true
		if _soldier == null:
			_soldier = SoldierModel.new()
			_soldier.manner = SoldierModel.manner_for(peer_id)
			_soldier.team = team
			_soldier.outfit = outfit
			_visual.add_child(_soldier)
	# (Again every half second while so: a helmet or a vest put on adds meshes.)
	if shadow_only != _shadow_only or (shadow_only and Engine.get_process_frames() % 30 == 0):
		_shadow_only = shadow_only
		for mi in _visual.find_children("*", "GeometryInstance3D", true, false):
			var g := mi as GeometryInstance3D
			if shadow_only:
				if not g.has_meta("cast_was"):
					g.set_meta("cast_was", g.cast_shadow)
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			elif g.has_meta("cast_was"):
				g.cast_shadow = g.get_meta("cast_was")
				g.remove_meta("cast_was")
	if riding and _soldier == null:
		_soldier = SoldierModel.new()
		_soldier.manner = SoldierModel.manner_for(peer_id)
		_soldier.team = team
		_soldier.outfit = outfit
		_visual.add_child(_soldier)
	# Third person eases in and out; aiming (and the killcam) bring the view back into the eyes.
	# The drop is always watched from behind (PUBG's): the body falling, then the parachute.
	var dropping := (freefall or chute) and is_local
	if dropping and _soldier == null:
		_soldier = SoldierModel.new()
		_soldier.manner = SoldierModel.manner_for(peer_id)
		_soldier.team = team
		_soldier.outfit = outfit
		_visual.add_child(_soldier)
	var tpp_want := 1.0 if (third_person or dropping) and alive and weapon.ads < 0.4 and not camera_held else 0.0
	_tpp = move_toward(_tpp, tpp_want, dt * 5.0)
	if _down:
		# The bodies fall in world space; the model's own transform stays where it died.
		_hands_away()
		return
	# Prone, the model lies forward along its facing and slides back so the body is centred on
	# the player (as the hitbox is); leaning tilts it sideways about the feet.
	# Down onto the knees, then tipped forward onto the chest (ProneDrop, the same move the eye makes).
	# Swimming the body is not laid down but on the swim clips (SoldierModel.swim), sunk to the
	# shoulders in the water (it lay flat on the bed, crawling).
	# (Others' swimming read from the water under them, as range.gd's splashes do: presentation.)
	var wet := swimming or (not is_local and water_at.is_valid() and bool(water_at.call(global_position.x, global_position.z)))
	_swim_seen = move_toward(_swim_seen, 1.0 if wet and alive and not (in_plane or freefall or chute) else 0.0, dt / SWIM_IN_TIME)
	var lie := ProneDrop.tip(prone_view) * (1.0 - _swim_seen)
	# (The body's place and turn worked out here and set once, below: set and read some ten times a
	# frame, each moving its whole subtree, the 15 bodies posed a frame took 0.7 ms on the cloud
	# machine, Dec 16.)
	var vpos := _smooth + _between + Basis(Vector3.UP, yaw) * Vector3(0.0, 0.16 * lie, 0.85 * lie) \
			+ Vector3(0.0, -SoldierModel.swim_sink(_swim_seen, _speed), 0.0)
	# Others' bodies turn smoothly to where they face (their aim snaps; a body turning in one
	# frame looks like a flat figure spun round).
	_yaw_seen = lerp_angle(_yaw_seen, yaw, 1.0 - exp(-14.0 * dt)) if not is_local else yaw
	# The legs: with the facing when moving (or lying, riding, in the air); standing, they stay
	# while the chest turns, and step round after it once the twist passes TURN_FEET_AT.
	var still := _speed < 0.4 and lie < 0.1 and grounded and not riding
	var twist := wrapf(_yaw_seen - _leg_yaw, -PI, PI)
	if not still or absf(twist) > TURN_FEET_AT:
		_feet_turning = true
	# Which way the body is going, off its facing (from its own motion: remote bodies are moved by
	# interpolation): sideways or backwards, the legs turn towards it (StrafeLegs).
	var went := global_position - _leg_pos
	_leg_pos = global_position
	if dt > 0.0:
		_move_seen = _move_seen.lerp(Vector2(went.x, went.z) / dt, 1.0 - exp(-10.0 * dt))
	var leg_turn := 0.0
	_backward = false
	if _move_seen.length() > 0.4 and lie < 0.1 and not riding:
		var facing := Basis(Vector3.UP, _yaw_seen) * Vector3.FORWARD
		var off := atan2(-(facing.x * _move_seen.y - facing.z * _move_seen.x), facing.x * _move_seen.x + facing.z * _move_seen.y)
		# (The soldier's tactical clips step each way themselves: the legs turn only past their pace.)
		var st := _soldier.legs_for(off, _speed) if _soldier else StrafeLegs.legs(off)
		leg_turn = float(st["turn"])
		_backward = bool(st["backward"])
	var leg_was := _leg_yaw
	if _feet_turning:
		_leg_yaw = lerp_angle(_leg_yaw, _yaw_seen + leg_turn, 1.0 - exp(-(9.0 if still else 10.0) * dt))
		if still and absf(wrapf(_yaw_seen - _leg_yaw, -PI, PI)) < 0.06:
			_feet_turning = false
	var turning := wrapf(_leg_yaw - leg_was, -PI, PI) / maxf(dt, 0.001) if still else 0.0
	_turn_step = lerpf(_turn_step, minf(absf(turning) * TURN_STEP_REACH, TURN_STEP_MOST), 1.0 - exp(-12.0 * dt))
	if absf(turning) > 0.2:
		_turn_way = signf(turning) * PI * 0.5
	if _soldier:
		_soldier.twist = wrapf(_yaw_seen - _leg_yaw, -PI, PI)
		# Which way the body goes off the way its legs now face, for the clip of that way (kept as
		# it was while it stops: the walk ends in the way it went).
		if _move_seen.length() > 0.4 and lie < 0.1 and not riding:
			_soldier.move_off = leg_off(_leg_yaw, _move_seen)
		elif _turn_step > 0.05 and _soldier._tactical:
			_soldier.move_off = _turn_way
		_soldier.side_bend = _lean_seen * LEAN_BEND * (1.0 - lie)
	# Out of the plane's door (seen on anyone, from their state): upright at first, then tipping.
	if _was_aboard and not in_plane and freefall:
		_exit_seen = EXIT_SHOW
		_dive_seen = 0.0
	_was_aboard = in_plane
	_exit_seen = maxf(0.0, _exit_seen - dt)
	# Falling free: tipped forward, belly to the ground; upright again once the parachute opens
	# (just out of the door, slower: the step off the ramp is seen before the dive).
	_dive_seen = move_toward(_dive_seen, 1.0 if freefall else 0.0, dt * (0.9 if _exit_seen > 0.0 else 2.0))
	# (The box position, as far as the body is tipped.)
	if _soldier:
		_soldier.fall = ease(_dive_seen, -1.6)
		# (The flare's hands and legs; eased out on the ground, the knees giving under the landing.)
		_soldier.flare = ease(_flare_seen, -1.6)
		_soldier.steer = _steer_seen
	var vrot := Vector3(-1.48 * lie - 1.2 * ease(_dive_seen, -1.6), _leg_yaw, -_lean_seen * lerpf(LEAN_TILT, 0.21, lie))
	# A hard landing: pitched forward over the knees (with the hand down, below).
	if _land_hard > 0.0 and lie < 0.1 and not riding:
		vrot.x -= LAND_LEAN * _land_hard * _land_shape()
	# Swung out on the lines in a turn under the canopy (body_swing, from the pull every peer sees).
	if chute and absf(_steer_seen) > 0.001:
		var swing := body_swing(_steer_seen)
		vrot.z += float(swing[0])
		vpos += Basis(Vector3.UP, _leg_yaw) * (swing[1] as Vector3)
	if _revive_seen > 0.0:
		# Reviving: the whole body turned to the teammate on the ground, whatever the look (it knelt
		# facing wherever the aim was, the hands reaching off into the air).
		var to := reviving_spot - global_position
		var face := atan2(-to.x, -to.z)
		var k := ease(_revive_seen, -1.6)
		vrot.y = lerp_angle(_leg_yaw, face, k)
		if _soldier:
			_soldier.twist *= 1.0 - k
	if riding and at_mounted_gun():
		# Standing at a technical's gun, turned with the aim.
		vrot = Vector3(0.0, yaw, 0.0)
		vpos = _smooth
	elif riding:
		# Seated facing the way the car does, the pelvis on the seat (the body is at the seat).
		vrot = Vector3(0.0, vehicle_node.global_rotation.y, 0.0)
		vpos = _smooth + Vector3(0.0, -SEAT_DROP, 0.0)
	# Getting in or out of a car: the body goes from where it stood to the seat (and back) over
	# RIDE_SHIFT_TIME, rather than appearing there (the body itself is moved at once, by the server).
	if riding != _ride_was:
		_ride_was = riding
		var off := (_vis_world_was - global_position) - vpos
		_ride_off = off if off.length() < 4.0 and _vis_world_was != Vector3.INF else Vector3.ZERO
		_ride_at = Time.get_ticks_msec()
	var ride_k := 1.0 - smoothstep(0.0, RIDE_SHIFT_TIME, float(Time.get_ticks_msec() - _ride_at) / 1000.0)
	if ride_k > 0.0:
		vpos += _ride_off * ride_k
	_vis_world_was = global_transform * vpos if is_inside_tree() else Vector3.INF
	if _soldier:
		# Remote bodies are moved by interpolation, so take the speed from the motion itself.
		var moved := global_position - _last_pos
		_last_pos = global_position
		var inst := Vector2(moved.x, moved.z).length() / maxf(dt, 0.001)
		_speed = lerpf(_speed, minf(inst, 12.0), 1.0 - exp(-10.0 * dt))
		var crouch := ProneDrop.kneel(prone_view) if prone else clampf(remap(_eye, EYE_STAND, EYE_CROUCH, 0.0, 1.0), 0.0, 1.0)
		# Reviving a teammate: down on a knee over them, the hands on their chest (Range._note_revivers).
		_revive_seen = move_toward(_revive_seen, 1.0 if reviving() and not prone else 0.0, dt * 4.0)
		crouch = maxf(crouch, _revive_seen)
		_soldier.kneel = ease(_revive_seen, -1.6)
		_soldier.downed = 1.0 if knocked and alive else 0.0
		_soldier.swim = ease(_swim_seen, -1.6)
		# Over a wall or up a ledge (not a dive through a window): the climb clip's legs and back.
		if _soldier.has_vault():
			var vt := 1.0 - vault_left / maxf(vault_total, 0.01) if vault_left > 0.0 and not vault_dive else -1.0
			_soldier.vault_at = vt
			_soldier.vault_weight = SoldierModel.vault_clip_weight(vt)
		# Taking something off the ground: bent down for it.
		crouch = maxf(crouch, PICK_BEND * pick_reach(float(Time.get_ticks_msec() - pick_at) / 1000.0))
		# Down from a height: the knees take it, deeper the harder the fall, and the body comes back
		# up (it landed stiff, straight-legged, from any height).
		var vy := (global_position.y - _land_y_was) / maxf(dt, 0.001)
		_land_y_was = global_position.y
		if not grounded and not riding:
			_fall_seen = maxf(_fall_seen, -vy)
		elif _fall_seen > 0.0:
			_land_amount = land_crush(_fall_seen)
			_land_hard = hard_landing(_fall_seen)
			_land_clip_weight = land_clip_strength(_fall_seen)
			_land_broken = _fall_seen >= (cfg.fall_fracture_speed if cfg else 10.0)
			_land_at = Time.get_ticks_msec()
			if rolls_on_landing(_fall_seen, _speed, cfg.fall_fracture_speed if cfg else 10.0) and not riding:
				_roll_at = _land_at
			_fall_seen = 0.0
		crouch = maxf(crouch, _land_amount * _land_shape())
		crouch = maxf(crouch, roll_tuck(_roll_seconds()))
		# Off the ground in a jump: the knees drawn up under the body (it hung in the air standing
		# straight, as on the ground; the owner, Nov 16: "the jump"). Not the drop from the plane,
		# which has its own poses.
		# (By the jump's moment: leaving the ground and coming down fast the legs are long, pushing
		# off and reaching for the ground; over the top they are drawn up most.)
		# (With the jump's clips, SoldierModel.has_jump, the legs take its poses instead.)
		var jumping := not freefall and not chute and not in_plane and not riding and lie < 0.1
		if _soldier.has_jump():
			_soldier.air = _air if jumping else 0.0
			_soldier.air_rise = vy
			# (Jumped from a run ahead: the stride kept in the air; sideways or back, the jump's own.)
			if grounded:
				_soldier.air_run = smoothstep(2.0, 4.5, _speed) * (1.0 - smoothstep(0.6, 1.2, absf(wrapf(_soldier.move_off, -PI, PI))))
			_soldier.land_time = float(Time.get_ticks_msec() - _land_at) / 1000.0 if not riding and lie < 0.1 and roll_progress(_roll_seconds()) <= 0.0 else -1.0
			_soldier.land_weight = _land_clip_weight * (1.0 - LAND_CLIP_RUN_CUT * smoothstep(1.5, 4.0, _speed))
		if jumping:
			if not _soldier.has_jump():
				crouch = maxf(crouch, jump_tuck(vy) * _air)
			_jump_pitch = lerpf(_jump_pitch, clampf(vy / 6.0, -1.0, 1.0) * JUMP_PITCH * _air, 1.0 - exp(-10.0 * dt))
		else:
			_jump_pitch = lerpf(_jump_pitch, 0.0, 1.0 - exp(-10.0 * dt))
		# A round cracked past the head: a quick duck, the head and shoulders down a moment.
		crouch = maxf(crouch, DUCK_DEPTH * duck_curve(float(Time.get_ticks_msec() - duck_at) / 1000.0))
		# Out of the plane until the feet touch the ground: nothing in the hands (PUBG's).
		_soldier.set_seated(("drive" if seat == 0 else "sit") if riding and not at_mounted_gun() else "")
		if not riding:
			var air_or_down := freefall or chute or in_plane or knocked or _swim_seen > 0.5
			# (The weapon put away: the fists up, the trigger punching: Loadout.holstered.)
			_soldier.set_empty_handed(air_or_down or loadout.holstered, chute, knocked, loadout.holstered and not air_or_down)
		var held_data: WeaponData = loadout.weapons[loadout.held_index()].data
		# (A shotgun of the owner's list is the shotgun in the hands, pumped and loaded as it is: it
		# was drawn as the carbine.)
		_soldier.set_weapon(3 if held_data.model == "Shotgun" else loadout.held_index())
		# A weapon from the owner's list: the pack's model it is drawn with in the hands (Viewmodel's
		# kit), not the carbine; its pistols in the pistol's hold.
		_soldier.set_model(held_data.model if loadout.held_index() >= 4 else "", held_data.scope, held_data.category == "pistol")
		# The weapons carried and not in the hands (CarriedGuns): the long guns down the back, the
		# pistol in its holster. With nothing in the hands (falling, under the canopy, down, in a
		# seat) all of them are carried.
		var hands_empty := freefall or chute or in_plane or knocked or _swim_seen > 0.5 or (riding and not at_mounted_gun()) or (loadout.holstered and not riding)
		var carried := CarriedGuns.places(loadout.slot, loadout.primary, loadout.primary2, loadout.weapons.size() > 1, hands_empty)
		_soldier.set_carried(_carried_weapon(carried["right"], true), _carried_weapon(carried["left"], true), _carried_weapon(carried["holster"], false))
		_soldier.set_action(_arm_action(), _arm_amount())
		# Raised while aiming, while firing and for RAISED_FOR after; at the low ready otherwise,
		# and when sprinting.
		var up := (weapon.ads > 0.3 or Time.get_ticks_msec() - shot_at < RAISED_FOR_MS) and not sprinting
		_raised = move_toward(_raised, 1.0 if up or prone else 0.0, dt * (6.0 if up else 2.5))
		_air = move_toward(_air, 1.0 if not grounded or freefall or chute or in_plane else 0.0, dt * 6.0)
		_soldier.slide = move_toward(_soldier.slide, 1.0 if slide_left > 0.0 else 0.0, dt * 8.0)
		# Going down to lie (or getting up): the left hand on the ground ahead, taking the weight.
		var ahead := Basis(Vector3.UP, _leg_yaw) * PRONE_HAND
		# Or a door just pushed: the left hand out to it, then back to the weapon.
		var push := door_push(float(Time.get_ticks_msec() - door_push_at) / 1000.0)
		var pick := pick_reach(float(Time.get_ticks_msec() - pick_at) / 1000.0)
		var hard := _land_hard * _land_shape()
		if hard > 0.0 and lie < 0.1 and not riding:
			# A hard landing: the left hand down on the ground ahead.
			_soldier.set_brace(hard, _smooth + Basis(Vector3.UP, _leg_yaw) * LAND_HAND)
		elif pick > 0.0 and lie < 0.1 and not riding:
			# (Toward it from the shoulder, lowered with the bend, no further than an arm.)
			_soldier.set_brace(pick, door_reach(_smooth - Vector3(0.0, PICK_BEND * 0.8, 0.0), pick_spot + Vector3(0.0, 0.08, 0.0)))
		elif push > 0.0 and lie < 0.1 and not riding:
			_soldier.set_brace(push, door_reach(_smooth, door_push_spot))
		else:
			_soldier.set_brace(ProneDrop.brace(prone_view) if not riding else 0.0, _smooth + ahead)
		_soldier.backward = _backward
		_soldier.bleed_press = move_toward(_soldier.bleed_press, 1.0 if alive and not knocked and bleed_rate > 0.0 and _speed < 0.5 and _raised < 0.3 and lie < 0.1 and not riding else 0.0, dt * 3.0)
		_soldier.arm_hurt = move_toward(_soldier.arm_hurt, 1.0 if alive and arm_wound else 0.0, dt * 2.0)
		_soldier.puff = move_toward(_soldier.puff, 1.0 if alive and (winded or stamina < (cfg.fight_stamina_shaky if cfg else 20.0)) else 0.0, dt * 1.5)
		# A wall just ahead of the weapon (seen from outside too, as Viewmodel does for the eye):
		# a ray from the chest along the aim every third frame.
		if Engine.get_process_frames() % 3 == (peer_id & 3) % 3:
			_wall_seen = _wall_ahead_body()
		_soldier.wall_raise = move_toward(_soldier.wall_raise, _wall_seen if lie < 0.1 and not riding else 0.0, dt * 5.0)
		# The weapon just switched to comes up over its draw (Loadout.equip_left).
		_soldier.draw = clampf(loadout.equip_left / maxf(weapon.data.equip_time, 0.01), 0.0, 1.0)
		# A shot's kick seen from outside (SoldierModel.kick_curve), as hard as the weapon kicks.
		var since := float(Time.get_ticks_msec() - shot_at) / 1000.0
		var kc := SoldierModel.kick_curve(since) if since < 0.6 else 0.0
		_soldier.kick_back = weapon.data.kick_back * TP_KICK_BACK * kc
		_soldier.kick_rot = deg_to_rad(weapon.data.kick_rot) * TP_KICK_ROT * kc
		# The pistol's slide, as in the hands (Viewmodel.slide_back): back and home on the shot, back on empty.
		var slide_kick := 1.0 - since / Viewmodel.SLIDE_CYCLE if shot_at > 0 and since < Viewmodel.SLIDE_CYCLE else 0.0
		_soldier.slide_back = Viewmodel.slide_back(slide_kick, weapon.ammo == 0,
				clampf(1.0 - weapon.reload_left / maxf(weapon.data.reload_time, 0.1), 0.0, 1.0) if weapon.is_reloading() else -1.0)
		# Hit: the bullet's push in the body's own frame, as much as is left of the jerk.
		var hit_since := float(Time.get_ticks_msec() - hit_at) / 1000.0
		if hit_at > 0 and hit_since < 0.8 and hit_dir != Vector3.ZERO:
			var along := Basis(Vector3.UP, _yaw_seen).inverse() * hit_dir.normalized()
			_soldier.flinch = Vector2(along.x, along.z) * SoldierModel.flinch_curve(hit_since)
			_soldier.hit_back = along.z
		else:
			_soldier.flinch = Vector2.ZERO
		# (The hit clips on the spine and head: standing, crouched or walking, not lying, riding or in the air.)
		_soldier.hit_time = hit_since if hit_at > 0 and hit_since < 0.8 and hit_dir != Vector3.ZERO and lie < 0.1 and not riding and _air < 0.5 else -1.0
		_soldier.hit_head = hit_in_head
		# A pump gun: the pump racked after each shot (SoldierModel.pump_stroke over the time between shots).
		_soldier.pump = SoldierModel.pump_stroke(float(Time.get_ticks_msec() - shot_at) / 1000.0 / maxf(weapon.data.fire_interval(), 0.05)) if weapon.data.pellets > 1 else 0.0
		# (Stepping round on the spot: the sidestep at the pace the feet go round.)
		var step_pace := _turn_step if _soldier._tactical and _speed < 0.4 and lie < 0.1 and crouch < 0.5 else 0.0
		_soldier.animate(maxf(_speed, step_pace) * (1.0 - _air), crouch, pitch, 1.48 * lie, _raised)
		# Injured (seen by everyone: health rides in the snapshot): the body dips and leans on the
		# hurt leg's step, a step about every LIMP_STRIDE metres.
		if limping() and not riding and lie < 0.1 and _speed > 0.3:
			_limp_t += _speed * dt * TAU / LIMP_STRIDE
			var hurt_step := maxf(sin(_limp_t), 0.0) * clampf(_speed / maxf(cfg.run_speed, 0.1), 0.3, 1.2)
			vpos.y -= hurt_step * LIMP_BODY_DIP
			vrot.z += hurt_step * LIMP_BODY_ROLL
		# Running hard: the body leans into it, more the faster (it ran bolt upright, as it stands;
		# the owner, Nov 16: "the running"). Eased in and out; not lying, riding or in the air.
		var lean_to := 0.0
		if not riding and lie < 0.1 and _air < 0.3:
			lean_to = RUN_LEAN * clampf((_speed - cfg.run_speed * 0.9) / maxf(cfg.sprint_speed - cfg.run_speed * 0.9, 0.1), 0.0, 1.0)
		_run_lean = lerpf(_run_lean, lean_to, 1.0 - exp(-6.0 * dt))
		vrot.x -= _run_lean + _jump_pitch
		# A roll out of a fast landing: one somersault forward about the hips.
		var rolled := roll_progress(_roll_seconds())
		if rolled > 0.0 and lie < 0.1 and not riding:
			vrot.x -= TAU * rolled
			vpos += Vector3(0.0, ROLL_PIVOT, 0.0) - Basis.from_euler(vrot) * Vector3(0.0, ROLL_PIVOT, 0.0)
	_visual.transform = Transform3D(Basis.from_euler(vrot), vpos)
	if viewmodel:
		# Looking through a scope: the scope view replaces the rifle. Another camera on (the killcam,
		# watching a teammate): the hands are not ours to see (the pistol stood over the watch card,
		# UI agent, Dec 13).
		viewmodel.visible = alive and camera.current and haven_left <= 0.0 and not in_plane and in_vehicle == 0 and not camera_held and (_tpp < 0.5 or _tpp_close) and not (weapon.data.scope and viewmodel.aim_shown > RangeHud.SCOPE_IN)
		viewmodel.update_pose(self, dt)
	# High in the drop the near clip moves out (drop_near): from 230 m the ground, the asphalt and
	# its paint lie a few centimetres apart, and with the eye's 3 cm near plane their depths tied and
	# the crossings and road edges flickered in stripes (the second developer's depth check, Dec 20:
	# 30 cm brought them back). Back to 3 cm well before the ground, and while the hands are drawn.
	if camera:
		var hands := viewmodel != null and viewmodel.visible
		var in_drop := freefall or chute
		var near := eye_near(in_drop, height_over_ground() if in_drop and not hands else 0.0, hands, _tpp > 0.5 and _tpp_open and not _tpp_close and in_vehicle == 0)
		if not is_equal_approx(camera.near, near):
			camera.near = near
	if med_view:
		var own_view: bool = viewmodel != null and viewmodel.visible
		med_view.update_med(loadout.heal_kind if alive and own_view else "", loadout.heal_left)
	if camera and not camera_held:
		# Spring for the camera punch: fast out, settles in about 0.15 s. Small steps keep it
		# stable through a long frame.
		var left := minf(dt, 0.1)
		while left > 0.0:
			var h := minf(left, Viewmodel.SPRING_STEP)
			_punch_vel += (-punch * 420.0 - _punch_vel * 34.0) * h
			punch += _punch_vel * h
			left -= h
		var r := weapon.recoil
		var feel := _camera_feel(dt)
		var b := Basis(Vector3.UP, yaw)
		var aside := FpsMovement.lean_offset(yaw, _lean_seen) + b * Vector3(0.0, 0.0, -PRONE_EYE_AHEAD * ProneDrop.ahead(prone_view))
		var rolled_view := sin(PI * roll_progress(_roll_seconds()))
		camera.position = _smooth + _between + Vector3(0.0, _eye - ROLL_VIEW_DIP * rolled_view, 0.0) + aside + b * feel["offset"]
		# Not through a wall: lying down the eye is PRONE_EYE_AHEAD out in front of the body and
		# leaning LEAN_OFFSET aside, both past the body's RADIUS, so face down at a wall or leaning
		# into one the eye was beyond it, in the house, and its walls (drawn from outside only) were
		# not there: the room and the windows standing in the air (the owner's phone, Dec 13: "some
		# houses show from inside"; tools/tpp_wall_check.gd's FP lines).
		var base := _smooth + _between + Vector3(0.0, _eye - ROLL_VIEW_DIP * rolled_view, 0.0)
		var none: Array[RID] = [get_rid()]
		camera.position = base + eye_out(get_world_3d().direct_space_state, global_position + base, camera.position - base, none, house_at)
		# Lean tilts the view; a slide tilts it a little too.
		var tilt := -_lean_seen * 0.14 + (0.06 if slide_left > 0.0 else 0.0) + ProneDrop.roll(prone_view)
		camera.rotation = Vector3(clampf(pitch + look_free.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT) + deg_to_rad(r.x) + punch.x + float(feel["pitch"]) + ProneDrop.pitch(prone_view, prone) - ROLL_VIEW_PITCH * rolled_view, yaw + look_free.x + deg_to_rad(r.y) + punch.y, punch.y * 0.5 + _roll + tilt + float(feel["roll"]))
		camera.fov = Settings.fov * lerpf(1.0 + 0.035 * _sprint_fov, weapon.data.ads_fov_factor, ease(viewmodel.aim_shown if viewmodel else weapon.ads, -1.8)) * lerpf(1.0, TPP_FOV, ease(_tpp, -1.6)) * (1.0 + _shot_open - _kill_close)
		_shot_open *= exp(-SHOT_OPEN_RATE * dt)
		_kill_close *= exp(-KILL_CLOSE_RATE * dt)
		if _vm_holder:
			var k := viewmodel_squeeze(camera.fov, get_viewport().get_visible_rect().size)
			_vm_holder.scale = Vector3(k, k, 1.0)
		if _tpp > 0.0:
			_place_tpp_camera()
			# (Pulled in against a wall this frame: the eye's own near plane at once, not a frame late.)
			if not _tpp_open and camera.near > NEAR and not (freefall or chute):
				camera.near = NEAR
		# At a technical's gun: behind the gunner's head along the aim, a little up and right, so
		# the shots (from the eyes, along the aim) go where the cross is.
		if at_mounted_gun():
			var aim_b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(pitch, -0.35, 0.6))
			camera.global_position = eye_position() + aim_b * Vector3(0.8, 0.75, 2.6)
			camera.global_basis = aim_b
		# Driving: behind and above the car, turned by the look (as PUBG's car camera).
		elif in_vehicle != 0 and vehicle_node:
			var round_car := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(pitch, -0.6, 0.3) - 0.22)
			camera.global_position = vehicle_node.global_position + Vector3.UP * 1.4 + round_car * Vector3(0.0, 0.0, 6.5)
			camera.look_at(vehicle_node.global_position + Vector3.UP * 1.2)
		# Aboard the plane (PUBG's): high over it and behind, looking down on it and the land below,
		# turned round it by the look.
		if in_plane and hold_on:
			_place_hold_camera()
		elif in_plane and ride_anchor != Vector3.INF:
			var round_plane := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, clampf(pitch, -0.9, -0.15) - 0.2)
			camera.global_position = ride_anchor + round_plane * Vector3(0.0, 0.0, PLANE_VIEW)
			camera.look_at(ride_anchor + Vector3.DOWN * 3.0)


## Aboard (the hold): from the front of the hold looking aft, turned a little by the look (its yaw
## against the plane's heading, its pitch against the boarding pitch); once running, behind the
## runner down the hold and out over the ramp (then the drop's own camera takes over).
func _place_hold_camera() -> void:
	var b := hold_frame.basis
	var heading := atan2(b.z.x, b.z.z)
	var turn := clampf(wrapf(yaw - heading, -PI, PI), -1.1, 1.1)
	var tilt := clampf(pitch + 0.3, -0.45, 0.4) - 0.1
	var seat_eye := hold_frame * HOLD_EYE
	var seat_basis := _aft_basis(b, turn, tilt)
	if plane_run <= 0.0:
		camera.global_position = seat_eye
		camera.global_basis = seat_basis
		return
	var spot := plane_spot(plane_run)
	var k := smoothstep(0.0, 0.35, plane_run)
	var behind := hold_frame * (spot + Vector3(0.0, 1.75, -2.6))
	var ahead := hold_frame * (spot + Vector3(0.0, 0.6, 6.0))
	camera.global_position = seat_eye.lerp(behind, k)
	camera.global_basis = seat_basis.slerp(Basis.looking_at(ahead - behind, Vector3.UP), k).orthonormalized()


## Looking aft in the plane `b`, turned `turn` from straight back and tilted `tilt`.
static func _aft_basis(b: Basis, turn: float, tilt: float) -> Basis:
	return b * Basis(Vector3.UP, PI + turn) * Basis(Vector3.RIGHT, tilt)


## How much the weapon in the hands is scaled across the screen (x and y in the camera's space)
## to look as at VIEWMODEL_FOV, for the view's field of view `fov` across the width of a screen
## `screen` pixels: the view's vertical half-angle tangent over the weapon's own.
static func viewmodel_squeeze(fov: float, screen: Vector2) -> float:
	var aspect := screen.x / maxf(screen.y, 1.0)
	return (tan(deg_to_rad(fov) * 0.5) / aspect) / tan(deg_to_rad(VIEWMODEL_FOV) * 0.5)


## Turning: the view rolls a little into the turn (TURN_ROLL radians per rad/s, at most
## TURN_ROLL_MAX), as a body leans into it; eased in and out, mostly gone aimed.
const TURN_ROLL := 0.006
const TURN_ROLL_MAX := 0.018


## The roll the view takes turning at `rate` rad/s (left positive): into the turn, limited.
static func turn_roll(rate: float) -> float:
	return clampf(rate * TURN_ROLL, -TURN_ROLL_MAX, TURN_ROLL_MAX)


## How far the eye bobs (metres) at `speed` m/s: most at a walk (the owner found walking flat, "as
## if 2D", without it), less running and least sprinting (the owner: "the camera steady while
## running", as the eyes keep the view still on a running body; the weapon shows the run).
const BOB_WALK := 0.03
const BOB_RUN := 0.012
static func bob_amount(speed: float, run_speed: float) -> float:
	var walk := clampf(speed / 1.4, 0.0, 1.0)
	var fast := clampf((speed - 1.6) / maxf(run_speed - 1.6, 0.1), 0.0, 1.0)
	return walk * lerpf(BOB_WALK, BOB_RUN, fast) * (0.6 if speed > run_speed * 1.15 else 1.0)


## Head bob with the steps, a dip on landing, a lean into strafes and turns, a wider view when
## sprinting and a flinch when hit. Returns {"offset": camera offset in the body's yaw frame}.
func _camera_feel(dt: float) -> Dictionary:
	var flat := Vector2(velocity.x, velocity.z).length()
	var steady := 1.0 - weapon.ads * 0.85
	if grounded and flat > 0.3:
		# On the footsteps (WeaponBob's stride, the footsteps' sounds' own): half a turn a step, so
		# the head dips as each foot is heard and the weapon in the hands dips with it. (It ran on
		# its own clock, two steps a second walking, three running, off the footsteps.)
		_bob_t += dt * flat / WeaponBob.stride(flat) * PI
	var amp := bob_amount(flat, cfg.run_speed) * steady
	var offset := Vector3(cos(_bob_t) * amp * 0.5, sin(_bob_t * 2.0) * amp, 0.0)
	# The head nods a little with each step and rolls from foot to foot, less as it runs (the eyes
	# hold the view steady; the weapon in the hands carries the run).
	var step_pitch := sin(_bob_t * 2.0) * amp * 0.2
	var step_roll := cos(_bob_t) * amp * 0.12
	# Injured: a limp, the head dropping on the hurt leg's step and leaning to it (LIMP_DIP, LIMP_ROLL
	# at a run, by the speed as the bob).
	if limping() and grounded and flat > 0.3:
		var hurt_step := maxf(cos(_bob_t), 0.0)
		var k := clampf(flat / maxf(cfg.run_speed, 0.1), 0.0, 1.2)
		offset.y -= hurt_step * LIMP_DIP * k
		step_roll += hurt_step * LIMP_ROLL * k
	# Landing: the harder the fall, the deeper the dip; it springs back.
	if not grounded:
		_fall_speed = maxf(-velocity.y, 0.0)
	elif not _was_grounded and _fall_speed > 2.0:
		_land_vel -= clampf(_fall_speed * 0.12, 0.0, 1.2)
		if _fall_speed > 3.5:
			Haptics.play("land", clampf(_fall_speed / 11.0, 0.35, 1.0))
	_was_grounded = grounded
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, Viewmodel.SPRING_STEP)
		_land_vel += (-_land * 140.0 - _land_vel * 18.0) * h
		_land += _land_vel * h
		left -= h
	offset.y += _land
	# Lean a little into a strafe.
	var side := velocity.dot(Basis(Vector3.UP, yaw) * Vector3.RIGHT)
	_roll = lerpf(_roll, clampf(-side * 0.006, -0.03, 0.03) * steady, 1.0 - exp(-8.0 * dt))
	var turn_rate := wrapf(yaw - _yaw_was, -PI, PI) / dt if _yaw_was != INF and dt > 0.0 else 0.0
	_yaw_was = yaw
	_turn_roll = lerpf(_turn_roll, turn_roll(turn_rate) * steady, 1.0 - exp(-6.0 * dt))
	_sprint_fov = move_toward(_sprint_fov, 1.0 if sprinting else 0.0, dt * 4.0)
	if hp < _cam_hp - 0.5 and alive:
		# Hit: the head snapped by the bullet, harder the more it took, away from where it came from
		# (it was the same random nudge for a graze as for a rifle round, from any side).
		var fresh := hit_dir != Vector3.ZERO and Time.get_ticks_msec() - hit_at < 300
		var along := Basis(Vector3.UP, yaw).inverse() * hit_dir.normalized() if fresh else Vector3.ZERO
		_punch_vel += hurt_punch(_cam_hp - hp, along)
		Haptics.play("hurt", clampf((_cam_hp - hp) / 30.0, 0.35, 1.0))
	_cam_hp = hp
	# Over a wall or up onto it: the head goes down to the hands on the edge, then up and over,
	# rolling to the side the legs swing to.
	if vault_left > 0.0 and not vault_dive:
		var vt := sin((1.0 - vault_left / maxf(vault_total, 0.01)) * PI)
		step_pitch -= VAULT_HEAD_DOWN * vt
		step_roll += VAULT_HEAD_ROLL * vt
	return {"offset": offset, "pitch": step_pitch, "roll": step_roll + _turn_roll}


## A door pushed open or shut by hand: how far the hand is out to it `t` seconds after (0..1): out
## at once, held, and back to the weapon by DOOR_PUSH_TIME.
const DOOR_PUSH_TIME := 0.55
## Taking something off the ground: how far into it (0..1) `t` s after: down, a moment, back up by PICK_TIME.
const PICK_TIME := 0.6
const PICK_BEND := 0.7
static func pick_reach(t: float) -> float:
	if t < 0.0 or t > PICK_TIME:
		return 0.0
	return smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(PICK_TIME * 0.5, PICK_TIME, t))
## The weapon of catalog entry `index` as it is carried on the body (null: none). A pistol of the
## owner's list taken as the long gun is not put on the back.
func _carried_weapon(index: int, on_back: bool) -> WeaponData:
	if index < 0 or index >= loadout.weapons.size():
		return null
	var d: WeaponData = loadout.weapons[index].data
	return null if on_back and d.category == "pistol" else d


## How close a wall is ahead of the body's weapon (0 none .. 1 touching): from the chest, along the
## aim, within WALL_REACH_BODY. (The weapon in the player's own hands answers a wall by its own
## length: Viewmodel.wall_pull.)
func _wall_ahead_body() -> float:
	if not is_inside_tree():
		return 0.0
	var from := global_position + Vector3(0.0, _eye - 0.2, 0.0)
	var dir := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * WALL_REACH_BODY, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return clampf(1.0 - (from.distance_to(hit["position"]) - 0.35) / (WALL_REACH_BODY - 0.35), 0.0, 1.0)
const WALL_REACH_BODY := 1.0
## Under fire, seen from outside: a round passing within DUCK_NEAR m of the head makes the body duck
## DUCK_DEPTH of a crouch, at once and back over half a second.
const DUCK_NEAR := 1.2
const DUCK_DEPTH := 0.3
static func duck_curve(t: float) -> float:
	if t < 0.0 or t > 0.55:
		return 0.0
	return smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.12, 0.55, t))


## Getting in or out of a car, seen from outside: how long the body takes from where it stood to the seat.
const RIDE_SHIFT_TIME := 0.45


## A landing seen from outside: how far down the knees go (0..1 of a crouch) for a fall at `speed`
## m/s (a jump's own landing, about 3 m/s, hardly; LAND_FULL and more, all the way).
const LAND_FROM := 3.5
const LAND_FULL := 9.0
## A hard landing (from LAND_HARD m/s down, all of it 3 m/s past): the body pitched forward
## LAND_LEAN rad and the left hand down on the ground ahead (LAND_HAND, the body's frame from the
## feet) to take it, over land_curve: a three-point landing (PUBG's and Call of Duty's hard
## landings; until Nov 27 the knees took any fall alone, the body upright).
const LAND_HARD := 7.0
const LAND_LEAN := 0.35
const LAND_HAND := Vector3(-0.22, 0.05, -0.55)


## A roll out of a fast landing (a parachutist's roll, PUBG's and Call of Duty's: the owner's "no
## roll on a fast landing"): coming down at LAND_ROLL_FROM m/s or more with LAND_ROLL_ACROSS m/s or
## more along the ground, short of a broken leg (cfg.fall_fracture_speed), the body tucks and turns
## one forward somersault over ROLL_TIME s. Presentation only: every peer sees it from the same fall
## and run; the fall's damage and the speed are the server's, as before.
const LAND_ROLL_FROM := 6.0
const LAND_ROLL_ACROSS := 2.5
const ROLL_TIME := 0.7
## The tuck (share of a full crouch) and the hip the body turns about (m over the feet).
const ROLL_TUCK := 0.85
const ROLL_PIVOT := 0.55
## The own view in a roll: down (radians) and the eye lowered (m) at the middle of it.
const ROLL_VIEW_PITCH := 0.9
const ROLL_VIEW_DIP := 0.45


static func rolls_on_landing(fall_speed: float, across_speed: float, fracture_speed: float) -> bool:
	return fall_speed >= LAND_ROLL_FROM and fall_speed < fracture_speed and across_speed >= LAND_ROLL_ACROSS


## How far round the roll is `t` s after touching down, 0..1 (eased in and out; 0 outside it).
static func roll_progress(t: float) -> float:
	if t <= 0.0 or t >= ROLL_TIME:
		return 0.0
	return smoothstep(0.0, 1.0, t / ROLL_TIME)


## The tuck of the roll `t` s after touching down: curled up at once, uncurled over the last 0.2 s.
static func roll_tuck(t: float) -> float:
	if t <= 0.0 or t >= ROLL_TIME:
		return 0.0
	return ROLL_TUCK * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(ROLL_TIME - 0.2, ROLL_TIME, t))


static func hard_landing(speed: float) -> float:
	return clampf((speed - LAND_HARD) / 3.0, 0.0, 1.0)
static func land_crush(speed: float) -> float:
	return clampf((speed - LAND_FROM) / (LAND_FULL - LAND_FROM), 0.0, 1.0)


## Its shape `t` seconds after touching down: down at once, held a moment, back up by 0.6 s.
## A landing hard enough to break a leg (cfg.fall_fracture_speed, the Unreal rules' fracture): the
## body does not spring back up but stays crumpled on its knees, pitched forward with the hand
## down, LAND_BROKEN_HOLD s before it comes up (onto the limp, leg_wound), over LAND_BROKEN_RISE s
## (until Nov 27 it was back up in 0.6 s, as from any hard landing, on a broken leg).
const LAND_BROKEN_HOLD := 1.1
const LAND_BROKEN_RISE := 0.7


static func broken_curve(t: float) -> float:
	if t < 0.0 or t > LAND_BROKEN_HOLD + LAND_BROKEN_RISE:
		return 0.0
	return smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(LAND_BROKEN_HOLD, LAND_BROKEN_HOLD + LAND_BROKEN_RISE, t))


## The last landing's shape now (land_curve, or broken_curve after a leg-breaking one).
func _roll_seconds() -> float:
	return float(Time.get_ticks_msec() - _roll_at) / 1000.0


func _land_shape() -> float:
	var t := float(Time.get_ticks_msec() - _land_at) / 1000.0
	return broken_curve(t) if _land_broken else land_curve(t)


static func land_curve(t: float) -> float:
	if t < 0.0 or t > 0.6:
		return 0.0
	return smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.18, 0.6, t))
## How long after the last sign of reviving the body still counts as at it (s).
const REVIVING_HOLD := 0.35
func reviving() -> bool:
	return Time.get_ticks_msec() - reviving_at < int(REVIVING_HOLD * 1000.0)
## Leaning, seen from outside: the body tips LEAN_TILT rad from the feet and the chest bends LEAN_BEND
## rad more at the waist, the head coming out about as far as the eye does (FpsMovement.LEAN_OFFSET).
## It all tipped 0.21 rad from the feet, stiff, the feet coming off the ground on one side.
const LEAN_TILT := 0.07
const LEAN_BEND := 0.4
## Where the hand goes for a door at `spot` from a body standing at `feet`: toward it from the left
## shoulder, but no further than an arm's length (pushed from a step away, the hand went for the door
## itself and the arm, stretched past its length, stayed by the body).
const DOOR_SHOULDER_UP := 1.38
const DOOR_ARM := 0.55
static func door_reach(feet: Vector3, spot: Vector3) -> Vector3:
	var shoulder := feet + Vector3(0.0, DOOR_SHOULDER_UP, 0.0)
	var to := spot - shoulder
	return shoulder + to.limit_length(DOOR_ARM)
static func door_push(t: float) -> float:
	if t < 0.0 or t > DOOR_PUSH_TIME:
		return 0.0
	return smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(DOOR_PUSH_TIME * 0.6, DOOR_PUSH_TIME, t))


## The camera's snap when hit (the punch spring's push: x up, y turned left), for `damage` points
## from a bullet going `along` (the body's frame: +z backwards, +x to its right; zero when not
## known, a fall or a blast: then straight up with a random turn).
const HURT_PUNCH := 5.0
static func hurt_punch(damage: float, along: Vector3) -> Vector2:
	var k := clampf(damage / 25.0, 0.4, 1.6) * HURT_PUNCH
	if along == Vector3.ZERO:
		return Vector2(randf_range(0.6, 1.0), randf_range(-0.5, 0.5)) * k
	# Shot from in front the head goes back and up; from the side it turns away.
	return Vector2(0.4 + 0.6 * clampf(along.z, 0.0, 1.0), -along.x * 1.2) * k


## The server's bodies (bots, other players): each step is taken note of in the tick it was made
## (the Range, this body's parent's parent, moves them earlier in the same tick). Noticed later,
## in the frame, a step was put a tick late whenever a frame ran two ticks, and the model drawn
## between steps jumped: 5.7-12.6% of frames (`--wow-hitch`, Riyadh, 6 bots, 50-60 fps) against
## 0.2% in the bodies' own steps. A jump of more than a few metres (a respawn) is not eased.
## The own body too, on a server and a client alike, and its camera with it: stepped 60 times a
## second and drawn at whatever the screen ran, the view moved one step on some frames and two on
## others (the owner's phone, Dec 13: "the movement stutters, all the time").
## Every how many ticks the server steps this body (a far bot's BOT_MOVES_FAR and the like; set by
## Range._run_bots): its model is eased across that many, not stopped after two (a bot stepping
## every 6 walked in jerks).
var step_every := 1
## All the players' own physics callbacks, µs (the cost probe's).
static var phys_cb_usec := 0
func _physics_process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_physics_cb()
	phys_cb_usec += Time.get_ticks_usec() - t0


func _physics_cb() -> void:
	# (A closed peer still counts as one: asking it is_server() raised an engine error each tick.)
	if not is_local and (not multiplayer.has_multiplayer_peer() \
			or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED \
			or not multiplayer.is_server()):
		return
	var pos := global_position
	if not pos.is_equal_approx(_step_cur[0]):
		var tick := float(Engine.get_physics_frames())
		var jump := pos.distance_to(_step_cur[0]) > 3.0
		_step_prev = [pos, tick - 1.0] if jump else _step_cur
		_step_cur = [pos, tick]


## Where the model is drawn relative to the body: between its last two steps (see
## _physics_process), by the time since the last tick.
func _between_steps() -> Vector3:
	if not is_local and (not multiplayer.has_multiplayer_peer() \
			or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED \
			or not multiplayer.is_server()):
		return Vector3.ZERO
	return _between_at(float(Engine.get_physics_frames()) + Engine.get_physics_interpolation_fraction())


func _between_at(now: float) -> Vector3:
	var pos := global_position
	# (Steps come every tick or every other, a far bot's every few; a body that stood still for a
	# while and set off again is eased over one step, not over the whole time it stood.)
	var span := clampf(float(_step_cur[1]) - float(_step_prev[1]), 1.0, maxf(2.0, float(step_every)))
	var a := clampf((now - float(_step_cur[1])) / span, 0.0, 1.0)
	return (_step_prev[0] as Vector3).lerp(_step_cur[0], a) - pos


## Where the model of a body the server steps every few ticks (step_every) stands this tick: its
## position eased between its last two steps, as _between_steps draws it. Bullets are tested against
## this (Range records it in the history), so the far bot that is shot is the one drawn.
func drawn_position() -> Vector3:
	if step_every <= 1:
		return global_position
	return global_position + _between_at(float(Engine.get_physics_frames()))


## The own rifle and med in hand go with the life: down, the per-frame update stops early, and
## they stayed drawn on the death screen behind the killer's card (v16).
func _hands_away() -> void:
	if viewmodel:
		viewmodel.visible = false
	if med_view and med_view.is_node_ready():
		med_view.update_med("", 0.0)


func _set_down(down: bool) -> void:
	_down = down
	if not down:
		_soldier.revive()
		return
	# Away from the killing shot if one was seen just now, else backwards.
	var push := Basis(Vector3.UP, yaw) * Vector3.BACK * 1.5
	if Time.get_ticks_msec() - hit_at < 600:
		push = hit_dir.normalized() * 3.0
	var moving := Vector3(velocity.x, 0.0, velocity.z)
	if moving.length() < 0.2:
		moving = (global_position - _last_pos) / maxf(get_process_delta_time(), 0.001)
	_soldier.die(moving.limit_length(6.0), push)


## Third person: from the eyes back over the right shoulder, pulled in front of a wall that would
## come between.
func _place_tpp_camera() -> void:
	var eye := global_position + camera.position
	# Further back for the drop, so the falling body (and over it the parachute) is in view.
	var far := 2.6 if chute else (2.0 if freefall else 1.0)
	# Just out of the door: further back, the jump and the plane flying on both in view.
	if freefall and _exit_seen > 0.0:
		far = lerpf(2.0, 4.0, ease(_exit_seen / EXIT_SHOW, 0.6))
	# Looking up, the spot over the shoulder swings down only as far as TPP_UP_SWING; the view still
	# turns up (it swung with the whole look: at 55 degrees up the camera was 0.3 m off the ground,
	# the pack filling the screen; the owner's phone, Oct 31). Looking down it swings all the way.
	var r := camera.rotation
	var swing := Basis.from_euler(Vector3(minf(r.x, TPP_UP_SWING), r.y, r.z), camera.rotation_order)
	# Crouched, a little higher over the head (tpp_lift): the pack's top was over the crouched head.
	var crouch := clampf(remap(_eye_up, EYE_STAND, EYE_CROUCH, 0.0, 1.0), 0.0, 1.0)
	var k := ease(_tpp, -1.6)
	# First out to the shoulder, then back from there (the shoulder cameras' way): in one line from
	# the eyes a wall behind pulled the camera in onto the back of the head, the helmet and pack
	# filling the screen (the tester, Damascus, by a mosque's wall, Dec 19); from the shoulder the
	# head stays to one side and the middle of the screen clear.
	var side := (swing * Vector3(TPP_OFFSET.x, TPP_OFFSET.y, 0.0) * far + Vector3.UP * tpp_lift(crouch)) * k
	var back := swing * Vector3(0.0, 0.0, TPP_OFFSET.z) * far * k
	if side.length() + back.length() < 0.01:
		_tpp_open = false
		return
	var moved := tpp_place(get_world_3d().direct_space_state, eye, side, back, [get_rid()], house_at)
	_tpp_open = moved.length() >= (side + back).length() - 0.05
	# Neither room beside nor behind: the body would fill the view, so the first-person one; so too
	# with the camera close behind the head and little to its side, the head in the middle of the
	# screen (a little more room asked to go back, so it does not flick at the edge).
	_tpp_close = _tpp > 0.5 and tpp_too_close(moved, swing * Vector3.FORWARD, _tpp_close)
	camera.position += moved


## How far the third-person camera may go from `eye` along `dir` (up to `reach`): clear_reach, and
## then not into a house the player is not in. Through an open house's doorway or a wall with no
## collision behind it, the rays met nothing and the camera stood in the room, looking at the
## player through the wall from inside (the owner's phone, Dec 13: "you see the houses from inside";
## tools/tpp_wall_check.gd: Damascus 17 of 5616 views by its walls). It stops HOUSE_MARGIN short of
## the first footprint along the way.
## On a touch screen (NetInput.TOUCH) the kick is this share of a mouse's, and the spread this.
const TOUCH_KICK := 0.65
## Empty hands (the weapon put away: Loadout.holstered) run this much faster (PUBG's fists).
const HOLSTER_SPEED := 1.06
const TOUCH_SPREAD := 0.8
const HOUSE_MARGIN := 0.35
const HOUSE_STEP := 0.15


## Whether the third-person camera, `moved` from the eyes looking along `fwd`, is too close behind
## the head to show the body: under 0.6 m out, or under TPP_HEAD_NEAR with the head within
## TPP_HEAD_SIDE of the line of sight (from close, a bit more: `was` close).
const TPP_HEAD_NEAR := 1.6
const TPP_HEAD_SIDE := 0.3
static func tpp_too_close(moved: Vector3, fwd: Vector3, was: bool) -> bool:
	var more := 1.15 if was else 1.0
	var d := moved.length()
	if d < 0.6 * more:
		return true
	var lateral := (moved - fwd * moved.dot(fwd)).length()
	return d < TPP_HEAD_NEAR * more and lateral < TPP_HEAD_SIDE * more


## Where the third-person camera goes from `eye`: out `side` to the shoulder as far as it may, then
## `back` from there as far as it may (tpp_reach for each).
static func tpp_place(space: PhysicsDirectSpaceState3D, eye: Vector3, side: Vector3, back: Vector3, exclude: Array[RID], house: Callable) -> Vector3:
	var moved := Vector3.ZERO
	if side.length() > 0.01:
		moved = side.normalized() * tpp_reach(space, eye, side.normalized(), side.length(), exclude, house)
	if back.length() > 0.01:
		moved += back.normalized() * tpp_reach(space, eye + moved, back.normalized(), back.length(), exclude, house)
	return moved


static func tpp_reach(space: PhysicsDirectSpaceState3D, eye: Vector3, dir: Vector3, reach: float, exclude: Array[RID], house: Callable) -> float:
	var out := clear_reach(space, eye, dir, reach, exclude)
	if not house.is_valid() or bool(house.call(Vector2(eye.x, eye.z))):
		return out
	var t := HOUSE_STEP
	while t <= out + HOUSE_MARGIN:
		var q := eye + dir * t
		if bool(house.call(Vector2(q.x, q.z))):
			return clampf(t - HOUSE_MARGIN, 0.0, out)
		t += HOUSE_STEP
	return out


## The first-person eye's offset `off` from the body's middle at the eye's height `centre`, cut short
## of a wall (EYE_WALL before it) or of a house the body is not in (HOUSE_MARGIN before its
## footprint).
const EYE_WALL := 0.12
static func eye_out(space: PhysicsDirectSpaceState3D, centre: Vector3, off: Vector3, exclude: Array[RID], house: Callable) -> Vector3:
	var reach := off.length()
	if reach < 0.01:
		return off
	var dir := off / reach
	var q := PhysicsRayQueryParameters3D.create(centre, centre + dir * (reach + EYE_WALL), 1)
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	var got := reach
	if not hit.is_empty():
		got = clampf(centre.distance_to(hit["position"]) - EYE_WALL, 0.0, reach)
	if house.is_valid() and not bool(house.call(Vector2(centre.x, centre.z))):
		var t := HOUSE_STEP * 0.5
		while t <= got + HOUSE_MARGIN:
			var p := centre + dir * t
			if bool(house.call(Vector2(p.x, p.z))):
				got = clampf(t - HOUSE_MARGIN, 0.0, got)
				break
			t += HOUSE_STEP * 0.5
	return dir * got


## How far a camera may go from `eye` along `dir` (up to `reach`) without entering a wall: five
## rays (the middle and four 0.15 m round it, so the view does not graze a wall beside the line);
## it stops 0.3 m short of the nearest wall they meet. (It was one ray, and then at least 0.2 m out
## whatever the wall's distance; a ball swept instead slipped through the houses' thin walls into
## the rooms.) Also the spectator's camera (SpectateCam).
static func clear_reach(space: PhysicsDirectSpaceState3D, eye: Vector3, dir: Vector3, reach: float, exclude: Array[RID]) -> float:
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.95 else Vector3.RIGHT
	var up := side.cross(dir)
	var nearest := reach + 0.3
	for off: Vector3 in [Vector3.ZERO, side * 0.15, -side * 0.15, up * 0.15, -up * 0.15]:
		var q := PhysicsRayQueryParameters3D.create(eye + off, eye + off + dir * (reach + 0.3), 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			nearest = minf(nearest, (eye + off).distance_to(hit["position"]))
	return clampf(nearest - 0.3, 0.0, reach)


func set_third_person(on: bool) -> void:
	third_person = on
	if on and _soldier == null:
		_soldier = SoldierModel.new()
		_soldier.manner = SoldierModel.manner_for(peer_id)
		_soldier.team = team
		_soldier.outfit = outfit
		_visual.add_child(_soldier)


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	# The local player sees only the first-person rifle; others see a soldier.
	if not is_local:
		_soldier = SoldierModel.new()
		_soldier.set_meta("far", Quality.soldier_far(Settings.graphics))
		_soldier.manner = SoldierModel.manner_for(peer_id)
		_soldier.team = team
		_soldier.outfit = outfit
		_visual.add_child(_soldier)


## What the arms are doing instead of holding the weapon, for the third-person model.
func _arm_action() -> String:
	if loadout.holstered and loadout.punch_left > 0.0:
		return "punch_l" if loadout.punch_side == 1 else "punch"
	if vault_left > 0.0 and not vault_dive and vault_total > FpsMovement.VAULT_TIME:
		return "climb"
	if loadout.cook > 0.0:
		return "cook"
	if loadout.throw_left > 0.0:
		return "throw"
	if _revive_seen > 0.0:
		return "revive"
	if loadout.heal_left > 0.0:
		# (A syringe and pills are seen as themselves: SoldierModel's "inject" and "pills".)
		return {"syringe": "inject", "pills": "pills"}.get(loadout.heal_kind, "heal")
	if weapon and weapon.is_reloading():
		# A shell at a time (a shotgun): its own move, the gun kept down across the shells.
		return "reload_shell" if weapon.data.reload_per_round else "reload"
	return ""


func _arm_amount() -> float:
	match _arm_action():
		"punch", "punch_l":
			return punch_reach(1.0 - loadout.punch_left / Loadout.PUNCH_TIME)
		"climb":
			# Hands up at once, let go as the body comes over the edge.
			return clampf(vault_left / vault_total * 2.5, 0.0, 1.0)
		"cook":
			return clampf(loadout.cook * 6.0, 0.0, 1.0)
		"throw":
			return clampf(loadout.throw_left / Loadout.THROW_RECOVER * 1.5, 0.0, 1.0)
		"reload", "reload_shell":
			# How far into it (its time left, of the weapon's reload time).
			return clampf(1.0 - weapon.reload_left / maxf(weapon.data.reload_time, 0.1), 0.0, 1.0)
		"revive":
			return _revive_seen
		"heal", "inject", "pills":
			# In over a quarter second from the start, out over the last quarter.
			var total := Loadout.use_time(loadout.heal_kind)
			return clampf(minf(total - loadout.heal_left, loadout.heal_left) * 4.0, 0.0, 1.0)
	return 0.0


## How far out a punch is (0 in the guard .. 1 at full reach) `t` of the way through it (0..1):
## out fast over the first third, held a moment, back over the rest.
static func punch_reach(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	if t < 0.3:
		return ease(t / 0.3, 0.5)
	if t < 0.4:
		return 1.0
	return 1.0 - smoothstep(0.4, 1.0, t)


func set_side(s: int) -> void:
	if _soldier:
		_soldier.set_side(s)


func set_team(t: int) -> void:
	if t == team:
		return
	team = t
	if _soldier:
		_soldier.set_team(t if look < 0 else look)
	_sleeves()


## The first-person arms' sleeves in what the soldier wears, as the body is: the outfit outside
## team matches, the team's issued uniform in them (ArmSleeves).
func _sleeves() -> void:
	if viewmodel:
		viewmodel.set_outfit(outfit if team < 0 and look < 0 else {})


## What this player wears outside team matches (Outfits; Range sets it: the local player's own
## from the settings, the others' as the server passed them on, bots' by their id).
var outfit := {}
func set_outfit(o: Dictionary) -> void:
	outfit = Outfits.clean(o)
	if _soldier:
		_soldier.set_outfit(outfit)
	if viewmodel:
		viewmodel.set_paint(String(outfit["gun"]))
		_sleeves()
	if _canopy:
		ChuteModel.repaint(_canopy, String(outfit["chute"]))


## The uniform worn, when it is not the team's (-1: the team's): a story's mercenaries wear their
## own dark one (SoldierModel's textures `_team2`). Looks only; the team is unchanged.
var look := -1
func set_look(l: int) -> void:
	if l == look:
		return
	look = l
	if _soldier:
		_soldier.set_team(team if l < 0 else l)


## World position of the third-person muzzle, for other players' muzzle flashes.
func muzzle_position() -> Vector3:
	if _soldier:
		return _soldier.muzzle_global()
	return eye_position()


## The way a body moving at `motion` (m/s, world x and z) goes off a facing `yaw` (radians, + to
## its left; 0 straight ahead).
static func leg_off(yaw: float, motion: Vector2) -> float:
	var facing := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	return atan2(-(facing.x * motion.y - facing.z * motion.x), facing.x * motion.x + facing.z * motion.y)
