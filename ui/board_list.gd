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

var color := Color.WHITE
var _name: Label
var _score: Label
var _rows: VBoxContainer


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
	add_child(_row(["#", "match.name", "match.score", "match.kills", "match.deaths"], true, false, 0))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	add_child(_rows)


## The rows: each {"name", "score", "kills", "deaths", "me"}, best first; `team_score` over them.
func fill(rows: Array, team_score: int) -> void:
	_score.text = Loc.num(team_score)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in rows.size():
		var r: Dictionary = rows[i]
		_rows.add_child(_row([Loc.num(i + 1), String(r["name"]), Loc.num(r["score"]), Loc.num(r["kills"]), Loc.num(r["deaths"])], false, bool(r.get("me", false)), i))


func row_count() -> int:
	return _rows.get_child_count()


func _row(cells: Array, heads: bool, me: bool, i: int) -> Control:
	var rtl := Loc.is_rtl()
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	if heads:
		sb.bg_color = Color(0, 0, 0, 0)
	elif me:
		sb.bg_color = Color(YOU, 0.2)
		sb.border_color = YOU
		if rtl:
			sb.border_width_right = 3
		else:
			sb.border_width_left = 3
	else:
		sb.bg_color = Color(1, 1, 1, 0.07 if i % 2 == 0 else 0.03)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	box.add_theme_stylebox_override("panel", sb)
	box.custom_minimum_size.y = 18.0 if heads else ROW_H
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	box.add_child(line)
	for j in cells.size():
		var l := UIKit.label(String(cells[j]), &"Caption" if heads else &"Body", heads and j > 0)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if heads:
			l.modulate.a = 0.6
		if j == 0:
			l.custom_minimum_size.x = RANK_W
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if not heads:
				l.add_theme_color_override("font_color", YOU if me else Color(1, 1, 1, 0.55))
		elif j == 1:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			if me and not heads:
				l.add_theme_color_override("font_color", YOU)
				l.add_theme_font_override("font", UITheme.font(true))
		else:
			l.custom_minimum_size.x = COL_W
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if j == 2 and not heads:
				l.add_theme_font_override("font", UITheme.font(true))
		line.add_child(l)
	return box
