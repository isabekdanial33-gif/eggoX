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
	func get_prompt(_p: Node) -> String:
		return "Отломать поручень (дрова)"
	func interact(player: Node) -> void:
		var ok := Game.inventory.has("rebar") or randf() < 0.45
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
	var home := Vector3.ZERO
	var _target := Vector3.ZERO
	var _t := 0.0
	var _rng := RandomNumberGenerator.new()
	func setup(pos: Vector3, seed_value: int) -> void:
		_rng.seed = seed_value
		home = pos
		position = pos
		_target = pos
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new(); cm.radius = 0.045; cm.height = 0.2
		mi.mesh = cm
		mi.rotation.x = PI / 2
		mi.position.y = 0.045
		mi.material_override = Mats.get_mat("rat")
		add_child(mi)
		var tail := MeshInstance3D.new()
		var tm := CylinderMesh.new(); tm.top_radius = 0.004; tm.bottom_radius = 0.008; tm.height = 0.16
		tail.mesh = tm
		tail.rotation.x = PI / 2
		tail.position = Vector3(0, 0.03, -0.17)
		tail.material_override = Mats.get_mat("rat")
		add_child(tail)
		add_box_shape(Vector3(0.3, 0.2, 0.35), Vector3(0, 0.1, 0))
	func get_prompt(_p: Node) -> String:
		return "Поймать крысу"
	func _process(delta: float) -> void:
		_t -= delta
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		var speed := 0.6
		if pl and pl.global_position.distance_to(global_position) < 2.2:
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
		_target.x = clampf(_target.x, 0.15, Dims.W - 0.15)
		_target.z = clampf(_target.z, Dims.ZM0 + 0.15, Dims.ZM1 - 0.15)
		var d := _target - position
		d.y = 0
		if d.length() > 0.05:
			position += d.normalized() * minf(speed * delta, d.length())
			look_at(global_position + d.normalized(), Vector3.UP)
	func interact(_p: Node) -> void:
		var chance := 0.35 + (0.35 if Game.inventory.has("rebar") else 0.0)
		if randf() < chance:
			Game.inventory.add("rat_raw")
			Audio.play_at("rat_squeak", global_position, 0.0)
			Game.notify("+ " + Items.name_of("rat_raw"))
			queue_free()
		else:
			Audio.play_at("rat_scurry", global_position, -2.0)
			Game.notify("Вырвалась.")
			_target = home + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-0.6, 0.6))
