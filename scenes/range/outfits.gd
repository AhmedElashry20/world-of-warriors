class_name Outfits
extends RefCounted
## The wardrobe (the owner, Dec 12: "اللاعب بيلبس وعنده لبس"): what the player's soldier wears
## when no team colours it (the lobby, the battle and the free matches; team matches keep the
## teams' camo so a side is told at a glance). Four slots, each a list of colours for the uniform's
## own cloth, recoloured by outfit.gdshader: nothing new to download, every choice the same
## size. "default" is the uniform as it comes (the grey digital camo, the boots, the helmet).

const SLOTS: Array[String] = ["top", "pants", "shoes", "head", "face"]

## Each choice: its name's key and four stops from dark to light (sRGB hex). Camos keep the
## print's contrast; plain colours squeeze it (the weave still shows).
const CLOTH := {
	"default": [],
	"desert": ["5a5040", "70654f", "877a60", "9d9073"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"navy": ["141b2a", "1f2a40", "2b3a55", "3d4e6e"],
	"urban": ["3a3936", "4f4d49", "67645f", "807c76"],
	"sand": ["6b5a43", "8f7a5c", "ad977a", "c4b092"],
	"snow": ["7d8288", "a6abb0", "c9cdd1", "e6e8ea"],
	"maroon": ["2a1414", "421d1d", "5a2828", "713737"],
	# The tactical and civilian clothes (the owner, Dec 14: "نفّذ الاتنين", military by default and
	# the wardrobe's own): plain colours worn over the same cut, a black or charcoal tactical
	# jacket, a brown leather jacket, blue jeans, khaki trousers.
	"black": ["111214", "1c1d20", "2a2c30", "3c3f44"],
	"charcoal": ["232527", "34373a", "474b4f", "5c6166"],
	"leather": ["3a2414", "553621", "704a2e", "8a603f"],
	"jeans": ["1c2535", "2c3a52", "3f5170", "56698a"],
	"khaki": ["4f4632", "6e6246", "8c7f5e", "a99c7a"],
	# The store's (Shop, data/shop.json): kept after the free ones so a free choice's number on
	# the wire never moves. Locked until owned; the free ones above stay free.
	"falcon": ["2a2f36", "3e454f", "56606c", "717c89"],
	"midnight": ["0d1220", "162036", "22304d", "334566"],
	"dune": ["7a6440", "9a8158", "b89e74", "d1ba92"],
	"forest": ["14200f", "1f3318", "2f4a24", "446334"],
	"crimson": ["2e0c0e", "4a1317", "681d22", "86292f"],
	"copper": ["3b2212", "5c361d", "7d4b29", "9c6238"],
	"royal": ["1a1430", "2a2150", "3c3170", "524596"],
	"gold_sand": ["5e4a1c", "86692a", "ad8a3a", "cfae55"],
	"ice": ["5c6670", "7f8a95", "a5afb8", "c9d1d8"],
}
const BOOTS := {
	"default": [],
	"black": ["0b0b0c", "17181a", "26282b", "3a3d40"],
	"brown": ["1e130b", "3a2616", "5a3d24", "785437"],
	"tan": ["2b2116", "5c4a34", "8c7454", "ad9572"],
	"olive": ["15170f", "2e321f", "454b2f", "5b6240"],
	"suede": ["4a3a26", "6e5838", "927652", "b2966f"],
	"midnight": ["080b14", "111726", "1c2438", "2b354d"],
}
const HELMETS := {
	"default": [],
	"desert": ["5a5040", "70654f", "877a60", "9d9073"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"urban": ["3a3936", "4f4d49", "67645f", "807c76"],
	"falcon": ["2a2f36", "3e454f", "56606c", "717c89"],
	"midnight": ["0d1220", "162036", "22304d", "334566"],
	"dune": ["7a6440", "9a8158", "b89e74", "d1ba92"],
	"forest": ["14200f", "1f3318", "2f4a24", "446334"],
	"crimson": ["2e0c0e", "4a1317", "681d22", "86292f"],
	"gold_sand": ["5e4a1c", "86692a", "ad8a3a", "cfae55"],
}
## What covers the face under the helmet: the issued olive mask, a black or sand one, or a shemagh
## wrapped round it (red and white, or white), its check woven from shemagh_pattern.png. The
## stops: the thread's colour first, the base's last.
const FACES := {
	"default": [],
	"black": ["101113", "1a1b1e", "26282c", "34363b"],
	"sand": ["6b5a43", "8f7a5c", "ad977a", "c4b092"],
	"shemagh_red": ["8e1a1a", "a52222", "e6e0d2", "f2eee6"],
	"shemagh_white": ["aaa59a", "bdb8ad", "e9e5dc", "f6f3ed"],
	"shemagh_black": ["141414", "1f1f1f", "e2ddd0", "efebe2"],
	"shemagh_green": ["1d4a2a", "25603a", "e6e0d2", "f2eee6"],
}
const PATTERNED: Array[String] = ["shemagh_red", "shemagh_white", "shemagh_black", "shemagh_green"]
const PATTERN := preload("res://assets/characters/nimr/textures/shemagh_pattern.png")
## The plain colours (NIMR wears them without the print; the others are camos).
const PLAIN: Array[String] = ["olive", "navy", "sand", "maroon", "black", "charcoal", "leather", "jeans", "khaki",
	"crimson", "copper", "royal"]
## The camouflage a city's soldiers wear when their own choice is "as issued" (the shirt, the
## trousers and the helmet): the desert's sand in the Gulf, Najd, the Hijaz, Sudan, Libya and Iraq;
## the city's grey in Cairo, the Levant and Algiers. Elsewhere (the range) the uniform as it comes.
const CITY_CAMO := {"riyadh": "desert", "riyadh_olaya": "desert", "jeddah": "desert", "jeddah_hamra": "desert",
	"dubai": "desert", "deira": "desert", "abudhabi": "desert", "khartoum": "desert", "tripoli": "desert",
	"baghdad": "desert", "cairo": "urban", "cairo_downtown": "urban", "beirut": "urban", "damascus": "urban",
	"amman": "urban", "algiers": "urban"}
## The map being played (Range sets it; empty in the lobby).
static var city := ""
## Whole outfits to pick at once, the city's military first (all as issued, so in its camo).
const SETS := {
	"military": {},
	"tactical": {"top": "black", "pants": "black", "shoes": "black", "head": "night", "face": "black"},
	"urban_ops": {"top": "charcoal", "pants": "urban", "shoes": "black", "head": "urban", "face": "black"},
	"civilian": {"top": "leather", "pants": "jeans", "shoes": "brown", "head": "olive", "face": "black"},
	"street": {"top": "charcoal", "pants": "jeans", "shoes": "black", "head": "olive", "face": "shemagh_white"},
	"shemagh": {"top": "sand", "pants": "khaki", "shoes": "tan", "head": "desert", "face": "shemagh_red"},
	# The store's and the season pass's (Shop): locked until owned.
	"falcon": {"top": "falcon", "pants": "charcoal", "shoes": "black", "head": "falcon", "face": "black"},
	"midnight_ops": {"top": "midnight", "pants": "midnight", "shoes": "midnight", "head": "midnight", "face": "black"},
	"dune_ranger": {"top": "dune", "pants": "khaki", "shoes": "suede", "head": "dune", "face": "shemagh_white"},
	"forest_guard": {"top": "forest", "pants": "forest", "shoes": "olive", "head": "forest", "face": "shemagh_green"},
	"copper_raider": {"top": "copper", "pants": "khaki", "shoes": "brown", "head": "desert", "face": "sand"},
	"crimson_guard": {"top": "crimson", "pants": "black", "shoes": "black", "head": "crimson", "face": "shemagh_red"},
	"royal": {"top": "royal", "pants": "black", "shoes": "black", "head": "night", "face": "shemagh_black"},
	"ice": {"top": "ice", "pants": "urban", "shoes": "black", "head": "urban", "face": "black"},
	"golden_falcon": {"top": "gold_sand", "pants": "dune", "shoes": "suede", "head": "gold_sand", "face": "shemagh_black"},
}
## The store's colours (Shop): locked in every slot until owned.
const STORE_CHOICES: Array[String] = ["falcon", "midnight", "dune", "forest", "crimson", "copper", "royal",
	"gold_sand", "ice", "suede", "shemagh_black", "shemagh_green"]
## The free sets (bots wear these and the store's alike).
const FREE_SETS: Array[String] = ["military", "tactical", "urban_ops", "civilian", "street", "shemagh"]
## NIMR's garments (NimrModel material names) and the slot that dresses each, with the cloth's
## middle brightness in its own map (tools: the maps' median, sRGB).
const NIMR_SLOTS := {"Mark_Kitel_1": ["top", 0.196], "Mark_Pants_1": ["pants", 0.205],
	"Mark_Boots_2": ["shoes", 0.24], "Mark_Helmet1": ["head", 0.191], "Mark_HeadMasked": ["face", 0.294]}
const PRINT := preload("res://assets/characters/nimr/textures/print_blobs.png")
const SHADER := preload("res://scenes/range/outfit.gdshader")
static var _nimr_mats := {}


## NIMR's material `name` in the outfit's choice for its slot, made from `base` (its own
## StandardMaterial3D: the same maps); null when that slot is worn as it comes. Shared by every
## soldier wearing the same.
static func nimr_material(name: String, base: StandardMaterial3D, o: Dictionary) -> Material:
	if not NIMR_SLOTS.has(name):
		return null
	var slot: String = NIMR_SLOTS[name][0]
	var choice := String(o.get(slot, "default"))
	var s := stops(slot, choice)
	if s.is_empty():
		return null
	var key := "%s|%s" % [name, choice]
	if _nimr_mats.has(key):
		return _nimr_mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var woven := choice in PATTERNED
	m.set_shader_parameter("mode", 2 if woven else 1)
	if woven:
		m.set_shader_parameter("pattern_tex", PATTERN)
	m.set_shader_parameter("keep_skin", slot == "face")
	m.set_shader_parameter("albedo_tex", base.albedo_texture)
	if base.normal_texture:
		m.set_shader_parameter("normal_tex", base.normal_texture)
	if base.roughness_texture:
		m.set_shader_parameter("rough_tex", base.roughness_texture)
	m.set_shader_parameter("roughness", base.roughness)
	if base.ao_texture:
		m.set_shader_parameter("ao_tex", base.ao_texture)
	m.set_shader_parameter("normal_depth", base.normal_scale)
	m.set_shader_parameter("specular", base.metallic_specular)
	m.set_shader_parameter("rim", base.rim if base.rim_enabled else 0.0)
	m.set_shader_parameter("rim_tint", base.rim_tint)
	m.set_shader_parameter("ao_light", base.ao_light_affect)
	m.set_shader_parameter("print_tex", PRINT)
	m.set_shader_parameter("lum_mid", float(NIMR_SLOTS[name][1]))
	# Boots and plain colours plain; a helmet's print smaller (its map is the helmet's whole).
	m.set_shader_parameter("print_amount", 0.0 if slot in ["shoes", "face"] or choice in PLAIN else 1.0)
	m.set_shader_parameter("print_scale", {"head": 6.0, "face": 5.0}.get(slot, 2.0))
	m.set_shader_parameter("shirt", stop_vectors(s))
	m.set_shader_parameter("on", Vector4(1, 0, 0, 0))
	_nimr_mats[key] = m
	return m


## The vest is the shirt's colour a little darker, as a plate carrier over a combat shirt.
const VEST_SHADE := 0.82


static func choices(slot: String) -> Array:
	match slot:
		"shoes":
			return BOOTS.keys()
		"head":
			return HELMETS.keys()
		"face":
			return FACES.keys()
	return CLOTH.keys()


static func stops(slot: String, choice: String) -> Array:
	match slot:
		"shoes":
			return BOOTS.get(choice, [])
		"head":
			return HELMETS.get(choice, [])
		"face":
			return FACES.get(choice, [])
	return CLOTH.get(choice, [])


static func valid(slot: String, choice: String) -> bool:
	return slot in SLOTS and choice in choices(slot)


## A whole outfit with every slot set, unknown choices back to "default".
static func clean(o: Variant) -> Dictionary:
	var out := {}
	for slot in SLOTS:
		var v: Variant = (o as Dictionary).get(slot, "default") if o is Dictionary else "default"
		var c: String = String(v) if (v is String or v is StringName) else "default"
		out[slot] = c if valid(slot, c) else "default"
	return out


## The name shown for a choice (wardrobe.<choice>).
static func label_key(choice: String) -> String:
	return "wardrobe.c_" + choice


## The colour a choice's swatch shows: its middle tone (the uniform's grey for "default").
static func swatch(slot: String, choice: String) -> Color:
	var s := stops(slot, choice)
	if s.is_empty():
		# NIMR's own: the olive cloth, the dark boots, the grey-green helmet.
		return {"shoes": Color("3a3630"), "head": Color("4d5046"), "face": Color("4b4a3a")}.get(slot, Color("5f6244"))
	return Color(String(s[1])).lerp(Color(String(s[2])), 0.5)


## Four stop colours as the shader takes them (sRGB, 0..1), shaded by `k`.
static func stop_vectors(s: Array, k: float = 1.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 4:
		var c := Color(String(s[i])) if s.size() == 4 else Color.GRAY
		out.append(Vector3(c.r, c.g, c.b) * k)
	return out


## Sets the outfit `o` on a material made from outfit.gdshader: `body` true for the uniform (its
## regions), false for the helmet (the head slot).
static func apply(mat: ShaderMaterial, o: Dictionary, body: bool) -> void:
	var on := Vector4.ZERO
	if body:
		var top := stops("top", String(o.get("top", "default")))
		var pants := stops("pants", String(o.get("pants", "default")))
		var shoes := stops("shoes", String(o.get("shoes", "default")))
		on = Vector4(float(not top.is_empty()), float(not top.is_empty()), float(not pants.is_empty()), float(not shoes.is_empty()))
		mat.set_shader_parameter("shirt", stop_vectors(top))
		mat.set_shader_parameter("vest", stop_vectors(top, VEST_SHADE))
		mat.set_shader_parameter("pants", stop_vectors(pants))
		mat.set_shader_parameter("shoes", stop_vectors(shoes))
	else:
		var head := stops("head", String(o.get("head", "default")))
		on.x = float(not head.is_empty())
		mat.set_shader_parameter("shirt", stop_vectors(head))
	mat.set_shader_parameter("on", on)


## A bot's outfit, the same on every machine (from its id): two in five in the city's
## military (as issued), the rest in one of the other whole outfits, a third of those with a top
## of their own, so a field of bots is not one squad of clones nor a clash of odd pieces.
static func for_seed(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed * 4099 + 17)
	if rng.randf() < 0.4:
		return clean({})
	var names := SETS.keys().slice(1)
	var o: Dictionary = (SETS[names[rng.randi() % names.size()]] as Dictionary).duplicate()
	if rng.randf() < 0.33:
		var tops := CLOTH.keys().slice(1)
		o["top"] = tops[rng.randi() % tops.size()]
	return clean(o)


## `o` as it is worn in the city being played: its "as issued" shirt, trousers and helmet in the
## city's camouflage (CITY_CAMO), the rest as chosen.
static func worn(o: Dictionary) -> Dictionary:
	var camo := String(CITY_CAMO.get(city, ""))
	if camo == "":
		return o
	var out := o.duplicate()
	for slot: String in ["top", "pants", "head"]:
		if String(out.get(slot, "default")) == "default":
			out[slot] = camo
	return out


## The whole outfit `name` (SETS), every slot set.
static func of_set(name: String) -> Dictionary:
	return clean(SETS.get(name, {}))


## The outfit as ints for the wire: [top, pants, shoes, head, face] as indices in choices().
static func pack(o: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for slot in SLOTS:
		out.append(maxi(choices(slot).find(String(o.get(slot, "default"))), 0))
	return out


static func unpack(a: Variant) -> Dictionary:
	var o := {}
	if typeof(a) != TYPE_PACKED_INT32_ARRAY or (a as PackedInt32Array).size() != SLOTS.size():
		return clean({})
	for i in SLOTS.size():
		var c := choices(SLOTS[i])
		var k: int = (a as PackedInt32Array)[i]
		o[SLOTS[i]] = c[k] if k >= 0 and k < c.size() else "default"
	return o


static func is_default(o: Dictionary) -> bool:
	for slot in SLOTS:
		if String(o.get(slot, "default")) != "default":
			return false
	return true
