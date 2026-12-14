class_name WeaponIcon
extends RefCounted
## Flat side-on silhouettes of the weapons for the HUD (the kill feed and the weapon slots), drawn
## from a few polygons in a unit box (x 0..1 left to right, muzzle to the right; y 0..1 top to
## bottom) so they need no image files. Our own shapes: no real weapon's outline or maker's mark.

const SHAPES := {
	# A car seen from the side (a kill by running over): body, cabin, two wheels.
	"vehicle": [
		[Vector2(0.0, 0.5), Vector2(0.06, 0.4), Vector2(0.26, 0.38), Vector2(0.36, 0.2), Vector2(0.68, 0.2), Vector2(0.8, 0.38), Vector2(0.98, 0.42), Vector2(1.0, 0.66), Vector2(0.0, 0.68)],
		[Vector2(0.14, 0.62), Vector2(0.26, 0.62), Vector2(0.28, 0.82), Vector2(0.12, 0.82)],
		[Vector2(0.72, 0.62), Vector2(0.84, 0.62), Vector2(0.86, 0.82), Vector2(0.7, 0.82)],
	],
	"rifle": [
		# Stock, receiver and barrel, magazine, grip.
		[Vector2(0.0, 0.32), Vector2(0.2, 0.3), Vector2(0.24, 0.24), Vector2(0.62, 0.24), Vector2(0.66, 0.3), Vector2(1.0, 0.3), Vector2(1.0, 0.4), Vector2(0.62, 0.42), Vector2(0.24, 0.46), Vector2(0.18, 0.58), Vector2(0.0, 0.62)],
		[Vector2(0.44, 0.42), Vector2(0.54, 0.42), Vector2(0.52, 0.8), Vector2(0.42, 0.76)],
		[Vector2(0.3, 0.44), Vector2(0.37, 0.44), Vector2(0.33, 0.72), Vector2(0.26, 0.7)],
		[Vector2(0.3, 0.14), Vector2(0.42, 0.14), Vector2(0.42, 0.24), Vector2(0.3, 0.24)],
	],
	"dmr": [
		[Vector2(0.0, 0.34), Vector2(0.2, 0.32), Vector2(0.24, 0.28), Vector2(0.6, 0.28), Vector2(0.64, 0.32), Vector2(1.0, 0.33), Vector2(1.0, 0.39), Vector2(0.6, 0.42), Vector2(0.24, 0.46), Vector2(0.18, 0.6), Vector2(0.0, 0.62)],
		# A long scope on top, a short magazine and the grip.
		[Vector2(0.26, 0.1), Vector2(0.56, 0.1), Vector2(0.56, 0.24), Vector2(0.26, 0.24)],
		[Vector2(0.44, 0.42), Vector2(0.53, 0.42), Vector2(0.52, 0.64), Vector2(0.43, 0.62)],
		[Vector2(0.3, 0.44), Vector2(0.37, 0.44), Vector2(0.33, 0.72), Vector2(0.26, 0.7)],
	],
	"shotgun": [
		[Vector2(0.0, 0.36), Vector2(0.22, 0.32), Vector2(0.28, 0.28), Vector2(1.0, 0.28), Vector2(1.0, 0.38), Vector2(0.3, 0.44), Vector2(0.2, 0.6), Vector2(0.0, 0.64)],
		# The pump under the barrel.
		[Vector2(0.52, 0.4), Vector2(0.78, 0.4), Vector2(0.78, 0.52), Vector2(0.52, 0.52)],
		[Vector2(0.3, 0.44), Vector2(0.37, 0.44), Vector2(0.33, 0.7), Vector2(0.26, 0.68)],
	],
	"pistol": [
		[Vector2(0.2, 0.2), Vector2(0.86, 0.2), Vector2(0.86, 0.42), Vector2(0.48, 0.42), Vector2(0.44, 0.5), Vector2(0.4, 0.42), Vector2(0.2, 0.42)],
		[Vector2(0.2, 0.42), Vector2(0.38, 0.42), Vector2(0.34, 0.86), Vector2(0.14, 0.82)],
	],
	"grenade": [
		[Vector2(0.38, 0.3), Vector2(0.62, 0.3), Vector2(0.72, 0.44), Vector2(0.72, 0.72), Vector2(0.6, 0.86), Vector2(0.4, 0.86), Vector2(0.28, 0.72), Vector2(0.28, 0.44)],
		[Vector2(0.44, 0.16), Vector2(0.56, 0.16), Vector2(0.56, 0.3), Vector2(0.44, 0.3)],
		[Vector2(0.56, 0.18), Vector2(0.78, 0.26), Vector2(0.76, 0.32), Vector2(0.56, 0.26)],
	],
	# Bleeding out from a wound: a drop.
	"bleeding": [
		[Vector2(0.5, 0.08), Vector2(0.66, 0.4), Vector2(0.72, 0.6), Vector2(0.66, 0.78), Vector2(0.5, 0.88), Vector2(0.34, 0.78), Vector2(0.28, 0.6), Vector2(0.34, 0.4)],
	],
	# Drowned: two waves over a head.
	"drowned": [
		[Vector2(0.4, 0.14), Vector2(0.6, 0.14), Vector2(0.64, 0.34), Vector2(0.36, 0.34)],
		[Vector2(0.06, 0.5), Vector2(0.3, 0.42), Vector2(0.5, 0.52), Vector2(0.7, 0.42), Vector2(0.94, 0.5), Vector2(0.94, 0.58), Vector2(0.7, 0.5), Vector2(0.5, 0.6), Vector2(0.3, 0.5), Vector2(0.06, 0.58)],
		[Vector2(0.06, 0.7), Vector2(0.3, 0.62), Vector2(0.5, 0.72), Vector2(0.7, 0.62), Vector2(0.94, 0.7), Vector2(0.94, 0.78), Vector2(0.7, 0.7), Vector2(0.5, 0.8), Vector2(0.3, 0.7), Vector2(0.06, 0.78)],
	],
	# A fall (a jump off a roof): a ledge and an arrow down from it.
	"fall": [
		[Vector2(0.06, 0.16), Vector2(0.46, 0.16), Vector2(0.46, 0.28), Vector2(0.06, 0.28)],
		[Vector2(0.6, 0.12), Vector2(0.72, 0.12), Vector2(0.72, 0.58), Vector2(0.84, 0.58), Vector2(0.66, 0.88), Vector2(0.48, 0.58), Vector2(0.6, 0.58)],
		[Vector2(0.06, 0.88), Vector2(0.94, 0.88), Vector2(0.94, 0.94), Vector2(0.06, 0.94)],
	],
	"mortar": [
		# A shell, nose to the right, with fins.
		[Vector2(0.18, 0.4), Vector2(0.7, 0.36), Vector2(0.88, 0.5), Vector2(0.7, 0.64), Vector2(0.18, 0.6)],
		[Vector2(0.06, 0.3), Vector2(0.2, 0.4), Vector2(0.2, 0.6), Vector2(0.06, 0.7)],
	],
	# A punch (the weapon put away): a fist side-on, knuckles to the right, and the forearm.
	"fists": [
		[Vector2(0.44, 0.28), Vector2(0.86, 0.26), Vector2(0.96, 0.36), Vector2(0.96, 0.62), Vector2(0.86, 0.72), Vector2(0.5, 0.74), Vector2(0.44, 0.62)],
		[Vector2(0.0, 0.38), Vector2(0.46, 0.34), Vector2(0.46, 0.66), Vector2(0.0, 0.64)],
	],
	"knife": [
		[Vector2(0.4, 0.38), Vector2(0.96, 0.44), Vector2(0.4, 0.56)],
		[Vector2(0.08, 0.4), Vector2(0.38, 0.4), Vector2(0.38, 0.56), Vector2(0.08, 0.56)],
		[Vector2(0.36, 0.3), Vector2(0.42, 0.3), Vector2(0.42, 0.66), Vector2(0.36, 0.66)],
	],
}


static func has(id: String) -> bool:
	return SHAPES.has(id)


## Draws `id` filling `rect` on `canvas`, mirrored (muzzle to the left) when `flip`; nothing for
## an unknown id.
## The weapon's picture (assets/ui/weapons/<id>.png: our own models photographed side-on,
## tools/weapon_icons.gd), fitted into `rect` keeping its shape; `alpha` fades it (a slot not held).
## False when there is no picture for `id` (then `draw` gives the silhouette).
static var _pictures := {}
static func draw_picture(canvas: CanvasItem, id: String, rect: Rect2, alpha := 1.0, colour := false) -> bool:
	var tex := picture(id, colour)
	if tex == null:
		return false
	canvas.draw_texture_rect(tex, fit(tex, rect), false, Color(1, 1, 1, alpha))
	return true


## The weapon's picture: the HUD's light-grey copy, or (colour) the photograph itself, as the
## loadout shows it; null where there is none.
static func picture(id: String, colour := false) -> Texture2D:
	var key := ("color/" if colour else "") + id
	if not _pictures.has(key):
		var path := "res://assets/ui/weapons/%s.png" % key
		_pictures[key] = load(path) if ResourceLoader.exists(path) else null
	return _pictures[key]



## The light-grey picture on the HUD's shared sheet (part 56), for the HUD's small draws (the
## weapon bar, the nearby list) to go down with the other pictures; the picture itself where the
## sheet can't take it, null where there is none.
static func small(id: String) -> Texture2D:
	if picture(id) == null:
		return null
	return IconAtlas.wide("res://assets/ui/weapons/%s.png" % id)

## Where a picture sits inside `rect`: as large as fits, centred, its shape kept.
static func fit(tex: Texture2D, rect: Rect2) -> Rect2:
	var k := minf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height())
	var sz := Vector2(tex.get_width(), tex.get_height()) * k
	return Rect2(rect.get_center() - sz * 0.5, sz)


static func draw(canvas: CanvasItem, id: String, rect: Rect2, color: Color, flip := false) -> void:
	for poly: Array in SHAPES.get(id, []):
		var pts := PackedVector2Array()
		for p: Vector2 in poly:
			var x := 1.0 - p.x if flip else p.x
			pts.append(rect.position + Vector2(x, p.y) * rect.size)
		canvas.draw_colored_polygon(pts, color)
