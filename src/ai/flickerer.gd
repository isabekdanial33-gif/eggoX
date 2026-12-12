class_name Flickerer
extends Monster
## «Мерцатель»: moves ONLY in darkness. While light falls on it, it is frozen mid-step and cannot
## strike - that is the moment to hit it. Every flicker of a lamp brings it closer.
## Zone C+ (depth >= 30), spawns during blackouts.

const MODEL := preload("res://assets/models/creatures/flickerer.glb")

func _init() -> void:
	speed = 3.4
	life = 100.0
	hp = 90.0
	dmg = 34.0
	reach = 1.1
	windup = 0.4
	kill_reason = "Мерцатель. Он двигался, пока было темно."


## Too tall (2.06 m) and too thin, grey skin, black eye sockets, dark clothes that vanish in the
## dark; arms that hang too long (MakeHuman CC0 base, tools/blender/monsters.py).
func _build_body() -> Node3D:
	return _model_body(MODEL)

func _lit() -> float:
	var l := lighting.light_at(global_position + Vector3(0, 1.4, 0)) if lighting else 0.0
	if player and player.has_method("hand_light_at"):
		l = maxf(l, float(player.call("hand_light_at", global_position + Vector3(0, 1.4, 0))))
	return l

func can_attack() -> bool:
	return _lit() < 0.12

func think(delta: float, ps: float) -> void:
	if _lit() < 0.12:
		move_towards(ps, delta, speed)
		_body.rotation.z = 0.0
	else:
		_body.rotation.z = sin(Time.get_ticks_msec() * 0.05) * 0.01

func _animate(delta: float) -> void:
	if _anim and _lit() >= 0.12 and _windup_t < 0.0 and not dead:
		_anim.speed_scale = 0.0          # frozen mid-step
		return
	super._animate(delta)
