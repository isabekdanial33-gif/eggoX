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

const MODEL := preload("res://assets/models/creatures/crawler.glb")

var _pitch := 0.0

## A starved, grey, hairless man on his knees and long arms (MakeHuman CC0 base, posed and animated in
## tools/blender/monsters.py): idle / walk / run / attack / hurt / death.
func _build_body() -> Node3D:
	var root := Node3D.new()
	var m: Node3D = MODEL.instantiate()
	m.rotation.y = PI            # the model looks along +Z; monsters face -Z
	root.add_child(m)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root

## Lies along the steps: the body tilts with the flight so the hands are on a step, not inside it.
func _animate(delta: float) -> void:
	super._animate(delta)
	if _body == null:
		return
	var dir := 1.0
	if player:
		dir = signf(StairPath.project(player.global_position) - s)
		if dir == 0.0:
			dir = 1.0
	var a := StairPath.point(s - dir * 0.45)
	var b := StairPath.point(s + dir * 0.45)
	var h := Vector2(b.x - a.x, b.z - a.z).length()
	var want := clampf(atan2(b.y - a.y, maxf(h, 0.05)), -0.6, 0.6)
	_pitch = lerpf(_pitch, want, minf(1.0, delta * 6.0))
	_body.rotation.x = _pitch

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
