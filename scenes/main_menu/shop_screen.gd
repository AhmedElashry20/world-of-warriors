class_name ShopScreen
extends Control
## The store (the owner, Dec 17: "فين المتاجر اما انا هربح ازاي"): laid out as the wardrobe, the
## soldier in the middle wearing whatever is touched, the tabs down the left (the owner, Dec 18:
## civilian clothes, military clothes, the weapon's paint; then the season pass and gold) and their
## cards on the right, sets over pieces, with what is chosen and its price at the bottom.
## Cosmetics only; gold cannot be bought yet (Billing).
##
## Every card shows a picture of the thing itself (ShopPictures) and its whole price. The cities'
## side comes first: each city's look, bought with the stars play earns. A look too dear for now can
## be made the goal: how far to it is shown here, on the challenges and after a match. Buying asks
## once, with what will be left; nothing here counts down, runs out or is drawn by chance.

const GOLD := Color("e0b35a")
const TABS := [["cities", "globe", "shop.tab_cities"], ["civilian", "shirt", "shop.tab_civilian"], ["military", "helmet", "shop.tab_military"],
	["weapons", "gun", "shop.tab_weapons"], ["chutes", "chute", "shop.tab_chutes"], ["pass", "star", "shop.tab_pass"],
	["gold", "elite", "shop.tab_gold"]]

var stage: LobbyStage
var tab := "cities"
## The city whose looks are shown (the lobby's own at first).
static var city := ""
var _coins: VBoxContainer
var _title: Label
var _list: Container
var _scroll: Control
var _bar: VBoxContainer
var _goal_box: VBoxContainer
var _said := ""
var _chosen := ""
var _icons: Array[RoundIcon] = []
var _note: Label


static func make(on_stage: LobbyStage, first_tab := "cities") -> ShopScreen:
	var s := ShopScreen.new()
	s.stage = on_stage
	s.tab = first_tab if first_tab in Shop.SIDES or first_tab in ["pass", "gold"] else "cities"
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


func _ready() -> void:
	var pad := UIKit.margin(26, 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(pad))
	pad.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var cols := UIKit.hbox(16)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(cols)

	# The left: the title, the coins, the tabs, back.
	var left := glass_panel()
	left.custom_minimum_size.x = 230
	cols.add_child(left)
	var lcol := UIKit.vbox(12)
	left.add_child(lcol)
	lcol.add_child(UIKit.label("shop.title", &"Heading"))
	_coins = UIKit.vbox(4)
	lcol.add_child(_coins)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	lcol.add_child(grid)
	for row: Array in TABS:
		var t: String = row[0]
		var icon := RoundIcon.make(row[1], tr(row[2]), func() -> void: _open(t))
		icon.set_meta("tab", t)
		_icons.append(icon)
		grid.add_child(icon)
	lcol.add_child(UIKit.spacer())
	_goal_box = UIKit.vbox(4)
	lcol.add_child(_goal_box)
	var back := UIKit.button("common.back", func() -> void: queue_free(), &"Primary")
	back.custom_minimum_size.y = 64
	lcol.add_child(back)

	# The middle: the soldier, turned by a finger.
	var mid := UIKit.spacer()
	mid.mouse_filter = Control.MOUSE_FILTER_STOP
	mid.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenDrag:
			stage.spin((e as InputEventScreenDrag).relative.x)
		elif e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
			stage.spin((e as InputEventMouseMotion).relative.x))
	cols.add_child(mid)

	# The right: the cards, and the bar with what is chosen.
	var right := glass_panel()
	right.custom_minimum_size.x = 440
	cols.add_child(right)
	var rcol := UIKit.vbox(10)
	right.add_child(rcol)
	rcol.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	lcol.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	_title = UIKit.label("", &"Eyebrow", false)
	rcol.add_child(_title)
	_note = UIKit.label("", &"Caption", false)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.visible = false
	rcol.add_child(_note)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_scroll = SettingsPanel.in_scroll(_list, 0.0)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rcol.add_child(_scroll)
	_bar = UIKit.vbox(6)
	rcol.add_child(_bar)
	tree_exiting.connect(func() -> void:
		ShopPictures.forget()
		if is_instance_valid(stage):
			stage.show_chute("")
			stage.dress(Settings.outfit))
	_open(tab)


static func glass_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.07, 0.82)
	sb.border_color = Color(1, 1, 1, 0.14)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _show_coins() -> void:
	for c in _coins.get_children():
		c.queue_free()
	_coins.add_child(RewardUI.amount(GameState.shop_stars(), &"Value"))
	var elite := int(GameState.shop_state()["gold"])
	if elite > 0 or Billing.available():
		_coins.add_child(RewardUI.amount(elite, &"Body", RewardUI.STAR, false, true))
	for c in _goal_box.get_children():
		c.queue_free()
	var g := GameState.shop_goal()
	if g.is_empty():
		var earn := RewardUI.wrapped(tr("shop.earn"), &"Caption", 3)
		earn.modulate.a = 0.8
		_goal_box.add_child(earn)
	else:
		_goal_box.add_child(goal_line(g))


## The goal in a line: its name, a bar and how many stars of its price are held.
static func goal_line(g: Dictionary) -> Control:
	var item: Dictionary = Shop.catalog()["by_id"][String(g["id"])]
	var box := UIKit.vbox(3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(RewardUI.wrapped(Loc.fmt("shop.goal", {"look": grant_name(String(item["grant"]))}), &"Caption"))
	box.add_child(RewardUI.bar(int(g["have"]), int(g["price"])))
	var ready := int(g["have"]) >= int(g["price"])
	var l := UIKit.label(TranslationServer.translate("shop.goal_ready") if ready else Loc.fmt("shop.have_of", {"have": int(g["have"]), "need": int(g["price"])}), &"Caption", false)
	l.add_theme_color_override("font_color", RewardUI.DONE if ready else RewardUI.STAR)
	box.add_child(l)
	return box


func _open(t: String) -> void:
	tab = t
	for i in _icons:
		i.set_selected(i.get_meta("tab") == t)
	_chosen = ""
	stage.dress(Settings.outfit)
	stage.focus = ""
	stage.show_chute(String(Settings.outfit.get("chute", "default")) if t == "chutes" else "")
	_show_coins()
	for c in _list.get_children():
		c.queue_free()
	_note.visible = false
	_bar.visible = false
	match t:
		"cities":
			_fill_cities()
		"civilian", "military", "weapons", "chutes":
			_title.text = tr("shop.tab_" + t)
			_fill_items(t)
		"pass":
			_fill_pass()
		"gold":
			_fill_gold()


# --- The cities ----------------------------------------------------------------------------------

## A city's own pattern on a chip each, then the chosen city's looks: the outfit first.
func _fill_cities() -> void:
	if not city in CityLooks.CITIES:
		city = CityLooks.of_map(Settings.lobby_map)
		if city == "":
			city = CityLooks.CITIES[0]
	_title.text = TranslationServer.translate(Outfits.label_key("k_" + city))
	_note.text = tr("shop.cities_note")
	_note.visible = true
	var chips := GridContainer.new()
	chips.columns = 6
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	_list.add_child(chips)
	for c: String in CityLooks.CITIES:
		chips.add_child(_city_chip(c))
	var grid := _grid()
	for item: Dictionary in Shop.catalog()["items"]:
		if String(item["tab"]) == "cities" and city_of(String(item["grant"])) == city:
			grid.add_child(_card(item))
	_list.add_child(grid)


## The city grant `g` belongs to ("" none).
static func city_of(g: String) -> String:
	return CityLooks.city_of(g.substr(g.find(":") + 1))


func _city_chip(c: String) -> Button:
	var b := Button.new()
	UIKit.press_feel(b, 0.95)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(61, 58)
	b.clip_contents = true
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var tex := CityLooks.gun_pattern("gk_" + c)
	var on := c == city
	b.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, b.size)
		# (Half the tile: at this size the whole of it was a blur.)
		b.draw_texture_rect_region(tex, r, Rect2(0, 0, 128, 128.0 * b.size.y / b.size.x), Color.WHITE if on else Color(0.72, 0.72, 0.72))
		b.draw_rect(Rect2(0, b.size.y - 20.0, b.size.x, 20.0), Color(0.03, 0.04, 0.05, 0.82))
		b.draw_rect(r.grow(-1.0), GOLD if on else Color(1, 1, 1, 0.18), false, 2.0 if on else 1.0)
		b.draw_string(UITheme.font(on), Vector2(0, b.size.y - 6.0), TranslationServer.translate("city." + c), HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 11, Color(1, 1, 1, 0.95)))
	b.pressed.connect(func() -> void:
		GameState.ui_sound("click")
		city = c
		_open("cities"))
	return b


static func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	return grid


# --- Outfits and pieces --------------------------------------------------------------------------

func _fill_items(t: String) -> void:
	# The civilian bodies first (whole people in their own clothes), then the whole outfits, then
	# the pieces (the weapon's paints are all pieces).
	for kind: String in ["body", "set", "piece"]:
		var grid := _grid()
		for item: Dictionary in Shop.catalog()["items"]:
			if String(item["tab"]) == t and kind_of(String(item["grant"])) == kind:
				grid.add_child(_card(item))
		if grid.get_child_count() == 0:
			grid.free()
			continue
		if not t in ["weapons", "chutes"]:
			var head := UIKit.label({"body": "shop.head_bodies", "set": "shop.head_sets"}.get(kind, "shop.head_pieces"), &"Caption")
			head.modulate.a = 0.75
			_list.add_child(head)
		_list.add_child(grid)


## A grant's group on its side: a civilian body (Outfits.BODIES, a top that is a whole person),
## a whole outfit, or a piece.
static func kind_of(grant: String) -> String:
	if grant.begins_with("set:"):
		return "set"
	if grant.begins_with("top:") and Outfits.BODIES.has(grant.substr(4)):
		return "body"
	return "piece"


## The store's side that sells item `id` (its tab).
static func tab_of(id: String) -> String:
	return String((Shop.catalog()["by_id"] as Dictionary).get(id, {}).get("tab", "military"))


## The colours a grant shows as four bands: a piece's own four tones, an outfit's top, trousers,
## boots and face.
static func bands(grant: String) -> Array[Color]:
	var out: Array[Color] = []
	if grant.begins_with("set:"):
		var o := Outfits.of_set(grant.substr(4))
		for slot: String in ["top", "pants", "shoes", "face"]:
			out.append(Outfits.swatch(slot, String(o[slot])))
		return out
	var slot := grant.substr(0, grant.find(":"))
	var s := Outfits.stops(slot, grant.substr(grant.find(":") + 1))
	for k in 4:
		out.append(Color(String(s[k])) if s.size() == 4 else Color.GRAY)
	return out


## What a grant is called: an outfit's name, a piece's colour and slot, or a paint's own name (the
## weapon's and the parachute's sides sell nothing else, so the slot is not repeated on each card).
static func grant_name(grant: String) -> String:
	if grant.begins_with("set:"):
		return TranslationServer.translate("wardrobe.set_" + grant.substr(4))
	var slot := grant.substr(0, grant.find(":"))
	if (slot in ["gun", "chute"] and city_of(grant) == "") or kind_of(grant) == "body":
		return TranslationServer.translate(Outfits.label_key(grant.substr(grant.find(":") + 1)))
	return Loc.fmt("shop.city_piece" if city_of(grant) != "" else "shop.piece", {"piece": TranslationServer.translate(Outfits.label_key(grant.substr(grant.find(":") + 1))),
		"slot": TranslationServer.translate("wardrobe.slot_" + slot)})


static func price_text(item: Dictionary) -> String:
	if int(item["stars"]) > 0:
		return Loc.fmt("shop.price_stars", {"n": int(item["stars"])})
	return Loc.fmt("shop.price_gold", {"n": int(item["gold"])})


## A card's picture: across its top, a little in from the edge.
static func card_picture(grant: String) -> Control:
	var pic := RewardUI.picture({"grant": grant}, 0.0)
	pic.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	pic.offset_left = 4.0
	pic.offset_right = -4.0
	pic.offset_top = 4.0
	pic.offset_bottom = 124.0
	return pic


## What the card says of a city's look, its city being chosen above: the outfit's name, else the
## slot's alone.
static func short_name(grant: String) -> String:
	if city_of(grant) == "" or grant.begins_with("set:"):
		return grant_name(grant)
	return TranslationServer.translate("wardrobe.slot_" + grant.get_slice(":", 0))


func _card(item: Dictionary) -> Button:
	var state := GameState.shop_state()
	var owned := Shop.owns_item(state, item)
	var grant := String(item["grant"])
	var id := String(item["id"])
	var b := Button.new()
	b.name = "Card_" + id
	UIKit.press_feel(b, 0.97)
	b.custom_minimum_size = Vector2(128, 180)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.12, 0.9)
	sb.set_corner_radius_all(10)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_child(card_picture(grant))
	# (The chosen card's ring over the picture; drawn again at each choice, the card is not made anew.)
	var ring := Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(UIKit.full_rect(ring))
	ring.draw.connect(func() -> void:
		var on := id == _chosen
		var rs := StyleBoxFlat.new()
		rs.draw_center = false
		rs.border_color = GOLD if on else Color(1, 1, 1, 0.12)
		rs.set_border_width_all(3 if on else 1)
		rs.set_corner_radius_all(10)
		ring.draw_style_box(rs, Rect2(Vector2.ZERO, ring.size)))
	b.set_meta("ring", ring)
	var col := UIKit.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	col.offset_top = -55.0
	col.offset_bottom = -3.0
	col.offset_left = 4.0
	col.offset_right = -4.0
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# (On two lines, then cut with an ellipsis: one clipped line cut the long names mid-word, "قميص
	# بلون رمادي الصـ", the playtest, Dec 19.)
	var name_l := RewardUI.wrapped(short_name(grant), &"Caption", 2, HORIZONTAL_ALIGNMENT_CENTER)
	name_l.add_theme_font_size_override("font_size", 13)
	name_l.add_theme_constant_override("line_spacing", -4)
	col.add_child(name_l)
	if owned:
		var have := UIKit.label("shop.owned", &"Caption")
		have.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		have.add_theme_color_override("font_color", RewardUI.DONE)
		have.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(have)
	else:
		var price := RewardUI.amount(Shop.price_now(state, item), &"Caption", RewardUI.STAR, false, int(item["gold"]) > 0)
		price.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(price)
	b.add_child(col)
	b.pressed.connect(func() -> void:
		GameState.ui_sound("click")
		_choose(id))
	return b


## Shows item `id` on the soldier and in the bar.
func _choose(id: String) -> void:
	_chosen = id
	_said = ""
	var item: Dictionary = Shop.catalog()["by_id"][id]
	var tried := try_on(Settings.outfit, String(item["grant"]))
	stage.dress(tried)
	var slot := String(item["grant"]).get_slice(":", 0)
	stage.focus = slot if slot in ["top", "pants", "shoes", "head", "face", "gun"] and kind_of(String(item["grant"])) == "piece" else ""
	if slot == "chute" or tab == "cities":
		stage.show_chute(String(tried["chute"]) if slot == "chute" else "")
	for b in _list.find_children("Card_*", "Button", true, false):
		(b.get_meta("ring") as Control).queue_redraw()
	_fill_bar()


## The bar under the cards: the chosen look, its price and what can be done about it. `asking`:
## the one question before it is bought.
func _fill_bar(asking := false) -> void:
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	_bar.visible = _chosen != ""
	if _chosen == "":
		return
	var item: Dictionary = Shop.catalog()["by_id"][_chosen]
	var state := GameState.shop_state()
	var look := grant_name(String(item["grant"]))
	var elite := int(item["gold"]) > 0
	var price := Shop.price_now(state, item)
	var held := int(state["gold"]) if elite else GameState.shop_stars()
	if asking:
		_bar.add_child(RewardUI.wrapped(Loc.fmt("shop.confirm_gold" if elite else "shop.confirm", {"look": look, "n": price, "left": held - price}), &"Body", 3))
		var yes_no := UIKit.hbox(10)
		_bar.add_child(yes_no)
		for row: Array in [["shop.yes_buy", _buy, &"Primary"], ["shop.not_now", _fill_bar, &"Small"]]:
			var act: Callable = row[1]
			var b := UIKit.button(row[0], func() -> void: act.call(), row[2])
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size.y = 52
			yes_no.add_child(b)
		return
	var row := UIKit.hbox(10)
	_bar.add_child(row)
	var words := UIKit.vbox(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(RewardUI.wrapped(look, &"Body"))
	if Shop.owns_item(state, item):
		if _said != "":
			words.add_child(UIKit.label(_said, &"Caption", false))
		row.add_child(_bar_button("shop.wear", _wear, &"Primary"))
		return
	words.add_child(RewardUI.amount(price, &"Value", RewardUI.STAR, false, elite))
	if price < (int(item["gold"]) if elite else int(item["stars"])):
		words.add_child(UIKit.label("shop.set_less", &"Caption"))
	if held >= price:
		row.add_child(_bar_button("shop.buy", func() -> void: _fill_bar(true), &"Primary"))
	elif elite:
		# (Elite cannot be bought yet, Billing: said plainly instead of a button that refuses.)
		var soon := RewardUI.wrapped(tr("shop.no_gold" if Billing.available() else "shop.elite_soon"), &"Caption", 3, HORIZONTAL_ALIGNMENT_CENTER)
		soon.custom_minimum_size.x = 130
		soon.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(soon)
	else:
		words.add_child(RewardUI.bar(held, price))
		words.add_child(UIKit.label(Loc.fmt("shop.have_of", {"have": held, "need": price}), &"Caption", false))
		if String(state["goal"]) == _chosen:
			var is_goal := UIKit.label("shop.goal_on", &"Body")
			is_goal.add_theme_color_override("font_color", RewardUI.DONE)
			row.add_child(is_goal)
		else:
			row.add_child(_bar_button("shop.goal_set", func() -> void:
				GameState.set_shop_goal(_chosen)
				_show_coins()
				_fill_bar(), &"Small"))


func _bar_button(key: String, act: Callable, look: StringName) -> Button:
	var b := UIKit.button(key, act, look)
	b.custom_minimum_size = Vector2(130, 56)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## `o` with what `grant` unlocks put on.
static func try_on(o: Dictionary, grant: String) -> Dictionary:
	if grant.begins_with("set:"):
		return Outfits.with_set(o, grant.substr(4))
	var out := o.duplicate()
	out[grant.substr(0, grant.find(":"))] = grant.substr(grant.find(":") + 1)
	return Outfits.clean(out)


## Buys the chosen look and puts it on.
func _buy() -> void:
	var why := GameState.shop_buy(_chosen)
	if why != "":
		_fill_bar()
		_bar.add_child(UIKit.label(why, &"Error"))
		return
	GameState.ui_sound("confirm")
	_wear(tr("shop.bought"))
	# The cards again: this one owned, a set's price less by it.
	var keep := _chosen
	var at := _scroll_at()
	_open(tab)
	_choose(keep)
	_said = tr("shop.bought")
	_fill_bar()
	(func() -> void: _set_scroll(at)).call_deferred()


func _wear(said := "") -> void:
	var item: Dictionary = Shop.catalog()["by_id"][_chosen]
	Settings.outfit = GameState.wearable_outfit(try_on(Settings.outfit, String(item["grant"])))
	Settings.save_settings()
	stage.dress(Settings.outfit)
	_show_coins()
	_said = said if said != "" else tr("shop.worn")
	_fill_bar()


func _scroll_at() -> int:
	return (_scroll as ScrollContainer).scroll_vertical if _scroll is ScrollContainer else 0


func _set_scroll(y: int) -> void:
	if is_inside_tree():
		await get_tree().process_frame
		if _scroll is ScrollContainer:
			(_scroll as ScrollContainer).scroll_vertical = y


# --- The season pass -----------------------------------------------------------------------------

func _fill_pass() -> void:
	var cat := Shop.catalog()
	var season: Dictionary = cat["season"]
	if season.is_empty():
		_title.text = tr("shop.unknown")
		return
	var s := GameState.shop_state()
	var t := Shop.tier(s)
	_title.text = tr(String(season["name"]))
	var head := UIKit.vbox(5)
	_list.add_child(head)
	head.add_child(UIKit.label(Loc.fmt("shop.pass_level", {"tier": t, "tiers": int(season["tiers"])}), &"Value", false))
	var need := int(season["xp_per_tier"])
	var last := t >= int(season["tiers"])
	head.add_child(RewardUI.bar(need if last else int(s["pass"]["xp"]) % need, need))
	if not last:
		head.add_child(UIKit.label(Loc.fmt("shop.pass_xp", {"xp": int(s["pass"]["xp"]) % need, "need": need}), &"Caption", false))
	var open_note := RewardUI.wrapped(tr("shop.pass_open"), &"Caption")
	open_note.modulate.a = 0.8
	head.add_child(open_note)
	var row := UIKit.hbox(8)
	head.add_child(row)
	var ready := Shop.claimable(s)
	if ready.size() > 0:
		row.add_child(UIKit.button(Loc.fmt("shop.claim_all", {"n": ready.size()}), func() -> void:
			for r: Array in Shop.claimable(GameState.shop_state()):
				GameState.shop_claim(String(r[0]), int(r[1]))
			_open("pass"), &"Primary"))
	if s["pass"]["premium"]:
		row.add_child(UIKit.label("shop.premium_on", &"Body"))
	elif int(s["gold"]) >= int(season["premium_gold"]):
		row.add_child(UIKit.button(Loc.fmt("shop.premium", {"n": int(season["premium_gold"])}), func() -> void:
			if GameState.shop_unlock_premium():
				_open("pass"), &"Small"))
	else:
		var soon := RewardUI.wrapped(Loc.fmt("shop.premium", {"n": int(season["premium_gold"])}) + " · " + tr("shop.no_gold" if Billing.available() else "shop.elite_soon"), &"Caption")
		soon.modulate.a = 0.8
		row.add_child(soon)
	# A row for every tier that pays something, the free reward beside the elite one; opened at the
	# first one not taken yet.
	var show_at: Control = null
	var show_tier := 0
	for tier_n in range(1, int(season["tiers"]) + 1):
		var free: Dictionary = (season["free"] as Dictionary).get(tier_n, {})
		var paid: Dictionary = (season["paid"] as Dictionary).get(tier_n, {})
		if free.is_empty() and paid.is_empty():
			continue
		var line := _tier_row(tier_n, free, paid, t)
		_list.add_child(line)
		if show_at == null and (tier_n > t or Shop.why_not_claim(s, "free", tier_n) == "" or Shop.why_not_claim(s, "paid", tier_n) == ""):
			show_at = line
			show_tier = tier_n
	if show_at != null and show_tier > 2 and _scroll is ScrollContainer:
		_scroll_to(show_at)


## Brings row `c` near the top of the list, the row before it still in sight.
func _scroll_to(c: Control) -> void:
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(c) and is_instance_valid(_scroll):
		(_scroll as ScrollContainer).scroll_vertical = maxi(int(c.position.y) - 60, 0)


static func reward_text(rw: Dictionary) -> String:
	if rw.has("stars"):
		return Loc.fmt("shop.reward_stars", {"n": int(rw["stars"])})
	if rw.has("gold"):
		return Loc.fmt("shop.reward_gold", {"n": int(rw["gold"])})
	return grant_name(String(rw["grant"]))


func _tier_row(tier_n: int, free: Dictionary, paid: Dictionary, reached: int) -> Control:
	var here := tier_n <= reached
	var panel := RewardUI.plate(Color(GOLD, 0.5) if here else Color(1, 1, 1, 0.1), 8, 10, Color(0.1, 0.11, 0.12, 0.9))
	var row := UIKit.hbox(8)
	panel.add_child(row)
	var n := UIKit.label(Loc.num(tier_n), &"Value", false)
	n.custom_minimum_size.x = 30
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.add_theme_color_override("font_color", GOLD if here else Color(1, 1, 1, 0.55))
	row.add_child(n)
	for track: String in Shop.TRACKS:
		row.add_child(_tier_cell(track, tier_n, free if track == "free" else paid))
	return panel


## One reward of a tier: its picture (a tap tries a look on), its name, and Take when it is ready.
func _tier_cell(track: String, tier_n: int, rw: Dictionary) -> Control:
	var cell := UIKit.hbox(6)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = 1.0
	cell.custom_minimum_size = Vector2(170, 62)
	if rw.is_empty():
		return cell
	var why := Shop.why_not_claim(GameState.shop_state(), track, tier_n)
	var pic := RewardUI.picture(rw, 58.0)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.modulate = Color.WHITE if why == "" or why == "shop.claimed" else Color(0.62, 0.62, 0.62)
	cell.add_child(pic)
	if rw.has("grant"):
		var g := String(rw["grant"])
		pic.mouse_filter = Control.MOUSE_FILTER_PASS
		pic.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and not (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				var tried := try_on(Settings.outfit, g)
				stage.dress(tried)
				stage.show_chute(String(tried["chute"]) if g.begins_with("chute:") else ""))
	var col := UIKit.vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	cell.add_child(col)
	var tag := UIKit.label("shop.%s_track" % track, &"Caption")
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", RewardUI.ELITE if track == "paid" else Color(1, 1, 1, 0.65))
	col.add_child(tag)
	if why == "":
		tag.text = reward_text(rw)
		tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag.max_lines_visible = 2
		var t := tier_n
		var take := UIKit.button("shop.claim", func() -> void:
			GameState.shop_claim(track, t)
			_open("pass"), &"Small")
		take.custom_minimum_size.y = 38
		col.add_child(take)
	else:
		var what := RewardUI.wrapped(reward_text(rw), &"Caption", 2)
		col.add_child(what)
		if why == "shop.claimed":
			tag.text = tr(why)
			tag.add_theme_color_override("font_color", RewardUI.DONE)
	return cell


# --- Gold ----------------------------------------------------------------------------------------

func _fill_gold() -> void:
	_title.text = tr("shop.tab_gold")
	_note.text = tr("shop.gold_note")
	_note.visible = true
	for pack: Dictionary in Shop.catalog()["gold_packs"]:
		var panel := UIKit.panel()
		var row := UIKit.hbox(10)
		panel.add_child(row)
		var l := UIKit.label(Loc.fmt("shop.pack", {"n": int(pack["gold"])}), &"Value", false)
		l.modulate = GOLD
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sku := String(pack["sku"])
		var b := UIKit.button("shop.soon", func() -> void:
			var r := Billing.buy(sku)
			if not r.get("ok", false):
				_note.text = tr(String(r.get("why", "billing.unavailable")))
				_note.visible = true, &"Small")
		b.disabled = not Billing.available()
		b.custom_minimum_size.x = 110
		row.add_child(b)
		_list.add_child(panel)
