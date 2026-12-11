class_name Monster
extends Node3D
## Base for stairwell monsters. They move along StairPath (the stairwell is a line),
## so no navmesh is needed. Touching the player = death.

var s := 0.0                 # position along the stair path
var speed := 2.5
var life := 90.0
var lighting: LightingDirector
var player: Node3D
var kill_reason := "Тебя нашли."
var _body: Node3D

func _ready() -> void:
	add_to_group("monster")
	_body = _build_body()
	add_child(_body)

func _build_body() -> Node3D:
	# tall, too-thin silhouette; reads as a person until it doesn't
	var root := Node3D.new()
	var kit := Kit.new()
	kit.cyl("m", Vector3(0, 0.0, 0), Vector3(0, 1.35, 0), 0.13, 8)
	kit.cyl("m", Vector3(0, 1.35, 0), Vector3(0, 1.95, 0), 0.17, 8)
	kit.cyl("m", Vector3(-0.2, 1.9, 0), Vector3(-0.28, 0.55, 0.05), 0.035, 6)
	kit.cyl("m", Vector3(0.2, 1.9, 0), Vector3(0.3, 0.5, 0.05), 0.035, 6)
	kit.cyl("m", Vector3(0, 1.95, 0), Vector3(0, 2.25, 0.03), 0.11, 8)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.build({"m": Mats.get_mat("monster")})
	root.add_child(mi)
	return root

func _physics_process(delta: float) -> void:
	if player == null:
		return
	life -= delta
	var ps := StairPath.project(player.global_position)
	if life <= 0.0 or absf(ps - s) > StairPath.floor_len() * 2.5:
		queue_free()
		return
	think(delta, ps)
	global_position = StairPath.point(s)
	var to := player.global_position - global_position
	to.y = 0
	if to.length() > 0.1:
		look_at(global_position + to, Vector3.UP)
	if player.global_position.distance_to(global_position) < 0.9 and absf(player.global_position.y - global_position.y) < 1.2:
		Game.kill(kill_reason)

func think(_delta: float, _ps: float) -> void:
	pass

func move_towards(target_s: float, delta: float, spd: float) -> void:
	s = move_toward(s, target_s, spd * delta)
