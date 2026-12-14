class_name WarBriefCard
extends PanelContainer
## The war chapter's briefing on the loading screen (part 44; the owner, Dec 14: the war mode's
## stories), as the phone shooters brief a mission while its map loads: which war and city, the
## chapter's number and its name big, the five chapter bars, the story of what happened, and the
## objective in gold. A dark see-through ground with a gold strip on the reading side.

const WIDTH := 0.36   # of the screen's width
var city := ""
var chapter := 1
var won := 0


## The card for `chapter` (1..) of the war in the city called `city_name`, with `won_chapters`
## won there before.
static func make(city_name: String, chapter_n: int, won_chapters: int) -> WarBriefCard:
	var c := WarBriefCard.new()
	c.city = city_name
	c.chapter = clampi(chapter_n, 1, WarCampaign.CHAPTERS)
	c.won = clampi(won_chapters, 0, WarCampaign.CHAPTERS)
	c._build()
	return c


## The chapter's title split into its number and its name ("الفصل التالت", "قلب السوق").
static func title_parts(chapter_n: int) -> PackedStringArray:
	var parts := TranslationServer.translate(WarCampaign.title_key(chapter_n)).split(" · ", true, 1)
	if parts.size() < 2:
		parts.append("")
	return parts


static func goal_key(chapter_n: int) -> String:
	return "war.goal.%d" % clampi(chapter_n, 1, WarCampaign.CHAPTERS)


func _build() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rtl := Loc.is_rtl()
	var ground := StyleBoxFlat.new()
	ground.bg_color = Color(0.03, 0.03, 0.03, 0.62)
	ground.border_color = UITheme.ACCENT
	if rtl:
		ground.border_width_right = 3
	else:
		ground.border_width_left = 3
	ground.set_corner_radius_all(4)
	ground.content_margin_left = 22
	ground.content_margin_right = 22
	ground.content_margin_top = 16
	ground.content_margin_bottom = 18
	add_theme_stylebox_override("panel", ground)
	var col := UIKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var parts := title_parts(chapter)
	var eyebrow := UIKit.label(Loc.fmt("war.brief_eyebrow", {"city": city}), &"Caption", false)
	eyebrow.name = "Eyebrow"
	eyebrow.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
	var number := UIKit.label(parts[0], &"Body", false)
	number.name = "Number"
	number.add_theme_color_override("font_color", UITheme.ACCENT)
	number.add_theme_font_size_override("font_size", 17)
	var title := UIKit.label(parts[1], &"Heading", false)
	title.name = "Title"
	title.add_theme_font_override("font", UITheme.font(true))
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("outline_size", 4)
	for l: Label in [eyebrow, number, title]:
		col.add_child(l)
	var pips := ChapterPips.make(won, WarCampaign.CHAPTERS)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pips)
	var won_l := UIKit.label(Loc.fmt("war.brief_won", {"n": won, "all": WarCampaign.CHAPTERS}), &"Caption", false)
	won_l.add_theme_color_override("font_color", Color(0.72, 0.7, 0.66))
	col.add_child(won_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	col.add_child(gap)
	var story := UIKit.label(Loc.fmt(WarCampaign.story_key(chapter), {"city": city}), &"Body", false)
	story.name = "Story"
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.add_theme_font_size_override("font_size", 16)
	story.add_theme_color_override("font_color", Color(0.93, 0.91, 0.86))
	story.add_theme_constant_override("line_spacing", 4)
	col.add_child(story)
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 6
	col.add_child(gap2)
	var goal := UIKit.label(tr("war.goal_label") + ": " + tr(goal_key(chapter)), &"Body", false)
	goal.name = "Goal"
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	goal.add_theme_color_override("font_color", UITheme.ACCENT)
	goal.add_theme_font_size_override("font_size", 17)
	col.add_child(goal)
	for l: Label in [eyebrow, number, title, won_l, story, goal]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if rtl else HORIZONTAL_ALIGNMENT_LEFT
	pips.size_flags_horizontal = Control.SIZE_SHRINK_END if rtl else Control.SIZE_SHRINK_BEGIN


## Puts the card on the reading side of a screen, below the logo and above the place's name
## (laid out left to right, its lines set to the reading side: the screens mirror a lone panel).
func place_on(screen: Control) -> void:
	var rtl := Loc.is_rtl()
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	anchor_top = 0.27
	anchor_bottom = 0.27
	offset_top = 0.0
	grow_vertical = Control.GROW_DIRECTION_END
	if rtl:
		anchor_left = 1.0 - WIDTH
		anchor_right = 1.0
		offset_left = -36.0
		offset_right = -36.0
	else:
		anchor_left = 0.0
		anchor_right = WIDTH
		offset_left = 36.0
		offset_right = 36.0
	screen.add_child(self)
