class_name Viewmodel
extends Node3D
## First-person rifle and arms, attached to the local camera. Presentation only: it reads the
## predicted weapon state and never changes it. Motion layers: hip/ADS/sprint poses, mouse sway,
## walk bob, a recoil spring per shot, and a reload that drops the magazine.
##
## Rifle: "Assault rifle M4A1" by bobeer (since Oct 28; it was the "Adaptive Combat Rifle" by
## doomsentinel); arms: "FP arms" by DJMaesen (both CC-BY, see CREDITS.md). The rifle is fitted at
## load time (its file is in centimetres); the arms stay at the shoulders and two-bone IK puts the
## hands on the grip and the handguard.

const RIFLE_SCENE := "res://assets/weapons/rifle_carbine/scene.gltf"
const ARMS_SCENE := "res://assets/weapons/fp_arms/scene.gltf"
const RIFLE_LENGTH := 0.84
## Eye to sight when aiming down sights. (0.2 until Nov 16: the sight's window was a seventh of the
## phone's screen height inside a thick dark ring; nearer, the window opens up as the shooters' do.)
const SIGHT_DISTANCE := 0.135
## Hip pose relative to the aimed pose.
## (Higher, nearer the middle and further out since Nov 16: at (0.12, -0.095, -0.08) only the top
## rail and the sight showed on the owner's phone, the hands and the receiver under the screen's
## edge and the weapon bar: "the way the weapon is held".)
const HIP_OFFSET := Vector3(0.1, -0.066, -0.12)
## The carbine's own: 8 cm further out and a little higher than HIP_OFFSET, the shoulders leaning
## in after it at the hip (CARBINE_HIP_LEAN; not aimed). At HIP_OFFSET the eye was over the middle
## of its stock, 31 cm behind the rifle's middle: its front half and a large sight were all that
## showed. Further out the receiver and the charging handle come into view and the butt is still
## behind the eye (2 cm), on the shoulder.
## Since Dec 11 (the owner: "make the weapon's hold realistic") further out, to the right and a
## little lower, turned in more, canted and the muzzle up a little (CARBINE_HIP_ROT), so the butt
## goes down off the picture's bottom right corner and both hands show: the right one round the
## pistol grip, its forefinger by the trigger guard, the left under the handguard, the magazine
## between them. (Until then the right hand stayed under the picture, 0.52 of its height below
## the bottom edge on the owner's phone; tools/hold_shot.gd, kit 0, at 1230x540: the grip now at
## 0.83 across, just under the edge, the glove's knuckles and the trigger finger in, the weapon
## 10.4 % of the screen, 7.5 % before.)
const CARBINE_HIP_OFFSET := Vector3(0.135, -0.05, -0.27)
## The shoulders go out after it, to the right and a little up, so the left hand reaches its place
## under the handguard (0.548 m from its shoulder, the arm reaching 0.55; short of it, the hand
## slides back with every sway of the rifle).
const CARBINE_HIP_LEAN := Vector3(0.04, 0.03, -0.15)
## The carbine's turn at the hip (HIP_ROT's: the others').
## Since Dec 13 (the owner: "the first-person view feels as if the player comes from the side")
## pointed nearly along the look, as PUBG Mobile's first-person view holds it: at 0.33 rad turned
## in the muzzle crossed the screen to its left half and the rifle seemed to come from the right.
const CARBINE_HIP_ROT := Vector3(0.04, 0.08, 0.08)
## The other long guns built from the pack (the marksman rifle and the owner's list: AK, MP5, M700
## and the rest) held the same way since Dec 11: the right wrist on the grip at CLASSIC_GRIP_AT
## (eye space, whatever the weapon's sights; classic_hip), turned in and canted, the butt off the
## bottom right corner and both hands in the picture. (Until then they sat at their aimed pose plus
## HIP_OFFSET: the marksman rifle's left hand 6 cm short of its handguard, 0.61 m from its shoulder
## for an arm of 0.55, floating under it; an iron-sighted AK or M14 so close that the left hand
## filled the picture and the rest of the rifle went off its bottom.)
const CLASSIC_GRIP_AT := Vector3(0.175, -0.19, -0.37)
const CLASSIC_HIP_ROT := Vector3(0.04, 0.08, 0.08)
## Their shoulders at the hip, after them (from SHOULDERS + LONG_GUN_LEAN).
const CLASSIC_HIP_LEAN := Vector3(0.07, 0.04, -0.15)
## At the hip the rifle turns slightly towards the centre and cants, so its side and both hands
## show, as in most shooters.
const HIP_ROT := Vector3(0.02, 0.07, 0.06)
## Sprinting: the rifle carried across the body, canted (SPRINT_ROT.z) and turned in (SPRINT_ROT.y,
## of which 0.3 is used), the muzzle a little down. (Until Nov 21 lower and pointed further down,
## (0.05, -0.06, 0.05) and x -0.35: on the owner's phone only the sight's ring showed at the bottom,
## 20 to 37 % of the rifle on the screen and none above the weapon bar's band; now 75 to 78 %, about
## 60 % above the band, as at the hip: tools/feel_review.gd headless at 2460x1080.)
const SPRINT_OFFSET := Vector3(0.04, 0.02, 0.0)
const SPRINT_ROT := Vector3(-0.12, 0.85, 0.45)
## Tactical sprint (Call of Duty's): on top of the sprint, the rifle up before the face, muzzle up.
const TAC_OFFSET := Vector3(-0.03, 0.09, 0.04)
const TAC_ROT := Vector3(1.05, -0.1, -0.15)
## Close to a wall: the rifle comes back towards the chest and points down and inwards.
const WALL_OFFSET := Vector3(-0.04, -0.06, 0.22)
const WALL_ROT := Vector3(-0.75, 0.35, 0.2)
## It starts when the wall is WALL_MARGIN ahead of the weapon's muzzle as it is held at the hip
## (along its own line, barrel_line: a long gun's sooner than a pistol's) and is all the way
## WALL_SPAN nearer, in a straight line (wall_pull): what is seen of the weapon is then out of a
## wall across the way at every distance (tools/hold_shot.gd, WALL).
## (Until Nov 27 every weapon was pulled over the same 0.95 m down to 0.3 m, slowly at first. A
## shotgun's muzzle is 0.89 m ahead of the eye: with a wall 0.75 m ahead its front 6 cm was in the
## wall, at 0.6 m 10 cm, 16 and 40 % of what was seen of the gun, cut off where it went in.)
const WALL_MARGIN := 0.05
const WALL_SPAN := 0.3
## How fast the pull follows the wall (1/s: nine tenths of the way in a sixth of a second; it
## starts at once and settles).
const WALL_RATE := 14.0
## Pistol: held out further aimed (PISTOL_SIGHT_DISTANCE). At the hip its place is set by the right
## wrist (PISTOL_HIP_WRIST: where the wrist is before the eye, pistol_hip), whatever the pistol's
## size, and it is turned in and canted (PISTOL_HIP_ROT), so its side shows over both hands, as in
## the shooters. (Until Nov 27 the hip pose was the aimed one plus (0.1, -0.09, 0.03), hardly
## turned, (0.02, 0.06, 0.04): the pistol seen from straight behind, small, its hands under the
## screen; the machine pistol, taller behind its sights, at the screen's corner with neither hand
## in view.)
const PISTOL_SIGHT_DISTANCE := 0.32
const PISTOL_HIP_WRIST := Vector3(0.167, -0.174, -0.253)
const PISTOL_HIP_ROT := Vector3(0.06, 0.35, 0.15)
## A pack pistol whose magazine stands this far ahead of its trigger is a machine pistol: its grip
## is behind the trigger, not round the magazine.
const MAG_AHEAD := 0.02
## Drawing a weapon (switching): it comes up from below, muzzle low, tilted.
const EQUIP_OFFSET := Vector3(0.03, -0.26, 0.1)
const EQUIP_ROT := Vector3(-0.95, 0.2, 0.4)
## Eye to the back of the shotgun's receiver when aiming (metres), and how far above the bead's
## line the eye is there: the nose comes up about the bead (which stays on the line of sight), so
## the eye looks down along the receiver's top and the rib to the bead. (0.26 and level until
## Nov 27: aimed, the receiver's back was a small dark block, its top seen edge on, the grip and
## the hand under it.)
const SHOTGUN_SIGHT_DISTANCE := 0.16
const SHOTGUN_EYE_RISE := 0.022
## The shotgun's hip pose from its receiver's back at SIGHT_DISTANCE (as the rifle's from its
## sight): out far enough for the back of its receiver, its trigger guard and the wrist of its
## stock to show, the butt still behind the eye (5 cm), on the shoulder; the shoulders lean in
## after it at the hip (SHOTGUN_HIP_LEAN; not aimed).
## (Until Nov 27 the hip pose was the aimed one plus HIP_OFFSET, the eye 52 cm behind the
## receiver's middle, beyond the butt: the whole stock was drawn ahead of the eye, a beam of wood
## across the lower right of the screen, the gun small beyond it, and the pump was out of the left
## arm's reach: the hand held the receiver. Then, for some hours, (0.1, -0.083, -0.06): 6.5 cm
## nearer and lower than now, the eye over the middle of the stock, and at the hip the gun was a
## long dark plain shape, none of its wood in the picture.)
## Since Dec 11 SHOTGUN_HIP_OFFSET is no longer the hip pose (only the aimed pose's tests use it):
## the shotgun sits as the other long guns (classic_hip), 1.65 cm lower (SHOTGUN_HIP_DROP: its
## grip is further behind its middle and the muzzle came over the crosshair), the shoulders far
## into it (SHOTGUN_HIP_LEAN) so the left hand reaches the pump, which is further out than a
## rifle's handguard (tools/hold_shot.gd, kit 3: 0.536 m from its shoulder for an arm of 0.55).
const SHOTGUN_HIP_OFFSET := Vector3(0.1, -0.068, -0.125)
const SHOTGUN_HIP_DROP := Vector3(0.0, -0.0165, 0.0)
const SHOTGUN_HIP_LEAN := Vector3(0.06, 0.04, -0.25)
## Loading a shell at a time (the shotgun): the gun turns its underside towards the eye and comes
## up, so the loading port and the shells going into it are seen, and it stays so until the last
## shell is in, nodding a little with each. (Until Nov 27 it dipped and rolled the other way with
## every shell, the port turned away; with the nearer hold the port and the hand were under the
## screen.) The offset and the turn at the hip; the seconds the turn takes, there and back; from
## where in a shell's cycle (0..1) the shell is in the hand (the hand goes down for it empty) and
## from where it is pushed into the port, and by how much (the gun's own frame).
const SHELL_LOAD_OFFSET := Vector3(-0.06, 0.085, 0.02)
const SHELL_LOAD_ROT := Vector3(0.2, 0.12, -0.9)
const SHELL_TURN_TIME := 0.22
const SHELL_BACK_TIME := 0.16
const SHELL_IN_HAND := 0.45
const SHELL_PUSH := 0.83
const SHELL_PUSH_TO := Vector3(0.0, 0.014, -0.06)
## The assault rifle's red dot: how far its riser lifts the dot over the model's sight (metres),
## its width and its window's height (a large window, as the holographic sights in shooters).
const RED_DOT_RISE := 0.034
const RED_DOT_WIDTH := 0.052
const RED_DOT_WINDOW := 0.046
## Aimed, the rifle's nose dips this much (radians) about the dot: the rail ahead runs along the
## line of sight, so in perspective it reached up to the dot whatever the riser. Dipped, it ends
## low in the window; the dot stays on the line of sight.
const RED_DOT_TILT := 0.07
## The carbine's holographic sight (the model's own, its glass cleared): the nose's dip aimed, as
## RED_DOT_TILT; its ring's size (metres); and how far to the eye the ring begins to show (a
## holographic ring is seen only through its window, not from the hip).
const HOLO_TILT := 0.07
const RETICLE_SIZE := 0.014
const RETICLE_FROM := 0.45
## Eye to the middle of the holographic sight's housing when aiming (metres): nearer than
## SIGHT_DISTANCE, so its window (30 mm by 22) opens up on the screen as the shooters' do; no
## nearer, so its back plate (4 cm behind its middle) stays beyond the camera's near plane (3 cm)
## when a burst kicks the rifle back (5.3 cm at the hip, tools/recoil_strip.gd; 0.45 of it aimed).
const HOLO_EYE := 0.11
## The carbine's sight is our own open one (tools/models/make_open_sight.py) since Dec 25: a window
## 37 by 28.5 mm in a thin frame on a cut-through riser. Aimed with the model's own holographic sight
## (kept in the file, `open_sights` false) its housing and the blank plate under its window covered a
## block 0.24 of the phone's screen across and to the bottom of it, the window itself 0.09 by 0.16.
## The eye's distance to its window aimed; the window's middle over the rail; its ring's size.
static var open_sights := true
const OPEN_SIGHT := "res://assets/weapons/open_sight/open_sight.glb"
const OPEN_EYE := 0.125
const OPEN_RISE := 0.0366
const OPEN_WINDOW := Vector2(0.037, 0.0285)
const OPEN_RETICLE := 0.0125
## On the pack's guns the foot sits this far down into the mount (their mount's point is on its top).
const OPEN_SUNK := 0.003
## Length of the marksman rifle's scope (metres).
const SCOPE_LENGTH := 0.3
## Shoulders (the arms' chest bone) in camera space, and the chest bone's rest position.
## Like most shooters, the shoulders sit a little ahead of the eye so both hands reach the rifle.
const SHOULDERS := Vector3(0.0, -0.27, -0.1)
## A long gun (the marksman rifle, the shotgun) is held with the shoulders further into it, the
## body leaning in behind a long barrel, so the left hand reaches its handguard (and the pump).
const LONG_GUN_LEAN := Vector3(0.0, -0.01, -0.2)
## ... and the carbine's, since its left hand went forward onto the handguard (Nov 21): without it
## the hand fell short of its place and was slid back down under the screen's edge (within_reach).
const CARBINE_LEAN := Vector3(0.0, 0.0, -0.2)
## The shoulders for the weapon in the hands (SHOULDERS, or leaned in for a long gun).
var _shoulders := SHOULDERS
## ... and how much further they lean into it at the hip than aimed (the weapon is held further
## out there), and how far the weapon is aimed as last posed (0 at the hip .. 1).
var _hip_lean := Vector3.ZERO
var _aim_seen := 0.0
const CHEST_REST := Vector3(0.0, 0.221, 0.022)
## Finger and thumb curl round the grips (radians per joint).
const FINGER_CURL := 0.9
const THUMB_CURL := 0.4
## Moving (as the console shooters in the owner's clips): the weapon trails the body's movement a
## little (metres per m/s, smoothed), rolls into a sidestep (radians per m/s, at most
## STRAFE_ROLL_MAX), and dips on landing by the fall speed (metres per m/s, at most LAND_DIP_MAX).
## Aimed, most of it goes (AIM_STEADY of it stays out).
const MOVE_LAG := 0.006
## Leaning out (Q/E): the eye goes 0.35 m sideways and rolls in a fifth of a second, and the weapon
## went with it as if bolted to the eye. Now it lags behind the eye's sideways speed (LEAN_LAG m per
## m/s, as the body's own movement does by MOVE_LAG) and its roll behind the view's (LEAN_ROLL_LAG
## rad per unit of lean a second), settling as the lean does. 0 for none (lean_feel off).
const LEAN_LAG := 0.012
const LEAN_ROLL_LAG := 0.015
var lean_feel := true
var _lean_was := INF
var _lean_vel := 0.0
const STRAFE_ROLL := 0.028
const STRAFE_ROLL_MAX := 0.12
const LAND_DIP := 0.014
const LAND_DIP_MAX := 0.07
const AIM_STEADY := 0.85
## The weapon and hands' own render layer (20) and their fill light's strength.
const VIEWMODEL_LAYER := 1 << 19
const FILL_ENERGY := 0.45
## Where the fill light sits (above, right and behind the weapon's middle) and how far it reaches.
const FILL_AT := Vector3(0.4, 0.45, 0.45)
const FILL_RANGE := 1.8
## Springs are integrated in small steps so a long frame cannot make them blow up.
const SPRING_STEP := 1.0 / 120.0
## Turning (the owner's S.T.A.L.K.E.R. 2 clip): the weapon is held back from the view's turn by
## SWAY_LAG seconds' worth of it (radians, up to SWAY_MAX), on a spring a little under critical
## damping, so it trails the turn, catches up when the turn stops and settles with a small swing.
## Measured from the view itself, so mouse, touch, gamepad and scripted turns all feel it.
const SWAY_LAG := 0.03
const SWAY_MAX := 0.12
const SWAY_STIFF := 110.0
const SWAY_DAMP := 15.0
## Breathing when still: a slow rise and fall (BREATH_RATE breaths a second) with a slower drift
## to the side, BREATH_AMP radians; a third of it aimed, none of it on the move.
const BREATH_AMP := 0.007
const BREATH_RATE := 0.25

## The weapon in the hands (its root); each weapon slot has a kit (see _kit) and one is in use.
var _root: Node3D
var _kits: Array[Dictionary] = []
var _slot := 0
## The weapon (catalog index) in the hands: its kit is _slot.
var _held := 0
## Kits built for the owner's list, by model (and "|scope"): a weapon's kit is made the first time
## it is in the hands.
var _model_kits := {}
var _hip_rot := HIP_ROT
var _mag: Node3D
## Shotgun: the pump (slides after each shot) and its rest place; null for other weapons.
var _pump: Node3D
var _pump_rest := Vector3.ZERO
var _pump_back := 0.0
## 0..1: how far the gun is turned over for loading shells (SHELL_LOAD_ROT).
var _shell_hold := 0.0
## Spent cases: where the weapon in the hands throws them out (its space) and which kind
## ("rifle", "pistol", "shell"); the pool of cases in flight, each {"node", "vel", "spin", "life"}.
var _port := Vector3.ZERO
var _case_kind := "rifle"
var _cases: Array[Dictionary] = []
const CASES := 16
## Seconds a case flies before it is put away if it never lands, and lies on the ground after.
const CASE_LIFE := 1.5
const CASE_REST := 5.0
## Called with (sound name, where) when a case hits the ground hard enough to be heard.
var on_land: Callable
## Shotgun stock: against the cheek when aiming, so not drawn then.
var _stock: Node3D
## The weapon's own sight shown at the hip, and ours (clear glass) shown while aiming: swapped at
## SIGHT_SWAP of the way to the eye.
var _hip_sight: Node3D
var _ads_sight: Node3D
const SIGHT_SWAP := 0.55
## The magazine's rest transform and centre, in _root space.
var _mag_rest := Transform3D()
var _mag_centre := Vector3.ZERO
var _flash: MeshInstance3D
var _arms: Node3D
var _right_target: Marker3D
var _left_target: Marker3D
var _grip := Vector3.ZERO
var _fore := Vector3.ZERO
var _muzzle := Vector3(0, 0, -0.6)
var _ads_pose := Vector3(0, -0.1, -0.25)
var _hip_pose := Vector3(0.12, -0.15, -0.3)
## The weapon's nose-down dip when aimed, about its sight (radians; the red dot's, see RED_DOT_TILT).
var _ads_tilt := 0.0
## Eye to the sight's point when aimed, for the weapon in the hands (the dip turns about that point).
var _ads_eye := SIGHT_DISTANCE
var _flash_t := 0.0
## Where the left hand holds a vertical grip, from where it holds the handguard (the weapon's space).
const GRIP_HAND := Vector3(0.0, -0.045, 0.0)
## A pistol's suppressor and brake, of a rifle's.
const PISTOL_CAN := 0.8
## The attachments shown on the weapon in the hands (Attachments bits; -1 none fitted yet).
var _fitted := -1
## The flash lighting the hands and rifle: an additive layer drawn over their meshes while the
## flash lasts (a real light stalls this GPU; see docs/DECISIONS.md).
var _lit: Array[MeshInstance3D] = []
var _lit_on := false
static var _glow: ShaderMaterial
var _flash_jet := 1.0
var _kick := Vector3.ZERO
var _kick_vel := Vector3.ZERO
## The hands' slower answer to a shot, on a softer spring that overshoots a little and settles:
## the muzzle climbing, turning a little aside and the weapon rolling, a little different each
## shot, building up through a burst (rotation: pitch, yaw, roll) and the weapon pushed a little
## aside and up (position). The fast kick alone, the same every shot and only up and back, read
## as "artificial" to the owner.
var _drift := Vector3.ZERO
var _drift_vel := Vector3.ZERO
var _drift_pos := Vector3.ZERO
var _drift_pos_vel := Vector3.ZERO
const DRIFT_STIFF := RecoilFeel.CLIMB_STIFF
const DRIFT_DAMP := RecoilFeel.CLIMB_DAMP
## The burst's heat (RecoilFeel): builds with each shot, fades between.
var _heat := 0.0
var _sway := Vector2.ZERO
var _sway_vel := Vector2.ZERO
## The view's facing last frame (yaw, pitch), for how fast it turns; seconds breathed.
var _view_was := Vector2(INF, INF)
var _breath_t := 0.0
## Out of breath: the breath this many times as fast and as deep (the rest 15 a minute and 7 mm).
const PUFF_RATE := 2.6
const PUFF_DEPTH := 3.0
var _puff := 0.0
## A hurt arm: the tremble (pitch, yaw: rad), uneven at about 6-9 shakes a second, ARM_TREMOR deep, and
## the weapon sagged ARM_SAG at the hip.
const ARM_TREMOR := 0.004
const ARM_SAG := 0.05
var _arm_hurt := 0.0
var _tremor_seed := randf() * 100.0


static func arm_tremor(t: float) -> Vector2:
	return Vector2(sin(TAU * 7.3 * t) + 0.6 * sin(TAU * 11.1 * t + 1.3), sin(TAU * 6.1 * t + 0.7) + 0.5 * sin(TAU * 9.7 * t)) * ARM_TREMOR * 0.6
## The body's movement in its own frame, smoothed (m/s); the landing spring (metres down, and its
## speed); falling speed so far and whether on the ground last frame.
var _lean := Vector3.ZERO
var _land := 0.0
## The left hand's turn on the weapon (the kit's), kept while it is away on an edge.
var _left_rest := Basis.IDENTITY
var _left_rest_kept := false
var _shoulder_lean := Vector3.ZERO
## A switch's end: the weapon's settling dip (m/s into the landing spring) and the last equip time seen.
const DRAW_SETTLE := 0.35
var _equip_was := 0.0
var _grip_pose: GripPose
## On an edge the fingers lie over it, a little bent (radians), not closed round a grip.
const EDGE_CURL := 0.15
const EDGE_THUMB := 0.1
var _land_vel := 0.0
var _fall := 0.0
var _was_grounded := true
## Steps walked (fractional), and the steps' swing so far (eased in and out as the body starts
## and stops): WeaponBob.
var _bob_phase := 0.0
var _bob_amt := 0.0
var _sprint := 0.0
## 0..1: how far into the tactical sprint's pose.
var _tac := 0.0
## 0..1: how close a wall is in front of the rifle (it is pulled back and lowered, instead of
## poking through the wall).
var _wall := 0.0
## 0..1: how far down the sights the rifle is drawn (the weapon's ADS, less near a wall), for the
## crosshair and the zoom.
var aim_shown := 0.0
var _reload_total := 0.0
## The reload under way is an empty one (no round left: the bolt is worked after; ReloadAnim).
var _reload_empty := false
## The charging handle (a pistol's slide, at its back) where the left hand works it, _root space.
var _handle := Vector3.ZERO
## Where the left hand goes for a full magazine: the pouch on the belt, below the view (_root space,
## from the magazine's centre).
const POUCH := Vector3(-0.16, -0.42, 0.22)


func _ready() -> void:
	_root = Node3D.new()
	add_child(_root)
	_build_rifle()
	# Right palm against the pistol grip's right side (it faces -X), the hand running forward and a
	# little up from the wrist so the fingers wrap the grip's front; left palm up under the
	# handguard, the fingers forward and round its right side (as the marksman rifle's; it was
	# against the vertical foregrip's left side, out of sight under the screen).
	_shoulders = SHOULDERS + CARBINE_LEAN
	_hip_lean = CARBINE_HIP_LEAN
	_kits.append(_kit(Vector3(-0.1, 0.2, -0.97), Vector3(-1.0, 0.0, 0.1), Vector3(0.55, 0.45, -0.7), Vector3(0.0, -1.0, 0.0), CARBINE_HIP_ROT))
	_shoulders = SHOULDERS
	_hip_lean = Vector3.ZERO
	_ads_tilt = 0.0
	_ads_eye = SIGHT_DISTANCE
	_hip_sight = null
	_ads_sight = null
	_root = Node3D.new()
	add_child(_root)
	_build_classic("1911", false, true)
	# Two hands on the pistol: the right palm on the grip's side, the hand forward and up so the
	# fingers wrap its front; the left palm against the right's fingers from the left (it faces
	# +X), the fingers round under them.
	_kits.append(_kit(Vector3(-0.1, 0.3, -0.95), Vector3(-1.0, 0.0, 0.1), Vector3(0.45, 0.15, -0.88), Vector3(-1.0, 0.0, 0.0), PISTOL_HIP_ROT))
	# The marksman rifle: a wooden-stocked battle rifle with a magnifying scope.
	_root = Node3D.new()
	add_child(_root)
	_build_classic("M14", true)
	_shoulders = SHOULDERS + LONG_GUN_LEAN
	_hip_lean = CLASSIC_HIP_LEAN
	_kits.append(_kit(Vector3(-0.35, -0.5, -0.8), Vector3(-1.0, 0.0, 0.3), Vector3(0.55, 0.45, -0.7), Vector3(0.0, -1.0, 0.0), CLASSIC_HIP_ROT))
	_hip_lean = Vector3.ZERO
	# The shotgun: the left hand round the pump, palm up.
	_root = Node3D.new()
	add_child(_root)
	_build_shotgun()
	_shoulders = SHOULDERS + LONG_GUN_LEAN
	_hip_lean = SHOTGUN_HIP_LEAN
	_kits.append(_kit(Vector3(-0.35, -0.5, -0.8), Vector3(-1.0, 0.0, 0.3), Vector3(0.45, 0.35, -0.8), Vector3(0.0, -1.0, 0.0), CLASSIC_HIP_ROT))
	_hip_lean = Vector3.ZERO
	_pump = null
	_model_kits = {"carbine": 0, "1911": 1, "M14|scope": 2, "Shotgun": 3}
	_root = _kits[0]["root"]
	_build_flash()
	_build_arms()
	_use(0)
	position = _hip_pose
	_dress(self)
	# A soft fill light from above and to the right that lights only the weapon and hands, as the
	# console shooters light theirs: in a building's shade the weapon was a black shape.
	# (A point light close by, short of reach: a directional one kept to their layer lit nothing
	# in this renderer.)
	var fill := OmniLight3D.new()
	fill.light_cull_mask = VIEWMODEL_LAYER
	fill.light_energy = FILL_ENERGY
	fill.light_color = Color(1.0, 0.96, 0.9)
	fill.shadow_enabled = false
	fill.omni_range = FILL_RANGE
	fill.omni_attenuation = 0.8
	fill.position = FILL_AT
	add_child(fill)


## Throws a spent case out of the port: to the right, up and a little back, spinning. Cases fly
## in the world (top level), so they stay behind when the view moves on.
func _eject() -> void:
	if _cases.is_empty():
		_build_cases()
	var c: Dictionary = _cases.pop_front()
	_cases.push_back(c)
	var node: Node3D = c["node"]
	for i in node.get_child_count():
		(node.get_child(i) as Node3D).visible = node.get_child(i).name == _case_kind
	var at := _root.global_transform * _port
	var b := _root.global_basis
	node.global_transform = Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, randf_range(-0.3, 0.3)), at)
	var speed := 2.2 if _case_kind == "shell" else (3.2 if _case_kind == "rifle" else 2.6)
	c["vel"] = b * Vector3(randf_range(0.8, 1.0), randf_range(0.5, 0.8), randf_range(0.05, 0.3)).normalized() * speed * randf_range(0.85, 1.1)
	c["spin"] = Vector3(randf_range(-30, 30), randf_range(-8, 8), randf_range(-30, 30))
	c["life"] = CASE_LIFE
	c["kind"] = _case_kind
	c["resting"] = false
	node.visible = true


func _build_cases() -> void:
	for i in CASES:
		var node := Node3D.new()
		node.top_level = true
		node.visible = false
		add_child(node)
		# One body per kind, the one in use shown: a rifle case, a pistol case, a shotgun shell.
		for kind: String in ["rifle", "pistol", "shell"]:
			var mi := MeshInstance3D.new()
			mi.name = kind
			mi.mesh = case_mesh(kind)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(mi)
		_cases.append({"node": node, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "life": 0.0})


static var _case_meshes := {}


## A spent case of `kind` ("rifle", "pistol" or "shell"), its axis along +Y, as one mesh: brass
## and its darker rim one surface (the rim by vertex colour), a shell's plastic hull a second. Each
## case was four or two meshes (a draw call each, sixteen cases in the air in a long burst).
static func case_mesh(kind: String) -> ArrayMesh:
	if _case_meshes.has(kind):
		return _case_meshes[kind]
	# Brass as it is: warm, polished on the body, the rim darker (they read as plain yellow sticks
	# before: one six-sided cylinder each).
	var brass_col := Color("b98d3e")
	var rim_col := Color("6e5228")
	var brass := SurfaceTool.new()
	brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull := SurfaceTool.new()
	hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cyl := func(st: SurfaceTool, r_top: float, r_bottom: float, h: float, z: float, col: Color) -> void:
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bottom
		c.height = h
		c.radial_segments = 10
		c.rings = 1
		var arr := c.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			st.set_color(col)
			st.set_normal(nrm[i])
			st.add_vertex(v[i] + Vector3(0, z, 0))
	match kind:
		"rifle":
			# A bottlenecked 5.56 case (45 mm): body, shoulder, neck, and the extractor rim at its
			# base.
			cyl.call(brass, 0.0047, 0.0049, 0.034, -0.004, brass_col)
			cyl.call(brass, 0.0032, 0.0047, 0.004, 0.015, brass_col)
			cyl.call(brass, 0.0032, 0.0032, 0.006, 0.020, brass_col)
			# The mouth, dark inside (it read as a solid rod end on).
			cyl.call(brass, 0.0027, 0.0027, 0.0004, 0.0232, Color("2a2116"))
			cyl.call(brass, 0.0049, 0.0049, 0.0016, -0.0218, rim_col)
		"pistol":
			# A straight 9 mm case (19 mm) with its rim and its dark mouth.
			cyl.call(brass, 0.0048, 0.0049, 0.0175, 0.0008, brass_col)
			cyl.call(brass, 0.0041, 0.0041, 0.0004, 0.0097, Color("2a2116"))
			cyl.call(brass, 0.0049, 0.0049, 0.0015, -0.0087, rim_col)
		"shell":
			# A spent shell: the plastic hull, its crimp opened out a little at the mouth, the
			# brass head with its rim.
			cyl.call(hull, 0.0105, 0.0105, 0.05, 0.0025, Color("8a1f1a"))
			cyl.call(hull, 0.0112, 0.0105, 0.005, 0.030, Color("7a1b17"))
			cyl.call(brass, 0.011, 0.011, 0.014, -0.034, brass_col)
			cyl.call(brass, 0.0118, 0.0118, 0.0015, -0.0408, rim_col)
	var mesh := ArrayMesh.new()
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	# (The colours are written as picked: sRGB, as an albedo colour is.)
	bm.vertex_color_is_srgb = true
	bm.metallic = 0.95
	bm.roughness = 0.24
	brass.set_material(bm)
	brass.commit(mesh)
	if kind == "shell":
		var hm := StandardMaterial3D.new()
		hm.vertex_color_use_as_albedo = true
		hm.vertex_color_is_srgb = true
		hm.roughness = 0.55
		hull.set_material(hm)
		hull.commit(mesh)
	_case_meshes[kind] = mesh
	return mesh


func _step_cases(dt: float) -> void:
	for c in _cases:
		if c["life"] <= 0.0:
			continue
		c["life"] -= dt
		var node: Node3D = c["node"]
		if c["life"] <= 0.0:
			node.visible = false
			continue
		if c.get("resting", false):
			continue
		c["vel"] += Vector3.DOWN * 9.8 * dt
		var from := node.global_position
		var to: Vector3 = from + c["vel"] * dt
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.006, 1))
		if hit.is_empty():
			node.global_position = to
		else:
			var n: Vector3 = hit["normal"]
			var vel: Vector3 = c["vel"]
			var speed := vel.length()
			if speed > 1.0 and on_land.is_valid():
				# ("case" or "shell": the session picks the sound for what it lands on, RangeFx.case_sound.)
				on_land.call(String(c["kind"]) if c["kind"] == "shell" else "case", hit["position"], clampf(remap(speed, 1.0, 5.0, -16.0, -6.0), -16.0, -6.0))
			node.global_position = hit["position"] + n * 0.005
			# Bounces off with most of its speed gone, or lies down on its side.
			if speed < 1.2 or n.y < 0.5 and speed < 2.0:
				c["resting"] = n.y > 0.5
				c["vel"] = Vector3.ZERO
				if c["resting"]:
					c["life"] = CASE_REST
					# Lying down: the case's axis (+Y) along the ground, turned any way round the normal.
					var side := n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.FORWARD).normalized().rotated(n, randf() * TAU)
					node.global_basis = Basis(side.cross(n), side, n)
				continue
			c["vel"] = (vel - n * vel.dot(n) * 1.35) * 0.45
			c["spin"] = (c["spin"] as Vector3) * 0.5
		var spin: Vector3 = c["spin"]
		node.rotate_object_local(Vector3.RIGHT, spin.x * dt)
		node.rotate_object_local(Vector3.FORWARD, spin.z * dt)


func muzzle_global() -> Vector3:
	return _root.global_transform * _muzzle


## The weapon's roll into a sidestep at `side` m/s (right positive): clockwise moving right,
## limited, and mostly gone when aimed (`ads` 0..1).
static func strafe_roll(side: float, ads: float) -> float:
	return -clampf(side * STRAFE_ROLL, -STRAFE_ROLL_MAX, STRAFE_ROLL_MAX) * (1.0 - AIM_STEADY * ads)


## Vaulting or climbing (not diving through a window), the left hand leaves the weapon and comes
## down on the edge (Call of Duty's and Battlefield's mantle: the hand seen slapping onto the wall and
## the body pushed up past it), then back to the weapon; the body leans in over it. `weight`: how much
## the hand is on the edge, `press`: how far the body has gone up past it (0..1), at `t` (0..1
## through the vault). Where it is drawn is in the eye's space (VAULT_PLANT_AT, moving by
## VAULT_PRESS as the body rises): the arms of the view are short, and an edge at the hips, where
## it really is, would be out of their reach and out of sight.
const VAULT_PLANT := Vector2(0.03, 0.24)
const VAULT_LIFT := Vector2(0.6, 0.82)
const VAULT_PLANT_AT := Vector3(-0.17, -0.12, -0.46)
const VAULT_PRESS := Vector3(0.0, -0.08, 0.1)
## The shoulders lean in over the wall (eye space, m) while the hand is down.
const VAULT_LEAN := Vector3(0.0, -0.02, -0.32)
## A grenade (eye space): held up in the left hand, to the left, while cooking (GRENADE_HOLD), drawn
## back toward the shoulder at the start of the throw and out ahead where it leaves the hand
## (GRENADE_RELEASE); the rifle stays low in the right. It was never seen: the weapon dropped out of
## view and the grenade appeared in the air. GRENADE_IN_HAND: its place in the fist.
const GRENADE_HOLD := Vector3(-0.2, -0.13, -0.46)
const GRENADE_BACK := Vector3(-0.24, -0.04, -0.3)
const GRENADE_RELEASE := Vector3(-0.08, 0.0, -0.62)
## Held: fingers up and a little in, the palm (and the grenade in it) turned to the eye.
const GRENADE_FINGERS := Vector3(0.25, 1.0, -0.35)
const GRENADE_X := Vector3(0.0, 0.0, -1.0)
## (In the hand's own space: the palm is on its -x side.)
const GRENADE_IN_HAND := Vector3(-0.035, 0.06, 0.0)
## How far the weapon goes down out of the way meanwhile (1: out of view; it went 0.8, nearly gone).
const GRENADE_DRAW := 0.45
var _held_grenades := {}
var _right_rest_t := Transform3D()
## Syringe or pills (MedView, real_hands): the right fist round it, the fingers wrapping toward
## MED_FINGERS (eye space); the weapon out of sight meanwhile, the arms held up (MED_DRAW of the way
## down: all the way, the shoulders went down with it and the hands fell short).
const MED_FINGERS := Vector3(-0.3, -1.0, 0.2)
const MED_DRAW := 0.1
const MED_LEFT_DOWN := Vector3(-0.22, -0.5, -0.3)
var _med_hid := false


## The left hand for a grenade: `cook` seconds held so far, `throw_left` of Loadout.THROW_RECOVER
## after the throw. {"weight": 0..1 how far the hand is on it, "at": eye-space place, "held": in hand}.
static func grenade_hand(cook: float, throw_left: float) -> Dictionary:
	if cook > 0.0:
		return {"weight": clampf(cook * 5.0, 0.0, 1.0), "at": GRENADE_HOLD, "held": true, "release": 0.0}
	if throw_left > 0.0:
		var t := 1.0 - throw_left / Loadout.THROW_RECOVER
		# Back (the first fifth), out to the release (to 0.45), then back down to the weapon.
		var at := GRENADE_HOLD.lerp(GRENADE_BACK, smoothstep(0.0, 0.2, t)).lerp(GRENADE_RELEASE, smoothstep(0.15, 0.45, t))
		# (Out of the hand from the start: the thrown one is in the air already.)
		return {"weight": 1.0 - smoothstep(0.55, 1.0, t), "at": at, "held": false, "release": smoothstep(0.15, 0.45, t)}
	return {"weight": 0.0, "at": GRENADE_HOLD, "held": false, "release": 0.0}


## A bandage or a first-aid kit (eye space): the left forearm raised in front, to the left, its hand
## up at BANDAGE_LEFT, the right hand winding a roll of gauze round it at BANDAGE_WRAP (below the
## hand), BANDAGE_RADIUS out, BANDAGE_TURNS a second. It showed nothing but the weapon going down.
## (Across the bottom of the view the arms could not reach.)
const BANDAGE_LEFT := Vector3(-0.2, -0.09, -0.46)
const BANDAGE_WRAP := Vector3(-0.19, -0.19, -0.45)
const BANDAGE_RADIUS := 0.055
const BANDAGE_TURNS := 1.6
var _roll: Node3D


## The arms for a bandage or a kit, `t` seconds into `total`: {"weight", "left", "right"} (eye space).
static func bandage_hands(t: float, total: float) -> Dictionary:
	var weight := clampf(minf(t, total - t) / 0.35, 0.0, 1.0)
	var turn := TAU * BANDAGE_TURNS * t
	var right := BANDAGE_WRAP + Vector3(cos(turn), 0.0, sin(turn)) * BANDAGE_RADIUS + Vector3(0.04, 0.0, 0.0)
	return {"weight": weight, "left": BANDAGE_LEFT, "right": right, "turn": turn}


func _bandage_hands(player: NetPlayer) -> void:
	var lo := player.loadout if player else null
	var on := lo != null and lo.heal_left > 0.0 and (lo.heal_kind == "bandage" or lo.heal_kind == "kit")
	if _roll == null:
		_roll = Node3D.new()
		_right_target.add_child(_roll)
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.032
		c.bottom_radius = 0.032
		c.height = 0.065
		m.mesh = c
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.92, 0.9, 0.85)
		mat.roughness = 1.0
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_roll.add_child(m)
		# (In the fist, its axis through the fist from the thumb to the little finger.)
		m.rotation.x = PI * 0.5
	_roll.visible = on
	if not on:
		return
	var total := Loadout.use_time(lo.heal_kind)
	var bh := bandage_hands(total - lo.heal_left, total)
	var w := ease(float(bh["weight"]), -1.6)
	if w <= 0.0:
		return
	var inv := transform.affine_inverse()
	var ib := transform.basis.inverse()
	_left_target.position = _left_target.position.lerp(within_reach(inv * (bh["left"] as Vector3), true), w)
	_left_target.basis = _left_target.basis.slerp(_hand_basis(ib * Vector3(0.15, 1.0, -0.2), ib * Vector3(0.0, 0.0, 1.0)).orthonormalized(), w)
	_roll.visible = w > 0.5
	# The right fist round the roll, its axis along the forearm, turning round it as it winds.
	var axis := (ib * Vector3(0.0, -1.0, 0.0)).normalized()
	var turn := float(bh["turn"])
	var wrap := ib * Vector3(-cos(turn), 0.0, -sin(turn))
	var y := (wrap - axis * wrap.dot(axis)).normalized()
	var rb := Basis(y.cross(axis), y, axis).orthonormalized()
	_right_target.transform = _right_rest_t.interpolate_with(Transform3D(rb, inv * (bh["right"] as Vector3)), w)


## The real hands on the syringe or the pills (MedView places them and what they hold).
func _med_hands(player: NetPlayer) -> void:
	var mv: MedView = player.med_view if player else null
	if mv == null or not mv.showing():
		if _right_rest_t != Transform3D() and _right_target.transform != _right_rest_t:
			_right_target.transform = _right_rest_t
		return
	mv.real_hands = true
	var me := global_transform.affine_inverse()
	var eye: Basis = (get_parent() as Node3D).global_basis if get_parent() is Node3D else Basis()
	var f := mv.fist()
	var axis := (me.basis * (f["axis"] as Vector3)).normalized()
	var wrap := me.basis * (eye * MED_FINGERS)
	var y := (wrap - axis * wrap.dot(axis)).normalized()
	_right_target.transform = Transform3D(Basis(y.cross(axis), y, axis).orthonormalized(), me * (f["at"] as Vector3))
	# The left hand down out of the way (the weapon it held is out of sight).
	_left_target.position = within_reach(transform.affine_inverse() * MED_LEFT_DOWN, true)


## Crawling: a pull every CRAWL_STRIDE metres; the weapon down CRAWL_DRAW, rolled CRAWL_ROLL rad and
## swayed CRAWL_SWAY m each way with the elbows; the left hand out flat on the ground ahead at
## CRAWL_PLANT (eye space) for the pull, back on the weapon between. It slid along as if walking.
const CRAWL_STRIDE := 0.7
const CRAWL_DRAW := 0.2
const CRAWL_ROLL := 0.12
const CRAWL_SWAY := 0.02
const CRAWL_PLANT := Vector3(-0.22, -0.1, -0.5)
var _crawl := 0.0
var _knocked_seen := 0.0
var _revive_fp := 0.0
## Taking something off the ground (NetPlayer.pick_reach): the weapon down PICK_DRAW meanwhile and the
## left hand down and ahead to PICK_HAND_AT (eye space), toward the thing, open.
const PICK_DRAW := 0.45
const PICK_HAND_AT := Vector3(-0.12, -0.3, -0.42)
var _crawl_phase := 0.0


## How far the left hand is out on the ground (0..1) at crawl `phase` (pulls), `crawl` 0..1.
static func crawl_hand(phase: float, crawl: float) -> float:
	return crawl * smoothstep(0.0, 0.5, sin(TAU * phase))


## Fists (the weapon put away): up in a guard before the chin, the left a little ahead; a punch
## throws one out at the face ahead and back (NetPlayer.punch_reach), the hands closed.
const FIST_RATE := 3.5
const FIST_GUARD_R := Vector3(0.16, -0.18, -0.36)
const FIST_GUARD_L := Vector3(-0.15, -0.15, -0.42)
const FIST_PUNCH_R := Vector3(0.08, -0.11, -0.56)
const FIST_PUNCH_L := Vector3(-0.08, -0.1, -0.58)
## Below the view while coming up (m).
const FIST_DROP := 0.35
const FIST_FINGERS := Vector3(0.0, 0.15, -1.0)
## The palms turned down and in (the backs of the hands and the knuckles seen, as a boxer's guard):
## (Found on the render, tools/fp_shot.gd: these two signs show the backs of the hands.)
const FIST_X_R := Vector3(0.5, 0.85, 0.0)
const FIST_X_L := Vector3(0.5, -0.85, 0.0)
const FIST_CURL := 1.6
const FIST_THUMB := 1.0
var _fists := 0.0
var _fist_hid := false


func _fist_hands(player: NetPlayer) -> void:
	var on := _fists > 0.5
	if on != _fist_hid:
		_fist_hid = on
		_root.visible = not on and not _med_hid
	if _grip_pose and _grip_pose.hands.size() > 1:
		var c := smoothstep(0.5, 0.7, _fists)
		_grip_pose.hands[0]["curl"] = lerpf(FINGER_CURL, FIST_CURL, c)
		_grip_pose.hands[0]["thumb_curl"] = lerpf(THUMB_CURL, FIST_THUMB, c)
		_grip_pose.hands[1]["curl"] = lerpf(float(_grip_pose.hands[1]["curl"]), FIST_CURL, c)
		_grip_pose.hands[1]["thumb_curl"] = lerpf(float(_grip_pose.hands[1]["thumb_curl"]), FIST_THUMB, c)
	if not on:
		return
	# (Kept out of view also if a weapon came into the hands meanwhile: one picked up.)
	_root.visible = false
	var lo := player.loadout
	var reach := NetPlayer.punch_reach(1.0 - lo.punch_left / Loadout.PUNCH_TIME) if lo.punch_left > 0.0 else 0.0
	var drop := Vector3(0.0, -FIST_DROP * (1.0 - smoothstep(0.5, 1.0, _fists)), 0.0)
	var r := FIST_GUARD_R + drop
	var l := FIST_GUARD_L + drop
	if lo.punch_side == 0:
		r = r.lerp(FIST_PUNCH_R, reach)
	else:
		l = l.lerp(FIST_PUNCH_L, reach)
	var inv := transform.affine_inverse()
	var b := transform.basis.inverse()
	_right_target.transform = Transform3D(_hand_basis(b * FIST_FINGERS, b * FIST_X_R).orthonormalized(), inv * r)
	_left_target.transform = Transform3D(_hand_basis(b * FIST_FINGERS, b * FIST_X_L).orthonormalized(), within_reach(inv * l, true))


func _crawl_hand() -> void:
	var k := ease(crawl_hand(_crawl_phase, _crawl), -1.6)
	if k <= 0.0:
		return
	var b := transform.basis.inverse()
	var flat := _hand_basis(b * VAULT_FINGERS, b * VAULT_PALM_UP)
	var reach := CRAWL_PLANT + Vector3(0.0, 0.0, -0.06 * sin(TAU * _crawl_phase))
	_left_target.position = _left_target.position.lerp(within_reach(transform.affine_inverse() * reach, true), k)
	_left_target.basis = _left_target.basis.slerp(flat.orthonormalized(), k)


## A pistol's slide (the pack's SLIDE bone, or PistolModel's "Slide"): back and home on each shot (in about SLIDE_CYCLE s), and
## locked back on an empty magazine until the reload's end sends it home. It stayed still.
const SLIDE_CYCLE := 0.07
var _slide_kick := 0.0
var _slides := {}


## How far back the slide is (0 home .. 1 fully back), `kick` 1 at the shot down to 0, empty or not,
## `reload` the reload's progress (0..1; -1 none).
static func slide_back(kick: float, empty: bool, reload: float) -> float:
	var cycle := sin(clampf(1.0 - kick, 0.0, 1.0) * PI) if kick > 0.0 else 0.0
	var locked := 1.0 if empty and (reload < 0.0 or reload < 0.85) else 0.0
	return maxf(cycle, locked)


func _cycle_slide(w: WeaponSim, reload: float, dt: float) -> void:
	_slide_kick = move_toward(_slide_kick, 0.0, dt / SLIDE_CYCLE)
	if not _slides.has(_root):
		_slides[_root] = _find_slide(_root)
	var s: Dictionary = _slides[_root]
	if s.is_empty():
		return
	drive_slide(s, slide_back(_slide_kick, w.ammo == 0, reload if w.is_reloading() else -1.0))


## Puts the cycling parts `s` (_find_slide) `back` of the way back (0 home .. 1 fully back).
static func drive_slide(s: Dictionary, back: float) -> void:
	if s.is_empty():
		return
	if s.has("node"):
		# PistolModel: its muzzle looks along -Z, so back is its +Z (its own metres).
		var node: Node3D = s["node"]
		node.position = s["rest"] + Vector3(0.0, 0.0, PistolModel.SLIDE_TRAVEL * back)
		return
	# The pack's guns: the slide (or bolt and its handle) are bones of the skinned mesh. Back is the
	# gun's -Z (the pack's muzzle looks along +Z), in the model's metres; each bone moves in its
	# parent's frame.
	var sk: Skeleton3D = s["skeleton"]
	var away: Vector3 = (s["model"] as Node3D).global_basis * Vector3(0.0, 0.0, -float(s["travel"]) * back)
	for k in (s["bones"] as Array).size():
		var i: int = s["bones"][k]
		var parent := sk.get_bone_parent(i)
		var frame := sk.global_basis * (sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY)
		sk.set_bone_pose_position(i, s["rest"][k] + frame.inverse() * away)


## What runs back on each shot, by the pack's bone names, and how far (m): the pistol's slide, the
## marksman rifle's bolt with its operating handle (both lock open on an empty magazine, as real ones).
const RUNS_BACK := {"SLIDE": 0.028, "BOLT": 0.075, "OPERATING_HANDLE": 0.075}


## The parts that cycle under `root`: PistolModel's "Slide" node, or the pack's bones in RUNS_BACK
## (only the topmost of a chain: a child moves with its parent); {} if none.
static func _find_slide(root: Node3D) -> Dictionary:
	var node := root.find_child("Slide", true, false) as Node3D
	if node:
		return {"node": node, "rest": node.position}
	for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
		var found: Array[int] = []
		for bn: String in RUNS_BACK:
			var i := sk.find_bone(bn)
			if i >= 0:
				found.append(i)
		if found.is_empty():
			continue
		var bones: Array[int] = []
		var rest: Array[Vector3] = []
		for i in found:
			var up := sk.get_bone_parent(i)
			var under := false
			while up >= 0:
				under = under or found.has(up)
				up = sk.get_bone_parent(up)
			if not under:
				bones.append(i)
				rest.append(sk.get_bone_pose_position(i))
		var model: Node3D = sk.owner if sk.owner is Node3D else sk
		return {"skeleton": sk, "bones": bones, "rest": rest, "model": model,
				"travel": RUNS_BACK[sk.get_bone_name(found[0])]}
	return {}


## A door pushed: the left hand out ahead and to the left (eye space), fingers up, palm forward.
const DOOR_HAND_AT := Vector3(-0.2, -0.08, -0.45)
const DOOR_FINGERS := Vector3(0.1, 1.0, -0.15)
const DOOR_X := Vector3(0.0, 0.0, 1.0)
const DOOR_DRAW := 0.3
## The hand on the edge (eye space): fingers ahead and down over it, the back of the hand up.
const VAULT_FINGERS := Vector3(0.15, -0.3, -1.0)
const VAULT_PALM_UP := Vector3(0.0, 1.0, 0.0)
static func vault_hand(t: float, dive: bool) -> Dictionary:
	if dive or t <= 0.0 or t >= 1.0:
		return {"weight": 0.0, "press": 0.0}
	var w := smoothstep(VAULT_PLANT.x, VAULT_PLANT.y, t) * (1.0 - smoothstep(VAULT_LIFT.x, VAULT_LIFT.y, t))
	return {"weight": w, "press": smoothstep(VAULT_PLANT.y, VAULT_LIFT.y, t)}


## A jump (the owner, Nov 1: "natural, not like a robot"): the weapon used to hang still in the
## air and only dip on landing. Now it lags as the body springs up (TAKEOFF_LAG, m/s of the
## landing spring's speed per m/s of the jump), rides low while rising and floats up while
## falling (AIR_FLOAT, m per m/s of vertical speed, within AIR_MAX), and on landing rolls a little
## to the weapon side with the dip (LAND_ROLL, radians per metre of dip).
const TAKEOFF_LAG := 0.22
const AIR_FLOAT := 0.006
const AIR_MAX := 0.025
const AIR_PITCH := 1.6
const LAND_ROLL := 2.0
## Off for a before/after trace.
var jump_feel := true
var _air := 0.0
static func air_float(vertical_speed: float) -> float:
	return clampf(-vertical_speed * AIR_FLOAT, -AIR_MAX, AIR_MAX)


## How far the weapon dips landing from a fall at `fall_speed` m/s (a step down: nothing).
static func land_dip(fall_speed: float) -> float:
	return minf(maxf(fall_speed - 2.0, 0.0) * LAND_DIP, LAND_DIP_MAX)


## Where the weapon is held back to while the view turns at `rate` (rad/s: yaw, pitch): against
## the turn, limited, less aimed (`ads` 0..1).
static func sway_target(rate: Vector2, ads: float) -> Vector2:
	return (-rate * SWAY_LAG * lerpf(1.0, 0.25, ads)).limit_length(SWAY_MAX)


## One step of the sway spring towards `target` (sway, its speed), in small steps.
static func sway_step(sway: Vector2, vel: Vector2, target: Vector2, dt: float) -> Array:
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, SPRING_STEP)
		vel += ((target - sway) * SWAY_STIFF - vel * SWAY_DAMP) * h
		sway += vel * h
		left -= h
	return [sway, vel]


## The breathing's turn of the weapon (pitch, yaw) at `t` seconds, aimed `ads` (0..1), moving at
## `speed` m/s: full standing still, gone by a walk.
static func breath(t: float, ads: float, speed: float) -> Vector2:
	var amp := BREATH_AMP * lerpf(1.0, 0.33, ads) * (1.0 - clampf(speed / 1.2, 0.0, 1.0))
	return Vector2(sin(TAU * BREATH_RATE * t), sin(TAU * BREATH_RATE * 0.5 * t + 1.0) * 0.6) * amp


## A brake sends much of the blast out of its side ports: a smaller flash ahead.
const BRAKE_FLASH := 0.7
## How long a shot's flash shows (s), and its size at the hip (a share of the quad's, at random
## between the two). (Dec 13, the owner: the fire button felt weak. It was 0.05 s and 0.8-1.25.)
const FLASH_TIME := 0.06
const FLASH_SIZE := Vector2(0.95, 1.4)


## One frame of a flash with `left` seconds still to show: whether it is drawn this frame, and what
## is left after it. A flash is drawn on the frame after its shot whatever the frame's length: it
## was counted down first, and at 20 fps (a 0.05 s frame) the phone never drew one at all.
static func flash_step(left: float, dt: float) -> Array:
	return [left > 0.0, left - dt]
## A suppressor's weight at the muzzle: the jump up kept, and the kick back.
const CAN_KICK := Vector2(0.9, 0.95)


## The shares of the hands' kick kept with `mods` fitted: x to the side, y up, z back.
static func kick_shares(mods: int) -> Vector3:
	var can := mods & Attachments.SUPPRESSOR != 0
	return Vector3(Attachments.kick_side(mods), Attachments.kick_up(mods) * (CAN_KICK.x if can else 1.0), CAN_KICK.y if can else 1.0)


## One of our shots: recoil spring kick plus the muzzle flash.
func fire(data: WeaponData, ads: float) -> void:
	_slide_kick = 1.0
	var k := lerpf(1.0, 0.45, ads)
	var hot := RecoilFeel.gain(_heat, ads)
	_heat += 1.0
	# What is fitted shows in the hands too: a brake and a grip hold the muzzle down and steadier
	# (as they do the aim, WeaponSim), a can's weight out front takes a little of the jump.
	var share := kick_shares(_fitted if _fitted > 0 else 0)
	_kick_vel += Vector3(randf_range(-0.6, 0.6) * share.x, deg_to_rad(data.kick_rot) * randf_range(48.0, 62.0) * share.y, data.kick_back * randf_range(50.0, 62.0) * share.z) * k * lerpf(1.0, hot, 0.5)
	var r := deg_to_rad(data.kick_rot)
	_drift_vel += Vector3(r * randf_range(5.0, 8.0) * share.y, r * randf_range(-4.0, 4.0) * share.x, r * randf_range(-6.0, 6.0) * share.x) * k * hot
	_drift_pos_vel += Vector3(randf_range(-0.03, 0.03), randf_range(0.0, 0.02), 0.0) * k
	# Through a suppressor: no flash, only a wisp at the can's end.
	_flash_t = 0.0 if _fitted > 0 and _fitted & Attachments.SUPPRESSOR else FLASH_TIME
	_smoke_t = SMOKE_AFTER
	_muzzle_puff()
	_flash.rotation.z = randf() * TAU
	_flash.material_override = RangeFx.flash_material(-1)
	_flash_jet = randf_range(0.8, 1.25)
	for f: Node3D in _flash.get_children():
		f.scale = Vector3(randf_range(0.8, 1.15), _flash_jet, 1.0)
		f.position.z = -FLAME_LENGTH * 0.5 * _flash_jet + 0.06
	# Smaller through the sight, so the flash does not hide the target.
	_flash.scale = Vector3.ONE * randf_range(FLASH_SIZE.x, FLASH_SIZE.y) * lerpf(1.0, 0.45, ads) * (BRAKE_FLASH if _fitted > 0 and _fitted & Attachments.COMPENSATOR else 1.0)
	# A pump gun throws its shell out on the pump stroke instead (see update_pose).
	if _pump == null:
		_eject()


func update_pose(player: NetPlayer, dt: float) -> void:
	_step_cases(dt)
	var w := player.weapon
	if player.loadout.held_index() != _held:
		_held = player.loadout.held_index()
		_use(_kit_index(_held, w.data))
		_fitted = -1
	if w.mods != _fitted:
		fit_attachments(w.mods)
	# 1 the moment a switch starts, 0 once the weapon is up.
	var draw := ease(player.loadout.equip_left / maxf(w.data.equip_time, 0.01), 0.6)
	# Up in the hands: it settles with a small dip as the arms take its weight (it stopped dead).
	if _equip_was > 0.0 and player.loadout.equip_left <= 0.0:
		_land_vel -= DRAW_SETTLE
	_equip_was = player.loadout.equip_left
	# A grenade in the other hand, or just thrown: the weapon drops out of the way the same way.
	var lo := player.loadout
	draw = maxf(draw, clampf(lo.cook * 5.0, 0.0, GRENADE_DRAW) if lo.cook > 0.0 else ease(lo.throw_left / Loadout.THROW_RECOVER, 0.6) * GRENADE_DRAW)
	# Healing (a bandage, a kit, a syringe, pills): the weapon goes down out of the way, in over a
	# quarter second and back up over the last quarter (the hands are busy: MedView).
	var med_away := false
	if lo.heal_left > 0.0:
		var heal_total := Loadout.use_time(lo.heal_kind)
		var down := clampf(minf(heal_total - lo.heal_left, lo.heal_left) * 4.0, 0.0, 1.0)
		if (player.med_view and (lo.heal_kind == "syringe" or lo.heal_kind == "pills")) or lo.heal_kind == "bandage" or lo.heal_kind == "kit":
			draw = maxf(draw, minf(down, MED_DRAW))
			med_away = down > MED_DRAW
		else:
			draw = maxf(draw, down)
	if med_away != _med_hid:
		_med_hid = med_away
		_root.visible = not med_away and not _fist_hid
	# Going down to lie or getting up: the weapon is held out of the way on the way (ProneDrop).
	draw = maxf(draw, ProneDrop.away(player.prone_view))
	# Knocked down: the weapon put away (it stayed up, ready, though it cannot fire); the crawl's
	# hand still reaches ahead each pull.
	_knocked_seen = move_toward(_knocked_seen, 1.0 if player.knocked else 0.0, dt * 3.0)
	draw = maxf(draw, _knocked_seen)
	# Taking something off the ground: the weapon dips out of the way while the hand goes down for it.
	draw = maxf(draw, PICK_DRAW * NetPlayer.pick_reach(float(Time.get_ticks_msec() - player.pick_at) / 1000.0))
	# Reviving a teammate: the weapon down out of the way, the hands on them below the view.
	_revive_fp = move_toward(_revive_fp, 1.0 if player.reviving() else 0.0, dt * 4.0)
	draw = maxf(draw, _revive_fp)
	# The weapon put away (Loadout.holstered): it goes down and out of view, then the fists come up
	# (_fist_hands); drawn again, the reverse.
	_fists = move_toward(_fists, 1.0 if player.loadout.holstered else 0.0, dt * FIST_RATE)
	draw = maxf(draw, smoothstep(0.0, 0.5, _fists))
	# A door pushed with the left hand: the weapon held a little out of the way meanwhile.
	draw = maxf(draw, DOOR_DRAW * NetPlayer.door_push(float(Time.get_ticks_msec() - player.door_push_at) / 1000.0))
	# Climbing over something or diving through a window: the weapon is held out of the way.
	if player.vault_left > 0.0:
		draw = maxf(draw, 0.9 if player.vault_dive or player.vault_total > FpsMovement.VAULT_TIME else 0.6)
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	# Crawling (lying and moving): the weapon carried low across the arms, rocking with the elbows,
	# the left hand reaching ahead to the ground each pull (crawl_hand).
	var lying := player.prone and ProneDrop.tip(player.prone_view) > 0.9
	_crawl = move_toward(_crawl, smoothstep(0.15, 0.6, speed) if lying else 0.0, dt * 4.0)
	if _crawl > 0.0:
		_crawl_phase += dt * speed / CRAWL_STRIDE
	draw = maxf(draw, CRAWL_DRAW * _crawl)
	_wall = lerpf(_wall, _wall_ahead(player), 1.0 - exp(-WALL_RATE * dt))
	var wall := _wall
	# No aiming into a wall: the sight would swing into the eye. The rifle drops to the
	# pulled-back hip pose instead.
	var ads := ease(w.ads, -1.8) * (1.0 - wall)
	_aim_seen = ads
	aim_shown = w.ads * (1.0 - wall)
	_sprint = move_toward(_sprint, 1.0 if player.sprinting and speed > 1.0 else 0.0, dt * 6.0)
	_tac = move_toward(_tac, 1.0 if player.tac_left > 0.0 and player.sprinting else 0.0, dt * 5.0)

	# Sway lags behind the view's turn and settles (sway_target, sway_step).
	var view := Vector2(player.yaw, player.pitch)
	var rate := Vector2.ZERO
	if _view_was.x != INF and dt > 0.0:
		rate = Vector2(wrapf(view.x - _view_was.x, -PI, PI), view.y - _view_was.y) / dt
	_view_was = view
	var sw := sway_step(_sway, _sway_vel, sway_target(rate, ads), dt)
	_sway = sw[0]
	_sway_vel = sw[1]
	# Out of breath (stamina run low, or winded): faster and deeper, the weapon heaving with it (the
	# aim already shook, unseen: Loadout.aim_factor).
	var shaky: float = player.cfg.fight_stamina_shaky if player.cfg else 20.0
	_puff = move_toward(_puff, 1.0 if player.winded or player.stamina < shaky else 0.0, dt * 1.5)
	_breath_t += dt * lerpf(1.0, PUFF_RATE, _puff)
	var breathing := breath(_breath_t, ads, minf(speed, lerpf(speed, 0.6, _puff))) * lerpf(1.0, PUFF_DEPTH, _puff)
	# A hurt arm: the hands tremble and the weapon sags a little (the aim was already worse, unseen:
	# BalanceConfig.wound_arm_aim). Aimed, the tremble is still there, a little less.
	_arm_hurt = move_toward(_arm_hurt, 1.0 if player.arm_wound else 0.0, dt * 2.0)
	if _arm_hurt > 0.0:
		var tr := arm_tremor(Time.get_ticks_msec() / 1000.0 + _tremor_seed) * lerpf(1.0, 0.7, ads) * _arm_hurt
		breathing += tr + Vector2(-ARM_SAG * (1.0 - ads), 0.0) * _arm_hurt
	if player.grounded:
		_bob_phase += dt * speed / WeaponBob.stride(speed)
	# The swing builds over the first steps and dies away over a moment when the body stops (it
	# does not snap on and off with the keys).
	_bob_amt = move_toward(_bob_amt, WeaponBob.amount(speed, player.sprinting, ads, player.grounded), dt * 4.0)
	var bob_off := WeaponBob.offset(_bob_phase, _bob_amt, player.sprinting)
	var bob: Vector3 = bob_off["pos"]
	var bob_rot: Vector3 = bob_off["rot"]
	var local := Basis(Vector3.UP, player.yaw).inverse() * player.velocity
	_lean = _lean.lerp(Vector3(local.x, 0.0, local.z), 1.0 - exp(-7.0 * dt))
	# The lean's speed (units a second, + to the right), smoothed like the body's.
	var lean_now: float = player._lean_seen
	var lean_rate := 0.0 if _lean_was == INF or dt <= 0.0 else (lean_now - _lean_was) / dt
	_lean_was = lean_now
	_lean_vel = lerpf(_lean_vel, lean_rate if lean_feel else 0.0, 1.0 - exp(-12.0 * dt))
	if not player.grounded:
		_fall = maxf(_fall, -player.velocity.y)
		# Off the ground with a jump: the body springs up and the weapon lags behind it.
		if _was_grounded and jump_feel and player.velocity.y > 1.0:
			_land_vel -= player.velocity.y * TAKEOFF_LAG
	elif not _was_grounded:
		_land_vel -= land_dip(_fall) * 22.0
		_fall = 0.0
	_was_grounded = player.grounded
	# In the air: low on the way up, floating up on the way down (air_float), eased.
	var want_air := air_float(player.velocity.y) if not player.grounded and jump_feel and player.vault_left <= 0.0 else 0.0
	_air = lerpf(_air, want_air, 1.0 - exp(-10.0 * dt))

	# Recoil spring: kicks back and up, returns in about 0.12 s.
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, SPRING_STEP)
		var ks := RecoilFeel.spring(_kick, _kick_vel, RecoilFeel.KICK_STIFF, RecoilFeel.KICK_DAMP, h)
		_kick = ks[0]
		_kick_vel = ks[1]
		# The climb comes back slower through a long burst (RecoilFeel.climb_stiff).
		var cs := RecoilFeel.climb_stiff(_heat)
		var ds := RecoilFeel.spring(_drift, _drift_vel, cs, DRIFT_DAMP, h)
		_drift = ds[0]
		_drift_vel = ds[1]
		var ps := RecoilFeel.spring(_drift_pos, _drift_pos_vel, cs, DRIFT_DAMP, h)
		_drift_pos = ps[0]
		_drift_pos_vel = ps[1]
		_land_vel += (-_land * 260.0 - _land_vel * 24.0) * h
		_land += _land_vel * h
		left -= h
	_heat = RecoilFeel.cool(_heat, dt)

	var reload := 0.0
	if w.is_reloading():
		if _reload_total <= 0.0:
			_reload_empty = w.ammo == 0
		_reload_total = maxf(_reload_total, w.reload_left)
		reload = 1.0 - w.reload_left / maxf(_reload_total, 0.01)
	else:
		_reload_total = 0.0
	# A magazine reload is shown step by step (ReloadAnim); a shell at a time keeps the dip.
	var by_mag := not w.data.reload_per_round
	var rp := ReloadAnim.pose(reload if w.is_reloading() else -1.0, _reload_empty)
	_cycle_slide(w, reload, dt)
	var dip := 0.0 if by_mag else sin(clampf(reload, 0.0, 1.0) * PI)
	# A shell at a time: the gun turned over for as long as the shells go in, and not at the eye
	# meanwhile (the sight is no use turned over; the server's aim is not touched).
	var loading := not by_mag and w.is_reloading()
	_shell_hold = move_toward(_shell_hold, 1.0 if loading else 0.0, dt / (SHELL_TURN_TIME if loading else SHELL_BACK_TIME))
	var over := smoothstep(0.0, 1.0, _shell_hold)
	ads *= 1.0 - over

	var pose := _hip_pose.lerp(_ads_pose, ads).lerp(_hip_pose + SPRINT_OFFSET, _sprint)
	pose += TAC_OFFSET * _tac
	pose += WALL_OFFSET * wall
	pose += EQUIP_OFFSET * draw
	# The aimed dip turns about the sight, which stays where the eye looks through it.
	var sight := Vector3(0.0, 0.0, -_ads_eye) - _ads_pose
	var dip_aim := _ads_tilt * ads
	pose += sight - Basis(Vector3.RIGHT, -dip_aim) * sight
	var steady := 1.0 - AIM_STEADY * ads
	var trail := Vector3(-_lean.x, 0.0, _lean.z * 0.5) * MOVE_LAG * steady
	trail.x -= _lean_vel * FpsMovement.LEAN_OFFSET * LEAN_LAG * steady
	position = pose + bob + trail + Vector3(_sway.x * 0.15, _sway.y * 0.15 + _land * steady, _kick.z) + SHELL_LOAD_OFFSET * over + Vector3(0.0, -0.012, 0.0) * dip
	rotation = _hip_rot * (1.0 - ads) + WALL_ROT * wall + EQUIP_ROT * draw + SHELL_LOAD_ROT * over + Vector3(_kick.y + _sway.y + SPRINT_ROT.x * _sprint - 0.05 * dip - dip_aim,
		_sway.x + SPRINT_ROT.y * _sprint * 0.3 + _kick.x * 0.05,
		SPRINT_ROT.z * _sprint + _kick.x * 0.03 + strafe_roll(_lean.x, ads) + _lean_vel * LEAN_ROLL_LAG * steady)
	rotation += bob_rot
	rotation += TAC_ROT * _tac
	if _crawl > 0.0:
		var rock := sin(TAU * _crawl_phase)
		rotation.z += CRAWL_ROLL * rock * _crawl
		position.x += CRAWL_SWAY * rock * _crawl
	# Canted towards the eye to see the magwell while the magazine is changed: turned about the
	# butt, which stays in the shoulder (turned about this node's origin, half a metre ahead, and
	# lifted 20 cm, the stock swung up before the eye and filled half the screen: the owner, Nov 27,
	# "the game is weak"; tools/reload_strip.gd).
	var tilt := float(rp["tilt"]) if by_mag else 0.0
	if tilt > 0.0:
		var before := Basis.from_euler(rotation)
		rotation.z += ReloadAnim.TILT.x * tilt
		rotation.x += ReloadAnim.TILT.y * tilt
		position += before * BUTT - Basis.from_euler(rotation) * BUTT
		position += ReloadAnim.TILT_SHIFT * tilt
	# A pistol is brought in close to the chest for its reload (held out at arm's length, the slide
	# was beyond the left arm's reach: the hand, pulled back to where it could reach, filled the view).
	if _case_kind == "pistol" and by_mag and w.is_reloading():
		position += PISTOL_RELOAD_IN * smoothstep(0.0, 0.15, reload) * (1.0 - smoothstep(0.85, 1.0, reload))
	rotation.x += _land * 2.5 * steady + breathing.x
	position.y += _air * steady
	rotation.x += _air * AIR_PITCH * steady
	rotation.z += minf(_land, 0.0) * LAND_ROLL * steady * (1.0 if jump_feel else 0.0)
	rotation.y += breathing.y
	# The hands' slower answer to the shots (less through the sight, where the eye holds it).
	rotation += _drift * lerpf(1.0, 0.5, ads)
	position += _drift_pos * lerpf(1.0, 0.35, ads)
	# The left hand: on the handguard, or at the magazine, the pouch or the charging handle as the
	# reload goes (ReloadAnim); the magazine goes down with it, falls away, or rides in it.
	var under_mag := _mag_centre + Vector3(-0.03, -0.04, 0.0)
	var hand_w: Dictionary = rp["hand"]
	var mag_drop := Vector3(0.0, -float(rp["mag"]), 0.0) if by_mag else Vector3(0.0, -0.2, 0.03) * (clampf(1.0 - absf(reload - 0.5) * 3.0, 0.0, 1.0) if reload > 0.0 else 0.0)
	if not by_mag:
		# Back at the port, the shell is pushed up and forward into it.
		mag_drop += SHELL_PUSH_TO * smoothstep(SHELL_PUSH, 1.0, reload)
	var hand_spots := {"mag": under_mag + mag_drop, "pouch": _mag_centre + POUCH,
		"handle": _handle + Vector3(0.0, 0.0, ReloadAnim.HANDLE_TRAVEL * float(rp["handle"]))}
	var mag_at := _root.global_transform * _mag_rest.translated(mag_drop)
	var to_mag := 0.0
	if by_mag and w.is_reloading():
		var away := Vector3.ZERO
		for key: String in hand_spots:
			away += (hand_spots[key] as Vector3) * float(hand_w[key])
		to_mag = 1.0 - float(hand_w["fore"])
		if bool(rp["mag_with_hand"]):
			# In the hand: the magazine is where the hand is (the hand under it, as at the magwell).
			var hand_at := away / maxf(to_mag, 0.001)
			mag_at = _root.global_transform * _mag_rest.translated(hand_at - under_mag)
		_mag.visible = bool(rp["mag_shown"])
		hand_spots["away"] = away / maxf(to_mag, 0.001)
	elif by_mag:
		_mag.visible = true
	else:
		# The hand stays off the pump between two shells, and goes back to it as the gun turns back.
		to_mag = maxf(clampf(reload * 4.0, 0.0, 1.0) * (1.0 - clampf((reload - 0.8) * 5.0, 0.0, 1.0)), over)
		hand_spots["away"] = under_mag + mag_drop
	_mag.global_transform = mag_at
	var fore := _fore
	if _pump:
		# Pump action after each shot: back, then forward, as the cooldown runs.
		var t := 1.0 - w.cooldown / w.data.fire_interval() if w.cooldown > 0.0 else 1.0
		var back := smoothstep(0.15, 0.45, t) - smoothstep(0.5, 0.8, t)
		# The empty shell flies out as the pump reaches the back.
		if back > 0.9 and _pump_back <= 0.9:
			_eject()
		_pump_back = back
		_pump.position = _pump_rest + Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL * back)
		fore += Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL * back)
		# The shell is in the hand only on its way up to the port (the hand goes down for it empty).
		_mag.visible = w.is_reloading() and reload >= SHELL_IN_HAND
		_stock.visible = ads < 0.6
	show_sight(ads)
	_left_target.position = within_reach(fore.lerp(hand_spots.get("away", fore), to_mag))
	# A door pushed: the left hand out flat to it, palm forward, and back (NetPlayer.door_push).
	var push := ease(NetPlayer.door_push(float(Time.get_ticks_msec() - player.door_push_at) / 1000.0), -1.6)
	if push > 0.0:
		var pb := transform.basis.inverse()
		var palm_out := _hand_basis(pb * DOOR_FINGERS, pb * DOOR_X)
		_left_target.position = _left_target.position.lerp(within_reach(transform.affine_inverse() * DOOR_HAND_AT, true), push)
		_left_target.basis = _left_rest.slerp(palm_out.orthonormalized(), push)
	# A grenade: up in the left hand while cooking, then thrown forward out of it (grenade_hand).
	var gh := grenade_hand(player.loadout.cook, player.loadout.throw_left)
	var gw := ease(float(gh["weight"]), -1.6)
	var held_kind := "flash" if player.loadout.cook_flash else ("smoke" if player.loadout.cook_smoke else "frag")
	for kind: String in _held_grenades:
		(_held_grenades[kind] as Node3D).visible = gh["held"] and kind == held_kind
	if gw > 0.0:
		var gb := transform.basis.inverse()
		_left_target.position = _left_target.position.lerp(within_reach(transform.affine_inverse() * (gh["at"] as Vector3), true), gw)
		# (Let go, the palm turns out after the grenade, as a door's push.)
		var hold_b := _hand_basis(gb * GRENADE_FINGERS, gb * GRENADE_X).orthonormalized()
		var out_b := _hand_basis(gb * DOOR_FINGERS, gb * DOOR_X).orthonormalized()
		_left_target.basis = _left_rest.slerp(hold_b.slerp(out_b, float(gh["release"])), gw)
	var pk := ease(NetPlayer.pick_reach(float(Time.get_ticks_msec() - player.pick_at) / 1000.0), -1.6)
	if pk > 0.0:
		_left_target.position = _left_target.position.lerp(within_reach(transform.affine_inverse() * PICK_HAND_AT, true), pk)
	# Over a wall: the left hand down on its edge (vault_hand), palm down, fingers ahead.
	var vt := 1.0 - player.vault_left / maxf(player.vault_total, 0.01) if player.vault_left > 0.0 else 0.0
	var vh := vault_hand(vt, player.vault_dive)
	var plant := ease(float(vh["weight"]), -1.6)
	_shoulder_lean = VAULT_LEAN * plant
	if _grip_pose and _grip_pose.hands.size() > 1:
		# (Flat on a door being pushed too.)
		var open_hand := maxf(plant, ease(NetPlayer.door_push(float(Time.get_ticks_msec() - player.door_push_at) / 1000.0), -1.6))
		# (And open, the grenade let go, through the throw.)
		if player.loadout.throw_left > 0.0:
			open_hand = maxf(open_hand, gw)
		_grip_pose.hands[1]["curl"] = lerpf(FINGER_CURL, EDGE_CURL, open_hand)
		_grip_pose.hands[1]["thumb_curl"] = lerpf(THUMB_CURL, EDGE_THUMB, open_hand)
	if plant > 0.0:
		place_arms()
		var at := VAULT_PLANT_AT + VAULT_PRESS * float(vh["press"])
		var on_edge := within_reach(transform.affine_inverse() * at, true)
		var b := transform.basis.inverse()
		var flat := _hand_basis(b * VAULT_FINGERS, b * VAULT_PALM_UP)
		_left_target.position = _left_target.position.lerp(on_edge, plant)
		_left_target.basis = _left_rest.slerp(flat.orthonormalized(), plant)
	elif _left_rest_kept and push <= 0.0 and gw <= 0.0:
		_left_target.basis = _left_rest
	_crawl_hand()
	_med_hands(player)
	_bandage_hands(player)
	_fist_hands(player)
	place_arms()

	var fl := flash_step(_flash_t, dt)
	_flash.visible = fl[0]
	_glare.visible = fl[0]
	if _glare.visible:
		_glare.position = _flash.position
		_glare_mat.albedo_color.a = lerpf(GLARE_HIP, GLARE_AIMED, ads) * clampf(_flash_jet, 0.8, 1.2)
	_flash_t = fl[1]
	_smoke_t -= dt
	if _smoke:
		_smoke.global_position = _root.global_transform * (_muzzle + Vector3(0, 0, -0.03))
		# (Not on a phone: there the smoke came out as a black ball at the muzzle after every shot,
		# over the lower half of the sight's picture when aimed; unlit, it was black still; seen gone
		# with it off, on the owner's phone. The cause was found on Nov 27 and is mended in
		# muzzle_smoke: unborn particles drawn at full size. A phone keeps its puffs, _muzzle_puff,
		# until the particles are seen right on one.)
		_smoke.emitting = _smoke_t > 0.0 and not OS.has_feature("mobile")
	_step_puffs(dt)
	if _flash.visible:
		var g := _glow_material()
		g.set_shader_parameter("muzzle", _flash.global_position)
		g.set_shader_parameter("strength", clampf(_flash.scale.x, 0.4, 1.2))
	if _flash.visible != _lit_on:
		_lit_on = _flash.visible
		if _lit.is_empty():
			# Not the clear parts (a sight's glass, its ring): the glow is added over a mesh's whole
			# face, and over a pane of glass that is a sheet of orange across the window at each shot.
			_lit.assign(_root.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
				if m.mesh == null or m.mesh.get_surface_count() == 0:
					return false
				var mat := m.get_active_material(0) as BaseMaterial3D
				return mat == null or mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED))
			_lit.erase(_flash)
		for m in _lit:
			m.material_overlay = _glow_material() if _lit_on else null


## How far ahead of the eye a weapon's muzzle is (m), the weapon held at `pose` (the eye's space)
## and turned `rot`; `muzzle` in the weapon's own frame.
static func muzzle_reach(pose: Vector3, rot: Vector3, muzzle: Vector3) -> float:
	return -(pose + Basis.from_euler(rot) * muzzle).z


## 0..1: how far a weapon whose muzzle is `reach` ahead of the eye is pulled back and turned down
## for a wall `distance` ahead of the eye (WALL_MARGIN, WALL_SPAN).
static func wall_pull(distance: float, reach: float) -> float:
	return clampf((reach + WALL_MARGIN - distance) / WALL_SPAN, 0.0, 1.0)


## A weapon's own line as it is held at `pose` turned `rot` (the eye's space): from where the line
## of its barrel crosses the eye's own plane (to the right of the eye and under it, inside the
## body's width) to its muzzle.
static func barrel_line(pose: Vector3, rot: Vector3, muzzle: Vector3) -> Array[Vector3]:
	var turn := Basis.from_euler(rot)
	var tip := pose + turn * muzzle
	var along := turn * Vector3.FORWARD
	if along.z > -0.2:
		return [Vector3(tip.x, tip.y, 0.0), tip]
	return [tip - along * (tip.z / along.z), tip]


## 0..1 for how far a wall reaches into the weapon in the hands (presentation only: shots still
## leave from the eye, as the server sees them). Looked for along the weapon's own line as it is
## held at the hip and drawn (this node's parent squeezes it to its own view), not straight ahead
## of the eye: the weapon is to the right of the eye and under it, a wall across the way at a slant
## is nearer on that side (or further), and a door's post is beside the eye's line, not on it.
## (Until Nov 27 straight ahead of the eye: 0.6 m from a wall slanting away to the left, a shotgun
## was in it to the hands.)
func _wall_ahead(player: NetPlayer) -> float:
	var cam := player.camera
	if cam == null or not cam.is_inside_tree():
		return 0.0
	var line := barrel_line(_hip_pose, _hip_rot, _muzzle)
	var space := (get_parent() as Node3D).global_transform if get_parent() is Node3D else cam.global_transform
	var from := space * line[0]
	var tip := space * line[1]
	var reach := from.distance_to(tip)
	if reach < 0.01:
		return 0.0
	var to := tip + (tip - from) / reach * WALL_MARGIN
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit.is_empty():
		return 0.0
	return wall_pull(from.distance_to(hit["position"]), reach)


## The left hand's arm reaches LEFT_REACH from its shoulder (the arms' bones are 0.58 m from
## shoulder to wrist; a little short of straight, so the elbow keeps a bend). A target past it (the
## long marksman rifle's and the shotgun's handguards were 0.8 m off: the hand hung short of them,
## under the receiver) slides back along the barrel until it is in reach, so the hand stays on the
## handguard, further back.
const LEFT_REACH := 0.55
## Where a long gun's butt is, in this node's space (the weapon's origin is half a metre ahead of
## the eye, the stock reaching back towards the shoulder): the reload's cant turns about it.
const BUTT := Vector3(0.0, -0.07, 0.36)
## A pistol's reload: brought this far in towards the chest (and down) for it. (4 cm lower and 2 cm
## to the left since Nov 27, with the hip hold that much higher and further right: the reload
## stays where it was on the screen, under the middle.)
const PISTOL_RELOAD_IN := Vector3(0.0, -0.13, 0.04)
var _skel: Skeleton3D
var _left_shoulder_bone := -1
func within_reach(target: Vector3, straight := false) -> Vector3:
	if _skel == null or _left_shoulder_bone < 0 or not _skel.is_inside_tree():
		return target
	# Both in this node's space (the targets are its children).
	var shoulder := global_transform.affine_inverse() * (_skel.global_transform * _skel.get_bone_global_rest(_left_shoulder_bone).origin)
	var w := target - shoulder
	if w.length() <= LEFT_REACH:
		return target
	if straight:
		# As far as the arm goes towards it (an edge out of reach: reaching for it).
		return shoulder + w.normalized() * LEFT_REACH
	var b := w.z
	var disc := b * b - w.length_squared() + LEFT_REACH * LEFT_REACH
	var t := -b - sqrt(disc) if disc >= 0.0 else -b
	return target + Vector3(0.0, 0.0, maxf(t, 0.0))


## The shoulders stay put under the camera while the rifle moves in front of them.
func place_arms() -> void:
	_arms.position = transform.affine_inverse() * (hip_shoulders(_shoulders, _hip_lean, _aim_seen) + _shoulder_lean) - Basis(Vector3.UP, PI) * CHEST_REST


## The shoulders (the eye's space) for a weapon aimed `aim` of the way (0 at the hip .. 1): where
## they are aimed, and `hip_lean` further at the hip, where a long gun is held further out.
static func hip_shoulders(shoulders: Vector3, hip_lean: Vector3, aim: float) -> Vector3:
	return shoulders + hip_lean * (1.0 - clampf(aim, 0.0, 1.0))


## Draws the flash once at spawn so its shader compiles then, not on the first shot.
func warm_up() -> void:
	_flash_t = 0.1
	_flash.scale = Vector3.ONE * 0.01


## Loads the rifle and turns and scales it so the muzzle points down -Z, the magazine hangs below,
## and it is `length` long, centred on `parent`'s origin. Returns its parts and their bounds in
## `parent` space: {"mag": Node3D, "scope_mesh": Node3D, "body", "scope", "fore", "magbox",
## "window": AABB}; "window" is the box of the sight's two panes of glass (its front pane at the
## box's far end, -Z). Shared with the third-person soldiers and the weapons on the ground.
##
## The carbine (CC-BY, see CREDITS.md) is cut by material, not by part: its sight is the "Spart"
## meshes; the magazine is cut out of the others by the triangles inside MAG_BOX (it comes out on a
## reload); the vertical foregrip, where the left hand goes, is FORE_BOX; the laser box on the top
## rail (LASER_PARTS) is left off, it stood up in front of the sight.
const MAG_BOX := AABB(Vector3(-3.6, -18.0, -6.0), Vector3(7.2, 14.8, 11.5))
const FORE_BOX := AABB(Vector3(-1.5, -9.6, 14.9), Vector3(3.0, 11.9, 4.6))
const LASER_PARTS := ["part_1_low", "part_7_low"]
## The sight's glass: its two panes are painted in the same texture as its housing (two pale green
## rectangles, here in UV with a small margin), so they were opaque: "the scope shows nothing of
## what is in front" (the owner, Oct 29). Their triangles are cut out by where their middles fall in
## the texture and drawn as clear glass (split_lens).
const LENS_UV: Array[Rect2] = [Rect2(0.8798, 0.5438, 0.1218, 0.0918), Rect2(0.6386, 0.7283, 0.1214, 0.0967)]
## ... and the model's own reticle, a 1 cm plate between the panes painted with a red ring on black
## (a black square in the window once the glass is clear): left out; ours is drawn in its place
## (Viewmodel.build_reticle, first person only).
const RETICLE_UV := Rect2(0.905, 0.911, 0.0395, 0.0395)
## The sight's parts that hold them (the panes' and the plate's): only these are cut, so a stray
## triangle of another part painted near those places stays where it is.
const LENS_PARTS := ["Spart_6_low", "Spart_1_low"]
static var _cut_cache := {}
static var _lens_cache := {}
static var _lens_mat: StandardMaterial3D
static var _rifle_packed: PackedScene
static func build_rifle(parent: Node3D, length: float, join_sight := true) -> Dictionary:
	# (Held: its pieces' meshes are freed with the joined carbine, and a scene loaded again made new
	# ones, so neither the cut nor the joined meshes were found again.)
	if _rifle_packed == null:
		_rifle_packed = load(RIFLE_SCENE)
	var scene: Node3D = _rifle_packed.instantiate()
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.add_child(scene)
	var mag := Node3D.new()
	mag.name = "Mag"
	holder.add_child(mag)
	var scope := Node3D.new()
	scope.name = "Scope"
	holder.add_child(scope)
	var body := AABB()
	var window := AABB()
	var first := true
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if LASER_PARTS.any(func(l: String) -> bool: return n.begins_with(l)):
			mi.visible = false
			continue
		var xf := holder.global_transform.affine_inverse() * mi.global_transform
		var b := xf * mi.get_aabb()
		body = b if first else body.merge(b)
		first = false
		if n.begins_with("Spart_"):
			mi.reparent(scope)
			var cut := [mi.mesh, null]
			if LENS_PARTS.any(func(l: String) -> bool: return n.begins_with(l)):
				cut = _cut_lens(mi.mesh as ArrayMesh)
				mi.mesh = cut[0]
			if cut[1] != null:
				var glass := MeshInstance3D.new()
				glass.name = "Glass"
				glass.mesh = cut[1]
				glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				scope.add_child(glass)
				glass.transform = mi.transform
				var pane := xf * glass.get_aabb()
				window = pane if window.size == Vector3.ZERO else window.merge(pane)
		elif n.begins_with("part_"):
			var cut := _cut_mag(mi.mesh as ArrayMesh, xf)
			if cut[1] != null:
				mi.mesh = cut[0]
				var piece := MeshInstance3D.new()
				piece.mesh = cut[1]
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mag.add_child(piece)
				piece.transform = xf
	var magbox := MAG_BOX.intersection(body)
	var fwd := Vector3(0, 0, signf(FORE_BOX.get_center().z - body.get_center().z))
	var up := Vector3(0, -signf(magbox.get_center().y - body.get_center().y), 0)
	# Model axes -> parent axes: right -> X, up -> Y, forward -> -Z.
	var to_parent := Basis(fwd.cross(up), up, -fwd).transposed()
	holder.basis = to_parent.scaled(Vector3.ONE * (length / body.size.z))
	holder.position = -(holder.basis * body.get_center())
	var to_space := func(box: AABB) -> AABB:
		return parent.global_transform.affine_inverse() * holder.global_transform * box
	var scope_box := AABB()
	var sfirst := true
	for mi: MeshInstance3D in scope.get_children():
		var b := mi.transform * mi.get_aabb()
		scope_box = b if sfirst else scope_box.merge(b)
		sfirst = false
	var out := {"mag": mag, "scope_mesh": scope, "body": to_space.call(body), "scope": to_space.call(scope_box),
		"fore": to_space.call(FORE_BOX), "magbox": to_space.call(magbox), "window": to_space.call(window)}
	if open_sights:
		# Our own open sight on the rail in the model's sight's place (measured above: the hold at the
		# hip is still set from it).
		holder.remove_child(scope)
		scope.free()
		scope = open_sight(parent, out["scope"], out["window"])
		out["scope_mesh"] = scope
	# (Measured from the pieces as they were, then joined: the hands, the sight and the IK are placed
	# from the same boxes as before.)
	_join_pieces(holder, scene, mag, scope, join_sight)
	return out


## Our open sight under `parent`, standing on the rail where the model's own sight (`sc`) stood, its
## window's middle at its origin; its pane of glass with it.
static var _open_packed: PackedScene
static func open_sight(parent: Node3D, sc: AABB, window: AABB) -> Node3D:
	var at := Node3D.new()
	at.name = "Scope"
	parent.add_child(at)
	at.position = Vector3(window.get_center().x, sc.position.y + OPEN_RISE, sc.get_center().z + 0.004)
	_fill_open_sight(at)
	return at


static func _fill_open_sight(at: Node3D) -> void:
	if _open_packed == null:
		_open_packed = load(OPEN_SIGHT)
	var model: Node3D = _open_packed.instantiate()
	at.add_child(model)
	# (The file's +Z is ahead; the weapon looks along -Z.)
	model.rotation.y = PI
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pane := MeshInstance3D.new()
	pane.name = "Glass"
	if _open_pane == null:
		_open_pane = QuadMesh.new()
		_open_pane.size = OPEN_WINDOW
		_open_pane.material = lens_glass()
	pane.mesh = _open_pane
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(pane)


static var _open_pane: QuadMesh


## The carbine's pieces joined into one mesh a material once it is built: the model comes as 32
## meshes over 5 materials, and every carbine (in the hands, on the soldiers and their backs, on
## the ground) was about 30 draw calls; 7 now (the body's four materials, the sight's housing and
## glass, the magazine). Each piece's levels of detail are kept exactly (joined_lods). The model's
## own node tree (73 nodes a carbine) is freed. Joined meshes are made once and shared.
## `join_sight` false (the first-person view) leaves the sight's eight pieces as they are: its
## material is drawn with the transparent things (the model's alpha blend), each piece sorted
## against the glass on its own, and joined the glass tinted the hood's dark inner walls a little
## (5 -> 15 of 255 aimed, tools/viewmodel_preview.gd); seen from outside that is a few pixels.
static var _join_cache := {}


static func _join_pieces(holder: Node3D, scene: Node3D, mag: Node3D, scope: Node3D, join_sight: bool) -> void:
	var body: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.visible and mi.mesh:
			body.append(mi)
	if _join(body, holder, holder, "body"):
		holder.remove_child(scene)
		scene.free()
	var housing: Array[MeshInstance3D] = []
	for mi: Node in scope.get_children():
		# (Not the glass: clear, drawn after the solid things.)
		if mi is MeshInstance3D and not String(mi.name).contains("Glass") and (mi as MeshInstance3D).mesh:
			housing.append(mi)
	if join_sight:
		_join(housing, scope, scope, "sight")
	var pieces: Array[MeshInstance3D] = []
	for mi: Node in mag.get_children():
		if mi is MeshInstance3D and (mi as MeshInstance3D).mesh:
			pieces.append(mi)
	_join(pieces, mag, mag, "mag")


## `pieces` (placed under `space`) drawn as one MeshInstance3D a material under `into` (placed as
## `space`), the pieces freed. False (nothing changed) when they cannot be joined exactly: arrays
## not alike, bones, blend shapes.
static func _join(pieces: Array[MeshInstance3D], space: Node3D, into: Node3D, tag: String) -> bool:
	if pieces.size() < 2:
		return false
	var groups := {}
	var order: Array[Material] = []
	for mi in pieces:
		if (mi.mesh as ArrayMesh) == null or mi.mesh.get_blend_shape_count() > 0 or mi.skin:
			return false
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != space and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if not groups.has(mat):
				groups[mat] = []
				order.append(mat)
			(groups[mat] as Array).append([mi.mesh, s, xf])
	var made: Array[ArrayMesh] = []
	for mat in order:
		var list: Array = groups[mat]
		var key := tag + "|" + str(mat.get_instance_id() if mat else 0)
		for it: Array in list:
			key += "|%d.%d" % [(it[0] as Mesh).get_instance_id(), it[1]]
		if not _join_cache.has(key):
			var joined := joined_mesh(list)
			if joined:
				joined.surface_set_material(0, mat)
			_join_cache[key] = joined
		var mesh: ArrayMesh = _join_cache[key]
		if mesh == null:
			return false
		made.append(mesh)
	for mi in pieces:
		mi.get_parent().remove_child(mi)
		mi.free()
	for i in made.size():
		var m := MeshInstance3D.new()
		m.name = "%s_%d" % [tag.capitalize(), i]
		m.mesh = made[i]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(m)
	return true


## One surface of the surfaces `list` ([mesh, surface, transform into the joined mesh's space] each,
## one material), with their levels of detail; null when their arrays are not alike.
static func joined_mesh(list: Array) -> ArrayMesh:
	const OPTIONAL := [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]
	var all_arrays: Array = []
	for it: Array in list:
		all_arrays.append((it[0] as ArrayMesh).surface_get_arrays(it[1]))
	for k in Mesh.ARRAY_MAX:
		if k == Mesh.ARRAY_VERTEX or k == Mesh.ARRAY_INDEX:
			continue
		var present := all_arrays.filter(func(a: Array) -> bool: return a[k] != null).size()
		# (Bones, weights and custom arrays are not joined; the optional ones must be in all or none.)
		if present > 0 and (not k in OPTIONAL or present != all_arrays.size()):
			return null
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var full := PackedInt32Array()
	# Per piece: its full index list and its levels of detail ([edge length, indices], coarser on),
	# all numbered in the joined vertex array.
	var piece_full: Array[PackedInt32Array] = []
	var piece_lods: Array = []
	for p in list.size():
		var it: Array = list[p]
		var a: Array = all_arrays[p]
		var xf: Transform3D = it[2]
		var base := verts.size()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for q in v:
			verts.append(xf * q)
		if a[Mesh.ARRAY_NORMAL] != null:
			var nb := xf.basis.inverse().transposed()
			for q: Vector3 in a[Mesh.ARRAY_NORMAL]:
				normals.append((nb * q).normalized())
		if a[Mesh.ARRAY_TANGENT] != null:
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			var flip := -1.0 if xf.basis.determinant() < 0.0 else 1.0
			for j in range(0, t.size(), 4):
				var d := (xf.basis * Vector3(t[j], t[j + 1], t[j + 2])).normalized()
				tangents.append_array([d.x, d.y, d.z, t[j + 3] * flip])
		if a[Mesh.ARRAY_COLOR] != null:
			colors.append_array(a[Mesh.ARRAY_COLOR])
		if a[Mesh.ARRAY_TEX_UV] != null:
			uvs.append_array(a[Mesh.ARRAY_TEX_UV])
		if a[Mesh.ARRAY_TEX_UV2] != null:
			uv2s.append_array(a[Mesh.ARRAY_TEX_UV2])
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for k in v.size():
				idx[k] = k
		var mine := PackedInt32Array()
		mine.resize(idx.size())
		for k in idx.size():
			mine[k] = idx[k] + base
		piece_full.append(mine)
		full.append_array(mine)
		# (A level's edge length is in the piece's own units: scaled into the joined mesh's.)
		var sc := xf.basis.get_scale().abs()
		var grow := maxf(sc.x, maxf(sc.y, sc.z))
		var lods: Array = []
		for l: Array in surface_lods(it[0], it[1]):
			var li: PackedInt32Array = l[1]
			for k in li.size():
				li[k] += base
			lods.append([float(l[0]) * grow, li])
		piece_lods.append(lods)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = full
	if not normals.is_empty():
		out[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		out[Mesh.ARRAY_TANGENT] = tangents
	if not colors.is_empty():
		out[Mesh.ARRAY_COLOR] = colors
	if not uvs.is_empty():
		out[Mesh.ARRAY_TEX_UV] = uvs
	if not uv2s.is_empty():
		out[Mesh.ARRAY_TEX_UV2] = uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], joined_lods(piece_full, piece_lods))
	return mesh


## The joined surface's levels of detail, so that at any distance it draws exactly the triangles its
## pieces drew there each on its own: one level at every edge length any piece has a level at, each
## piece in it at its own coarsest level not past that length (the renderer takes, as each piece
## took, the last level whose edge length is within the error allowed at the distance).
## `full`: each piece's whole index list; `lods`: each piece's [[edge length, indices], ...].
static func joined_lods(full: Array[PackedInt32Array], lods: Array) -> Dictionary:
	var edges: Array[float] = []
	for pl: Array in lods:
		for l: Array in pl:
			if not float(l[0]) in edges and float(l[0]) > 0.0:
				edges.append(float(l[0]))
	edges.sort()
	var out := {}
	for e in edges:
		var idx := PackedInt32Array()
		for p in full.size():
			var chosen: PackedInt32Array = full[p]
			for l: Array in lods[p]:
				if float(l[0]) <= e:
					chosen = l[1]
			idx.append_array(chosen)
		out[e] = idx
	return out


## A surface's levels of detail as the renderer holds them: [[edge length, indices], ...], by edge
## length.
static func surface_lods(mesh: Mesh, surface: int) -> Array:
	var d := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var count := int(d.get("index_count", 0))
	var data: PackedByteArray = d.get("index_data", PackedByteArray())
	var wide := count > 0 and data.size() == count * 4
	var out: Array = []
	for l: Dictionary in d.get("lods", []):
		var bytes: PackedByteArray = l["index_data"]
		var idx := PackedInt32Array()
		if wide:
			idx = bytes.to_int32_array()
		else:
			idx.resize(bytes.size() / 2)
			for k in idx.size():
				idx[k] = bytes.decode_u16(k * 2)
		out.append([float(l["edge_length"]), idx])
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	return out


## The triangles of `idx` (three indices each) apart by where their middles fall in `uvs`: [the
## housing's, the lens' (in one of LENS_UV), the model's own reticle plate's (in RETICLE_UV)].
static func split_lens(uvs: PackedVector2Array, idx: PackedInt32Array) -> Array:
	var keep := PackedInt32Array()
	var take := PackedInt32Array()
	var drop := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		var mid := (uvs[idx[t]] + uvs[idx[t + 1]] + uvs[idx[t + 2]]) / 3.0
		var into := keep
		if RETICLE_UV.has_point(mid):
			into = drop
		else:
			for r: Rect2 in LENS_UV:
				if r.has_point(mid):
					into = take
		into.append_array([idx[t], idx[t + 1], idx[t + 2]])
	return [keep, take, drop]


## A surface's `arrays` with only the vertices its triangles `ids` use, renumbered: a mesh made of
## them has those triangles' bounds, not the whole surface's.
static func compact_surface(arrays: Array, ids: PackedInt32Array) -> Array:
	var remap := {}
	var order := PackedInt32Array()
	var renumbered := PackedInt32Array()
	for i in ids:
		if not remap.has(i):
			remap[i] = order.size()
			order.append(i)
		renumbered.append(remap[i])
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for k in Mesh.ARRAY_MAX:
		var src: Variant = arrays[k]
		if src == null or k == Mesh.ARRAY_INDEX or count == 0:
			continue
		# One value a vertex, or several (a tangent's four floats).
		var per := int(src.size() / count)
		var dst: Variant = src.duplicate()
		dst.resize(order.size() * per)
		for j in order.size():
			for c in per:
				dst[j * per + c] = src[order[j] * per + c]
		out[k] = dst
	out[Mesh.ARRAY_INDEX] = renumbered
	return out


## Mesh `mesh` of the sight split into [the housing (the mesh itself if nothing is cut), its glass
## (or null if it has none)], cached per mesh; the model's own reticle plate is in neither. The
## glass is a mesh of its triangles alone (its bounds are the panes'), in clear glass (lens_glass).
static func _cut_lens(mesh: ArrayMesh) -> Array:
	if _lens_cache.has(mesh):
		return _lens_cache[mesh]
	var rest := ArrayMesh.new()
	var glass := ArrayMesh.new()
	var cut := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var parts := [idx, PackedInt32Array(), PackedInt32Array()]
		if uvs != null and not idx.is_empty():
			parts = split_lens(uvs, idx)
		cut = cut or not (parts[1] as PackedInt32Array).is_empty() or not (parts[2] as PackedInt32Array).is_empty()
		if not (parts[0] as PackedInt32Array).is_empty():
			var a := arrays.duplicate()
			a[Mesh.ARRAY_INDEX] = parts[0]
			rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			rest.surface_set_material(rest.get_surface_count() - 1, mesh.surface_get_material(s))
		if not (parts[1] as PackedInt32Array).is_empty():
			glass.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, compact_surface(arrays, parts[1]))
			glass.surface_set_material(glass.get_surface_count() - 1, lens_glass())
	var out := [rest if cut else mesh, glass if glass.get_surface_count() > 0 else null]
	_lens_cache[mesh] = out
	return out


## The sight's glass: clear with a faint green cast (the panes' own colour) and a sheen, seen from
## both sides.
static func lens_glass() -> StandardMaterial3D:
	if _lens_mat:
		return _lens_mat
	_lens_mat = StandardMaterial3D.new()
	_lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lens_mat.albedo_color = Color(0.62, 0.82, 0.74, 0.07)
	_lens_mat.metallic = 0.5
	_lens_mat.roughness = 0.05
	_lens_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _lens_mat


## Mesh `mesh` (placed by `xf` in the rifle's space) split into [the rest, the magazine's triangles
## (or null if none)], cached per mesh.
static func _cut_mag(mesh: ArrayMesh, xf: Transform3D) -> Array:
	if _cut_cache.has(mesh):
		return _cut_cache[mesh]
	var rest := ArrayMesh.new()
	var picked := ArrayMesh.new()
	var any := false
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx.resize(verts.size())
			for k in verts.size():
				idx[k] = k
		var keep := PackedInt32Array()
		var take := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var inside := MAG_BOX.has_point(xf * verts[idx[t]]) and MAG_BOX.has_point(xf * verts[idx[t + 1]]) and MAG_BOX.has_point(xf * verts[idx[t + 2]])
			(take if inside else keep).append_array([idx[t], idx[t + 1], idx[t + 2]])
		for pair: Array in [[rest, keep], [picked, take]]:
			var ids: PackedInt32Array = pair[1]
			if ids.is_empty():
				continue
			var a := arrays.duplicate()
			a[Mesh.ARRAY_INDEX] = ids
			(pair[0] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			(pair[0] as ArrayMesh).surface_set_material((pair[0] as ArrayMesh).get_surface_count() - 1, mesh.surface_get_material(s))
		any = any or not take.is_empty()
	var out := [rest, picked if any else null]
	_cut_cache[mesh] = out
	return out


## The carbine's left wrist, palm up under the handguard (Nov 21): this far under the barrel's line,
## to its right, and ahead of the vertical foregrip's front, so the knuckles meet the handguard's
## lower right edge and the fingers curl up its side (the handguard is 6.8 cm across, its foot
## 3.4 cm under the line). Higher or further left the fingers went into it: 15 of the hand's 21
## joints inside at 6.8 cm under and 3.5 cm left, 2 here (the index finger's tip at the lower right
## corner of its square section); tools/feel_review.gd headless prints them (GRIP).
const FORE_UNDER := 0.1
const FORE_RIGHT := 0.012
const FORE_AHEAD := 0.03


## `scoped`: the red dot is swapped for a magnifying scope (the marksman rifle).
func _build_rifle(scoped := false) -> void:
	# (It has its own vertical foregrip: AttachmentModel adds none.)
	_root.set_meta("own_grip", true)
	# (On the low tier the sight's eight pieces joined too: 16 draw calls of every first-person
	# frame on the cloud machine, Dec 16, for a slightly darker hood when aimed.)
	var r := build_rifle(_root, RIFLE_LENGTH, Settings.graphics <= Quality.LOW)
	var b: AABB = r["body"]
	var sc: AABB = r["scope"]
	var fo: AABB = r["fore"]
	var mg: AABB = r["magbox"]
	_muzzle = Vector3(b.get_center().x, b.position.y + b.size.y * 0.72, b.position.z)
	var sight := Vector3(sc.get_center().x, sc.position.y + sc.size.y * 0.62, sc.get_center().z)
	var hip_from := Vector3.INF
	if scoped:
		(r["scope_mesh"] as Node3D).visible = false
		var axis := Vector3(sc.get_center().x, sc.position.y + sc.size.y * 0.55, sc.get_center().z + 0.02)
		build_scope(_root, axis)
		# The eye sits a little behind the eyepiece.
		sight = axis + Vector3(0.0, 0.0, SCOPE_LENGTH * 0.5 + 0.06)
	else:
		# The model's own holographic sight, at the hip and aimed alike, the same one the soldiers
		# carry seen from outside. Its lens was opaque ("the scope shows nothing of what is in
		# front", the owner, Oct 29), so a built one stood in for it: a box hood (build_red_dot),
		# then a round tube on a riser (build_tube_sight), "the scope's look" he found poor each
		# time (Nov 27: against the authored rifle it read as a ring on a post). Now its two panes
		# are cut out as clear glass (build_rifle, LENS_UV), the eye looks through the middle of
		# its window, and our ring and dot stand between them where its own reticle plate was.
		var win: AABB = r["window"]
		sight = Vector3(win.get_center().x, win.get_center().y, sc.get_center().z)
		_ads_tilt = HOLO_TILT
		_ads_eye = HOLO_EYE
		# Where the model's own reticle plate was: between the panes, in the window's middle.
		_ads_sight = build_reticle(_root, win.get_center())
		hip_from = sight
		if open_sights:
			sight = (r["scope_mesh"] as Node3D).position
			_ads_eye = OPEN_EYE
			_ads_sight.position = sight + Vector3(0.0, 0.0, 0.0005)
			(_ads_sight.get("mesh") as QuadMesh).size = Vector2.ONE * OPEN_RETICLE
	# Wrist targets: behind and above the pistol grip, and under the handguard.
	_grip = Vector3(b.get_center().x + 0.03, mg.end.y - 0.03, mg.end.z + 0.17)
	# The left hand on the handguard just ahead of the vertical foregrip, palm up under it (as
	# the marksman rifle's): it held the foregrip, whose foot hangs 11 cm under the barrel, and on
	# the phone's short screen the hand was always under its bottom edge (Nov 21, FORE_AHEAD).
	_fore = Vector3(_muzzle.x + FORE_RIGHT, _muzzle.y - FORE_UNDER, fo.position.z - FORE_AHEAD)
	_ads_pose = Vector3(0.0, 0.0, -_ads_eye) - sight
	# The hip hold is set from the sight's place at SIGHT_DISTANCE, whatever the eye's own distance aimed.
	_hip_pose = Vector3(0.0, 0.0, -SIGHT_DISTANCE) - (hip_from if hip_from != Vector3.INF else sight) + CARBINE_HIP_OFFSET
	_mag = r["mag"]
	_mag_rest = _root.global_transform.affine_inverse() * _mag.global_transform
	_mag_centre = mg.get_center()
	# The ejection port: on the right of the receiver, just above and ahead of the magazine well.
	_port = Vector3(b.get_center().x + 0.016, mg.end.y + 0.025, mg.get_center().z - 0.01)
	_case_kind = "rifle"


## A red-dot sight in the box `sc` (in `parent` space) with its dot at `sight`: a base, a hood
## over a window (two sides and a top, open front and back), a faintly tinted clear glass and the
## red dot with a thin ring round it on the glass, glowing.
static func build_red_dot(parent: Node3D, sc: AABB, sight: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	# Anodised grey metal (it was near black, flat: at the hip it read as a black box in every
	# frame; a fine roughness grain on it sparkled blue with the sky, close to the eye).
	var dark := StandardMaterial3D.new()
	# (Metal reflects little here: a lighter grey, less metallic, so it shows its shape.)
	dark.albedo_color = Color(0.2, 0.205, 0.21)
	dark.metallic = 0.5
	dark.roughness = 0.5
	var box := func(size: Vector3, at: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = at
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var w := maxf(sc.size.x, RED_DOT_WIDTH)
	var depth := minf(maxf(sc.size.z, 0.05), 0.07)
	var cz := sc.get_center().z
	var base_y := sc.position.y
	# The window round the dot, as wide as the sight less its walls.
	var win_h := RED_DOT_WINDOW
	var wall := 0.005
	var win_bottom := sight.y - win_h * 0.5
	# A slim mount under it down to the rail, and the window's sill.
	box.call(Vector3(w * 0.45, maxf(win_bottom - base_y, 0.002), depth * 0.7), Vector3(sight.x, (base_y + win_bottom) * 0.5, cz), dark)
	box.call(Vector3(w, wall, depth), Vector3(sight.x, win_bottom - wall * 0.5, cz), dark)
	box.call(Vector3(wall, win_h, depth), Vector3(sight.x - w * 0.5 + wall * 0.5, sight.y, cz), dark)
	box.call(Vector3(wall, win_h, depth), Vector3(sight.x + w * 0.5 - wall * 0.5, sight.y, cz), dark)
	box.call(Vector3(w, wall, depth), Vector3(sight.x, sight.y + win_h * 0.5 + wall * 0.5, cz), dark)
	# A raised lip round the front of the hood (its edge catches the light, as a real sight's
	# does), and two buttons on the right of the base.
	var front := cz - depth * 0.5 + 0.003
	var lip := 0.0035
	box.call(Vector3(w + lip * 2.0, wall + lip, 0.006), Vector3(sight.x, sight.y + win_h * 0.5 + wall * 0.5, front), dark)
	box.call(Vector3(w + lip * 2.0, wall + lip, 0.006), Vector3(sight.x, win_bottom - wall * 0.5, front), dark)
	for side: float in [-1.0, 1.0]:
		box.call(Vector3(wall + lip, win_h, 0.006), Vector3(sight.x + side * (w * 0.5 - wall * 0.5), sight.y, front), dark)
	for k in 2:
		box.call(Vector3(0.004, 0.006, 0.008), Vector3(sight.x + w * 0.45 * 0.5 + 0.002, (base_y + win_bottom) * 0.5 + 0.004, cz - 0.006 + k * 0.012), dark)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.75, 0.9, 0.12)
	glass.metallic = 0.6
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pane := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w - wall * 2.0, win_h)
	pane.mesh = q
	pane.material_override = glass
	pane.position = Vector3(sight.x, sight.y, cz - depth * 0.3)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane)
	# The dot and a thin ring on the glass, drawn unshaded and glowing red.
	var reticle := MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(0.016, 0.016)
	reticle.mesh = rq
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_texture = _reticle_texture()
	rm.albedo_color = Color(1.0, 0.18, 0.12)
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	reticle.material_override = rm
	reticle.position = Vector3(sight.x, sight.y, cz - depth * 0.3 + 0.001)
	reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(reticle)
	return root


## A holographic sight's reticle at `at` (in `parent` space), facing the eye: a thin ring with four
## ticks and a dot, red and unshaded. Shown by show_sight as the eye comes to the window.
static func build_reticle(parent: Node3D, at: Vector3) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RETICLE_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _holo_texture()
	mat.albedo_color = Color(1.0, 0.16, 0.1)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Over the panes of glass, whichever the renderer sorts first.
	mat.render_priority = 1
	var mi := MeshInstance3D.new()
	mi.name = "Reticle"
	mi.mesh = quad
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static var _holo_tex: ImageTexture
## A holographic reticle: a thin ring, a tick outside it at each quarter and a dot in the middle
## (white; tinted by the material).
static func _holo_texture() -> ImageTexture:
	if _holo_tex:
		return _holo_tex
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var q := (Vector2(x + 0.5, y + 0.5) - c) / (n * 0.5)
			var d := q.length()
			var a := 0.0
			if d < 0.07:
				a = 1.0
			elif absf(d - 0.72) < 0.035:
				a = 0.9
			elif d > 0.72 and d < 0.97 and minf(absf(q.x), absf(q.y)) < 0.035:
				a = 0.9
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	_holo_tex = ImageTexture.create_from_image(img)
	return _holo_tex


## (Not used since Nov 27, as build_red_dot before it: the carbine carries its own holographic sight
## again, its glass cleared. Kept for a weapon without a sight of its own.)
## A tube red-dot sight on a mount over the box `sc` (in `parent` space), its dot at `sight`: a round
## anodised tube (dark inside, so aimed it rings the view as a real one does), a lens hood at the
## front, faintly tinted glass and the red dot glowing on it, adjustment turrets on top and right.
## (Wider and shorter since Nov 16, as the shooters' small red dots: at 23 mm by 60 mm long, aimed,
## the tube's inside was a thick dark ring round a small window.)
const TUBE_R := 0.027
const TUBE_WALL := 0.003
const TUBE_LENGTH := 0.036
static func build_tube_sight(parent: Node3D, sc: AABB, sight: Vector3) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	# Anodised aluminium that reads as metal on a phone too. (It was metallic 0.55: a phone draws no
	# sky in a metal, so the whole sight came out a flat black shape, "just a drawing", the owner,
	# Nov 16.) A dark grey that takes the sun and the shade, with a sheen along its edges.
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.075, 0.078, 0.085)
	metal.metallic = 0.0
	metal.roughness = 0.5
	metal.metallic_specular = 0.6
	metal.rim_enabled = true
	metal.rim = 0.18
	metal.rim_tint = 0.3
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The rings and caps a shade lighter, worn at their edges.
	var worn := metal.duplicate() as StandardMaterial3D
	worn.albedo_color = Color(0.13, 0.132, 0.14)
	worn.roughness = 0.38
	var inside := StandardMaterial3D.new()
	inside.albedo_color = Color(0.03, 0.03, 0.035)
	inside.roughness = 0.9
	inside.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cz := sc.get_center().z
	var axis := Vector3(sight.x, sight.y, cz)
	var add := func(mesh: Mesh, mat: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = at
		mi.rotation = turn
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		return mi
	# The tube: its outside and its dark inside, and rings at both ends.
	add.call(_tube(TUBE_R, TUBE_R - TUBE_WALL, TUBE_LENGTH, 28, false), metal, axis)
	add.call(_tube(TUBE_R - TUBE_WALL + 0.0004, TUBE_R - TUBE_WALL, TUBE_LENGTH, 28, true), inside, axis)
	# A lens hood a little wider at the front, and a thin ring at the back.
	add.call(_tube(TUBE_R + 0.0025, TUBE_R - 0.0005, 0.012, 28, false), worn, axis + Vector3(0, 0, -TUBE_LENGTH * 0.5 + 0.006))
	add.call(_tube(TUBE_R + 0.0015, TUBE_R - 0.0008, 0.006, 28, false), worn, axis + Vector3(0, 0, TUBE_LENGTH * 0.5 - 0.003))
	# Two thin bands round the tube's middle (the mount's rings), and the lens' coating: a faint
	# violet and green sheen at the front glass's rim, clear in its middle (a coated lens seen from
	# the side; it was an empty black hole).
	for bz: float in [-0.007, 0.007]:
		add.call(_tube(TUBE_R + 0.0012, TUBE_R - 0.0002, 0.005, 28, false), worn, axis + Vector3(0, 0, bz))
	var coat := StandardMaterial3D.new()
	coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	coat.albedo_texture = _coating_texture()
	# (Seen from the front only: from behind, aiming, it tinted the whole window.)
	coat.cull_mode = BaseMaterial3D.CULL_BACK
	var cq := QuadMesh.new()
	cq.size = Vector2.ONE * (TUBE_R - TUBE_WALL) * 2.0
	add.call(cq, coat, Vector3(axis.x, axis.y, cz - TUBE_LENGTH * 0.5 + 0.004), Vector3(0, PI, 0))
	# Turrets: elevation on top, windage on the right, each a short cylinder with a cap.
	for t: Array in [[Vector3(0, TUBE_R + 0.005, 0), Vector3.ZERO], [Vector3(TUBE_R + 0.005, 0, 0), Vector3(0, 0, PI * 0.5)]]:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.0075
		cyl.bottom_radius = 0.0075
		cyl.height = 0.012
		cyl.radial_segments = 16
		add.call(cyl, worn, axis + (t[0] as Vector3), t[1])
	# The mount: a block down to the rail and a clamp along it.
	var base_y := sc.position.y
	var under := axis.y - TUBE_R
	var mount := BoxMesh.new()
	mount.size = Vector3(0.016, maxf(under - base_y, 0.004), 0.03)
	add.call(mount, metal, Vector3(axis.x, (base_y + under) * 0.5, cz))
	var clamp := BoxMesh.new()
	clamp.size = Vector3(0.028, 0.008, 0.05)
	add.call(clamp, metal, Vector3(axis.x, base_y + 0.004, cz))
	# The glass, faintly blue, near the front.
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.5, 0.72, 0.9, 0.1)
	glass.metallic = 0.6
	glass.roughness = 0.04
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var disc := CylinderMesh.new()
	disc.top_radius = TUBE_R - TUBE_WALL
	disc.bottom_radius = TUBE_R - TUBE_WALL
	disc.height = 0.0005
	disc.radial_segments = 28
	disc.cap_bottom = false
	var lens_z := cz - TUBE_LENGTH * 0.2
	add.call(disc, glass, Vector3(axis.x, axis.y, lens_z), Vector3(PI * 0.5, 0, 0))
	# The dot on the glass, unshaded and red (the ring round it from the reticle texture).
	var rq := QuadMesh.new()
	rq.size = Vector2(0.012, 0.012)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_texture = _reticle_texture()
	rm.albedo_color = Color(1.0, 0.18, 0.12)
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	add.call(rq, rm, Vector3(axis.x, axis.y, lens_z + 0.001))
	return root


## A tube along z, `length` long round the origin, from radius `r_in` to `r_out`, its ends closed by
## rings; `inner_only`: just its inside face.
static func _tube(r_out: float, r_in: float, length: float, segs: int, inner_only: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -length * 0.5
	var z1 := length * 0.5
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		var quad := func(p: Array, n: Array) -> void:
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n[k])
				st.add_vertex(p[k])
		if inner_only:
			quad.call([d0 * r_in + Vector3(0, 0, z0), d0 * r_in + Vector3(0, 0, z1), d1 * r_in + Vector3(0, 0, z1), d1 * r_in + Vector3(0, 0, z0)], [-d0, -d0, -d1, -d1])
			continue
		quad.call([d0 * r_out + Vector3(0, 0, z0), d1 * r_out + Vector3(0, 0, z0), d1 * r_out + Vector3(0, 0, z1), d0 * r_out + Vector3(0, 0, z1)], [d0, d1, d1, d0])
		for z: float in [z0, z1]:
			var n := Vector3(0, 0, signf(z))
			quad.call([d0 * r_in + Vector3(0, 0, z), d0 * r_out + Vector3(0, 0, z), d1 * r_out + Vector3(0, 0, z), d1 * r_in + Vector3(0, 0, z)], [n, n, n, n])
	return st.commit()


static var _coating_tex: ImageTexture
## A coated lens' sheen: clear in the middle, violet turning green towards the rim, with a soft
## streak of the sky across its upper left.
static func _coating_texture() -> ImageTexture:
	if _coating_tex:
		return _coating_tex
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var q := (Vector2(x + 0.5, y + 0.5) - c) / (n * 0.5)
			var d := q.length()
			if d > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var rim := smoothstep(0.35, 1.0, d)
			var col := Color(0.42, 0.25, 0.75).lerp(Color(0.25, 0.7, 0.55), smoothstep(0.7, 1.0, d))
			var a := rim * 0.55
			# The sky's streak: a soft band from the upper left.
			var band := exp(-pow((q.x + q.y + 0.75) * 3.2, 2.0)) * (1.0 - d * 0.5)
			col = col.lerp(Color(0.85, 0.92, 1.0), clampf(band, 0.0, 1.0))
			a = maxf(a, band * 0.5)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	_coating_tex = ImageTexture.create_from_image(img)
	return _coating_tex


static var _reticle_tex: ImageTexture
## A red-dot reticle: a small dot in the middle and a thin ring (white; tinted by the material).
static func _reticle_texture() -> ImageTexture:
	if _reticle_tex:
		return _reticle_tex
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / (n * 0.5)
			var a := 0.0
			if d < 0.14:
				a = 1.0
			elif absf(d - 0.8) < 0.06:
				a = 0.85
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_reticle_tex = ImageTexture.create_from_image(img)
	return _reticle_tex


## A magnifying rifle scope along -Z centred on `axis` (in `parent` space): tube, objective bell,
## eyepiece, turrets, two rings and lenses. Shared with the third-person soldiers. Returns its root.
## The rifle scope, one mesh shared by every scoped gun (the viewmodel, the soldiers, carried and
## lying guns). 2026-12-12: it was eleven flat black parts, a plain tube up close; now anodised
## matte black with a little sheen, a sunshade lip on the objective, green-amber coated lenses that
## take the sky, knurled turret caps with a white index mark, a ribbed magnification ring, a parallax
## knob on the left, a rubber eyecup, and rings with their screws. Built once with SurfaceTool, four
## materials in one MeshInstance3D (it was eleven nodes for each soldier's rifle).
static func build_scope(parent: Node3D, axis: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = axis
	parent.add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = scope_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


static var _scope_mesh: ArrayMesh


static func scope_mesh() -> ArrayMesh:
	if _scope_mesh:
		return _scope_mesh
	var body := StandardMaterial3D.new()
	body.albedo_color = Color("17181a")
	body.metallic = 0.35
	body.roughness = 0.42
	body.clearcoat_enabled = true
	body.clearcoat = 0.25
	body.clearcoat_roughness = 0.5
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("101010")
	rubber.roughness = 0.92
	var lens := StandardMaterial3D.new()
	# Multi-coated glass: dark, mirror-smooth, tinted so the sky comes back green and amber.
	# (Less of a mirror since Dec 25: under the phone's open sky it was a flat teal disc.)
	lens.albedo_color = Color(0.035, 0.05, 0.075)
	lens.metallic = 0.2
	lens.metallic_specular = 0.7
	lens.roughness = 0.12
	lens.emission_enabled = true
	lens.emission = Color(0.02, 0.05, 0.035)
	lens.rim_enabled = true
	lens.rim = 0.6
	lens.rim_tint = 0.9
	var mark := StandardMaterial3D.new()
	mark.albedo_color = Color(0.86, 0.85, 0.8)
	mark.roughness = 0.6
	var parts := {body: [], rubber: [], lens: [], mark: []}
	# A turned part along the scope's axis (z, the eyepiece towards +z).
	var turned := func(mat: Material, r_front: float, r_back: float, length: float, z: float, sides := 32) -> void:
		var c := CylinderMesh.new()
		c.top_radius = r_front
		c.bottom_radius = r_back
		c.height = length
		c.radial_segments = sides
		c.rings = 1
		parts[mat].append([c, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, z))])
	var piece := func(mat: Material, m: Mesh, xf: Transform3D) -> void:
		parts[mat].append([m, xf])
	# Ridges round a ring: `count` thin bars standing out of a cylinder of radius `r`, `length` long,
	# along `along` (the ring's axis) through `centre`.
	var ridges := func(mat: Material, centre: Vector3, along: Basis, r: float, length: float, count: int, depth: float) -> void:
		var bar := BoxMesh.new()
		bar.size = Vector3(depth, TAU * r / count * 0.45, length)
		for i in count:
			var ang := TAU * i / count
			var local := Basis(Vector3.BACK, ang)
			parts[mat].append([bar, Transform3D(along * local, centre + along * (local * Vector3(r, 0, 0)))])
	var half := SCOPE_LENGTH * 0.5
	# The main tube.
	turned.call(body, 0.0155, 0.0155, SCOPE_LENGTH * 0.62, 0.0)
	# Objective: bell, its barrel, a thin sunshade lip, and the lens on its face inside the lip's rim.
	turned.call(body, 0.025, 0.0155, 0.05, -half + 0.05)
	turned.call(body, 0.025, 0.025, 0.026, -half + 0.017)
	turned.call(body, 0.0262, 0.0262, 0.006, -half + 0.001)
	turned.call(lens, 0.0232, 0.0232, 0.001, -half - 0.0026)
	# Eyepiece: the magnification ring with its ribs and a raised throw lever, the ocular housing,
	# a rubber eyecup, the eye lens.
	turned.call(body, 0.0172, 0.0172, 0.02, half - 0.095)
	ridges.call(body, Vector3(0, 0, half - 0.095), Basis(), 0.0172, 0.018, 24, 0.0016)
	var lever := BoxMesh.new()
	lever.size = Vector3(0.004, 0.006, 0.012)
	piece.call(body, lever, Transform3D(Basis(Vector3.BACK, -0.5), Vector3(0.008, 0.019, half - 0.095)))
	turned.call(body, 0.019, 0.0155, 0.03, half - 0.07)
	turned.call(body, 0.02, 0.019, 0.03, half - 0.04)
	turned.call(rubber, 0.0205, 0.0205, 0.012, half - 0.019)
	turned.call(rubber, 0.0215, 0.0205, 0.008, half - 0.009)
	turned.call(lens, 0.0178, 0.0178, 0.001, half - 0.0044)
	# The saddle in the middle, and its turrets: elevation on top, windage on the right, parallax on
	# the left; each a base, a knurled cap and a white index line.
	turned.call(body, 0.019, 0.019, 0.036, -0.005)
	for t: Array in [[Basis(), Vector3(0, 0.021, -0.005)], [Basis(Vector3.BACK, -PI * 0.5), Vector3(0.021, 0, -0.005)], [Basis(Vector3.BACK, PI * 0.5), Vector3(-0.021, 0, -0.005)]]:
		var bs: Basis = t[0]
		var at: Vector3 = t[1]
		var up := bs * Vector3.UP
		var base := CylinderMesh.new()
		base.top_radius = 0.0095
		base.bottom_radius = 0.0105
		base.height = 0.008
		base.radial_segments = 24
		piece.call(body, base, Transform3D(bs, at))
		var cap := CylinderMesh.new()
		cap.top_radius = 0.0118
		cap.bottom_radius = 0.0118
		cap.height = 0.014
		cap.radial_segments = 24
		piece.call(body, cap, Transform3D(bs, at + up * 0.011))
		ridges.call(body, at + up * 0.011, bs * Basis(Vector3.RIGHT, PI * 0.5), 0.0118, 0.012, 20, 0.0014)
		var line := BoxMesh.new()
		line.size = Vector3(0.0012, 0.0008, 0.007)
		piece.call(mark, line, Transform3D(bs, at + up * 0.0182 + bs * Vector3(0, 0, 0.0045)))
	# Rings round the tube, split at the sides, a screw head each side of the top cap.
	for z: float in [-0.07, 0.06]:
		turned.call(body, 0.0185, 0.0185, 0.014, z, 24)
		var foot := BoxMesh.new()
		foot.size = Vector3(0.022, 0.016, 0.014)
		piece.call(body, foot, Transform3D(Basis(), Vector3(0, -0.022, z)))
		for sx: float in [-1.0, 1.0]:
			var screw := CylinderMesh.new()
			screw.top_radius = 0.0022
			screw.bottom_radius = 0.0022
			screw.height = 0.003
			screw.radial_segments = 8
			piece.call(body, screw, Transform3D(Basis(Vector3.BACK, sx * -PI * 0.5), Vector3(sx * 0.0195, 0.004, z)))
	_scope_mesh = ArrayMesh.new()
	for mat: Material in parts:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p: Array in parts[mat]:
			var m: Mesh = p[0]
			st.append_from(m, 0, p[1])
		st.set_material(mat)
		st.commit(_scope_mesh)
	return _scope_mesh


## The flash's light on the weapon and the hands, added over them while it shows (real lights stall
## this GPU, see _lit). Warm and strong on what is near the muzzle and faces it, little on the grip
## and the stock; until Dec 17 one flat orange wash over every part alike, the stock as lit as the
## barrel. MUZZLE_GLOW is set to the muzzle's point each shot.
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform vec3 muzzle;
uniform float strength = 1.0;
void fragment() {
	vec3 at = (VIEW_MATRIX * vec4(muzzle, 1.0)).xyz;
	vec3 to = at - VERTEX;
	float d = length(to);
	float facing = 0.35 + 0.65 * max(dot(NORMAL, to / max(d, 0.001)), 0.0);
	float k = strength * (0.05 + 0.85 * exp(-d * 4.5) * facing);
	ALBEDO = vec3(1.0, 0.56, 0.22);
	ALPHA = clamp(k, 0.0, 1.0);
}
"""


static func _glow_material() -> ShaderMaterial:
	if _glow == null:
		var sh := Shader.new()
		sh.code = GLOW_SHADER
		_glow = ShaderMaterial.new()
		_glow.shader = sh
	return _glow


func _build_flash() -> void:
	_flash = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.26, 0.26)
	_flash.mesh = q
	_flash.material_override = RangeFx.flash_material()
	_flash.position = _muzzle + Vector3(0, 0, -0.06)
	_flash.visible = false
	add_child(_flash)
	# Seen from behind and beside the barrel (as the shooter does), a flash is flames thrown forward
	# out of the muzzle, not only a star: two long quads along the barrel, crossed, turning with
	# the star (the owner's console clips).
	var side := StandardMaterial3D.new()
	side.albedo_texture = _flame_texture()
	side.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	side.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	side.cull_mode = BaseMaterial3D.CULL_DISABLED
	# (Laid over like the burst, RangeFx.flash_material: added, seen edge on they were a white streak.)
	side.albedo_color = Color(1.15, 0.95, 0.8)
	for k in 2:
		var f := MeshInstance3D.new()
		var fq := QuadMesh.new()
		fq.size = Vector2(FLAME_WIDTH, FLAME_LENGTH)
		f.mesh = fq
		f.material_override = side
		# Along the barrel: the quad's length (its Y) turned onto -Z, its middle ahead of the muzzle.
		f.rotation = Vector3(-PI * 0.5, 0.0, PI * 0.5 * k)
		f.position = Vector3(0.0, 0.0, -FLAME_LENGTH * 0.5 + 0.06)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.layers |= VIEWMODEL_LAYER
		_flash.add_child(f)
	# The air lit round the muzzle: a soft light laid over what is behind it. Aimed, the flash itself
	# is behind the sight's foot, and the shot showed only as the weapon's small push back.
	_glare = MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2.ONE * GLARE_SIZE
	_glare.mesh = gq
	_glare_mat = RangeFx.glare_material().duplicate()
	_glare_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glare.material_override = _glare_mat
	_glare.visible = false
	add_child(_glare)
	_smoke = muzzle_smoke()
	add_child(_smoke)


## The glare round the muzzle: across (m), and how strong at the hip and aimed.
const GLARE_SIZE := 0.5
const GLARE_HIP := 0.14
const GLARE_AIMED := 0.26
var _glare: MeshInstance3D
var _glare_mat: StandardMaterial3D


## The flames' length and width along the barrel (metres, at the flash's scale 1).
const FLAME_LENGTH := 0.42
const FLAME_WIDTH := 0.2
## Smoke drifting off the muzzle after shots: seconds it is made for after each shot.
const SMOKE_AFTER := 0.18
var _smoke: CPUParticles3D
var _smoke_t := 0.0


## Phones: the muzzle's smoke as a few plain puffs, each a quad with its own material whose
## colour and fade are set on the material (made when the particles came out as a black ball there:
## unlit and off the weapon's layer they were black still. What was black was the particles not
## born yet, drawn at full size: see muzzle_smoke). One puff a shot, PUFFS at most in the air: it
## drifts on and up from the muzzle, grows and fades over PUFF_LIFE. `--wow-puffs` tries them on
## any machine.
const PUFFS := 4
const PUFF_LIFE := 0.9
const PUFF_ALPHA := 0.32
var _puffs: Array = []
var _puff_next := 0


func _puffs_on() -> bool:
	# (The autoload looked up, not named: tests compile this script before the autoloads exist.)
	var state: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	return OS.has_feature("mobile") or (state != null and (state.get("cli") as Dictionary).has("puffs"))


## How big (metres across) and how faint (0 .. 1 of PUFF_ALPHA) a puff is at `age` seconds:
## it swells from a hand's width and is gone by PUFF_LIFE.
static func puff_look(age: float) -> Vector2:
	var k := clampf(age / PUFF_LIFE, 0.0, 1.0)
	return Vector2(lerpf(0.05, 0.22, sqrt(k)), (1.0 - k) * (1.0 - k) * smoothstep(0.0, 0.08, k))


## A puff's own material (its colour and fade are set on it as it ages). Its size is set on its
## node as it swells, and reaches the picture only because the material keeps it: until Nov 27
## every puff was drawn at the quad's full metre, a faint grey veil over the middle of the screen
## after each shot (PUFF_ALPHA was 0.2 then, set for that veil).
static func puff_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = WarDressing._soft_texture()
	mat.albedo_color = Color(0.72, 0.71, 0.69, 0.0)
	return mat


func _muzzle_puff() -> void:
	if not _puffs_on() or not is_inside_tree():
		return
	if _puffs.is_empty():
		for i in PUFFS:
			var m := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2.ONE
			var mat := puff_material()
			q.material = mat
			m.mesh = q
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.top_level = true
			m.visible = false
			add_child(m)
			_puffs.append({"node": m, "mat": mat, "age": PUFF_LIFE, "vel": Vector3.ZERO})
	var p: Dictionary = _puffs[_puff_next]
	_puff_next = (_puff_next + 1) % PUFFS
	var out := _root.global_transform
	p["age"] = 0.0
	# On along the barrel a little, and up: the next shot's puff starts clear of it.
	p["vel"] = out.basis * Vector3(randf_range(-0.05, 0.05), 0.18, -0.35)
	(p["node"] as MeshInstance3D).global_position = out * (_muzzle + Vector3(0, 0, -0.05))
	(p["node"] as MeshInstance3D).visible = true


func _step_puffs(dt: float) -> void:
	for p: Dictionary in _puffs:
		if p["age"] >= PUFF_LIFE:
			continue
		p["age"] += dt
		var m: MeshInstance3D = p["node"]
		if p["age"] >= PUFF_LIFE:
			m.visible = false
			continue
		var look := puff_look(p["age"])
		p["vel"] = (p["vel"] as Vector3) * exp(-2.5 * dt)
		m.global_position += (p["vel"] as Vector3) * dt
		m.scale = Vector3.ONE * look.x
		(p["mat"] as StandardMaterial3D).albedo_color.a = PUFF_ALPHA * look.y


## A flame thrown forward: bright and narrow at the muzzle (the texture's bottom), flaring and
## breaking up towards its tip, ragged at the edges.
static func _flame_texture() -> Texture2D:
	var img := Image.create(32, 96, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.12
	for y in 96:
		var along := 1.0 - float(y) / 95.0  # 0 at the muzzle (bottom), 1 at the tip
		var width := lerpf(0.25, 0.9, sqrt(along)) * (1.0 - along * 0.35)
		for x in 32:
			var across := absf((x - 15.5) / 15.5)
			var ragged := 0.75 + 0.35 * n.get_noise_2d(x, y * 0.6)
			var v := clampf((width * ragged - across) * 3.0, 0.0, 1.0) * pow(1.0 - along, 1.3)
			img.set_pixel(x, y, Color(1.0, 0.55 + 0.4 * v, 0.15 + 0.6 * v * v, v))
	return ImageTexture.create_from_image(img)


## Grey smoke at the muzzle, left behind in the air as the weapon moves, rising and spreading.
static func muzzle_smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 40
	p.lifetime = 1.6
	p.local_coords = false
	p.direction = Vector3(0.0, 0.3, -1.0)
	p.spread = 25.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.45
	p.gravity = Vector3(0.0, 0.18, 0.0)
	p.damping_min = 0.6
	p.damping_max = 1.0
	# A wisp: each puff a few centimetres at the muzzle, swelling to a hand or two across as it
	# thins (its size reaches the picture since Nov 27: before, every puff was the quad's 9 cm
	# from birth to end).
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var grow := Curve.new()
	# (A curve holds values up to its max_value, 1 unless raised: the 1.6 set here before was 1.)
	grow.max_value = 3.0
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(0.35, 1.1))
	grow.add_point(Vector2(1.0, 2.2))
	p.scale_amount_curve = grow
	var g := Gradient.new()
	g.set_color(0, Color(0.7, 0.69, 0.67, 0.0))
	g.add_point(0.08, Color(0.64, 0.63, 0.61, 0.42))
	g.add_point(0.45, Color(0.7, 0.69, 0.67, 0.22))
	g.set_color(g.get_point_count() - 1, Color(0.8, 0.79, 0.77, 0.0))
	p.color_ramp = g
	p.mesh = WarDressing._quad(0.1, WarDressing._soft_texture(), false)
	var mat := p.mesh.material as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	# A particle's size must reach its billboard (it is lost unless the material keeps it). Lost,
	# every particle was drawn at the quad's size, and so were the ones not born yet: they have no
	# size and the default colour, opaque black, and stood at the emitter as a black ball. After a
	# shot's 0.18 s of smoke most of them are unborn: the black ball at the muzzle after every
	# shot, lit or not, on the weapon's layer or off it (found Nov 27, tools/smoke_shot.gd).
	mat.billboard_keep_scale = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers |= VIEWMODEL_LAYER
	return p


## The arms at the shoulders, with two-bone IK from shoulder to hand onto the rifle.
func _build_arms() -> void:
	_arms = (load(ARMS_SCENE) as PackedScene).instantiate()
	add_child(_arms)
	_arms.rotation.y = PI
	# The gloves and the sleeves apart, for the sleeves in the outfit's colour (ArmSleeves).
	for mi: MeshInstance3D in _arms.find_children("*", "MeshInstance3D", true, false):
		mi.mesh = ArmSleeves.split(mi.mesh)
		_arm_meshes.append(mi)
		ArmSleeves.dress(mi, {})
	var skel: Skeleton3D = _arms.find_children("*", "Skeleton3D", true, false)[0]
	# The left shoulder (for within_reach).
	_skel = skel
	_left_shoulder_bone = skel.find_bone("arm.L_01")
	_right_target = Marker3D.new()
	# The hand targets and the flash belong to the view, not to a weapon: every weapon root sits
	# at the view's origin, so their places are the same in both (and the IK keeps its paths).
	add_child(_right_target)
	_left_target = Marker3D.new()
	add_child(_left_target)
	# The grenade in the left hand while cooking (one of each kind, the one held shown).
	_held_grenades = {}
	for kind in ["frag", "smoke", "flash"]:
		var g := Node3D.new()
		g.visible = false
		_left_target.add_child(g)
		GrenadeModel.build_kind(g, kind).position = GRENADE_IN_HAND
		_held_grenades[kind] = g
	var right_pole := Marker3D.new()
	right_pole.position = Vector3(0.45, -0.55, 0.1)
	add_child(right_pole)
	var left_pole := Marker3D.new()
	left_pole.position = Vector3(-0.45, -0.55, -0.1)
	add_child(left_pole)
	var ik := TwoBoneIK3D.new()
	skel.add_child(ik)
	ik.setting_count = 2
	ik.set_root_bone_name(0, "arm.R_021")
	ik.set_middle_bone_name(0, "elbow.R_022")
	ik.set_end_bone_name(0, "hand.R_024")
	ik.set_target_node(0, ik.get_path_to(_right_target))
	ik.set_pole_node(0, ik.get_path_to(right_pole))
	ik.set_root_bone_name(1, "arm.L_01")
	ik.set_middle_bone_name(1, "elbow.L_02")
	ik.set_end_bone_name(1, "hand.L_04")
	ik.set_target_node(1, ik.get_path_to(_left_target))
	ik.set_pole_node(1, ik.get_path_to(left_pole))
	# The hands are turned by the kit in use (see _use); then the fingers curl.
	var grip := GripPose.new()
	skel.add_child(grip)
	_grip_pose = grip
	var fingers := func(side: String, ids: Array) -> PackedStringArray:
		var out := PackedStringArray()
		var names := ["pink1", "pink2", "pink3", "ring1", "ring2", "ring3", "middle1", "middle2", "middle3", "point1", "point2", "point3"]
		for k in names.size():
			out.append("%s.%s_%s" % [names[k], side, ids[k]])
		return out
	grip.add_hand(skel, "hand.R_024", fingers.call("R", ["026", "027", "028", "029", "030", "031", "032", "033", "034", "035", "036", "037"]),
		PackedStringArray(["thumb1.R_038", "thumb2.R_039", "thumb3.R_040"]), _right_target, FINGER_CURL, THUMB_CURL)
	grip.add_hand(skel, "hand.L_04", fingers.call("L", ["06", "07", "08", "09", "010", "011", "012", "013", "014", "015", "016", "017"]),
		PackedStringArray(["thumb1.L_018", "thumb2.L_019", "thumb3.L_020"]), _left_target, FINGER_CURL, THUMB_CURL)


## The shotgun's holds from its model's points (`sight`: the back of its receiver's top on the
## bead's line; `bead`: the top of its bead). Aimed ("ads", "eye", "tilt"): the bead on the line of
## sight, the eye SHOTGUN_SIGHT_DISTANCE behind the receiver's back and SHOTGUN_EYE_RISE above the
## bead's line there: update_pose turns the nose about the point "eye" ahead (the bead) by "tilt",
## here negative, the nose up. At the hip ("hip"): from the receiver's back at SIGHT_DISTANCE.
static func shotgun_poses(sight: Vector3, bead: Vector3) -> Dictionary:
	var along := sight.z - bead.z
	var eye := SHOTGUN_SIGHT_DISTANCE + along
	return {"ads": Vector3(0.0, 0.0, -eye) - bead, "eye": eye, "tilt": -SHOTGUN_EYE_RISE / along,
		"hip": Vector3(0.0, 0.0, -SIGHT_DISTANCE) - sight + SHOTGUN_HIP_OFFSET}


func _build_shotgun() -> void:
	var g := ShotgunModel.build(_root)
	_muzzle = g["muzzle"]
	var poses := shotgun_poses(g["sight"], g["bead"])
	_ads_eye = poses["eye"]
	_ads_tilt = poses["tilt"]
	_ads_pose = poses["ads"]
	_hip_pose = poses["hip"]
	var grip: Vector3 = g["grip"]
	# A little low on the grip so the hand stays under the line of sight.
	_grip = grip + Vector3(0.03, -0.005, 0.075)
	_fore = (g["fore"] as Vector3) + Vector3(-0.035, -0.04, 0.03)
	# At the hip as the other long guns since Dec 11: by its grip at CLASSIC_GRIP_AT, turned in and
	# canted, both hands in the picture (it was at its sight plus SHOTGUN_HIP_OFFSET, the right hand
	# under the picture's edge).
	_hip_pose = classic_hip(_grip) + SHOTGUN_HIP_DROP
	_pump = g["pump"]
	_pump_rest = _pump.position
	_port = Vector3(0.024, 0.008, 0.03)
	_case_kind = "shell"
	_stock = g["stock"]
	_mag = g["shell"]
	_mag_rest = _root.global_transform.affine_inverse() * _mag.global_transform
	_mag_centre = _mag_rest.origin


## A weapon of the Classic Weapons Pack (ClassicGun) in the hands, placed by its own bones: the
## muzzle (FX_FIRE), the front sight (IRONSIGHT), the magazine and the trigger. Iron sights are
## looked along from REAR_SIGHT behind the front post; `scoped`, a magnifying scope sits on its
## scope mount (ATTACH_SCOPE) instead.
const REAR_SIGHT := 0.38
const PISTOL_REAR_SIGHT := 0.15
## A long gun is drawn at most this long, so the arms reach its handguard (the carbine is 0.84).
const LONG_GUN_MAX := 0.9
func _build_classic(name: String, scoped := false, pistol := false) -> void:
	var holder := Node3D.new()
	_root.add_child(holder)
	# Its muzzle along +Z; ours along -Z.
	holder.rotation.y = PI
	var gun := ClassicGun.instantiate(name)
	holder.add_child(gun)
	# (Not the machine gun, from another maker, its light grey steel lifted in ClassicGun.)
	if not ClassicGun.GLB.has(name):
		_root.set_meta("pack", true)
	var length := ClassicGun.length(gun)
	if not pistol and length > LONG_GUN_MAX:
		holder.scale = Vector3.ONE * (LONG_GUN_MAX / length)
	var at := func(bone: String) -> Vector3:
		var t: Variant = ClassicGun.bone_at(gun, bone, _root)
		return (t as Transform3D).origin if t != null else Vector3.ZERO
	var front: Vector3 = at.call("IRONSIGHT")
	var mag: Vector3 = at.call(ClassicGun.mag_bone(gun))
	var trigger: Vector3 = at.call("TRIGGER")
	_muzzle = at.call("FX_FIRE")
	var sight := Vector3(0.0, front.y, front.z + (PISTOL_REAR_SIGHT if pistol else REAR_SIGHT) * holder.scale.z)
	if scoped:
		var axis: Vector3 = at.call("ATTACH_SCOPE") + Vector3(0.0, 0.04, 0.0)
		build_scope(_root, axis)
		sight = axis + Vector3(0.0, 0.0, SCOPE_LENGTH * 0.5 + 0.06)
	_ads_tilt = 0.0
	_ads_eye = PISTOL_SIGHT_DISTANCE if pistol else SIGHT_DISTANCE
	if open_sights and not scoped and not pistol:
		# The carbine's open sight on its scope mount too (Dec 25). Along their iron sights the eye was
		# 13 cm behind the rear notch, over the middle of the receiver: aimed, an AK's cover filled the
		# lower half of the picture, cut open by the near plane, and an MP5 was a black wedge.
		var on := Node3D.new()
		on.name = "OpenSight"
		_root.add_child(on)
		on.position = (at.call("ATTACH_SCOPE") as Vector3) + Vector3(0.0, OPEN_RISE - OPEN_SUNK, 0.0)
		_fill_open_sight(on)
		sight = on.position
		_ads_tilt = HOLO_TILT
		_ads_eye = OPEN_EYE
		_ads_sight = build_reticle(_root, sight + Vector3(0.0, 0.0, 0.0005))
		(_ads_sight.get("mesh") as QuadMesh).size = Vector2.ONE * OPEN_RETICLE
	if pistol:
		_ads_pose = Vector3(0.0, 0.0, -PISTOL_SIGHT_DISTANCE) - sight
		var hands := pistol_hands(mag, trigger)
		_grip = hands[0]
		_fore = hands[1]
		_hip_pose = pistol_hip(_grip)
		_case_kind = "pistol"
	else:
		_ads_pose = Vector3(0.0, 0.0, -_ads_eye) - sight
		# Behind and below the trigger; the left hand under the handguard, between the magazine
		# and the muzzle.
		_grip = trigger + Vector3(0.03, -0.045, 0.075)
		_fore = Vector3(-0.035, _muzzle.y - 0.075, lerpf(mag.z, _muzzle.z, 0.3) + 0.03)
		_hip_pose = classic_hip(_grip)
		_case_kind = "rifle"
	_mag = ClassicGun.mag_driver(gun)
	_mag_rest = _root.global_transform.affine_inverse() * _mag.global_transform
	_mag_centre = mag
	_port = Vector3(0.016, front.y - 0.03, mag.z - 0.06)


## A long gun from the pack at the hip (its middle, eye space): its grip's wrist place `grip` (its
## own frame) at CLASSIC_GRIP_AT, the weapon turned CLASSIC_HIP_ROT.
static func classic_hip(grip: Vector3) -> Vector3:
	return CLASSIC_GRIP_AT - Basis.from_euler(CLASSIC_HIP_ROT) * grip


## Where the wrists go on a pack pistol, from its magazine's and its trigger's places: [the right
## wrist, the left]. A pistol's grip is its magazine's well: the right wrist behind its top, the
## left lower (low on it: higher, the hands came up over the sights). A machine pistol's magazine
## stands ahead of its trigger (MAG_AHEAD) and its grip is behind it: the right wrist behind the
## grip, as far behind and under the trigger as a pistol's, the left hand round the magazine. (The
## right hand was put on the machine pistol's magazine as on a pistol's grip, the grip behind it
## bare.)
static func pistol_hands(mag: Vector3, trigger: Vector3) -> Array[Vector3]:
	if mag.z < trigger.z - MAG_AHEAD:
		return [trigger + Vector3(0.02, -0.061, 0.113), mag + Vector3(-0.06, -0.03, 0.045)]
	return [mag + Vector3(0.02, -0.035, 0.07), mag + Vector3(-0.045, -0.065, 0.05)]


## A pistol's place at the hip from the right wrist's place on it (`grip`): the wrist at
## PISTOL_HIP_WRIST before the eye, the pistol turned as PISTOL_HIP_ROT.
static func pistol_hip(grip: Vector3) -> Vector3:
	return PISTOL_HIP_WRIST - Basis.from_euler(PISTOL_HIP_ROT) * grip


func _build_pistol() -> void:
	var p := PistolModel.build(_root)
	_muzzle = p["muzzle"]
	var sight: Vector3 = p["sight"]
	_ads_eye = PISTOL_SIGHT_DISTANCE
	_ads_pose = Vector3(0.0, 0.0, -PISTOL_SIGHT_DISTANCE) - sight
	var g: Vector3 = p["grip"]
	# Wrists: the right one behind the top of the grip, the left lower and to the left.
	_grip = g + Vector3(0.02, 0.02, 0.085)
	_fore = g + Vector3(-0.045, -0.01, 0.06)
	_hip_pose = pistol_hip(_grip)
	_mag = p["mag"]
	_mag_rest = _root.global_transform.affine_inverse() * _mag.global_transform
	_mag_centre = _mag_rest.origin
	# The slide's port, on the right just ahead of the rear sight.
	_port = sight + Vector3(0.012, -0.012, -0.045)
	_case_kind = "pistol"


## The arms' meshes (split by ArmSleeves) and the outfit their sleeves are in.
var _arm_meshes: Array[MeshInstance3D] = []
var _sleeves := {}
func set_outfit(o: Dictionary) -> void:
	_sleeves = o
	for mi in _arm_meshes:
		ArmSleeves.dress(mi, o)


## The weapon's paint (Outfits "gun", GunPaint) on every kit's gun, those made later too.
var paint := "default"
func set_paint(p: String) -> void:
	paint = p
	for kit: Dictionary in _kits:
		GunPaint.apply(kit["root"], paint)


## The meshes under `node`: the rifle and arms would shadow the view, so they cast none; and on their
## own layer too (still seen by the camera), for the fill light.
func _dress(node: Node) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).layers |= VIEWMODEL_LAYER
	# The guns' maps toned for the eye (the arms' are ArmSleeves' own).
	if node == self:
		for kit: Dictionary in _kits:
			_finish(kit["root"])
	else:
		_finish(node)


func _finish(root: Node) -> void:
	WeaponFinish.apply(root, WeaponFinish.PACK_TONE if root.has_meta("pack") else WeaponFinish.TONE)


## The kit of weapon `index` (`data`): the four built-in ones are kits 0-3; one from the owner's
## list uses its model's, made now if it is the first.
func _kit_index(index: int, data: WeaponData) -> int:
	if index < 4 or data == null or data.model == "":
		return index
	var key := data.model + ("|scope" if data.scope else "")
	if _model_kits.has(key):
		return _model_kits[key]
	if data.model == "carbine":
		return 2 if data.scope else 0
	var keep := {"root": _root, "muzzle": _muzzle, "hip_sight": _hip_sight, "ads_sight": _ads_sight}
	_hip_sight = null
	_ads_sight = null
	_root = Node3D.new()
	add_child(_root)
	var pistol := data.category == "pistol"
	_build_classic(data.model, data.scope, pistol)
	var keep_shoulders := _shoulders
	_shoulders = SHOULDERS if pistol else SHOULDERS + LONG_GUN_LEAN * 0.5
	# (Its own shoulders at the hip: not the lean of the weapon in the hands as it is made.)
	var keep_lean := _hip_lean
	# (A long gun's shoulders at the hip as the marksman rifle's: they lean in half as far aimed.)
	_hip_lean = Vector3.ZERO if pistol else CLASSIC_HIP_LEAN + LONG_GUN_LEAN * 0.5
	if pistol:
		_kits.append(_kit(Vector3(-0.3, -0.55, -0.78), Vector3(-1.0, 0.0, 0.25), Vector3(0.75, -0.3, -0.6), Vector3(0.0, -1.0, 0.2), PISTOL_HIP_ROT))
	else:
		_kits.append(_kit(Vector3(-0.35, -0.5, -0.8), Vector3(-1.0, 0.0, 0.3), Vector3(0.55, 0.45, -0.7), Vector3(0.0, -1.0, 0.0), CLASSIC_HIP_ROT))
	_dress(_root)
	GunPaint.apply(_root, paint)
	_root.visible = false
	_root = keep["root"]
	_muzzle = keep["muzzle"]
	_hip_sight = keep["hip_sight"]
	_ads_sight = keep["ads_sight"]
	_shoulders = keep_shoulders
	_hip_lean = keep_lean
	_model_kits[key] = _kits.size() - 1
	return _kits.size() - 1


## The weapon's own sight at the hip, ours (clear glass) from SIGHT_SWAP of the way to the eye; a
## holographic sight's ring alone (no hip sight to swap) comes up as the eye comes to its window.
func show_sight(ads: float) -> void:
	if _ads_sight and _hip_sight:
		_ads_sight.visible = ads >= SIGHT_SWAP
		_hip_sight.visible = ads < SIGHT_SWAP
	elif _ads_sight is MeshInstance3D:
		var seen := reticle_seen(ads)
		_ads_sight.visible = seen > 0.0
		var mat := (_ads_sight as MeshInstance3D).material_override as StandardMaterial3D
		if mat:
			mat.albedo_color.a = seen


## How much of a holographic sight's ring shows at `ads` of the way to the eye (0 to 1): none at
## the hip, all of it aimed.
static func reticle_seen(ads: float) -> float:
	return smoothstep(RETICLE_FROM, 1.0, ads)


## Everything that differs per weapon, captured after its _build_*: the root, poses, hand places
## and hand orientations (fingers and x directions, as _hand_basis).
func _kit(right_fingers: Vector3, right_x: Vector3, left_fingers: Vector3, left_x: Vector3, hip_rot: Vector3) -> Dictionary:
	return {"root": _root, "muzzle": _muzzle, "ads": _ads_pose, "hip": _hip_pose, "grip": _grip, "fore": _fore,
		"mag": _mag, "mag_rest": _mag_rest, "mag_centre": _mag_centre, "hip_rot": hip_rot, "pump": _pump, "pump_rest": _pump_rest,
		"right": _hand_basis(right_fingers, right_x), "left": _hand_basis(left_fingers, left_x),
		"port": _port, "case": _case_kind, "tilt": _ads_tilt, "eye": _ads_eye, "hip_sight": _hip_sight, "ads_sight": _ads_sight,
		"handle": _handle_spot(), "shoulders": _shoulders, "hip_lean": _hip_lean}


## The charging handle, from the magazine's centre: a rifle's at the back of the receiver's top,
## behind the magwell; a pistol's slide just above the grip, at its back.
func _handle_spot() -> Vector3:
	if _case_kind == "pistol":
		return _mag_centre + Vector3(-0.01, 0.1, 0.05)
	return _mag_centre + Vector3(-0.02, 0.12, 0.16)


## Shows `mods` (Attachments) on the weapon in the hands (AttachmentModel): the can or the brake on
## its muzzle (the flash and the tracers then start at their end), the grip under the handguard,
## the longer magazine. Called when the weapon or its attachments change.
func fit_attachments(mods: int) -> void:
	_fitted = mods
	var bare: Vector3 = _kits[_slot]["muzzle"] if _slot < _kits.size() else _muzzle
	var fore: Vector3 = _kits[_slot]["fore"] if _slot < _kits.size() else _fore
	var points := {"muzzle": bare}
	# (No grip on a pistol, nor a second one on the rifle with its own; a pump gun's tube
	# magazine is not lengthened. A pistol's can is a smaller one.)
	if _case_kind != "pistol" and not _root.has_meta("own_grip"):
		points["fore"] = fore
	if _pump == null:
		points["mag"] = _mag
	AttachmentModel.fit(_root, mods, points, PISTOL_CAN if _case_kind == "pistol" else 1.0)
	_dress(_root)
	_muzzle = bare + Vector3(0, 0, -AttachmentModel.muzzle_reach(mods, PISTOL_CAN if _case_kind == "pistol" else 1.0))
	_flash.position = _muzzle + Vector3(0, 0, -0.06)
	# A vertical grip: the left hand comes down onto it.
	_fore = fore + (GRIP_HAND if points.has("fore") and mods & Attachments.GRIP else Vector3.ZERO)


## Puts weapon `slot` in the hands: shows its model and moves the hands and the flash onto it.
func _use(slot: int) -> void:
	_slot = clampi(slot, 0, _kits.size() - 1)
	_shell_hold = 0.0
	var k := _kits[_slot]
	for i in _kits.size():
		(_kits[i]["root"] as Node3D).visible = i == _slot
	_root = k["root"]
	_muzzle = k["muzzle"]
	_ads_pose = k["ads"]
	_hip_pose = k["hip"]
	_ads_tilt = k["tilt"]
	_ads_eye = k.get("eye", SIGHT_DISTANCE)
	_grip = k["grip"]
	_fore = k["fore"]
	_mag = k["mag"]
	_mag_rest = k["mag_rest"]
	_mag_centre = k["mag_centre"]
	_hip_rot = k["hip_rot"]
	_pump = k["pump"]
	_pump_rest = k["pump_rest"]
	_port = k["port"]
	_case_kind = k["case"]
	_hip_sight = k.get("hip_sight")
	_ads_sight = k.get("ads_sight")
	_handle = k.get("handle", _mag_centre)
	_shoulders = k.get("shoulders", SHOULDERS)
	_hip_lean = k.get("hip_lean", Vector3.ZERO)
	_flash.position = _muzzle + Vector3(0, 0, -0.06)
	_right_target.transform = Transform3D(k["right"], _grip)
	_right_rest_t = _right_target.transform
	_left_target.transform = Transform3D(k["left"], _fore)
	_left_rest = k["left"]
	_left_rest_kept = true
	# The flash glow is drawn over the meshes of the weapon in the hands.
	for m in _lit:
		m.material_overlay = null
	_lit.clear()
	_lit_on = false


## Target orientation for a hand: +Y along the fingers, +X the bone's local +X direction.
func _hand_basis(fingers_dir: Vector3, x_dir: Vector3) -> Basis:
	var y := fingers_dir.normalized()
	var x := (x_dir - y * x_dir.dot(y)).normalized()
	return Basis(x, y, x.cross(y))
