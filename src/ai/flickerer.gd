class_name Flickerer
extends Monster
## «Мерцатель»: moves ONLY in darkness. While light falls on it, it is frozen mid-step.
## Every flicker of a lamp brings it closer. Zone C+ (depth >= 30), spawns during blackouts.

func _init() -> void:
	speed = 3.4
	life = 100.0
	kill_reason = "Мерцатель. Он двигался, пока было темно."

func think(delta: float, ps: float) -> void:
	var lit := lighting.light_at(global_position + Vector3(0, 1.4, 0)) if lighting else 0.0
	if lit < 0.12:
		move_towards(ps, delta, speed)
		_body.rotation.z = 0.0
	else:
		_body.rotation.z = sin(Time.get_ticks_msec() * 0.05) * 0.01
