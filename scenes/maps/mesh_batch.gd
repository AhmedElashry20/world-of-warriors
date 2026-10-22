class_name MeshBatch
extends RefCounted
## Collects boxes for many buildings into a few meshes: one SurfaceTool per (chunk, material).
## A whole town district then draws in a handful of calls instead of one per wall and window.
## Vertex colours tint parts of a surface (dark window glass on the wood material, for example).

const CHUNK := 40.0
## Box faces (in the box's own axes; BACK is +Z, FRONT is -Z), for `skip` in add_box(): faces
## that can never be seen (resting on the ground or a wall, or inside one) are left out.
const RIGHT := 1
const LEFT := 2
const TOP := 4
const BOTTOM := 8
const BACK := 16
const FRONT := 32

var _tools := {}
var _materials := {}


func add_box(material: Material, xform: Transform3D, size: Vector3, color := Color.WHITE, skip := 0) -> void:
	var c := xform.origin
	var key := "%d_%d|%d" % [floori(c.x / CHUNK), floori(c.z / CHUNK), material.get_instance_id()]
	var st: SurfaceTool = _tools.get(key)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_materials[key] = material
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]
	for i in faces.size():
		if skip & (1 << i):
			continue
		var f: Array = faces[i]
		var n: Vector3 = f[0]
		var u: Vector3 = f[2]
		var v: Vector3 = f[1]
		var centre := n * h
		var eu := u * h
		var ev := v * h
		var corners := [centre - eu - ev, centre + eu - ev, centre + eu + ev, centre - eu + ev]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		var wn := (xform.basis * n).normalized()
		# Seen from outside the corners run clockwise, Godot's front-face winding.
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(color)
			st.set_normal(wn)
			st.set_uv(uvs[idx] * Vector2(eu.length() * 2.0, ev.length() * 2.0))
			st.add_vertex(xform * corners[idx])


## Builds the collected geometry as MeshInstance3D children of `parent`, one per chunk. The
## chunk's shadow comes from a second instance with all its materials in one surface (shadows
## only), so the shadow passes draw a chunk once instead of once per material.
func commit(parent: Node3D, visibility_end := 0.0) -> void:
	var by_chunk := {}
	var shadow := {}
	for key: String in _tools:
		var chunk := key.split("|")[0]
		if not by_chunk.has(chunk):
			by_chunk[chunk] = ArrayMesh.new()
			shadow[chunk] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
		var st: SurfaceTool = _tools[key]
		# Corners shared by a face's two triangles become one vertex.
		st.index()
		st.generate_tangents()
		var arrays := st.commit_to_arrays()
		var mesh: ArrayMesh = by_chunk[chunk]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[key])
		var sh: Array = shadow[chunk]
		var base: int = sh[0].size()
		sh[0].append_array(arrays[Mesh.ARRAY_VERTEX])
		sh[1].append_array(arrays[Mesh.ARRAY_NORMAL])
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			sh[2].append(base + i)
	for chunk in by_chunk:
		var sh: Array = shadow[chunk]
		var sa := []
		sa.resize(Mesh.ARRAY_MAX)
		sa[Mesh.ARRAY_VERTEX] = sh[0]
		sa[Mesh.ARRAY_NORMAL] = sh[1]
		sa[Mesh.ARRAY_INDEX] = sh[2]
		var caster := MeshInstance3D.new()
		caster.name = "ChunkShadow_" + chunk
		caster.mesh = ArrayMesh.new()
		caster.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
		caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_" + chunk
		mi.mesh = by_chunk[chunk]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for m: MeshInstance3D in [mi, caster]:
			if visibility_end > 0.0:
				m.visibility_range_end = visibility_end
			parent.add_child(m)
