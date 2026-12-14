class_name IconAtlas
extends RefCounted
## The HUD's small pictures (the meds, the stun grenade, the streaks, the helmet and vest, the
## syringe and pills) on one shared sheet (part 50): each picture its own texture cost the weapon
## bar a draw call each, as the phone draws pictures from one texture together. A picture is
## copied in the first time it is asked for, scaled to fit a cell (the originals are 256 px and
## drawn at 22 to 46 px), and handed back as an AtlasTexture over the sheet: drawn as before.

const SIDE := 1024
const CELL := 128
## The disc's side in pixels (drawn at 4 to 20).
const DISC := 32
## The ring's side in pixels, and its stroke as a share of its half side.
const RING_SIDE := 64
const RING_STROKE := 0.1

static var _img: Image
static var _tex: ImageTexture
static var _used := 0
## Wide cells (two cells side by side) taken from the sheet's end (part 56).
static var _wide := 0
static var _got := {}


## The picture at `path` on the sheet (null when there is no such file, or the sheet is full,
## in which case the picture itself is handed back).
static func icon(path: String) -> Texture2D:
	if _got.has(path):
		return _got[path]
	if not ResourceLoader.exists(path):
		_got[path] = null
		return null
	var tex: Texture2D = load(path)
	_got[path] = _add(tex) if tex else null
	if _got[path] == null:
		_got[path] = tex
	return _got[path]



## A wide picture (the weapons, 512 across) on the sheet, in two cells side by side taken from
## the sheet's end (part 56): scaled to fit 252 px across, more than the weapon bar draws it
## (110 px at 720 high, 165 at 1080). Null where there is no such file; the picture itself when
## the sheet is full.
static func wide(path: String) -> Texture2D:
	var key := "wide/" + path
	if _got.has(key):
		return _got[key]
	if not ResourceLoader.exists(path):
		_got[key] = null
		return null
	var tex: Texture2D = load(path)
	var img := tex.get_image() if tex else null
	var a: AtlasTexture = null
	if img:
		if img.is_compressed():
			img.decompress()
		img = img.duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
		a = _add_wide(img)
	_got[key] = a if a else tex
	return _got[key]


static func _add_wide(img: Image) -> AtlasTexture:
	var per_row := SIDE / CELL
	var start := per_row * per_row - 2 * (_wide + 1)
	if start < _used:
		return null
	var most := Vector2(CELL * 2 - 4, CELL - 4)
	var k := minf(1.0, minf(most.x / img.get_width(), most.y / img.get_height()))
	if k < 1.0:
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	if _img == null:
		_img = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var at := Vector2i((start % per_row) * CELL, (start / per_row) * CELL) + Vector2i(2, 2)
	_img.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), at)
	_wide += 1
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)
	var a := AtlasTexture.new()
	a.atlas = _tex
	a.region = Rect2(at, img.get_size())
	return a


## A white triangle pointing up, twice as wide as tall, on the sheet (part 57): the compass's
## heading marker, tinted, in place of draw_colored_polygon (a draw call of its own on the
## phone). Its edges are smoothed by sampling each pixel 4 x 4.
static func tri() -> Texture2D:
	if _got.has("tri"):
		return _got["tri"]
	var w := 32
	var h := 16
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var hit := 0
			for sy in 4:
				for sx in 4:
					var px := x + (sx + 0.5) / 4.0
					var py := y + (sy + 0.5) / 4.0
					# Inside when within the half width reached at this depth (none at the point on top, full at the base).
					if absf(px - w * 0.5) <= (w * 0.5) * (py / h):
						hit += 1
			img.set_pixel(x, y, Color(1, 1, 1, hit / 16.0))
	var a: Texture2D = _add_image(img)
	_got["tri"] = a
	return a

## A white disc with a soft edge, on the sheet (part 52): drawn tinted in place of draw_circle,
## whose every disc is a draw call of its own on the phone, while pictures from one sheet go
## together (the minimap's loot and squad dots cost it about 40 calls on the ground).
static func disc() -> Texture2D:
	if _got.has("disc"):
		return _got["disc"]
	var side := DISC
	var img := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	var c := (side - 1) * 0.5
	for y in side:
		for x in side:
			var d := Vector2(x - c, y - c).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(c + 0.5 - d, 0.0, 1.0)))
	var a: Texture2D = _add_image(img)
	_got["disc"] = a
	return a


## A rounded panel from the sheet (part 53), tinted by its modulate_color: a StyleBoxFlat with
## round corners is a polygon, a draw call of its own on the phone, while panels and pictures
## from one sheet go together. `radius` in screen pixels (each radius its own small cell); a new
## box each call, for the caller to keep. Null when the sheet is full.
static func round_box(radius: int) -> StyleBoxTexture:
	radius = clampi(radius, 1, CELL / 2 - 4)
	var key := "box/%d" % radius
	if not _got.has(key):
		var side := radius * 2 + 4
		var img := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		var half := side * 0.5
		for y in side:
			for x in side:
				# Distance outside a rounded square of corner `radius` filling the image.
				var q := Vector2(absf(x + 0.5 - half), absf(y + 0.5 - half)) - Vector2(half - radius, half - radius)
				var out := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius
				img.set_pixel(x, y, Color(1, 1, 1, clampf(0.5 - out, 0.0, 1.0)))
		_got[key] = _add_image(img)
	var cell: AtlasTexture = _got[key]
	if cell == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = cell.atlas
	sb.region_rect = cell.region
	var m := float(radius + 2)
	sb.texture_margin_left = m
	sb.texture_margin_right = m
	sb.texture_margin_top = m
	sb.texture_margin_bottom = m
	return sb


## Half of round_box (part 55): rounded on one side only, square on the other, as a tab at the
## start of a pill. The square side stretches the box's flat middle column.
static func half_box(radius: int, rounded_left: bool) -> StyleBoxTexture:
	var sb := round_box(radius)
	if sb == null:
		return null
	radius = clampi(radius, 1, CELL / 2 - 4)
	var m := float(radius + 2)
	var r := sb.region_rect
	var keep := m + 1.0
	sb.region_rect = Rect2(r.position.x if rounded_left else r.end.x - keep, r.position.y, keep, r.size.y)
	sb.texture_margin_left = m if rounded_left else 0.0
	sb.texture_margin_right = 0.0 if rounded_left else m
	return sb

## A white ring on the sheet (part 54), tinted: a chip's rim, drawn as a picture in place of
## draw_arc (a polyline, a draw call of its own on the phone). Its stroke is RING_STROKE of its
## half side: drawn RING_SIDE across, the stroke comes out a little under 2 px at a chip's size.
static func ring(stroke := RING_STROKE) -> Texture2D:
	# (Another stroke, as a share of the half side, is a cell of its own: part 55's stopwatch.)
	var key := "ring" if is_equal_approx(stroke, RING_STROKE) else "ring/%d" % roundi(stroke * 100.0)
	if _got.has(key):
		return _got[key]
	var side := RING_SIDE
	var img := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	var c := (side - 1) * 0.5
	var outer := side * 0.5 - 0.5
	var inner := outer - side * 0.5 * stroke
	for y in side:
		for x in side:
			var d := Vector2(x - c, y - c).length()
			img.set_pixel(x, y, Color(1, 1, 1, clampf(minf(outer + 0.5 - d, d - inner + 0.5), 0.0, 1.0)))
	var a: Texture2D = _add_image(img)
	_got[key] = a
	return a


## Where a ring of radius `r` (to the middle of its stroke `w` wide) is drawn from ring().
static func ring_rect(at: Vector2, r: float, w: float) -> Rect2:
	var half := r + w * 0.5
	return Rect2(at - Vector2(half, half), Vector2(half, half) * 2.0)


## The shared sheet (null until a picture is on it).
static func sheet() -> Texture2D:
	return _tex


static func _add(tex: Texture2D) -> AtlasTexture:
	var img := tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img = img.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	return _add_image(img)


static func _add_image(img: Image) -> AtlasTexture:
	var per_row := SIDE / CELL
	if _used >= per_row * per_row - 2 * _wide:
		return null
	var most := float(CELL - 4)
	var k := minf(1.0, most / float(maxi(img.get_width(), img.get_height())))
	if k < 1.0:
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	if _img == null:
		_img = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var at := Vector2i((_used % per_row) * CELL, (_used / per_row) * CELL) + Vector2i(2, 2)
	_img.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), at)
	_used += 1
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)
	var a := AtlasTexture.new()
	a.atlas = _tex
	a.region = Rect2(at, img.get_size())
	return a
