class_name SkyNav
extends RefCounted
## Navigating by the stars (docs/IDEAS.md 7; the owner, Nov 27: "a game of imagination with
## something new"): at night, away from the lamps, a warrior no longer knows where he is: his map
## keeps the streets but not his place, his compass band goes dark, unless he carries a compass.
## The sky is how he finds his way: the pole star stands over north, as high as his latitude, and
## does not move; the moon crosses from east to west through the night.
##
## Engine-neutral: directions in the game's frame (north -Z, east +X, up +Y).

## Riyadh's latitude, near enough (24.7 N): the pole star's height over the horizon.
const LATITUDE := 25.0
## Lost from this far from the nearest lamp (fully), found within LIT_NEAR (metres).
const LIT_NEAR := 25.0
const LIT_FAR := 50.0
const NORTH := Vector3(0, 0, -1)
const EAST := Vector3(1, 0, 0)


## A star's direction: its declination (degrees) and its hour angle (hours, 0 when it crosses the
## south, negative before), seen from LATITUDE.
static func star(declination: float, hour_angle: float) -> Vector3:
	var phi := deg_to_rad(LATITUDE)
	var dec := deg_to_rad(declination)
	var h := hour_angle * TAU / 24.0
	var alt := asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h))
	# Its bearing, clockwise from north.
	var az := atan2(-sin(h) * cos(dec), cos(phi) * sin(dec) - sin(phi) * cos(dec) * cos(h))
	return (NORTH * cos(az) + EAST * sin(az)) * cos(alt) + Vector3.UP * sin(alt)


## The pole star: over north, LATITUDE degrees up, all night.
static func pole_star() -> Vector3:
	return star(90.0, 0.0)


## The moon (full: it crosses the south at midnight) at the in-game `hour` (0-24).
static func moon(hour: float) -> Vector3:
	return star(0.0, wrapf(hour, -12.0, 12.0))


## North on the ground, read from a star over it.
static func north_from(star_dir: Vector3) -> Vector3:
	return Vector3(star_dir.x, 0.0, star_dir.z).normalized()


## How lost one is (0 knows his place, 1 does not): at night, `light_dist` metres from the nearest
## lamp, without a compass.
static func lost(night: bool, light_dist: float, compass: bool) -> float:
	if not night or compass:
		return 0.0
	return smoothstep(LIT_NEAR, LIT_FAR, light_dist)
