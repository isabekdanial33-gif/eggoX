class_name BuildMode
extends Node3D
## [B] building: a see-through piece follows the view (green = fits, red = no room / no materials),
## mouse wheel picks the piece, [R] turns it, LMB nails it in place (hammering is loud),
## RMB / B / Esc leaves. Barricades on a flight square themselves up across it.

const D = preload("res://src/world/dims.gd")
const LIFT := 0.22            # the fit check starts this high (steps under a barricade are fine)

var player: Node3D
var camera: Camera3D
var active := false
var idx := 0
var rot := 0.0
var _ghost: Node3D
var _ghost_id := ""
var _xf := Transform3D()
var _valid := false
var _why := ""
var _ok_mat: StandardMaterial3D
var _bad_mat: StandardMaterial3D
var _busy := false

func _ready() -> void:
	top_level = true
	_ok_mat = _ghost_mat(Color(0.45, 1.0, 0.5, 0.35))
	_bad_mat = _ghost_mat(Color(1.0, 0.3, 0.25, 0.35))

func _ghost_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m

func piece() -> String:
	return BuildPieces.ORDER[idx]

func enter() -> void:
	active = true
	_make_ghost()

func leave() -> void:
	active = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	_hint("")

func _make_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
	_ghost = BuildPieces.make(piece(), 7)["mesh"]
	_ghost_id = piece()
	add_child(_ghost)
	_ghost.top_level = true

func handle_input(event: InputEvent) -> bool:
	if not active:
		if event.is_action_pressed("build"):
			enter()
			return true
		return false
	if event.is_action_pressed("build") or event.is_action_pressed("alt") or event.is_action_pressed("ui_cancel"):
		leave()
		return true
	if event.is_action_pressed("rotate"):
		rot += PI / 4.0
		return true
	if event.is_action_pressed("next_item"):
		idx = (idx + 1) % BuildPieces.ORDER.size()
		_make_ghost()
		return true
	if event.is_action_pressed("prev_item"):
		idx = (idx + BuildPieces.ORDER.size() - 1) % BuildPieces.ORDER.size()
		_make_ghost()
		return true
	for i in BuildPieces.ORDER.size():
		if event.is_action_pressed("hot_%d" % (i + 1)):
			idx = i
			_make_ghost()
			return true
	if event.is_action_pressed("attack"):
		try_place()
		return true
	return false

func _process(_delta: float) -> void:
	if not active or camera == null:
		return
	if _ghost == null or _ghost_id != piece():
		_make_ghost()
	_update_target()
	_ghost.global_transform = _xf
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _ok_mat if _valid else _bad_mat
	var def: Dictionary = BuildPieces.DEFS[piece()]
	var t := "%s  -  %s" % [def["name"], BuildPieces.cost_text(piece(), Game.inventory)]
	if _why != "":
		t += "\n" + _why
	else:
		t += "\n" + String(def["hint"])
	t += "\nЛКМ - поставить · колесо / 1-5 - другое · R - повернуть · ПКМ или B - выйти"
	_hint(t)

func _hint(t: String) -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.call("set_build_hint", t)

## Where the piece would stand and whether it fits.
func _update_target() -> void:
	var id := piece()
	var def: Dictionary = BuildPieces.DEFS[id]
	var size: Vector3 = def["size"]
	var eye := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = []
	if player is CollisionObject3D:
		ex.append((player as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(eye, eye + fwd * 3.0, 1)
	q.exclude = ex
	var hit := space.intersect_ray(q)
	var target := eye + fwd * 2.4
	var yaw := snappedf(atan2(fwd.x, fwd.z), deg_to_rad(15.0)) + rot
	if id == "bed":
		yaw += PI / 2.0               # lies across the view: the landings are wide, not deep
	if not hit.is_empty():
		target = hit["position"]
		var n: Vector3 = hit["normal"]
		if n.y < 0.6:
			var wn := Vector3(n.x, 0.0, n.z).normalized()
			var wall_yaw := atan2(wn.x, wn.z)
			if id in ["bed", "shelf"]:
				# furniture goes flush against the wall you point at (the bed along it)
				yaw = wall_yaw + rot + (PI / 2.0 if id == "bed" else 0.0)
			var rel := yaw - wall_yaw
			var depth := absf(cos(rel)) * size.z + absf(sin(rel)) * size.x
			target += wn * (depth * 0.5 + 0.06)
	var dq := PhysicsRayQueryParameters3D.create(target + Vector3(0, 0.6, 0), target - Vector3(0, 3.0, 0), 1)
	dq.exclude = ex
	var down := space.intersect_ray(dq)
	_valid = false
	_why = ""
	if down.is_empty():
		_xf = Transform3D(Basis(Vector3.UP, yaw), target)
		_why = "Некуда поставить."
		return
	var base: Vector3 = down["position"]
	var flat := (down["normal"] as Vector3).y > 0.97
	# a barricade / wall / door on a flight: centred on it and square across it
	if id in ["barricade", "wall", "door"] and not flat:
		var on_a := base.x > D.W * 0.5
		base.x = (D.XA0 + D.W) * 0.5 if on_a else D.XB1 * 0.5
		yaw = 0.0 if absf(wrapf(yaw, -PI, PI)) < PI / 2 else PI
		# the ramp height at the new x is the same (it only depends on z)
	_xf = Transform3D(Basis(Vector3.UP, yaw), base)
	if bool(def.get("flat", false)) and not flat:
		_why = "Нужен ровный пол - на площадке."
		return
	# room check: the piece's box (lifted a little off the floor) must touch nothing solid
	var shape := BoxShape3D.new()
	var lift := minf(LIFT, size.y * 0.4)
	shape.size = Vector3(maxf(size.x - 0.1, 0.05), maxf(size.y - lift - 0.04, 0.05), maxf(size.z - 0.03, 0.03))
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = shape
	sq.transform = Transform3D(_xf.basis, base + Vector3(0, lift + shape.size.y * 0.5, 0))
	sq.collision_mask = 1
	if not space.intersect_shape(sq, 1).is_empty():
		_why = "Не помещается."
		return
	if not BuildPieces.can_afford(id, Game.inventory):
		_why = "Не хватает материалов."
		return
	if bool(def.get("hammer", false)) and Items.tool_with("hammer", Game.inventory) == "":
		_why = "Нужен молоток."
		return
	_valid = true

func try_place() -> void:
	if _busy:
		return
	if not _valid:
		Audio.play_ui("reader_deny", -10.0)
		if _why != "":
			Game.notify(_why, 1.5)
		return
	var id := piece()
	var bw := get_tree().get_first_node_in_group("build_world")
	if bw == null:
		return
	var c: Dictionary = BuildPieces.DEFS[id]["cost"]
	for k in c:
		Game.inventory.remove(k, int(c[k]))
	_busy = true
	var at := _xf.origin + Vector3(0, 0.6, 0)
	if bool(BuildPieces.DEFS[id].get("hammer", false)):
		for i in 3:
			Audio.play_at("hammer", at, 0.0, 0.1)
			Game.noise.emit(at, 0.9)
			await get_tree().create_timer(0.28).timeout
	bw.call("place", id, _xf)
	Audio.play_at("build_place", at, -2.0)
	Game.notify("Построено: " + String(BuildPieces.DEFS[id]["name"]).to_lower(), 2.0)
	_busy = false
