class_name Painter
extends Monster
## «Маляр»: blind, hunts by sound. Running is loud, walking is quieter, crouching is almost silent.
## Throwing things / breaking rails attracts it. Hitting it tells it exactly where you are.
## Zone D+ deep (depth >= 60). Slow to fall: it takes many blows.

var target := 0.0
var _heard_t := 0.0

const MODEL := preload("res://assets/models/creatures/painter.glb")

func _init() -> void:
	speed = 2.1
	life = 140.0
	hp = 160.0
	dmg = 45.0
	reach = 1.2
	windup = 0.7
	attack_cd = 1.8
	kill_reason = "Маляр. Ты шумел."


## An old man in a work suit caked with paint; his whole head painted over white, eyes too.
## Hunched, listens with the head cocked (MakeHuman CC0 base, tools/blender/monsters.py).
func _build_body() -> Node3D:
	return _model_body(MODEL)

func _ready() -> void:
	super._ready()
	target = s
	Game.noise.connect(_on_noise)

func _on_noise(pos: Vector3, loud: float) -> void:
	if dead:
		return
	var ns := StairPath.project(pos)
	if absf(ns - s) < 14.0 * loud:
		target = ns
		_heard_t = 6.0

func on_hurt() -> void:
	if player:
		target = StairPath.project(player.global_position)
		_heard_t = 8.0

func can_attack() -> bool:
	# blind: it only swings when it has heard you recently or you are right against it
	return _heard_t > 0.0 or _player_dist() < 0.7

func think(delta: float, _ps: float) -> void:
	_heard_t -= delta
	if _heard_t > 0.0:
		move_towards(target, delta, speed * 1.5)
	else:
		if absf(target - s) < 0.2:
			target = s + randf_range(-4.0, 4.0)
		move_towards(target, delta, speed * 0.4)
