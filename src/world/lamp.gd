class_name Lamp
extends Node3D
## Ceiling lamp with a motion sensor, warm-up flicker, random faults, blackouts.
## The real OmniLight is enabled only for the nearest lamps (LightingDirector budget);
## every lamp always drives its emissive diffuser, so far floors still glow.

enum S { OFF, WARMUP, ON, FLICKER }

const ENERGY := 1.5
const EMIT := 3.2

var dead := false
var faulty := 0.0
var red := false
var stable := false            # generator landings
## The sensor only sees its own landing: the player's feet within ~0.9 m of the landing's level
## and within SENSOR_R horizontally (on a flight both lamps at its ends see you).
## Like a real motion sensor it needs movement: stand still long enough and it switches off.
const SENSOR_R := 3.6
const SENSOR_DY := 0.9
var floor_y := 0.0             # local height of the landing this lamp lights (set by StairFloor)
var timeout := 15.0            # standing still this long -> off
var leave_timeout := 4.0       # after leaving the landing -> off
var brightness := 0.0
var forced_off := false

var state := S.OFF
var _t := 0.0
var _seen := -999.0
var _step := 0.0
var _now := 0.0
var light: OmniLight3D
var _mat: StandardMaterial3D
var _hum: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()

const MODEL := preload("res://assets/models/lamp.glb")

func setup(seed_value: int, is_dead: bool, fault: float, is_red: bool) -> void:
	_rng.seed = seed_value
	dead = is_dead
	faulty = fault
	red = is_red
	timeout = _rng.randf_range(10.0, 22.0)
	leave_timeout = _rng.randf_range(2.5, 6.0)
	var col := Color(1.0, 0.35, 0.3) if red else Color(0.97, 0.98, 1.0)
	_mat = Mats.emissive(col, 0.0)
	var body: Node3D = MODEL.instantiate()
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.name.contains("diffuser"):
			m.set_surface_override_material(0, _mat)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			StairFloor.apply_template_mats(m, 0)
	add_child(body)
	light = OmniLight3D.new()
	light.position.y = -0.18
	light.omni_range = 8.5
	light.omni_attenuation = 1.3
	light.light_color = Color(1.0, 0.45, 0.4) if red else Color(1.0, 0.97, 0.93)
	light.light_energy = 0.0
	light.light_specular = 0.6
	light.shadow_bias = 0.05
	light.visible = false
	light.light_cull_mask = 0xFFFFF & ~StairFloor.LM_LAYER   # storey geometry already has this lamp baked in
	add_child(light)
	_hum = AudioStreamPlayer3D.new()
	_hum.bus = "SFX"
	_hum.unit_size = 1.2
	_hum.max_distance = 9.0
	_hum.volume_db = -14.0
	_hum.stream = Audio.stream("lamp_hum_loop", true)
	add_child(_hum)
	_apply()

func sees(player_pos: Vector3) -> bool:
	var fy := global_position.y - position.y + floor_y
	if absf(player_pos.y - fy) > SENSOR_DY:
		return false
	return Vector2(player_pos.x - global_position.x, player_pos.z - global_position.z).length() < SENSOR_R

var _in_zone := false

func update(delta: float, player_pos: Vector3, tension: float, moving := true) -> void:
	_now += delta
	var inside := sees(player_pos)
	if inside and (moving or not _in_zone):
		_seen = _now
	_in_zone = inside
	var prev := brightness
	if dead:
		brightness = 0.0
	elif forced_off:
		brightness = 0.0
		state = S.OFF
	else:
		match state:
			S.OFF:
				brightness = 0.0
				if _now - _seen < 0.1:
					state = S.WARMUP
					_t = _rng.randf_range(0.25, 0.9)
					_sfx("lamp_on")
			S.WARMUP:
				_t -= delta
				_flick(delta, 0.5)
				if _t <= 0.0:
					state = S.ON
			S.ON:
				brightness = 1.0
				if _now - _seen > (timeout if _in_zone else leave_timeout):
					state = S.OFF
					_sfx("lamp_off")
				elif not stable and faulty > 0.0 and _rng.randf() < faulty * delta * 0.15 * (1.0 + tension * 2.0):
					state = S.FLICKER
					_t = _rng.randf_range(0.2, 2.8)
					_sfx("lamp_flicker")
			S.FLICKER:
				_t -= delta
				_flick(delta, 0.45)
				if _t <= 0.0:
					state = S.ON
					if _rng.randf() < 0.04 * faulty:
						dead = true
						_sfx("lamp_flicker")
	if not is_equal_approx(prev, brightness):
		_apply()

func _flick(delta: float, p_off: float) -> void:
	_step -= delta
	if _step <= 0.0:
		_step = _rng.randf_range(0.03, 0.14)
		brightness = 0.0 if _rng.randf() < p_off else _rng.randf_range(0.35, 1.05)

func _apply() -> void:
	_mat.emission_energy_multiplier = EMIT * brightness
	light.light_energy = ENERGY * brightness
	if _hum.stream:
		if brightness > 0.05 and not _hum.playing and is_inside_tree():
			_hum.play()
		elif brightness <= 0.05 and _hum.playing:
			_hum.stop()
		_hum.volume_db = -14.0 + 6.0 * (brightness - 1.0)

func _sfx(n: String) -> void:
	if is_inside_tree():
		Audio.play_at(n, global_position, -6.0)

## 0..1 light this lamp gives at a world point.
func light_at(p: Vector3) -> float:
	if brightness <= 0.01:
		return 0.0
	var dd := global_position.distance_to(p)
	return brightness * clampf(1.0 - dd / 7.0, 0.0, 1.0)

func force(off: bool) -> void:
	forced_off = off
	if not off and not dead:
		state = S.WARMUP
		_t = _rng.randf_range(0.2, 0.7)
