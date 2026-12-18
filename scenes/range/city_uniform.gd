class_name CityUniform
extends RefCounted
## A muted city cast over the issued camouflage. The atlas material remains shared;
## only an instance uniform differs, and chosen wardrobe pieces are left untouched.

const TINT := {
	"riyadh": Color("6b5b46"), "riyadh_olaya": Color("55585a"),
	"jeddah": Color("596068"), "jeddah_hamra": Color("5f5960"),
	"cairo": Color("4b5158"), "cairo_downtown": Color("424950"),
	"damascus": Color("48503f"), "beirut": Color("46505a"),
	"amman": Color("574d45"), "algiers": Color("455457"),
	"dubai": Color("5d5865"), "deira": Color("55515b"),
	"abudhabi": Color("65594f"), "baghdad": Color("60513e"),
	"tripoli": Color("565747"), "khartoum": Color("66503b"),
}

const TOP := 1
const PANTS := 2
const HEAD := 4


static func mask(outfit: Dictionary) -> int:
	var value := 0
	if String(outfit.get("top", "default")) == "default":
		value |= TOP
	if String(outfit.get("pants", "default")) == "default":
		value |= PANTS
	if String(outfit.get("head", "default")) == "default":
		value |= HEAD
	return value


static func apply(node: Node3D, outfit: Dictionary, city: String, team: int) -> bool:
	if node == null:
		return false
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	if body == null:
		return false
	# Reset first: changing team, city or wardrobe never leaves a stale city cast.
	body.set_instance_shader_parameter("cloth_tint", Vector4.ONE)
	var bits := mask(outfit)
	if team >= 0 or bits == 0 or not TINT.has(city):
		return false
	var tint: Color = TINT[city]
	body.set_instance_shader_parameter("cloth_tint", Vector4(tint.r, tint.g, tint.b, -float(bits)))
	return true
