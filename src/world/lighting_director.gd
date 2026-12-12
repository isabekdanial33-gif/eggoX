class_name LightingDirector
extends Node
## Drives every lamp, spends the real-light budget on the nearest lamps, runs blackouts and
## "darkness waves" that climb up the stair well floor by floor.

signal blackout_started(duration: float)
signal blackout_ended

var streamer: FloorStreamer
var player: Node3D
var tension := 0.0
var blackout_left := 0.0
var _rupture_after := false
var _budget_t := 0.0
var _wave: Array = []      # [[time_left, floor]]
var _random_t := 50.0
var _last_pp := Vector3.ZERO

func _process(delta: float) -> void:
	if player == null or streamer == null:
		return
	var lamps := streamer.all_lamps()
	var pp := player.global_position
	var moving := pp.distance_to(_last_pp) > 0.25 * delta
	_last_pp = pp
	for l in lamps:
		if is_instance_valid(l):
			l.update(delta, pp, tension, moving)
	# blackout
	if blackout_left > 0.0:
		blackout_left -= delta
		if blackout_left <= 0.0:
			_end_blackout()
	# darkness wave
	for w in _wave:
		w[0] -= delta
		if w[0] <= 0.0 and not w[2]:
			w[2] = true
			var sf := streamer.get_floor(w[1])
			if sf:
				for l in sf.lamps:
					l.force(true)
				Audio.play_at("lamp_off", sf.global_position + Vector3(1.4, 1.5, 3), 4.0)
	# random blackouts, more frequent deeper
	var depth := -Game.current_floor
	if depth > 0 and blackout_left <= 0.0 and Game.flags.get("intro_done", false):
		_random_t -= delta
		if _random_t <= 0.0:
			_random_t = maxf(35.0, 200.0 - depth * 3.0) * randf_range(0.6, 1.4)
			if randf() < 0.3 and depth > 15:
				start_wave()
			else:
				var dur := randf_range(2.0, 4.0 + depth * 0.05)
				start_blackout(dur, dur > 8.0 and depth > 20 and randf() < 0.5)
	_budget_t -= delta
	if _budget_t <= 0.0:
		_budget_t = 0.2
		_assign_budget(lamps, pp)

func _assign_budget(lamps: Array[Lamp], pp: Vector3) -> void:
	var eye := pp + Vector3(0, 1.6, 0)
	var lit: Array = []
	for l in lamps:
		if is_instance_valid(l):
			lit.append(l)
	lit.sort_custom(func(a, b): return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	var budget := Settings.light_budget()
	var shadows := Settings.shadow_lights()
	var n := 0
	for l in lit:
		var on: bool = l.brightness > 0.01 and n < budget
		l.light.visible = on
		l.light.shadow_enabled = on and n < shadows
		if on:
			n += 1

func start_blackout(duration: float, rupture := false) -> void:
	blackout_left = duration
	_rupture_after = rupture
	for l in streamer.all_lamps():
		l.force(true)
	Audio.play_at("lamp_off", player.global_position + Vector3(0, 2.5, 0), 2.0)
	blackout_started.emit(duration)

func _end_blackout() -> void:
	if _rupture_after:
		_rupture_after = false
		Game.rupture()
	for l in streamer.all_lamps():
		l.force(false)
	blackout_ended.emit()

func start_wave() -> void:
	_wave.clear()
	var f := Game.current_floor
	for i in 6:
		_wave.append([i * 0.7, f - 5 + i, false])
	blackout_left = 6 * 0.7 + randf_range(2.0, 4.0)
	blackout_started.emit(blackout_left)

## 0..1 how lit a world point is (lamps + the player's own light).
func light_at(p: Vector3) -> float:
	var best := 0.0
	for l in streamer.all_lamps():
		if is_instance_valid(l):
			best = maxf(best, l.light_at(p))
	if player and player.has_method("hand_light_at"):
		best = maxf(best, player.hand_light_at(p))
	return best
