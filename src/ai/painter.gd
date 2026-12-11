class_name Painter
extends Monster
## «Маляр»: blind, hunts by sound. Running is loud, walking is quieter, crouching is almost silent.
## Throwing things / breaking rails attracts it. Zone C+ deep (depth >= 60).

var target := 0.0
var _heard_t := 0.0

func _init() -> void:
	speed = 2.1
	life = 140.0
	kill_reason = "Маляр. Ты шумел."

func _ready() -> void:
	super._ready()
	target = s
	Game.noise.connect(_on_noise)

func _on_noise(pos: Vector3, loud: float) -> void:
	var ns := StairPath.project(pos)
	if absf(ns - s) < 14.0 * loud:
		target = ns
		_heard_t = 6.0

func think(delta: float, _ps: float) -> void:
	_heard_t -= delta
	if _heard_t > 0.0:
		move_towards(target, delta, speed * 1.5)
	else:
		if absf(target - s) < 0.2:
			target = s + randf_range(-4.0, 4.0)
		move_towards(target, delta, speed * 0.4)
