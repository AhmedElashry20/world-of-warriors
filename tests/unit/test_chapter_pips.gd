extends TestCase
## The war cards' chapter bars (ChapterPips): one per chapter, in the reading order.


func test_bars_follow_the_chapters() -> void:
	var p := ChapterPips.make(2, 5)
	p.size = p.custom_minimum_size
	check(p.won == 2 and p.all == 5, "two of five won")
	check(p.custom_minimum_size.x >= 5 * ChapterPips.BAR.x, "room for five bars")
	var first := p.bar_rect(0)
	var last := p.bar_rect(4)
	if Loc.is_rtl():
		check(first.position.x > last.position.x, "the first chapter on the right in Arabic")
	else:
		check(first.position.x < last.position.x, "the first chapter on the left in English")
	check(ChapterPips.make(9, 5).won == 5, "never more than the chapters")
	p.free()
