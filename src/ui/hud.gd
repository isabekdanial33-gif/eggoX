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
var inv_panel: PanelContainer
var note_panel: PanelContainer
var pause_panel: PanelContainer
var death_panel: PanelContainer
var end_panel: PanelContainer
var _items: ItemList
var _recipes: ItemList
var _desc: Label
var _status: Label
var _note_text: Label
var _death_text: Label
var _end_text: Label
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
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	sm.shader = sh
	vignette.material = sm
	add_child(vignette)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)
	prompt = _label(18, Control.PRESET_CENTER, Vector2(-300, 40), Vector2(600, 30))
	message = _label(20, Control.PRESET_CENTER_TOP, Vector2(-400, 40), Vector2(800, 60))
	subtitle = _label(22, Control.PRESET_CENTER_BOTTOM, Vector2(-500, -120), Vector2(1000, 80))
	subtitle.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	debug = _label(14, Control.PRESET_TOP_LEFT, Vector2(12, 12), Vector2(900, 300))
	debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	debug.visible = false
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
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
	add_child(l)
	return l

func _panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(w, h)
	p.position = Vector2(-w / 2, -h / 2)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.05, 0.94)
	sb.border_color = Color(0.37, 0.42, 0.24)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	p.add_theme_stylebox_override("panel", sb)
	p.visible = false
	add_child(p)
	return p

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_inventory() -> void:
	inv_panel = _panel(860, 520)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	inv_panel.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(420, 0)
	h.add_child(left)
	var t := Label.new(); t.text = "Карманы и рюкзак"; left.add_child(t)
	_items = ItemList.new()
	_items.custom_minimum_size = Vector2(400, 300)
	_items.item_selected.connect(func(_i): _show_desc())
	_items.item_activated.connect(func(_i): _use_selected())
	left.add_child(_items)
	_desc = Label.new(); _desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(400, 60)
	left.add_child(_desc)
	_button(left, "Использовать / съесть", _use_selected)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(380, 0)
	h.add_child(right)
	var t2 := Label.new(); t2.text = "Смастерить"; right.add_child(t2)
	_recipes = ItemList.new()
	_recipes.custom_minimum_size = Vector2(360, 200)
	_recipes.item_activated.connect(func(_i): _craft_selected())
	right.add_child(_recipes)
	_button(right, "Сделать", _craft_selected)
	_button(right, "Поставить костёр", func(): place_fire.emit())
	_status = Label.new(); _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(360, 120)
	right.add_child(_status)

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
	refresh_inventory()
	inv_panel.visible = true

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
	if _items == null:
		return
	_items.clear()
	var inv := Game.inventory
	for id in inv.items.keys():
		var label := "%s ×%d" % [Items.name_of(id), inv.items[id]]
		var ch: float = inv.charges.get("battery" if id == "flashlight" else id, -1.0)
		if Items.info(id).get("kind", "") == "light" and ch >= 0.0:
			label += "  (%s)" % _fuel_words(ch)
		_items.add_item(label)
		_items.set_item_metadata(_items.item_count - 1, id)
	_recipes.clear()
	for r in Crafting.RECIPES:
		var ok := Crafting.can_craft(r, inv, near_fire)
		var parts: Array = []
		for i in r["in"]:
			parts.append("%s×%d" % [Items.name_of(i), r["in"][i]])
		var t: String = r["label"] + "  ← " + ", ".join(parts) + ("  [у огня]" if r.get("near", "") == "fire" else "")
		_recipes.add_item(t)
		_recipes.set_item_disabled(_recipes.item_count - 1, not ok)
	_status.text = _status_words()

func _fuel_words(m: float) -> String:
	if m <= 0.0: return "пусто"
	if m < 30.0: return "почти кончилось"
	if m < 120.0: return "немного"
	return "хватит"

func _status_words() -> String:
	var s := Game.stats
	var w := func(v: float, good: String, mid: String, bad: String) -> String:
		return good if v > 60.0 else (mid if v > 25.0 else bad)
	var lines := [
		w.call(s.hunger, "Сыт", "Хочется есть", "Сильный голод"),
		w.call(s.thirst, "Пить не хочется", "Хочется пить", "Губы потрескались"),
		w.call(s.energy, "Бодр", "Устал", "Глаза слипаются"),
		w.call(s.warmth, "Тепло", "Прохладно", "Трясёт от холода"),
		w.call(s.sanity, "Голова ясная", "Тревожно", "Мысли путаются"),
	]
	if s.sickness:
		lines.append("Тошнит")
	return "\n".join(lines) + "\n\nОтметок на стене: %d" % (Game.clock.day() - 1)

func _show_desc() -> void:
	var sel := _items.get_selected_items()
	if sel.is_empty():
		return
	var id: String = _items.get_item_metadata(sel[0])
	_desc.text = Items.info(id).get("desc", "")

func _use_selected() -> void:
	var sel := _items.get_selected_items()
	if sel.is_empty():
		return
	var id: String = _items.get_item_metadata(sel[0])
	if id == "note":
		return
	var res := Game.inventory.use(id, {"stats": Game.stats})
	if res != "":
		show_message(res, 2.0)
	elif Items.info(id).get("kind", "") in ["food", "drink"]:
		Audio.play_ui("eat" if Items.info(id)["kind"] == "food" else "drink", -4.0)
	refresh_inventory()

func _craft_selected() -> void:
	var sel := _recipes.get_selected_items()
	if sel.is_empty():
		return
	var r: Dictionary = Crafting.RECIPES[sel[0]]
	if Crafting.can_craft(r, Game.inventory, near_fire):
		Crafting.craft(r, Game.inventory)
		show_message("Готово: " + Items.name_of(r["out"]), 2.0)
	refresh_inventory()

func set_debug(t: String) -> void:
	debug.text = t
