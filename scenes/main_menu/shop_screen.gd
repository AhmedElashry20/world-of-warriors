class_name ShopScreen
extends Control
## The store (the owner, Dec 17: "فين المتاجر اما انا هربح ازاي"): laid out as the wardrobe, the
## soldier in the middle wearing whatever is touched, the tabs down the left (the owner, Dec 18:
## civilian clothes, military clothes, the weapon's paint; then the season pass and gold) and their
## cards on the right, sets over pieces, with what is chosen and its price at the bottom.
## Cosmetics only; gold cannot be bought yet (Billing).

const GOLD := Color("e0b35a")
const TABS := [["civilian", "shirt", "shop.tab_civilian"], ["military", "helmet", "shop.tab_military"],
	["weapons", "gun", "shop.tab_weapons"], ["chutes", "chute", "shop.tab_chutes"], ["pass", "star", "shop.tab_pass"],
	["gold", "elite", "shop.tab_gold"]]

var stage: LobbyStage
var tab := "military"
var _coins: Label
var _title: Label
var _list: Container
var _scroll: Control
var _bar: HBoxContainer
var _bar_name: Label
var _bar_price: Label
var _bar_btn: Button
var _chosen := ""
var _icons: Array[RoundIcon] = []
var _note: Label


static func make(on_stage: LobbyStage, first_tab := "military") -> ShopScreen:
	var s := ShopScreen.new()
	s.stage = on_stage
	s.tab = first_tab if first_tab in Shop.SIDES or first_tab in ["pass", "gold"] else "military"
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
	_coins = UIKit.label("", &"Body", false)
	lcol.add_child(_coins)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 14)
	lcol.add_child(grid)
	for row: Array in TABS:
		var t: String = row[0]
		var icon := RoundIcon.make(row[1], tr(row[2]), func() -> void: _open(t))
		icon.set_meta("tab", t)
		_icons.append(icon)
		grid.add_child(icon)
	lcol.add_child(UIKit.spacer())
	var earn := UIKit.label("shop.earn", &"Caption")
	earn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	earn.modulate.a = 0.8
	lcol.add_child(earn)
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
	_bar = UIKit.hbox(10)
	_bar_name = UIKit.label("", &"Body", false)
	_bar_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar_name.clip_text = true
	_bar.add_child(_bar_name)
	_bar_price = UIKit.label("", &"Value", false)
	_bar.add_child(_bar_price)
	_bar_btn = UIKit.button("shop.buy", _act, &"Primary")
	_bar_btn.custom_minimum_size = Vector2(120, 56)
	_bar.add_child(_bar_btn)
	rcol.add_child(_bar)
	tree_exiting.connect(func() -> void:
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
	_coins.text = "%s\n%s" % [Loc.fmt("shop.stars", {"n": GameState.shop_stars()}),
		Loc.fmt("shop.gold", {"n": int(GameState.shop_state()["gold"])})]


func _open(t: String) -> void:
	tab = t
	for i in _icons:
		i.set_selected(i.get_meta("tab") == t)
	_chosen = ""
	stage.dress(Settings.outfit)
	stage.show_chute(String(Settings.outfit.get("chute", "default")) if t == "chutes" else "")
	_show_coins()
	for c in _list.get_children():
		c.queue_free()
	_note.visible = false
	_bar.visible = false
	match t:
		"civilian", "military", "weapons", "chutes":
			_title.text = tr("shop.tab_" + t)
			_fill_items(t)
		"pass":
			_fill_pass()
		"gold":
			_fill_gold()


# --- Outfits and pieces --------------------------------------------------------------------------

func _fill_items(t: String) -> void:
	# The whole outfits first, then the pieces (the weapon's paints are all pieces).
	for sets: bool in [true, false]:
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		for item: Dictionary in Shop.catalog()["items"]:
			if String(item["tab"]) == t and String(item["grant"]).begins_with("set:") == sets:
				grid.add_child(_card(item))
		if grid.get_child_count() == 0:
			grid.free()
			continue
		if not t in ["weapons", "chutes"]:
			var head := UIKit.label("shop.head_sets" if sets else "shop.head_pieces", &"Caption")
			head.modulate.a = 0.75
			_list.add_child(head)
		_list.add_child(grid)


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
	if slot in ["gun", "chute"]:
		return TranslationServer.translate(Outfits.label_key(grant.substr(grant.find(":") + 1)))
	return Loc.fmt("shop.piece", {"piece": TranslationServer.translate(Outfits.label_key(grant.substr(grant.find(":") + 1))),
		"slot": TranslationServer.translate("wardrobe.slot_" + slot)})


static func price_text(item: Dictionary) -> String:
	if int(item["stars"]) > 0:
		return Loc.fmt("shop.price_stars", {"n": int(item["stars"])})
	return Loc.fmt("shop.price_gold", {"n": int(item["gold"])})


func _card(item: Dictionary) -> Button:
	var owned := Shop.owns_item(GameState.shop_state(), item)
	var b := Button.new()
	UIKit.press_feel(b, 0.97)
	b.custom_minimum_size = Vector2(128, 132)
	b.focus_mode = Control.FOCUS_NONE
	var on := String(item["id"]) == _chosen
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.12, 0.9)
	sb.set_corner_radius_all(10)
	sb.border_color = GOLD if on else Color(1, 1, 1, 0.12)
	sb.set_border_width_all(3 if on else 1)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	var cols := bands(String(item["grant"]))
	var gold := int(item["gold"]) > 0
	b.draw.connect(func() -> void:
		var r := Rect2(Vector2(14, 12), Vector2(b.size.x - 28, 54))
		for k in 4:
			b.draw_rect(Rect2(r.position + Vector2(r.size.x * k / 4.0, 0), Vector2(r.size.x / 4.0, r.size.y)), cols[k])
		b.draw_rect(r, GOLD if gold else Color(1, 1, 1, 0.2), false, 1.5 if gold else 1.0))
	var col := UIKit.vbox(0)
	col.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	col.offset_top = -62.0
	col.offset_bottom = -6.0
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := UIKit.label(grant_name(String(item["grant"])), &"Caption", false)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_l)
	var price_l := UIKit.label(tr("shop.owned") if owned else price_text(item), &"Caption", false)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price_l.modulate = Color(0.7, 0.9, 0.7) if owned else (GOLD if gold else Color.WHITE)
	price_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(price_l)
	b.add_child(col)
	var id := String(item["id"])
	b.pressed.connect(func() -> void: _choose(id))
	return b


## Shows item `id` on the soldier and in the bar.
func _choose(id: String) -> void:
	_chosen = id
	var item: Dictionary = Shop.catalog()["by_id"][id]
	var tried := try_on(Settings.outfit, String(item["grant"]))
	stage.dress(tried)
	if tab == "chutes":
		stage.show_chute(String(tried["chute"]))
	var owned := Shop.owns_item(GameState.shop_state(), item)
	_bar.visible = true
	_bar_name.text = grant_name(String(item["grant"]))
	_bar_price.text = "" if owned else price_text(item)
	_bar_btn.text = tr("shop.wear" if owned else "shop.buy")
	_bar_btn.disabled = false
	# The cards again, the chosen one ringed.
	for c in _list.get_children():
		c.queue_free()
	_fill_items(tab)


## `o` with what `grant` unlocks put on.
static func try_on(o: Dictionary, grant: String) -> Dictionary:
	if grant.begins_with("set:"):
		return Outfits.with_set(o, grant.substr(4))
	var out := o.duplicate()
	out[grant.substr(0, grant.find(":"))] = grant.substr(grant.find(":") + 1)
	return Outfits.clean(out)


## The bar's button: buy the chosen item (then wear it), or wear it when it is owned.
func _act() -> void:
	if _chosen == "":
		return
	var item: Dictionary = Shop.catalog()["by_id"][_chosen]
	if not Shop.owns_item(GameState.shop_state(), item):
		var why := GameState.shop_buy(_chosen)
		if why != "":
			_flash(tr(why))
			return
	Settings.outfit = GameState.wearable_outfit(try_on(Settings.outfit, String(item["grant"])))
	Settings.save_settings()
	stage.dress(Settings.outfit)
	_show_coins()
	var keep := _chosen
	_choose(keep)
	_flash(tr("shop.worn"))


func _flash(text: String) -> void:
	_bar_price.text = text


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
	var head := UIKit.vbox(6)
	_list.add_child(head)
	head.add_child(UIKit.label(Loc.fmt("shop.pass_level", {"tier": t, "tiers": int(season["tiers"])}), &"Value", false))
	var need := int(season["xp_per_tier"])
	var bar := UIKit.bar(GOLD, 8.0, float(need))
	bar.value = float(int(s["pass"]["xp"]) % need) if t < int(season["tiers"]) else float(need)
	head.add_child(bar)
	head.add_child(UIKit.label(Loc.fmt("shop.pass_xp", {"xp": int(s["pass"]["xp"]) % need, "need": need}), &"Caption", false))
	var row := UIKit.hbox(8)
	head.add_child(row)
	if s["pass"]["premium"]:
		row.add_child(UIKit.label("shop.premium_on", &"Body"))
	else:
		var open := UIKit.button(Loc.fmt("shop.premium", {"n": int(season["premium_gold"])}), func() -> void:
			if GameState.shop_unlock_premium():
				_open("pass")
			else:
				_note.text = tr("shop.no_gold") + " · " + tr("shop.gold_soon")
				_note.visible = true, &"Small")
		row.add_child(open)
	var ready := Shop.claimable(s)
	if ready.size() > 0:
		row.add_child(UIKit.button(Loc.fmt("shop.claim_all", {"n": ready.size()}), func() -> void:
			for r: Array in Shop.claimable(GameState.shop_state()):
				GameState.shop_claim(String(r[0]), int(r[1]))
			_open("pass"), &"Primary"))
	# A row for every tier that pays something, the free reward beside the gold one.
	for tier_n in range(1, int(season["tiers"]) + 1):
		var free: Dictionary = (season["free"] as Dictionary).get(tier_n, {})
		var paid: Dictionary = (season["paid"] as Dictionary).get(tier_n, {})
		if free.is_empty() and paid.is_empty():
			continue
		_list.add_child(_tier_row(tier_n, free, paid, t))


static func reward_text(rw: Dictionary) -> String:
	if rw.has("stars"):
		return Loc.fmt("shop.reward_stars", {"n": int(rw["stars"])})
	if rw.has("gold"):
		return Loc.fmt("shop.reward_gold", {"n": int(rw["gold"])})
	return grant_name(String(rw["grant"]))


func _tier_row(tier_n: int, free: Dictionary, paid: Dictionary, reached: int) -> Control:
	var panel := UIKit.panel()
	panel.modulate.a = 1.0 if tier_n <= reached else 0.62
	var row := UIKit.hbox(10)
	panel.add_child(row)
	var n := UIKit.label(str(tier_n), &"Value", false)
	n.custom_minimum_size.x = 36
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(n)
	for track: String in Shop.TRACKS:
		var rw := free if track == "free" else paid
		var cell := UIKit.vbox(2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cell)
		var top := UIKit.hbox(6)
		cell.add_child(top)
		var tag := UIKit.label("shop.%s_track" % track, &"Caption")
		tag.modulate = GOLD if track == "paid" else Color(1, 1, 1, 0.7)
		tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tag)
		if rw.is_empty():
			cell.add_child(UIKit.label("—", &"Caption", false))
			continue
		if rw.has("grant"):
			var g := String(rw["grant"])
			top.add_child(UIKit.button("shop.try", func() -> void: stage.dress(try_on(Settings.outfit, g)), &"Ghost"))
		var why := Shop.why_not_claim(GameState.shop_state(), track, tier_n)
		if why == "":
			var t2 := track
			top.add_child(UIKit.button("shop.claim", func() -> void:
				GameState.shop_claim(t2, tier_n)
				_open("pass"), &"Small"))
		elif why == "shop.claimed":
			top.add_child(UIKit.label(why, &"Caption"))
		var what := UIKit.label(reward_text(rw), &"Body", false)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cell.add_child(what)
	return panel


# --- Gold ----------------------------------------------------------------------------------------

func _fill_gold() -> void:
	_title.text = tr("shop.tab_gold")
	_note.text = tr("shop.gold_note")
	_note.visible = true
	# Stars earned in play, traded for elite.
	var ex: Array = Shop.catalog()["exchanges"]
	if ex.size() > 0:
		var head := UIKit.label("shop.head_exchange", &"Caption")
		head.modulate.a = 0.75
		_list.add_child(head)
	for k in ex.size():
		var panel := UIKit.panel()
		var row := UIKit.hbox(10)
		panel.add_child(row)
		var l := UIKit.label(Loc.fmt("shop.exchange", {"stars": int(ex[k]["stars"]), "n": int(ex[k]["gold"])}), &"Body", false)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var kk := k
		var b := UIKit.button("shop.trade", func() -> void:
			if GameState.shop_exchange(kk):
				_open("gold")
				_note.text = tr("shop.traded")
			else:
				_note.text = tr("shop.no_stars")
			_note.visible = true, &"Small")
		b.disabled = GameState.shop_stars() < int(ex[k]["stars"])
		b.custom_minimum_size.x = 110
		row.add_child(b)
		_list.add_child(panel)
	var head2 := UIKit.label("shop.head_packs", &"Caption")
	head2.modulate.a = 0.75
	_list.add_child(head2)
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
