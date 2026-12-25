class_name ChallengesScreen
extends Control
## The challenges over the lobby: at one side the player's level, the days of play and what the
## stars are being saved for; beside it today's challenges and the week's. Everything paid is paid
## the moment it is done, so nothing here has to be collected in time, and nothing done is lost.

const EVENT_ICONS := {"kill": "gun", "headshot": "helmet", "revive": "squad", "match_played": "list", "match_won": "trophy",
	"story_won": "outfit", "flag_captured": "star", "hardpoint_held": "star", "last_squad": "squad", "caravan_saved": "bag",
	"falcon_spot": "chute", "bounty_claimed": "elite", "bounty_survived": "elite"}

## Asked to open the store (its side), and to choose the city of the day (its map).
signal wants_shop(tab: String)
signal wants_city(map: String)

var _side: VBoxContainer
var _today: VBoxContainer
var _week: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(dim))
	var pad := UIKit.margin(26, 18)
	add_child(UIKit.full_rect(pad))
	var cols := UIKit.hbox(14)
	cols.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	pad.add_child(cols)
	_side = _column(cols, 300, false)
	_today = _column(cols, 0, true)
	_week = _column(cols, 0, true)
	_fill()


func _column(into: Control, width: int, grows: bool) -> VBoxContainer:
	var p := RewardUI.plate()
	p.custom_minimum_size.x = width
	if grows:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(p)
	var col := UIKit.vbox(8)
	p.add_child(col)
	return col


func _fill() -> void:
	for c: VBoxContainer in [_side, _today, _week]:
		for n in c.get_children():
			c.remove_child(n)
			n.queue_free()
	var view := GameState.challenges_view()
	_fill_side(view)
	_fill_set(_today, "daily", view)
	_fill_set(_week, "weekly", view)


# --- The player's side ---------------------------------------------------------------------------

func _fill_side(view: Dictionary) -> void:
	_side.add_child(UIKit.label("challenges.title", &"Heading"))
	_side.add_child(RewardUI.amount(int(view["stars"]), &"Value"))
	_side.add_child(HSeparator.new())
	_side.add_child(level_block())
	_side.add_child(HSeparator.new())
	_side.add_child(_stamps(view["stamps"]))
	var goal := GameState.shop_goal()
	if not goal.is_empty():
		_side.add_child(HSeparator.new())
		_side.add_child(ShopScreen.goal_line(goal))
	_side.add_child(UIKit.spacer())
	var shop := UIKit.button("lobby.shop", func() -> void: wants_shop.emit("cities"), &"Small")
	shop.custom_minimum_size.y = 46
	_side.add_child(shop)
	var back := UIKit.button("common.back", func() -> void: queue_free(), &"Primary")
	back.custom_minimum_size.y = 58
	_side.add_child(back)


## The player's level, its name, how far to the next, and the next level that gives a look.
static func level_block() -> Control:
	var at := GameState.warrior_level()
	var level := int(at["level"])
	var col := UIKit.vbox(4)
	var top := UIKit.hbox(8)
	col.add_child(top)
	var n := UIKit.label(Loc.fmt("level.short", {"n": level}), &"Value", false)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(n)
	var title := UIKit.label(WarriorLevel.title_key(level), &"Body")
	title.add_theme_color_override("font_color", RewardUI.GOLD)
	top.add_child(title)
	if int(at["need"]) == 0:
		col.add_child(UIKit.label("level.max", &"Caption"))
		return col
	col.add_child(RewardUI.bar(int(at["into"]), int(at["need"])))
	col.add_child(UIKit.label(Loc.fmt("level.to_next", {"have": int(at["into"]), "need": int(at["need"])}), &"Caption", false))
	var levels: Dictionary = Shop.catalog()["levels"]
	var next := WarriorLevel.next_look(level, levels)
	if next > 0:
		var g := String(levels["grants"][next])
		var row := UIKit.hbox(8)
		row.add_child(RewardUI.picture({"grant": g}, 46.0))
		row.add_child(RewardUI.wrapped(Loc.fmt("level.next_look", {"n": next, "look": ShopScreen.grant_name(g)}), &"Caption", 3))
		col.add_child(row)
	return col


## The card of days played: seven places, each with what it pays.
func _stamps(card: Dictionary) -> Control:
	var col := UIKit.vbox(5)
	var top := UIKit.hbox(8)
	col.add_child(top)
	var head := UIKit.label("challenges.stamps", &"Eyebrow")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head)
	if card["today"]:
		var done := UIKit.label("challenges.stamped", &"Caption")
		done.add_theme_color_override("font_color", RewardUI.DONE)
		top.add_child(done)
	var row := UIKit.hbox(4)
	col.add_child(row)
	var pays: Array = card["rewards"]
	for i in pays.size():
		var place := Control.new()
		place.custom_minimum_size = Vector2(0, 50)
		place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		place.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var got := i < int(card["got"])
		var amount := int(pays[i])
		place.draw.connect(func() -> void:
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(7)
			sb.bg_color = Color(RewardUI.GOLD, 0.22) if got else Color(1, 1, 1, 0.05)
			sb.border_color = RewardUI.GOLD if got else Color(1, 1, 1, 0.16)
			sb.set_border_width_all(1)
			place.draw_style_box(sb, Rect2(Vector2.ZERO, place.size))
			var c := Vector2(place.size.x * 0.5, 17.0)
			if got:
				place.draw_polyline(PackedVector2Array([c + Vector2(-7, 0), c + Vector2(-2, 6), c + Vector2(8, -6)]), RewardUI.DONE, 3.0, true)
			else:
				RewardUI.draw_star(place, c, 9.0, RewardUI.STAR)
			place.draw_string(UITheme.font(false), Vector2(0, place.size.y - 8.0), Loc.num(amount), HORIZONTAL_ALIGNMENT_CENTER, place.size.x, 13, Color(1, 1, 1, 0.9)))
		row.add_child(place)
	var note := RewardUI.wrapped(tr("challenges.stamps_note"), &"Caption", 3)
	note.modulate.a = 0.75
	col.add_child(note)
	return col


# --- The sets ------------------------------------------------------------------------------------

func _fill_set(col: VBoxContainer, kind: String, view: Dictionary) -> void:
	var head := UIKit.hbox(8)
	col.add_child(head)
	var name := UIKit.label("challenges." + kind, &"Heading")
	name.add_theme_font_size_override("font_size", 22)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	var left := UIKit.label(RewardUI.digits(tr("challenges.resets_in") % time_text(int(view["%s_left" % kind]))), &"Caption", false)
	left.modulate.a = 0.7
	head.add_child(left)
	var bonus: Dictionary = view[kind + "_bonus"]
	if not bonus.is_empty():
		col.add_child(_bonus(kind, bonus))
	var rows := UIKit.vbox(8)
	var list: Array = view[kind]
	for i in list.size():
		var row: Dictionary = list[i]
		var can_change := kind == "daily" and int(view["rerolls_left"]) > 0 and not bool(row["done"]) and int(row["progress"]) == 0 and not bool(row["city"])
		rows.add_child(_row(row, i if can_change else -1))
	col.add_child(SettingsPanel.in_scroll(rows, 0.0))
	if kind == "daily":
		var note := RewardUI.wrapped(tr("challenges.no_loss"), &"Caption")
		note.modulate.a = 0.7
		col.add_child(note)


## The set's extra: how many of it are done of those it asks, and its stars.
func _bonus(kind: String, bonus: Dictionary) -> Control:
	var done := bool(bonus["done"])
	var p := RewardUI.plate(Color(RewardUI.DONE if done else RewardUI.GOLD, 0.6), 10, 10, Color(0.16, 0.13, 0.06, 0.85))
	var col := UIKit.vbox(5)
	p.add_child(col)
	var row := UIKit.hbox(8)
	col.add_child(row)
	row.add_child(RewardUI.wrapped(RewardUI.digits(Challenges.words("challenge.bonus_" + kind, int(bonus["need"]))), &"Body"))
	row.add_child(_paid(done, int(bonus["reward"])))
	col.add_child(RewardUI.bar(int(bonus["have"]), int(bonus["need"]), RewardUI.DONE if done else RewardUI.GOLD, 7.0))
	return p


## What a line pays, or that it is done.
func _paid(done: bool, stars: int) -> Control:
	if not done:
		return RewardUI.amount(stars, &"Body", RewardUI.STAR, true)
	var l := UIKit.label("challenges.done", &"Body")
	l.add_theme_color_override("font_color", RewardUI.DONE)
	return l


func _row(row: Dictionary, change: int) -> Control:
	var done := bool(row["done"])
	var p := RewardUI.plate(Color(RewardUI.DONE, 0.45) if done else Color(1, 1, 1, 0.1), 9, 10, Color(0.1, 0.11, 0.12, 0.9))
	var line := UIKit.hbox(10)
	p.add_child(line)
	line.add_child(_icon(row))
	var col := UIKit.vbox(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(col)
	if bool(row["city"]):
		var tag := UIKit.label("challenges.city_day", &"Caption")
		tag.add_theme_color_override("font_color", RewardUI.GOLD)
		col.add_child(tag)
	var top := UIKit.hbox(8)
	col.add_child(top)
	top.add_child(RewardUI.wrapped(RewardUI.digits(Challenges.words(row["text"], int(row["count"]))), &"Body"))
	top.add_child(_paid(done, int(row["reward"])))
	if bool(row["city"]):
		if not done:
			var map := String(row["id"]).substr(2)
			var go := UIKit.button("challenges.go_city", func() -> void: wants_city.emit(map), &"Small")
			go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			col.add_child(go)
		return p
	var bottom := UIKit.hbox(8)
	col.add_child(bottom)
	bottom.add_child(RewardUI.bar(int(row["progress"]), int(row["count"]), RewardUI.DONE if done else RewardUI.GOLD, 7.0))
	bottom.add_child(UIKit.label("%s / %s" % [Loc.num(int(row["progress"])), Loc.num(int(row["count"]))], &"Caption", false))
	if change >= 0:
		bottom.add_child(UIKit.button("challenges.reroll", func() -> void:
			GameState.challenge_reroll(change)
			_fill(), &"Ghost"))
	return p


## A round drawing of what the challenge asks; the city of the day's own pattern.
func _icon(row: Dictionary) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(44, 44)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.clip_contents = true
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var city := bool(row["city"])
	var tex := CityLooks.gun_pattern("gk_" + String(row["id"]).substr(2)) if city else RoundIcon.atlas()
	c.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, c.size)
		if tex == null:
			return
		if city:
			c.draw_texture_rect_region(tex, r, Rect2(0, 0, 128, 128))
			c.draw_rect(r, RewardUI.GOLD, false, 2.0)
			return
		c.draw_texture_rect_region(tex, r, RoundIcon.cell("ring"), Color(1, 1, 1, 0.8))
		c.draw_texture_rect_region(tex, r, RoundIcon.cell(String(EVENT_ICONS.get(String(row["event"]), "star"))), Color(1, 1, 1, 0.92)))
	return c


## Seconds as "2 days 5 h" or "5 h 12 min".
static func time_text(sec: int) -> String:
	var h := sec / 3600
	if h >= 24:
		return TranslationServer.translate("challenges.days") % [h / 24, h % 24]
	return TranslationServer.translate("challenges.hours") % [h, (sec % 3600) / 60]
