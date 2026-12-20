class_name RiyadhLook
## The second developer's place for Riyadh's own surfaces (AI_COLLAB.md, 2026-12-20): the map hands
## each Riyadh material here once, on Medium, High and Ultra only, and draws whatever comes back.
## Low never calls it, so the owner's phone on Low keeps its look to the pixel.
## Each function gets the material the map built and its tier (Quality.MEDIUM, HIGH or ULTRA) and
## returns it as is, a tuned copy (duplicate() first: the map shares materials between buildings),
## or another material on the same shader. Nothing here may add a mesh, a light or a texture
## bigger than 2k.


## Riyadh's map ("najdi" style, data/maps/riyadh.json) on Medium and up.
static func on(map: Node, tier: int) -> bool:
	return tier >= Quality.MEDIUM and String(map.data.get("style", "")) == "najdi"


## A building's wall. look: "" (the district's Najdi mud plaster), "cream", "white" or "stone"
## (riyadh_city.gd look()); kind: the building's kind ("house", "shop", "mosque" ...).
static func wall(mat: Material, look: String, kind: String, tier: int) -> Material:
	return mat


## The asphalt of the main roads (aerial_asphalt_01 at 8 m).
static func road(mat: Material, tier: int) -> Material:
	return mat


## The sidewalks and paved lanes (PavingStones071 on Medium and up).
static func paving(mat: Material, tier: int) -> Material:
	return mat
