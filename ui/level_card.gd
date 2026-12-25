class_name LevelCard
extends Control
## The levels reached since the lobby was last seen: a card over it once, with the level, its name
## and what it paid (already the player's: there is nothing to collect). One card however many
## levels; the looks they gave shown, a tap to go on.

signal closed

var news: Array = []


static func make(level_news: Array) -> LevelCard:
	var c := LevelCard.new()
	c.news = level_news
	return c


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(dim))
	var mid := CenterContainer.new()
	add_child(UIKit.full_rect(mid))
	var p := RewardUI.plate(RewardUI.GOLD, 26, 16, Color(0.07, 0.08, 0.09, 0.96))
	p.custom_minimum_size.x = 420
	mid.add_child(p)
	var col := UIKit.vbox(10)
	col.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	p.add_child(col)
	var level := int((news[-1] as Dictionary)["level"])
	var stars := 0
	var looks: Array[String] = []
	for n: Dictionary in news:
		stars += int(n["stars"])
		if String(n["grant"]) != "":
			looks.append(String(n["grant"]))
	for row: Array in [[Loc.fmt("level.up", {"n": level}), &"Title", Color.WHITE], [TranslationServer.translate(WarriorLevel.title_key(level)), &"Heading", RewardUI.GOLD]]:
		var l := UIKit.label(row[0], row[1], false)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", row[2])
		col.add_child(l)
	var pay := RewardUI.amount(stars, &"Value", RewardUI.STAR, true)
	pay.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(pay)
	if not looks.is_empty():
		var pics := UIKit.hbox(12)
		pics.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(pics)
		for g: String in looks.slice(-3):
			var one := UIKit.vbox(4)
			one.add_child(RewardUI.picture({"grant": g}, 130.0))
			var name := RewardUI.wrapped(ShopScreen.grant_name(g), &"Caption", 2, HORIZONTAL_ALIGNMENT_CENTER)
			name.custom_minimum_size.x = 130
			one.add_child(name)
			pics.add_child(one)
	var ok := UIKit.button("level.great", _done, &"Primary")
	ok.custom_minimum_size.y = 58
	col.add_child(ok)
	UIKit.fade_in(self, 0.0)
	p.scale = Vector2.ONE * 0.92
	p.resized.connect(func() -> void: p.pivot_offset = p.size * 0.5)
	create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(p, "scale", Vector2.ONE, 0.3)


func _done() -> void:
	closed.emit()
	queue_free()
