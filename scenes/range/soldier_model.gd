class_name SoldierModel
extends Node3D
## A Microsoft Rocketbox person (MIT) with Rocketbox motion-capture locomotion blended by ground
## speed. Armed (players): both hands on the rifle by two-bone IK, the rifle follows the aim
## pitch. Unarmed (townspeople): arms swing with the clip. Presentation only: hits use Hitscan.

const DIR := "res://assets/characters/%s/"
const ANIMS := {
	"idle": "res://assets/characters/animations/m_idle_neutral_01.fbx",
	# (The brisker walk, 1.35 m/s: the game's walk is 1.4 to 1.6, and the first, 1.01 m/s, had to
	# be played half as fast again to keep up.)
	"walk": "res://assets/characters/animations/m_walk_neutral_02.fbx",
	"run": "res://assets/characters/animations/m_run_neutral_01.fbx",
	"sprint": "res://assets/characters/animations/m_run_fast_01.fbx",
	"crouch": "res://assets/characters/animations/m_crouch_idle.fbx",
}
## Women use their own idle and walk; run and crouch fall back to the shared clips.
const FEMALE_ANIMS := {
	"idle": "res://assets/characters/animations/f_idle_neutral_01.fbx",
	"walk": "res://assets/characters/animations/f_walk_neutral_01.fbx",
}
const CLIPS := "res://assets/characters/animations/%s.fbx"
## Clips made for this skeleton from Quaternius's Universal Animation Library (CC0, the owner's
## download) by tools/bake_ual.gd: name -> file. Their "speed" meta is the ground speed their feet
## step at.
const UAL := {"crouch_walk": "res://assets/characters/animations/ual/crouch_walk.res",
	"drive": "res://assets/characters/animations/ual/drive.res", "sit": "res://assets/characters/animations/ual/sit_idle.res",
	"slide": "res://assets/characters/animations/ual/slide.res",
	"jump_start": "res://assets/characters/animations/ual/jump_start.res",
	"jump_air": "res://assets/characters/animations/ual/jump_loop.res",
	"jump_land": "res://assets/characters/animations/ual/jump_land.res",
	"hit_chest": "res://assets/characters/animations/ual/hit_chest.res",
	"hit_head": "res://assets/characters/animations/ual/hit_head.res",
	"kneel": "res://assets/characters/animations/ual/kneel.res",
	"climb_up": "res://assets/characters/animations/ual/climb_up.res",
	"swim": "res://assets/characters/animations/ual/swim.res", "tread": "res://assets/characters/animations/ual/tread.res",
	"fold_arms": "res://assets/characters/animations/ual/fold_arms.res", "talk": "res://assets/characters/animations/ual/talk.res"}
## Played once, not looped (the rest of UAL loop).
const UAL_ONCE := ["jump_start", "jump_land", "hit_chest", "hit_head"]
## A jump seen from outside (Quaternius's jump, UAL 1, CC0; until Dec 12 the knees were only drawn
## up by a share of the crouch, the legs straight under a body standing in the air). In the air the
## hips and legs take held poses cut from the clips, by how fast the body rises or falls: pushing
## off (`jump_push`, the take-off JUMP_PUSH_AT s in), knees drawn right up over the top
## (`jump_tuck`, JUMP_TUCK_AT s in), one leg let down coming down (the air loop) and both reaching
## for the ground (`jump_down`, the landing's first frame). Jumping at a run the legs keep the
## sprint's stride in the air instead (`jump_stride`, the sprint JUMP_STRIDE_AT s in: one leg
## forward, one back, as a runner clears a ditch), reaching down again for the ground. The upper
## body, the weapon and the hands stay as on the ground. Touching down, the landing clip's knees
## take it.
const JUMP_PUSH_AT := 0.15
const JUMP_TUCK_AT := 0.3
const JUMP_STRIDE_AT := 0.2
## The body's rise (m/s) at which the push-off pose is all there is (a jump leaves at about 3.2),
## and its fall at which the reaching pose is.
const JUMP_RISE_FULL := 2.5
## The air loop's place between the top and the reaching pose (of the fall's -1).
const JUMP_AIR_AT := -0.55
## How much of the held poses' own hip turn is kept (hips_toward).
const JUMP_HIPS_KEEP := 0.35
## The landing clip from LAND_CLIP_FROM s, at LAND_CLIP_RATE times its pace, for LAND_CLIP_SPAN s
## of the game's time, eased out over its last LAND_CLIP_FADE.
const LAND_CLIP_FROM := 0.06
const LAND_CLIP_RATE := 1.35
const LAND_CLIP_SPAN := 0.55
const LAND_CLIP_FADE := 0.25
## The bones the jump's poses (and the landing) move: the hips and the legs.
const LEG_BONES := ["Bip01 Pelvis", "Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 L Toe0",
	"Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot", "Bip01 R Toe0"]
## In a jump (set by NetPlayer): 0 on the ground .. 1 in the air (eased), the body's rise (m/s,
## down negative) and how much of a run it was jumped from (0 on the spot .. 1 sprinting ahead).
var air := 0.0
var air_rise := 0.0
var air_run := 0.0
## Touching down: seconds since (negative: none under way) and how hard (0..1).
var land_time := -1.0
var land_weight := 0.0
var _has_jump := false
## The armed soldier's tactical clips (100STYLE's Swat takes, Ian Mason, CC BY 4.0, cut and
## baked by tools/animation/style100.sh): library name -> file. A ready stance; a walk and a jog
## each ahead, back and to both sides (one gait cycle each, a set's clips as long as each other and
## starting on the same foot, so blended for a diagonal they step together). Each clip's "feet"
## meta is the ground velocity (x left, y ahead, m/s) its planted foot keeps to, measured on this body.
## (Before them the soldier walked as a townsman, the rifle held on by the hands; backwards the walk
## played backwards; sideways the legs walked ahead turned to the side: "the player in third person,
## you feel it is a game with nothing real in it", the owner, Nov 16.)
const TACTICAL := {"tac_idle": "swat_idle", "tac_walk": "swat_walk", "tac_walk_back": "swat_walk_back",
	"tac_walk_left": "swat_walk_left", "tac_walk_right": "swat_walk_right", "tac_jog": "swat_run",
	"tac_jog_back": "swat_run_back", "tac_jog_left": "swat_run_left", "tac_jog_right": "swat_run_right"}
## (100STYLE's crouched takes are a hunched walk at standing height, not the game's crouch: not used.)
const TACTICAL_DIR := "res://assets/characters/animations/style100/%s.res"
## How far round (of its cycle) each tactical clip is turned so its feet land with the clip ahead's
## (the left planted at the start, the right halfway). The cut cycles did not all start on the same
## foot: the jog to the right is the left's mirror, its right foot down where the jog ahead has its
## left, and the backpedals came a fifth of a step early; blended for a diagonal, the two clips' feet
## then pulled against each other and the planted foot slid (tools/foot_slide.gd -- way=-45: the foot
## at 0.49 m/s under a body at 0.8, drifting across at 0.16; the owner, Dec 12: "as if he slides").
## Measured by matching which foot is planted through each clip to the clip ahead's.
const TACTICAL_PHASE := {"tac_walk_back": 0.219,
	"tac_jog_back": 0.188, "tac_jog_left": -0.078, "tac_jog_right": 0.297}
## Off: the clips as cut, for a before/after (tools/slide_clip.gd's "old"; set before any model).
static var phase_fix := true
## Townspeople: several clips per role; each person keeps one per role (see `variant`), so a
## crowd does not move in step.
const CIVILIAN := {
	false: {
		"walk": ["m_walk_neutral_01", "m_walk_neutral_02", "m_walk_slow_01", "m_walk_stroll_01"],
		"idle": ["m_idle_neutral_01", "m_idle_neutral_02"], "look": ["m_idle_look_around_01"],
		"wait": ["m_idle_waiting_01"], "talk": ["m_gestic_talk_neutral_01", "m_gestic_talk_relaxed_01"],
		"listen": ["m_gestic_listen_neutral_01", "m_gestic_listen_accept_01"], "shop": ["m_gestic_thoughtful_01"],
		"sit": ["m_sit_chair_idle_neutral_01", "m_sit_chair_idle_look_around"],
	},
	true: {
		"walk": ["f_walk_neutral_01", "f_walk_stroll_01", "f_walk_slow_01"],
		"idle": ["f_idle_neutral_01", "f_idle_neutral_02"], "look": ["f_idle_look_around_01"],
		"wait": ["f_idle_neutral_02"], "talk": ["f_gestic_talk_neutral_01"], "listen": ["f_gestic_listen_neutral_01"],
		"shop": ["f_gestic_thoughtful_01"], "sit": ["f_sit_chair_idle_neutral_01"],
	},
}
## Actions a townsperson can be doing (sent by the server as an index into this list).
const ACTIONS := ["move", "look", "wait", "talk", "listen", "shop", "sit"]
## Ground speed (m/s) at which each clip plays at its natural rate.
## What the walk, run and sprint were taken to travel (m/s) when a clip's own could not be measured.
## Measured (the root's travel over the loop, `_strip_root_motion`), the default soldier's are
## 1.01, 2.88 and 5.83: with these fixed numbers the feet slid by a quarter walking and a fifth
## running (`gait_speeds`).
const CLIP_SPEED := {"walk": 1.4, "run": 3.6, "sprint": 6.0}
## How fast the planted foot goes back under the armed soldier in the walk, run and sprint clips at
## their natural rate (m/s), measured with tools/foot_slide.gd -- old natural. The clips' own root
## travel (1.35, 2.88, 5.84: what gait_speeds reads) is not what the feet do on this body ("the player
## slides, he does not walk", the owner, Nov 16). (Measured again Nov 24 with the tree advanced only by
## the tool: it had also advanced itself each frame, so the feet measured went 40 % faster than the
## clips played, and these were 1.75, 4.24, 6.67: in the game the feet went back 29 % slower than the
## body, which slid forward over them at a run.) Measure again when the body or a clip changes.
const SOLDIER_FEET := [1.22, 2.97, 4.69]
## The crouch walk's (tools/foot_slide.gd -- crouch natural: 0.66 m/s at its own pace; 1.25 before).
const SOLDIER_CROUCH_FEET := 0.88
## The hold, in the model's space (metres, facing -Z): stock at the right shoulder, right hand on
## the grip, left hand on the handguard.
const RIGHT_HAND := Vector3(0.13, 1.29, -0.13)
const LEFT_HAND := Vector3(0.03, 1.31, -0.4)
const RIFLE_CENTRE := Vector3(0.13, 1.33, -0.3)
## The shotgun's own hold: its middle where the rifle's is, so that its butt (0.46 m behind its
## middle, 4 cm more than the carbine's) is in the shoulder, not out behind it; the right wrist
## behind and under its pistol grip (which hangs 4 cm lower than the carbine's), the hand up round
## it; the left wrist under the pump, 10 cm further forward than on the rifle's handguard.
## (Until Nov 27 it was held 6 cm further back and the hands were the rifle's: the butt went
## through the shoulder and stood out behind it, the right hand was on the trigger guard and the
## left behind the pump. Another 6 cm forward the butt is against the shoulder's front, but the
## pump is then out of the left arm's reach: tried, tools/soldier_preview.gd.)
const SHOTGUN_CENTRE := Vector3(0.13, 1.33, -0.3)
const SHOTGUN_RIGHT_HAND := Vector3(0.15, 1.21, -0.09)
const SHOTGUN_LEFT_HAND := Vector3(0.085, 1.27, -0.5)
## The shotgun's loading port from its middle (the left hand brings each shell up to it).
const SHOTGUN_PORT := Vector3(-0.03, -0.11, -0.01)
## The low ready: the muzzle this far below the level (radians), turned about the stock's end
## inside the torso so it stays hidden (turned about the chest's middle or the shoulder, the long
## stock rose out through the back).
const LOW_READY := 0.42
const SHOULDER := Vector3(0.13, 1.35, 0.1)
## Raised to aim, the rifle comes up into the shoulder pocket with its sight under the eye (it was
## held out at chest height, the sight a hand's width below the eye, the head looking over it):
## up, a little in towards the middle and back (model space, metres), with the head's cheek dip
## meeting it (head_turn).
const SHOULDERED := Vector3(-0.03, 0.11, 0.03)
## Pistol held out at eye level in both hands (model space); the hands relative to it.
const PISTOL_CENTRE := Vector3(0.05, 1.47, -0.5)
## The 1911's magazine bone from the hold's grip centre (model space, set by eye).
const PISTOL_GRIP_SHIFT := Vector3.ZERO
const PISTOL_RIGHT_HAND := Vector3(0.02, -0.07, 0.11)
const PISTOL_LEFT_HAND := Vector3(-0.04, -0.09, 0.09)

static var _libraries := {}

var _walk_speed := 1.3
## The armed body's walk, run and sprint speeds (gait_speeds of its own clips).
var _gait := [1.4, 3.6, 6.0]
var _gait_x := 0.0
var _run_speed := 3.6
var _action := "move"

## Avatar folder under assets/characters, e.g. "military_male_01" or "female_adult_04".
var avatar_name := "military_male_01"
var armed := true
## Unarmed only: blend in a crouch (crouch_amount) and throw a right-hand punch (punch), as the
## life-mode player does. Set before the model enters the tree; townspeople leave it off.
var crouchable := false
var _punch_ik: TwoBoneIK3D
var female := false
## Picks this person's clip for each civilian role.
var variant := 0
## How this one carries himself (manner_for): set before the model enters the tree, else he stands
## as everyone did. The owner: "everyone moves the same"; each soldier, player or bot, now has his
## own lean, head, breath, rifle carry and glances round when standing.
var manner := {}
## Traditional dress over the avatar (see Garment.dress); empty keeps the avatar's own clothes.
var dress := {}
## Team match: 0 or 1 wears that team's camo (tools/team_camo.py), -1 the avatar's own.
var team := -1
var skeleton: Skeleton3D
## When set, the owner advances the animation itself with step_animation() (crowds use this to
## update distant people less often).
var manual_animation := false
var _player: AnimationPlayer
var _tree: AnimationTree
var _aim_pivot: Node3D
var _rifle: Node3D
var _pistol: Node3D
var _shotgun: Node3D
## The long gun hidden at death (it lies on the ground as a pickup), shown again on revive.
var _hidden_held: Node3D
## The marksman rifle's scope on the rifle, and the red dot it replaces.
var _scope: Node3D
## The marksman rifle (the pack's M14, under _rifle, shown instead of the carbine's parts), its muzzle
## (_rifle space), magazine and cycling bolt (Viewmodel._find_slide); the carbine's own magazine.
## The long guns from the pack held instead of the carbine, by "model" or "model|scope" (_long_gun);
## the one in the hands ({} the carbine); the carbine's own parts, trigger and magazine.
var _long_guns := {}
## The pack's pistols by model ("1911" the built-in one's), and the list pistol in the hands ("" none).
var _short_guns := {}
var _list_pistol := ""
var _long := {}
var _long_key := ""
var _carbine_parts: Array[Node] = []
var _carbine_trigger := Vector3.ZERO
var _carbine_mag: Node3D
var _carbine_mag_rest := Transform3D.IDENTITY
var _red_dot: Node3D
var _pistol_muzzle := Vector3.ZERO
## 0 the rifle in the hands, 1 the pistol.
var _slot := 0
## Weapon catalog entry in the hands.
var _held := 0
var _right_target: Marker3D
var _left_target: Marker3D
## Where the hands rest on the weapon in the hands (aim pivot space), set by set_weapon.
var _right_rest := Vector3.ZERO
var _left_rest := Vector3.ZERO
## A move the arms make instead of holding the weapon (see set_action) and how far into it.
var _arm := ""
var _arm_amount := 0.0
## How far crouched the body is drawn (0..1, from animate), for hands placed by height.
var _crouch_seen := 0.0
## A grenade in the right hand while it is cooked (it leaves the hand on the throw).
var _hand_grenade: Node3D
var _hand_syringe: Node3D
var _hand_pills: Node3D
var _ik: TwoBoneIK3D
## The fingers round what is held (BodyGrip); open with nothing in the hands.
var _grip: BodyGrip
## Falling free out of the plane (set by the body: NetPlayer.freefall, eased), 0..1: a skydiver's
## box position on the body NetPlayer tips belly-down (Call of Duty's and PUBG's free fall): the
## chest arched back, the upper arms out to the sides with the forearms up beside the head, the
## knees bent and the shins up behind, the legs side by side.
## (Until Nov 27 the standing pose was only tipped over: the arms straight out like a cross and the
## legs in the tactical stance's stride, one forward and one back, as if walking on the air.)
var fall := 0.0
## The arch (the chest's bend back, as looking up bends it; radians), the hands' places (the
## model's own frame: X to his right, Y from his feet to his head, -Z his front, the belly) and
## where the elbows are drawn out to; the right foot's place (the left's mirrored) and where the
## knees are drawn to (his front: the ground's way when he is tipped).
const FALL_ARCH := 0.3
## Knocked down (`downed` 1, lying): the chest arched up off the ground on the forearms and the head
## raised to look ahead, so a knocked body reads apart from one lying to shoot and from the dead.
const DOWNED_ARCH := 0.35
const DOWNED_HEAD_UP := 0.45
var downed := 0.0
var _downed_seen := 0.0



## The back's bend and the head's pitch (x, y) `k` of the way (0..1, eased) to knocked down.
static func downed_lift(bend: float, head_up: float, k: float) -> Vector2:
	var dk := ease(clampf(k, 0.0, 1.0), -1.6)
	return Vector2(lerpf(bend, DOWNED_ARCH, dk), head_up + DOWNED_HEAD_UP * dk)
const FALL_RIGHT_HAND := Vector3(0.56, 1.6, -0.12)
const FALL_RIGHT_ELBOW_POLE := Vector3(1.4, 1.3, 0.1)
const FALL_RIGHT_FOOT := Vector3(0.25, 0.58, 0.32)
const FALL_RIGHT_KNEE_POLE := Vector3(0.36, 0.6, -1.2)
## The parachute's flare (set by the body: NetPlayer's flare under the canopy, eased), 0..1: both
## steering lines pulled down to the hips, the legs together with the knees a little bent and the
## feet a little ahead, ready for the ground (a parachutist's landing; until Nov 27 the body hung
## straight under the canopy, the hands over the shoulders, to the ground). The right hand's
## place and foot's place and where the knees are drawn to, in the model's frame (as FALL_*).
var flare := 0.0
const FLARE_RIGHT_HAND := Vector3(0.24, 1.02, -0.12)
const FLARE_RIGHT_FOOT := Vector3(0.09, 0.14, -0.16)
const FLARE_RIGHT_KNEE_POLE := Vector3(0.1, 0.6, -1.0)
## Steering under the canopy (set by the body: NetPlayer.steer_pull, eased), -1 .. 1: the hand on
## the side of the turn pulls its line down STEER_PULL metres (the flare takes both down anyway).
var steer := 0.0
const STEER_PULL := 0.4


## Hanging in the harness under the canopy, before the flare: the legs relaxed, side by side under
## the hips, the knees a little bent (until Nov 27 they kept the tactical stance's stride, one
## forward and one back, as if walking on the air: knee 37 deg, feet 0.48 m apart).
const HANG_RIGHT_FOOT := Vector3(0.11, 0.07, -0.06)
const HANG_RIGHT_KNEE_POLE := Vector3(0.12, 0.5, -1.0)


## The legs' own reach: the free fall's box position (`fall`), or under the canopy hanging
## (`hang`) and, nearer the ground, the flare's landing legs (`flare`), whichever is further on:
## [weight, right foot, right knee pole] (the left mirrored).
static func legs_pose(fall_amount: float, flare_amount: float, hang := 0.0) -> Array:
	if fall_amount >= maxf(flare_amount, hang):
		return [fall_amount, FALL_RIGHT_FOOT, FALL_RIGHT_KNEE_POLE]
	if hang <= 0.0:
		return [flare_amount, FLARE_RIGHT_FOOT, FLARE_RIGHT_KNEE_POLE]
	return [maxf(hang, flare_amount), HANG_RIGHT_FOOT.lerp(FLARE_RIGHT_FOOT, flare_amount), HANG_RIGHT_KNEE_POLE.lerp(FLARE_RIGHT_KNEE_POLE, flare_amount)]
var _fall_ik: TwoBoneIK3D
var _fall_feet: Array[Marker3D] = []
var _fall_knees: Array[Marker3D] = []
## Hanging in the harness, eased (HANG_*).
var _hang_seen := 0.0
var _right_pole: Marker3D
var _left_pole: Marker3D
var _right_pole_rest := Vector3.ZERO
var _left_pole_rest := Vector3.ZERO


## A place on the right side mirrored to the left (X turned over).
static func mirrored(right: Vector3) -> Vector3:
	return Vector3(-right.x, right.y, right.z)
## Walking crouched: the body lowered over the walk and the legs bent to keep the feet stepping
## (CrouchStep, then the legs' IK), built on the first crouched step.
const CROUCH_DROP := 0.32
## The crouch walk clip's own ground speed (0: no such clip; the walk lowered instead).
var _crouch_walk_speed := 0.0
## How far into a slide (0..1, eased by the player), and whether the slide clip is there.
var slide := 0.0
var _has_slide := false
var _crouch_step: CrouchStep
var _leg_ik: TwoBoneIK3D
## Physical bones, built on the first death.
var _ragdoll: PhysicalBoneSimulator3D
## The rifle as a falling body while the soldier is down.
var _dropped: RigidBody3D
var _rifle_rest := Transform3D.IDENTITY
## Uniform part ("body", "helmet", "equipment") -> its materials, so the team camo can be swapped.
var _uniform := {}
## What the soldier wears when no team colours him (Outfits; empty: the uniform as it comes).
var outfit := {}
## The surfaces that can be dressed (body, helmet): [MeshInstance3D, surface, part, standard
## material, outfit material or null].
var _dressable: Array = []
const OUTFIT_SHADER := preload("res://scenes/range/outfit.gdshader")
const CITY_UNIFORM := preload("res://scenes/range/city_uniform.gd")


## A soldier's manner from a seed (his peer id: the same on every machine, so everyone sees him the
## same): "lean" forward (radians), "head" tilt (roll, radians), "breath" rate (share), "carry" the
## low ready lower or higher (radians), "glance" how often he looks round standing (seconds between)
## and "glance_far" how far (radians). Kept small: a manner, not a limp.
static func manner_for(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed * 7919 + 101)
	return {"lean": rng.randf_range(-0.02, 0.12), "head": rng.randf_range(-0.06, 0.06),
		"breath": rng.randf_range(0.82, 1.22), "carry": rng.randf_range(-0.1, 0.08),
		"glance": rng.randf_range(3.5, 9.0), "glance_far": rng.randf_range(0.35, 0.75) * (1.0 if rng.randf() < 0.5 else -1.0)}


## Looking round, standing at ease: how far the head is turned (radians, + left) `t` seconds into a
## glance cycle of `every` seconds, `far` at most: a turn of GLANCE_TIME, held, and back.
const GLANCE_TIME := 1.6
static func glance_turn(t: float, every: float, far: float) -> float:
	var c := fposmod(t, maxf(every, GLANCE_TIME + 0.1))
	if c > GLANCE_TIME:
		return 0.0
	return far * sin(PI * c / GLANCE_TIME) * (1.0 if int(t / maxf(every, 0.1)) % 2 == 0 else -1.0)


var _glance_clock := randf() * 5.0
var _at_ease := 0.0


func _ready() -> void:
	var avatar: Node3D = (load((DIR % avatar_name) + avatar_name + ".fbx") as PackedScene).instantiate()
	add_child(avatar)
	# The avatar faces +Z; our players face -Z (checked with tools/soldier_preview.gd).
	avatar.rotation.y = PI
	skeleton = avatar.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		if not dress.is_empty() and mi.skin:
			Garment.dress(skeleton, mi, avatar_name, dress)
		_apply_materials(mi)
		mi.visibility_range_end = get_meta("far", 0.0)
	_player = avatar.find_children("*", "AnimationPlayer", true, false)[0]
	_player.add_animation_library("soldier", _load_library(female))
	_gait = gait_speeds(_load_library(female))
	# The soldier's own feet (SOLDIER_FEET): how fast each clip's planted foot really goes back
	# under this body, measured, not the clip's root travel.
	if armed and not female:
		_gait = SOLDIER_FEET.duplicate()
	if armed:
		_build_tree()
		# The tactical walk and jog ahead (their clips' own feet), then the run and the sprint.
		if _tactical:
			_gait = [_dir_speeds[0][0], _dir_speeds[1][0], SOLDIER_FEET[1], SOLDIER_FEET[2]]
	else:
		_build_civilian_tree()
	# Start somewhere inside the clips, so people near each other are not in step.
	_tree.advance(randf() * 3.0)
	# Armed bodies advance their clips themselves (_process): far ones every other frame.
	if armed and not manual_animation:
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_anim_lod = true
	# (Townspeople, stepped by their crowd, need no frame of their own.)
	set_process(_anim_lod)
	if armed:
		_build_rifle_and_ik(avatar)
		# (A paint chosen before the guns were made.)
		if String(outfit.get("gun", "default")) != "default":
			_gun_paint = ""
			_paint_guns()
	# (perf_off "nimr": the Rocketbox body, for measuring what NIMR costs.)
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	if armed and NIMR and not (settings and "nimr" in settings.perf_off):
		_wear_nimr(avatar)
	# (perf_off "anim": a still pose, for measuring what the animation costs.)
	if settings and "anim" in settings.perf_off:
		_tree.active = false


## Far from the eye (past ANIM_HALF_FROM metres) an armed soldier's clips are advanced every other
## frame by both frames' time, each body on its own turn, as RigCopy poses NIMR past EVERY_OTHER_FROM:
## at that distance no one sees a step's in-between, and the far bodies' clips cost half (the tactical
## walk and jog play eight clips in step, 70 % more than the old walks: tools/animation/gait_cost.gd).
## Farther still, every third frame past ANIM_THIRD_FROM and every fourth past ANIM_QUARTER_FROM (a
## soldier there is a few dozen pixels tall on a phone; most of a 100-player match is that far).
const ANIM_HALF_FROM := 25.0
const ANIM_THIRD_FROM := 60.0
const ANIM_QUARTER_FROM := 120.0
## The face's eyes and the glasses' lenses (NimrModel.DETAIL) are drawn only this near (m).
const DETAIL_FAR := 30.0
## Past this (m) the body and its kit cast no shadow (a shadow pass draw each, for a smudge a few
## pixels long); back on nearer than SHADOW_FROM - SHADOW_HYSTERESIS.
const SHADOW_FROM := 38.0
const SHADOW_HYSTERESIS := 3.0
var _shadow_casters: Array[GeometryInstance3D] = []
var _shadows_off := false


## Whether a body this far (squared metres) off casts no shadow, given whether it cast none so far.
## (`from`: the edge, nearer on the phone's tiers: Quality.soldier_shadow_from.)
static func shadow_off(dist_sq: float, was_off: bool, from := SHADOW_FROM) -> bool:
	var edge := from - (SHADOW_HYSTERESIS if was_off else 0.0)
	return dist_sq > edge * edge


## Every how many frames a body this far from the eye (squared metres) is animated: 1 near, 2 past
## ANIM_HALF_FROM, 3 past ANIM_THIRD_FROM, 4 past ANIM_QUARTER_FROM.
static func anim_every(dist_sq: float) -> int:
	if dist_sq > ANIM_QUARTER_FROM * ANIM_QUARTER_FROM:
		return 4
	if dist_sq > ANIM_THIRD_FROM * ANIM_THIRD_FROM:
		return 3
	if dist_sq > ANIM_HALF_FROM * ANIM_HALF_FROM:
		return 2
	return 1
var _anim_lod := false
var _anim_owed := 0.0
## For measuring (tools/animation/gait_cost.gd): the time spent advancing the clips (microseconds).
static var anim_usec := 0


## Set before set_seated by a still body that never moves on its seat (PlaneHold's riders): once
## posed, its seated clip and its skeleton's modifiers (the copy onto NIMR among them) stop, the
## pose kept. 14 riders posed every frame for a pose that did not change: in the hold the owner's
## phone spent 28.9 ms a frame in its process step against 3 ms of the game's own scripts (v28,
## Dec 17).
var hold_still := false
var _still_frames := 0


func _process(delta: float) -> void:
	if hold_still and seated != "":
		_still_frames += 1
		if _still_frames == 4:
			_player.pause()
			_pose_by_turns(true)
		return
	if not _anim_lod or _tree == null or not _tree.active:
		_pose_by_turns(false)
		return
	# (Not drawn, as aboard the plane: its clips and its skeleton's modifiers wait till it is.)
	if not is_visible_in_tree():
		_pose_by_turns(true)
		_anim_owed = 0.0
		return
	_anim_owed += delta
	var cam := get_viewport().get_camera_3d()
	var d2 := cam.global_position.distance_squared_to(global_position) if cam != null else 0.0
	_far_shadows(d2)
	var every := anim_every(d2)
	# (Behind the eye and not at its elbow: as the farthest, only its shadow can be seen. Dec 13.)
	if cam != null and d2 > 100.0 and (global_position - cam.global_position).dot(-cam.global_basis.z) < 0.0:
		every = maxi(every, 5)
	_pose_by_turns(every > 1)
	if every > 1 and (Engine.get_process_frames() + get_instance_id()) % every != 0:
		return
	var t0 := Time.get_ticks_usec()
	_tree.advance(_anim_owed)
	if skeleton and skeleton.modifier_callback_mode_process == Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL:
		skeleton.advance(_anim_owed)
	anim_usec += Time.get_ticks_usec() - t0
	_anim_owed = 0.0


## A body animated on turns (far, or behind the eye) has its skeleton's modifiers (the hands' IK,
## the spine's twist, the grips) run, and so NIMR posed, only on the frames its clips advance: they
## ran every frame for every body, on a pose that had not moved (60 bodies: some 4 ms of every frame
## on the cloud machine, Dec 15). Near, or lying in a ragdoll, every frame as before.
func _pose_by_turns(on: bool) -> void:
	if skeleton == null:
		return
	var mode := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if on else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if skeleton.modifier_callback_mode_process != mode:
		skeleton.modifier_callback_mode_process = mode


## Past SHADOW_FROM the body and its kit stop casting shadows (as they were nearer); a body whose
## shadow alone is drawn (one's own, seen from the eyes: NetPlayer's "cast_was") is left alone.
## On the tiers without Quality.pack_shadow the backpack casts none (its shape in the body's shadow
## is lost; 4 draws a near soldier saved on low).
func _lighter_kit() -> void:
	if Quality.pack_shadow(Settings.graphics):
		return
	for pack: Node in nimr.find_children("backpack", "Node3D", true, false):
		for mi: MeshInstance3D in pack.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _far_shadows(dist_sq: float) -> void:
	var off := shadow_off(dist_sq, _shadows_off, minf(SHADOW_FROM, Quality.soldier_shadow_from(Settings.graphics)))
	if off == _shadows_off or _shadow_casters.is_empty():
		return
	_shadows_off = off
	for g: GeometryInstance3D in _shadow_casters:
		if not is_instance_valid(g) or g.has_meta("cast_was"):
			continue
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if off else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Soldiers are drawn as the owner's character NIMR (NimrModel); the Rocketbox body under it still
## does all the moving (animation, IK, crawl, ragdoll) and is hidden, and RigCopy poses NIMR like it
## each frame.
const NIMR := true
var nimr: Node3D


## Whether the hidden Rocketbox body keeps its meshes bound to its skeleton (tools/soldier_stress.gd
## --bound, to measure): bound, every pose the skeleton took was sent on to the renderer for skins
## no one draws, every frame, for every soldier.
static var keep_hidden_skins := false


func _wear_nimr(avatar: Node3D) -> void:
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		mi.visible = false
		if not keep_hidden_skins:
			mi.skeleton = NodePath()
	nimr = NimrModel.instantiate()
	add_child(nimr)
	NimrModel.set_team(nimr, team)
	NimrModel.set_side(nimr, side)
	_dress_outfit()
	# It faces +Z, as the Rocketbox avatar does.
	nimr.rotation.y = PI
	# His kit over him: the backpack, the knee pads (Gear), fixed to his bones (at rest here).
	Gear.wear(nimr)
	_civ_pads()
	_lighter_kit()
	var far := float(get_meta("far", 0.0))
	_shadow_casters.clear()
	for mi: MeshInstance3D in nimr.find_children("*", "MeshInstance3D", true, false):
		# (The body as far as the soldier is drawn; his kit only near: Quality.KIT_FAR; the eyes and
		# the lenses nearer still: DETAIL_FAR.)
		if mi.name == "NimrDetail":
			mi.visibility_range_end = minf(far, DETAIL_FAR) if far > 0.0 else DETAIL_FAR
		else:
			mi.visibility_range_end = far if mi.name == "NimrBody" or far <= 0.0 else minf(far, Quality.kit_far(Settings.graphics))
		if mi.name == "NimrBody":
			mi.lod_bias = Quality.body_lod_bias(Settings.graphics)
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_shadow_casters.append(mi)
	# (A civilian body put on before: _dress_outfit above.)
	for mi in _civ_meshes:
		_shadow_casters.append(mi)
	# (The knee pads nearer still than the rest of the kit on the low tiers: Quality.knee_far.)
	var knee := Quality.knee_far(Settings.graphics)
	if knee > 0.0:
		for pad: Node in nimr.find_children("knee_*", "Node3D", true, false):
			for mi: MeshInstance3D in pad.find_children("*", "MeshInstance3D", true, false):
				mi.visibility_range_end = minf(mi.visibility_range_end, knee) if mi.visibility_range_end > 0.0 else knee
	var copy := RigCopy.new()
	# (Posed on the frames this body's clips advance: _process.)
	copy.turn = get_instance_id()
	add_child(copy)
	var to: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	copy.setup(skeleton, to)
	# Its arms are a little shorter than the Rocketbox body's: copied, the hands fell short of the
	# weapon. Its own arm IK reaches for the same hand targets (and goes with the body's).
	if _ik:
		var ik := TwoBoneIK3D.new()
		ik.setting_count = 2
		for k in 2:
			var side := "R" if k == 0 else "L"
			ik.set_root_bone_name(k, "CC_Base_%s_Upperarm" % side)
			ik.set_middle_bone_name(k, "CC_Base_%s_Forearm" % side)
			ik.set_end_bone_name(k, "CC_Base_%s_Hand" % side)
		to.add_child(ik)
		for k in 2:
			ik.set_target_node(k, ik.get_path_to(_ik.get_node(_ik.get_target_node(k))))
			ik.set_pole_node(k, ik.get_path_to(_ik.get_node(_ik.get_pole_node(k))))
		copy.follow_ik = [_ik, ik]


## Puts on the camo of `t` (0 or 1), or the avatar's own (-1).
## The kit worn by level (NimrModel.set_kit): helmet and vest 0 none .. 3, the backpack 0 none ..
## 3 (its size). -1 for each: his full kit as he was drawn (the matches that hand out no gear).
var _kit := [-1, -1, -1]


func set_kit(helmet: int, vest: int, pack: int) -> void:
	if _kit == [helmet, vest, pack]:
		return
	_kit = [helmet, vest, pack]
	if nimr == null:
		return
	if helmet < 0:
		NimrModel.set_team(nimr, team)
	else:
		NimrModel.set_kit(nimr, team, helmet, vest)
	_dress_outfit()
	for piece: Node3D in nimr.find_children("backpack", "Node3D", true, false):
		piece.visible = pack != 0
		# (A bigger pack for each level: about 0.5, 0.6 and 0.72 m.)
		piece.scale = Vector3.ONE * ({1: 0.82, 2: 1.0, 3: 1.2}.get(pack, 1.0) as float)
	# The long guns down the back stand clear of the pack's side, whatever its size.
	var skel: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	for place: String in _carry_built:
		if place == "holster":
			continue
		var bone := skel.find_bone(String(CarriedGuns.PLACES[place]["bone"]))
		for k: String in _carry_built[place]:
			(_carry_built[place][k] as Node3D).transform = _carry_rest(skel, bone, place)


## The side he is on for this screen's player (NimrModel.set_side): 1 with them, -1 against, 0 none.
var side := 0
func set_side(s: int) -> void:
	if s == side:
		return
	side = s
	if nimr:
		NimrModel.set_side(nimr, side)


func set_team(t: int) -> void:
	team = t
	if nimr:
		NimrModel.set_team(nimr, t)
		if _kit[0] >= 0:
			NimrModel.set_kit(nimr, t, _kit[0], _kit[1])
	for part in _uniform:
		for mat: StandardMaterial3D in _uniform[part]:
			mat.albedo_texture = _albedo(part)
	_dress_outfit()


## Dresses the soldier in the outfit `o` (Outfits.clean's slots); worn whenever no team colours
## him (team < 0).
func set_outfit(o: Dictionary) -> void:
	outfit = Outfits.clean(o)
	_paint_guns()
	if nimr:
		# (Back to the team's colours and the kit first: a choice set back to "default".)
		if _kit[0] < 0:
			NimrModel.set_team(nimr, team)
		else:
			NimrModel.set_kit(nimr, team, _kit[0], _kit[1])
	_dress_outfit()


## The weapon's paint (Outfits "gun", GunPaint) on the guns in the hands and those carried; a
## soldier never painted (most bots) is left alone.
var _gun_paint := "default"
func _paint_guns() -> void:
	var p := String(outfit.get("gun", "default"))
	if p == _gun_paint:
		return
	_gun_paint = p
	GunPaint.apply(_rifle, p)
	GunPaint.apply(_pistol, p)
	for m: Node in _carry_mounts.values():
		GunPaint.apply(m, p)


## A gun built after the paint was chosen.
func _paint_gun(n: Node) -> void:
	if _gun_paint != "default":
		GunPaint.apply(n, _gun_paint)


func _dress_outfit() -> void:
	var tex := DIR % avatar_name
	var worn := Outfits.worn(outfit)
	var wear := team < 0 and not outfit.is_empty() and not Outfits.is_default(worn) \
			and ResourceLoader.exists(tex + "body_regions.png")
	if nimr and team < 0 and not outfit.is_empty() and not Outfits.is_default(worn):
		NimrModel.dress(nimr, outfit)
	for d: Array in _dressable:
		var mi: MeshInstance3D = d[0]
		# (Under NIMR the Rocketbox body is hidden: not dressed.)
		if not wear or nimr != null:
			mi.set_surface_override_material(d[1], d[3])
			continue
		var part: String = d[2]
		if d[4] == null:
			var sm := ShaderMaterial.new()
			sm.shader = OUTFIT_SHADER
			sm.set_shader_parameter("albedo_tex", load(tex + "%s_albedo.jpg" % part))
			sm.set_shader_parameter("normal_tex", load(tex + "%s_normal.png" % part))
			sm.set_shader_parameter("rough_tex", load(tex + "%s_rough.jpg" % part))
			if part == "body":
				sm.set_shader_parameter("region_tex", load(tex + "body_regions.png"))
			else:
				sm.set_shader_parameter("use_regions", false)
				sm.set_shader_parameter("cloth_range", Vector2(0.125, 0.709))
			d[4] = sm
		Outfits.apply(d[4], worn, part == "body")
		mi.set_surface_override_material(d[1], d[4])
	if nimr:
		CITY_UNIFORM.apply(nimr, outfit, Outfits.city, team)
	# A civilian body (Outfits.BODIES) worn whenever no team colours him, as the colours are.
	_wear_civilian(Outfits.body_of(outfit) if team < 0 and nimr != null else "")


## The civilian body worn (Outfits.BODIES: a Rocketbox person in his own clothes, MIT), "" none.
## Its skinned meshes are bound to this soldier's own Rocketbox skeleton (every Rocketbox man has
## the same bones), so the clips, the IK on the weapon, the crawl and the ragdoll move it as they
## move NIMR; of NIMR only the helmet, the vest and its pouches are still drawn, over it
## (NimrModel.set_civilian). (The owner, Dec 18: civilian clothes for sale, a real shirt, jeans
## and jacket, not the uniform's cut in another colour.)
var _civ_name := ""
var _civ_meshes: Array[MeshInstance3D] = []
static var _civ_mats := {}


func _wear_civilian(body_name: String) -> void:
	if body_name == _civ_name or nimr == null:
		return
	for mi in _civ_meshes:
		_shadow_casters.erase(mi)
		if is_instance_valid(mi):
			mi.queue_free()
	_civ_meshes.clear()
	_civ_name = body_name
	NimrModel.set_civilian(nimr, body_name != "")
	_civ_pads()
	if body_name == "":
		return
	var path := (DIR % body_name) + body_name + ".fbx"
	if not ResourceLoader.exists(path):
		return
	var src: Node3D = (load(path) as PackedScene).instantiate()
	var far := float(get_meta("far", 0.0))
	for mi: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or mi.mesh == null:
			continue
		var mine := MeshInstance3D.new()
		mine.name = "Civ" + String(mi.name)
		mine.mesh = mi.mesh
		mine.skin = mi.skin
		mine.transform = mi.transform
		skeleton.add_child(mine)
		mine.skeleton = mine.get_path_to(skeleton)
		mine.visibility_range_end = far
		for s in mine.mesh.get_surface_count():
			var m := mine.mesh.surface_get_material(s)
			mine.set_surface_override_material(s, _civ_material(body_name, String(m.resource_name) if m else ""))
		# (Its shadow dropped far off as the body's is: _far_shadows.)
		mine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _shadows_off else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_shadow_casters.append(mine)
		_civ_meshes.append(mine)
	src.free()


## The knee pads are the uniform's: not over a civilian's trousers or bare knees (also when the
## pads are put on after the body, Gear.wear).
func _civ_pads() -> void:
	if nimr == null:
		return
	for pad: Node in nimr.find_children("knee_*", "Node3D", true, false):
		(pad as Node3D).visible = _civ_name == ""


## The civilian's material for a surface named `surface_name` (its body, head or hair), made once
## per person; anything else (a part with no maps in the pack) not drawn.
func _civ_material(body_name: String, surface_name: String) -> Material:
	var part := ""
	for p in ["body", "head", "opacity"]:
		if surface_name.ends_with(p):
			part = p
	if part == "":
		return _invisible()
	var key := body_name + "|" + part
	if _civ_mats.has(key):
		return _civ_mats[key]
	var tex := DIR % body_name
	var mat := StandardMaterial3D.new()
	if part == "opacity":
		mat.albedo_texture = load(tex + "opacity.png")
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.4
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.8
	else:
		mat.albedo_texture = load(tex + "%s_albedo.jpg" % part)
		mat.normal_enabled = true
		mat.normal_texture = load(tex + "%s_normal.png" % part)
		mat.roughness_texture = load(tex + "%s_rough.jpg" % part)
		mat.roughness = 1.0
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_civ_mats[key] = mat
	return mat


func _albedo(part: String) -> Texture2D:
	var path := (DIR % avatar_name) + "%s_albedo.jpg" % part
	var team_path := path.replace(".jpg", "_team%d.jpg" % team)
	return load(team_path if team >= 0 and ResourceLoader.exists(team_path) else path)


func muzzle_global() -> Vector3:
	if _rifle == null:
		return global_position + Vector3(0, 1.4, 0)
	if _slot == 1:
		return _pistol.global_transform * _pistol_muzzle
	if _held == 3:
		return _shotgun.global_transform * Vector3(0.0, 0.012, -0.555)
	if not _long.is_empty():
		return _rifle.global_transform * (_long["muzzle"] as Vector3)
	return _rifle.global_transform * Vector3(0.0, 0.03, -0.42)


## Puts weapon catalog entry `index` in the hands (Loadout.held_index): 1 the pistol, 3 the
## shotgun, any other the rifle (2, the marksman rifle, with the scope).
## The drop (PUBG's): out of the plane with nothing in the hands, the arms spread out to the sides
## (the hand targets, from the aim pivot); off: the weapon held before back in the hands.
const SPREAD_RIGHT := Vector3(0.7, 0.1, 0.1)
const SPREAD_LEFT := Vector3(-0.7, 0.1, 0.1)
## Under the parachute: both hands up on the steering lines over the shoulders.
const LINES_RIGHT := Vector3(0.3, 0.55, 0.05)
const LINES_LEFT := Vector3(-0.3, 0.55, 0.05)
## Knocked down (waiting for a teammate): the weapon put away (it was held as if still fighting, and
## can no longer fire), the right hand pressed to the wound at the chest, the left out ahead on the
## ground to drag the body (from the aim pivot, which lying stays level).
const WOUND_RIGHT := Vector3(0.02, -0.12, 0.08)
## The weapon put away (Loadout.holstered): the fists up before the chin, the left a little ahead,
## as a boxer's guard (from the aim pivot): up at the chin, the elbows in (they sat at the chest).
const FIST_RIGHT := Vector3(0.12, 0.14, -0.3)
const FIST_LEFT := Vector3(-0.1, 0.17, -0.36)
## Putting the weapon away for the fists (STOW_TIME s): the right hand goes back over the right
## shoulder (STOW_REACH at the middle, as slinging the weapon onto the back) while both come from the
## grip up into the guard (the hands jumped from the weapon to the guard at once).
const STOW_TIME := 0.45
const STOW_REACH := Vector3(0.1, 0.02, 0.38)
var _stow := 0.0


## The hands' places putting the weapon away, `t` of the way (0..1): [right, left], from the aim
## pivot, from the grip to the guard, the right hand out over the shoulder on the way.
static func stow_hands(t: float) -> Array:
	t = clampf(t, 0.0, 1.0)
	var k := smoothstep(0.0, 1.0, t)
	var pivot := Vector3(0.0, 1.4, 0.0)
	return [(RIGHT_HAND - pivot).lerp(FIST_RIGHT, k) + STOW_REACH * sin(PI * t), (LEFT_HAND - pivot).lerp(FIST_LEFT, k)]
const WOUND_LEFT := Vector3(-0.25, -0.32, -0.42)
## ... and crawling so, the left hand reaches ahead lifted and pulls back on the ground, in step
## with the knees (ProneCrawl's phase): DOWNED_REACH each way, lifted DOWNED_HAND_LIFT going ahead.
const DOWNED_REACH := 0.2
const DOWNED_HAND_LIFT := 0.08


## The left hand's move off WOUND_LEFT at crawl `phase` (radians), `amount` 0..1 of the crawl.
static func downed_stroke(phase: float, amount: float) -> Vector3:
	return Vector3(0.0, DOWNED_HAND_LIFT * maxf(cos(phase), 0.0), -DOWNED_REACH * sin(phase)) * clampf(amount, 0.0, 1.0)
var _empty_handed := false
var _on_lines := false
var _wounded := false
var _fists := false
## How far up the guard is (0..1), raised over 1 / GUARD_RATE s; the share of the look's pitch the
## fists follow.
var _guard_seen := 0.0
const GUARD_RATE := 6.0
const GUARD_PITCH := 0.5


func set_empty_handed(on: bool, lines := false, wounded := false, fists := false) -> void:
	if _rifle == null or _dropped or (on == _empty_handed and lines == _on_lines and wounded == _wounded and fists == _fists):
		return
	# (From the weapon in the hands to the fists: put away over STOW_TIME.)
	_stow = 1.0 if on and fists and not _empty_handed and not lines and not wounded else (_stow if on and fists else 0.0)
	_empty_handed = on
	_on_lines = lines
	_wounded = wounded
	_fists = fists and on
	if _grip:
		# (Under the canopy the hands are on its lines, closed; falling and down they are open; the
		# fists closed.)
		_grip.right = 0.0 if on and not lines and not _fists else 1.0
		_grip.left = _grip.right
	if on:
		for n: Node3D in [_rifle, _pistol, _shotgun]:
			if n:
				n.visible = false
		_right_rest = WOUND_RIGHT if wounded else (LINES_RIGHT if lines else (FIST_RIGHT if _fists else SPREAD_RIGHT))
		_left_rest = WOUND_LEFT if wounded else (LINES_LEFT if lines else (FIST_LEFT if _fists else SPREAD_LEFT))
	else:
		var keep := _held
		_held = -99
		set_weapon(keep)


## In a car: `clip` "drive" (the driver's hands on the wheel) or "sit" (a passenger), "" out again.
## Seated, the weapon is put away and its IK let go, and the clip plays on its own.
var seated := ""
func set_seated(clip: String) -> void:
	if clip == seated or _tree == null:
		return
	seated = clip
	var on := clip != "" and _player.has_animation("soldier/" + clip)
	set_empty_handed(on)
	_tree.active = not on
	if _ik:
		_ik.active = not on
	if on:
		_player.play("soldier/" + clip)
	else:
		_player.stop()


## The pack's long gun `model` (ClassicGun.NAMES; with its scope: `scoped`) in the hands instead of
## the carbine, for a weapon from the owner's list (Viewmodel draws the same); "" the built-in ones'.
## The small parts of what the soldier holds under `root` (any part no longer than GEAR_PART m: a
## pistol's, a rifle's magazine, sight and lens, a grenade) drawn only nearer than `far` (0: as they
## were), each part's own range kept if nearer. The gun's body stays: it is his silhouette's.
const GEAR_PART := 0.3
## The carbine seen from afar: its seven meshes as one, coloured at its vertices
## (tools/bake_far_carbine.tscn), drawn past Quality.far_gun_from in place of them.
const FAR_GUN := "res://assets/weapons/rifle_carbine/far_carbine.res"
static var _far_gun: Mesh
static func cap_gear(root: Node, far: float) -> int:
	if far <= 0.0 or root == null:
		return 0
	var n := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var sz := mi.get_aabb().size * (mi.global_transform.basis.get_scale() if mi.is_inside_tree() else Vector3.ONE)
		if maxf(absf(sz.x), maxf(absf(sz.y), absf(sz.z))) > GEAR_PART:
			continue
		mi.visibility_range_end = minf(mi.visibility_range_end, far) if mi.visibility_range_end > 0.0 else far
		n += 1
	return n


func set_model(model: String, scoped: bool, pistol := false) -> void:
	if _rifle == null:
		return
	var known := model != "" and model != "carbine" and model in ClassicGun.NAMES
	var key := model + ("|scope" if scoped else "") if known and not pistol else ""
	var short := model if known and pistol else ""
	if key == _long_key and short == _list_pistol:
		return
	_long_key = key
	if key != "" and not _long_guns.has(key):
		_long_guns[key] = _long_gun(model, scoped)
		cap_gear(_long_guns[key]["node"], Quality.gear_far(Settings.graphics))
		_paint_gun(_long_guns[key]["node"])
	if short != _list_pistol:
		_list_pistol = short
		if short != "" and not _short_guns.has(short):
			_short_guns[short] = _short_gun(short)
			cap_gear(_short_guns[short]["node"], Quality.gear_far(Settings.graphics))
			_paint_gun(_short_guns[short]["node"])
		# A pistol from the list is held as the pistol is (or no longer is).
		if not _dropped and not _empty_handed:
			_apply_hold()
			return
	_show_long()


## Shows the long gun in the hands: the M14 for the marksman rifle (2), else the one set_model
## chose, else the carbine; the reload moves its magazine.
func _show_long() -> void:
	var key := "M14|scope" if _held == 2 else _long_key
	_long = _long_guns.get(key, {}) if _slot == 0 and _held != 3 else {}
	for k: String in _long_guns:
		(_long_guns[k]["node"] as Node3D).visible = _long_guns[k] == _long
	for n: Node in _carbine_parts:
		(n as Node3D).visible = _long.is_empty()
	_rifle_mag = _long["mag"] if not _long.is_empty() and _long["mag"] else _carbine_mag
	_rifle_mag_rest = _long["mag_rest"] if not _long.is_empty() and _long["mag"] else _carbine_mag_rest


## Builds the pack's `model` under _rifle as the carbine is held: as long as in the hands, its trigger where
## the carbine's is, `scoped` with a scope on its mount. Returns {"node", "muzzle" (_rifle space),
## "mag", "mag_rest", "bolt" (Viewmodel._find_slide), "scope"}.
func _long_gun(model: String, scoped: bool) -> Dictionary:
	var node := Node3D.new()
	node.visible = false
	_rifle.add_child(node)
	var holder := Node3D.new()
	node.add_child(holder)
	holder.rotation.y = PI
	var gun := ClassicGun.instantiate(model)
	holder.add_child(gun)
	# Its own size, a long one cut down to Viewmodel.LONG_GUN_MAX as in the hands.
	holder.scale = Vector3.ONE * minf(1.0, Viewmodel.LONG_GUN_MAX / maxf(ClassicGun.length(gun), 0.1))
	var trig: Variant = ClassicGun.bone_at(gun, "TRIGGER", _rifle)
	if trig != null:
		holder.position += _carbine_trigger - (trig as Transform3D).origin
	var fire: Variant = ClassicGun.bone_at(gun, "FX_FIRE", _rifle)
	var out := {"node": node, "muzzle": (fire as Transform3D).origin if fire != null else Vector3(0.0, 0.03, -0.42)}
	out["scope"] = null
	if scoped:
		var mount: Variant = ClassicGun.bone_at(gun, "ATTACH_SCOPE", _rifle)
		out["scope"] = Viewmodel.build_scope(node, ((mount as Transform3D).origin if mount != null else Vector3(0.0, 0.08, 0.0)) + Vector3(0.0, 0.04, 0.0))
	var mag := ClassicGun.mag_driver(gun)
	out["mag"] = mag
	out["mag_rest"] = mag.transform if mag else Transform3D.IDENTITY
	out["bolt"] = Viewmodel._find_slide(node)
	WeaponFinish.apply(node, WeaponFinish.TONE if ClassicGun.GLB.has(model) else WeaponFinish.PACK_TONE)
	return out


func set_weapon(index: int) -> void:
	# Not while the weapon lies on the ground (down), nor in the drop (empty-handed).
	if _rifle == null or index == _held or _dropped or _empty_handed:
		return
	_held = index
	_apply_hold()


## Holds what _held and set_model say: the pistol's hold for the pistol (1) or a list pistol, else the
## long guns' (the shotgun for 3); the hands' targets to match.
func _apply_hold() -> void:
	var index := _held
	_slot = 1 if index == 1 or _list_pistol != "" else 0
	_rifle.visible = _slot == 0 and index != 3
	_pistol.visible = _slot == 1
	_shotgun.visible = _slot == 0 and index == 3
	_scope.visible = index == 2
	_red_dot.visible = index != 2
	_show_long()
	_show_short()
	var slot := _slot
	# The targets hang from the aim pivot, placed from its standing height.
	var rifle_hold := Vector3(0.0, 1.4, 0.0)
	var right := SHOTGUN_RIGHT_HAND if index == 3 else RIGHT_HAND
	var left := SHOTGUN_LEFT_HAND if index == 3 else LEFT_HAND
	_right_target.position = (PISTOL_CENTRE + PISTOL_RIGHT_HAND if slot == 1 else right) - rifle_hold
	_left_target.position = (PISTOL_CENTRE + PISTOL_LEFT_HAND if slot == 1 else left) - rifle_hold
	_right_rest = _right_target.position
	_left_rest = _left_target.position


## The weapons carried and not in the hands (CarriedGuns: where each is): the long gun down the
## back on the right, a second one on the left, the pistol in its holster; null for none. A model
## is built the first time it is carried in a place and kept there, shown and hidden after.
var _carried := {}
var _carry_mounts := {}
var _carry_built := {}


func set_carried(right: WeaponData, left: WeaponData, holster: WeaponData) -> void:
	_carry("back_right", right)
	_carry("back_left", left)
	_carry("holster", holster)


## A carried weapon's place on its bone: where it is at rest in this body's own frame (CarriedGuns.
## rest, by the backpack worn), whatever the body's pose now.
func _carry_rest(skel: Skeleton3D, bone: int, place: String) -> Transform3D:
	return skel.get_bone_global_rest(bone).affine_inverse() * (skel.global_transform.affine_inverse() * global_transform) * CarriedGuns.rest(place, int(_kit[2]))


func _carry(place: String, data: WeaponData) -> void:
	var key := CarriedGuns.key(data)
	if String(_carried.get(place, "")) == key or nimr == null or not is_inside_tree():
		return
	_carried[place] = key
	if not _carry_built.has(place):
		_carry_built[place] = {}
	var built: Dictionary = _carry_built[place]
	for k: String in built:
		(built[k] as Node3D).visible = k == key
	if key == "" or built.has(key):
		return
	var skel: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	var bone := skel.find_bone(String(CarriedGuns.PLACES[place]["bone"]))
	if bone < 0:
		return
	var at_rest := _carry_rest(skel, bone, place)
	var lod := float(get_meta("far", 0.0))
	if not _carry_mounts.has(place):
		var mount := BoneAttachment3D.new()
		mount.bone_name = String(CarriedGuns.PLACES[place]["bone"])
		skel.add_child(mount)
		_carry_mounts[place] = mount
		# The holster itself stays on the thigh, the pistol in it or in the hands.
		if place == "holster":
			var shell := CarriedGuns.build_holster(mount)
			shell.transform = at_rest
			if lod > 0.0:
				shell.visibility_range_end = minf(shell.visibility_range_end, lod)
	var far := CarriedGuns.FAR_PISTOL if place == "holster" else CarriedGuns.FAR_LONG
	# (On the low tiers the holster and what is carried only near: Quality.gear_far.)
	var gear := Quality.gear_far(Settings.graphics)
	if gear > 0.0:
		far = minf(far, gear)
		for g: GeometryInstance3D in (_carry_mounts[place] as Node).find_children("Holster", "GeometryInstance3D", true, false):
			g.visibility_range_end = minf(g.visibility_range_end, gear) if g.visibility_range_end > 0.0 else gear
	# (Built here: the builders measure a model where it stands, unscaled.)
	var gun: Node3D
	if place == "holster" and gear > 0.0:
		gun = CarriedGuns.build_grip(self, minf(far, lod) if lod > 0.0 else far)
	else:
		gun = CarriedGuns.build(self, data, minf(far, lod) if lod > 0.0 else far)
	gun.reparent(_carry_mounts[place], false)
	gun.transform = at_rest
	built[key] = gun
	WeaponFinish.apply(gun, WeaponFinish.TONE if key.begins_with("carbine") else WeaponFinish.PACK_TONE)
	_paint_gun(gun)
	# Seen from the eyes the own body is drawn only into the shadows (NetPlayer): what is put on
	# it then is drawn so too, at once (a pistol in its holster showed under the eyes otherwise,
	# until the body's next look over its parts).
	var body := nimr.find_child("NimrBody", true, false) as GeometryInstance3D
	if body and body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		for g: GeometryInstance3D in (_carry_mounts[place] as Node).find_children("*", "GeometryInstance3D", true, false):
			if g.has_meta("cast_was"):
				continue
			g.set_meta("cast_was", g.cast_shadow)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## Shows the pistol in the hands: a list pistol (set_model) instead of the 1911 while one is held;
## its muzzle and slide are the ones fired and cycled.
func _show_short() -> void:
	var e: Dictionary = _short_guns.get(_list_pistol if _list_pistol != "" and _held != 1 else "1911", {})
	for k: String in _short_guns:
		(_short_guns[k]["node"] as Node3D).visible = _short_guns[k] == e
	if not e.is_empty():
		_pistol_muzzle = e["muzzle"]
		_pistol_slide = e["slide"]


## Builds the pack's pistol `model` under _pistol: its magazine well at the hold's grip
## (PistolModel.GRIP_CENTRE + PISTOL_GRIP_SHIFT), its muzzle along -Z. Returns {"node", "muzzle"
## (_pistol space), "slide" (Viewmodel._find_slide)}.
func _short_gun(model: String) -> Dictionary:
	var node := Node3D.new()
	_pistol.add_child(node)
	var holder := Node3D.new()
	node.add_child(holder)
	holder.rotation.y = PI
	var gun := ClassicGun.instantiate(model)
	holder.add_child(gun)
	var well: Variant = ClassicGun.bone_at(gun, ClassicGun.mag_bone(gun), _pistol)
	if well != null:
		holder.position += PistolModel.GRIP_CENTRE + PISTOL_GRIP_SHIFT - (well as Transform3D).origin
	var fire: Variant = ClassicGun.bone_at(gun, "FX_FIRE", _pistol)
	WeaponFinish.apply(node, WeaponFinish.PACK_TONE)
	return {"node": node, "muzzle": (fire as Transform3D).origin if fire != null else Vector3(0.0, 0.0, -0.1),
			"slide": Viewmodel._find_slide(node)}


## Which of idle (0) / walk (1) / run (2) / sprint (3) a body moving at `speed` m/s shows, and how
## fast that clip plays, for clips that travel at `clips` m/s ([walk, run, sprint?]) at their
## natural rate: x the clip, y the rate. One clip at a time, sped up or slowed to the body's speed,
## so its planted foot stays where it is put. The clip changes where the next one would be as far
## from its own pace as this one is (the geometric mean of the two); `animate` eases from one to
## the other. Slower than half a walk, the walk fades into the idle.
## (It was a blend of two clips by the speed, each at its natural rate: sound on paper, but the
## two clips' steps are not in time with each other, and measured (tools/foot_slide.gd) the planted
## foot went 24 % faster than the body at a walk of 1.6 m/s, 19 % faster at 3.3, 17 % slower at
## 4.8: "the player slides, he does not walk", the owner, Nov 16.)
const GAIT_FASTEST := 1.75
static func gait(speed: float, clips: Array) -> Vector2:
	var walk: float = clips[0]
	if speed < walk * 0.5:
		# Into the idle as it stops, the rate easing back to the idle's own.
		var b := maxf(speed, 0.0) / (walk * 0.5)
		return Vector2(b, lerpf(1.0, 0.5, b))
	for i in clips.size():
		var own: float = clips[i]
		if i + 1 == clips.size() or speed <= sqrt(own * float(clips[i + 1])):
			return Vector2(float(i + 1), clampf(speed / own, 0.5, GAIT_FASTEST))
	return Vector2(float(clips.size()), 1.0)


## Speed in m/s along the ground, crouch 0..1, aim pitch in radians, and how far the model is
## tilted forward (prone) so the rifle can be kept level.
## `raised`: 1 aiming level along the look (aiming or firing), 0 at the low ready.
func animate(speed: float, crouch: float, pitch: float, counter_tilt := 0.0, raised := 1.0) -> void:
	_crouch_seen = crouch
	var lying_now := counter_tilt > 0.5
	# Reloading: the rifle comes down off the shoulder to the chest, where the hands can work on it.
	if _arm == "reload":
		raised *= 1.0 - RELOAD_LOWER * reload_down(_arm_amount)
	# Shells one at a time: down for all of them (each shell's own cycle would bob it up and down).
	var sdt := get_process_delta_time() if is_inside_tree() else 1.0 / 60.0
	_shell_down = move_toward(_shell_down, 1.0 if _arm == "reload_shell" else 0.0, sdt * 4.0)
	raised *= 1.0 - RELOAD_LOWER * ease(_shell_down, -1.6)
	_bend = look_bend(pitch, lying_now or not bend_with_look or not armed, slide)
	# His own manner (manner_for): a lean, a head held a little to one side, and standing at ease
	# with the weapon down, a look round now and then.
	if not manner.is_empty() and not lying_now and fall <= 0.0:
		_bend += float(manner["lean"]) * (1.0 - 0.6 * ease(raised, -1.8)) * (1.0 - slide)
		var ease_want := (1.0 - smoothstep(0.1, 0.5, speed)) * (1.0 - ease(raised, -1.8)) * (1.0 - crouch)
		_at_ease = move_toward(_at_ease, ease_want, sdt * 2.0)
		_glance_clock += sdt
	# A shot rocks the shoulders back with the kick.
	_bend += kick_rot * 0.35 * (0.0 if lying_now else 1.0)
	# Hit: the chest knocked back and turned away from the bullet, the head thrown with it.
	if not lying_now:
		_bend += flinch.y * FLINCH_BEND * (FLINCH_WITH_CLIPS if _has_hit else 1.0)
	# A pistol is held out at arm's length at the eyes (the isosceles stance): the head stays up,
	# no cheek on a stock, and the body square to the target, not bladed.
	var long_gun := _slot != 1
	_head = head_turn(pitch, ease(raised, -1.8) if long_gun else 0.0, lying_now or not bend_with_look or not armed)
	if not manner.is_empty() and not lying_now:
		_head.y += float(manner["head"]) * (1.0 - ease(raised, -1.8))
	_raised_seen = 0.0 if lying_now or not armed else ease(raised, -1.8)
	_blade = (BLADE if long_gun else 0.0) * _raised_seen * (1.0 if bend_with_look else 0.0) * (1.0 - slide) * lerpf(1.0, BLADE_MOVING, smoothstep(0.3, 1.4, speed))
	# Crouched aimed (still or walking): the crouch clips hunch the back right over, and with the rifle
	# held level the head went down under it, the eyes on the ground. A rifleman's crouched walk keeps
	# the back straighter and the head up behind the sight.
	if bend_with_look and armed and not lying_now:
		# (And most of it with the rifle down too, CROUCH_UPRIGHT_LOW: seen from behind in third
		# person the crouched soldier's head was hidden under the pack, a body without one.)
		var hunch := crouch * lerpf(CROUCH_UPRIGHT_LOW, 1.0, _raised_seen)
		_bend += CROUCH_UPRIGHT * hunch + crouch_walk_upright(crouch, speed) * (1.0 - slide)
		_head.x += CROUCH_HEAD_UP * hunch
	if _tactical:
		_tactical_upper(crouch)
	# Falling free: the chest arched back whatever the look.
	if fall > 0.0:
		_bend = lerpf(_bend, FALL_ARCH, fall)
	# Knocked down: propped up off the ground, the head up looking ahead (not face down like the dead).
	_downed_seen = move_toward(_downed_seen, clampf(downed, 0.0, 1.0) if lying_now else 0.0, sdt * 2.5)
	if _downed_seen > 0.0:
		var lift := downed_lift(_bend, _head.x, _downed_seen)
		_bend = lift.x
		_head.x = lift.y
	_apply_twist()
	_fall_pose()
	# Lying down (the whole model tilted, `counter_tilt`): no walk under it (its legs kicked in the
	# air, "as if swimming"); the idle pose with the crawl's knees over it (ProneCrawl).
	var lying := counter_tilt > 0.5
	_prone_crawl(lying, speed)
	var g := _gait_level(0.0 if lying else speed, _gait_for(move_off))
	# (From one clip to the next over a sixth of a second, not at once.)
	_gait_x = move_toward(_gait_x, g.x, sdt * 6.0) if absf(g.x - _gait_x) < 1.5 else g.x
	# (Lying, the old idle under the crawl: the gait's idle end moved onto it.)
	if _tactical:
		_lying_stance = move_toward(_lying_stance, 1.0 if lying_now or fall > 0.5 else clampf(relaxed, 0.0, 1.0), sdt * 4.0)
	_tree.set(&"parameters/move/blend_position", _gait_x - _lying_stance * (1.0 - clampf(_gait_x, 0.0, 1.0)) if _tactical else _gait_x)
	if _has_shoulders:
		# (Held through the walk and the jog, the clip's own again towards the run and sprint.)
		_tree.set(&"parameters/shoulders/blend_amount", clampf(3.0 - _gait_x, 0.0, 1.0) * (1.0 - _lying_stance))
	if _tactical:
		# The tactical walk and jog: the clips of the way the legs go, blended for a diagonal; the
		# ready stance standing (lying, the old idle under the crawl).
		for li in TACTICAL_LEVELS.size():
			_tree.set(TACTICAL_BLEND_PARAMS[li], direction_blend(move_off, _dir_speeds[li]))
	# Going backwards (StrafeLegs): the walk played backwards (a run's; the tactical walk and jog
	# have their own backwards clips).
	# (And at a run whose way is behind the legs, whoever turned them.)
	var reverse := backward or (_tactical and absf(wrapf(move_off, -PI, PI)) > StrafeLegs.BACK_FROM)
	_tree.set(&"parameters/rate/scale", -g.y if reverse and g.x > (2.5 if _tactical else 0.5) else g.y)
	# Crouched and still: the crouch clip. Crouched and moving: the crouch walk clip at the pace of
	# the ground speed; without it, the walk with the body lowered and the knees bent over it (the
	# clip held the feet still: "as if sliding").
	var moving := smoothstep(0.15, 0.6, speed) if counter_tilt == 0.0 else 0.0
	if _crouch_walk_speed > 0.0:
		_tree.set(&"parameters/crouch/blend_amount", crouch)
		_tree.set(&"parameters/crouch_move/blend_amount", moving)
		# (Backwards, the crouch walk played backwards, as the walk is: it played ahead while the
		# body went back, and up to 2.6 times its pace: at 2.2 the crouched run of 1.6 m/s left the
		# feet at 1.45, the owner's phone test, Dec 12: "the legs stay still, as if he slides".)
		var crouch_rate := clampf(speed / _crouch_walk_speed, 0.6, 2.6)
		_tree.set(&"parameters/crouch_rate/scale", -crouch_rate if backward else crouch_rate)
	else:
		_tree.set(&"parameters/crouch/blend_amount", crouch * (1.0 - moving))
		_crouch_walk(crouch * moving * CROUCH_DROP)
	# Crouched and still: the back knee down on the ground (the clip's squat held it 0.38 m up).
	var settle := clampf(crouch, 0.0, 1.0) * (1.0 - moving) * (1.0 - clampf(slide, 0.0, 1.0)) \
		* (1.0 - clampf(kneel, 0.0, 1.0)) * (1.0 - clampf(swim, 0.0, 1.0)) * (1.0 - clampf(fall, 0.0, 1.0))
	_crouch_kneel(0.0 if lying or counter_tilt != 0.0 else settle)
	if _has_slide:
		_tree.set(&"parameters/slide/blend_amount", slide)
	_apply_jump(lying)
	if _has_kneel:
		_tree.set(&"parameters/kneel/blend_amount", clampf(kneel, 0.0, 1.0))
	if _has_swim:
		var sw := clampf(swim, 0.0, 1.0)
		_tree.set(&"parameters/swim/blend_amount", sw)
		if sw > 0.0:
			_swim_move = move_toward(_swim_move, swim_stroke(speed), sdt * 3.0)
			_tree.set(&"parameters/swim_move/blend_amount", _swim_move)
			_tree.set(&"parameters/swim_rate/scale", clampf(speed / SWIM_CLIP_SPEED, 0.7, 1.6))
		if _ik:
			_ik.influence = 1.0 - maxf(sw, clampf(pose, 0.0, 1.0))
	if _has_pose:
		_tree.set(&"parameters/pose/blend_amount", clampf(pose, 0.0, 1.0))
		_tree.set(&"parameters/pose_which/blend_amount", clampf(pose_which, 0.0, 1.0))
		if _ik and not _has_swim:
			_ik.influence = 1.0 - clampf(pose, 0.0, 1.0)
	if _has_vault:
		var vk := clampf(vault_weight, 0.0, 1.0) if vault_at >= 0.0 else 0.0
		_tree.set(&"parameters/vault/blend_amount", vk)
		if vk > 0.0:
			_tree.set(&"parameters/vault_seek/seek_request", lerpf(VAULT_CLIP_FROM, VAULT_CLIP_TO, clampf(vault_at, 0.0, 1.0)))
	_apply_hit()
	# The rifle (and the hands on it) follow the aim.
	if _aim_pivot:
		# (Its turn and place are worked out in `rot` and `pos` and set once before the action reads
		# them and once after: every set of a node's position or rotation goes down its whole
		# subtree, the weapons and the hands' targets, and it was set about 15 times a frame.)
		var rot := _aim_pivot.rotation
		# The rifle drops with the body when crouching (or the hands reach up to it), and
		# `counter_tilt` keeps it level when the whole model lies down (prone). Sliding, the body
		# leans back near the ground: the rifle comes down to its chest.
		var base := Vector3(0.0, lerpf(lerpf(1.4, 0.98, crouch), 0.62, slide if _has_slide else 0.0) - _clip_drop, 0.0)
		# The fists up (the weapon put away) are held as a raised weapon is: not at the low ready (it
		# pitched them down to the belly), following half the look's pitch.
		_guard_seen = move_toward(_guard_seen, 1.0 if _fists and _empty_handed else 0.0, get_process_delta_time() * GUARD_RATE)
		var up := maxf(ease(raised, -1.8), ease(_guard_seen, -1.6))
		var low := -LOW_READY * (1.0 - up)
		var low_ready := LOW_READY + (float(manner["carry"]) if not manner.is_empty() else 0.0)
		rot.x = lerpf(-low_ready, pitch * lerpf(1.0, GUARD_PITCH, _guard_seen), up) + counter_tilt
		# The low-ready part of the turn is about the shoulder, not the pivot's own origin.
		var shoulder := SHOULDER + (base - Vector3(0.0, 1.4, 0.0))
		var pos := shoulder + Basis(Vector3.RIGHT, low) * (base - shoulder)
		# The chest's bend carries the shoulder (and the rifle at it) forward looking down, back up.
		var below := Vector3(0.0, BEND_BELOW, 0.0)
		pos += Basis(Vector3.RIGHT, _bend) * below - below
		pos += SHOULDERED * ease(raised, -1.8) * (0.0 if lying else 1.0) * (1.0 - slide)
		# Aimed, the rifle is held steady against the steps (the knees take them, the sight stays
		# on the target: a rifleman's walk), only AIM_FOLLOW of the chest's bob reaching it.
		# A shot's kick: back into the shoulder and the muzzle up, the shoulders rocking back.
		pos.z += kick_back
		if _pistol.visible:
			Viewmodel.drive_slide(_pistol_slide, slide_back)
		elif not _long.is_empty():
			Viewmodel.drive_slide(_long["bolt"], slide_back)
		var carry := _body_carry((0.0 if lying else 1.0) * lerpf(1.0, AIM_FOLLOW / BODY_FOLLOW, _raised_seen))
		pos += carry
		# The weapon turns with the chest (twist: turning on the spot).
		rot.y = twist + action_turn(_arm, _arm_amount)
		# Sprinting (and not aiming): the rifle carried across the chest, muzzle up and to the left
		# (port arms, as soldiers run with it and as Call of Duty's tactical sprint), not pointed
		# ahead at the low ready.
		var dt := get_process_delta_time() if is_inside_tree() else 1.0 / 60.0
		var want_port := smoothstep(SPRINT_PORT_FROM.x, SPRINT_PORT_FROM.y, speed) * (1.0 - ease(raised, -1.8)) * (0.0 if lying else 1.0) * (1.0 - crouch)
		_port = move_toward(_port, want_port, dt * 3.5)
		if _port > 0.0:
			var k := ease(_port, -1.6)
			rot.x = lerpf(rot.x, PORT_ROT.x, k)
			rot.y += PORT_ROT.y * k
			pos += PORT_OFFSET * k
		# Standing easy (the lobby, `slung`): the rifle across the body, muzzle down to the left, as a
		# soldier holds it at rest (not pointed ahead at the low ready, nor out to the side).
		if slung > 0.0:
			var ks := ease(clampf(slung, 0.0, 1.0), -1.6)
			rot.x = lerpf(rot.x, SLUNG_ROT.x, ks)
			rot.y += SLUNG_ROT.y * ks
			pos += SLUNG_OFFSET * ks
		rot.x += kick_rot
		# Against a wall: the muzzle up and the weapon in to the chest (it went through the wall).
		if wall_raise > 0.0:
			var wk := ease(wall_raise, -1.6)
			rot.x += WALL_TILT * wk
			pos += WALL_PULL * wk
		# Standing still: breathing (gone as the steps take over).
		# A hurt arm (`arm_hurt`, set by the body): the weapon sags and trembles.
		if arm_hurt > 0.0:
			var tt := Time.get_ticks_msec() / 1000.0 + _breath_phase
			rot.x += (-ARM_SAG_TP + (sin(TAU * 7.3 * tt) + 0.6 * sin(TAU * 11.1 * tt)) * ARM_TREMOR_TP) * arm_hurt
			rot.y += sin(TAU * 6.1 * tt + 0.7) * ARM_TREMOR_TP * arm_hurt
		# Out of breath (`puff`, set by the body): faster and deeper, and seen walking too.
		_breath_clock += dt * lerpf(float(manner.get("breath", 1.0)), PUFF_RATE, puff)
		var still := maxf(1.0 - smoothstep(0.1, 0.6, speed), puff * (1.0 - smoothstep(2.0, 4.0, speed))) * (0.0 if lying else 1.0)
		if still > 0.0:
			var br := idle_breath(_breath_clock, _breath_phase, _raised_seen) * still * lerpf(1.0, PUFF_DEPTH, puff)
			pos += Vector3(br.z, br.x, 0.0)
			rot.x += br.y
		# Just switched weapons: the new one comes up from the side (a long gun) or the hip
		# holster (a pistol), muzzle down, over the draw (it popped into the hands at once).
		if draw > 0.0:
			var dk := ease(draw, 0.6)
			rot.x -= (DRAW_DIP_PISTOL if _slot == 1 else DRAW_DIP) * dk
			pos += (DRAW_FROM_PISTOL if _slot == 1 else DRAW_FROM) * dk
		_aim_pivot.position = pos
		_aim_pivot.rotation = rot
		_apply_action()
		rot = _aim_pivot.rotation
		pos = _aim_pivot.position
		# The weapon rolls a little with the chest's sway (a reload's tip is set in _apply_action).
		rot.z += -carry.x * BODY_ROLL + PORT_ROT.z * ease(_port, -1.6)
		# Leaning: the rifle goes over with the chest, about the waist, and cants with it.
		if absf(side_bend) > 0.001:
			var waist := pos - Vector3(0.0, SIDE_BELOW, 0.0)
			pos = waist + Basis(Vector3.FORWARD, side_bend) * (pos - waist)
			rot.z -= side_bend
		_aim_pivot.position = pos
		_aim_pivot.rotation = rot


## Port arms at a sprint: from what speed it comes in fully (m/s), the rifle's turn (pitch: muzzle
## up; yaw: to the left across the chest; roll) and its shift (metres: in to the chest and up).
const SPRINT_PORT_FROM := Vector2(4.4, 5.4)
const PORT_ROT := Vector3(0.45, 0.75, -0.45)
const PORT_OFFSET := Vector3(-0.06, -0.08, 0.1)
var _port := 0.0
## Standing easy with the rifle across the body (0..1; the lobby's: lobby_idle): its turn (pitch:
## muzzle down; yaw: to the left across the body) and its shift (metres: in to the body, down).
var slung := 0.0
const SLUNG_ROT := Vector3(-0.6, 0.7, 0.0)
const SLUNG_OFFSET := Vector3(0.12, -0.06, -0.05)

## The chest turned from the hips (radians, positive left), set by the body each frame: turning on
## the spot, the feet stay and the chest turns (TurnTwist).
var twist := 0.0
## Moving backwards: the legs' clip plays backwards (set by the body each frame).
var backward := false
var _twist_mod: TurnTwist
## The look's pitch taken by the spine (the rest by the arms and the rifle): BEND_SHARE of it,
## within BEND_MAX, about a point BEND_BELOW under the shoulder (where the bent bones turn on
## average), so the shoulder and the rifle at it move with the chest. Off for a before/after look.
const BEND_SHARE := 0.4
const BEND_MAX := 0.45
const BEND_BELOW := 0.25
## Leaning (NetPlayer: LEAN_TILT of the body from the feet, LEAN_BEND at the waist): the chest's
## sideways bend (radians, + to the right), and how far below the rifle the waist it bends at is (m).
var side_bend := 0.0
const SIDE_BELOW := 0.42
var bend_with_look := true
var _bend := 0.0
## The head: HEAD_SHARE of the look's pitch on top of the spine's, and aimed (raised), the cheek down
## onto the stock: CHEEK_DIP forward and CHEEK_ROLL over to the right.
const HEAD_SHARE := 0.35
const CHEEK_DIP := 0.18
const CHEEK_ROLL := 0.22
var _head := Vector2.ZERO
## Aiming, the body blades (the chest turned BLADE to the right, the left shoulder forward and the
## right one back, the head turned back to the sight), as a rifleman stands: square to the target,
## the left arm was stretched straight out to the handguard (80% of its reach) and the right one
## folded tight (30%). The left hand also comes back along the handguard (LEFT_SLIDE, model space).
const BLADE := 0.32
## Moving, the chest squarer (BLADE_MOVING of it from a walk on): the hips and legs face the way.
const BLADE_MOVING := 0.6
## Aimed, how much of the chest's bob reaches the rifle (BODY_FOLLOW at the low ready).
const AIM_FOLLOW := 0.3
## Crouch-walking aimed: the back straightened by (radians, back +) and the head lifted by.
const CROUCH_UPRIGHT := 0.4
const CROUCH_UPRIGHT_LOW := 1.0
const CROUCH_HEAD_UP := 0.3
## ... and walking crouched, more (crouch_walk_upright): the crouch walk's clip bends the back much
## further than the still crouch, 40 degrees over the hips with CROUCH_UPRIGHT (17 still), the upper
## back curled over (its pieces from the hips 29, 18, 57 degrees) and the head's crown under the
## pack's top: from behind in third person a pack walking on legs. With it 21 degrees (26, 0, 28),
## the crown 0.13 m over the second pack (tools/tpp_crouch_probe.gd).
const CROUCH_WALK_UPRIGHT := 0.5
const LEFT_SLIDE := Vector3(0.0, -0.04, 0.05)
var _blade := 0.0
var _raised_seen := 0.0
## Going down to lie: the left hand on the ground at `_brace_at` (world) by `_brace` (0..1).
var _brace := 0.0
var _brace_at := Vector3.ZERO


## The crouch walk's own straightening of the back (radians, back +) at `crouch` and `speed` m/s.
static func crouch_walk_upright(crouch: float, speed: float) -> float:
	return CROUCH_WALK_UPRIGHT * clampf(crouch, 0.0, 1.0) * smoothstep(0.15, 0.6, speed)


## Puts the left hand down on the ground at `at` (world), by `amount` 0..1 (0: on the weapon).
func set_brace(amount: float, at: Vector3) -> void:
	_brace = clampf(amount, 0.0, 1.0)
	_brace_at = at


## The head's turn (pitch up +, roll to the right +) for a look `pitch` with the weapon `raised` 0..1.
static func head_turn(pitch: float, raised: float, off: bool) -> Vector2:
	if off:
		return Vector2.ZERO
	var r := clampf(raised, 0.0, 1.0)
	return Vector2(clampf(pitch, -1.2, 1.2) * HEAD_SHARE - CHEEK_DIP * r, CHEEK_ROLL * r)


## The spine's share of a look `pitch` (radians, up +): none lying down, less sliding.
static func look_bend(pitch: float, off: bool, slide_amount: float) -> float:
	if off:
		return 0.0
	return clampf(pitch * BEND_SHARE, -BEND_MAX, BEND_MAX) * (1.0 - clampf(slide_amount, 0.0, 1.0))


## The head's turn for a look round now (manner_for), standing at ease only.
func _glance() -> float:
	if manner.is_empty() or _at_ease <= 0.0:
		return 0.0
	return glance_turn(_glance_clock, float(manner["glance"]), float(manner["glance_far"])) * ease(_at_ease, -1.6)


func _apply_twist() -> void:
	if skeleton == null:
		return
	if _twist_mod == null:
		if absf(twist) < 0.001 and _at_ease <= 0.0 and manner.is_empty() and absf(_bend) < 0.001 and absf(side_bend) < 0.001 and _head.is_zero_approx() and _blade < 0.001 and flinch.is_zero_approx() and _arm_amount <= 0.0 \
				and absf(_clip_chest) < 0.001 and absf(_clip_head) < 0.001:
			return
		_twist_mod = TurnTwist.new()
		skeleton.add_child(_twist_mod)
		skeleton.move_child(_twist_mod, 0)
	# (A tactical clip's own chest turn squared back, CHEST_SQUARE of it, and its head to the aim.)
	_twist_mod.twist = twist - _blade - flinch.x * FLINCH_TWIST + action_turn(_arm, _arm_amount) - _clip_chest * CHEST_SQUARE
	_twist_mod.head_yaw = _blade - (_clip_head - _clip_chest * CHEST_SQUARE) + _glance()
	_twist_mod.bend = _bend + action_lean(_arm, _arm_amount)
	_twist_mod.side = side_bend
	_twist_mod.head_pitch = _head.x + flinch.y * FLINCH_HEAD * (FLINCH_WITH_CLIPS if _has_hit else 1.0) + (PILLS_HEAD_BACK * ease(_arm_amount, -1.6) if _arm == "pills" else 0.0)
	_twist_mod.head_roll = _head.y


## The rifle and the arms on it ride the body (the owner, Nov 1: "natural, not like a robot"): the
## legs' clips move the chest up and down and side to side with each step, and the rifle stayed
## nailed in the air in front of it. Now the pivot follows the chest's movement about its own
## average (BODY_FOLLOW of it; the average, over BODY_AVERAGE seconds, takes in a clip's lean
## and a crouch, which the pivot's own height already has), and rolls a little with the sway.
const BODY_FOLLOW := 0.9
const BODY_AVERAGE := 0.8
const BODY_ROLL := 2.2
var _chest_bone := -2
var _chest_mean := Vector3.INF
func _body_carry(weight: float) -> Vector3:
	if skeleton == null:
		return Vector3.ZERO
	if _chest_bone == -2:
		_chest_bone = skeleton.find_bone("Bip01 Spine2")
	if _chest_bone < 0 or not skeleton.is_inside_tree():
		return Vector3.ZERO
	var at := to_local(skeleton.global_transform * skeleton.get_bone_global_pose(_chest_bone).origin)
	var dt := get_process_delta_time() if is_inside_tree() else 1.0 / 60.0
	if _chest_mean == Vector3.INF:
		_chest_mean = at
	_chest_mean = _chest_mean.lerp(at, 1.0 - exp(-dt / BODY_AVERAGE))
	return (at - _chest_mean) * BODY_FOLLOW * weight


## The arms leave the weapon for a move: "cook" (a grenade drawn back behind the head), "throw"
## (the arm come over and forward), "climb" (both hands up on a ledge, the weapon hanging muzzle
## down), "heal" (the weapon let down, the right hand winding a bandage round the left forearm
## held across the chest, as PUBG's), "inject" (the same arms, the right hand pushing a syringe into
## the left forearm), "pills" (the weapon let down, the right hand tipping a bottle to the mouth),
## "reload" (`amount` is how far into it: _reload_hands); ""
## holds the weapon. `amount` 0..1 blends the move in.
## The chest's turn for move `arm` at `amount` (0..1): away drawing a grenade back, into the throw.
static func action_turn(arm: String, amount: float) -> float:
	match arm:
		"cook":
			return COOK_TURN * ease(clampf(amount, 0.0, 1.0), -1.6)
		"throw":
			return THROW_TURN * ease(clampf(amount, 0.0, 1.0), -1.6)
		"punch":
			return PUNCH_TURN * clampf(amount, 0.0, 1.0)
		"punch_l":
			return -PUNCH_TURN * clampf(amount, 0.0, 1.0)
	return 0.0


## How far the body is sunk swimming `amount` of the way in (0..1) at `speed` (m/s): to the
## shoulders treading water (TREAD_SINK), to the back's top in the stroke (STROKE_SINK). The water
## is drawn CityMap.WATER_RISE over the bed the feet stand on; the bed hides what is under it.
const TREAD_SINK := 1.0
const STROKE_SINK := 0.8
static func swim_sink(amount: float, speed: float) -> float:
	return lerpf(TREAD_SINK, STROKE_SINK, swim_stroke(speed)) * ease(clampf(amount, 0.0, 1.0), -1.6)


## How much of the stroke (against the tread) at swimming speed `speed` (m/s).
static func swim_stroke(speed: float) -> float:
	return smoothstep(SWIM_MOVE_FROM.x, SWIM_MOVE_FROM.y, speed)


## A punch is thrown from the hips: the chest turns into it (the punching shoulder forward,
## PUNCH_TURN radians at full reach) and leans in over the front foot (PUNCH_LEAN); the arm alone
## shot out from a square chest, like a piston.
const PUNCH_TURN := 0.38
const PUNCH_LEAN := 0.14


## The spine's lean for move `arm` `amount` of the way (radians, back +).
static func action_lean(arm: String, amount: float) -> float:
	if arm == "punch" or arm == "punch_l":
		return -PUNCH_LEAN * clampf(amount, 0.0, 1.0)
	return 0.0


func set_action(action: String, amount: float) -> void:
	_arm = action
	_arm_amount = clampf(amount, 0.0, 1.0) if action != "" else 0.0


## A grenade cooked and thrown: the rifle in the left hand let down this far (radians), and the chest
## turned (radians, left +) away from the throw drawing back, round into it throwing (the arm went
## up and out with the chest square on, like a signal).
const THROW_LET_DOWN := -0.7
## Pills: the head tipped back to swallow (radians, up +) as the bottle comes to the mouth (it stayed
## level, the bottle pushed into the face).
const PILLS_HEAD_BACK := 0.45
const COOK_TURN := -0.4
const THROW_TURN := 0.3
## The weapon let down for a heal, crouched: its muzzle this far down (radians; -1.2 standing).
const LET_DOWN_CROUCHED := -0.65
## Hand places of each move, in the model's space (facing -Z, feet at the origin).
const ACTION_HANDS := {
	"cook": [Vector3(0.26, 1.62, 0.2), Vector3()],
	"throw": [Vector3(0.02, 1.3, -0.5), Vector3()],
	"climb": [Vector3(0.24, 1.98, -0.38), Vector3(-0.24, 1.98, -0.38)],
	"heal": [Vector3(0.02, 1.32, -0.32), Vector3(-0.1, 1.28, -0.28)],
	"inject": [Vector3(0.04, 1.36, -0.3), Vector3(-0.1, 1.28, -0.28)],
	"pills": [Vector3(0.06, 1.6, -0.2), Vector3()],
	# Reviving, on a knee (lowered by ARMS_CROUCH_DROP): both hands down on the teammate's chest ahead.
	"revive": [Vector3(0.07, 0.92, -0.58), Vector3(-0.09, 0.92, -0.54)],
	# A punch with the weapon put away (Loadout.punch_*): the right fist out at the face ahead, or the
	# left (the other hand stays up in the guard).
	"punch": [Vector3(0.05, 1.55, -0.66), Vector3()],
	"punch_l": [Vector3(), Vector3(-0.04, 1.56, -0.68)],
}
## Healing: how far the winding hand goes round the forearm (m) and how fast (turns a second).
const HEAL_WIND := 0.06
const HEAL_WIND_RATE := 1.6
## Crouched, the body is this much lower (the eye drops 1.62 -> 1.1 m): the hands of a cook, a
## throw or a heal with it (placed for standing, they were out of the arm's reach crouched: the arm
## stretched up, the cooked grenade, held at the target, hung in the air over the hand).
const ARMS_CROUCH_DROP := 0.5


## The hands' places for `arm` (one of ACTION_HANDS) crouched `crouch` (0..1), in the model's
## space: lowered with the body, except for a climb (made standing).
static func action_hands(arm: String, crouch: float) -> Array:
	var hands: Array = ACTION_HANDS[arm]
	var drop := Vector3(0.0, ARMS_CROUCH_DROP * clampf(crouch, 0.0, 1.0), 0.0) if arm != "climb" else Vector3()
	return [hands[0] - drop if hands[0] != Vector3() else Vector3(), hands[1] - drop if hands[1] != Vector3() else Vector3()]


func _apply_action() -> void:
	if _right_target == null:
		return
	_right_target.position = _right_rest
	_left_target.position = _left_rest + (LEFT_SLIDE * _raised_seen if _slot != 1 else Vector3.ZERO)
	if _stow > 0.0:
		_stow = maxf(_stow - get_process_delta_time() / STOW_TIME, 0.0)
		var st := stow_hands(1.0 - _stow)
		_right_target.position = st[0]
		_left_target.position = st[1]
	if _wounded and _prone_crawl_mod and _downed_seen > 0.0:
		_left_target.position += downed_stroke(_prone_crawl_mod.phase, _prone_crawl_mod.amount * _downed_seen)
	# Falling free: the hands up beside the head, the elbows out (the box position).
	if fall > 0.0 and _empty_handed and not _on_lines and not _wounded:
		var to_pivot := _aim_pivot.transform.affine_inverse()
		_right_target.position = _right_target.position.lerp(to_pivot * FALL_RIGHT_HAND, fall)
		_left_target.position = _left_target.position.lerp(to_pivot * mirrored(FALL_RIGHT_HAND), fall)
	# Steering: the line on the side of the turn pulled down.
	if _on_lines and _empty_handed and not _wounded and steer != 0.0:
		var pull := STEER_PULL * (1.0 - flare)
		_right_target.position.y -= pull * maxf(steer, 0.0)
		_left_target.position.y -= pull * maxf(-steer, 0.0)
	# The flare: the steering lines pulled down to the hips.
	if flare > 0.0 and _on_lines and not _wounded:
		var to_pivot := _aim_pivot.transform.affine_inverse()
		_right_target.position = _right_target.position.lerp(to_pivot * FLARE_RIGHT_HAND, flare)
		_left_target.position = _left_target.position.lerp(to_pivot * mirrored(FLARE_RIGHT_HAND), flare)
	if _brace > 0.0 and _aim_pivot.is_inside_tree():
		_left_target.position = _left_target.position.lerp(_aim_pivot.to_local(_brace_at), ease(_brace, -1.6))
	# Bleeding, standing still and not aiming: the left hand off the weapon, pressed to the wound at
	# the side (it held the weapon as if nothing had happened).
	if bleed_press > 0.0 and _arm == "" and _aim_pivot.is_inside_tree():
		var at := to_global(BLEED_PRESS - Vector3(0.0, ARMS_CROUCH_DROP * clampf(_crouch_seen, 0.0, 1.0), 0.0))
		_left_target.position = _left_target.position.lerp(_aim_pivot.to_local(at), ease(bleed_press, -1.6))
	if _rifle_mag and _arm != "reload":
		_rifle_mag.transform = _rifle_mag_rest
		_rifle_mag.visible = true
	# (Only a reload tips the rifle over; set afresh each frame, it does not build up.)
	_aim_pivot.rotation.z = 0.0
	if _hand_grenade:
		_hand_grenade.visible = _arm == "cook" and _arm_amount > 0.3
	if _hand_syringe:
		_hand_syringe.visible = _arm == "inject" and _arm_amount > 0.3
	if _hand_pills:
		_hand_pills.visible = _arm == "pills" and _arm_amount > 0.3
	# The pump racked back and forward with the left hand on it.
	if _shotgun_pump:
		_shotgun_pump.position = _shotgun_pump_rest + Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL * pump)
		if _held == 3 and pump > 0.0:
			# (The shotgun lies along the pivot's -Z: back is +Z.)
			_left_target.position += Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL * pump)
	if _arm == "reload":
		_reload_hands(_arm_amount)
		return
	if _shell_down > 0.0:
		_shell_hands(_arm_amount if _arm == "reload_shell" else 1.0, ease(_shell_down, -1.6))
		if _arm == "reload_shell":
			return
	if _arm_amount <= 0.0 or not ACTION_HANDS.has(_arm):
		return
	var hands: Array = ACTION_HANDS[_arm]
	if _arm == "climb" or _arm == "heal" or _arm == "inject" or _arm == "pills" or _arm == "revive":
		# Let down muzzle first; crouched, less far (the hunched back tipped it until its stock stood up
		# behind the shoulder).
		var down := -1.2 if _arm == "climb" else lerpf(-1.2, LET_DOWN_CROUCHED, clampf(_crouch_seen, 0.0, 1.0))
		_aim_pivot.rotation.x = lerpf(_aim_pivot.rotation.x, down, _arm_amount)
	elif _arm == "cook" or _arm == "throw":
		# A grenade in the right hand: the rifle held in the left alone, let down off the aim (it
		# stayed shouldered, pointed level, with nothing at the grip).
		_aim_pivot.rotation.x = lerpf(_aim_pivot.rotation.x, THROW_LET_DOWN, _arm_amount)
	var placed := action_hands(_arm, _crouch_seen)
	var right: Vector3 = placed[0]
	var left: Vector3 = placed[1]
	if _arm == "heal":
		var turn := TAU * HEAL_WIND_RATE * Time.get_ticks_msec() / 1000.0
		right += Vector3(0.0, sin(turn), cos(turn)) * HEAL_WIND
	elif _arm == "inject":
		# Pushed in and held: a short stab toward the forearm, then still.
		var stab := minf(fmod(Time.get_ticks_msec() / 1000.0, 5.0), 1.0)
		right += Vector3(-0.03, -0.05, 0.02) * stab
	var to_pivot := _aim_pivot.transform.affine_inverse()
	if hands[0] != Vector3():
		_right_target.position = _right_rest.lerp(to_pivot * right, _arm_amount)
	if hands[1] != Vector3():
		_left_target.position = _left_rest.lerp(to_pivot * left, _arm_amount)


## A reload seen from outside, `progress` 0..1 of it (as Call of Duty's and PUBG's bodies show it,
## a cue to push): the left hand leaves the foregrip for a magazine pouch on the vest, brings it up
## to the magazine well under the rifle and goes back; the rifle tips over a little meanwhile.
## The places in the model's space (facing -Z, feet at the origin), lowered when crouched.
const RELOAD_POUCH := Vector3(-0.1, 1.02, -0.14)
const RELOAD_WELL := Vector3(0.03, 1.2, -0.3)
const RELOAD_TIP := 0.35
## A shell at a time (a shotgun): the left hand from the loading port under the receiver
## (SHOTGUN_PORT, from the gun's middle) down to the shells on the belt and back up, each shell
## (`progress` 0..1 of one), the gun tipped over to show the port; `weight` 0..1 how far into the
## loading it is (from the pump and back to it).
const SHELL_BELT := Vector3(-0.12, 1.0, -0.1)
var _shell_down := 0.0
## A shot's kick, seen from outside (set by the body each frame): the weapon driven back into the
## shoulder `kick_back` m and its muzzle up `kick_rot` radians, the shoulders rocking back with it;
## it fired with nothing moving at all.
var kick_back := 0.0
var kick_rot := 0.0
## The pistol's slide (0 home .. 1 back, Viewmodel.slide_back): it cycles on each shot and stays back
## on an empty magazine, seen from outside as in the hands.
var slide_back := 0.0
## The pistol's cycling slide (Viewmodel._find_slide).
var _pistol_slide := {}
## How close a wall ahead is (0..1, set by the body: NetPlayer), and what it does to the weapon: its
## muzzle turned up WALL_TILT rad and the weapon pulled in by WALL_PULL (model space).
var wall_raise := 0.0
const WALL_TILT := 0.9
const WALL_PULL := Vector3(0.02, 0.05, 0.18)
## Standing still, the weapon breathes with the chest (it hung in the air dead still, a statue):
## up and down BREATH_RISE m and its muzzle BREATH_PITCH rad at BREATH_RATE breaths a second, with a
## slower drift across, half of it when aimed; each body on its own phase.
const BREATH_RATE := 0.25
const BREATH_RISE := 0.005
const BREATH_PITCH := 0.012
const BREATH_DRIFT := 0.004
var _breath_phase := randf() * TAU
var _breath_clock := 0.0
## Out of breath (0..1, set by the body: stamina run low): the breath PUFF_RATE times as fast and
## PUFF_DEPTH as deep, the shoulders and the weapon heaving with it.
var puff := 0.0
## A hurt arm (0..1, set by the body): the weapon sagged ARM_SAG_TP rad and trembling ARM_TREMOR_TP.
var arm_hurt := 0.0
## Bleeding (0..1, set by the body): the left hand pressed to the wound at BLEED_PRESS (model space:
## the left side, above the belt), standing still and not aiming.
var bleed_press := 0.0
const BLEED_PRESS := Vector3(-0.1, 1.08, -0.1)
const ARM_SAG_TP := 0.08
const ARM_TREMOR_TP := 0.006
const PUFF_RATE := 2.6
const PUFF_DEPTH := 3.0


## The breath's (rise m, pitch rad, drift m) at `t` seconds on `phase`, `aimed` 0..1.
static func idle_breath(t: float, phase: float, aimed: float) -> Vector3:
	var k := lerpf(1.0, 0.5, clampf(aimed, 0.0, 1.0))
	var b := sin(t * TAU * BREATH_RATE + phase)
	var d := sin(t * TAU * BREATH_RATE * 0.37 + phase * 1.7)
	return Vector3(b * BREATH_RISE, b * BREATH_PITCH, d * BREATH_DRIFT) * k


## Switching weapons: 1 the moment the switch starts, 0 once the new one is up (set by the body).
var draw := 0.0
const DRAW_DIP := 1.0
const DRAW_FROM := Vector3(0.12, -0.3, 0.12)
## (The pistol out of the holster on the right hip, muzzle straight down: turned down about the
## pivot, ahead of which it is held, it hung by the knee in the air, away from the hand.)
const DRAW_FROM_PISTOL := Vector3(0.2, -0.1, 0.15)
const DRAW_DIP_PISTOL := 1.3
## Hit: the body jerked by the bullet (set by the body each frame): x the push across it (+ to its
## right), y along it (+ backwards), already scaled by how long ago (flinch_curve). A body that was
## shot showed nothing until it died.
var flinch := Vector2.ZERO
const FLINCH_BEND := 0.3
const FLINCH_TWIST := 0.35
const FLINCH_HEAD := 0.25
## Hit, as the clips play it (set by NetPlayer): seconds since the hit (-1 none), the push along the
## body (+ backwards: shot from the front; - shot from behind), a hit in the head, and how hard
## (0..1). Quaternius' hit_chest and hit_head clips (motion capture) jerk the spine, neck and head
## by their own motion (added on top of what the body is doing, HIT_BONES only, so the legs keep
## walking and the hands keep the weapon); from behind the chest's played backwards (bent forward).
## Kneeling over a teammate to revive them (set by NetPlayer, 0..1): both knees down and the back bent
## over, as Quaternius' Fixing_Kneeling (UAL1, CC0) is held 2 s in, on the hips, legs and back
## (the hands stay on the teammate: the "revive" arm action). Until Dec 12 it was the crouch on one knee.
## (kneel.res is that held pose alone, cut by tools/animation/pose_cut.gd.)
var kneel := 0.0
const KNEEL_BONES := ["Bip01 Pelvis", "Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 L Toe0",
	"Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot", "Bip01 R Toe0",
	"Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head"]
var _has_kneel := false
## Over a wall or up onto a ledge (set by NetPlayer, which moves the body along the vault's path): how
## far through it (0..1, -1 not vaulting) and how much shows. Quaternius' ClimbUp_1m (UAL2, CC0), a
## running hop over a 1 m wall, from VAULT_CLIP_FROM to VAULT_CLIP_TO s, on the legs and back
## (VAULT_BONES: not the hips, whose height is the path's, nor the arms, on the weapon or the ledge):
## the knees drawn up over the top and a stride out of it (they hung straight, walking in the air).
var vault_at := -1.0
var vault_weight := 0.0
const VAULT_CLIP_FROM := 0.06
const VAULT_CLIP_TO := 0.6
const VAULT_BONES := ["Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 L Toe0",
	"Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot", "Bip01 R Toe0",
	"Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2"]
var _has_vault := false
var _has_swim := false
var _has_pose := false
## A whole-body pose over everything (0..1; the lobby's: LobbyStage), the weapon put away first and
## the hands' IK let go: `pose_which` 0 the arms folded, 1 a hand talking.
var pose := 0.0
var pose_which := 0.0


## The lobby's idle (the owner, Dec 14: "اللاعب واقف وشكله قديم"), as the phone shooters' lobbies
## keep their soldiers alive: over LOBBY_CYCLE seconds he stands easy shifting his weight and
## looking round (his manner's glances), checks his rifle (up, looked down at), puts it on his back
## and folds his arms, talks with a hand, and takes it back. Called each frame with the lobby's
## clock `t` (negative: still, at ease) and his place `variant` (0..3): each place out of step with
## the others, his own sway and his own manner, as a squad stands side by side.
func lobby_idle(t: float, variant := 0) -> void:
	if manner.is_empty() or int(get_meta("lobby_variant", -1)) != variant:
		set_meta("lobby_variant", variant)
		manner = manner_for(variant + 7)
	var b := lobby_beat(t, variant)
	var armed: bool = b["armed"]
	if bool(get_meta("lobby_armed", true)) != armed:
		set_meta("lobby_armed", armed)
		set_empty_handed(not armed)
		set_carried(null if armed else (load(LOBBY_RIFLE) as WeaponData), null, null)
	pose = b["pose"]
	pose_which = b["which"]
	side_bend = b["side"]
	# Upright and easy, not the fight's ready stance (its knees bent, the chest turned over the
	# gun); the chest turned so the rifle lies across the body, both hands on it (square on, the
	# right arm reached out for it).
	relaxed = 1.0 - float(b["raised"]) * 0.6
	# The rifle across the body, muzzle down (slung), but for the check, when it comes up.
	slung = lobby_slung(float(b["raised"]))
	twist = lerpf(LOBBY_EASE_TWIST * relaxed, LOBBY_SLUNG_TWIST, slung)
	animate(0.0, 0.0, float(b["pitch"]), 0.0, float(b["raised"]))


const LOBBY_RIFLE := "res://data/weapons/rifle.tres"
const LOBBY_CYCLE := 30.0
## [from, to] seconds into the cycle: the rifle checked; the arms folded (the rifle on the back a
## little inside it); the hand talking (inside the fold).
const LOBBY_CHECK := [7.0, 10.5]
const LOBBY_FOLD := [16.0, 24.0]
const LOBBY_TALK := [20.0, 22.6]
## How long the folded arms ease in or out (s).
const LOBBY_POSE_EASE := 0.6
## The rifle's raise standing easy (0 the low ready, 1 at the eye): a little up, across the body.
const LOBBY_EASE_RAISED := 0.28
## The rifle checked: how far it comes up (lobby_beat); the chest's turn with it slung.
const LOBBY_CHECK_RAISED := 0.55
const LOBBY_SLUNG_TWIST := -0.1


## How far the rifle is slung across the body (0..1) for the lobby's `raised`: all of it at ease,
## none at the check's top.
static func lobby_slung(raised: float) -> float:
	return clampf((LOBBY_CHECK_RAISED - raised) / (LOBBY_CHECK_RAISED - LOBBY_EASE_RAISED), 0.0, 1.0)
## The chest's turn standing easy (radians), over the upright idle.
const LOBBY_EASE_TWIST := -0.45
## Each place's start in the cycle (s): no two of the squad doing the same at once.
const LOBBY_PHASES := [0.0, 11.0, 4.5, 19.0]


## Boarding the plane at a match's start (the boarding scene: the squad walks up the transport's
## rear ramp): walking ahead at `speed` m/s up a slope of `slope` radians (+ up), the rifle carried
## at the low ready, the eyes down the ramp a little (BOARD_LOOK of the slope: more bent him over the gun, hunched as if under fire).
## The caller moves him (no root motion) and stands him on the ramp's surface, upright.
func board_walk(speed: float, slope: float) -> void:
	if not bool(get_meta("lobby_armed", true)):
		set_meta("lobby_armed", true)
		set_empty_handed(false)
		set_carried(null, null, null)
	pose = 0.0
	relaxed = 0.0
	slung = 0.0
	twist = 0.0
	side_bend = 0.0
	animate(speed, 0.0, -slope * BOARD_LOOK, 0.0, 0.0)


## How much of the ramp's slope the look (and the chest) goes down by, walking up it.
const BOARD_LOOK := 0.3
## The seeds a squad's mates are dressed by when their own choices are not known.
const BOARD_SEED := 4100


## Dresses a squad of 1..4 (`squad`, SoldierModel nodes, before or after they enter the tree): the
## first in the player's own choice `own` (Settings.outfit), the others in `mates` (their own
## choices, as sent over the wire; empty or missing: a set picked by seed, as the bots are dressed).
## The city's camo is worn where a choice is "as issued": set Outfits.city to the map first.
static func dress_squad(squad: Array, own: Dictionary, mates: Array = []) -> void:
	for i in squad.size():
		var s: Node3D = squad[i]
		var o: Dictionary = own if i == 0 else (mates[i - 1] as Dictionary if i - 1 < mates.size() else {})
		if i > 0 and o.is_empty():
			o = Outfits.for_seed(BOARD_SEED + i)
		s.set("team", -1)
		s.set_outfit(o)


## The idle at `t` seconds for the place `variant` (t negative: still at ease): "raised" the rifle,
## "pitch" the look (radians, + up), "side" the weight on one leg (side bend, radians), "pose" the
## folded arms or the talk over all (0..1), "which" 0 folded, 1 talking, "armed" the rifle in hand.
static func lobby_beat(t: float, variant := 0) -> Dictionary:
	var out := {"raised": LOBBY_EASE_RAISED, "pitch": 0.0, "side": 0.0, "pose": 0.0, "which": 0.0, "armed": true}
	if t < 0.0:
		return out
	var c := fposmod(t + float(LOBBY_PHASES[posmod(variant, LOBBY_PHASES.size())]), LOBBY_CYCLE)
	# The weight from leg to leg, slowly (a sway of some 11 s, a little different each place).
	var sway := 11.0 + 1.3 * posmod(variant, 4)
	out["side"] = 0.035 * sin(c * TAU / sway)
	var check := _lobby_bump(c, LOBBY_CHECK[0], LOBBY_CHECK[1], 0.7)
	out["raised"] = lerpf(LOBBY_EASE_RAISED, LOBBY_CHECK_RAISED, check)
	out["pitch"] = -0.32 * check
	out["side"] = float(out["side"]) * (1.0 - check)
	out["pose"] = _lobby_bump(c, LOBBY_FOLD[0], LOBBY_FOLD[1], LOBBY_POSE_EASE)
	out["which"] = _lobby_bump(c, LOBBY_TALK[0], LOBBY_TALK[1], 0.5)
	out["armed"] = not (c > LOBBY_FOLD[0] + LOBBY_POSE_EASE * 0.5 and c < LOBBY_FOLD[1] - LOBBY_POSE_EASE * 0.5)
	return out


## 0 outside [from, to], 1 inside, eased in and out over `ramp` seconds.
static func _lobby_bump(c: float, from: float, to: float, ramp: float) -> float:
	if c <= from or c >= to:
		return 0.0
	return smoothstep(0.0, 1.0, minf((c - from) / ramp, (to - c) / ramp))
## In deep water (0..1, eased by the body: NetPlayer): the swim clips over everything, the weapon put
## away and the hands' IK let go. The stroke plays at its own pace times the swimming speed over
## SWIM_CLIP_SPEED (the clip's own travel, m/s), from the tread (still) to the stroke (moving) over
## SWIM_MOVE_FROM m/s.
var swim := 0.0
const SWIM_CLIP_SPEED := 0.62
const SWIM_MOVE_FROM := Vector2(0.08, 0.3)
var _swim_move := 0.0
var hit_time := -1.0
var hit_back := 0.0
var hit_head := false
var hit_power := 1.0
const HIT_BONES := ["Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck", "Bip01 Head"]
## (With the clips the procedural flinch keeps this much of its bend and head nod; its twist stays.)
const FLINCH_WITH_CLIPS := 0.4
var _has_hit := false


## How much of a hit's jerk shows `t` seconds after it: at once, gone over about a quarter second.
static func flinch_curve(t: float) -> float:
	if t < 0.0:
		return 0.0
	if t < 0.04:
		return t / 0.04
	return exp(-(t - 0.04) / 0.12)


## How much of a shot's kick shows `t` seconds after it: in at once (KICK_IN), out over KICK_OUT.
const KICK_IN := 0.025
const KICK_OUT := 0.09
static func kick_curve(t: float) -> float:
	if t < 0.0:
		return 0.0
	if t < KICK_IN:
		return t / KICK_IN
	return exp(-(t - KICK_IN) / KICK_OUT)


## The shotgun's pump worked after each shot (0 forward .. 1 back), set by the body: it stayed still,
## the left hand on it, as the gun fired again.
var pump := 0.0
var _shotgun_pump: Node3D
var _shotgun_pump_rest := Vector3.ZERO


## The pump stroke `t` 0..1 through the time between shots: back, then forward (as the first-person
## view's, Viewmodel.update_pose).
static func pump_stroke(t: float) -> float:
	return smoothstep(0.15, 0.45, t) - smoothstep(0.5, 0.8, t)
func _shell_hands(progress: float, weight: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var drop := Vector3(0.0, ARMS_CROUCH_DROP * clampf(_crouch_seen, 0.0, 1.0), 0.0)
	var port := _aim_pivot.transform * (_shotgun.position + SHOTGUN_PORT)
	var belt := SHELL_BELT - drop
	var at: Vector3
	if p < 0.45:
		at = port.lerp(belt, smoothstep(0.0, 0.45, p))
	elif p < 0.85:
		at = belt.lerp(port, smoothstep(0.45, 0.85, p))
	else:
		at = port
	var rest := _aim_pivot.transform * _left_rest
	_aim_pivot.rotation.z = RELOAD_TIP * weight
	_left_target.position = _aim_pivot.transform.affine_inverse() * rest.lerp(at, weight)


## A pistol's magazine well from the right hand on its grip (pivot space): just under the hand.
const PISTOL_WELL := Vector3(-0.01, -0.1, 0.0)
## Reloading, the rifle tipped this much further muzzle-down (radians) at the chest.
const RELOAD_DIP := 0.05
## How much of the way down to the low ready the rifle comes for a reload (all the way, it pointed at
## the feet): off the shoulder, in front of the chest, about level.
const RELOAD_LOWER := 0.5
## The magazine through a reload (progress 0..1): out in the left hand until MAG_STOWED, gone (in
## the pouch, the new one taken) until MAG_NEW, the new one in the hand until MAG_SEATED, then in.
const MAG_OUT := 0.12
const MAG_STOWED := 0.3
const MAG_NEW := 0.42
const MAG_SEATED := 0.62
var _rifle_mag: Node3D
var _rifle_mag_rest := Transform3D.IDENTITY


## How far down off the shoulder the rifle is, `progress` 0..1 into a reload: down quickly at the
## start, up again at the end.
static func reload_down(progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	return smoothstep(0.0, 0.12, p) * (1.0 - smoothstep(0.88, 1.0, p))


## Where the magazine is, `progress` 0..1 into a reload: "in", "hand" or "gone".
static func reload_mag(progress: float) -> String:
	var p := clampf(progress, 0.0, 1.0)
	if p < MAG_OUT or p >= MAG_SEATED:
		return "in"
	if p < MAG_STOWED or p >= MAG_NEW:
		return "hand"
	return "gone"


func _reload_hands(progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var drop := Vector3(0.0, ARMS_CROUCH_DROP * clampf(_crouch_seen, 0.0, 1.0), 0.0)
	var rest := _aim_pivot.transform * _left_rest
	# The magazine well: under the rifle's receiver; a pistol's is the foot of its grip, under the
	# right hand (it was the rifle's, out in the air ahead of the pistol).
	var well := RELOAD_WELL - drop
	if _slot == 1:
		well = _aim_pivot.transform * (_right_rest + PISTOL_WELL)
	var at: Vector3
	if p < 0.35:
		at = rest.lerp(RELOAD_POUCH - drop, smoothstep(0.0, 0.35, p))
	elif p < 0.65:
		at = (RELOAD_POUCH - drop).lerp(well, smoothstep(0.35, 0.65, p))
	else:
		at = well.lerp(rest, smoothstep(0.65, 1.0, p))
	_aim_pivot.rotation.z = sin(p * PI) * RELOAD_TIP
	_aim_pivot.rotation.x -= RELOAD_DIP * reload_down(p)
	_left_target.position = _aim_pivot.transform.affine_inverse() * at
	# The magazine: out in the hand, stowed, a new one brought up and pushed in.
	if _rifle_mag:
		var where := reload_mag(p)
		_rifle_mag.transform = _rifle_mag_rest
		_rifle_mag.visible = where != "gone"
		if where == "hand" and _left_target.is_inside_tree():
			var seated := _rifle_mag.global_transform
			_rifle_mag.global_transform = Transform3D(seated.basis, _left_target.global_position + Vector3(0.0, 0.06, 0.0))


## Townsperson: ground speed in m/s and what they are doing (one of ACTIONS).
func act(speed: float, action: String) -> void:
	var g := gait(speed, [_walk_speed, _run_speed])
	_tree.set(&"parameters/move/blend_position", g.x)
	_tree.set(&"parameters/rate/scale", g.y)
	if action != _action:
		_action = action
		_tree.set(&"parameters/act/transition_request", action)


## Unarmed and crouchable: how far crouched (0..1).
func crouch_amount(amount: float) -> void:
	if crouchable and _tree:
		_tree.set(&"parameters/crouch/blend_amount", clampf(amount, 0.0, 1.0))


## Unarmed: a right-hand punch `progress` (0..1) of the way through: the fist driven straight
## ahead at shoulder height and back, by an arm IK whose influence follows the strike (there is no
## punch clip: the walk or idle under it shows at both ends).
func punch(progress: float) -> void:
	if skeleton == null:
		return
	var amount := smoothstep(0.0, 0.3, progress) * (1.0 - smoothstep(0.55, 1.0, progress))
	if _punch_ik == null:
		if amount <= 0.0:
			return
		var target := Marker3D.new()
		target.position = Vector3(0.14, 1.42, -0.62)
		add_child(target)
		var pole := Marker3D.new()
		pole.position = Vector3(0.55, 1.1, 0.2)
		add_child(pole)
		_punch_ik = TwoBoneIK3D.new()
		_punch_ik.setting_count = 1
		_punch_ik.set_root_bone_name(0, "Bip01 R UpperArm")
		_punch_ik.set_middle_bone_name(0, "Bip01 R Forearm")
		_punch_ik.set_end_bone_name(0, "Bip01 R Hand")
		skeleton.add_child(_punch_ik)
		_punch_ik.set_target_node(0, _punch_ik.get_path_to(target))
		_punch_ik.set_pole_node(0, _punch_ik.get_path_to(pole))
	_punch_ik.influence = amount
	_punch_ik.active = amount > 0.0


## Crawling: ProneCrawl's knees in turn while lying and moving, at a pace with the speed.
const CRAWL_STROKES := 6.0
var _prone_crawl_mod: ProneCrawl
var _crawl_at := 0
func _prone_crawl(lying: bool, speed: float) -> void:
	if skeleton == null:
		return
	var now := Time.get_ticks_msec()
	var dt := clampf(float(now - _crawl_at) / 1000.0, 0.0, 0.1)
	_crawl_at = now
	var want := smoothstep(0.08, 0.35, speed) if lying else 0.0
	if _prone_crawl_mod == null:
		if want <= 0.0 and not lying:
			return
		_prone_crawl_mod = ProneCrawl.new()
		skeleton.add_child(_prone_crawl_mod)
		skeleton.move_child(_prone_crawl_mod, 0)
	_prone_crawl_mod.amount = move_toward(_prone_crawl_mod.amount, want, dt * 4.0)
	_prone_crawl_mod.phase = wrapf(_prone_crawl_mod.phase + dt * speed * CRAWL_STROKES, 0.0, TAU)
	_prone_crawl_mod.rest = move_toward(_prone_crawl_mod.rest, 1.0 if lying else 0.0, dt * 3.0)
	_prone_crawl_mod.active = _prone_crawl_mod.amount > 0.0 or _prone_crawl_mod.rest > 0.0


## Crouched and still, on one knee as PUBG's and CoD's soldiers are: the back leg's knee (the
## right: the crouch clip has it behind) set down on the ground under the hip, the shin along the
## ground behind it and the toes tucked under. The crouch clip is a squat that held that knee 0.38 m
## up (tools/_feet_probe, Dec 14); the hips, back and head stay where they were (so the crouched
## hitbox, Hitscan.HEAD_CROUCH, still fits). `amount` 0..1 (0: off).
const KNEEL_KNEE_Y := 0.09
const KNEEL_ANKLE_Y := 0.15
## The knee this far ahead of the hip at most (metres; a thigh about upright, leaning forward).
const KNEEL_KNEE_AHEAD := 0.12
var _kneel_ik: TwoBoneIK3D
var _kneel_foot: Marker3D
var _kneel_pole: Marker3D
var _kneel_seen := 0.0
var _kneel_legs := Vector2.ZERO


## Where the back knee and foot go (the model's space: feet at the origin, facing -Z) for a hip at
## `hip`, with a thigh `thigh` long and a shin `shin` long: [knee, ankle].
static func kneel_targets(hip: Vector3, thigh: float, shin: float) -> Array:
	var v := hip.y - KNEEL_KNEE_Y
	var ahead := sqrt(maxf(thigh * thigh - v * v, 0.0))
	var knee := Vector3(hip.x, maxf(KNEEL_KNEE_Y, hip.y - thigh), hip.z - minf(ahead, KNEEL_KNEE_AHEAD))
	var dy := KNEEL_ANKLE_Y - knee.y
	var back := sqrt(maxf(shin * shin - dy * dy, 0.0)) * 0.98
	return [knee, Vector3(knee.x, KNEEL_ANKLE_Y, knee.z + back)]


func _crouch_kneel(amount: float) -> void:
	if skeleton == null:
		return
	_kneel_seen = move_toward(_kneel_seen, amount, get_process_delta_time() * 4.0)
	var thigh := skeleton.find_bone("Bip01 R Thigh")
	var calf := skeleton.find_bone("Bip01 R Calf")
	var foot := skeleton.find_bone("Bip01 R Foot")
	if thigh < 0 or calf < 0 or foot < 0:
		return
	if _kneel_ik == null:
		if _kneel_seen <= 0.0:
			return
		_kneel_ik = TwoBoneIK3D.new()
		_kneel_ik.setting_count = 1
		_kneel_ik.set_root_bone_name(0, "Bip01 R Thigh")
		_kneel_ik.set_middle_bone_name(0, "Bip01 R Calf")
		_kneel_ik.set_end_bone_name(0, "Bip01 R Foot")
		skeleton.add_child(_kneel_ik)
		skeleton.move_child(_kneel_ik, 0)
		_kneel_foot = Marker3D.new()
		add_child(_kneel_foot)
		_kneel_pole = Marker3D.new()
		add_child(_kneel_pole)
		_kneel_ik.set_target_node(0, _kneel_ik.get_path_to(_kneel_foot))
		_kneel_ik.set_pole_node(0, _kneel_ik.get_path_to(_kneel_pole))
		var rest_t := skeleton.get_bone_global_rest(thigh).origin
		var rest_c := skeleton.get_bone_global_rest(calf).origin
		var rest_f := skeleton.get_bone_global_rest(foot).origin
		var sc := skeleton.global_basis.get_scale().x / maxf(global_basis.get_scale().x, 0.0001)
		_kneel_legs = Vector2(rest_t.distance_to(rest_c), rest_c.distance_to(rest_f)) * sc
	_kneel_ik.active = _kneel_seen > 0.0
	_kneel_ik.influence = ease(_kneel_seen, -1.6)
	if _kneel_seen <= 0.0:
		return
	var hip := to_local(skeleton.global_transform * skeleton.get_bone_global_pose(thigh).origin)
	var t := kneel_targets(hip, _kneel_legs.x, _kneel_legs.y)
	_kneel_foot.position = t[1]
	_kneel_pole.position = t[0] + Vector3(0.0, -0.05, -0.4)


## Lowers the body by `drop` metres over the walk with the legs' IK keeping the feet (0: off).
## The box position's elbows and legs (`fall`): the arms' poles drawn out to the sides, and the
## legs' own reach (built the first time) taking the feet up behind, the knees towards the front.
func _fall_pose() -> void:
	if skeleton == null:
		return
	if _right_pole:
		_right_pole.position = _right_pole_rest.lerp(FALL_RIGHT_ELBOW_POLE, fall)
		_left_pole.position = _left_pole_rest.lerp(mirrored(FALL_RIGHT_ELBOW_POLE), fall)
	# Hanging in the harness while on the canopy's lines (eased in as it opens, out on the ground).
	_hang_seen = move_toward(_hang_seen, 1.0 if _on_lines and _empty_handed else 0.0, get_process_delta_time() * 2.5)
	var legs := legs_pose(fall, flare, ease(_hang_seen, -1.6))
	if _fall_ik == null:
		if float(legs[0]) <= 0.0:
			return
		_fall_ik = TwoBoneIK3D.new()
		_fall_ik.setting_count = 2
		for k in 2:
			var side := "L" if k == 0 else "R"
			_fall_ik.set_root_bone_name(k, "Bip01 %s Thigh" % side)
			_fall_ik.set_middle_bone_name(k, "Bip01 %s Calf" % side)
			_fall_ik.set_end_bone_name(k, "Bip01 %s Foot" % side)
		skeleton.add_child(_fall_ik)
		for k in 2:
			var foot := Marker3D.new()
			foot.position = mirrored(FALL_RIGHT_FOOT) if k == 0 else FALL_RIGHT_FOOT
			add_child(foot)
			_fall_feet.append(foot)
			var knee := Marker3D.new()
			knee.position = mirrored(FALL_RIGHT_KNEE_POLE) if k == 0 else FALL_RIGHT_KNEE_POLE
			add_child(knee)
			_fall_knees.append(knee)
			_fall_ik.set_target_node(k, _fall_ik.get_path_to(foot))
			_fall_ik.set_pole_node(k, _fall_ik.get_path_to(knee))
	for k in 2:
		_fall_feet[k].position = mirrored(legs[1]) if k == 0 else legs[1]
		_fall_knees[k].position = mirrored(legs[2]) if k == 0 else legs[2]
	_fall_ik.influence = float(legs[0])
	_fall_ik.active = float(legs[0]) > 0.0


func _crouch_walk(drop: float) -> void:
	if skeleton == null:
		return
	if _crouch_step == null:
		if drop <= 0.0:
			return
		_crouch_step = CrouchStep.new()
		_crouch_step.full_drop = CROUCH_DROP
		skeleton.add_child(_crouch_step)
		# First of the modifiers: the hands' IK on the weapon then works on the lowered body.
		skeleton.move_child(_crouch_step, 0)
		_leg_ik = TwoBoneIK3D.new()
		_leg_ik.setting_count = 2
		for k in 2:
			var side := "L" if k == 0 else "R"
			_leg_ik.set_root_bone_name(k, "Bip01 %s Thigh" % side)
			_leg_ik.set_middle_bone_name(k, "Bip01 %s Calf" % side)
			_leg_ik.set_end_bone_name(k, "Bip01 %s Foot" % side)
		skeleton.add_child(_leg_ik)
		skeleton.move_child(_leg_ik, 1)
		for k in 2:
			var target := Marker3D.new()
			add_child(target)
			_crouch_step.targets.append(target)
			# The knees bend forward (the model faces -Z).
			var pole := Marker3D.new()
			pole.position = Vector3(0.12 if k == 1 else -0.12, 0.5, -1.2)
			add_child(pole)
			_leg_ik.set_target_node(k, _leg_ik.get_path_to(target))
			_leg_ik.set_pole_node(k, _leg_ik.get_path_to(pole))
	_crouch_step.drop = drop
	_crouch_step.active = drop > 0.0
	_leg_ik.active = drop > 0.0


## Manual mode: advance by the time since the last step.
func step_animation(elapsed: float) -> void:
	_tree.advance(elapsed)


func _apply_materials(mi: MeshInstance3D) -> void:
	var parts := ["body", "head", "helmet", "equipment", "opacity"]
	var tex := DIR % avatar_name
	for s in mi.mesh.get_surface_count():
		if mi.get_surface_override_material(s):
			# Already dressed (Garment).
			continue
		var m := mi.mesh.surface_get_material(s)
		var surface_name: String = m.resource_name if m else ""
		var part := ""
		for p in parts:
			if surface_name.ends_with(p):
				part = p
		if part == "":
			# The combat knife has no textures in this pack; hide it.
			mi.set_surface_override_material(s, _invisible())
			continue
		var mat := StandardMaterial3D.new()
		if part == "opacity":
			# Hair, eyebrows and lashes: cut out by the texture's alpha.
			mat.albedo_texture = load(tex + "opacity.png")
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.4
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.8
			mi.set_surface_override_material(s, mat)
			continue
		mat.albedo_texture = _albedo(part)
		if part != "head":
			if not _uniform.has(part):
				_uniform[part] = []
			_uniform[part].append(mat)
		mat.normal_enabled = true
		mat.normal_texture = load(tex + "%s_normal.png" % part)
		mat.roughness_texture = load(tex + "%s_rough.jpg" % part)
		mat.roughness = 1.0
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mi.set_surface_override_material(s, mat)
		if part == "body" or part == "helmet":
			_dressable.append([mi, s, part, mat, null])
	_dress_outfit()


func _invisible() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0)
	return m


## Loads the clips once, loops them and removes the forward root motion: the server moves the
## body, the clip only animates it in place.
static func _load_library(for_female: bool) -> AnimationLibrary:
	if _libraries.has(for_female):
		return _libraries[for_female]
	var lib := AnimationLibrary.new()
	_libraries[for_female] = lib
	var paths := {}
	for clip in ANIMS:
		paths[clip] = FEMALE_ANIMS.get(clip, ANIMS[clip]) if for_female else ANIMS[clip]
	for role in CIVILIAN[for_female]:
		for clip: String in CIVILIAN[for_female][role]:
			paths[clip] = CLIPS % clip
	for clip: String in TACTICAL:
		var file := TACTICAL_DIR % TACTICAL[clip]
		if ResourceLoader.exists(file):
			var baked: Animation = load(file)
			lib.add_animation(clip, phase_turned(baked, TACTICAL_PHASE[clip]) if phase_fix and TACTICAL_PHASE.has(clip) else baked.duplicate(true))
	for clip: String in UAL:
		if ResourceLoader.exists(UAL[clip]):
			var baked: Animation = (load(UAL[clip]) as Animation).duplicate(true)
			baked.loop_mode = Animation.LOOP_NONE if clip in UAL_ONCE else Animation.LOOP_LINEAR
			lib.add_animation(clip, baked)
	# The jump's held poses, cut from its clips.
	if lib.has_animation("jump_start") and lib.has_animation("jump_land"):
		lib.add_animation("jump_push", pose_at(lib.get_animation("jump_start"), JUMP_PUSH_AT))
		lib.add_animation("jump_tuck", pose_at(lib.get_animation("jump_start"), JUMP_TUCK_AT))
		lib.add_animation("jump_down", pose_at(lib.get_animation("jump_land"), 0.0))
	for clip in paths:
		var scene: Node = (load(paths[clip]) as PackedScene).instantiate()
		var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var anim: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate(true)
		anim.loop_mode = Animation.LOOP_LINEAR
		_strip_root_motion(anim)
		lib.add_animation(clip, anim)
		scene.free()
	if lib.has_animation("jump_push") and lib.has_animation("sprint"):
		lib.add_animation("jump_stride", pose_at(lib.get_animation("sprint"), JUMP_STRIDE_AT))
		# (Their hips turned only JUMP_HIPS_KEEP of the way from the ready stance's: the jumps'
		# own pitched the whole upper body over, the head looking down at the chest in the air.)
		var stance := lib.get_animation("tac_idle") if lib.has_animation("tac_idle") else lib.get_animation("idle")
		var ti := stance.find_track(NodePath("Skeleton3D:Bip01 Pelvis"), Animation.TYPE_ROTATION_3D)
		if ti >= 0:
			var rest := stance.rotation_track_interpolate(ti, 0.0)
			for pose: String in ["jump_push", "jump_tuck", "jump_down", "jump_stride"]:
				hips_toward(lib.get_animation(pose), rest, JUMP_HIPS_KEEP)
	return lib


## A held pose's hips turned back toward `rest` (keeping `keep` of their own turn).
static func hips_toward(pose: Animation, rest: Quaternion, keep: float) -> void:
	var t := pose.find_track(NodePath("Skeleton3D:Bip01 Pelvis"), Animation.TYPE_ROTATION_3D)
	if t < 0:
		return
	for k in pose.track_get_key_count(t):
		var q: Quaternion = pose.track_get_key_value(t, k)
		pose.track_set_key_value(t, k, rest.slerp(q, keep))


## A looping clip turned `turn` of its cycle later (what it did at 0 it does at turn * length), its
## position and rotation tracks resampled at its own step; its meta kept.
static func phase_turned(anim: Animation, turn: float) -> Animation:
	var out := anim.duplicate(true) as Animation
	var length := anim.length
	var step := anim.step if anim.step > 0.0 else 1.0 / 30.0
	var n := maxi(roundi(length / step), 1)
	var shift := wrapf(turn, 0.0, 1.0) * length
	for t in out.get_track_count():
		var kind := out.track_get_type(t)
		if kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_ROTATION_3D:
			continue
		while out.track_get_key_count(t) > 0:
			out.track_remove_key(t, 0)
		for i in n + 1:
			var at := length * i / n
			var from := fposmod(at - shift, length)
			if kind == Animation.TYPE_POSITION_3D:
				out.position_track_insert_key(t, at, anim.position_track_interpolate(t, from))
			else:
				out.rotation_track_insert_key(t, at, anim.rotation_track_interpolate(t, from))
	return out


## One moment of `anim` (at `at` s) as a clip of its own that holds it (a looping pose).
static func pose_at(anim: Animation, at: float) -> Animation:
	var out := Animation.new()
	out.length = 0.5
	out.loop_mode = Animation.LOOP_LINEAR
	for t in anim.get_track_count():
		var kind := anim.track_get_type(t)
		if kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_ROTATION_3D:
			continue
		var o := out.add_track(kind)
		out.track_set_path(o, anim.track_get_path(t))
		for k in [0.0, out.length]:
			if kind == Animation.TYPE_POSITION_3D:
				out.position_track_insert_key(o, k, anim.position_track_interpolate(t, at))
			else:
				out.rotation_track_insert_key(o, k, anim.rotation_track_interpolate(t, at))
	return out


## The walk, run and sprint speeds of a library's clips, as measured when loaded (each clip's meta
## "speed"), so the feet keep to the ground; CLIP_SPEED's where one is missing or out of order.
static func gait_speeds(lib: AnimationLibrary) -> Array:
	var out := []
	for clip: String in ["walk", "run", "sprint"]:
		var anim := lib.get_animation(clip) if lib.has_animation(clip) else null
		var v := float(anim.get_meta("speed", 0.0)) if anim else 0.0
		out.append(v if v > 0.3 else float(CLIP_SPEED[clip]))
	if not (out[0] < out[1] and out[1] < out[2]):
		return [CLIP_SPEED["walk"], CLIP_SPEED["run"], CLIP_SPEED["sprint"]]
	return out


static func _strip_root_motion(anim: Animation) -> void:
	# 3ds Max export helper bone that our skeleton does not have.
	for t in range(anim.get_track_count() - 1, -1, -1):
		if String(anim.track_get_path(t)).contains("MotionExtractionHelper"):
			anim.remove_track(t)
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D or not String(anim.track_get_path(t)).ends_with(":Bip01"):
			continue
		var n := anim.track_get_key_count(t)
		if n < 2:
			return
		var first: Vector3 = anim.track_get_key_value(t, 0)
		var last: Vector3 = anim.track_get_key_value(t, n - 1)
		var drift := (last - first).abs()
		# The distance the clip travels per second: matching it to the real speed stops foot slide.
		var travel := 0.0
		for axis in 3:
			if drift[axis] > 0.15:
				travel += drift[axis] * drift[axis]
		anim.set_meta("speed", sqrt(travel) / maxf(anim.length, 0.01))
		for k in n:
			var v: Vector3 = anim.track_get_key_value(t, k)
			# Pin every axis that travels over the clip; keep the bob on the vertical one.
			for axis in 3:
				if drift[axis] > 0.15:
					v[axis] = first[axis]
			anim.track_set_key_value(t, k, v)


## Townsperson tree: idle/walk by speed (walk rate matched to ground speed), then a cross-fade
## between that and the standing actions.
func _build_civilian_tree() -> void:
	var roles: Dictionary = CIVILIAN[female]
	var pick := func(role: String) -> String:
		var list: Array = roles[role]
		return "soldier/" + list[variant % list.size()]
	var walk_clip: String = pick.call("walk")
	var walk_anim := _player.get_animation(walk_clip)
	if walk_anim and walk_anim.get_meta("speed", 0.0) > 0.3:
		_walk_speed = walk_anim.get_meta("speed")
	var move := AnimationNodeBlendSpace1D.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = pick.call("idle")
	var walk := AnimationNodeAnimation.new()
	walk.animation = walk_clip
	# Running away from gunfire.
	var run := AnimationNodeAnimation.new()
	run.animation = "soldier/run"
	var run_anim := _player.get_animation(run.animation)
	if run_anim and run_anim.get_meta("speed", 0.0) > 1.0:
		_run_speed = run_anim.get_meta("speed")
	move.add_blend_point(idle, 0.0, -1, &"idle")
	move.add_blend_point(walk, 1.0, -1, &"walk")
	move.add_blend_point(run, 2.0, -1, &"run")
	move.min_space = 0.0
	move.max_space = 2.0
	var rate := AnimationNodeTimeScale.new()
	var switch := AnimationNodeTransition.new()
	switch.input_count = ACTIONS.size()
	switch.xfade_time = 0.45
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("move", move, Vector2(0, 0))
	bt.add_node("rate", rate, Vector2(200, 0))
	bt.add_node("act", switch, Vector2(450, 0))
	bt.connect_node("rate", 0, "move")
	bt.connect_node("act", 0, "rate")
	for i in ACTIONS.size():
		switch.set_input_name(i, ACTIONS[i])
		if i == 0:
			continue
		var clip := AnimationNodeAnimation.new()
		clip.animation = pick.call(ACTIONS[i])
		bt.add_node(ACTIONS[i], clip, Vector2(200, 120 * i))
		bt.connect_node("act", i, ACTIONS[i])
	if crouchable:
		# A crouch blended over whatever the body is doing (the shared crouch clip).
		var crouch_clip := AnimationNodeAnimation.new()
		crouch_clip.animation = "soldier/crouch"
		bt.add_node("crouch_clip", crouch_clip, Vector2(450, 300))
		bt.add_node("crouch", AnimationNodeBlend2.new(), Vector2(650, 0))
		bt.connect_node("crouch", 0, "act")
		bt.connect_node("crouch", 1, "crouch_clip")
		bt.connect_node("output", 0, "crouch")
	else:
		bt.connect_node("output", 0, "act")
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_player.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	if manual_animation:
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


## The tactical gait levels with a clip each way (TACTICAL), and the ways, in the 2D blends' order.
const TACTICAL_LEVELS := ["tac_walk", "tac_jog"]
## The bones the ready stance keeps through the tactical gaits (see _build_tree: "shoulders").
const SHOULDER_BONES := ["Bip01 R Clavicle", "Bip01 L Clavicle"]
var _has_shoulders := false
## Their blend positions in the tree (set every frame: the path made once, not formatted each time).
const TACTICAL_BLEND_PARAMS: Array[StringName] = [&"parameters/move/tac_walk/blend_position", &"parameters/move/tac_jog/blend_position"]
const DIRECTIONS := ["", "_back", "_left", "_right"]
## Where each way sits in a level's 2D blend (x to the body's right, y ahead).
const DIRECTION_AT := [Vector2(0.0, 1.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.0), Vector2(1.0, 0.0)]
## A directional clip played faster than this, the legs turn towards the way instead (a sidestep
## at a jog's pace is a shuffle no one moves in): legs_for.
const RATE_CAP := 1.6
## The tactical clips are in use (an armed man, the clips there); their ground speeds per level
## and way ([ahead, back, left, right] m/s, their "feet" meta) for the walk and the jog.
var _tactical := false
var _dir_speeds: Array = []
## Off: the old walks, for a before/after (set before the model enters the tree); tactical_default
## for every soldier made after it is set (tools/move_showcase.gd's ",old").
var tactical_on := true
static var tactical_default := true
## Which way the body is going off the way its legs face (radians, + to its left), set by the body
## each frame (NetPlayer: from its own motion).
var move_off := 0.0
## Lying, the old idle (ProneCrawl's knees are laid over it; the gait's point -1): the ready stance
## is for standing.
var _lying_stance := 0.0
## Standing easy (0..1; the lobby's, LobbyStage): the ready stance's bent knees and turned chest
## eased into the plain upright idle under the rifle at the low ready.
var relaxed := 0.0
## The tactical clips carry the upper body their own way (each clip's "chest_yaw", "head_yaw" and
## "neck_y" meta, measured at the bake): the ready stance's chest is turned 38 degrees right of the
## aim, the backpedal's 31, the walk's head 13 left. The chest is squared back by CHEST_SQUARE of its
## turn (the rest stays: a rifleman's chest bladed over hips turned further), the head all the way
## to the aim; and the rifle comes down with the shoulders, from NECK_STANDING (the neck's height in
## the old idle, walk and run the hold was set at: 1.52, 1.48, 1.50 m) to the clip's.
const CHEST_SQUARE := 0.65
const NECK_STANDING := 1.5
## Per clip [chest yaw, head yaw, neck height]: the ready stance, then per level its four ways.
var _upper_idle := Vector3(0.0, 0.0, NECK_STANDING)
var _upper_ways: Array = []
## This frame's: the clips' chest and head turns (blended as the clips are) and the rifle's drop (m).
var _clip_chest := 0.0
var _clip_head := 0.0
var _clip_drop := 0.0


## The armed man's gait (move): -1 the old idle (lying: ProneCrawl's knees are laid over it), 0 the
## ready stance, 1 the tactical walk, 2 the tactical jog (each a 2D blend of its ways, all advancing
## together so they stay in step), 3 the run, 4 the sprint. (The lying idle was a blend under the
## stance at first: both clips played every frame, standing or not.)
func _build_tactical_move(move: AnimationNodeBlendSpace1D) -> void:
	var old := AnimationNodeAnimation.new()
	old.animation = "soldier/idle"
	move.add_blend_point(old, -1.0, -1, &"lying")
	var ready := AnimationNodeAnimation.new()
	ready.animation = "soldier/tac_idle"
	move.add_blend_point(ready, 0.0, -1, &"idle")
	_upper_idle = _upper_of("soldier/tac_idle")
	_upper_ways.clear()
	_dir_speeds = tactical_speeds(_player.get_animation_library("soldier"))
	for li in TACTICAL_LEVELS.size():
		var level: String = TACTICAL_LEVELS[li]
		var d2 := AnimationNodeBlendSpace2D.new()
		d2.sync = true
		d2.min_space = Vector2(-1.0, -1.0)
		d2.max_space = Vector2(1.0, 1.0)
		var uppers := []
		for k in DIRECTIONS.size():
			var a := AnimationNodeAnimation.new()
			a.animation = "soldier/" + level + DIRECTIONS[k]
			d2.add_blend_point(a, DIRECTION_AT[k], -1, StringName(["ahead", "back", "left", "right"][k]))
			uppers.append(_upper_of(a.animation))
		_upper_ways.append(uppers)
		move.add_blend_point(d2, float(li + 1), -1, StringName(level))
	for i in 2:
		var a := AnimationNodeAnimation.new()
		a.animation = "soldier/" + ["run", "sprint"][i]
		move.add_blend_point(a, 3.0 + i, -1, StringName(["run", "sprint"][i]))
	move.min_space = -1.0
	move.max_space = 4.0


## The tactical walk's and jog's ground speeds (m/s) each way [ahead, back, left, right], from
## their clips' "feet" meta in `lib`.
static func tactical_speeds(lib: AnimationLibrary) -> Array:
	var out := []
	for level: String in TACTICAL_LEVELS:
		var speeds := []
		for d: String in DIRECTIONS:
			var feet: Vector2 = lib.get_animation(level + d).get_meta("feet", Vector2.ZERO) if lib.has_animation(level + d) else Vector2.ZERO
			speeds.append(maxf(feet.length(), 0.2))
		out.append(speeds)
	return out


func _upper_of(clip: String) -> Vector3:
	var a := _player.get_animation(clip)
	return Vector3(float(a.get_meta("chest_yaw", 0.0)), float(a.get_meta("head_yaw", 0.0)), float(a.get_meta("neck_y", NECK_STANDING)))


## The tactical clips' upper body this frame (see CHEST_SQUARE), blended as the tree blends them: by
## the gait level (`_gait_x`), the way (`move_off`), lying (the old idle) and out of a crouch or a slide.
## (Kept and refilled each frame, as the four ways below are plain locals: two to four new arrays
## a soldier a frame before, the same sums in the same order.)
var _level_w := [0.0, 0.0, 0.0, 0.0, 0.0]
func _tactical_upper(crouch: float) -> void:
	var w := _level_w
	w.fill(0.0)
	var x := clampf(_gait_x, 0.0, 4.0)
	var i := mini(floori(x), 3)
	w[i] += 1.0 - (x - i)
	w[i + 1] += x - i
	var idle_k: float = w[0] * (1.0 - _lying_stance)
	var sum := _upper_idle * idle_k
	var weight := idle_k
	for li in _upper_ways.size():
		var p := direction_blend(move_off, _dir_speeds[li])
		var level: float = w[li + 1]
		var clips: Array = _upper_ways[li]
		# Ahead, back, left, right.
		var wk: float = level * maxf(p.y, 0.0)
		sum += (clips[0] as Vector3) * wk
		weight += wk
		wk = level * maxf(-p.y, 0.0)
		sum += (clips[1] as Vector3) * wk
		weight += wk
		wk = level * maxf(-p.x, 0.0)
		sum += (clips[2] as Vector3) * wk
		weight += wk
		wk = level * maxf(p.x, 0.0)
		sum += (clips[3] as Vector3) * wk
		weight += wk
	var keep := (1.0 - clampf(crouch, 0.0, 1.0)) * (1.0 - clampf(slide, 0.0, 1.0))
	_clip_chest = sum.x * keep
	_clip_head = sum.y * keep
	# The neck's height: the clips' where they play, the old clips' (NECK_STANDING) elsewhere.
	var neck := sum.z + NECK_STANDING * (1.0 - weight)
	_clip_drop = (NECK_STANDING - neck) * keep


## Where a way `off` (radians off the legs' facing, + left) falls in a level's 2D blend, for its
## clips going `speeds` m/s [ahead, back, left, right]: on the diamond's edge between the two ways
## either side of it, each way's share over its own pace, so the blended feet go that way. (By the
## angle alone, half each at 45 degrees, the faster clip ahead pulled the steps round: at 45 degrees
## they went 21 degrees off the way, the feet slipping sideways 0.4 m/s.)
static func direction_blend(off: float, speeds: Array) -> Vector2:
	var s := sin(off)
	var c := cos(off)
	var along: float = speeds[0] if c >= 0.0 else speeds[1]
	var side: float = speeds[2] if s >= 0.0 else speeds[3]
	var d := Vector2(-s / maxf(side, 0.05), c / maxf(along, 0.05))
	return d / maxf(absf(d.x) + absf(d.y), 0.000001)


## The ground speed (m/s) of a level's clips blended for the way `off` (direction_blend): `speeds`
## [ahead, back, left, right].
static func direction_speed(speeds: Array, off: float) -> float:
	var s := sin(off)
	var c := cos(off)
	var along: float = speeds[0] if c >= 0.0 else speeds[1]
	var side: float = speeds[2] if s >= 0.0 else speeds[3]
	return 1.0 / maxf(absf(s) / maxf(side, 0.05) + absf(c) / maxf(along, 0.05), 0.000001)


## Which gait level (x) and at what rate (y) at `speed` for levels at `speeds` (gait): with the
## tactical clips, a soldier aiming (or firing) keeps to the tactical jog as long as it can go that
## fast (GAIT_FASTEST of its pace), as soldiers move under fire, rather than breaking into a run.
func _gait_level(speed: float, speeds: Array) -> Vector2:
	var g := gait(speed, speeds)
	if _tactical and _raised_seen > 0.5 and g.x > 2.5 and g.x < 3.5 and speed <= float(speeds[1]) * GAIT_FASTEST:
		return Vector2(2.0, clampf(speed / float(speeds[1]), 0.5, GAIT_FASTEST))
	return g


## The gait levels' speeds for the way `off`: [walk, jog, run, sprint] (tactical) or as _gait.
func _gait_for(off: float) -> Array:
	if not _tactical:
		return _gait
	return [direction_speed(_dir_speeds[0], off), direction_speed(_dir_speeds[1], off), _gait[2], _gait[3]]


## How the legs go for a body moving `off` radians off its facing (+ left) at `speed` m/s: their
## turn off the facing (radians, + left) and whether the clip plays backwards. Without the tactical
## clips, as StrafeLegs. With them, the walk or the jog of the way is played, the legs turned only as
## far as keeps it within RATE_CAP of its pace (stepping slowly to the side: a sidestep, the legs
## ahead; faster: the legs turned part of the way); past that, the run with the legs as StrafeLegs.
func legs_for(off: float, speed: float) -> Dictionary:
	var full := StrafeLegs.legs(off)
	# (Crouched, the crouch walk goes ahead only: the legs turned as before.)
	if not _tactical or _crouch_seen > 0.5:
		return full
	var whole := float(full["turn"])
	for k in 9:
		var turn := whole * k / 8.0
		var g := _gait_level(speed, _gait_for(off - turn))
		if g.x < 2.5 and g.y <= RATE_CAP:
			return {"turn": turn, "backward": false}
	return full


## Rocketbox walk clips travel this fast at their natural rate (metres per second).
func walk_speed() -> float:
	return _walk_speed


func _build_tree() -> void:
	var move := AnimationNodeBlendSpace1D.new()
	_tactical = tactical_on and tactical_default and armed and not female and TACTICAL_LEVELS.all(func(level: String) -> bool:
		return DIRECTIONS.all(func(d: String) -> bool: return _player.has_animation("soldier/" + level + d))) \
		and _player.has_animation("soldier/tac_idle")
	if _tactical:
		_build_tactical_move(move)
	else:
		var clips := ["idle", "walk", "run", "sprint"]
		for i in clips.size():
			var a := AnimationNodeAnimation.new()
			a.animation = "soldier/" + clips[i]
			move.add_blend_point(a, float(i), -1, StringName(clips[i]))
		move.min_space = 0.0
		move.max_space = 3.0
	var rate := AnimationNodeTimeScale.new()
	var crouch_clip := AnimationNodeAnimation.new()
	crouch_clip.animation = "soldier/crouch"
	var crouch := AnimationNodeBlend2.new()
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("move", move, Vector2(0, 0))
	bt.add_node("rate", rate, Vector2(200, 0))
	bt.add_node("crouch_clip", crouch_clip, Vector2(200, 150))
	bt.add_node("crouch", crouch, Vector2(400, 0))
	bt.connect_node("rate", 0, "move")
	# The shoulders held where the ready stance holds them through the tactical walk and jog (the
	# clips' own clavicles shrugged a shoulder up at each step, the arm raised with it: the owner,
	# Dec 17, "بيرفع دراعه لفوق بطريقة غير طبيعية"); the arms themselves are the IK's, on the weapon.
	if _tactical:
		var still := AnimationNodeAnimation.new()
		still.animation = "soldier/tac_idle"
		bt.add_node("shoulders_still", still, Vector2(200, 300))
		var sh := AnimationNodeBlend2.new()
		sh.filter_enabled = true
		for b: String in SHOULDER_BONES:
			sh.set_filter_path(NodePath("Skeleton3D:" + b), true)
		bt.add_node("shoulders", sh, Vector2(300, 0))
		bt.connect_node("shoulders", 0, "rate")
		bt.connect_node("shoulders", 1, "shoulders_still")
		bt.connect_node("crouch", 0, "shoulders")
		_has_shoulders = true
	else:
		bt.connect_node("crouch", 0, "rate")
	# Crouched: still, the crouch clip; moving, the crouch walk (Quaternius's, at the pace of the
	# ground speed), when it is there.
	if _player.has_animation("soldier/crouch_walk"):
		var crouch_walk := AnimationNodeAnimation.new()
		crouch_walk.animation = "soldier/crouch_walk"
		bt.add_node("crouch_walk", crouch_walk, Vector2(0, 300))
		bt.add_node("crouch_rate", AnimationNodeTimeScale.new(), Vector2(200, 300))
		bt.add_node("crouch_move", AnimationNodeBlend2.new(), Vector2(300, 200))
		bt.connect_node("crouch_rate", 0, "crouch_walk")
		bt.connect_node("crouch_move", 0, "crouch_clip")
		bt.connect_node("crouch_move", 1, "crouch_rate")
		bt.connect_node("crouch", 1, "crouch_move")
		_crouch_walk_speed = float(_player.get_animation("soldier/crouch_walk").get_meta("speed", 0.75))
		# (On the soldier's body the crouched walk's planted foot goes a quarter faster than the
		# clip's root travel, as the other clips': measured, tools/foot_slide.gd -- crouch.)
		if armed and not female:
			_crouch_walk_speed *= SOLDIER_CROUCH_FEET
	else:
		bt.connect_node("crouch", 1, "crouch_clip")
	# Sliding (from a sprint): Quaternius's slide, over everything else.
	if _player.has_animation("soldier/slide"):
		var slide_clip := AnimationNodeAnimation.new()
		slide_clip.animation = "soldier/slide"
		bt.add_node("slide_clip", slide_clip, Vector2(400, 300))
		bt.add_node("slide", AnimationNodeBlend2.new(), Vector2(600, 0))
		bt.connect_node("slide", 0, "crouch")
		bt.connect_node("slide", 1, "slide_clip")
		_has_slide = true
	var last := "slide" if _has_slide else "crouch"
	# In the air: the jump's poses on the hips and legs, by the rise (JUMP_RISE_FULL); then the
	# landing clip's knees, seeked to where the touch-down has got to.
	if _player.has_animation("soldier/jump_air") and _player.has_animation("soldier/jump_stride"):
		# (x: the rise, -1 falling fast .. 1 rising fast; y: from a standstill 0 .. a sprint 1.)
		var air_pose := AnimationNodeBlendSpace2D.new()
		for p: Array in [["jump_down", Vector2(-1.0, 0.0)], ["jump_air", Vector2(JUMP_AIR_AT, 0.0)],
				["jump_tuck", Vector2(0.0, 0.0)], ["jump_push", Vector2(1.0, 0.0)],
				["jump_down", Vector2(-1.0, 1.0)], ["jump_stride", Vector2(-0.3, 1.0)], ["jump_stride", Vector2(1.0, 1.0)]]:
			var a := AnimationNodeAnimation.new()
			a.animation = "soldier/" + p[0]
			air_pose.add_blend_point(a, p[1], -1, StringName("%s_%d" % [p[0], air_pose.get_blend_point_count()]))
		air_pose.min_space = Vector2(-1.0, 0.0)
		air_pose.max_space = Vector2(1.0, 1.0)
		bt.add_node("air_pose", air_pose, Vector2(600, 300))
		var air_blend := AnimationNodeBlend2.new()
		_legs_only(air_blend)
		bt.add_node("air", air_blend, Vector2(800, 0))
		bt.connect_node("air", 0, last)
		bt.connect_node("air", 1, "air_pose")
		var land_clip := AnimationNodeAnimation.new()
		land_clip.animation = "soldier/jump_land"
		bt.add_node("land_clip", land_clip, Vector2(800, 300))
		bt.add_node("land_seek", AnimationNodeTimeSeek.new(), Vector2(900, 300))
		bt.connect_node("land_seek", 0, "land_clip")
		var land_blend := AnimationNodeBlend2.new()
		_legs_only(land_blend)
		bt.add_node("land", land_blend, Vector2(1000, 0))
		bt.connect_node("land", 0, "air")
		bt.connect_node("land", 1, "land_seek")
		last = "land"
		_has_jump = true
	# Kneeling to revive: the held kneel on the hips, legs and back.
	if _player.has_animation("soldier/kneel"):
		var kp := AnimationNodeAnimation.new()
		kp.animation = "soldier/kneel"
		bt.add_node("kneel_pose", kp, Vector2(1000, 600))
		var kb := AnimationNodeBlend2.new()
		kb.filter_enabled = true
		for b: String in KNEEL_BONES:
			kb.set_filter_path(NodePath("Skeleton3D:" + b), true)
		bt.add_node("kneel", kb, Vector2(1100, 0))
		bt.connect_node("kneel", 0, last)
		bt.connect_node("kneel", 1, "kneel_pose")
		last = "kneel"
		_has_kneel = true
	# Vaulting: the climb clip's legs and back, seeked along the vault.
	if _player.has_animation("soldier/climb_up"):
		var vc := AnimationNodeAnimation.new()
		vc.animation = "soldier/climb_up"
		bt.add_node("vault_clip", vc, Vector2(1000, 700))
		bt.add_node("vault_seek", AnimationNodeTimeSeek.new(), Vector2(1100, 700))
		bt.connect_node("vault_seek", 0, "vault_clip")
		var vb := AnimationNodeBlend2.new()
		vb.filter_enabled = true
		for b: String in VAULT_BONES:
			vb.set_filter_path(NodePath("Skeleton3D:" + b), true)
		bt.add_node("vault", vb, Vector2(1200, 0))
		bt.connect_node("vault", 0, last)
		bt.connect_node("vault", 1, "vault_seek")
		last = "vault"
		_has_vault = true
	# Swimming: the whole body on the swim clips, treading water still and the stroke moving (the
	# crawl's lying pose was used in deep water, the body flat on the bed).
	if _player.has_animation("soldier/swim") and _player.has_animation("soldier/tread"):
		var sc := AnimationNodeAnimation.new()
		sc.animation = "soldier/swim"
		var tc := AnimationNodeAnimation.new()
		tc.animation = "soldier/tread"
		bt.add_node("swim_stroke", sc, Vector2(1200, 800))
		bt.add_node("swim_tread", tc, Vector2(1200, 900))
		bt.add_node("swim_rate", AnimationNodeTimeScale.new(), Vector2(1300, 800))
		bt.connect_node("swim_rate", 0, "swim_stroke")
		bt.add_node("swim_move", AnimationNodeBlend2.new(), Vector2(1400, 850))
		bt.connect_node("swim_move", 0, "swim_tread")
		bt.connect_node("swim_move", 1, "swim_rate")
		bt.add_node("swim", AnimationNodeBlend2.new(), Vector2(1300, 0))
		bt.connect_node("swim", 0, last)
		bt.connect_node("swim", 1, "swim_move")
		last = "swim"
		_has_swim = true
	# The lobby's poses (LobbyStage): the arms folded, or a hand talking, the weapon on the back.
	if _player.has_animation("soldier/fold_arms") and _player.has_animation("soldier/talk"):
		var fc := AnimationNodeAnimation.new()
		fc.animation = "soldier/fold_arms"
		var kc := AnimationNodeAnimation.new()
		kc.animation = "soldier/talk"
		bt.add_node("pose_fold", fc, Vector2(1200, 1000))
		bt.add_node("pose_talk", kc, Vector2(1200, 1100))
		bt.add_node("pose_which", AnimationNodeBlend2.new(), Vector2(1400, 1050))
		bt.connect_node("pose_which", 0, "pose_fold")
		bt.connect_node("pose_which", 1, "pose_talk")
		bt.add_node("pose", AnimationNodeBlend2.new(), Vector2(1350, 0))
		bt.connect_node("pose", 0, last)
		bt.connect_node("pose", 1, "pose_which")
		last = "pose"
		_has_pose = true
	# A hit: the clip's own jerk of the spine and head, added on top (delta_clip), seeked to the
	# time since the hit.
	if _player.has_animation("soldier/hit_chest") and _player.has_animation("soldier/hit_head"):
		for k: String in ["hit_chest", "hit_head"]:
			var add_name := "soldier/" + k + "_add"
			if not _player.has_animation(add_name):
				var rests := {}
				for b: String in HIT_BONES:
					var bi := skeleton.find_bone(b)
					if bi >= 0:
						rests[b] = skeleton.get_bone_rest(bi).basis.get_rotation_quaternion()
				_player.get_animation_library("soldier").add_animation(k + "_add", delta_clip(_player.get_animation("soldier/" + k), rests))
			var clip := AnimationNodeAnimation.new()
			clip.animation = add_name
			bt.add_node(k + "_clip", clip, Vector2(1100, 300))
			bt.add_node(k + "_seek", AnimationNodeTimeSeek.new(), Vector2(1200, 300))
			bt.connect_node(k + "_seek", 0, k + "_clip")
			var add := AnimationNodeAdd2.new()
			add.filter_enabled = true
			for b: String in HIT_BONES:
				add.set_filter_path(NodePath("Skeleton3D:" + b), true)
			bt.add_node(k, add, Vector2(1300, 0))
			bt.connect_node(k, 0, last)
			bt.connect_node(k, 1, k + "_seek")
			last = k
		_has_hit = true
	bt.connect_node("output", 0, last)
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_player.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	if manual_animation:
		_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


## A blend that takes its second input only on the hips and legs (LEG_BONES).
func _legs_only(blend: AnimationNodeBlend2) -> void:
	blend.filter_enabled = true
	for b: String in LEG_BONES:
		blend.set_filter_path(NodePath("Skeleton3D:" + b), true)


## Has the vault's clip (NetPlayer then gives it the vault's progress).
func has_vault() -> bool:
	return _has_vault


## How much of the vault clip shows `t` (0..1) through a vault: in over the first tenth, out over the
## last sixth (the walk takes the legs back as it lands).
static func vault_clip_weight(t: float) -> float:
	if t <= 0.0 or t >= 1.0:
		return 0.0
	return smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.84, 1.0, t))


## Has the jump's clips (NetPlayer then leaves the knees to them, not to a share of the crouch).
func has_jump() -> bool:
	return _has_jump


## How much of the landing clip shows `t` s after touching down (eased in at once, out at the end).
static func land_clip_weight(t: float) -> float:
	if t < 0.0 or t >= LAND_CLIP_SPAN:
		return 0.0
	return smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(LAND_CLIP_SPAN - LAND_CLIP_FADE, LAND_CLIP_SPAN, t))


## An additive copy of a hit clip: on each of `rests`' bones (name: its rest rotation), the turn
## from the clip's last frame (where the jerk has settled) to each frame, put on the rest, as the
## tree adds it (AnimationMixer: rest^-1 * key): so added, the body is turned by the clip's own
## motion from wherever it is, not pulled to the clip's pose.
static func delta_clip(anim: Animation, rests: Dictionary) -> Animation:
	var out := Animation.new()
	out.length = anim.length
	out.loop_mode = Animation.LOOP_NONE
	for b: String in rests:
		var t := anim.find_track(NodePath("Skeleton3D:" + b), Animation.TYPE_ROTATION_3D)
		if t < 0:
			continue
		var settled := anim.rotation_track_interpolate(t, anim.length)
		var o := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(o, anim.track_get_path(t))
		for k in anim.track_get_key_count(t):
			var q: Quaternion = anim.track_get_key_value(t, k)
			out.rotation_track_insert_key(o, anim.track_get_key_time(t, k), ((rests[b] as Quaternion) * settled.inverse() * q).normalized())
	return out


## How much of a hit clip shows `t` seconds after the hit: in over HIT_IN (the clips start at the
## jerk's height), all of it while it plays (the clip itself settles), none after.
const HIT_IN := 0.03
static func hit_clip_weight(t: float, length: float) -> float:
	if t < 0.0 or t >= length:
		return 0.0
	return minf(t / HIT_IN, 1.0)


## The hit's state into the tree (from animate).
func _apply_hit() -> void:
	if not _has_hit:
		return
	var chest := _player.get_animation("soldier/hit_chest_add").length
	var head := _player.get_animation("soldier/hit_head_add").length
	var w := clampf(hit_power, 0.0, 1.0)
	# (From the front all the chest's jerk, from the side half, from behind it played backwards.)
	var along := clampf(hit_back, -1.0, 1.0)
	var chest_k := hit_clip_weight(hit_time, chest) * w * (0.5 + 0.5 * along if along >= 0.0 else along * 0.6)
	var head_k := hit_clip_weight(hit_time, head) * w if hit_head else 0.0
	if hit_head:
		chest_k *= 0.4
	_tree.set(&"parameters/hit_chest/add_amount", chest_k)
	_tree.set(&"parameters/hit_head/add_amount", head_k)
	if hit_time >= 0.0:
		if hit_time < chest:
			_tree.set(&"parameters/hit_chest_seek/seek_request", hit_time)
		if hit_time < head:
			_tree.set(&"parameters/hit_head_seek/seek_request", hit_time)


## The jump's state into the tree (from animate).
func _apply_jump(lying: bool) -> void:
	if not _has_jump:
		return
	var k := 0.0 if lying or fall > 0.0 else ease(clampf(air, 0.0, 1.0), -1.6) * (1.0 - slide)
	_tree.set(&"parameters/air/blend_amount", k)
	_tree.set(&"parameters/air_pose/blend_position", Vector2(clampf(air_rise / JUMP_RISE_FULL, -1.0, 1.0), clampf(air_run, 0.0, 1.0)))
	var lw := land_clip_weight(land_time) * land_weight * (0.0 if lying else 1.0)
	_tree.set(&"parameters/land/blend_amount", lw)
	if lw > 0.0:
		_tree.set(&"parameters/land_seek/seek_request", LAND_CLIP_FROM + land_time * LAND_CLIP_RATE)


## Killed: the body falls under physics with the soldier's `velocity` plus `push` (m/s), and
## the rifle drops from the hands.
func die(velocity: Vector3, push: Vector3) -> void:
	if _ragdoll == null:
		_ragdoll = Ragdoll.build(skeleton)
	_tree.active = false
	if _ik:
		_ik.active = false
	Ragdoll.fall(_ragdoll, velocity, push)
	var held := _pistol if _slot == 1 else (_shotgun if _held == 3 else _rifle)
	# A long gun falls as a pickup (the session draws it on the ground): it leaves the hands.
	if held and held != _pistol:
		held.visible = false
		_hidden_held = held
		held = null
	if held and _dropped == null:
		_rifle_rest = held.transform
		_dropped = RigidBody3D.new()
		_dropped.collision_layer = Ragdoll.LAYER
		_dropped.collision_mask = 1
		_dropped.mass = 3.5
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.03, 0.14, 0.19) if held == _pistol else Vector3(0.06, 0.2, 0.84)
		col.shape = box
		_dropped.add_child(col)
		get_tree().current_scene.add_child(_dropped)
		_dropped.global_transform = held.global_transform
		held.reparent(_dropped)
		_dropped.linear_velocity = velocity + push * 0.3 + Vector3(0, 0.5, 0)
		_dropped.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))


## Back on its feet (respawned): animation and IK again, the rifle back in the hands.
func revive() -> void:
	if _ragdoll:
		Ragdoll.stop(_ragdoll)
	_tree.active = true
	if _ik:
		_ik.active = true
	if _hidden_held:
		_hidden_held.visible = true
		_hidden_held = null
	if _dropped:
		var held: Node3D = _dropped.get_child(1)
		held.reparent(_aim_pivot, false)
		held.transform = _rifle_rest
		_dropped.queue_free()
		_dropped = null


## On the tiers that have one (Quality.far_gun_from), the carbine past that distance is the baked
## one-surface carbine (FAR_GUN): 1 draw for its 7. It is shown and hidden with the carbine.
func _far_carbine() -> void:
	var from := Quality.far_gun_from(Settings.graphics)
	if from <= 0.0:
		return
	if _far_gun == null:
		_far_gun = load(FAR_GUN) as Mesh if ResourceLoader.exists(FAR_GUN) else null
		if _far_gun == null:
			return
	for holder: Node in _carbine_parts:
		for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = from
	var far := MeshInstance3D.new()
	far.name = "FarCarbine"
	far.mesh = _far_gun
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = from
	_rifle.add_child(far)
	_carbine_parts.append(far)


## A rifle held at the chest. The pivot turns with the aim; IK puts the hands on the rifle.
func _build_rifle_and_ik(avatar: Node3D) -> void:
	_aim_pivot = Node3D.new()
	_aim_pivot.position = Vector3(0.0, 1.4, 0.0)
	add_child(_aim_pivot)
	_rifle = Node3D.new()
	_aim_pivot.add_child(_rifle)
	# The same rifle as the first-person view (CC-BY, see CREDITS.md).
	_rifle.position = RIFLE_CENTRE - _aim_pivot.position
	var built := Viewmodel.build_rifle(_rifle, 0.84)
	_rifle_mag = built["mag"]
	_rifle_mag_rest = _rifle_mag.transform
	_red_dot = built["scope_mesh"]
	# The marksman rifle: the same as in the hands (the pack's M14, Viewmodel), as long as the carbine,
	# its trigger where the carbine's is (behind the magazine well), with its scope on its mount.
	_carbine_parts.assign(_rifle.get_children())
	_far_carbine()
	# (The guns toned as in the hands, WeaponFinish: in a sunlit street they were pale blue and white
	# against dark uniforms.)
	WeaponFinish.apply(_rifle)
	var body: AABB = built["body"]
	var carbine_well: AABB = built["magbox"]
	_carbine_trigger = Vector3(body.get_center().x, carbine_well.end.y + 0.015, carbine_well.end.z + 0.095)
	_long_guns["M14|scope"] = _long_gun("M14", true)
	_scope = _long_guns["M14|scope"]["scope"]
	_carbine_mag = _rifle_mag
	_carbine_mag_rest = _rifle_mag_rest
	# The shotgun in the same hold: its grip and pump where the rifle's grip and handguard are.
	_shotgun = Node3D.new()
	_shotgun.position = SHOTGUN_CENTRE - _aim_pivot.position
	_shotgun.visible = false
	_aim_pivot.add_child(_shotgun)
	var sg := ShotgunModel.build(_shotgun)
	WeaponFinish.apply(_shotgun)
	_shotgun_pump = sg["pump"]
	_shotgun_pump_rest = _shotgun_pump.position
	_pistol = Node3D.new()
	_pistol.position = PISTOL_CENTRE - _aim_pivot.position
	_pistol.visible = false
	_aim_pivot.add_child(_pistol)
	# The same pistol as in the hands (the pack's 1911, Viewmodel); a list pistol beside it (_short_gun).
	_short_guns["1911"] = _short_gun(ClassicGun.FOR_WEAPON["pistol"])
	_show_short()
	cap_gear(_aim_pivot, Quality.gear_far(Settings.graphics))
	var right_target := Marker3D.new()
	right_target.position = RIGHT_HAND - _aim_pivot.position
	_aim_pivot.add_child(right_target)
	var left_target := Marker3D.new()
	left_target.position = LEFT_HAND - _aim_pivot.position
	_aim_pivot.add_child(left_target)
	_right_target = right_target
	_left_target = left_target
	_right_rest = right_target.position
	_left_rest = left_target.position
	# Held in the fist: above the wrist where the IK puts the hand (the hand points up when cooking).
	_hand_grenade = Node3D.new()
	_hand_grenade.visible = false
	right_target.add_child(_hand_grenade)
	GrenadeModel.build_kind(_hand_grenade, "frag").position = Vector3(0.0, 0.075, -0.01)
	# The syringe (its needle toward the left forearm) and the pills' bottle, in the same fist.
	_hand_syringe = Node3D.new()
	_hand_syringe.visible = false
	right_target.add_child(_hand_syringe)
	var syr := GearModel.syringe(_hand_syringe)
	syr.rotation = Vector3(0.0, -1.2, 0.0)
	syr.position = Vector3(0.0, 0.06, 0.0)
	_hand_pills = Node3D.new()
	_hand_pills.visible = false
	right_target.add_child(_hand_pills)
	var bottle := GearModel.pills(_hand_pills)
	bottle.position = Vector3(0.0, 0.03, 0.0)
	bottle.rotation = Vector3(0.9, 0.0, 0.0)
	var right_pole := Marker3D.new()
	right_pole.position = Vector3(0.34, 0.62, 0.2)
	add_child(right_pole)
	var left_pole := Marker3D.new()
	left_pole.position = Vector3(-0.34, 0.62, -0.05)
	add_child(left_pole)
	_right_pole = right_pole
	_left_pole = left_pole
	_right_pole_rest = right_pole.position
	_left_pole_rest = left_pole.position
	var ik := TwoBoneIK3D.new()
	_ik = ik
	ik.setting_count = 2
	ik.set_root_bone_name(0, "Bip01 R UpperArm")
	ik.set_middle_bone_name(0, "Bip01 R Forearm")
	ik.set_end_bone_name(0, "Bip01 R Hand")
	ik.set_root_bone_name(1, "Bip01 L UpperArm")
	ik.set_middle_bone_name(1, "Bip01 L Forearm")
	ik.set_end_bone_name(1, "Bip01 L Hand")
	skeleton.add_child(ik)
	ik.set_target_node(0, ik.get_path_to(right_target))
	ik.set_pole_node(0, ik.get_path_to(right_pole))
	ik.set_target_node(1, ik.get_path_to(left_target))
	ik.set_pole_node(1, ik.get_path_to(left_pole))
	# The fingers closed round the weapon (they were open and flat beside it).
	_grip = BodyGrip.new()
	skeleton.add_child(_grip)
	_grip.setup(skeleton)
	_grip.right = 1.0
	_grip.left = 1.0
