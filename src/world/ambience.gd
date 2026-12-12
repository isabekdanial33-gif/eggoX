class_name BuildingAmbience
extends Node3D
## The building breathing behind the walls (author, 12.12): water running down a riser pipe behind
## the back wall now and then, an electrical hum behind the door wall, the paint crackling.
## Follows the player's storey. Sounds: tools/audio/make_ambience.py.

const D = preload("res://src/world/dims.gd")

var player: Node3D
var _water: AudioStreamPlayer3D
var _hum: AudioStreamPlayer3D
var _water_on := false
var _water_t := 0.0
var _next_crackle := 5.0
var _next_gurgle := 30.0

func _ready() -> void:
	_water = _loop("pipe_water_loop", 2.5, 16.0)
	_hum = _loop("wall_hum_loop", 0.9, 7.0)
	_hum.volume_db = -16.0
	_water_t = randf_range(4.0, 15.0)

func _loop(n: String, unit: float, maxd: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Audio.stream(n, true)
	p.bus = "SFX"
	p.unit_size = unit
	p.max_distance = maxd
	p.attenuation_filter_cutoff_hz = 5000.0
	p.volume_db = -80.0
	add_child(p)
	p.play(randf() * 10.0)
	return p

func _process(delta: float) -> void:
	if player == null:
		return
	var pp := player.global_position
	var fy := Game.current_floor * D.FH
	# the riser runs vertically behind the back wall, so it is always heard at the player's height
	_water.global_position = Vector3(D.W - 0.3, pp.y + 0.6, D.ZM1 + 0.15)
	_hum.global_position = Vector3(D.DOOR_X1 + 0.9, fy + 2.3, -0.25)
	# water runs for a while (someone upstairs), then the pipe goes quiet
	_water_t -= delta
	if _water_t <= 0.0:
		_water_on = not _water_on
		_water_t = randf_range(8.0, 30.0) if _water_on else randf_range(15.0, 75.0)
	var target := -9.0 if _water_on else -70.0
	_water.volume_db = move_toward(_water.volume_db, target, delta * (12.0 if _water_on else 8.0))
	var depth := -Game.current_floor
	_next_crackle -= delta
	if _next_crackle <= 0.0:
		_next_crackle = randf_range(6.0, 22.0) / (1.0 + clampf(depth / 60.0, 0.0, 2.0))
		Audio.play_at("paint_crackle", _wall_point(pp), -4.0, 0.15)
	_next_gurgle -= delta
	if _next_gurgle <= 0.0:
		_next_gurgle = randf_range(35.0, 110.0)
		Audio.play_at("pipe_gurgle", Vector3(D.W - 0.3, pp.y + randf_range(-1.0, 2.5), D.ZM1 + 0.15), -3.0, 0.06)

## a point on one of the stairwell walls, 1-4 m from the player
func _wall_point(pp: Vector3) -> Vector3:
	var y := pp.y + randf_range(-0.3, 1.6)
	var z := clampf(pp.z + randf_range(-3.0, 3.0), 0.2, D.ZM1 - 0.2)
	match randi() % 3:
		0:
			return Vector3(0.02, y, z)
		1:
			return Vector3(D.W - 0.02, y, z)
	return Vector3(clampf(pp.x + randf_range(-1.5, 1.5), 0.2, D.W - 0.2), y, D.ZM1 - 0.02)
