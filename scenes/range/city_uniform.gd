extends RefCounted
## Multipliers for the original olive atlas. Keep a common printed jacket and vary
## the issued trousers, helmet, plate carrier and accessories per instance.
## Explicit wardrobe slots take priority in the atlas shader's wear branch.
const TINT := {
	"riyadh": Vector3(1.58, 1.29, 1.04),
	"riyadh_olaya": Vector3(1.31, 1.17, 1.14),
	"jeddah": Vector3(1.24, 1.27, 1.43),
	"jeddah_hamra": Vector3(1.37, 1.25, 1.32),
	"cairo": Vector3(0.82, 0.83, 1.04),
	"cairo_downtown": Vector3(0.69, 0.73, 0.98),
	"damascus": Vector3(0.79, 0.96, 0.69),
	"dubai": Vector3(1.28, 1.21, 1.44),
	"abudhabi": Vector3(1.51, 1.33, 1.23),
	"amman": Vector3(1.18, 0.97, 0.91),
	"deira": Vector3(1.11, 1.03, 1.15),
	"baghdad": Vector3(1.29, 1.07, 0.76),
	"tripoli": Vector3(1.12, 1.13, 0.97),
	"algiers": Vector3(0.74, 0.86, 0.89),
	"beirut": Vector3(0.62, 0.75, 1.14),
	"khartoum": Vector3(1.39, 1.04, 0.68),
}


static func apply(node: Node3D, outfit: Dictionary, city: String) -> bool:
	if not TINT.has(city):
		return false
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	if not body or not body.mesh or body.mesh.get_surface_count() != 1:
		return false
	var src := body.mesh.surface_get_material(0)
	if not src or src.resource_name != NimrModel.ATLAS_NAME:
		return false
	var team: Variant = body.get_instance_shader_parameter("team")
	if team != null and float(team) >= 0.0:
		return false
	var slots := outfit.duplicate()
	if slots.get("top", "default") == "default":
		slots["top"] = "urban"
	# Only wardrobe choices can affect the cache key. No city or team key.
	body.set_surface_override_material(0, NimrModel.atlas_material(slots))
	var tint: Vector3 = TINT[city]
	body.set_instance_shader_parameter("cloth_tint", Vector4(tint.x, tint.y, tint.z, 2.0))
	return true
