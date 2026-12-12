extends Node3D
## Root of the gameplay scene. Wires world, player, lighting, fear director and HUD together;
## runs the clock + survival tick, music by depth, sleep, death, saves and the ending triggers.

var env: Environment
var streamer: FloorStreamer
var lighting: LightingDirector
var fear: FearDirector
var player: Player
var hud: HUD
var monsters: Node3D
var items: ItemWorld
var builds: BuildWorld
var _debug_on := false
var _last_floor := 999
var _rumble_t := 30.0
var _ending_started := false
var _sleeping := false

func _ready() -> void:
	add_to_group("game_root")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_environment()
	streamer = FloorStreamer.new()
	streamer.name = "Floors"
	add_child(streamer)
	monsters = Node3D.new()
	monsters.name = "Monsters"
	add_child(monsters)
	items = ItemWorld.new()
	items.name = "Items"
	items.streamer = streamer
	add_child(items)
	builds = BuildWorld.new()
	builds.name = "Builds"
	builds.streamer = streamer
	add_child(builds)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.surface_provider = _surface
	var amb := BuildingAmbience.new()
	amb.name = "Ambience"
	amb.player = player
	add_child(amb)
	lighting = LightingDirector.new()
	lighting.streamer = streamer
	lighting.player = player
	add_child(lighting)
	fear = FearDirector.new()
	fear.lighting = lighting
	fear.player = player
	fear.monsters_root = monsters
	add_child(fear)
	for n in [streamer, monsters, items, player, lighting, fear]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud = HUD.new()
	add_child(hud)
	hud.resume_requested.connect(_resume)
	hud.quit_requested.connect(_quit_to_menu)
	hud.load_requested.connect(_load_save)
	hud.place_fire.connect(_place_fire)
	player.note_opened.connect(func(id): _open_panel(); hud.open_note(id))
	player.sleep_requested.connect(_sleep)
	Game.player_died.connect(_on_death)
	Game.ending.connect(_on_ending)
	Game.floor_changed.connect(_on_floor_changed)
	Settings.changed.connect(_apply_gfx)
	_apply_gfx()
	# spawn
	if Game.loaded_player_pos != Vector3.INF:
		player.global_position = Game.loaded_player_pos
	else:
		player.global_position = Vector3(0.8, 0.05, -3.6)
		player.rotation.y = PI
	streamer.set_center(Dims.floor_of(player.global_position.y), true)
	if Game.loaded_player_pos == Vector3.INF and not Game.flags.get("intro_done", false):
		_intro()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.fade_to(0.0, 2.0)

func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.37, 0.33)
	sm.sky_horizon_color = Color(0.3, 0.31, 0.28)
	sm.ground_bottom_color = Color(0.2, 0.2, 0.19)
	sm.ground_horizon_color = Color(0.3, 0.31, 0.28)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.45)
	env.ambient_light_energy = 0.04
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0, 0, 0)
	env.fog_density = 0.025
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.92
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	# eyes adapt to the dark: dim stairwells become readable, a lamp next to you does not blow out
	var ca := CameraAttributesPractical.new()
	ca.auto_exposure_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	ca.auto_exposure_scale = 0.13   # matched to the Cycles reference: the game was 2.3-2.7x brighter (tools/compare)
	ca.auto_exposure_speed = 0.6
	ca.auto_exposure_min_sensitivity = 60.0
	ca.auto_exposure_max_sensitivity = 1100.0
	we.camera_attributes = ca
	add_child(we)

func _apply_gfx() -> void:
	Settings.apply_graphics(env, get_viewport())

func _surface() -> String:
	var sf := streamer.get_floor(Game.current_floor)
	if sf:
		return sf.get_node("Collision").get_meta("surface", "tile")
	return "tile"

# ------------------------------------------------------------------ intro (floor 0)
func _intro() -> void:
	Audio.music("ambient_shallow", 6.0)
	await get_tree().create_timer(2.5).timeout
	Game.say("Где моя куртка?.. Я же оставил её здесь, у двери.", 4.5)
	await get_tree().create_timer(5.0).timeout
	Game.say("Дверь… Она же всегда была закрыта.", 4.0)

func on_jacket_taken() -> void:
	var sf := streamer.get_floor(0)
	Game.say("Вот она.", 2.0)
	await get_tree().create_timer(0.8).timeout
	if sf and sf.door:
		await sf.door.slam()
	await get_tree().create_timer(0.6).timeout
	Game.say("Нет… Нет-нет-нет.", 3.0)
	await get_tree().create_timer(3.5).timeout
	Game.notify("[E] у двери — стучать.   [F] — свет.   [Tab] — инвентарь.", 6.0)

func request_blackout(duration: float, rupture: bool) -> void:
	lighting.start_blackout(duration, rupture)

# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	var fl := Dims.floor_of(player.global_position.y)
	if player.global_position.z < -0.2:
		fl = Dims.floor_of(player.global_position.y + 0.5)
	Game.set_floor(fl)
	if fl != _last_floor:
		_last_floor = fl
		streamer.set_center(fl)
	# hall light dies after the knocking
	if Game.flags.get("hall_dark", false):
		var f0 := streamer.get_floor(0)
		if f0 and f0.has_node("HallLight"):
			f0.get_node("HallLight").queue_free()
			f0.get_node("HallPanel").queue_free()
			Audio.play_at("lamp_off", f0.global_position + Vector3(1.2, 2.6, -2.6), 0.0)
	# time + survival
	if not hud.any_panel_open() and not _sleeping:
		var minutes := Game.clock.advance_real(delta)
		var lit := lighting.light_at(player.camera.global_position) > 0.2
		var fire := _near_fire()
		player.near_fire = fire
		Game.stats.tick(minutes, {"in_light": lit, "near_fire": fire, "jacket": Game.inventory.has("jacket"),
			"depth": -Game.current_floor, "running": player.running})
		Game.inventory.burn_light(minutes)
		if Game.stats.health <= 0.0:
			Game.kill("Истощение. Тело просто сдалось.")
		if Game.stats.sanity <= 0.0 and -Game.current_floor >= 100:
			_on_ending("bait")
		_effects(lit)
	hud.set_prompt(player.prompt_text() if not hud.any_panel_open() else "")
	_music()
	_demolition(delta)
	if _debug_on:
		_update_debug()

func _near_fire() -> bool:
	for f in get_tree().get_nodes_in_group("fire"):
		if (f as Node3D).global_position.distance_to(player.global_position) < 2.5:
			return true
	return false

func _effects(lit: bool) -> void:
	var s := Game.stats
	var dark := 0.0 if lit else 0.25
	var distress := s.distress()
	var strength := clampf(0.3 + dark + distress * 0.5 + (40.0 - s.sanity) / 100.0, 0.25, 0.95)
	var tint := Color(0.15, 0.0, 0.0) if s.health < 35.0 else Color(0, 0, 0)
	hud.set_vignette(strength, tint)

func _music() -> void:
	var d := -Game.current_floor
	if _ending_started:
		return
	Audio.music("ambient_deep" if d >= 30 else "ambient_shallow")

func _on_floor_changed(f: int) -> void:
	var sf := streamer.get_floor(f)
	if sf and not sf.profile.anomalies.is_empty() and randf() < 0.35:
		Audio.stinger()

# ------------------------------------------------------------------ demolition ending
func _demolition(delta: float) -> void:
	if Game.clock.years() < Game.DEMOLITION_YEARS or _ending_started:
		return
	if not Game.flags.get("demolition", false):
		Game.flags["demolition"] = true
		Game.flags["breach_floor"] = Game.current_floor - randi_range(8, 20)
		Game.say("Гул. Сверху? Нет… Снизу. Будто что-то большое ломает бетон.", 5.0)
	_rumble_t -= delta
	var target: int = Game.flags["breach_floor"]
	var dist := absi(Game.current_floor - target)
	if _rumble_t <= 0.0:
		_rumble_t = clampf(4.0 + dist * 1.5, 4.0, 40.0)
		Audio.play_at("rumble_far", player.global_position + Vector3(0, -6.0 if target < Game.current_floor else 6.0, 0), clampf(6.0 - dist, -20.0, 6.0))
		if dist < 6:
			Audio.play_at("debris_fall", player.global_position + Vector3(0, 2.5, 0), 0.0)
	if dist == 0:
		_on_ending("demolition")

# ------------------------------------------------------------------ input / panels
func _unhandled_input(event: InputEvent) -> void:
	if Game.dead or _ending_started:
		return
	if event.is_action_pressed("pause"):
		if hud.any_panel_open():
			_resume()
		else:
			_open_panel()
			hud.open_pause()
			get_tree().paused = true
	elif event.is_action_pressed("inventory"):
		if hud.inv_panel.visible:
			_resume()
		elif not hud.any_panel_open():
			_open_panel()
			hud.open_inventory(_near_fire())
	elif Settings.debug_keys:
		if event.is_action_pressed("debug_overlay"):
			_debug_on = not _debug_on
			hud.debug.visible = _debug_on
		elif event.is_action_pressed("debug_down"):
			_teleport(Game.current_floor - 10)
		elif event.is_action_pressed("debug_up"):
			_teleport(Game.current_floor + 10)
		elif event.is_action_pressed("debug_time"):
			Game.clock.advance_minutes(365 * 1440)
			Game.notify("+1 год (%s)" % Game.clock.text())
		elif event.is_action_pressed("debug_blackout"):
			lighting.start_blackout(6.0)
		elif event.is_action_pressed("debug_monster"):
			fear.spawn_monster(maxi(-Game.current_floor, 30))

func _open_panel() -> void:
	player.input_enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _resume() -> void:
	hud.close_panels()
	get_tree().paused = false
	player.input_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _teleport(f: int) -> void:
	Game.flags["intro_done"] = true
	streamer.set_center(f, true)
	player.global_position = Vector3(1.4, f * Dims.FH + 0.1, 0.8)
	player.velocity = Vector3.ZERO

func _place_fire() -> void:
	if not Game.inventory.remove("campfire_kit"):
		hud.show_message("Нужен набор для костра (дрова ×3 + растворитель).", 2.5)
		return
	var fire := Props.Campfire.new()
	var fwd := -player.global_transform.basis.z
	fwd.y = 0
	add_child(fire)
	fire.global_position = player.global_position + fwd.normalized() * 0.9
	Game.emit_signal("noise", fire.global_position, 0.6)
	_resume()

# ------------------------------------------------------------------ sleep / death / endings
func _sleep() -> void:
	if Game.stats.energy > 80.0:
		Game.notify("Спать не хочется.")
		return
	_sleeping = true
	player.input_enabled = false
	await hud.fade_to(1.0, 1.5)
	var hours := 8
	for i in hours * 4:
		Game.clock.advance_minutes(15.0)
		Game.stats.tick(15.0, {"sleeping": true, "jacket": Game.inventory.has("jacket"), "depth": -Game.current_floor, "in_light": true})
	if randf() < 0.15 and -Game.current_floor > 10:
		Game.rupture()
		Game.say("Что-то изменилось, пока я спал.", 4.0)
	Game.autosave()
	await get_tree().create_timer(0.8).timeout
	await hud.fade_to(0.0, 1.5)
	player.input_enabled = true
	_sleeping = false
	Game.notify(Game.clock.text(), 3.0)

func _on_death(reason: String) -> void:
	_open_panel()
	Audio.play_ui("heartbeat_loop", 0.0)
	await hud.fade_to(0.85, 1.2)
	hud.open_death(reason)

func _on_ending(kind: String) -> void:
	if _ending_started:
		return
	_ending_started = true
	_open_panel()
	Audio.music("ending_daylight", 4.0)
	await hud.fade_to(1.0, 3.0)
	var years := int(Game.clock.years())
	var text := ""
	match kind:
		"demolition":
			text = "Бетон треснул, и внутрь ударил свет. Настоящий, жёлтый, дневной.\n\nОн пролез в щель. Стройплощадка. Каски. Экскаватор замер.\n\n— Дед… ты откуда?\n— С урока.\n\nПрошло %d лет." % maxi(years, 1)
		"1711":
			text = "Зелёный.\n\nХолл. Растения. Зелёная линия на полу. Часы над дверью: 17:11.\n\nУборщица в наушниках проходит мимо и не узнаёт старика с бородой до груди.\nНа вешалке у двери висит чья-то куртка."
		"bait":
			text = "Он аккуратно повесил куртку на перила у двери и ушёл в темноту.\n\n…Где-то наверху школьник после урока заметил, что дверь в конце коридора чуть приоткрыта."
	hud.open_end(text + "\n\nКонец.")
	SaveSystem.delete_save()

func _load_save() -> void:
	var d := SaveSystem.load_game()
	if d.is_empty():
		hud.show_message("Сохранений нет.", 2.0)
		return
	get_tree().paused = false
	Game.from_dict(d)
	get_tree().reload_current_scene()

func _quit_to_menu() -> void:
	if not Game.dead and not _ending_started:
		SaveSystem.save_game(Game.to_dict(player.global_position))
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _update_debug() -> void:
	var sf := streamer.get_floor(Game.current_floor)
	var s := Game.stats
	hud.set_debug("FPS %d | %s | эпоха %d | глубже всего %d | напряжение %.2f\n%s\nHP %.0f еда %.0f вода %.0f сон %.0f тепло %.0f рассудок %.0f\nсвет на игроке %.2f | ламп %d | монстров %d\nF1/F2 ±10 этажей  F5 +1 год  F6 блэкаут  F7 монстр" % [
		Engine.get_frames_per_second(), Game.clock.text(), Game.epoch, Game.deepest, fear.tension,
		sf.profile.describe() if sf else "-", s.health, s.hunger, s.thirst, s.energy, s.warmth, s.sanity,
		lighting.light_at(player.camera.global_position), streamer.all_lamps().size(), monsters.get_child_count()])
