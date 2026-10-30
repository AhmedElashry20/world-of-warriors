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
	"mortar": [
		# A shell, nose to the right, with fins.
		[Vector2(0.18, 0.4), Vector2(0.7, 0.36), Vector2(0.88, 0.5), Vector2(0.7, 0.64), Vector2(0.18, 0.6)],
		[Vector2(0.06, 0.3), Vector2(0.2, 0.4), Vector2(0.2, 0.6), Vector2(0.06, 0.7)],
	],
	"knife": [
		[Vector2(0.4, 0.38), Vector2(0.96, 0.44), Vector2(0.4, 0.56)],
		[Vector2(0.08, 0.4), Vector2(0.38, 0.4), Vector2(0.38, 0.56), Vector2(0.08, 0.56)],
		[Vector2(0.36, 0.3), Vector2(0.42, 0.3), Vector2(0.42, 0.66), Vector2(0.36, 0.66)],
	],
}


## The owner's icon pictures (white silhouettes on transparent, assets/ui/icons, CREDITS.md) for
## the ids that have one: drawn instead of the polygons above, which stay for the rest and as the
## fallback. (The polygons read as toy shapes in the weapon bar, the owner 2026-10-30.) The car is
## left as a polygon: its picture is seen from above.
const PICTURES := {
	"rifle": "res://assets/ui/icons/wpn_assault_rifle.png",
	"dmr": "res://assets/ui/icons/wpn_sniper.png",  # (its own wpn_dmr.png is a blocky placeholder)
	"shotgun": "res://assets/ui/icons/wpn_shotgun.png",
	"pistol": "res://assets/ui/icons/wpn_pistol.png",
	"smg": "res://assets/ui/icons/wpn_smg.png",
	"sniper": "res://assets/ui/icons/wpn_sniper.png",
	"lmg": "res://assets/ui/icons/wpn_lmg.png",
	"launcher": "res://assets/ui/icons/wpn_launcher.png",
	"crossbow": "res://assets/ui/icons/wpn_crossbow.png",
	"grenade": "res://assets/ui/icons/grenade_frag.png",
	"knife": "res://assets/ui/icons/knife.png",
	"mortar": "res://assets/ui/icons/streak_mortar.png",
}
## id -> [Texture2D, the drawn part's rectangle in it (the opaque pixels)], or [] when missing.
static var _pictures := {}


static func has(id: String) -> bool:
	return SHAPES.has(id) or not _picture(id).is_empty()


## The picture for `id` and the box round its opaque pixels (the pictures are square with the
## weapon in a band across the middle: drawn whole, a rifle would be a thin line in its slot).
static func _picture(id: String) -> Array:
	if _pictures.has(id):
		return _pictures[id]
	var out := []
	var path: String = PICTURES.get(id, "")
	if path != "" and ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		var img := tex.get_image() if tex else null
		if img:
			if img.is_compressed():
				img.decompress()
			var used := img.get_used_rect()
			if used.size.x > 0 and used.size.y > 0:
				out = [tex, Rect2(used)]
	_pictures[id] = out
	return out


## Draws `id` filling `rect` on `canvas`, mirrored (muzzle to the left) when `flip`; nothing for
## an unknown id. A picture keeps its proportions, centred in `rect`.
static func draw(canvas: CanvasItem, id: String, rect: Rect2, color: Color, flip := false) -> void:
	var pic := _picture(id)
	if not pic.is_empty():
		var src: Rect2 = pic[1]
		var k := minf(rect.size.x / src.size.x, rect.size.y / src.size.y)
		var sz := src.size * k
		var at := rect.position + (rect.size - sz) * 0.5
		if flip:
			canvas.draw_set_transform(Vector2(at.x * 2.0 + sz.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		canvas.draw_texture_rect_region(pic[0], Rect2(at, sz), src, color)
		if flip:
			canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	for poly: Array in SHAPES.get(id, []):
		var pts := PackedVector2Array()
		for p: Vector2 in poly:
			var x := 1.0 - p.x if flip else p.x
			pts.append(rect.position + Vector2(x, p.y) * rect.size)
		canvas.draw_colored_polygon(pts, color)
