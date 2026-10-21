class_name MeshBatch
extends RefCounted
## Collects boxes for many buildings into a few meshes: one SurfaceTool per (chunk, material).
## A whole town district then draws in a handful of calls instead of one per wall and window.
## Vertex colours tint parts of a surface (dark window glass on the wood material, for example).

const CHUNK := 40.0

var _tools := {}
var _materials := {}


func add_box(material: Material, xform: Transform3D, size: Vector3, color := Color.WHITE) -> void:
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
	for f in faces:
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


## Builds the collected geometry as MeshInstance3D children of `parent`, one per chunk.
func commit(parent: Node3D, visibility_end := 0.0) -> void:
	var by_chunk := {}
	for key: String in _tools:
		var chunk := key.split("|")[0]
		if not by_chunk.has(chunk):
			by_chunk[chunk] = ArrayMesh.new()
		var st: SurfaceTool = _tools[key]
		st.generate_tangents()
		var mesh: ArrayMesh = by_chunk[chunk]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[key])
	for chunk in by_chunk:
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_" + chunk
		mi.mesh = by_chunk[chunk]
		if visibility_end > 0.0:
			mi.visibility_range_end = visibility_end
		parent.add_child(mi)
