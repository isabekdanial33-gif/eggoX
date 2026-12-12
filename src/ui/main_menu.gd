extends Control
## Title screen. Behind the menu the real stairwell is rendered live: the camera looks down the
## stair well from the landing by the door, and the lamps switch on floor by floor below, as if
## someone unseen were walking down. New game / Continue / Settings / Quit.

var _settings: PanelContainer
var _cam: Camera3D
var _walker: Node3D
var _streamer: FloorStreamer
var _s := 0.0
var _t := 0.0
var _items: Array[Button] = []

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = UITheme.get_theme()
	_build_scene()
	# darkness from the left so the text reads, a little vignette all round
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.width = 512; g.height = 4
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0.92)); gr.set_color(1, Color(0, 0, 0, 0.0))
	gr.set_offset(0, 0.0); gr.set_offset(1, 0.75)
	g.gradient = gr
	shade.texture = g
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 96
	col.offset_top = 0
	col.offset_right = 620
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	var title := UITheme.label("THE BACKSTAIRS", 66, Color(0.93, 0.93, 0.89), 300)
	title.add_theme_constant_override("outline_size", 0)
	col.add_child(title)
	var sub := UITheme.label("ЧЁРНАЯ ЛЕСТНИЦА", 20, UITheme.LINE.lightened(0.35), 500)
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 46)
	col.add_child(gap)
	var cont := _item(col, "Продолжить", _continue)
	cont.visible = SaveSystem.has_save()
	_item(col, "Новая игра", _new_game)
	_item(col, "Настройки", func(): _settings.visible = not _settings.visible)
	_item(col, "Выход", func(): get_tree().quit())
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 40)
	col.add_child(gap2)
	var hint := UITheme.label("WASD идти · Shift бег · Ctrl присесть · E взять · ЛКМ удар / съесть\nG выбросить, удерживать — кинуть · 1–6 слоты · F свет · Tab рюкзак · Esc пауза", 14, UITheme.DIM)
	col.add_child(hint)
	var ver := UITheme.label("pre-alpha · 12.12.2026", 13, Color(UITheme.DIM, 0.6))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -220; ver.offset_top = -34; ver.offset_right = -24; ver.offset_bottom = -12
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)
	_build_settings()
	Audio.music("menu_theme", 2.0)

## Menu entries: plain text, an olive bar on the left when the mouse is on them.
func _item(parent: Node, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(360, 50)
	b.add_theme_font_size_override("font_size", 27)
	b.add_theme_font_override("font", UITheme.font(400))
	var n := UITheme.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8)
	n.content_margin_left = 18
	var h := UITheme.box(Color(UITheme.LINE, 0.16), UITheme.LINE.lightened(0.2), 0, 8)
	h.border_width_left = 3
	h.content_margin_left = 22
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_stylebox_override("focus", n)
	b.add_theme_color_override("font_color", Color(0.8, 0.8, 0.76))
	b.mouse_entered.connect(func(): Audio.play_ui("lamp_flicker", -30.0))
	b.pressed.connect(cb)
	parent.add_child(b)
	_items.append(b)
	return b

func _build_scene() -> void:
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vpc)
	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vpc.add_child(vp)
	var world := Node3D.new()
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.45)
	env.ambient_light_energy = 0.03
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0, 0, 0)
	env.fog_density = 0.04
	env.ssao_enabled = true
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	_streamer = FloorStreamer.new()
	world.add_child(_streamer)
	_streamer.set_center(-2)
	_walker = Node3D.new()
	world.add_child(_walker)
	var lighting := LightingDirector.new()
	lighting.streamer = _streamer
	lighting.player = _walker
	world.add_child(lighting)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.05
	_cam.far = 40.0
	_cam.current = true
	world.add_child(_cam)
	_cam.position = Vector3(1.46, 1.35, 1.75)

func _process(delta: float) -> void:
	_t += delta
	# someone walks down: 2.2 floors, then starts again from the top
	_s += delta * 1.1
	if _s > StairPath.floor_len() * 2.2:
		_s = 0.0
	if _walker:
		_walker.global_position = StairPath.point(_s)
	if _cam:
		var look := Vector3(1.43 + sin(_t * 0.07) * 0.25, -7.0, 3.3 + cos(_t * 0.05) * 0.4)
		_cam.look_at(look, Vector3.UP)
		_cam.rotate_object_local(Vector3.FORWARD, sin(_t * 0.11) * 0.02)

func _build_settings() -> void:
	_settings = PanelContainer.new()
	_settings.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_settings.offset_left = -560
	_settings.offset_top = -270
	_settings.offset_right = -80
	_settings.offset_bottom = 270
	_settings.visible = false
	add_child(_settings)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_settings.add_child(v)
	v.add_child(UITheme.label("Настройки", 24, UITheme.TEXT, 600))
	var q := OptionButton.new()
	var qs := ["low", "medium", "high", "ultra"]
	for o in ["Низкая (слабый ПК)", "Средняя", "Высокая", "Ультра"]:
		q.add_item("Графика: " + o)
	q.selected = qs.find(Settings.quality)
	q.item_selected.connect(func(i): Settings.quality = qs[i]; Settings.save_settings())
	v.add_child(q)
	_slider(v, "Громкость", 0.0, 1.0, Settings.vol_master, func(x): Settings.vol_master = x)
	_slider(v, "Музыка", 0.0, 1.0, Settings.vol_music, func(x): Settings.vol_music = x)
	_slider(v, "Звуки", 0.0, 1.0, Settings.vol_sfx, func(x): Settings.vol_sfx = x)
	_slider(v, "Чувствительность мыши", 0.0005, 0.006, Settings.mouse_sens, func(x): Settings.mouse_sens = x)
	_slider(v, "Поле зрения", 60.0, 100.0, Settings.fov, func(x): Settings.fov = x)
	var fs := CheckBox.new(); fs.text = "Полный экран"; fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(b): Settings.fullscreen = b; Settings.apply_window(); Settings.save_settings())
	v.add_child(fs)
	var st := CheckBox.new(); st.text = "Субтитры"; st.button_pressed = Settings.subtitles
	st.toggled.connect(func(b): Settings.subtitles = b; Settings.save_settings())
	v.add_child(st)

func _slider(parent: Node, label: String, mn: float, mx: float, val: float, setter: Callable) -> void:
	parent.add_child(UITheme.label(label, 15, UITheme.DIM))
	var s := HSlider.new()
	s.min_value = mn; s.max_value = mx; s.step = (mx - mn) / 100.0; s.value = val
	s.custom_minimum_size = Vector2(0, 22)
	s.value_changed.connect(func(x): setter.call(x); Settings.save_settings())
	parent.add_child(s)

func _new_game() -> void:
	Game.new_game()
	get_tree().change_scene_to_file("res://scenes/game.tscn")

func _continue() -> void:
	var d := SaveSystem.load_game()
	if d.is_empty():
		return
	Game.from_dict(d)
	get_tree().change_scene_to_file("res://scenes/game.tscn")
