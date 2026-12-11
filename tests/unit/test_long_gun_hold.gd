extends TestCase
## The carbine and the shotgun in the hands at the hip (Viewmodel.CARBINE_HIP_OFFSET,
## SHOTGUN_HIP_OFFSET, hip_shoulders, 2026-11-27): held out far enough for the back of the receiver
## to be in the picture (the carbine since Dec 11 further still, its butt off the picture's
## bottom right and both hands in it), the shoulders leaning in after them at the
## hip only. And close to a wall (Viewmodel.muzzle_reach, wall_pull): each weapon pulled back by its
## own length, so that what is seen of it is never in the wall.

## The carbine's own points (its frame, the muzzle along -Z; tools/hold_shot.gd printed them, Nov
## 27): the middle of its sight's window, its muzzle, how far behind its middle its charging handle
## is, and its butt's end.
const CARBINE := {"sight": Vector3(-0.0012, 0.1219, 0.0541), "muzzle": Vector3(0.0, 0.0612, -0.42), "handle_z": 0.162, "butt_z": 0.42}
## The shotgun's (ShotgunModel: its muzzle, the top of its receiver, how far behind its middle the
## receiver ends and the stock begins, and its butt's end).
const SHOTGUN := {"muzzle": Vector3(0.0, 0.012, -0.555), "top": 0.0371, "receiver_z": 0.166, "butt_z": 0.464, "grip": Vector3(0.03, -0.08, 0.245)}
## The weapon in the hands is drawn in a 64 degree upright view: a point this far under the line of
## sight for each metre ahead is on the screen's lower edge.
const EDGE := 0.6249
## The weapon bar's band is the bottom 13 % of the screen: its top is this share of the way down
## from the line of sight to the lower edge.
const BAR := 0.74


func _carbine_hip(offset: Vector3) -> Vector3:
	return Vector3(0.0, 0.0, -Viewmodel.SIGHT_DISTANCE) - (CARBINE["sight"] as Vector3) + offset


func _shotgun_hip() -> Vector3:
	return Viewmodel.shotgun_poses(ShotgunModel.SIGHT, ShotgunModel.BEAD_TOP)["hip"]


## How far behind a weapon's middle (m, along its own length) the line along it at `height` is still
## in the picture, down to `edge` (a slope under the line of sight), the weapon held at `hip` and
## turned `rot`.
func _seen_until(hip: Vector3, rot: Vector3, height: float, edge: float) -> float:
	var turn := Basis.from_euler(rot)
	var at := hip + turn * Vector3(0.0, height, 0.0)
	var back := turn * Vector3.BACK
	return (at.y - edge * at.z) / (edge * back.z - back.y)


func test_the_carbine_is_held_far_enough_out_for_its_receiver_to_show() -> void:
	var hip := _carbine_hip(Viewmodel.CARBINE_HIP_OFFSET)
	var was := _carbine_hip(Viewmodel.HIP_OFFSET)
	var height := (CARBINE["muzzle"] as Vector3).y
	var turn := Basis.from_euler(Viewmodel.CARBINE_HIP_ROT)
	var seen := _seen_until(hip, Viewmodel.CARBINE_HIP_ROT, height, EDGE)
	var seen_was := _seen_until(was, Viewmodel.HIP_ROT, height, EDGE)
	check(seen > float(CARBINE["handle_z"]) + 0.02, "the rifle is in the picture to behind its charging handle (%.3f m behind its middle)" % seen)
	check(seen_was < float(CARBINE["handle_z"]) - 0.04, "with the plain hold it left the picture well ahead of it (%.3f m)" % seen_was)
	# Since Dec 11 the butt is ahead of the eye, but out of the picture under its lower edge (it goes
	# down off the bottom right corner to the shoulder): no stock floating in the view.
	var butt := hip + turn * Vector3(0.0, 0.0, float(CARBINE["butt_z"]))
	check(butt.z > -0.12 and -butt.y / maxf(-butt.z, 0.001) > EDGE, "its butt under the picture's lower edge (%s)" % butt)
	# Its sight under the line of sight and to the right: it does not cover the aim.
	var sight := hip + turn * (CARBINE["sight"] as Vector3)
	var slope := -sight.y / -sight.z
	check(sight.x > 0.05 and slope > 0.05 and slope < EDGE * BAR, "its sight's window under the line of sight and above the bar (%.2f)" % slope)
	# The hold went out, right and a little down, to show both hands: within a hand's span.
	var moved := Viewmodel.CARBINE_HIP_OFFSET - Viewmodel.HIP_OFFSET
	check(moved.z < -0.12 and moved.z > -0.22 and moved.x > 0.03 and moved.x < 0.1 and absf(moved.y) < 0.05, "further out by 12 to 22 cm, to the right (%s)" % moved)


func test_the_shotgun_shows_its_receiver_and_the_wrist_of_its_stock() -> void:
	# Since Dec 11 held as the other long guns (classic_hip), a little lower.
	var hip := Viewmodel.classic_hip(SHOTGUN["grip"]) + Viewmodel.SHOTGUN_HIP_DROP
	var turn := Basis.from_euler(Viewmodel.CLASSIC_HIP_ROT)
	var seen := _seen_until(hip, Viewmodel.CLASSIC_HIP_ROT, float(SHOTGUN["top"]), EDGE * BAR)
	check(seen > float(SHOTGUN["receiver_z"]) + 0.04, "above the weapon bar: the receiver to its back and some of the stock's wrist (%.3f m behind its middle)" % seen)
	var butt := hip + turn * Vector3(0.0, 0.0, float(SHOTGUN["butt_z"]))
	check(-butt.y / maxf(-butt.z, 0.001) > EDGE or butt.z > 0.0, "its butt out of the picture (%s)" % butt)
	var muzzle := hip + turn * (SHOTGUN["muzzle"] as Vector3)
	check(muzzle.y < 0.0 and muzzle.x < 0.0 or muzzle.y < -0.01, "its muzzle not over the crosshair (%s)" % muzzle)


func test_the_shoulders_lean_in_at_the_hip_only() -> void:
	var s := Viewmodel.SHOULDERS + Viewmodel.CARBINE_LEAN
	var lean := Viewmodel.CARBINE_HIP_LEAN
	check(Viewmodel.hip_shoulders(s, lean, 0.0).is_equal_approx(s + lean), "at the hip: leant in after the weapon")
	check(Viewmodel.hip_shoulders(s, lean, 1.0).is_equal_approx(s), "aimed: where they were (the aimed arms are as they were)")
	check(Viewmodel.hip_shoulders(s, lean, 0.5).is_equal_approx(s + lean * 0.5), "half way between")
	check(Viewmodel.hip_shoulders(s, lean, 1.7).is_equal_approx(s), "and no further back than aimed")
	# The lean goes at least as far as the hold went out: the hand on the handguard is no further
	# from the shoulders than with the plain hold (the weapon is also higher: a little more).
	var out := Viewmodel.CARBINE_HIP_OFFSET.z - Viewmodel.HIP_OFFSET.z
	check(absf(lean.z - out) < 0.03, "the carbine's: about as far as its hold went out (%.3f for %.3f)" % [lean.z, out])
	check(lean.x > 0.0 and lean.x <= Viewmodel.CARBINE_HIP_OFFSET.x - Viewmodel.HIP_OFFSET.x + 0.01, "and to the right after it, no further than it went (%.3f)" % lean.x)
	check(Viewmodel.SHOTGUN_HIP_LEAN.z < Viewmodel.CLASSIC_HIP_LEAN.z, "the shotgun's further in than a rifle's: its pump is further out (%.2f)" % Viewmodel.SHOTGUN_HIP_LEAN.z)
	check(Viewmodel.SHOTGUN_HIP_LEAN.x > 0.0 and Viewmodel.CLASSIC_HIP_LEAN.x > 0.0, "and to the right after the weapon")


func test_a_wall_pulls_a_weapon_back_by_its_own_reach() -> void:
	var reach := 0.94
	check_eq(Viewmodel.wall_pull(reach + Viewmodel.WALL_MARGIN, reach), 0.0, "nothing with the wall the margin ahead of the muzzle")
	check_eq(Viewmodel.wall_pull(3.0, reach), 0.0, "nor with it further")
	check_near(Viewmodel.wall_pull(reach + Viewmodel.WALL_MARGIN - Viewmodel.WALL_SPAN, reach), 1.0, "all the way with it the span nearer")
	check_eq(Viewmodel.wall_pull(0.2, reach), 1.0, "and no more than that nearer still")
	var last := 0.0
	var d := 1.2
	while d > 0.2:
		var pull := Viewmodel.wall_pull(d, reach)
		check(pull >= last, "more as the wall comes nearer (%.2f m)" % d)
		last = pull
		d -= 0.02
	check_near(Viewmodel.wall_pull(reach + Viewmodel.WALL_MARGIN - Viewmodel.WALL_SPAN * 0.5, reach), 0.5, "in a straight line: half of it half way (it was slow at first, and the muzzle went in)")
	# A long gun's sooner than a pistol's: at 0.8 m a shotgun is most of the way down, a pistol
	# (its muzzle under half a metre ahead) still up.
	check(Viewmodel.wall_pull(0.8, 0.94) > 0.5, "a shotgun 0.8 m from a wall is most of the way down")
	check_eq(Viewmodel.wall_pull(0.8, 0.47), 0.0, "a pistol there is still up")
	# A muzzle's reach: how far ahead of the eye it is in a hold.
	check_near(Viewmodel.muzzle_reach(Vector3(0.1, -0.1, -0.4), Vector3.ZERO, Vector3(0.0, 0.0, -0.5)), 0.9, "a muzzle's reach: the hold's distance and the barrel's")
	check(Viewmodel.muzzle_reach(Vector3(0.1, -0.1, -0.4), Vector3(-0.7, 0.0, 0.0), Vector3(0.0, 0.0, -0.5)) < 0.8, "less with the nose turned down")


## The wall is looked for along the weapon's own line (Viewmodel.barrel_line): from beside the eye,
## where the barrel's line crosses the eye's plane, to the muzzle.
func test_the_wall_is_looked_for_along_the_weapons_own_line() -> void:
	var hip := _shotgun_hip()
	var muzzle := SHOTGUN["muzzle"] as Vector3
	var line := Viewmodel.barrel_line(hip, Viewmodel.HIP_ROT, muzzle)
	var turn := Basis.from_euler(Viewmodel.HIP_ROT)
	check(line[1].is_equal_approx(hip + turn * muzzle), "it ends at the muzzle")
	check_near(line[0].z, 0.0, "it starts in the eye's own plane", 0.0005)
	check((line[1] - line[0]).normalized().is_equal_approx(turn * Vector3.FORWARD), "it runs along the barrel")
	# Beside the eye and under it, inside the body's width (0.35 m about the eye): never in a wall.
	check(line[0].x > 0.1 and line[0].x < 0.3 and line[0].y < 0.0 and line[0].y > -0.2, "from to the right of the eye and under it (%s)" % line[0])
	check(Vector2(line[0].x, line[0].y).length() < 0.35, "inside the body's own width")
	# Its length is the muzzle's reach, a little more for the barrel's turn towards the middle.
	var reach := Viewmodel.muzzle_reach(hip, Viewmodel.HIP_ROT, muzzle)
	var length := line[0].distance_to(line[1])
	check(length >= reach and length < reach * 1.05, "as long as the muzzle is far (%.3f m for %.3f)" % [length, reach])
	# A weapon held across the eye's line (it does not happen at the hip) is still given a line.
	var across := Viewmodel.barrel_line(hip, Vector3(0.0, PI * 0.5, 0.0), muzzle)
	check(is_zero_approx(across[0].z) and across[0].distance_to(across[1]) > 0.1, "a weapon held across the view: from its muzzle's place in the eye's plane")


## What is seen of a long gun is not in a wall, whatever the wall's distance: the line from its
## middle to its muzzle, as Viewmodel.update_pose holds it by a wall (WALL_OFFSET and WALL_ROT by
## wall_pull). (tools/hold_shot.gd counts the same on the weapons' own meshes.)
func test_what_is_seen_of_a_long_gun_is_never_in_the_wall() -> void:
	var guns := {
		"carbine": [_carbine_hip(Viewmodel.CARBINE_HIP_OFFSET), CARBINE["muzzle"]],
		"shotgun": [_shotgun_hip(), SHOTGUN["muzzle"]],
	}
	for gun: String in guns:
		var hip: Vector3 = guns[gun][0]
		var muzzle: Vector3 = guns[gun][1]
		var reach := Viewmodel.muzzle_reach(hip, Viewmodel.HIP_ROT, muzzle)
		var worst := 0.0
		var worst_at := 0.0
		var d := reach + 0.15
		# (The body is 0.35 m wide about the eye: a wall is never nearer.)
		while d >= 0.35:
			var pull := Viewmodel.wall_pull(d, reach)
			var turn := Basis.from_euler(Viewmodel.HIP_ROT + Viewmodel.WALL_ROT * pull)
			var at := hip + Viewmodel.WALL_OFFSET * pull
			for i in 21:
				var p := at + turn * Vector3(muzzle.x, muzzle.y, muzzle.z * i / 20.0)
				var in_picture := p.z < 0.0 and -p.y / -p.z <= EDGE
				if in_picture and -p.z - d > worst:
					worst = -p.z - d
					worst_at = d
			d -= 0.01
		check(worst <= 0.0, "the %s: nothing of its barrel that is in the picture is in a wall (%.1f cm in one %.2f m ahead)" % [gun, worst * 100.0, worst_at])
		check(reach > 0.7 and reach < 1.0, "the %s's muzzle is %.3f m ahead of the eye at the hip" % [gun, reach])


func test_the_pack_long_guns_put_the_grip_in_one_place() -> void:
	# Whatever its sights (a scope, or iron sights 30 cm further back), each long gun from the pack
	# is held by its grip at the same place at the hip, to the right and below the aim.
	for grip: Vector3 in [Vector3(0.03, -0.041, 0.008), Vector3(0.03, 0.005, 0.01), Vector3(0.03, -0.057, 0.033)]:
		var hip := Viewmodel.classic_hip(grip)
		var at := hip + Basis.from_euler(Viewmodel.CLASSIC_HIP_ROT) * grip
		check(at.is_equal_approx(Viewmodel.CLASSIC_GRIP_AT), "the grip at its place (%s)" % at)
	check(Viewmodel.CLASSIC_GRIP_AT.x > 0.1 and Viewmodel.CLASSIC_GRIP_AT.y < -0.1 and Viewmodel.CLASSIC_GRIP_AT.z < -0.3, "to the right, below and ahead of the eye")
