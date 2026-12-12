class_name BuildPieces
## What can be built from boards, what it costs and how it looks. Every board is a real board:
## a box textured with one row cut out of the CC0 "raw plank wall" scan, so no two look alike.

const DEFS := {
	"barricade": {"name": "Баррикада", "cost": {"plank": 3, "nails": 6}, "hp": 140.0, "blocks": true, "hammer": true,
		"size": Vector3(1.2, 1.15, 0.14), "solid": true,
		"hint": "Перегораживает пролёт: чтобы пройти, монстру придётся её ломать."},
	"wall": {"name": "Стенка из досок", "cost": {"plank": 4, "nails": 8}, "hp": 200.0, "blocks": true, "hammer": true,
		"size": Vector3(1.0, 2.1, 0.1), "solid": true, "hint": "Глухая стенка. Из нескольких выйдет комната."},
	"door": {"name": "Дверь из досок", "cost": {"plank": 4, "nails": 6, "wire": 1}, "hp": 130.0, "blocks": true, "hammer": true,
		"size": Vector3(0.9, 2.0, 0.1), "solid": true, "hint": "Открывается изнутри и снаружи. Закрытая держит монстров."},
	"bed": {"name": "Лежанка", "cost": {"plank": 2, "rag": 2}, "hp": 60.0, "blocks": false, "hammer": false,
		"size": Vector3(0.75, 0.3, 1.85), "solid": false, "flat": true, "hint": "Спать на ней лучше, чем на бетоне."},
	"shelf": {"name": "Полка", "cost": {"plank": 3, "nails": 4}, "hp": 80.0, "blocks": false, "hammer": true,
		"size": Vector3(0.9, 1.3, 0.32), "solid": false, "flat": true, "hint": "Складывай на неё вещи - они останутся тут."},
}
const ORDER := ["barricade", "wall", "door", "bed", "shelf"]

# rows of boards in raw_plank_wall_diff.jpg (pixels, 1024 px tile ~ 1.9 m)
const ROWS := [24, 79, 128, 185, 243, 302, 357, 409, 464, 515, 569, 620, 676, 728, 779, 832, 886, 940, 991, 1048]
const TEX_M := 1.9
const T := 0.022              # board thickness

static var _mat: StandardMaterial3D
static var _cloth: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_texture = load("res://assets/textures/pbr/raw_plank_wall_diff.jpg")
		_mat.normal_enabled = true
		_mat.normal_texture = load("res://assets/textures/pbr/raw_plank_wall_nor.jpg")
		_mat.roughness_texture = load("res://assets/textures/pbr/raw_plank_wall_rough.jpg")
		_mat.albedo_color = Color(0.86, 0.84, 0.8)
		_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _mat

static func cloth() -> StandardMaterial3D:
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.albedo_color = Color(0.2, 0.21, 0.18)
		_cloth.roughness = 1.0
	return _cloth

## Adds one board to st. xf places the board centre; the board's length runs along local X,
## its face along local Y (width), thickness along local Z.
static func board(st: SurfaceTool, xf: Transform3D, length: float, width: float, rng: RandomNumberGenerator, thick := T) -> void:
	var row := rng.randi() % (ROWS.size() - 1)
	var v0 := (float(ROWS[row]) + 4.0) / 1024.0
	var v1 := (float(ROWS[row + 1]) - 4.0) / 1024.0
	var u0 := rng.randf()
	var u1 := u0 + length / TEX_M
	var hx := length * 0.5
	var hy := width * 0.5
	var hz := thick * 0.5
	var ve := v0 + (v1 - v0) * 0.15            # edges and ends: a thin slice of the same board
	var faces := [
		[Vector3(0, 0, 1), [Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], [Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)]],
		[Vector3(0, 0, -1), [Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)], [Vector2(u1, v1), Vector2(u0, v1), Vector2(u0, v0), Vector2(u1, v0)]],
		[Vector3(0, 1, 0), [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)], [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, ve), Vector2(u0, ve)]],
		[Vector3(0, -1, 0), [Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, ve), Vector2(u0, ve)]],
		[Vector3(1, 0, 0), [Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)], [Vector2(u0, v1), Vector2(u0 + 0.01, v1), Vector2(u0 + 0.01, v0), Vector2(u0, v0)]],
		[Vector3(-1, 0, 0), [Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)], [Vector2(u0, v1), Vector2(u0 + 0.01, v1), Vector2(u0 + 0.01, v0), Vector2(u0, v0)]],
	]
	for fc in faces:
		var n: Vector3 = xf.basis * (fc[0] as Vector3)
		var vs: Array = fc[1]
		var uvs: Array = fc[2]
		for k in [0, 2, 1, 0, 3, 2]:   # Godot: clockwise = front
			st.set_normal(n.normalized())
			st.set_uv(uvs[k])
			st.add_vertex(xf * (vs[k] as Vector3))

static func _rot(axis: Vector3, a: float) -> Basis:
	return Basis(axis, a)

## Builds the look of a piece. Returns {"mesh": Node3D, "boxes": [[Transform3D, Vector3], ...], "leaf": Node3D|null}.
## Local frame: origin on the floor at the piece centre, the piece faces -Z / +Z.
static func make(id: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boxes: Array = []
	var root := Node3D.new()
	var leaf: Node3D = null
	var extra: Array[MeshInstance3D] = []
	var V := Basis(Vector3(0, 0, 1), PI / 2)     # board standing upright (length along Y)
	match id:
		"barricade":
			# two uprights reaching into the steps, boards nailed across at odd angles
			for sx in [-0.46, 0.46]:
				board(st, Transform3D(V, Vector3(sx + rng.randf_range(-0.03, 0.03), 0.47, 0.035)), 1.38, 0.1, rng, 0.04)
			var ys := [0.22, 0.52, 0.8, 1.04]
			for i in ys.size():
				var y: float = ys[i] + rng.randf_range(-0.04, 0.04)
				var tilt := rng.randf_range(-0.09, 0.09)
				board(st, Transform3D(Basis(Vector3(0, 0, 1), tilt), Vector3(rng.randf_range(-0.03, 0.03), y, 0.0)), rng.randf_range(1.16, 1.26), rng.randf_range(0.12, 0.16), rng)
			if rng.randf() < 0.7:
				board(st, Transform3D(Basis(Vector3(0, 0, 1), 0.62 * (1 if rng.randf() < 0.5 else -1)), Vector3(0, 0.62, -0.025)), 1.25, 0.11, rng)
			boxes.append([Transform3D(Basis(), Vector3(0, 0.6, 0.01)), Vector3(1.2, 1.2, 0.1)])
		"wall":
			var n := 7
			for i in n:
				var x := -0.5 + (i + 0.5) / n
				board(st, Transform3D(V, Vector3(x, 1.05 + rng.randf_range(-0.02, 0.02), 0.0)), rng.randf_range(2.04, 2.1), 1.0 / n - 0.006, rng)
			for y in [0.35, 1.75]:
				board(st, Transform3D(Basis(), Vector3(0, y, 0.026)), 0.98, 0.1, rng, 0.03)
			boxes.append([Transform3D(Basis(), Vector3(0, 1.05, 0.01)), Vector3(1.0, 2.1, 0.08)])
		"door":
			# the leaf turns on its left edge (local x = -0.45)
			leaf = Node3D.new()
			leaf.name = "Leaf"
			leaf.position = Vector3(-0.45, 0, 0)
			var lst := SurfaceTool.new()
			lst.begin(Mesh.PRIMITIVE_TRIANGLES)
			var n2 := 6
			for i in n2:
				board(lst, Transform3D(V, Vector3(0.02 + (i + 0.5) * 0.86 / n2, 1.0, 0.0)), 1.96, 0.86 / n2 - 0.005, rng)
			for y in [0.3, 1.7]:
				board(lst, Transform3D(Basis(), Vector3(0.45, y, 0.025)), 0.8, 0.1, rng, 0.028)
			board(lst, Transform3D(Basis(Vector3(0, 0, 1), atan2(1.4, 0.72)), Vector3(0.45, 1.0, 0.025)), 1.5, 0.09, rng, 0.028)
			lst.generate_tangents()
			var lmi := MeshInstance3D.new()
			lmi.mesh = lst.commit()
			lmi.material_override = material()
			leaf.add_child(lmi)
			# frame: two posts and a lintel
			for sx in [-0.47, 0.47]:
				board(st, Transform3D(V, Vector3(sx, 1.03, 0.03)), 2.06, 0.06, rng, 0.05)
			board(st, Transform3D(Basis(), Vector3(0, 2.04, 0.03)), 1.0, 0.07, rng, 0.05)
			boxes.append([Transform3D(Basis(), Vector3(0, 1.0, 0.0)), Vector3(0.9, 2.0, 0.08)])
		"bed":
			# a pallet: bearers across, boards along, a blanket and a rolled-up jacket for a pillow
			for z in [-0.8, 0.0, 0.8]:
				board(st, Transform3D(Basis(Vector3(1, 0, 0), PI / 2), Vector3(0, 0.05, z)), 0.75, 0.09, rng, 0.07)
			for i in 5:
				var x := -0.3 + i * 0.15
				board(st, Transform3D(Basis(Vector3(0, 1, 0), PI / 2) * Basis(Vector3(1, 0, 0), PI / 2), Vector3(x, 0.105, 0.0)), 1.85, 0.12, rng)
			var bl := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.66, 0.05, 1.45)
			bl.mesh = bm
			bl.position = Vector3(0, 0.145, 0.15)
			bl.rotation.y = rng.randf_range(-0.05, 0.05)
			bl.material_override = cloth()
			extra.append(bl)
			var pw := MeshInstance3D.new()
			var cm := CapsuleMesh.new()
			cm.radius = 0.08
			cm.height = 0.55
			pw.mesh = cm
			pw.rotation.z = PI / 2
			pw.position = Vector3(0, 0.2, -0.72)
			pw.material_override = cloth()
			extra.append(pw)
			boxes.append([Transform3D(Basis(), Vector3(0, 0.08, 0)), Vector3(0.75, 0.16, 1.85)])
		"shelf":
			var SIDE := Basis(Vector3(0, 1, 0), PI / 2) * V
			for sx in [-0.44, 0.44]:
				board(st, Transform3D(SIDE, Vector3(sx, 0.65, 0)), 1.3, 0.3, rng)
				boxes.append([Transform3D(Basis(), Vector3(sx, 0.65, 0)), Vector3(T, 1.3, 0.3)])
			for y in [0.06, 0.48, 0.9, 1.28]:
				board(st, Transform3D(Basis(Vector3(1, 0, 0), PI / 2), Vector3(0, y, 0)), 0.9, 0.3, rng)
				boxes.append([Transform3D(Basis(), Vector3(0, y, 0)), Vector3(0.9, T, 0.3)])
			board(st, Transform3D(Basis(Vector3(0, 0, 1), 0.6), Vector3(0, 0.67, 0.15)), 1.05, 0.07, rng)
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material()
	root.add_child(mi)
	for e in extra:
		root.add_child(e)
	if leaf:
		root.add_child(leaf)
	return {"mesh": root, "boxes": boxes, "leaf": leaf}

static func can_afford(id: String, inv: Inventory) -> bool:
	var c: Dictionary = DEFS[id]["cost"]
	for k in c:
		if inv.count(k) < int(c[k]):
			return false
	return true

static func cost_text(id: String, inv: Inventory) -> String:
	var c: Dictionary = DEFS[id]["cost"]
	var parts: Array = []
	for k in c:
		parts.append("%s %d/%d" % [Items.name_of(k).to_lower(), inv.count(k), int(c[k])])
	return ", ".join(parts)
