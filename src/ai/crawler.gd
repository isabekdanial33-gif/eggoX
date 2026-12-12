class_name Crawler
extends Monster
## «Ползун»: something low that drags itself up the steps on its hands. Hates light: a torch beam on
## it makes it back off, hissing; in the dark it comes straight for your legs. Weak - two or three
## good blows. Zone B+ (depth >= 8), the first thing that fights back.

var _scrape_t := 0.0

func _init() -> void:
	speed = 1.7
	life = 120.0
	hp = 45.0
	dmg = 16.0
	reach = 0.85
	windup = 0.45
	attack_cd = 1.2
	kill_reason = "Ползун. Он дотянулся до ног."

func _build_body() -> Node3D:
	var root := Node3D.new()
	var kit := Kit.new()
	# a long low body on its belly, head up, two long arms reaching forward
	kit.cyl("m", Vector3(0, 0.22, 0.55), Vector3(0, 0.28, -0.25), 0.16, 8)
	kit.cyl("m", Vector3(0, 0.28, -0.25), Vector3(0, 0.42, -0.45), 0.1, 8)
	kit.cyl("m", Vector3(-0.18, 0.3, -0.15), Vector3(-0.3, 0.02, -0.7), 0.04, 6)
	kit.cyl("m", Vector3(0.18, 0.3, -0.15), Vector3(0.3, 0.02, -0.65), 0.04, 6)
	kit.cyl("m", Vector3(-0.1, 0.15, 0.55), Vector3(-0.22, 0.04, 1.2), 0.05, 6)
	kit.cyl("m", Vector3(0.1, 0.15, 0.55), Vector3(0.2, 0.04, 1.15), 0.05, 6)
	var mi := MeshInstance3D.new()
	mi.mesh = kit.build({"m": Mats.get_mat("monster")})
	root.add_child(mi)
	return root

func _lit() -> float:
	var l := 0.0
	if player and player.has_method("hand_light_at"):
		l = float(player.call("hand_light_at", global_position + Vector3(0, 0.3, 0)))
	return l

func can_attack() -> bool:
	return _lit() < 0.3

func think(delta: float, ps: float) -> void:
	_scrape_t -= delta
	if _lit() >= 0.3:
		# backs away from the beam, down the stairs
		move_towards(s + signf(s - ps) * 2.0, delta, speed * 0.8)
		if _scrape_t <= 0.0:
			_scrape_t = randf_range(1.0, 2.0)
			Audio.play_at("monster_hurt", global_position + Vector3(0, 0.3, 0), -10.0, 0.3)
	else:
		move_towards(ps, delta, speed)
		if _scrape_t <= 0.0:
			_scrape_t = randf_range(0.9, 1.6)
			Audio.play_at("crawler_scrape", global_position + Vector3(0, 0.2, 0), -4.0, 0.15)
