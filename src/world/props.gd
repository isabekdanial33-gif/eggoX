class_name Props
## Small interactable props: pickups, containers, wall rails, leak, sleep spot, rats, campfire.

class Pickup extends Interactable:
	var item := ""
	var note_id := -1
	func setup(id: String, mesh: Mesh, mat: Material, size: Vector3) -> void:
		item = id
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		add_child(mi)
		add_box_shape(size + Vector3(0.1, 0.1, 0.1))
		prompt = "Взять: " + (Items.name_of(id) if id != "note" else "записку")
	func interact(player: Node) -> void:
		if item == "note":
			Game.inventory.notes.append(note_id)
			player.call("show_note", note_id)
		elif item == "jacket":
			Game.inventory.add("jacket")
			Game.flags["jacket_worn"] = true
			player.call("on_jacket_taken")
		else:
			Game.inventory.add(item)
			Game.notify("+ " + Items.name_of(item))
		Audio.play_at("pickup", global_position, -4.0)
		queue_free()

class LootBox extends Interactable:
	var loot: Array = []
	var opened := false
	var label := "ящик"
	var key := ""
	var breakable := false        # wooden crates / boxes / bags can be smashed with a weapon
	var wooden := false           # ... and wooden ones fall apart into planks
	var _hits := 0
	func on_weapon_hit(item: String) -> void:
		if not breakable:
			Audio.play_at("hit_metal", global_position + Vector3(0, 0.3, 0), -6.0, 0.15)
			return
		Audio.play_at("hit_wood" if wooden else "debris_fall", global_position + Vector3(0, 0.3, 0), -2.0, 0.15)
		_hits += 1
		var need := 1 if float(Items.info(item).get("dmg", 8)) >= 30 else (2 if float(Items.info(item).get("dmg", 8)) >= 16 else 3)
		if _hits < need:
			return
		var iw := get_tree().get_first_node_in_group("item_world")
		var up := global_position + Vector3(0, 0.35, 0)
		if iw:
			if not opened:
				for id in loot:
					iw.call("spawn", id, 1, -1.0, up + Vector3(randf_range(-0.15, 0.15), 0, randf_range(-0.15, 0.15)), Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1)))
			if wooden:
				iw.call("spawn", "plank", randi_range(1, 2), -1.0, up, Vector3(0, 1.0, 0), Vector3(2, 1, 3))
				if randf() < 0.6:
					iw.call("spawn", "nails", randi_range(3, 8), -1.0, up, Vector3(0.5, 1.2, 0))
		if key != "":
			var t: Dictionary = Game.flags.get("taken", {})
			t[key] = true
			var broken: Dictionary = Game.flags.get("broken", {})
			broken[key] = true
			Game.flags["broken"] = broken
			Game.flags["taken"] = t
		Audio.play_at("wood_break" if wooden else "debris_fall", global_position, 0.0)
		Game.noise.emit(global_position, 0.8)
		queue_free()
	func get_prompt(_p: Node) -> String:
		return ("Обыскать: " + label) if not opened else ""
	func interact(_p: Node) -> void:
		if opened:
			return
		opened = true
		if key != "":
			var t: Dictionary = Game.flags.get("taken", {})
			t[key] = true
			Game.flags["taken"] = t
		Audio.play_at("pickup", global_position, -2.0)
		if loot.is_empty():
			Game.notify("Пусто.")
			return
		var names: Array = []
		var spilled := false
		for id in loot:
			if Game.inventory.add(id) > 0:
				names.append(Items.name_of(id))
			else:
				# no room: it stays here on the floor
				var iw := get_tree().get_first_node_in_group("item_world")
				if iw:
					iw.call("spawn", id, 1, -1.0, global_position + Vector3(0, 0.5, 0))
					spilled = true
		if not names.is_empty():
			Game.notify("Найдено: " + ", ".join(names), 3.5)
		if spilled:
			Game.notify("Рюкзак полон, остальное осталось рядом.", 3.0)

class WallRail extends Interactable:
	var key := ""
	var mesh_node: Node3D
	var _hits := 0
	func get_prompt(_p: Node) -> String:
		return "Отломать поручень (дрова)"
	func on_weapon_hit(item: String) -> void:
		Audio.play_at("hit_wood", global_position, -2.0, 0.15)
		_hits += 1
		var it := Items.info(item)
		if _hits >= (1 if it.get("chop", false) or it.get("pry", false) else 3):
			_break()
	func _break() -> void:
		Audio.play_at("wood_break", global_position, -2.0)
		Game.emit_signal("noise", global_position, 1.0)
		var iw := get_tree().get_first_node_in_group("item_world")
		if iw:
			iw.call("spawn", "wood", 1, -1.0, global_position + Vector3(0, 0.1, 0), Vector3(0, 0.5, 0), Vector3(1, 2, 1))
		else:
			Game.inventory.add("wood")
		Game.flags[key] = true
		if mesh_node:
			mesh_node.queue_free()
		queue_free()
	func interact(player: Node) -> void:
		var ok := Items.tool_with("pry", Game.inventory) != "" or randf() < 0.45
		Audio.play_at("debris_fall", global_position, 0.0)
		Game.emit_signal("noise", global_position, 1.0)
		if not ok:
			Game.notify("Не поддаётся. Нужно что-то вроде лома.")
			return
		Game.inventory.add("wood")
		Game.flags[key] = true
		Game.notify("+ " + Items.name_of("wood"))
		if mesh_node:
			mesh_node.queue_free()
		queue_free()

class Leak extends Interactable:
	func get_prompt(_p: Node) -> String:
		return "Набрать воды (нужна чистая банка)"
	func interact(_p: Node) -> void:
		if Game.inventory.remove("bucket_clean"):
			Game.inventory.add("dirty_water")
			Audio.play_at("drink", global_position, -8.0)
			Game.notify("Банка наполнилась мутной водой.")
		elif Game.inventory.has("bucket_dirty"):
			Game.notify("Банка в засохшей краске. Сначала отмыть.")
		else:
			Game.notify("Не во что набрать.")

class SleepSpot extends Interactable:
	func get_prompt(_p: Node) -> String:
		return "Лечь спать"
	func interact(player: Node) -> void:
		player.call("request_sleep")

class Campfire extends Interactable:
	var minutes_left := 8 * 60.0
	var light: OmniLight3D
	var _t := 0.0
	func _ready() -> void:
		add_to_group("fire")
		prompt = "Костёр (готовить — в инвентаре)"
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.6, 0.3)
		light.omni_range = 6.0
		light.light_energy = 1.8
		light.position.y = 0.4
		add_child(light)
		var kit := Kit.new()
		for i in 5:
			var a := TAU * i / 5.0
			kit.beam("wood", Vector3(cos(a) * 0.3, 0.02, sin(a) * 0.3), Vector3(0, 0.25, 0), 0.05, 0.05)
		var mi := MeshInstance3D.new()
		mi.mesh = kit.build({"wood": Mats.get_mat("wood", 3)})
		add_child(mi)
		var flame := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.42
		flame.mesh = sm
		flame.material_override = Mats.emissive(Color(1.0, 0.55, 0.15), 6.0)
		flame.position.y = 0.2
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flame)
		add_box_shape(Vector3(0.7, 0.4, 0.7), Vector3(0, 0.2, 0))
	func _process(delta: float) -> void:
		_t += delta
		light.light_energy = 1.6 + 0.35 * sin(_t * 13.0) * sin(_t * 7.3)
		minutes_left -= delta * WorldClock.REAL_SEC_TO_GAME_MIN * Game.clock.scale
		if minutes_left <= 0.0:
			queue_free()

class Rat extends Interactable:
	## A real rat (scanned model, rigged in tools/blender/rat.py): wanders, flees from you,
	## squeaks. Catch it with E (better with gloves or a tool) or kill it with a swing.
	## Deep down some rats are hungry and bite.
	const MODEL := preload("res://assets/models/creatures/rat.glb")
	var home := Vector3.ZERO
	var area := Rect2(0.15, 5.05, 2.5, 1.2)       # where it may run, floor space (x, z)
	var aggressive := false
	var _target := Vector3.ZERO
	var _t := 0.0
	var _bite_t := 0.0
	var _flee_t := 0.0
	var _rng := RandomNumberGenerator.new()
	var _anim: AnimationPlayer
	var _speed := 0.0
	func setup(pos: Vector3, seed_value: int, rect := Rect2(), aggro := false) -> void:
		_rng.seed = seed_value
		home = pos
		position = pos
		_target = pos
		aggressive = aggro
		if rect.has_area():
			area = rect
		add_to_group("rat")
		var m: Node3D = MODEL.instantiate()
		m.rotation.y = PI          # the scan's head looks along +Z; nodes walk towards -Z
		add_child(m)
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_anim = m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim:
			for a in ["run", "idle"]:
				if _anim.has_animation(a):
					_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			_anim.play("idle")
			_anim.seek(_rng.randf() * 1.5)
		add_box_shape(Vector3(0.3, 0.2, 0.4), Vector3(0, 0.1, 0))
	func get_prompt(_p: Node) -> String:
		return "Поймать крысу"
	func _process(delta: float) -> void:
		_t -= delta
		_bite_t -= delta
		_flee_t -= delta
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		var speed := 0.5
		var dist := 99.0
		if pl:
			dist = pl.global_position.distance_to(global_position)
		var same_level := pl != null and absf(pl.global_position.y - global_position.y) < 1.2
		if aggressive and same_level and dist < 3.2 and _flee_t <= 0.0:
			# hunts: runs at your feet and bites
			var to := pl.global_position - global_position
			to.y = 0
			_target = position + to.normalized() * minf(to.length(), 1.0)
			speed = 2.4
			if dist < 0.55 and _bite_t <= 0.0:
				_bite_t = 1.6
				_flee_t = 1.2
				var dmg := 2.0 if Game.inventory.has("boots") else 5.0
				Game.stats.health = maxf(0.0, Game.stats.health - dmg)
				Game.stats.sanity = maxf(0.0, Game.stats.sanity - 2.0)
				Audio.play_at("rat_squeak", global_position, 2.0)
				Game.notify("Крыса укусила за ногу!", 2.0)
		elif same_level and dist < 2.2:
			var away := (global_position - pl.global_position)
			away.y = 0
			_target = position + away.normalized() * 1.2
			speed = 2.8
			if _t <= 0.0:
				Audio.play_at("rat_scurry", global_position, -6.0)
				_t = 1.5
		elif _t <= 0.0:
			_t = _rng.randf_range(1.0, 4.0)
			_target = home + Vector3(_rng.randf_range(-0.8, 0.8), 0, _rng.randf_range(-0.5, 0.5))
			if _rng.randf() < 0.2:
				Audio.play_at("rat_squeak", global_position, -10.0)
		_target.x = clampf(_target.x, area.position.x, area.end.x)
		_target.z = clampf(_target.z, area.position.y, area.end.y)
		var d := _target - position
		d.y = 0
		var moving := d.length() > 0.05
		if moving:
			position += d.normalized() * minf(speed * delta, d.length())
			var look := global_position + d.normalized()
			look.y = global_position.y
			look_at(look, Vector3.UP)
		_speed = lerpf(_speed, speed if moving else 0.0, minf(1.0, delta * 8.0))
		if _anim:
			if _speed > 0.2:
				if _anim.current_animation != "run":
					_anim.play("run", 0.12)
				_anim.speed_scale = clampf(_speed / 1.0, 0.6, 3.0)
			elif _anim.current_animation != "idle":
				_anim.play("idle", 0.25)
				_anim.speed_scale = 1.0
	func take_hit(_dmg: float, dir: Vector3) -> void:
		Audio.play_at("rat_squeak", global_position, 4.0)
		var iw := get_tree().get_first_node_in_group("item_world")
		if iw:
			var w: WorldItem = iw.call("spawn", "rat_raw", 1, -1.0, global_position + Vector3(0, 0.05, 0), dir * 1.5 + Vector3(0, 1.0, 0), Vector3(0, 0, 8))
			w.rotation.z = PI / 2
		queue_free()
	func interact(_p: Node) -> void:
		var chance := 0.35
		if Game.inventory.has("gloves"):
			chance += 0.25
		if Items.tool_with("pry", Game.inventory) != "":
			chance += 0.2
		if randf() < chance:
			Game.inventory.add("rat_raw")
			Audio.play_at("rat_squeak", global_position, 0.0)
			Game.notify("+ " + Items.name_of("rat_raw"))
			queue_free()
		else:
			Audio.play_at("rat_scurry", global_position, -2.0)
			if not Game.inventory.has("gloves") and randf() < 0.4:
				Game.stats.health = maxf(0.0, Game.stats.health - 3.0)
				Game.notify("Вырвалась и укусила.", 2.0)
			else:
				Game.notify("Вырвалась.")
			_target = home + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-0.6, 0.6))
