class_name InventoryScreen
extends Control
## The backpack: a grid of real item icons, details of the chosen thing, quick slots, crafting,
## collected notes and how the body feels. Mouse: click = choose, double click = use,
## right click = drop. Keys 1-6 over an item put it into that quick slot.

signal place_fire

const COLS := 6
const CELL := 86

var near_fire := false
var _page := 0
var _tab_btns: Array[Button] = []
var _pages: Array[Control] = []
var _grid: GridContainer
var _cells: Array[Button] = []
var _cell_ids: Array[String] = []
var _hot_cells: Array[Button] = []
var _sel := ""
var _hover := ""
var _big: TextureRect
var _name: Label
var _kind: Label
var _desc: Label
var _extra: Label
var _btn_use: Button
var _btn_hold: Button
var _btn_drop: Button
var _status: Label
var _cap: Label
var _craft_box: VBoxContainer
var _notes_box: VBoxContainer
var _note_text: Label

func _ready() -> void:
	# set_anchors_preset() alone keeps the old zero rect once in the tree: the screen stayed 0x0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	# centred by a container: a plain `position` on a centre-anchored panel pushed it off-screen
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1140, 650)
	center.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	panel.add_child(root)
	# header: tabs + capacity
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	root.add_child(head)
	for i in 3:
		var b := Button.new()
		b.text = ["Рюкзак", "Смастерить", "Записки"][i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(150, 40)
		b.pressed.connect(_show_page.bind(i))
		head.add_child(b)
		_tab_btns.append(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_cap = UITheme.label("", 15, UITheme.DIM)
	head.add_child(_cap)
	var hint := UITheme.label("   Tab — закрыть", 15, UITheme.DIM)
	head.add_child(hint)
	var line := ColorRect.new()
	line.color = Color(UITheme.LINE, 0.4)
	line.custom_minimum_size = Vector2(0, 1)
	root.add_child(line)
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(pages)
	_pages = [_build_items(), _build_craft(), _build_notes()]
	for p in _pages:
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		pages.add_child(p)
	Icons.icon_ready.connect(func(_id): if visible: refresh())
	_show_page(0)

# ------------------------------------------------------------------ page: items
func _build_items() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	left.add_child(_grid)
	for i in Inventory.SLOTS:
		var c := _cell(CELL)
		var idx := i
		c.pressed.connect(func(): _on_cell(idx))
		c.gui_input.connect(func(ev): _cell_input(ev, idx))
		c.mouse_entered.connect(func(): _hover = _cell_ids[idx] if idx < _cell_ids.size() else "")
		c.mouse_exited.connect(func(): _hover = "")
		_grid.add_child(c)
		_cells.append(c)
	left.add_child(UITheme.label("Быстрые слоты (1–6, колесо мыши). Наведи на вещь и нажми цифру.", 14, UITheme.DIM))
	var hot := HBoxContainer.new()
	hot.add_theme_constant_override("separation", 6)
	left.add_child(hot)
	for i in Inventory.HOTBAR:
		var c := _cell(64)
		var si := i
		c.pressed.connect(func(): _on_hot(si))
		hot.add_child(c)
		_hot_cells.append(c)
	# right: details + body state
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	h.add_child(right)
	_big = TextureRect.new()
	_big.custom_minimum_size = Vector2(0, 190)
	_big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	right.add_child(_big)
	_name = UITheme.label("", 26, UITheme.TEXT, 600)
	right.add_child(_name)
	_kind = UITheme.label("", 14, UITheme.LINE.lightened(0.3))
	right.add_child(_kind)
	_desc = UITheme.label("", 16, UITheme.TEXT)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(380, 0)
	right.add_child(_desc)
	_extra = UITheme.label("", 15, UITheme.DIM)
	_extra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_extra)
	var bb := HBoxContainer.new()
	bb.add_theme_constant_override("separation", 8)
	right.add_child(bb)
	_btn_use = Button.new(); _btn_use.text = "Использовать"; _btn_use.pressed.connect(_use_sel); bb.add_child(_btn_use)
	_btn_hold = Button.new(); _btn_hold.text = "Взять в руку"; _btn_hold.pressed.connect(_hold_sel); bb.add_child(_btn_hold)
	_btn_drop = Button.new(); _btn_drop.text = "Выбросить"; _btn_drop.pressed.connect(_drop_sel); bb.add_child(_btn_drop)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sp)
	var sep := ColorRect.new()
	sep.color = Color(UITheme.LINE, 0.3)
	sep.custom_minimum_size = Vector2(0, 1)
	right.add_child(sep)
	_status = UITheme.label("", 15, UITheme.TEXT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	return h

func _cell(sz: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", UITheme.box(UITheme.SLOT, Color(1, 1, 1, 0.06), 1, 4))
	b.add_theme_stylebox_override("hover", UITheme.box(UITheme.SLOT.lightened(0.06), Color(UITheme.LINE, 0.9), 1, 4))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(UITheme.LINE, 0.3), UITheme.LINE.lightened(0.2), 2, 4))
	b.add_theme_stylebox_override("hover_pressed", UITheme.box(Color(UITheme.LINE, 0.36), UITheme.LINE.lightened(0.3), 2, 4))
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.offset_left = 5; ic.offset_top = 5; ic.offset_right = -5; ic.offset_bottom = -5
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	var n := UITheme.label("", 14, UITheme.TEXT, 600)
	n.name = "Count"
	n.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	n.offset_left = -40; n.offset_top = -22; n.offset_right = -6; n.offset_bottom = -2
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	n.add_theme_constant_override("outline_size", 4)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(n)
	var k := UITheme.label("", 12, UITheme.LINE.lightened(0.35), 600)
	k.name = "Key"
	k.position = Vector2(6, 2)
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(k)
	var nm := UITheme.label("", 11, UITheme.DIM)
	nm.name = "Name"
	nm.set_anchors_preset(Control.PRESET_TOP_WIDE)
	nm.offset_left = 4; nm.offset_right = -4; nm.offset_top = 3
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nm.clip_text = true
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(nm)
	return b

func _fill(c: Button, id: String, count: int, key := "") -> void:
	var ic := c.get_node("Icon") as TextureRect
	ic.texture = Icons.get_icon(id) if id != "" else null
	(c.get_node("Count") as Label).text = ("×%d" % count) if count > 1 else ""
	(c.get_node("Key") as Label).text = key
	(c.get_node("Name") as Label).text = Items.name_of(id) if id != "" and ic.texture == null else ""
	c.tooltip_text = Items.name_of(id) if id != "" else ""
	c.disabled = id == ""

# ------------------------------------------------------------------ page: crafting
func _build_craft() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_craft_box = VBoxContainer.new()
	_craft_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_box.add_theme_constant_override("separation", 8)
	sc.add_child(_craft_box)
	return sc

func _refresh_craft() -> void:
	for c in _craft_box.get_children():
		c.queue_free()
	var inv := Game.inventory
	for r in Crafting.RECIPES:
		var ok := Crafting.can_craft(r, inv, near_fire)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG2 if ok else Color(UITheme.BG2, 0.5), Color(UITheme.LINE, 0.5 if ok else 0.12), 1, 10))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)
		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture = Icons.get_icon(r["out"])
		h.add_child(ic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var title := String(r["label"])
		if int(r.get("n", 1)) > 1:
			title += "  ×%d" % int(r["n"])
		v.add_child(UITheme.label(title, 18, UITheme.TEXT if ok else UITheme.DIM, 560))
		var ing := HBoxContainer.new()
		ing.add_theme_constant_override("separation", 10)
		v.add_child(ing)
		for id in r["in"]:
			var need: int = r["in"][id]
			var have := inv.count(id)
			var mini := TextureRect.new()
			mini.custom_minimum_size = Vector2(26, 26)
			mini.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mini.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			mini.texture = Icons.get_icon(id)
			ing.add_child(mini)
			ing.add_child(UITheme.label("%s %d/%d" % [Items.name_of(id), mini(have, need), need], 14, UITheme.GOOD if have >= need else UITheme.WARN))
		var req: Array = []
		if r.get("near", "") == "fire":
			req.append(["у костра", near_fire])
		if r.has("tool"):
			req.append(["нужно: " + {"saw": "ножовка", "hammer": "молоток", "cut": "нож", "pry": "лом"}.get(r["tool"], r["tool"]), Items.tool_with(r["tool"], inv) != ""])
		for q in req:
			ing.add_child(UITheme.label("· " + q[0], 14, UITheme.GOOD if q[1] else UITheme.WARN))
		var b := Button.new()
		b.text = "Сделать"
		b.disabled = not ok
		b.custom_minimum_size = Vector2(130, 44)
		b.pressed.connect(func():
			Crafting.craft(r, Game.inventory)
			Audio.play_ui("pickup", -6.0)
			Game.notify("Готово: " + Items.name_of(r["out"]))
			refresh())
		h.add_child(b)
		_craft_box.add_child(row)
	var fire := Button.new()
	fire.text = "Поставить костёр здесь"
	fire.disabled = not inv.has("campfire_kit")
	fire.pressed.connect(func(): place_fire.emit())
	_craft_box.add_child(fire)

# ------------------------------------------------------------------ page: notes
func _build_notes() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(300, 0)
	h.add_child(sc)
	_notes_box = VBoxContainer.new()
	sc.add_child(_notes_box)
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(0.82, 0.8, 0.72, 0.95), Color(0, 0, 0, 0), 0, 28, 1))
	h.add_child(pc)
	_note_text = UITheme.label("", 19, Color(0.12, 0.11, 0.1))
	_note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc.add_child(_note_text)
	return h

func _refresh_notes() -> void:
	for c in _notes_box.get_children():
		c.queue_free()
	var notes: Array = Game.inventory.notes
	if notes.is_empty():
		_note_text.text = "Записок пока нет.\n\nИх оставили те, кто был здесь раньше. Ищи на площадках, в лагерях и чемоданах."
	for i in notes.size():
		var b := Button.new()
		b.text = "Записка %d" % (i + 1)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var nid: int = notes[i]
		b.pressed.connect(func(): _note_text.text = Notes.text(nid))
		_notes_box.add_child(b)
	_notes_box.add_child(UITheme.label("\nНайдено %d из %d" % [notes.size(), Game.NOTES_TOTAL], 14, UITheme.DIM))
	if not notes.is_empty() and _note_text.text == "":
		_note_text.text = Notes.text(notes[notes.size() - 1])

# ------------------------------------------------------------------ logic
func open(fire: bool) -> void:
	near_fire = fire
	Icons.warm_up()
	visible = true
	refresh()

func _show_page(i: int) -> void:
	_page = i
	for j in _pages.size():
		_pages[j].visible = j == i
		_tab_btns[j].set_pressed_no_signal(j == i)
	refresh()

func refresh() -> void:
	if _grid == null:
		return
	var inv := Game.inventory
	_cell_ids.clear()
	var ids: Array = inv.items.keys()
	ids.sort_custom(func(a, b): return _order(a) < _order(b))
	for id in ids:
		var n: int = inv.items[id]
		var st := maxi(1, Items.stack_of(id))
		while n > 0:
			_cell_ids.append(id)
			n -= st
	var counts := {}
	for i in _cells.size():
		var id := _cell_ids[i] if i < _cell_ids.size() else ""
		var n := 0
		if id != "":
			var left: int = inv.items[id] - counts.get(id, 0)
			n = mini(left, maxi(1, Items.stack_of(id)))
			counts[id] = counts.get(id, 0) + n
		var key := ""
		var hs: int = inv.hotbar.find(id) if id != "" else -1
		if hs >= 0:
			key = str(hs + 1)
		_fill(_cells[i], id, n, key)
		_cells[i].set_pressed_no_signal(id != "" and id == _sel)
	for i in Inventory.HOTBAR:
		var hid: String = inv.hotbar[i]
		_fill(_hot_cells[i], hid, inv.count(hid) if hid != "" else 0, str(i + 1))
		_hot_cells[i].disabled = false
		_hot_cells[i].set_pressed_no_signal(i == inv.selected)
	_cap.text = "Места: %d / %d" % [inv.used_slots(), Inventory.SLOTS]
	if _sel != "" and not inv.has(_sel):
		_sel = ""
	_details()
	_status.text = _status_words()
	if _page == 1:
		_refresh_craft()
	elif _page == 2:
		_refresh_notes()

func _order(id: String) -> String:
	var k: String = Items.info(id).get("kind", "")
	var order := ["weapon", "light", "tool", "food", "drink", "medical", "material", "placeable", "wear", "lore", "junk"]
	return "%02d%s" % [order.find(k), Items.name_of(id)]

func _details() -> void:
	var id := _sel
	var has := id != ""
	_btn_use.disabled = not has
	_btn_hold.disabled = not has
	_btn_drop.disabled = not has or id == "jacket"
	if not has:
		_big.texture = null
		_name.text = "Рюкзак"
		_kind.text = ""
		_desc.text = "Выбери вещь. Двойной щелчок — использовать, правый — выбросить."
		_extra.text = ""
		return
	var it := Items.info(id)
	_big.texture = Icons.get_icon(id)
	_name.text = Items.name_of(id)
	_kind.text = Items.KIND_NAME.get(it.get("kind", ""), "").to_upper()
	_desc.text = String(it.get("desc", ""))
	var ex: Array = []
	if it.has("dmg"):
		ex.append("Урон %d · удар раз в %.1f с · дальность %.1f м" % [it["dmg"], it["rate"], it["reach"]])
	if it.has("hunger") and int(it["hunger"]) > 0:
		ex.append("Утоляет голод")
	if it.has("thirst") and int(it["thirst"]) > 0:
		ex.append("Утоляет жажду")
	if it.has("health"):
		ex.append("Лечит")
	var fuel := Inventory.fuel_of(id)
	var ch: float = Game.inventory.charges.get(fuel, -1.0)
	if it.get("kind", "") == "light" and ch >= 0.0:
		ex.append("Топливо: " + _fuel_words(ch))
	if it.has("uses"):
		ex.append("Осталось: %d раз(а)" % ceili(Game.inventory.charges.get(id, float(it["uses"]))))
	_extra.text = "\n".join(ex)
	match it.get("kind", ""):
		"food": _btn_use.text = "Съесть"
		"drink": _btn_use.text = "Выпить"
		"medical": _btn_use.text = "Применить"
		"light": _btn_use.text = "Светить"
		"placeable": _btn_use.text = "Поставить"
		"lore": _btn_use.text = "Читать"
		_: _btn_use.text = "Использовать"

func _on_cell(i: int) -> void:
	_sel = _cell_ids[i] if i < _cell_ids.size() else ""
	refresh()

func _cell_input(ev: InputEvent, i: int) -> void:
	var id := _cell_ids[i] if i < _cell_ids.size() else ""
	if id == "" or not ev is InputEventMouseButton or not ev.pressed:
		return
	var mb := ev as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
		_sel = id
		_use_sel()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_sel = id
		_drop_sel()

func _on_hot(i: int) -> void:
	if _sel != "":
		Game.inventory.set_hotbar(i, _sel)
	Game.inventory.selected = i
	Game.inventory.changed.emit()
	refresh()

func _input(event: InputEvent) -> void:
	if not visible or _page != 0:
		return
	for i in Inventory.HOTBAR:
		if event.is_action_pressed("hot_%d" % (i + 1)):
			var id := _hover if _hover != "" else _sel
			if id != "":
				Game.inventory.set_hotbar(i, id)
				Audio.play_ui("pickup", -14.0)
				refresh()
			get_viewport().set_input_as_handled()
			return

func _use_sel() -> void:
	var id := _sel
	if id == "":
		return
	var it := Items.info(id)
	match it.get("kind", ""):
		"weapon", "tool", "wear", "junk", "material":
			_hold_sel()
			return
		"placeable":
			if id == "campfire_kit":
				place_fire.emit()
			else:
				_drop_sel()
			return
		"light":
			Game.inventory.light_item = id
			Game.inventory.light_on = true
			Game.inventory.changed.emit()
			refresh()
			return
	var res := Game.inventory.use(id, {"stats": Game.stats})
	if res != "" and res != "note":
		Game.notify(res, 2.0)
	elif it.get("kind", "") in ["food", "drink", "medical"]:
		Audio.play_ui("drink" if it["kind"] == "drink" else "eat", -4.0)
	refresh()

func _hold_sel() -> void:
	if _sel == "":
		return
	var inv := Game.inventory
	var slot := inv.hotbar.find(_sel)
	if slot < 0:
		slot = inv.selected
		inv.set_hotbar(slot, _sel)
	inv.selected = slot
	inv.changed.emit()
	refresh()

func _drop_sel() -> void:
	var id := _sel
	if id == "" or id == "jacket":
		return
	var pl := get_tree().get_first_node_in_group("player")
	if pl and pl.get("hands"):
		pl.hands.drop_item(id, 0.0)
	refresh()

func _fuel_words(m: float) -> String:
	if m <= 0.0: return "пусто"
	if m < 30.0: return "почти кончилось"
	if m < 120.0: return "немного"
	return "хватит надолго"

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
		w.call(s.health, "Цел", "Болит", "Еле держусь"),
	]
	if s.sickness:
		lines.append("Тошнит")
	return "   ·   ".join(lines) + "\nЗдесь уже %d дн. · этаж %d" % [Game.clock.day(), Game.current_floor]
