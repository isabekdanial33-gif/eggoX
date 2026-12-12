class_name ItemModels
## The 3D look of an item from Items.DB: a CC0 Poly Haven model, a debris prop or a plain box.
## Every visual is normalised (centred in x/z, resting on y = 0), so physics boxes, placement and
## icons can all use size(). Also used for level dressing: model_node("ph:cement_bag").

static var _scenes: Dictionary = {}
static var _sizes: Dictionary = {}

static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

static func _match(n: String, parts: Array) -> bool:
	for p in parts:
		var ps := String(p)
		if ps.ends_with("*"):
			if n.begins_with(ps.left(ps.length() - 1)):
				return true
		elif n == ps:
			return true
	return false

## A model reference like "ph:crowbar_01" or "prop:paint_can" -> normalised Node3D.
static func model_node(model: String, parts: Array = [], scale := 1.0, tint := Color.WHITE, wear := 1) -> Node3D:
	var inner: Node3D
	if model.begins_with("ph:"):
		var mid := model.substr(3)
		inner = _scene("res://assets/models/ph/%s/%s.gltf" % [mid, mid]).instantiate()
	elif model.begins_with("prop:"):
		inner = _scene("res://assets/models/props/%s.glb" % model.substr(5)).instantiate()
		for mi in inner.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for i in m.mesh.get_surface_count():
				var sm := m.mesh.surface_get_material(i)
				if sm:
					m.set_surface_override_material(i, Mats.get_mat(sm.resource_name, wear, true, false))
	else:
		return null
	if not parts.is_empty():
		for mi in inner.find_children("*", "MeshInstance3D", true, false):
			if not _match(String(mi.name), parts):
				mi.get_parent().remove_child(mi)
				mi.free()
	if tint != Color.WHITE:
		for mi in inner.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for i in m.mesh.get_surface_count():
				var base := m.get_active_material(i) as StandardMaterial3D
				if base:
					var d := base.duplicate() as StandardMaterial3D
					d.albedo_color = d.albedo_color * tint
					m.set_surface_override_material(i, d)
	inner.scale = Vector3.ONE * scale
	return _normalise(inner)

static func _box(size: Vector3, col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.75
	mi.material_override = m
	mi.position.y = size.y * 0.5
	var root := Node3D.new()
	root.add_child(mi)
	return root

## Wrap `inner` so its bounds are centred in x/z and start at y = 0.
static func _normalise(inner: Node3D) -> Node3D:
	var root := Node3D.new()
	root.add_child(inner)
	var bb := bounds(root)
	inner.position -= Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
	return root

## Bounds of all meshes under `root`, in root's space.
static func bounds(root: Node3D) -> AABB:
	var res := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := m.transform
		var p := m.get_parent()
		while p and p != root:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var a := t * m.get_aabb()
		if first:
			res = a
			first = false
		else:
			res = res.merge(a)
	return res

static func instance(id: String) -> Node3D:
	var it := Items.info(id)
	var model: String = it.get("model", "")
	var n: Node3D = null
	if model != "":
		n = model_node(model, it.get("parts", []), float(it.get("scale", 1.0)), it.get("tint", Color.WHITE))
	if n == null:
		n = _box(it.get("size", Vector3(0.1, 0.1, 0.1)), it.get("color", Color(0.5, 0.5, 0.5)))
	n.name = "Model"
	return n

## Size of the item's normalised bounds (cached).
static func size(id: String) -> Vector3:
	if not _sizes.has(id):
		var n := instance(id)
		_sizes[id] = bounds(n).size
		n.free()
	return _sizes[id]
