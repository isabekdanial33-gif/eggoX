class_name Player
extends CharacterBody3D
## First-person player: walk / sprint / crouch, head bob, footsteps by surface, noise,
## [E] interaction raycast, hand-held light (flashlight / lighter / matches / torch).
## No body is visible (by design); only the light source.

signal interacted(target: Node)
signal sleep_requested
signal note_opened(id: int)

const WALK := 1.75
const SPRINT := 3.3
const CROUCH := 0.95
const EYE := 1.62
const EYE_CROUCH := 1.08
const STRIDE := 0.68

var input_enabled := true
var look_pitch := 0.0
var stamina := 1.0
var crouching := false
var running := false
var target: Node = null
var near_fire := false

var head: Node3D
var camera: Camera3D
var ray: RayCast3D
var _spot: SpotLight3D
var _flame: OmniLight3D
var _stride_acc := 0.0
var _bob_t := 0.0
var _shake := 0.0
var _flame_t := 0.0
var surface_provider: Callable
var hands: Hands
var build: BuildMode
var _hit_shake := 0.0
var _spot_energy := 2.4
var _knock := Vector3.ZERO

func _ready() -> void:
	add_to_group("player")
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.55
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	floor_stop_on_slope = true
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = Settings.fov
	camera.near = 0.02
	camera.far = 60.0
	camera.current = true
	head.add_child(camera)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -2.2)
	ray.collision_mask = 3
	ray.collide_with_areas = false
	ray.add_exception(self)
	camera.add_child(ray)
	_spot = SpotLight3D.new()
	_spot.spot_range = 14.0
	_spot.spot_angle = 26.0
	_spot.spot_attenuation = 1.2
	_spot.light_energy = 2.4
	_spot.light_color = Color(1.0, 0.95, 0.85)
	_spot.shadow_enabled = true
	_spot.position = Vector3(0.18, -0.15, -0.1)
	_spot.visible = false
	camera.add_child(_spot)
	_flame = OmniLight3D.new()
	_flame.omni_range = 4.5
	_flame.light_color = Color(1.0, 0.62, 0.3)
	_flame.position = Vector3(0.2, -0.25, -0.35)
	_flame.visible = false
	camera.add_child(_flame)
	hands = Hands.new()
	hands.name = "Hands"
	hands.player = self
	hands.camera = camera
	camera.add_child(hands)
	build = BuildMode.new()
	build.name = "Build"
	build.player = self
	build.camera = camera
	add_child(build)
	Game.register_player(self)
	Settings.changed.connect(func(): camera.fov = Settings.fov)

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var m := event as InputEventMouseMotion
		rotate_y(-m.relative.x * Settings.mouse_sens)
		var dy := m.relative.y * Settings.mouse_sens * (-1.0 if Settings.invert_y else 1.0)
		look_pitch = clampf(look_pitch - dy, deg_to_rad(-85), deg_to_rad(85))
		head.rotation.x = look_pitch
		hands.add_sway(m.relative)
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and build.handle_input(event):
		pass
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and hands.handle_input(event):
		pass
	elif event.is_action_pressed("interact"):
		if target and target.has_method("interact"):
			target.interact(self)
			interacted.emit(target)
	elif event.is_action_pressed("light"):
		toggle_light()

func _physics_process(delta: float) -> void:
	# gamepad look
	var lx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ly := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if input_enabled and (absf(lx) > 0.15 or absf(ly) > 0.15):
		rotate_y(-lx * 2.6 * delta)
		look_pitch = clampf(look_pitch - ly * 2.0 * delta, deg_to_rad(-85), deg_to_rad(85))
		head.rotation.x = look_pitch

	var dir := Vector3.ZERO
	if input_enabled:
		var v := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		dir = (transform.basis * Vector3(v.x, 0, v.y))
		dir.y = 0
		if dir.length() > 1.0:
			dir = dir.normalized()
	crouching = input_enabled and Input.is_action_pressed("crouch")
	var want_run := input_enabled and Input.is_action_pressed("sprint") and not crouching and dir.length() > 0.1
	var st_mult := Game.stats.stamina_mult()
	if want_run and stamina > 0.05:
		stamina = maxf(0.0, stamina - delta / (6.0 * st_mult))
		running = true
	else:
		stamina = minf(1.0, stamina + delta / 8.0)
		running = false
	var spd := CROUCH if crouching else (SPRINT if running else WALK)
	spd *= lerpf(0.75, 1.0, st_mult)
	var hv := dir * spd
	velocity.x = move_toward(velocity.x, hv.x, 12.0 * delta) + _knock.x
	velocity.z = move_toward(velocity.z, hv.z, 12.0 * delta) + _knock.z
	_knock = Vector3.ZERO
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	elif input_enabled and Input.is_action_just_pressed("jump") and not crouching:
		velocity.y = 2.6
	move_and_slide()

	# head: crouch height, bob, low-sanity shake
	var hs := Vector2(velocity.x, velocity.z).length()
	var eye := EYE_CROUCH if crouching else EYE
	_bob_t += delta * hs * 2.4
	var bob := sin(_bob_t * 2.0) * 0.025 * clampf(hs / 2.0, 0.0, 1.0)
	_shake = lerpf(_shake, clampf((40.0 - Game.stats.sanity) / 40.0, 0.0, 1.0), delta)
	head.position.y = lerpf(head.position.y, eye + bob, 12.0 * delta)
	head.position.x = cos(_bob_t) * 0.012 * clampf(hs / 2.0, 0.0, 1.0)
	_hit_shake = maxf(0.0, _hit_shake - delta * 2.5)
	camera.rotation.z = sin(Time.get_ticks_msec() * 0.0017) * 0.01 * _shake + sin(Time.get_ticks_msec() * 0.06) * 0.05 * _hit_shake * _hit_shake

	# footsteps + noise
	if is_on_floor() and hs > 0.3:
		_stride_acc += hs * delta
		if _stride_acc >= STRIDE * (0.8 if running else 1.0):
			_stride_acc = 0.0
			_footstep()

	_update_target()
	_update_light(delta)

func spend_stamina(x: float) -> void:
	stamina = maxf(0.0, stamina - x)

func _footstep() -> void:
	var surf := "tile"
	if surface_provider.is_valid():
		surf = surface_provider.call()
	var vol := -14.0 if crouching else (-2.0 if running else -8.0)
	Audio.play_at("step_" + surf, global_position + Vector3(0, 0.05, 0), vol, 0.1)
	Game.noise.emit(global_position, 0.12 if crouching else (1.0 if running else 0.4))

func _update_target() -> void:
	target = null
	if not input_enabled:
		return
	if ray.is_colliding():
		var c := ray.get_collider()
		var n := c as Node
		while n and not n.has_method("get_prompt"):
			n = n.get_parent()
			if n is StairFloor:
				n = null
				break
		if n and n.get_prompt(self) != "":
			target = n

func prompt_text() -> String:
	return target.get_prompt(self) if target else ""

# ---------------------------------------------------------------- light
func toggle_light() -> void:
	var inv := Game.inventory
	if inv.light_on:
		inv.light_on = false
		inv.light_item = ""
	else:
		var id := inv.pick_light()
		if id == "":
			Game.notify("Нечем светить.")
			return
		inv.light_item = id
		inv.light_on = true
	Audio.play_ui("lamp_on", -12.0)

func _update_light(delta: float) -> void:
	var inv := Game.inventory
	var on := inv.light_on
	_spot.visible = on and inv.light_item in ["flashlight", "big_flashlight"]
	if _spot.visible:
		var big := inv.light_item == "big_flashlight"
		_spot.spot_range = 22.0 if big else 14.0
		_spot.spot_angle = 30.0 if big else 26.0
		_spot.light_energy = _spot_energy * (1.6 if big else 1.0)
	_flame.visible = on and inv.light_item in ["lighter", "matches", "torch", "oil_lamp"]
	if _flame.visible:
		_flame_t += delta
		var base := {"matches": 0.7, "lighter": 0.9, "torch": 2.0, "oil_lamp": 1.5}.get(inv.light_item, 1.0) as float
		_flame.omni_range = {"torch": 6.0, "oil_lamp": 5.0}.get(inv.light_item, 3.5) as float
		_flame.light_energy = base * (0.85 + 0.15 * sin(_flame_t * 17.0) * sin(_flame_t * 5.3))

## 0..1 light the player's own source puts on a point (monsters use it).
func hand_light_at(p: Vector3) -> float:
	if not Game.inventory.light_on:
		return 0.0
	var eye := camera.global_position
	var d := eye.distance_to(p)
	if _spot.visible:
		var fwd := -camera.global_transform.basis.z
		if fwd.dot((p - eye).normalized()) > cos(deg_to_rad(26.0)):
			return clampf(1.0 - d / _spot.spot_range, 0.0, 1.0)
		return 0.0
	if _flame.visible:
		return clampf(1.0 - d / _flame.omni_range, 0.0, 1.0) * 0.8
	return 0.0

## A creature reached you: health drops, the view jolts, you are pushed back. Death if health runs out.
func hurt(dmg: float, from_pos: Vector3, reason: String) -> void:
	if Game.dead:
		return
	if Game.inventory.has("jacket"):
		dmg *= 0.85
	Game.stats.health = maxf(0.0, Game.stats.health - dmg)
	Game.stats.sanity = maxf(0.0, Game.stats.sanity - dmg * 0.25)
	_hit_shake = 1.0
	var away := global_position - from_pos
	away.y = 0
	if away.length() > 0.01:
		_knock = away.normalized() * 2.2
	Audio.play_at("hit_flesh", camera.global_position, -2.0, 0.15)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.call("flash_hurt", clampf(dmg / 40.0, 0.3, 1.0))
	if Game.stats.health <= 0.0:
		Game.kill(reason)

# ---------------------------------------------------------------- story hooks
func on_jacket_taken() -> void:
	Game.flags["intro_done"] = true
	var root := get_tree().get_first_node_in_group("game_root")
	if root:
		root.call("on_jacket_taken")

func show_note(id: int) -> void:
	note_opened.emit(id)

func request_sleep() -> void:
	sleep_requested.emit()
