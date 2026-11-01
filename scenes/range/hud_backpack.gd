class_name HudBackpack
extends PanelContainer
## The backpack (as PUBG's inventory): what the player carries, a row each with its picture and
## how much, and "Drop" by what can be left on the ground (the long guns with their rounds, a roll
## of bandages, a first-aid kit). Opened and shut with I or the bag button; the server does the
## dropping (Range.drop_item). The pistol and the grenades stay.

const ICONS := "res://assets/ui/icons/"
## The owner's pictures of the real things (PUBG's inventory shows them): items by their icon's
## name, weapons by their kind; the white icon or the silhouette when one is missing.
const PICTURES := "res://assets/ui/items/"
const WEAPON_PICTURES := {"assault_rifle": "wpn_assault_rifle", "rifle": "wpn_assault_rifle", "smg": "wpn_smg", "sniper": "wpn_sniper",
	"dmr": "wpn_dmr", "shotgun": "wpn_shotgun", "pistol": "wpn_pistol"}


## The picture file for a row of contents(), "" for none.
static func picture_of(it: Dictionary) -> String:
	var name := ""
	if it.has("kind"):
		name = String(WEAPON_PICTURES.get(it["kind"], ""))
	elif it.has("icon"):
		name = "item_" + String(it["icon"])
	if name == "":
		return ""
	# Clear-backed (.png) where the owner has sent them so, else the grey-backed (.jpg).
	for ext in [".png", ".jpg"]:
		if ResourceLoader.exists(PICTURES + name + ext):
			return PICTURES + name + ext
	return ""

var session: Node
var _rows: VBoxContainer
var _seen := ""


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := UIKit.vbox(6)
	add_child(box)
	var title := UIKit.label("bag.title", &"Heading")
	box.add_child(title)
	_rows = UIKit.vbox(4)
	box.add_child(_rows)


## Opens or shuts it; on a computer the pointer is freed to press "Drop" (and the gun is not
## fired meanwhile: the game reads the mouse only while it is held).
func toggle() -> void:
	visible = not visible
	_seen = ""
	if session.get("touch") == null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED


func _process(_dt: float) -> void:
	if not visible:
		return
	var p: NetPlayer = session.local_player
	if p == null or not p.alive:
		toggle()
		return
	var vs := get_viewport_rect().size
	position = Vector2(vs.x * 0.27, vs.y * 0.13)
	custom_minimum_size = Vector2(maxf(vs.x * 0.3, 380.0), 0)
	var items := contents(p.loadout, p.armor, p.helmet, p.armor_level, p.helmet_level)
	var sig := str(items)
	if sig != _seen:
		_seen = sig
		_fill(items)


## What `lo` holds, row by row: {name (a translation key), icon (a weapon icon id or a picture),
## amount (text), drop (what Range.drop_item takes, "" for kept)}.
static func contents(lo: Loadout, armor: float, helmet: float, armor_level := 0, helmet_level := 0) -> Array:
	var out := []
	for pair: Array in [["gun1", lo.primary], ["gun2", lo.primary2]]:
		var index: int = pair[1]
		if index < 0 or (pair[0] == "gun1" and lo.primary_empty()):
			continue
		var w: WeaponSim = lo.weapons[index]
		out.append({"name": w.data.name_key, "gun": w.data.icon_id(), "kind": w.data.category if w.data.category != "" else w.data.id,
			"amount": "%d / %d" % [w.ammo, w.reserve], "drop": pair[0]})
	if lo.weapons.size() > 1:
		var pistol: WeaponSim = lo.weapons[1]
		out.append({"name": pistol.data.name_key, "gun": pistol.data.icon_id(), "kind": "pistol", "amount": "%d / %d" % [pistol.ammo, pistol.reserve], "drop": ""})
	if lo.grenades > 0:
		out.append({"name": "weapon.thr_01", "icon": "grenade_frag", "amount": "× %d" % lo.grenades, "drop": ""})
	if lo.smokes > 0:
		out.append({"name": "weapon.thr_02", "icon": "grenade_smoke", "amount": "× %d" % lo.smokes, "drop": ""})
	if lo.flashes > 0:
		out.append({"name": "weapon.thr_03", "icon": "flashbang", "amount": "× %d" % lo.flashes, "drop": ""})
	if lo.bandages > 0:
		out.append({"name": "item.bandages", "icon": "bandage", "amount": "× %d" % lo.bandages, "drop": "bandage"})
	if lo.kits > 0:
		out.append({"name": "item.medkit", "icon": "first_aid", "amount": "× %d" % lo.kits, "drop": "kit"})
	if lo.syringes > 0:
		out.append({"name": "item.syringe", "icon": "syringe", "amount": "× %d" % lo.syringes, "drop": "syringe"})
	if lo.pills > 0:
		out.append({"name": "item.pills", "icon": "pills", "amount": "× %d" % lo.pills, "drop": "pills"})
	# The gear worn, each with its level (1 the weakest, 3 the strongest) and its condition.
	if armor > 0.0:
		var al := NetPlayer.level_of(armor_level)
		out.append({"name": "item.vest", "icon": "vest_%d" % al, "level": al, "amount": "%s  %d%%" % [Loc.fmt("item.level", {"n": al}), roundi(armor)], "drop": ""})
	if helmet > 0.0:
		var hl := NetPlayer.level_of(helmet_level)
		out.append({"name": "item.helmet", "icon": "helmet_%d" % hl, "level": hl, "amount": "%s  %d%%" % [Loc.fmt("item.level", {"n": hl}), roundi(helmet)], "drop": ""})
	if lo.pack > 0:
		out.append({"name": "item.backpack", "icon": "backpack_%s" % ["s", "m", "l"][clampi(lo.pack, 1, 3) - 1], "level": lo.pack, "amount": Loc.fmt("item.level", {"n": lo.pack}), "drop": ""})
	return out


func _fill(items: Array) -> void:
	for c in _rows.get_children():
		c.queue_free()
	for it: Dictionary in items:
		var row := UIKit.hbox(10)
		row.custom_minimum_size.y = 46
		var pic: Control
		var real := picture_of(it)
		if real != "":
			var photo := TextureRect.new()
			photo.texture = load(real)
			photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic = photo
		elif it.has("gun"):
			pic = _GunPicture.new()
			pic.id = it["gun"]
		else:
			var tex := TextureRect.new()
			var icon_file := ICONS + String(it["icon"]) + ".png"
			tex.texture = load(icon_file) if ResourceLoader.exists(icon_file) else null
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic = tex
		pic.custom_minimum_size = Vector2(74, 46)
		row.add_child(pic)
		var name := UIKit.label(String(it["name"]), &"Body")
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		# (Numbers read left to right in Arabic too: "30 / 120" as on the weapon bar.)
		var amount := UIKit.label(String(it["amount"]), &"Body", false)
		amount.text_direction = Control.TEXT_DIRECTION_LTR
		amount.custom_minimum_size.x = 92
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(amount)
		# The drop button, or its room kept so the amounts line up.
		var what := String(it["drop"])
		var b: Control = UIKit.button("bag.drop", func() -> void: session.drop_item(what), &"Ghost") if what != "" else Control.new()
		b.custom_minimum_size = Vector2(96, 42)
		row.add_child(b)
		_rows.add_child(row)


## A carried gun's silhouette (WeaponIcon), white.
class _GunPicture extends Control:
	var id := ""

	func _draw() -> void:
		WeaponIcon.draw(self, id, Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.9))
