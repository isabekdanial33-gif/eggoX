extends Control
## Title screen: New game / Continue / Settings / Quit.

var _settings: PanelContainer

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.035)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var band := ColorRect.new()
	band.color = Color(0.016, 0.016, 0.018)
	band.set_anchors_preset(Control.PRESET_TOP_WIDE)
	band.custom_minimum_size = Vector2(0, 210)
	band.size = Vector2(0, 210)
	add_child(band)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	v.position = Vector2(90, -40)
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var title := Label.new()
	title.text = "THE BACKSTAIRS"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.93, 0.93, 0.88))
	title.set_anchors_preset(Control.PRESET_TOP_LEFT)
	title.position = Vector2(90, 60)
	add_child(title)
	var sub := Label.new()
	sub.text = "Чёрная лестница        2⌉"
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color(0.6, 0.66, 0.42))
	sub.position = Vector2(94, 140)
	add_child(sub)
	_btn(v, "Новая игра", _new_game)
	var cont := _btn(v, "Продолжить", _continue)
	cont.disabled = not SaveSystem.has_save()
	_btn(v, "Настройки", func(): _settings.visible = not _settings.visible)
	_btn(v, "Выход", func(): get_tree().quit())
	var hint := Label.new()
	hint.text = "WASD — идти   Shift — бег   Ctrl — присесть   E — действие   F — свет   Tab — инвентарь   Esc — пауза"
	hint.add_theme_color_override("font_color", Color(0.55, 0.57, 0.5))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(90, -50)
	add_child(hint)
	_build_settings()
	Audio.music("menu_theme", 2.0)

func _btn(parent: Node, t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(300, 48)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_settings() -> void:
	_settings = PanelContainer.new()
	_settings.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_settings.position = Vector2(-520, -220)
	_settings.custom_minimum_size = Vector2(440, 440)
	_settings.visible = false
	add_child(_settings)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_settings.add_child(v)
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
	_slider(v, "Мышь", 0.0005, 0.006, Settings.mouse_sens, func(x): Settings.mouse_sens = x)
	_slider(v, "Поле зрения", 60.0, 100.0, Settings.fov, func(x): Settings.fov = x)
	var fs := CheckBox.new(); fs.text = "Полный экран"; fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(b): Settings.fullscreen = b; Settings.apply_window(); Settings.save_settings())
	v.add_child(fs)
	var st := CheckBox.new(); st.text = "Субтитры"; st.button_pressed = Settings.subtitles
	st.toggled.connect(func(b): Settings.subtitles = b; Settings.save_settings())
	v.add_child(st)

func _slider(parent: Node, label: String, mn: float, mx: float, val: float, setter: Callable) -> void:
	var l := Label.new(); l.text = label
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = mn; s.max_value = mx; s.step = (mx - mn) / 100.0; s.value = val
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
