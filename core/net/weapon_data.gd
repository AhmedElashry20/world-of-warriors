class_name WeaponData
extends Resource
## Tunables for one firearm. Gameplay numbers (damage, rate, spread, recoil) are read by the
## server and by client prediction alike; presentation numbers (kick, FOV) only by the client.
## Angles are in degrees here and converted where used.

@export var id := "rifle"
@export var name_key := "weapon.rifle"
## From the owner's weapon list (WeaponCatalog): its category, the level that opens it, the model
## it is drawn with (ClassicGun's name, "carbine", "Shotgun"; "" the built-in weapon's own), and
## the icon it shows (a built-in weapon's id; "" its own id).
@export var category := ""
@export var unlock_level := 1
@export var model := ""
@export var icon := ""

@export_group("Damage")
@export var damage := 25.0
@export var headshot_multiplier := 2.0
## A hit on the legs (below the hips; Hitscan's "legs") does this share (as PUBG's and Call of
## Duty's limb damage).
@export var leg_multiplier := 0.75
## Full damage up to falloff_start, then linear down to min_damage_factor at falloff_end (metres).
@export var falloff_start := 30.0
@export var falloff_end := 70.0
@export var min_damage_factor := 0.7
@export var max_range := 300.0
## Metres a second its bullet flies, falling under gravity on the way (PUBG's); 0: it hits at once
## (Call of Duty's, the near-range weapons).
@export var bullet_speed := 0.0
## Pellets per shot (shotgun: damage is per pellet), spread round the aim in degrees.
@export var pellets := 1
@export var pellet_spread := 0.0

@export_group("Handling")
## False: one shot per trigger press (semi-automatic).
@export var automatic := true
@export var rounds_per_minute := 750.0
@export var magazine := 30
@export var reserve := 120
## Reload with a round still chambered is faster than from empty.
@export var reload_time := 2.1
@export var reload_empty_time := 2.6
## Loaded a round at a time (a shotgun's tube): reload_time per round, and a shot stops it.
@export var reload_per_round := false
@export var ads_time := 0.22
@export var ads_move_factor := 0.7
## After sprinting the weapon needs this long before it can fire.
@export var sprint_out_time := 0.15
## Seconds from switching to this weapon until it can fire, aim or reload.
@export var equip_time := 0.6

@export_group("Spread (degrees)")
@export var spread_hip := 2.4
@export var spread_ads := 0.12
@export var spread_move := 1.6
@export var spread_air := 3.0
@export var spread_crouch_factor := 0.75
## Spread added per shot of a burst, and how fast it settles.
@export var spread_per_shot := 0.18
@export var spread_max_bloom := 1.8
@export var spread_recovery := 6.0

@export_group("Recoil (degrees)")
@export var recoil_up := 0.55
@export var recoil_side := 0.22
## Side recoil drifts in one direction during a burst, as real rifles do.
@export var recoil_side_bias := 0.08
@export var recoil_ads_factor := 0.75
## How fast the aim settles back after the trigger is released (fraction per second).
@export var recoil_recovery := 5.0

@export_group("Presentation")
## Recording its shots use ("rifle", "pistol"; empty: the id) and the pitch it is played at.
@export var sound := ""
@export var sound_pitch := 1.0
## Aiming looks through a magnifying scope (the view goes into the scope, the edges go black).
@export var scope := false
@export var ads_fov_factor := 0.72
@export var kick_back := 0.045
@export var kick_rot := 4.0
@export var camera_punch := 0.6


func icon_id() -> String:
	return icon if icon != "" else id


func sound_kind() -> String:
	return sound if sound != "" else id


func fire_interval() -> float:
	return 60.0 / rounds_per_minute


func damage_at(distance: float, headshot: bool, legs := false) -> float:
	var t := clampf((distance - falloff_start) / maxf(falloff_end - falloff_start, 0.001), 0.0, 1.0)
	var d := damage * lerpf(1.0, min_damage_factor, t)
	return d * (headshot_multiplier if headshot else (leg_multiplier if legs else 1.0))
