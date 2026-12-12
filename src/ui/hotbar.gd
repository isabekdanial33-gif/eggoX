class_name Hotbar
extends Control
## Six quick slots at the bottom of the screen with the items' icons; the one in your hand is lit.
## Fades out when nothing changes for a while, so the picture stays clean.

const CELL := 54
var _cells: Array[Panel] = []
var _icons: Array[TextureRect] = []
var _counts: Array[Label] = []
var _name: Label
var _shown := 0.0
var _last_sel := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UITheme.get_theme()
	# anchors + explicit offsets: a plain `position` here put the bar off-screen (top-left)
	var w := Inventory.HOTBAR * (CELL + 6) - 6
	anchor_left = 0.5; anchor_right = 0.5; anchor_top = 1.0; anchor_bottom = 1.0
	offset_left = -w * 0.5; offset_right = w * 0.5
	offset_top = -CELL - 26; offset_bottom = -26
	for i in Inventory.HOTBAR:
		var p := Panel.new()
		p.position = Vector2(i * (CELL + 6), 0)
		p.size = Vector2(CELL, CELL)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(p)
		var ic := TextureRect.new()
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 4; ic.offset_top = 4; ic.offset_right = -4; ic.offset_bottom = -4
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(ic)
		var k := UITheme.label(str(i + 1), 11, UITheme.DIM, 600)
		k.position = Vector2(4, 1)
		p.add_child(k)
		var c := UITheme.label("", 12, UITheme.TEXT, 600)
		c.position = Vector2(CELL - 26, CELL - 18)
		c.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		c.add_theme_constant_override("outline_size", 4)
		p.add_child(c)
		_cells.append(p)
		_icons.append(ic)
		_counts.append(c)
	_name = UITheme.label("", 15, UITheme.TEXT, 500)
	_name.position = Vector2(0, -26)
	_name.size = Vector2(w, 22)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("outline_size", 5)
	add_child(_name)
	Game.inventory.changed.connect(refresh)
	Icons.icon_ready.connect(func(_id): refresh())
	refresh()

func refresh() -> void:
	var inv := Game.inventory
	for i in Inventory.HOTBAR:
		var id: String = inv.hotbar[i]
		_icons[i].texture = Icons.get_icon(id) if id != "" else null
		var n := inv.count(id) if id != "" else 0
		_counts[i].text = str(n) if n > 1 else ""
		var sel := i == inv.selected
		_cells[i].add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.LINE, 0.35) if sel else Color(0.02, 0.02, 0.02, 0.55),
			UITheme.LINE.lightened(0.3) if sel else Color(1, 1, 1, 0.08), 2 if sel else 1, 2, 3))
	var held := inv.held()
	if inv.selected != _last_sel or _name.text != Items.name_of(held):
		_shown = 3.0
	_last_sel = inv.selected
	_name.text = Items.name_of(held) if held != "" else ""

func _process(delta: float) -> void:
	_shown -= delta
	modulate.a = lerpf(modulate.a, 1.0 if _shown > 0.0 else 0.35, minf(1.0, delta * 4.0))
	_name.modulate.a = clampf(_shown, 0.0, 1.0)
