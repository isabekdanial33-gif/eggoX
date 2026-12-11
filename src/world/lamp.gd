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
var sensor_range := 5.0
var timeout := 30.0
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

static var _body_mesh: CylinderMesh
static var _disc_mesh: CylinderMesh

func setup(seed_value: int, is_dead: bool, fault: float, is_red: bool) -> void:
	_rng.seed = seed_value
	dead = is_dead
	faulty = fault
	red = is_red
	timeout = _rng.randf_range(20.0, 40.0)
	if _body_mesh == null:
		_body_mesh = CylinderMesh.new()
		_body_mesh.top_radius = 0.19; _body_mesh.bottom_radius = 0.19; _body_mesh.height = 0.055
		_body_mesh.radial_segments = 24
		_disc_mesh = CylinderMesh.new()
		_disc_mesh.top_radius = 0.165; _disc_mesh.bottom_radius = 0.165; _disc_mesh.height = 0.01
		_disc_mesh.radial_segments = 24
	var body := MeshInstance3D.new()
	body.mesh = _body_mesh
	body.material_override = Mats.get_mat("plastic")
	body.position.y = -0.028
	add_child(body)
	var col := Color(1.0, 0.35, 0.3) if red else Color(0.97, 0.98, 1.0)
	_mat = Mats.emissive(col, 0.0)
	var disc := MeshInstance3D.new()
	disc.mesh = _disc_mesh
	disc.material_override = _mat
	disc.position.y = -0.06
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	light = OmniLight3D.new()
	light.position.y = -0.18
	light.omni_range = 8.5
	light.omni_attenuation = 1.3
	light.light_color = Color(1.0, 0.45, 0.4) if red else Color(1.0, 0.97, 0.93)
	light.light_energy = 0.0
	light.light_specular = 0.6
	light.shadow_bias = 0.05
	light.visible = false
	add_child(light)
	_hum = AudioStreamPlayer3D.new()
	_hum.bus = "SFX"
	_hum.unit_size = 1.2
	_hum.max_distance = 9.0
	_hum.volume_db = -14.0
	_hum.stream = Audio.stream("lamp_hum_loop", true)
	add_child(_hum)
	_apply()

func update(delta: float, player_pos: Vector3, tension: float) -> void:
	_now += delta
	if global_position.distance_to(player_pos + Vector3(0, 1.6, 0)) < sensor_range:
		_seen = _now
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
				if _now - _seen > timeout:
					state = S.OFF
					_sfx("lamp_off")
				elif not stable and faulty > 0.0 and _rng.randf() < faulty * delta * 0.06 * (1.0 + tension * 2.0):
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
