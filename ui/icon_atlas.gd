class_name IconAtlas
extends RefCounted
## The HUD's small pictures (the meds, the stun grenade, the streaks, the helmet and vest, the
## syringe and pills) on one shared sheet (part 50): each picture its own texture cost the weapon
## bar a draw call each, as the phone draws pictures from one texture together. A picture is
## copied in the first time it is asked for, scaled to fit a cell (the originals are 256 px and
## drawn at 22 to 46 px), and handed back as an AtlasTexture over the sheet: drawn as before.

const SIDE := 1024
const CELL := 128

static var _img: Image
static var _tex: ImageTexture
static var _used := 0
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


## The shared sheet (null until a picture is on it).
static func sheet() -> Texture2D:
	return _tex


static func _add(tex: Texture2D) -> AtlasTexture:
	var per_row := SIDE / CELL
	if _used >= per_row * per_row:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img = img.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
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
