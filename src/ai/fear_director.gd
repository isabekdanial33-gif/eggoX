class_name FearDirector
extends Node
## Paces the horror. Tension builds with depth and quiet time; at peaks the director picks an
## event (distant knocks, footsteps from below, a stinger, a blackout, a darkness wave) and,
## rarely and only deep down, a monster. After an event comes a breather.

var lighting: LightingDirector
var player: Node3D
var monsters_root: Node3D
var tension := 0.0
var _t := 10.0
var _cooldown_monster := 240.0

func _process(delta: float) -> void:
	if player == null:
		return
	var depth := maxi(-Game.current_floor, 0)
	tension = clampf(tension + delta * (0.002 + depth * 0.00015), 0.0, 1.0)
	lighting.tension = tension
	_cooldown_monster -= delta
	_t -= delta
	if _t > 0.0 or not Game.flags.get("intro_done", false):
		return
	_t = randf_range(8.0, 16.0)
	if randf() > tension:
		return
	var ev := _pick(depth)
	_fire(ev, depth)

func _pick(depth: int) -> String:
	var opts := ["knock_below", "steps_below", "silence"]
	if depth > 5: opts += ["stinger", "blackout"]
	if depth > 15: opts.append("wave")
	if depth >= 30 and _cooldown_monster <= 0.0 and get_tree().get_nodes_in_group("monster").is_empty():
		opts.append("monster")
		opts.append("monster")
	return opts.pick_random()

func _fire(ev: String, depth: int) -> void:
	var below := StairPath.point(StairPath.project(player.global_position) + StairPath.floor_len() * 1.3)
	match ev:
		"knock_below":
			for i in 3:
				Audio.play_at("knock", below + Vector3(0, 1.2, 0), -4.0)
				await get_tree().create_timer(0.4).timeout
			tension *= 0.6
		"steps_below":
			for i in 6:
				Audio.play_at("step_concrete", below, -8.0)
				await get_tree().create_timer(0.55).timeout
			tension *= 0.6
		"stinger":
			Audio.stinger()
			tension *= 0.7
		"blackout":
			lighting.start_blackout(randf_range(2.0, 5.0))
			tension *= 0.5
		"wave":
			lighting.start_wave()
			tension *= 0.4
		"monster":
			spawn_monster(depth)
		_:
			tension *= 0.8

func spawn_monster(depth: int) -> void:
	_cooldown_monster = randf_range(300.0, 600.0)
	var m: Monster
	if depth >= 60 and randf() < 0.5:
		m = Painter.new()
	else:
		m = Flickerer.new()
		lighting.start_blackout(randf_range(4.0, 7.0))
	m.player = player
	m.lighting = lighting
	m.s = StairPath.project(player.global_position) + StairPath.floor_len() * 1.1
	monsters_root.add_child(m)
	m.global_position = StairPath.point(m.s)
	tension = 0.0
