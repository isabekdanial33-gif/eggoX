class_name Kit
extends RefCounted
## Procedural mesh builder: accumulates triangles per material key, then bakes
## everything into one ArrayMesh with one surface per material.
## Godot uses CLOCKWISE winding for front faces; tri() fixes winding from the given normal.

var _st: Dictionary = {}   # key -> SurfaceTool
var _order: Array[String] = []

func _tool(key: String) -> SurfaceTool:
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = st
		_order.append(key)
	return _st[key]

func tri(key: String, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var st := _tool(key)
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b; b = c; c = t
	st.set_normal(n); st.add_vertex(a)
	st.set_normal(n); st.add_vertex(b)
	st.set_normal(n); st.add_vertex(c)

func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, center: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c + d) * 0.25 - center) < 0.0:
		n = -n
	tri(key, a, b, c, n)
	tri(key, a, c, d, n)

## Axis aligned box.
func box(key: String, mn: Vector3, mx: Vector3) -> void:
	var c := (mn + mx) * 0.5
	var p := [
		Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mn.x, mx.y, mn.z),
		Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z)]
	_box8(key, p, c)

## Oriented box: center, basis (columns = local axes), full size.
func obox(key: String, center: Vector3, basis: Basis, size: Vector3) -> void:
	var h := size * 0.5
	var p := []
	for s in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]:
		p.append(center + basis * Vector3(s.x * h.x, s.y * h.y, s.z * h.z))
	_box8(key, p, center)

func _box8(key: String, p: Array, c: Vector3) -> void:
	quad(key, p[0], p[1], p[2], p[3], c)
	quad(key, p[4], p[5], p[6], p[7], c)
	quad(key, p[0], p[1], p[5], p[4], c)
	quad(key, p[3], p[2], p[6], p[7], c)
	quad(key, p[0], p[3], p[7], p[4], c)
	quad(key, p[1], p[2], p[6], p[5], c)

## Convex 4-point polygon in the (z, y) plane extruded along x from x0 to x1.
func prism_x(key: String, x0: float, x1: float, pts: Array) -> void:
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	var c := Vector3.ZERO
	for q in pts:
		a.append(Vector3(x0, q.y, q.x)); b.append(Vector3(x1, q.y, q.x))
		c += Vector3((x0 + x1) * 0.5, q.y, q.x)
	c /= pts.size()
	quad(key, a[0], a[1], a[2], a[3], c)
	quad(key, b[0], b[1], b[2], b[3], c)
	for i in 4:
		var j := (i + 1) % 4
		quad(key, a[i], a[j], b[j], b[i], c)

## Cylinder between two points with smooth normals.
func cyl(key: String, p1: Vector3, p2: Vector3, r: float, seg: int = 10, caps: bool = true) -> void:
	var st := _tool(key)
	var axis := (p2 - p1)
	if axis.length() < 0.0001:
		return
	var d := axis.normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
	var v := d.cross(u).normalized()
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var n0 := u * cos(a0) + v * sin(a0)
		var n1 := u * cos(a1) + v * sin(a1)
		var q0 := p1 + n0 * r; var q1 := p1 + n1 * r
		var q2 := p2 + n1 * r; var q3 := p2 + n0 * r
		var nf := (n0 + n1).normalized()
		_tri_smooth(st, q0, q1, q2, n0, n1, n1, nf)
		_tri_smooth(st, q0, q2, q3, n0, n1, n0, nf)
		if caps:
			tri(key, p1, q0, q1, -d)
			tri(key, p2, q3, q2, d)

func _tri_smooth(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nf: Vector3) -> void:
	if (b - a).cross(c - a).dot(nf) > 0.0:
		var t := b; b = c; c = t
		var tn := nb; nb = nc; nc = tn
	st.set_normal(na); st.add_vertex(a)
	st.set_normal(nb); st.add_vertex(b)
	st.set_normal(nc); st.add_vertex(c)

## Rectangular beam between two points (w = width, h = height of cross-section).
func beam(key: String, p1: Vector3, p2: Vector3, w: float, h: float) -> void:
	var d := (p2 - p1).normalized()
	var side := d.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(d).normalized()
	var b := Basis(side, up, d)
	obox(key, (p1 + p2) * 0.5, b, Vector3(w, h, (p2 - p1).length()))

func build(materials: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in _order:
		var st: SurfaceTool = _st[key]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, materials.get(key.get_slice("#", 0)))
	return mesh
