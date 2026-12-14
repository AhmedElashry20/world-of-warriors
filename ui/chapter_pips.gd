class_name ChapterPips
extends Control
## A war campaign's chapters as a row of short bars under its city card: gold for each chapter
## won, the next one outlined, the rest dim; all gold with a soft glow once the city is free.
## Drawn as plain rects (one draw call for the row), from the reading side.

const BAR := Vector2(26, 4)
const GAP := 5.0

var won := 0
var all := 5


static func make(won_chapters: int, chapters: int) -> ChapterPips:
	var p := ChapterPips.new()
	p.won = clampi(won_chapters, 0, chapters)
	p.all = chapters
	p.custom_minimum_size = Vector2(chapters * (BAR.x + GAP), BAR.y + 8)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END if Loc.is_rtl() else Control.SIZE_SHRINK_BEGIN
	return p


## Bar i's place, counted from the reading side (the right in Arabic).
func bar_rect(i: int) -> Rect2:
	var x := i * (BAR.x + GAP)
	if Loc.is_rtl():
		x = size.x - x - BAR.x
	return Rect2(Vector2(x, 4), BAR)


func _draw() -> void:
	var gold := Color("e2b04a")
	var free := won >= all
	for i in all:
		var r := bar_rect(i)
		if i < won:
			if free:
				draw_rect(r.grow(1.5), Color(gold, 0.25))
			draw_rect(r, gold)
		elif i == won:
			draw_rect(r, Color(1, 1, 1, 0.18))
			draw_rect(r, Color(gold, 0.9), false, 1.0)
		else:
			draw_rect(r, Color(1, 1, 1, 0.18))
