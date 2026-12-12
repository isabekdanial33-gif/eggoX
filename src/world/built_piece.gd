class_name BuiltPiece
extends Interactable
## Something the player built from boards (see BuildPieces). Blocks the way, can be hit by
## monsters until it gives, doors open and close, a bed is slept on, a shelf holds things.
## Crouch + E takes it apart again (half of the boards come back).

var piece := ""
var uid := 0
var hp := 100.0
var max_hp := 100.0
var is_open := false
var path_s := 0.0
var on_path := false
var _leaf: Node3D
var _leaf_shape: CollisionShape3D
var _mesh: Node3D
var _shake := 0.0

func setup(id: String, seed_value: int) -> void:
	piece = id
	var def: Dictionary = BuildPieces.DEFS[id]
	max_hp = float(def["hp"])
	hp = max_hp
	set_blocking(true)
	add_to_group("built")
	var made := BuildPieces.make(id, seed_value)
	_mesh = made["mesh"]
	add_child(_mesh)
	_leaf = made["leaf"]
	for b in made["boxes"]:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1]
		cs.shape = bs
		cs.transform = b[0]
		add_child(cs)
		if _leaf:
			_leaf_shape = cs

func _ready() -> void:
	path_s = StairPath.project(global_position)
	var p := StairPath.point(path_s)
	on_path = Vector2(p.x - global_position.x, p.z - global_position.z).length() < 0.9 and absf(p.y - global_position.y) < 1.0
	if is_open:
		_apply_open(true)

func blocks() -> bool:
	return on_path and bool(BuildPieces.DEFS[piece]["blocks"]) and not (piece == "door" and is_open)

func get_prompt(p: Node) -> String:
	var nm: String = BuildPieces.DEFS[piece]["name"]
	var crouch := p != null and bool(p.get("crouching"))
	if crouch:
		return "Разобрать: " + nm.to_lower()
	match piece:
		"door":
			return ("Закрыть дверь" if is_open else "Открыть дверь") + "  (присев - разобрать)"
		"bed":
			return "Лечь спать  (присев - разобрать)"
	return nm + "  (присев - разобрать)"

func interact(p: Node) -> void:
	if p != null and bool(p.get("crouching")):
		dismantle()
		return
	match piece:
		"door":
			is_open = not is_open
			_apply_open(false)
			Audio.play_at("hit_wood", global_position + Vector3(0, 1.0, 0), -12.0, 0.2)
			_save()
		"bed":
			if p:
				p.call("request_sleep")

func _apply_open(instant: bool) -> void:
	if _leaf == null:
		return
	var a := -1.65 if is_open else 0.0
	if instant:
		_leaf.rotation.y = a
	else:
		create_tween().tween_property(_leaf, "rotation:y", a, 0.35).set_trans(Tween.TRANS_SINE)
	# the collision box follows the leaf (closed: across the frame; open: along the hinge wall)
	if _leaf_shape:
		var hinge := Vector3(-0.45, 0, 0)
		var basis := Basis(Vector3.UP, a)
		_leaf_shape.transform = Transform3D(basis, hinge + basis * Vector3(0.45, 1.0, 0.0))

func take_damage(amount: float) -> void:
	hp -= amount
	_shake = 0.25
	Audio.play_at("hit_wood", global_position + Vector3(0, 0.8, 0), 0.0, 0.15)
	Game.noise.emit(global_position, 0.5)
	if hp <= 0.0:
		Audio.play_at("wood_break", global_position + Vector3(0, 0.7, 0), 2.0)
		_drop({"plank": 1, "nails": 2})
		_forget()
		queue_free()
	else:
		_save()

func dismantle() -> void:
	var c: Dictionary = BuildPieces.DEFS[piece]["cost"]
	var back := {}
	for k in c:
		if k == "plank":
			back[k] = maxi(1, int(ceil(int(c[k]) * 0.5 * hp / max_hp)))
		elif k == "nails":
			back[k] = int(int(c[k]) * 0.4)
	Audio.play_at("wood_break", global_position + Vector3(0, 0.6, 0), -4.0)
	Game.noise.emit(global_position, 0.6)
	_drop(back)
	_forget()
	queue_free()

func _drop(what: Dictionary) -> void:
	var iw := get_tree().get_first_node_in_group("item_world")
	if iw == null:
		return
	for k in what:
		if int(what[k]) > 0:
			iw.call("spawn", k, int(what[k]), -1.0, global_position + Vector3(randf_range(-0.2, 0.2), 0.4, randf_range(-0.2, 0.2)), Vector3(randf_range(-0.6, 0.6), 1.0, randf_range(-0.6, 0.6)), Vector3(1, 2, 1))

func _save() -> void:
	var bw := get_tree().get_first_node_in_group("build_world")
	if bw:
		bw.call("update_piece", self)

func _forget() -> void:
	remove_from_group("built")
	var bw := get_tree().get_first_node_in_group("build_world")
	if bw:
		bw.call("remove_piece", self)

func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		_mesh.position = Vector3(sin(_shake * 90.0) * 0.012 * _shake * 4.0, 0, 0)

func to_dict() -> Dictionary:
	var fl := get_parent() as Node3D
	var lp := fl.to_local(global_position) if fl else global_position
	return {"uid": uid, "id": piece, "p": [lp.x, lp.y, lp.z], "r": rotation.y, "hp": hp, "open": is_open}
