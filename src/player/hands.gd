class_name Hands
extends Node3D
## What the player holds (the active quick slot): the item's real model in view, swings, eats,
## drops and throws. LMB: attack / eat / drink / heal / light / place. G: tap = drop, hold = throw.
## 1-6 or the wheel pick the slot.
## The held model is drawn at 1/5 scale, 5x closer to the eye: it looks the same but never sinks
## into a wall you stand next to (it stays inside the player's capsule).

const D = preload("res://src/world/dims.gd")
const VM_SCALE := 0.2
const REST := Vector3(0.23, -0.25, -0.43)     # in "normal" metres (before VM_SCALE)
const REST_LONG := Vector3(0.31, -0.33, -0.5)  # weapons: fist low right, the head ends right of the crosshair

var player: Node3D
var camera: Camera3D
var _model: Node3D
var _pivot: Node3D
var _held := ""
var _cool := 0.0
var _swing := 0.0
var _swing_dir := 1.0
var _hit_pending := -1.0
var _throw_hold := -1.0
var _sway := Vector2.ZERO
var _bob := 0.0
var _show := 0.0            # 0..1 raise animation when switching

func _ready() -> void:
	scale = Vector3.ONE * VM_SCALE
	_pivot = Node3D.new()
	add_child(_pivot)
	Game.inventory.changed.connect(refresh)
	refresh()

func refresh() -> void:
	var id := Game.inventory.held()
	if id == _held and (_model != null or id == ""):
		return
	_held = id
	if _model:
		_model.queue_free()
		_model = null
	if id == "":
		return
	_show = 0.0
	_model = ItemModels.instance(id)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(_model)
	_pose(id)

## Long things (weapons, tools) stand up out of the fist, tilted forward; small things sit in the palm.
func _pose(id: String) -> void:
	var sz := ItemModels.size(id)
	var it := Items.info(id)
	var longest := maxf(sz.x, maxf(sz.y, sz.z))
	_model.transform = Transform3D()
	var long_axis := Vector3.UP
	if sz.x >= sz.y and sz.x >= sz.z:
		long_axis = Vector3.RIGHT
	elif sz.z >= sz.y:
		long_axis = Vector3.BACK
	var weapon_like: bool = it.get("kind", "") in ["weapon", "tool"] and longest > 0.18
	if weapon_like:
		# the item's long axis -> straight up from the hand; grip at 18% of the length
		var b := Basis()
		if long_axis == Vector3.RIGHT:
			b = Basis(Vector3.BACK, PI / 2)
		elif long_axis == Vector3.BACK:
			b = Basis(Vector3.RIGHT, -PI / 2)
		if it.get("flip", false):
			b = Basis(Vector3.RIGHT, PI) * b
		var c := Vector3(0, sz.y * 0.5, 0)       # model centre (normalised: bottom at 0)
		# grip at 35% of the length; leaning forward ~40 deg and a little to the left, a diagonal
		# from the lower right corner instead of a pole standing upright in the view
		_model.transform = Transform3D(b, -(b * c) + Vector3(0, longest * 0.15, 0))
		_pivot.transform = Transform3D(Basis(Vector3.RIGHT, -0.7) * Basis(Vector3.FORWARD, -0.15), REST_LONG)
	else:
		var k := clampf(0.16 / maxf(longest, 0.01), 0.35, 1.0)
		_model.scale = Vector3.ONE * k
		_model.position = -Vector3(0, sz.y * 0.5, 0) * k
		_pivot.transform = Transform3D(Basis(Vector3.UP, -0.5) * Basis(Vector3.RIGHT, 0.35), REST + Vector3(-0.02, 0.04, 0.02))

func _process(delta: float) -> void:
	_cool -= delta
	_show = minf(1.0, _show + delta * 4.0)
	if _hit_pending > 0.0:
		_hit_pending -= delta
		if _hit_pending <= 0.0:
			_do_hit()
	if _throw_hold >= 0.0:
		_throw_hold += delta
	# swing animation: a quick diagonal chop
	var sw := 0.0
	if _swing > 0.0:
		_swing = maxf(0.0, _swing - delta / maxf(0.25, float(Items.info(_held).get("rate", 0.6)) * 0.8))
		var t := 1.0 - _swing
		sw = sin(clampf(t * 1.6, 0.0, 1.0) * PI) if t < 0.62 else 0.0
	var hs := 0.0
	if player:
		hs = Vector2(player.velocity.x, player.velocity.z).length()
	_bob += delta * hs * 2.4
	_sway = _sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	var bob := Vector3(cos(_bob) * 0.012, absf(sin(_bob)) * 0.014, 0) * clampf(hs / 2.0, 0.0, 1.0)
	var raise := Vector3(0, -0.25 * (1.0 - _show), 0)
	var charge := Vector3(0, 0.05, 0.08) * clampf(_throw_hold / 0.8, 0.0, 1.0) if _throw_hold > 0.2 else Vector3.ZERO
	position = (bob + raise + charge + Vector3(-_sway.x * 0.0006, _sway.y * 0.0006, 0)) * VM_SCALE
	rotation = Vector3(-sw * 1.3, sw * 0.5 * _swing_dir, -sw * 0.6 * _swing_dir)

func add_sway(rel: Vector2) -> void:
	_sway += rel.clamp(Vector2(-60, -60), Vector2(60, 60)) * 0.5

func handle_input(event: InputEvent) -> bool:
	for i in Inventory.HOTBAR:
		if event.is_action_pressed("hot_%d" % (i + 1)):
			select(i)
			return true
	if event.is_action_pressed("next_item"):
		select((Game.inventory.selected + 1) % Inventory.HOTBAR)
		return true
	if event.is_action_pressed("prev_item"):
		select((Game.inventory.selected + Inventory.HOTBAR - 1) % Inventory.HOTBAR)
		return true
	if event.is_action_pressed("attack"):
		use_held()
		return true
	if event.is_action_pressed("drop"):
		_throw_hold = 0.0
		return true
	if event.is_action_released("drop") and _throw_hold >= 0.0:
		var hold := _throw_hold
		_throw_hold = -1.0
		if hold < 0.22:
			drop_held(0.0)
		else:
			drop_held(clampf(hold / 0.8, 0.35, 1.0))
		return true
	return false

func select(i: int) -> void:
	Game.inventory.selected = i
	Game.inventory.changed.emit()
	Audio.play_ui("pickup", -18.0)

func use_held() -> void:
	var id := _held
	if id == "" or _cool > 0.0:
		return
	var it := Items.info(id)
	match it.get("kind", ""):
		"weapon":
			_cool = float(it.get("rate", 0.7))
			_swing = 1.0
			_swing_dir = -_swing_dir
			_hit_pending = 0.14
			if player and player.has_method("spend_stamina"):
				player.call("spend_stamina", 0.06 + float(it.get("weight", 1.0)) * 0.02)
			Audio.play_at("swing", camera.global_position, -8.0, 0.15)
		"food", "drink", "medical":
			_cool = 0.8
			var msg := Game.inventory.use(id, {"stats": Game.stats})
			if msg != "" and msg != "note":
				Game.notify(msg)
			else:
				Audio.play_ui("drink" if it["kind"] == "drink" else "eat", -6.0)
		"light":
			_cool = 0.3
			if player and player.has_method("toggle_light"):
				player.call("toggle_light")
		"placeable":
			_cool = 0.5
			if id == "campfire_kit":
				var root := get_tree().get_first_node_in_group("game_root")
				if root:
					root.call("_place_fire")
			else:
				drop_held(0.0)
		_:
			Game.notify(String(it.get("desc", Items.name_of(id))), 2.5)

## What the swing connects with: monsters and rats in a cone in front, loose items get knocked.
func _do_hit() -> void:
	var it := Items.info(_held)
	var reach := float(it.get("reach", 1.2))
	var dmg := float(it.get("dmg", 8))
	var eye := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var hit_any := false
	for m in get_tree().get_nodes_in_group("monster") + get_tree().get_nodes_in_group("rat"):
		var n := m as Node3D
		if n == null or not n.has_method("take_hit"):
			continue
		var c := n.global_position + Vector3(0, 0.9 if n.is_in_group("monster") else 0.05, 0)
		var to := c - eye
		if to.length() > reach + (0.45 if n.is_in_group("monster") else 0.2):
			continue
		if fwd.dot(to.normalized()) < (0.6 if n.is_in_group("monster") else 0.35):
			continue
		n.call("take_hit", dmg, fwd)
		hit_any = true
	# loose items get knocked about
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.35
	q.shape = sph
	q.transform = Transform3D(Basis(), eye + fwd * reach * 0.75)
	q.collision_mask = 8
	for r in space.intersect_shape(q, 8):
		var b := r["collider"] as RigidBody3D
		if b:
			b.apply_central_impulse((fwd + Vector3(0, 0.3, 0)) * dmg * 0.04)
			hit_any = true
	# walls, crates, rails: the ray sees both solid geometry (1) and interactables (2)
	var ray := PhysicsRayQueryParameters3D.create(eye, eye + fwd * reach, 1 | 2)
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		var c2: Object = hit.get("collider")
		var n2 := c2 as Node
		while n2 and not n2.has_method("on_weapon_hit"):
			n2 = n2.get_parent()
			if n2 is StairFloor or n2 == null:
				n2 = null
				break
		if n2:
			n2.call("on_weapon_hit", _held)
		else:
			# the steel railing of the stair well rings; concrete gives a dull knock
			var lp: Vector3 = hit.position
			var fl := _floor_of(c2 as Node)
			if fl:
				lp = fl.to_local(hit.position)
			var metal := lp.x > D.XB1 - 0.15 and lp.x < D.XA0 + 0.15 and lp.z > D.ZM0 - 0.2 and lp.z < D.YL + 0.2
			Audio.play_at("hit_metal" if metal else "knock", hit.position, -4.0 if metal else -8.0, 0.2)
		Game.noise.emit(hit.position, 0.6)
	elif hit_any:
		Audio.play_at("debris_fall", eye + fwd * reach * 0.7, -10.0, 0.2)

func _floor_of(n: Node) -> Node3D:
	while n and not (n is StairFloor):
		n = n.get_parent()
	return n as Node3D

## Drop (power 0) or throw (power 0..1) one of the held item.
func drop_held(power: float) -> void:
	if _held == "":
		Game.notify("В руках ничего нет.", 1.5)
		return
	drop_item(_held, power)

func drop_item(id: String, power: float) -> void:
	if not Game.inventory.has(id):
		return
	var iw := get_tree().get_first_node_in_group("item_world")
	if iw == null:
		return
	var ch := Game.inventory.take(id, 1)
	var eye := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var pos := eye + fwd * 0.45 + Vector3(0, -0.25, 0)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, pos + fwd * 0.2, 1))
	if not hit.is_empty():
		pos = hit.position - fwd * 0.2
	var vel := fwd * (1.2 + power * 9.0) + Vector3(0, 1.0 + power * 1.5, 0)
	if power <= 0.0:
		vel = fwd * 0.8
	if player:
		vel += player.velocity
	var spin := Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6)) * (0.3 + power)
	iw.call("spawn", id, 1, ch, pos, vel, spin)
	Audio.play_at("swing", eye, -20.0 if power <= 0.0 else -10.0, 0.3)
