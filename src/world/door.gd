class_name Door
extends Interactable
## Fire door with a card reader. Node origin = hinge. Most doors are locked; deeper ones are
## "false entrances" (see GDD 6.2). Floor 0 at epoch 0 is the intro door.

signal slammed

var kind := "locked"
var floor_index := 0
var open_angle := 0.0
var _led: StandardMaterial3D
var _knocks := 0
var _voice_said := false
var _brick: Node3D
var _busy := false

static var _leaf_mesh: ArrayMesh

func setup(k: String, f: int, led_mat: StandardMaterial3D) -> void:
	kind = k
	floor_index = f
	_led = led_mat
	set_blocking(true)
	if _leaf_mesh == null:
		var kit := Kit.new()
		var w := Dims.DOOR_X1 - Dims.DOOR_X0
		var h := Dims.DOOR_H
		kit.box("black", Vector3(0, 0, -0.025), Vector3(0.08, h, 0.025))
		kit.box("black", Vector3(w - 0.08, 0, -0.025), Vector3(w, h, 0.025))
		kit.box("black", Vector3(0, h - 0.08, -0.025), Vector3(w, h, 0.025))
		kit.box("black", Vector3(0, 0, -0.025), Vector3(w, 0.25, 0.025))
		kit.box("glass", Vector3(0.08, 0.25, -0.006), Vector3(w - 0.08, h - 0.08, 0.006))
		kit.cyl("steel", Vector3(w - 0.14, 0.95, 0.05), Vector3(w - 0.14, 1.35, 0.05), 0.014, 8)
		kit.cyl("steel", Vector3(w - 0.14, 0.95, -0.05), Vector3(w - 0.14, 1.35, -0.05), 0.014, 8)
		_leaf_mesh = kit.build(Mats.table(0))
	var mi := MeshInstance3D.new()
	mi.mesh = _leaf_mesh
	add_child(mi)
	add_box_shape(Vector3(Dims.DOOR_X1 - Dims.DOOR_X0, Dims.DOOR_H, 0.06), Vector3((Dims.DOOR_X1 - Dims.DOOR_X0) * 0.5, Dims.DOOR_H * 0.5, 0))
	match kind:
		"intro":
			set_led(Color(0.1, 0.35, 1.0))
			set_open(75.0)
		"void":
			set_led(Color(0.1, 0.35, 1.0))
			set_open(14.0)
		"true_exit":
			set_led(Color(0.1, 1.0, 0.3))
		_:
			set_led(Color(0.1, 0.35, 1.0) if randf() < 0.6 else Color(1.0, 0.1, 0.06))

func set_led(c: Color) -> void:
	if _led:
		_led.albedo_color = c
		_led.emission = c

func set_open(deg: float) -> void:
	open_angle = deg
	rotation.y = deg_to_rad(deg)

func swing_to(deg: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "rotation:y", deg_to_rad(deg), t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	open_angle = deg

func get_prompt(_p: Node) -> String:
	if _busy:
		return ""
	match kind:
		"intro":
			return "Стучать" if Game.flags.get("intro_done", false) else ""
		"true_exit":
			return "Приложить пропуск"
		"void":
			return "Заглянуть"
	return "Открыть"

func slam() -> void:
	swing_to(0.0, 0.22)
	await get_tree().create_timer(0.2).timeout
	Audio.play_at("door_slam", global_position + Vector3(0.5, 1.2, 0), 2.0, 0.0)
	set_led(Color(1.0, 0.08, 0.05))
	slammed.emit()

func interact(player: Node) -> void:
	var pos := global_position + Vector3(0.5, 1.2, 0)
	match kind:
		"intro":
			if not Game.flags.get("intro_done", false):
				return
			_knocks += 1
			Audio.play_at("knock", pos, 0.0)
			var lines := {1: "Эй!", 2: "Эй! Откройте!", 3: "Есть кто-нибудь?!", 5: "Я тут! Я ЗДЕСЬ!", 7: "…Никто не слышит."}
			if lines.has(_knocks):
				Game.say(lines[_knocks])
			if _knocks == 7:
				Game.flags["hall_dark"] = true
		"locked":
			Audio.play_at("reader_deny", pos, -4.0)
			var msg := ["Заперто.", "Считыватель пищит. Красный.", "Пропуск не работает.", "Ручка не поддаётся."]
			Game.notify(msg[(floor_index * 7 + _knocks) % msg.size()])
			_knocks += 1
		"knock_back":
			_busy = true
			Audio.play_at("reader_deny", pos, -4.0)
			await get_tree().create_timer(1.3).timeout
			for i in 3:
				Audio.play_at("knock", pos + Vector3(0, 0, -0.6), -2.0)
				await get_tree().create_timer(0.35).timeout
			Game.say("…Кто там?")
			_busy = false
		"brick":
			_busy = true
			Audio.play_at("reader_accept", pos, -4.0)
			set_led(Color(0.1, 1.0, 0.3))
			await get_tree().create_timer(0.4).timeout
			_show_brick()
			swing_to(-30.0, 0.8)
			await get_tree().create_timer(2.5).timeout
			Game.say("Кирпич. Свежий. Раствор ещё мокрый.")
			await get_tree().create_timer(2.0).timeout
			swing_to(0.0, 0.3)
			Audio.play_at("door_slam", pos, -3.0)
			set_led(Color(1.0, 0.08, 0.05))
			kind = "locked"
			_busy = false
			Game.notify("Тебе кажется, что всё вокруг… сдвинулось.", 3.0)
			var root := get_tree().get_first_node_in_group("game_root")
			if root:
				root.call("request_blackout", 4.0, true)
		"voice":
			Audio.play_at("reader_deny", pos, -4.0)
			Game.say("— Не открывай ему. Он не тот, за кого себя выдаёт. (надпись на двери)")
		"breathing":
			Audio.play_at("reader_deny", pos, -4.0)
			await get_tree().create_timer(0.8).timeout
			Audio.play_at("breath_monster", pos + Vector3(0, 0, -0.5), 0.0)
			Game.say("…")
		"void":
			Game.say("Там нет ничего. Совсем ничего. Даже пола.")
			swing_to(0.0, 0.4)
			Audio.play_at("door_slam", pos, -6.0)
			kind = "locked"
		"true_exit":
			Audio.play_at("reader_accept", pos, 0.0)
			swing_to(80.0, 1.2)
			Game.say("Зелёный.")
			await get_tree().create_timer(1.5).timeout
			Game.ending.emit("1711")

func _process(_delta: float) -> void:
	if kind == "voice" and not _voice_said:
		var pl := get_tree().get_first_node_in_group("player") as Node3D
		if pl and pl.global_position.distance_to(global_position) < 4.0:
			_voice_said = true
			_voice_loop()

func _voice_loop() -> void:
	var pos := global_position + Vector3(0.5, 1.2, -0.3)
	var lines := ["Эй! Ты там? Открой!", "Это я, с урока! Я тоже тут застрял!", "Почему ты не открываешь?", "ОТКРОЙ."]
	for l in lines:
		if not is_inside_tree():
			return
		for i in 3:
			Audio.play_at("knock", pos, 0.0)
			await get_tree().create_timer(0.3).timeout
		Game.say("(из-за двери) " + l, 3.0)
		await get_tree().create_timer(4.0).timeout

func _show_brick() -> void:
	if _brick:
		return
	var kit := Kit.new()
	kit.box("rust", Vector3(Dims.DOOR_X0 - 0.1, 0, -0.45), Vector3(Dims.DOOR_X1 + 0.1, Dims.DOOR_H + 0.1, -0.2))
	_brick = MeshInstance3D.new()
	(_brick as MeshInstance3D).mesh = kit.build({"rust": Mats.get_mat("rust")})
	get_parent().add_child(_brick)
