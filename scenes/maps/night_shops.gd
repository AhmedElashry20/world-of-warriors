extends Node3D
## High and Ultra use the housing in daylight and light it at night.
## Lower levels retain the original night-only lettering.
const ROADS := {"riyadh":"Al Batha", "cairo_downtown":"Merit Pasha Street"}
const WORDS := ["مخبز", "عصائر", "عطارة", "خياطة"]
const COLORS := [Color("ff8354"),Color("49ecdc"),Color("ff75be"),Color("92baff")]
const LIGHT := preload("res://scenes/maps/shop_light.gdshader")
const BathaLight = preload("res://scenes/maps/batha_light.gd")
const Boxes = preload("res://scenes/maps/signs/lightboxes.gd")
var _letters: MeshInstance3D
var _panels: MeshInstance3D
var batha_lamps: Array[Transform3D] = []
var _fronts: Array = []
var _pools: MeshInstance3D
var _projected := false
var reflection: MeshInstance3D
var atlas: ImageTexture

static func point(pair: Array) -> Vector2:
	return Vector2(pair[0],pair[1])


static func fronts(data: Dictionary, city: String) -> Array:
	var roads := []
	for r: Dictionary in data.streets:
		if r.name != ROADS.get(city,"-") or r.width < 10:
			continue
		for j in range(1,r.pts.size()):
			roads.append([point(r.pts[j-1]),point(r.pts[j]),r.width*0.5])
	var result := []
	for b: Dictionary in data.buildings:
		if b.kind not in ["house","commercial"] or b.height < 3.5:
			continue
		var poly := PackedVector2Array()
		for pair: Array in b.poly:
			poly.append(point(pair))
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		for i in poly.size():
			var edge := poly[i]-poly[i-1]
			if edge.length() < 5:
				continue
			var normal := Vector2(edge.y,-edge.x).normalized()
			var count := clampi(int(edge.length()/7.0),1,6)
			for slot in count:
				var mid := poly[i-1]+edge*((slot+0.5)/count)
				var gap := 26.0
				var target := mid
				var radius := 0.0
				for segment: Array in roads:
					var foot := Geometry2D.get_closest_point_to_segment(mid,segment[0],segment[1])
					if mid.distance_to(foot) < gap:
						gap = mid.distance_to(foot)
						target = foot
						radius = segment[2]
				if gap < radius or gap >= 26 or normal.dot(mid.direction_to(target)) < 0.82:
					continue
				result.append([mid, normal, target, radius, b.get("shop", ""), b.height])
	return result


func build(rows: Array, high: bool) -> void:
	if rows.is_empty():
		return
	_fronts = rows
	var viewport := SubViewport.new()
	viewport.size = Vector2i(512,512)
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	var font := load("res://assets/fonts/IBMPlexSansArabic-Regular.ttf") as Font
	for i in WORDS.size():
		var label := Label.new()
		label.text = WORDS[i]
		# The atlas grid has a physical left edge even when the HUD is RTL.
		# Only the text should be mirrored by the locale, never the rectangle.
		label.layout_direction = Control.LAYOUT_DIRECTION_LTR
		label.language = "ar"
		label.text_direction = Control.TEXT_DIRECTION_RTL
		label.add_theme_font_override("font",font)
		# Readable from the player's eye position across Al Batha.
		label.add_theme_font_size_override("font_size",96)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.position.y = i*128
		label.size = Vector2(512,128)
		viewport.add_child(label)
	for mode in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in rows.size():
			var row: Array = rows[i]
			var mid: Vector2 = row[0]
			var n: Vector2 = row[1]
			var road: Vector2 = row[2]
			var dir := road.direction_to(mid)
			var x := Vector3(n.y,0,-n.x)
			var anchor := Vector3(mid.x,2.84,mid.y)+Vector3(n.x,0,n.y)*0.21
			var width := x*3.2
			var depth := Vector3.DOWN*0.8
			if mode != 0:
				var start := road+dir*(float(row[3]) + (2.5 if mode == 1 else -0.2))
				anchor = Vector3(start.x,0.151 if mode == 1 else 0.046,start.y)
				width = Vector3(dir.y,0,-dir.x)*(4.4 if mode == 1 else 3.1)
				depth = -Vector3(dir.x,0,dir.y)*(2.5 if mode == 1 else 6.0)
				anchor += depth*0.5
			for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				st.set_uv(uv)
				st.set_uv2(Vector2(0,(i%4)*0.25))
				st.set_color(COLORS[i%4])
				st.add_vertex(anchor+width*(uv.x-0.5)+depth*(uv.y-0.5))
		var mat := ShaderMaterial.new()
		mat.shader = LIGHT
		mat.set_shader_parameter("layer",mode)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if mode == 0:
			_letters = mi
		elif mode == 1:
			_pools = mi
		elif mode == 2:
			reflection = mi
	set_high(high)
	# UPDATE_ONCE renders even with the parent hidden. Share a single snapshot
	# across the layers and release the canvas, font labels and render target.
	RenderingServer.frame_post_draw.connect(_freeze_atlas.bind(viewport), CONNECT_ONE_SHOT)


func _freeze_atlas(viewport: SubViewport) -> void:
	if not is_instance_valid(viewport) or not viewport.is_inside_tree():
		return
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null or image.is_empty() or not image.get_used_rect().has_area():
		push_error("Empty shop sign atlas")
		return
	atlas = ImageTexture.create_from_image(image)
	for child in get_children():
		if child is MeshInstance3D:
			var mat := child.material_override as ShaderMaterial
			if mat.shader == LIGHT:
				mat.set_shader_parameter("letters", atlas)


func set_high(high: bool) -> void:
	if not reflection:
		return
	# Called during city loading and on quality changes, never by set_night.
	# Keep the low-tier mesh and sign atlas intact on a downgrade.
	if high and not _fronts.is_empty():
		_prepare_high()
	if _panels != null:
		_letters.visible = not high
		_switch_backlight()
	_pools.visible = not (high and _projected)
	reflection.visible = high


func _prepare_high() -> void:
	var city := get_parent() as CityMap
	var tags := Boxes.wall_ids(_fronts, city)
	var palette := COLORS
	if _letters != null and get_parent() != null:
		var picks := Boxes.designs(_fronts)
		palette = Boxes.colors(picks)
		_panels = Boxes.build(_fronts, picks, tags, Quality.is_phone(), city.city if city else "")
		# CityMap hides this node in daylight. The box is owned by the city,
		# so this node's visibility only needs to switch the backlight.
		get_parent().add_child(_panels)
		visibility_changed.connect(_switch_backlight)
	if not batha_lamps.is_empty():
		BathaLight.prepare(reflection, _fronts, batha_lamps, palette, tags)
		_projected = true
	elif _panels != null:
		# Merit Pasha keeps the lighter ground-only pass. The UVs and positions
		# stay the same. Recolour the reflection once when High is first used.
		var arrays := reflection.mesh.surface_get_arrays(0)
		var hues := PackedColorArray()
		for hue: Color in palette:
			for corner in 6:
				hues.append(hue)
		arrays[Mesh.ARRAY_COLOR] = hues
		var streaks := ArrayMesh.new()
		streaks.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		reflection.mesh = streaks
	if _panels != null or _projected:
		_fronts = []


func _switch_backlight() -> void:
	if not is_instance_valid(_panels):
		return
	# A night cost probe can hide this whole group. In daylight the boards
	# remain visible when the night effects are off.
	var city := get_parent() as CityMap
	var daylight := city != null and not city.night
	_panels.visible = not _letters.visible and (daylight or visible)
	if _panels.visible:
		(_panels.material_override as ShaderMaterial).set_shader_parameter("lit", visible)
