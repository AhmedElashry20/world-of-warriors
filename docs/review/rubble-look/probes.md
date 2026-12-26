# طريقة التحقق من قياسات الركام

هذه مقتطفات القياس التي شغّلتها خارج نسخة التسليم، لتسهيل مراجعة الأرقام. نفّذتها على نسخ اختبار مستقلة لها نفس الأصول المستوردة. لا يدخل أي من هذه المقاطع في سكربتات اللعبة أو أدوات التصوير في الفرع.

## بيانات المجسّم والتصادم

شغّلت المقطع التالي مرة على الأصل `398859f8` ومرة على كود الفرع، باستخدام `godot --headless --path . --script /path/to/meshcheck.gd`. طابقت أسطر `REPORT` حسب الحالة والمستوى. المعرّفات هنا تخص اختبار الأشكال وحده، ومعرّفات صور الماتش تأتي من بناء المدينة الفعلية.

```gdscript
extends SceneTree
func _initialize():
	call_deferred("_check")

func _check():
	var polygons := [
		PackedVector2Array([Vector2.ZERO,Vector2(10,0),Vector2(10,10),Vector2(0,10)]),
		PackedVector2Array([Vector2.ZERO,Vector2(17,0),Vector2(18,5),Vector2(16,10),Vector2(0,11)]),
		PackedVector2Array([Vector2.ZERO,Vector2(14,0),Vector2(14,4),Vector2(5,4),Vector2(5,12),Vector2(0,12)]),
		PackedVector2Array([Vector2(14,8),Vector2(6,-6),Vector2(2,5)]),
		PackedVector2Array([Vector2.ZERO,Vector2(1.2,0),Vector2(1.2,3.2),Vector2(0,3.2)]),
		PackedVector2Array([Vector2.ZERO,Vector2(125,0),Vector2(125,115),Vector2(0,115)]),
	]
	var heights := [8.3,14.0,7.2,11.0,3.5,53.2]
	var cases := ["square","pentagon","L","triangle","narrow","warehouse"]
	for city in ["riyadh","baghdad","damascus"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+city+".json"))
		var count := 0
		for b in data.buildings:
			if b.kind != "house" or b.height<2.5 or b.poly.size()<3:continue
			var poly := PackedVector2Array()
			for p in b.poly: poly.append(Vector2(p[0],p[1]))
			if absf(CityMap._area(poly))<1.0:continue
			cases.append(city+"_"+str(count))
			heights.append(b.height)
			polygons.append(poly)
			count+=1
			if count==10:break
	var settings := root.get_node("Settings")
	settings.auto_graphics = false
	var m := CityMap.new()
	root.add_child(m)
	m.set_process(false)
	for k in polygons.size():
		var poly: PackedVector2Array = polygons[k]
		m._open_fall({"kind":"house"},poly,heights[k],PackedVector3Array(),m._centroid(poly),null)
	for tier in [0,1,2,3,0]:
		settings.graphics = tier
		for id in polygons.size():
			m._rubble_solid(id)
			var body := m.get_node("RubbleBody_%d"%id)
			var hull := (body.get_child(0) as CollisionShape3D).shape as ConvexPolygonShape3D
			var coll := var_to_bytes([hull.points,m._heap_outline[id],m.heap_top(id)]).hex_encode().sha256_text()
			body.free()
			m._rubble_heap(id)
			var pile := m._rubble[id] as MeshInstance3D
			var mesh: ArrayMesh = pile.mesh
			var sig := PackedStringArray()
			var tris := 0
			var degen := 0
			var mat := mesh.surface_get_material(0) as ShaderMaterial
			var shader := mat.shader.resource_path if mat and mat.shader else "other"
			for n in mesh.get_surface_count():
				var arrays := mesh.surface_get_arrays(n)
				sig.append(var_to_bytes(arrays).hex_encode().sha256_text())
				var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				tris += verts.size()/3
				for i in range(0,verts.size(),3):
					if not verts[i].is_finite() or not verts[i+1].is_finite() or not verts[i+2].is_finite():
						push_error("invalid vertex")
						quit(1)
						return
					if (verts[i]-verts[i+1]).cross(verts[i+2]-verts[i+1]).length_squared()<1e-12:
						degen+=1
			print("REPORT ",JSON.stringify({"tier":tier,"k":id,"case":cases[id],"tris":tris,"surfaces":mesh.get_surface_count(),"geom":",".join(sig),"physics":coll,"degen":degen,"shader":shader,"shadow":pile.cast_shadow}))
			pile.free()
			m._rubble.erase(id)
	m.free()
	quit()
```

## مطابقة المجسّم القديم في نفس الإطار

في نسخة مؤقتة من الفرع ألحقت بنهاية `scenes/maps/city_map.gd` نسخ الدوال `_rubble_heap` و`_rubble_box` و`_rubble_ground` من `398859f8`. داخل النسخ الثلاث فقط استبدلت بادئة `_rubble_` لهذه الأسماء الثلاثة فقط بـ`_reference_`، مع الإبقاء على باقي الدوال المشتركة كما هي. غيّرت ناتج `_reference_heap` من `void` إلى `MeshInstance3D`، واسم العقدة إلى `Review_%d`. استبدلت السطر `_rubble[id] = mi` بـ`return mi` ليظل المبنى الأصلي مسجّلًا في قاموس الماتش. يمكن التحقق من أن المقطع الملحق بالكامل، بما فيه فواصل الأسطر، له بصمة SHA-256 التالية.

`ef96a178ca599210a041c60f5d5e409388277c06f38b26501cf592a1f1e37871`

بعد السطر الذي يطبع `SPOT %s fall t=` في `tools/spot_shots.gd` أضفت المقطع التالي خارج حلقة الأزمنة، ثم شغّلت [أمر التصوير](README.md). اللقطات العادية تسبق المقارنة. تُقاس كل حالة بوقت الحائط على نفس الكاميرا، وتُستبعد قراءة الصورة وكتابتها على القرص من العينة.

```gdscript
	# Once the stock shot at seven seconds is saved, change just this building's mesh.
	if not city.fallen.has(id) or not city._rubble.has(id):
		push_error("Unsettled rubble")
		get_tree().quit(1)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	Engine.time_scale = 0.0
	var pile := city._rubble[id] as MeshInstance3D
	var ref := city._reference_heap(id)
	ref.scale = pile.scale
	print("POSITION city=%s tier=%d building=%d eye=%s forward=%s scale=%s" % [city.city, Settings.graphics, id, cam.global_position, -cam.global_basis.z, pile.scale])
	for mesh_node: MeshInstance3D in [ref,pile]:
		var tris := 0
		var sig := PackedStringArray()
		for i in mesh_node.mesh.get_surface_count():
			var arrays := mesh_node.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			tris += (indices.size() if indices != null else points.size()) / 3
			sig.append(var_to_bytes(arrays).hex_encode().sha256_text())
		print("HEAP %s surfaces=%d tris=%d hash=%s" % ["before" if mesh_node == ref else "after", mesh_node.mesh.get_surface_count(), tris, ",".join(sig)])
	var first: Image
	var previous: Image
	for tag in ["verify","before","off","after"]:
		ref.visible = tag == "before"
		pile.visible = tag == "after" or tag == "verify"
		for i in 4:
			await RenderingServer.frame_post_draw
		var n := 12 if tag in ["before","after"] else 0
		var begin := Time.get_ticks_usec()
		for i in n:
			await RenderingServer.frame_post_draw
		var elapsed := Time.get_ticks_usec() - begin
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("AUDIT %s draws=%d primitives=%d frames=%d us=%d" % [tag,dc,pr,n,elapsed])
		var shot := get_viewport().get_texture().get_image()
		if tag=="verify":
			first=shot
		if n>0:
			print("SPOT %s fall t=7.0 draw_calls=%d primitives=%d pair=%s" % [view, dc, pr,tag])
			if shot.save_png(_dir.path_join(tag+".png"))!=OK:
				push_error("Comparison capture failed")
				get_tree().quit(1)
				return
		if tag=="before":
			previous=shot
		if tag=="after":
			print("CHECK restored=",first.get_data()==shot.get_data()," same=",previous.get_data()==shot.get_data())
	ref.queue_free()
	Engine.time_scale = 1.0
	get_tree().paused = false
```

## تكلفة الإنشاء

في نسخة القياس نفسها كررت اختبار الأشكال أعلاه بسكربت مستقل `cost.gd`. استخدمت أول المقطع إلى ما قبل `for tier in`، ثم وضعت بقية قياس الوقت التالية. السطر `COST` يعطي اسم البيت والجودة ورقم الجولة والنسخة والمدة بالميكروثانية.

```gdscript
	for tier in [0, 2]:
		settings.graphics = tier
		for round_id in range(-2, 12):
			for i in 30:
				var id := 6 + (i + (round_id+2)*11)%30
				for k in 2:
					var legacy := (i + k + round_id) % 2 == 0
					var t0 := Time.get_ticks_usec()
					var pile: MeshInstance3D
					if legacy:
						pile = m._reference_heap(id)
					else:
						m._rubble_heap(id)
						pile = m._rubble[id]
					var dt := Time.get_ticks_usec() - t0
					assert(pile.mesh.get_surface_count() == (2 if tier == 0 or legacy else 1))
					if round_id >= 0:
						print("COST,%s,%d,%d,%s,%d" % [cases[id], tier, round_id, "before" if legacy else "after", dt])
					pile.free()
					if not legacy:
						m._rubble.erase(id)
	m.free()
	quit()
```
