extends RefCounted
## Baghdad's walls (the "baghdadi" style, Al-Rusafa and Al-Karkh round Al-Mutanabbi Street).
##
## Old Baghdad is bare yellow brick: the small fired-clay bricks, buff to ochre with a few burnt
## redder, laid in thick lime mortar, on the houses, the souqs, Al-Qishla and Al-Mustansiriya alike.
## Since the 1950s much of it has been built again in a neater buff brick, or in concrete
## plastered cream. Each building's wall is chosen when the map is imported ("look", by
## tools/maps/import_city.py's vary_baghdad): "old" (the old yellow brick), "brick" (the newer buff
## brick), "plaster" (cream plaster). Three materials, so up to three meshes a chunk.
##
## (Before 2026-12-12 Baghdad's wall was the sandstone blocks tinted buff, after the red-brick scan
## came out teal and orange like camouflage, 2026-12-04; the Poly Haven brick sets below are buff
## and ochre of their own and need little tint.)


## The style's materials, as CityMap._style_materials returns them: the old brick is also the
## "stone" of the mosques, the shrines and the public buildings (all brick in Baghdad), one
## material less to draw.
static func materials() -> Dictionary:
	var old := old_brick()
	return {"wall": old, "stone": old, "ground": "cobblestone_square"}


## The old yellow brick (Poly Haven's Brown Brick 02, CC0: rough hand-made bricks, buff, ochre and
## a few burnt ones, in a wide sandy mortar), one tile a metre square, its colour kept and a little
## lighter, the dust of the city on it.
static func old_brick() -> Material:
	return _courses(MapKit.building("brown_brick_02", 1.0, "1k", Color(0.97, 0.95, 0.8), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.78, 0.88))


## Its flat roofs, grey cement and tar sealing over the brick, under the dust.
const ROOF := Vector3(0.62, 0.62, 0.64)


## A brick wall keeps its courses level: no second look (the shader blends in, here and there, a
## copy of the texture turned a third of the way round, which on bricks laid them on a slant).
static func _courses(mat: Material) -> Material:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("second_look", 0.0)
		(mat as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
	return mat


## A building's own wall, by its "look" (see above); any other look keeps `mat`.
static func look(name: String, mat: Material) -> Material:
	match name:
		"old":
			return old_brick()
		# The newer machine-made buff brick (Poly Haven's Brick Wall 12, CC0), its orange taken down
		# to the pale buff of Baghdad's yellow brick.
		"brick":
			return _courses(MapKit.building("brick_wall_12", 1.9, "1k", Color(1.08, 1.04, 0.92), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.6, 0.7))
		# Cream plaster over the concrete of the 1960s-80s blocks.
		"plaster":
			var m := MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.91, 0.78))
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
			return m
	return mat
