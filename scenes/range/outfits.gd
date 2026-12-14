class_name Outfits
extends RefCounted
## The wardrobe (the owner, Dec 12: "اللاعب بيلبس وعنده لبس"): what the player's soldier wears
## when no team colours it (the lobby, the battle and the free matches; team matches keep the
## teams' camo so a side is told at a glance). Four slots, each a list of colours for the uniform's
## own cloth, recoloured by outfit.gdshader: nothing new to download, every choice the same
## size. "default" is the uniform as it comes (the grey digital camo, the boots, the helmet).

const SLOTS: Array[String] = ["top", "pants", "shoes", "head"]

## Each choice: its name's key and four stops from dark to light (sRGB hex). Camos keep the
## print's contrast; plain colours squeeze it (the weave still shows).
const CLOTH := {
	"default": [],
	"desert": ["4a3b2a", "7a6446", "a98f68", "d2bf98"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"navy": ["141b2a", "1f2a40", "2b3a55", "3d4e6e"],
	"urban": ["2a2c2e", "4a4d50", "6f7376", "9a9ea1"],
	"sand": ["6b5a43", "8f7a5c", "ad977a", "c4b092"],
	"snow": ["7d8288", "a6abb0", "c9cdd1", "e6e8ea"],
	"maroon": ["2a1414", "421d1d", "5a2828", "713737"],
}
const BOOTS := {
	"default": [],
	"black": ["0b0b0c", "17181a", "26282b", "3a3d40"],
	"brown": ["1e130b", "3a2616", "5a3d24", "785437"],
	"tan": ["2b2116", "5c4a34", "8c7454", "ad9572"],
	"olive": ["15170f", "2e321f", "454b2f", "5b6240"],
}
const HELMETS := {
	"default": [],
	"desert": ["4a3b2a", "7a6446", "a98f68", "d2bf98"],
	"woodland": ["1f2318", "353d26", "525a37", "757650"],
	"night": ["101216", "1d2026", "2c3038", "434852"],
	"olive": ["2c3020", "3d4329", "4c5333", "5d6440"],
	"urban": ["2a2c2e", "4a4d50", "6f7376", "9a9ea1"],
}
## The plain colours (NIMR wears them without the print; the others are camos).
const PLAIN: Array[String] = ["olive", "navy", "sand", "maroon"]
## NIMR's garments (NimrModel material names) and the slot that dresses each, with the cloth's
## middle brightness in its own map (tools: the maps' median, sRGB).
const NIMR_SLOTS := {"Mark_Kitel_1": ["top", 0.196], "Mark_Pants_1": ["pants", 0.205],
	"Mark_Boots_2": ["shoes", 0.24], "Mark_Helmet1": ["head", 0.191]}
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
	m.set_shader_parameter("mode", 1)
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
	m.set_shader_parameter("print_amount", 0.0 if slot == "shoes" or choice in PLAIN else 1.0)
	m.set_shader_parameter("print_scale", 3.0 if slot == "head" else 2.0)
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
	return CLOTH.keys()


static func stops(slot: String, choice: String) -> Array:
	match slot:
		"shoes":
			return BOOTS.get(choice, [])
		"head":
			return HELMETS.get(choice, [])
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
		return {"shoes": Color("3a3630"), "head": Color("4d5046")}.get(slot, Color("5f6244"))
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


## A bot's outfit, the same on every machine (from its id): a third in the uniform as it
## comes, the rest in a mix, so a field of bots is not one squad of clones.
static func for_seed(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed * 4099 + 17)
	if rng.randf() < 0.34:
		return clean({})
	var o := {}
	for slot in SLOTS:
		var c := choices(slot)
		o[slot] = c[rng.randi() % c.size()]
	return o


## The outfit as five ints for the wire: [top, pants, shoes, head] as indices in choices().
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
