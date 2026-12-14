class_name BoardList
extends VBoxContainer
## One team on the scoreboard (part 46; the owner, Dec 14: the screens to PUBG's level), as the
## phone shooters draw theirs: the team's name in its colour with its score big at the far end, a
## row of small column names, then a row a player on a faint stripe (every other a little lighter),
## the place number first; your own row lit gold with a gold strip on the reading side.

const COL_W := 64.0
const RANK_W := 26.0
const ROW_H := 27.0
const YOU := Color(0.886, 0.69, 0.29)
const HEAD_H := 21.0
const ROW_GAP := 2.0
const PAD := 8.0
const SEP := 6.0
const BODY := 18
const CAPTION := 15

var color := Color.WHITE
var _name: Label
var _score: Label
var _list: Control
var _data: Array = []


static func make(team_key: String, team_color: Color) -> BoardList:
	var l := BoardList.new()
	l.color = team_color
	l._build(team_key)
	return l


func _build(team_key: String) -> void:
	add_theme_constant_override("separation", 3)
	custom_minimum_size.x = 340
	# The team and its score: a thin bar of its colour under them.
	var head := HBoxContainer.new()
	add_child(head)
	_name = UIKit.label(team_key, &"Body")
	_name.add_theme_color_override("font_color", color)
	_name.add_theme_font_override("font", UITheme.font(true))
	_name.add_theme_font_size_override("font_size", 18)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	head.add_child(_name)
	_score = UIKit.label("", &"Heading", false)
	_score.add_theme_color_override("font_color", color)
	_score.add_theme_font_size_override("font_size", 28)
	head.add_child(_score)
	var bar := ColorRect.new()
	bar.color = Color(color, 0.75)
	bar.custom_minimum_size.y = 2
	add_child(bar)
	# The column names and the rows: one control that draws them all (part 49), in passes, every
	# stripe first, then the plain words, then the bold ones, so the phone draws a list in a few
	# calls. As a panel and five labels a row, the open board cost about 75 draw calls.
	_list = Control.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.draw.connect(_draw_list)
	_list.resized.connect(_list.queue_redraw)
	add_child(_list)
	_list.custom_minimum_size.y = HEAD_H


## The rows: each {"name", "score", "kills", "deaths", "me"}, best first; `team_score` over them.
func fill(rows: Array, team_score: int) -> void:
	_score.text = Loc.num(team_score)
	_data = rows.duplicate()
	_list.custom_minimum_size.y = HEAD_H + rows.size() * (ROW_H + ROW_GAP)
	_list.queue_redraw()


func row_count() -> int:
	return _data.size()


## How row `i` looks: its stripe's colour and whether it has the gold strip (your own).
func row_look(i: int) -> Dictionary:
	var me := bool(_data[i].get("me", false))
	if me:
		return {"fill": Color(YOU, 0.2), "strip": true}
	return {"fill": Color(1, 1, 1, 0.07 if i % 2 == 0 else 0.03), "strip": false}


## The cells of a row, left to right in English (mirrored in Arabic): [x, width] for the place,
## the name and the three numbers.
static func cells(w: float) -> Array:
	var name_w := maxf(w - 2.0 * PAD - RANK_W - 3.0 * COL_W - 4.0 * SEP, 40.0)
	var out: Array = [[PAD, RANK_W], [PAD + RANK_W + SEP, name_w]]
	var x := PAD + RANK_W + SEP + name_w + SEP
	for k in 3:
		out.append([x, COL_W])
		x += COL_W + SEP
	return out


func _draw_list() -> void:
	var rtl := Loc.is_rtl()
	var w := _list.size.x
	var font := UITheme.font()
	var bold := UITheme.font(true)
	var cs := cells(w)
	var at := func(k: int) -> Vector2:
		var c: Array = cs[k]
		return Vector2(w - float(c[0]) - float(c[1]) if rtl else float(c[0]), float(c[1]))
	var plain: Array = []
	var strong: Array = []
	# The column names.
	var heads := ["#", tr("match.name"), tr("match.score"), tr("match.kills"), tr("match.deaths")]
	for k in heads.size():
		var x: Vector2 = at.call(k)
		plain.append([heads[k], Rect2(x.x, 0, x.y, HEAD_H), CAPTION, Color(UITheme.MUTED, 0.6), HORIZONTAL_ALIGNMENT_CENTER if k != 1 else _start(rtl)])
	# The stripes.
	for i in _data.size():
		var y := HEAD_H + i * (ROW_H + ROW_GAP)
		var look := row_look(i)
		_list.draw_rect(Rect2(0, y, w, ROW_H), look["fill"])
		if look["strip"]:
			_list.draw_rect(Rect2(w - 3.0 if rtl else 0.0, y, 3.0, ROW_H), YOU)
		var r: Dictionary = _data[i]
		var me := bool(r.get("me", false))
		var x0: Vector2 = at.call(0)
		plain.append([Loc.num(i + 1), Rect2(x0.x, y, x0.y, ROW_H), BODY, YOU if me else Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER])
		var x1: Vector2 = at.call(1)
		(strong if me else plain).append([String(r["name"]), Rect2(x1.x, y, x1.y, ROW_H), BODY, YOU if me else UITheme.INK, _start(rtl)])
		var nums := [Loc.num(r["score"]), Loc.num(r["kills"]), Loc.num(r["deaths"])]
		for k in 3:
			var xk: Vector2 = at.call(2 + k)
			(strong if k == 0 else plain).append([nums[k], Rect2(xk.x, y, xk.y, ROW_H), BODY, UITheme.INK, HORIZONTAL_ALIGNMENT_CENTER])
	for item: Array in plain:
		_word(font, item)
	for item: Array in strong:
		_word(bold, item)


func _start(rtl: bool) -> HorizontalAlignment:
	return HORIZONTAL_ALIGNMENT_RIGHT if rtl else HORIZONTAL_ALIGNMENT_LEFT


## One word in its cell [text, rect, size, colour, alignment], centred on the line, cut with an
## ellipsis when longer than the cell (a long name).
func _word(font: Font, item: Array) -> void:
	var text: String = item[0]
	var box: Rect2 = item[1]
	var fs: int = item[2]
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.size.x:
		while text.length() > 1 and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > box.size.x:
			text = text.left(text.length() - 1)
		text += "…"
	var base := box.position.y + (box.size.y - font.get_height(fs)) * 0.5 + font.get_ascent(fs)
	_list.draw_string(font, Vector2(box.position.x, base), text, item[4], box.size.x, fs, item[3])
