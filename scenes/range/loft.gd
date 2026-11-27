class_name Loft
extends RefCounted
## Smooth shapes from runs of cross-sections (a body, a neck, a leg): each ring an ellipse round
## a point of a path, `rx` across and `ry` the other way, the rings joined into one surface with
## smooth normals and closed at both ends. Used for the animals made in code (CamelModel).

const SIDES := 14


## [[centre: Vector3, rx: float, ry: float], ...] along its path, at least two.
static func tube(rings: Array, sides := SIDES) -> ArrayMesh:
	var n := rings.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var frames: Array = []
	for i in n:
		var c: Vector3 = rings[i][0]
		var prev: Vector3 = rings[maxi(i - 1, 0)][0]
		var next: Vector3 = rings[mini(i + 1, n - 1)][0]
		var t := (next - prev).normalized()
		if t.length() < 0.5:
			t = Vector3.FORWARD
		# Its "across" is level (x) wherever it can be: the ellipses keep their sides level.
		var hint := Vector3.UP if absf(t.dot(Vector3.UP)) < 0.9 else Vector3.BACK
		var side := hint.cross(t).normalized()
		var up := t.cross(side).normalized()
		frames.append([side, up, t])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_pts: Array = []
	for i in n:
		var c: Vector3 = rings[i][0]
		var rx: float = rings[i][1]
		var ry: float = rings[i][2]
		var side: Vector3 = frames[i][0]
		var up: Vector3 = frames[i][1]
		var pts: Array = []
		for k in sides:
			var a := TAU * k / sides
			var p := c + side * cos(a) * rx + up * sin(a) * ry
			var nrm := (side * cos(a) / maxf(rx, 0.001) + up * sin(a) / maxf(ry, 0.001)).normalized()
			pts.append([p, nrm])
		ring_pts.append(pts)
	for i in n - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var a: Array = ring_pts[i][k]
			var b: Array = ring_pts[i][k2]
			var c: Array = ring_pts[i + 1][k2]
			var d: Array = ring_pts[i + 1][k]
			for v: Array in [a, d, c, a, c, b]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	# The ends closed: a fan to each end's centre, nudged out along the path.
	for end: int in [0, n - 1]:
		var c: Vector3 = rings[end][0]
		var t: Vector3 = frames[end][2] * (-1.0 if end == 0 else 1.0)
		var tip := c + t * minf(float(rings[end][1]), float(rings[end][2])) * 0.5
		for k in sides:
			var k2 := (k + 1) % sides
			var a: Array = ring_pts[end][k]
			var b: Array = ring_pts[end][k2]
			var tri: Array = [a, b] if end == 0 else [b, a]
			st.set_normal(t)
			st.add_vertex(tip)
			for v: Array in tri:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()


## A straight round rod from `a` to `b`, `r` thick.
static func rod(a: Vector3, b: Vector3, r: float) -> ArrayMesh:
	return tube([[a, r, r], [b, r, r]], 8)
