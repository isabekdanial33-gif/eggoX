class_name HUD
extends CanvasLayer
## Minimal HUD (no numbers in normal play): crosshair, interaction prompt, subtitles, messages,
## a vignette that reacts to darkness / hunger / fear. Panels: inventory+crafting, note reader,
## pause, death, ending, debug overlay (F3).

signal resume_requested
signal quit_requested
signal load_requested
signal place_fire

var prompt: Label
var subtitle: Label
var message: Label
var fade: ColorRect
var vignette: ColorRect
var debug: Label
var inv_panel: InventoryScreen
var hotbar: Hotbar
var ui_root: Control
var note_panel: PanelContainer
var pause_panel: PanelContainer
var death_panel: PanelContainer
var end_panel: PanelContainer
var _note_text: Label
var _death_text: Label
var _end_text: Label
var hurt_rect: ColorRect
var build_hint: Label
var _hurt := 0.0
var _sub_t := 0.0
var _msg_t := 0.0
var near_fire := false

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength = 0.35;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
void fragment() {
	vec2 uv = UV - 0.5;
	float d = length(uv * vec2(1.25, 1.0)) * 1.55;
	COLOR = vec4(tint.rgb, smoothstep(0.38, 1.05, d) * strength);
}
"""

func _ready() -> void:
	add_to_group("hud")
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui_root = Control.new()
	ui_root.name = "UI"
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.theme = UITheme.get_theme()
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	sm.shader = sh
	vignette.material = sm
	add_child(vignette)
	hurt_rect = ColorRect.new()
	hurt_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hm := ShaderMaterial.new()
	var hsh := Shader.new()
	hsh.code = VIGNETTE_SHADER
	hm.shader = hsh
	hm.set_shader_parameter("tint", Color(0.45, 0.0, 0.0))
	hm.set_shader_parameter("strength", 0.0)
	hurt_rect.material = hm
	add_child(hurt_rect)
	add_child(ui_root)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(dot)
	prompt = _label(18, Control.PRESET_CENTER, Vector2(-300, 40), Vector2(600, 30))
	message = _label(20, Control.PRESET_CENTER_TOP, Vector2(-400, 40), Vector2(800, 60))
	subtitle = _label(22, Control.PRESET_CENTER_BOTTOM, Vector2(-500, -120), Vector2(1000, 80))
	subtitle.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	build_hint = _label(16, Control.PRESET_CENTER_BOTTOM, Vector2(-500, -205), Vector2(1000, 80))
	build_hint.add_theme_color_override("font_color", Color(0.86, 0.88, 0.8))
	build_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	debug = _label(14, Control.PRESET_TOP_LEFT, Vector2(12, 12), Vector2(900, 300))
	debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	debug.visible = false
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	move_child(fade, -1)
	_build_inventory()
	_build_note()
	_build_pause()
	_build_death()
	_build_end()
	Game.subtitle.connect(show_subtitle)
	Game.message.connect(show_message)
	Game.inventory.changed.connect(refresh_inventory)

func _label(size: int, preset: int, pos: Vector2, sz: Vector2) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.position += pos
	l.size = sz
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(l)
	return l

func _panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(w, h)
	p.position = Vector2(-w / 2, -h / 2)
	p.visible = false
	ui_root.add_child(p)
	return p

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_inventory() -> void:
	inv_panel = InventoryScreen.new()
	inv_panel.visible = false
	inv_panel.place_fire.connect(func(): place_fire.emit())
	ui_root.add_child(inv_panel)
	hotbar = Hotbar.new()
	ui_root.add_child(hotbar)

func _build_note() -> void:
	note_panel = _panel(620, 360)
	var v := VBoxContainer.new()
	note_panel.add_child(v)
	_note_text = Label.new()
	_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_text.custom_minimum_size = Vector2(580, 260)
	_note_text.add_theme_font_size_override("font_size", 20)
	v.add_child(_note_text)
	_button(v, "Закрыть", func(): close_panels())

func _build_pause() -> void:
	pause_panel = _panel(380, 330)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pause_panel.add_child(v)
	var t := Label.new(); t.text = "Пауза"; t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_button(v, "Продолжить", func(): resume_requested.emit())
	var q := OptionButton.new()
	for o in ["low", "medium", "high", "ultra"]:
		q.add_item("Графика: " + o)
	q.selected = ["low", "medium", "high", "ultra"].find(Settings.quality)
	q.item_selected.connect(func(i):
		Settings.quality = ["low", "medium", "high", "ultra"][i]
		Settings.save_settings())
	v.add_child(q)
	var s := HSlider.new()
	s.min_value = 0.0005; s.max_value = 0.006; s.step = 0.0001
	s.value = Settings.mouse_sens
	s.value_changed.connect(func(x):
		Settings.mouse_sens = x
		Settings.save_settings())
	var sl := Label.new(); sl.text = "Чувствительность мыши"
	v.add_child(sl); v.add_child(s)
	_button(v, "Сохранить и выйти в меню", func(): quit_requested.emit())

func _build_death() -> void:
	death_panel = _panel(520, 260)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	death_panel.add_child(v)
	_death_text = Label.new()
	_death_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_death_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_text.custom_minimum_size = Vector2(480, 110)
	_death_text.add_theme_font_size_override("font_size", 20)
	v.add_child(_death_text)
	_button(v, "Загрузить сохранение", func(): load_requested.emit())
	_button(v, "В меню", func(): quit_requested.emit())

func _build_end() -> void:
	end_panel = _panel(760, 420)
	var v := VBoxContainer.new()
	end_panel.add_child(v)
	_end_text = Label.new()
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_text.custom_minimum_size = Vector2(720, 330)
	_end_text.add_theme_font_size_override("font_size", 21)
	v.add_child(_end_text)
	_button(v, "В меню", func(): quit_requested.emit())

# ------------------------------------------------------------------ runtime
func _process(delta: float) -> void:
	_sub_t -= delta
	_msg_t -= delta
	subtitle.modulate.a = clampf(_sub_t, 0.0, 1.0)
	message.modulate.a = clampf(_msg_t, 0.0, 1.0)
	if _hurt > 0.0:
		_hurt = maxf(0.0, _hurt - delta * 1.4)
		(hurt_rect.material as ShaderMaterial).set_shader_parameter("strength", _hurt * 1.6)

func set_build_hint(t: String) -> void:
	build_hint.text = t

func flash_hurt(amount: float) -> void:
	_hurt = clampf(maxf(_hurt, amount), 0.0, 1.0)

func set_prompt(t: String) -> void:
	prompt.text = ("[E] " + t) if t != "" else ""

func show_subtitle(t: String, sec: float) -> void:
	if not Settings.subtitles:
		return
	subtitle.text = t
	_sub_t = sec

func show_message(t: String, sec: float) -> void:
	message.text = t
	_msg_t = sec

func set_vignette(strength: float, tint: Color) -> void:
	var m := vignette.material as ShaderMaterial
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("tint", tint)

func fade_to(a: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, t)
	await tw.finished

func any_panel_open() -> bool:
	return inv_panel.visible or note_panel.visible or pause_panel.visible or death_panel.visible or end_panel.visible

func close_panels() -> void:
	inv_panel.visible = false
	note_panel.visible = false
	pause_panel.visible = false

func open_inventory(fire: bool) -> void:
	near_fire = fire
	inv_panel.open(fire)

func open_note(id: int) -> void:
	_note_text.text = Notes.text(id) + "\n\n(записок найдено: %d из %d)" % [Game.inventory.notes.size(), Game.NOTES_TOTAL]
	note_panel.visible = true

func open_pause() -> void:
	pause_panel.visible = true

func open_death(reason: String) -> void:
	_death_text.text = "%s\n\nЭтаж: %d   Глубже всего: %d\n%s" % [reason, Game.current_floor, Game.deepest, Game.clock.text()]
	death_panel.visible = true

func open_end(text: String) -> void:
	_end_text.text = text
	end_panel.visible = true

func refresh_inventory() -> void:
	if inv_panel and inv_panel.visible:
		inv_panel.refresh()

func set_debug(t: String) -> void:
	debug.text = t
