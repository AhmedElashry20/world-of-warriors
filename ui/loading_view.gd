class_name LoadingView
extends Control
## The loading screen of a match (the owner, Dec 14: "no 'loading' written on it: a line under it
## that fills, and the picture of the city I am going to play in"): the place's picture over the
## whole screen, its name small in the bottom corner, and a thin gold line along the very bottom
## that fills as the match loads. No words about loading.
##
## One view for both halves of the wait: the match's scene loading (scenes/boot/loading.gd, the
## line's first part) and the district being built (Range._loading_screen, the rest), so the
## picture does not change and the line does not go back.

## The line's height (px at 720 px) and the part of it the scene's own load takes.
const BAR_H := 4.0
const SCENE_SHARE := 0.35
const TRACK := Color(1, 1, 1, 0.16)
## How fast the shown line catches up with the real progress (per second), and how far it creeps on
## by itself while a long step gives no news (it never reaches the end by itself).
const CATCH_UP := 3.0
const CREEP := 0.06
const CREEP_CAP := 0.94

## The real progress (0..1), set by whoever is loading.
var progress := 0.0
## The progress shown (follows `progress`, eased).
var shown := 0.0
## A picture's time on screen when there are several (no city yet: the start of the game), and its
## fade into the next.
const SLIDE := 3.2
const FADE := 0.6
var _name: Label
var _mode: Label
var _pictures: Array = []
var _logo: TextureRect
var _slides: Array[TextureRect] = []
var _slide_t := 0.0
var _at := 0


## The picture for `map`: a story mission's own when one is given, else the map's card (the owner's
## picture, else our render of the city), else the owner's loading picture.
static func picture_for(map: String, story_art := "") -> String:
	if story_art != "" and ResourceLoader.exists(story_art):
		return story_art
	if map != "":
		var own := String(OwnerArt.MAP.get(map, ""))
		if own != "" and ResourceLoader.exists(own):
			return own
		var ours := OwnerArt.DIR + "map_%s.jpg" % map
		if ResourceLoader.exists(ours):
			return ours
	return OwnerArt.LOADING


## The pictures shown in turn where no city is chosen yet (the game opening): the cities' pictures,
## shuffled, the owner's loading picture first.
static func slideshow() -> Array:
	var out: Array = []
	for map: String in CityMap.CITIES:
		var pic := picture_for(map)
		if pic != OwnerArt.LOADING and not pic in out:
			out.append(pic)
	out.shuffle()
	out.push_front(OwnerArt.LOADING)
	return out


## A view showing `picture` (or, given several, each in turn), with `place` (and `mode` over it) in
## the bottom corner and the game's logo in the top one. `brief`: a war chapter's briefing on the
## reading side ({"city": its name, "chapter": n, "won": chapters won}; WarBriefCard).
static func make(picture: Variant, place: String, mode := "", brief := {}) -> LoadingView:
	var v := LoadingView.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.theme = UITheme.get_theme()
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.06, 0.05)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UIKit.full_rect(bg))
	v._pictures = picture if picture is Array else [picture]
	for i in mini(v._pictures.size(), 2):
		var art := OwnerArt.cover(String(v._pictures[i]))
		if art == null:
			continue
		art.name = "Picture" if i == 0 else "Next"
		art.modulate.a = 1.0 if i == 0 else 0.0
		v.add_child(art)
		v._slides.append(art)
	# Only the bottom darkened, under the name: the picture is the screen.
	var shade := OwnerArt.shade(0.7)
	shade.anchor_top = 0.62
	shade.offset_top = 0.0
	v.add_child(shade)
	# A light shade across the top, so the logo reads on a bright sky.
	var top := OwnerArt.shade(0.45, true)
	top.anchor_bottom = 0.32
	top.offset_bottom = 0.0
	v.add_child(top)
	# The game's logo, small, in the top corner (as PUBG Mobile's loading screens).
	var logo := TextureRect.new()
	logo.name = "Logo"
	logo.texture = load(OwnerArt.LOGO_GAME) if ResourceLoader.exists(OwnerArt.LOGO_GAME) else null
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(logo)
	v._logo = logo
	var m := UIKit.full_rect(UIKit.margin(36, 0, 36, 26))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(m)
	var col := UIKit.vbox(2)
	col.size_flags_vertical = Control.SIZE_SHRINK_END
	m.add_child(col)
	v._mode = UIKit.label(mode, &"Eyebrow", false)
	v._mode.visible = mode != ""
	col.add_child(v._mode)
	v._name = UIKit.label(place, &"Heading", false)
	v._name.name = "Place"
	v._name.add_theme_font_size_override("font_size", 26)
	v._name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	v._name.add_theme_constant_override("outline_size", 4)
	col.add_child(v._name)
	if brief.has("chapter"):
		# (The chapter is on the card: the line over the place would say it twice.)
		v._mode.visible = false
		WarBriefCard.make(String(brief.get("city", "")), int(brief["chapter"]), int(brief.get("won", 0))).place_on(v)
	return v


## The line's rect on a screen `size` across (along the very bottom, the full width).
static func bar_rect(size: Vector2) -> Rect2:
	var h := maxf(BAR_H * size.y / 720.0, 3.0)
	return Rect2(0.0, size.y - h, size.x, h)


## The shown progress a step on: it moves toward `real`, never back, and creeps on slowly while
## nothing comes (up to CREEP_CAP, so the end is only reached when the load is done).
static func step(shown_now: float, real: float, dt: float) -> float:
	if real > shown_now:
		return minf(shown_now + (real - shown_now) * minf(CATCH_UP * dt, 1.0) + 0.0001, real)
	if shown_now >= CREEP_CAP:
		return shown_now
	return minf(shown_now + CREEP * dt, CREEP_CAP)


## The place's name as the screen shows it: a city's "city, district" in the game's language.
static func city_place(map: String) -> String:
	if not (map in CityMap.CITIES):
		return ""
	var data := CityMap.load_data(map)
	var ar := TranslationServer.get_locale().begins_with("ar")
	var city := String(data.get("city_ar" if ar else "city", ""))
	var district := String(data.get("district_ar" if ar else "district", ""))
	return city if district == "" or district == city else "%s، %s" % [city, district] if ar else "%s, %s" % [city, district]


## The logo's rect on a screen `size` across: its top corner (the left in English, the right in
## Arabic), 150 px tall at 720.
static func logo_rect(size: Vector2, rtl: bool) -> Rect2:
	var k := size.y / 720.0
	var h := 150.0 * k
	var w := h * 773.0 / 893.0
	var m := 22.0 * k
	return Rect2(size.x - m - w if rtl else m, m, w, h)


func _process(dt: float) -> void:
	shown = 1.0 if progress >= 1.0 else step(shown, progress, dt)
	if _logo:
		var r := logo_rect(size, is_layout_rtl())
		_logo.position = r.position
		_logo.size = r.size
	_turn_slides(dt)


## Several pictures: each SLIDE seconds the next fades in over the one shown.
func _turn_slides(dt: float) -> void:
	if _pictures.size() < 2 or _slides.size() < 2:
		return
	_slide_t += dt
	var top := _slides[1]
	top.modulate.a = clampf((_slide_t - SLIDE) / FADE, 0.0, 1.0)
	if _slide_t < SLIDE + FADE:
		return
	# The faded-in one is now the one under; the next picture waits on top, clear.
	_slide_t = 0.0
	_at = (_at + 1) % _pictures.size()
	var under := _slides[0]
	under.texture = top.texture
	top.modulate.a = 0.0
	var nxt := String(_pictures[(_at + 1) % _pictures.size()])
	if ResourceLoader.exists(nxt):
		top.texture = load(nxt)


func _ready() -> void:
	layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	# (The line is a child, added last: a Control draws under its children.)
	var line := _Line.new()
	line.view = self
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(line))


class _Line extends Control:
	var view: LoadingView

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := LoadingView.bar_rect(size)
		draw_rect(r, LoadingView.TRACK)
		var w := r.size.x * view.shown
		# From the start side (the right in Arabic).
		var x := r.end.x - w if is_layout_rtl() else r.position.x
		draw_rect(Rect2(x, r.position.y, w, r.size.y), UITheme.ACCENT)
		# A bright head on the line's moving end.
		if w > 2.0 and view.shown < 1.0:
			var hx := x if is_layout_rtl() else x + w - 2.0
			draw_rect(Rect2(hx, r.position.y, 2.0, r.size.y), Color(1, 0.93, 0.75))
