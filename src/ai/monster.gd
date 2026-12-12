class_name Monster
extends Node3D
## Base for stairwell monsters. They move along StairPath (the stairwell is a line),
## so no navmesh is needed. Up close they wind up and strike (you can see and hear it coming);
## a hit during the wind-up interrupts it. Weapons stagger them, push them back down the stairs
## and, with enough blows, kill them.

var s := 0.0                 # position along the stair path
var speed := 2.5
var life := 90.0             # seconds before it loses interest and leaves
var hp := 60.0
var dmg := 30.0
var reach := 1.0
var windup := 0.55
var attack_cd := 1.5
var lighting: LightingDirector
var player: Node3D
var kill_reason := "Тебя нашли."
var dead := false
var _body: Node3D
var _anim: AnimationPlayer
var _stagger := 0.0
var _windup_t := -1.0
var _cd := 0.0
var _growl_t := 3.0
var _push := 0.0
var _move := 0.0             # how far it moved this frame (animation speed)
var _blocker: BuiltPiece     # a barricade / wall / door in its way

func _ready() -> void:
	add_to_group("monster")
	_body = _build_body()
	add_child(_body)
	_anim = _body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim:
		for a in _anim.get_animation_list():
			if a in ["idle", "walk", "run", "crawl"]:
				_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		play_anim("idle")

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

## A rigged, animated model (tools/blender/monsters.py). The models look along +Z; monsters face -Z.
func _model_body(scene: PackedScene) -> Node3D:
	var root := Node3D.new()
	var m: Node3D = scene.instantiate()
	m.rotation.y = PI
	root.add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root

func play_anim(n: String, blend := 0.2) -> void:
	if _anim and _anim.has_animation(n) and _anim.current_animation != n:
		_anim.play(n, blend)

func _physics_process(delta: float) -> void:
	if player == null or dead:
		return
	life -= delta
	var ps := StairPath.project(player.global_position)
	if life <= 0.0 or absf(ps - s) > StairPath.floor_len() * 2.5:
		queue_free()
		return
	_cd -= delta
	_stagger -= delta
	_growl_t -= delta
	var s0 := s
	if _push != 0.0:
		var step := signf(_push) * minf(absf(_push), delta * 4.0)
		s += step
		_push -= step
	if _stagger <= 0.0 and _windup_t < 0.0:
		think(delta, ps)
	_move = absf(s - s0) / maxf(delta, 0.0001)
	global_position = StairPath.point(s)
	var to := player.global_position - global_position
	to.y = 0
	if to.length() > 0.1:
		look_at(global_position + to, Vector3.UP)
	_attack(delta)
	_animate(delta)

func _player_dist() -> float:
	if absf(player.global_position.y - global_position.y) > 1.3:
		return 99.0
	var d := player.global_position - global_position
	d.y = 0
	return d.length()

func _attack(delta: float) -> void:
	var d := _player_dist()
	var ps := StairPath.project(player.global_position)
	var wall := _blocker_towards(s, ps)
	if wall:
		d = 99.0                                 # you are behind boards: it can only hit them
	if _blocker != null and (not is_instance_valid(_blocker) or not _blocker.blocks()):
		_blocker = null
	if _windup_t >= 0.0:
		_windup_t += delta
		if _windup_t >= windup:
			_windup_t = -1.0
			_cd = attack_cd
			if wall and absf(wall.path_s - s) < 0.9:
				wall.take_damage(dmg)
			elif d < reach + 0.6 and player.has_method("hurt"):
				player.call("hurt", dmg, global_position, kill_reason)
			else:
				Audio.play_at("swing", global_position + Vector3(0, 1.2, 0), -6.0)
		return
	var at_wall := wall != null and absf(wall.path_s - s) < 0.9 and absf(ps - s) < StairPath.floor_len()
	if (d < reach + 0.3 or at_wall) and _cd <= 0.0 and _stagger <= 0.0 and can_attack():
		_windup_t = 0.0
		Audio.play_at("monster_growl", global_position + Vector3(0, 1.5, 0), 2.0, 0.15)
		play_anim("attack", 0.08)
	elif _growl_t <= 0.0 and d < 6.0:
		_growl_t = randf_range(4.0, 9.0)
		Audio.play_at("monster_growl", global_position + Vector3(0, 1.5, 0), -8.0, 0.2)

## Procedural motion for bodies without animations; animated bodies pick a clip by speed.
func _animate(_delta: float) -> void:
	if _anim:
		if _windup_t >= 0.0:
			return
		if _stagger > 0.0:
			play_anim("hurt", 0.05)
		elif _move > 1.8:
			play_anim("run")
		elif _move > 0.15:
			play_anim("walk")
		else:
			play_anim("idle")
		if _anim.current_animation in ["walk", "run", "crawl"]:
			_anim.speed_scale = clampf(_move / (2.6 if _anim.current_animation == "run" else 1.1), 0.5, 2.0)
		else:
			_anim.speed_scale = 1.0
		return
	var lean := 0.0
	if _windup_t >= 0.0:
		lean = -0.35 * (_windup_t / windup)
	if _stagger > 0.0:
		lean = 0.3 * _stagger
	_body.rotation.x = lerpf(_body.rotation.x, lean, 0.3)

func can_attack() -> bool:
	return true

func think(_delta: float, _ps: float) -> void:
	pass

func move_towards(target_s: float, delta: float, spd: float) -> void:
	var ns := move_toward(s, target_s, spd * delta)
	var dir := signf(ns - s)
	if dir != 0.0:
		var bp := _blocker_towards(s, ns + dir * 0.5)
		if bp:
			_blocker = bp
			var stop := bp.path_s - dir * 0.5
			ns = maxf(s, minf(ns, stop)) if dir > 0.0 else minf(s, maxf(ns, stop))
	s = ns

func _blocker_towards(a: float, b: float) -> BuiltPiece:
	var bw := get_tree().get_first_node_in_group("build_world")
	if bw == null:
		return null
	return bw.call("blocker_between", a, b) as BuiltPiece

## A blow from the player's weapon.
func take_hit(amount: float, _dir: Vector3) -> void:
	if dead:
		return
	hp -= amount
	_windup_t = -1.0
	_stagger = 0.35 + amount / 90.0
	_cd = maxf(_cd, 0.5)
	var ps := StairPath.project(player.global_position) if player else s
	_push = signf(s - ps if absf(s - ps) > 0.01 else 1.0) * clampf(amount / 30.0, 0.3, 1.2)
	Audio.play_at("hit_flesh", global_position + Vector3(0, 1.2, 0), 0.0, 0.12)
	on_hurt()
	if hp <= 0.0:
		die()
	else:
		Audio.play_at("monster_hurt", global_position + Vector3(0, 1.5, 0), 0.0, 0.12)

func on_hurt() -> void:
	pass

func die() -> void:
	dead = true
	remove_from_group("monster")
	Audio.play_at("monster_death", global_position + Vector3(0, 1.3, 0), 2.0, 0.05)
	Game.stats.sanity = minf(100.0, Game.stats.sanity + 6.0)
	Game.notify("Оно больше не двигается.", 3.0)
	if _anim and _anim.has_animation("death"):
		_anim.speed_scale = 1.0
		_anim.play("death", 0.1)
	else:
		var tw := create_tween()
		tw.tween_property(_body, "rotation:x", -PI / 2.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(_body, "position:y", 0.15, 0.7)
	await get_tree().create_timer(20.0).timeout
	if is_instance_valid(self):
		queue_free()
