extends TestCase
## The scoreboard's team lists and the end's number tiles (part 46).


func _rows(n: int, me_at := -1) -> Array:
	var out: Array = []
	for i in n:
		out.append({"name": "p%d" % i, "score": 100 - i, "kills": i, "deaths": 1, "me": i == me_at})
	return out


func test_fill_makes_a_row_a_player() -> void:
	var l := BoardList.make("match.friend", Color.CYAN)
	l.fill(_rows(4, 0), 12)
	check_eq(l.row_count(), 4, "four players, four rows")
	l.fill(_rows(2), 3)
	check_eq(l.row_count(), 2, "filled again: the old rows gone")
	l.fill([], 0)
	check_eq(l.row_count(), 0, "an empty team: no rows")
	l.free()


func test_score_in_the_header() -> void:
	var l := BoardList.make("match.foe", Color.RED)
	l.fill(_rows(1), 27)
	check_eq(l._score.text, Loc.num(27), "the team's score at the head")
	l.free()


func test_your_row_is_marked() -> void:
	var l := BoardList.make("match.friend", Color.CYAN)
	l.fill(_rows(3, 1), 0)
	var mine: PanelContainer = l._rows.get_child(1)
	var other: PanelContainer = l._rows.get_child(0)
	var sb_me: StyleBoxFlat = mine.get_theme_stylebox("panel")
	var sb_other: StyleBoxFlat = other.get_theme_stylebox("panel")
	check(sb_me.border_width_left + sb_me.border_width_right == 3, "your row: a gold strip")
	check(sb_other.border_width_left + sb_other.border_width_right == 0, "the others: none")
	l.free()


func test_stat_tile() -> void:
	var t := StatTile.make(Loc.num(7), "match.kills")
	check_eq(t.number.text, Loc.num(7), "the number on top")
	check(t.caption.text == "match.kills", "its name under it")
	t.free()
	var a := StatTile.make("+15", "match.xp_short", true)
	check(a.number.has_theme_color_override("font_color"), "the accent tile is gold")
	a.free()
