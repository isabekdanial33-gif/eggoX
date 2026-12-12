class_name StairFloor
extends Node3D
## One floor of the endless stairwell, built from code out of the template in Dims:
## floor landing (door, number, exit sign) -> flight A down -> mid landing -> flight B down -> next floor.
## Owns: static mesh (one surface per material), colliders, lamps, door, props, rats.

const D = preload("res://src/world/dims.gd")

var f := 0
var profile: FloorProfile
var lamps: Array[Lamp] = []
var door: Door
var rng := RandomNumberGenerator.new()
var _kit: Kit

static var _meshes: Dictionary = {}
var _probe: ReflectionProbe
var _probe_captured := false
var _probe_wait := 0.0
var _lm_meshes: Array[MeshInstance3D] = []
var _lamp_b := Vector4(-1, -1, -1, -1)
var _lamp_b2 := Vector4(-1, -1, -1, -1)
var _below: StairFloor
var _above: StairFloor

## Brightness of the 4 lamps baked into this storey: own landing + mid, landing + mid of the storey below.
func _update_lightmap() -> void:
	var b := Vector4(0, 0, 0, 0)
	if lamps.size() >= 2:
		b.x = lamps[0].brightness
		b.y = lamps[1].brightness
	if _below == null or not is_instance_valid(_below):
		_below = null
		var fs := get_parent() as FloorStreamer
		if fs:
			_below = fs.get_floor(f - 1)
	if _below and _below.lamps.size() >= 2:
		b.z = _below.lamps[0].brightness
		b.w = _below.lamps[1].brightness
	var b2 := Vector4(0, 0, 0, 0)
	if _above == null or not is_instance_valid(_above):
		_above = null
		var fs2 := get_parent() as FloorStreamer
		if fs2:
			_above = fs2.get_floor(f + 1)
	if _above and _above.lamps.size() >= 2:
		b2.x = _above.lamps[0].brightness
		b2.y = _above.lamps[1].brightness
	if b.is_equal_approx(_lamp_b) and b2.is_equal_approx(_lamp_b2):
		return
	_lamp_b = b
	_lamp_b2 = b2
	for m in _lm_meshes:
		if is_instance_valid(m):
			m.set_instance_shader_parameter("lamp_b", b)
			m.set_instance_shader_parameter("lamp_b2", b2)

## Reflections follow the storey's lamps: captured once when its lamps first burn steadily,
## then simply dimmed with them (blackouts, flicker) - no per-frame cubemap rendering.
func _process(delta: float) -> void:
	_update_lightmap()
	if _probe == null or lamps.is_empty():
		return
	var lit := 0.0
	for l in lamps:
		lit = maxf(lit, l.brightness)
	if not _probe_captured:
		if lit >= 0.99:
			_probe_wait += delta
			if _probe_wait > 0.25:
				_probe_captured = true
				_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
				_probe.set_deferred("update_mode", ReflectionProbe.UPDATE_ONCE)
		return
	_probe.intensity = lerpf(_probe.intensity, lit, minf(1.0, delta * 20.0))

func build(p: FloorProfile) -> void:
	profile = p
	f = p.f
	name = "Floor_%d" % f
	position = Vector3(0, f * D.FH, 0)
	rng.seed = p.seed_value + 7
	_kit = Kit.new()
	_template()
	_door_wall()
	_hall()
	_signs()
	_landing_special()
	_props()
	var mi := MeshInstance3D.new()
	mi.name = "Static"
	mi.mesh = _kit.build(Mats.table(p.wear))
	add_child(mi)
	_wall_rails()
	_colliders()
	_lamps()

# ------------------------------------------------------------------ structure
const TEMPLATE := preload("res://assets/models/floor_template.glb")
const PROP_DIR := "res://assets/models/props/"
static var _props_cache: Dictionary = {}

## Instance a Poly Haven model (CC0) from assets/models/ph/<id>/<id>.gltf with its own PBR materials.
func _ph(id: String, pos: Vector3, rot_y := 0.0, parent: Node = null) -> Node3D:
	var key := "ph:" + id
	if not _props_cache.has(key):
		_props_cache[key] = load("res://assets/models/ph/%s/%s.gltf" % [id, id])
	var n: Node3D = (_props_cache[key] as PackedScene).instantiate()
	n.position = pos
	n.rotation.y = rot_y
	(parent if parent else self).add_child(n)
	return n

## Instance a debris model from assets/models/props (tools/blender/props.py).
func _prop(model: String, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	if not _props_cache.has(model):
		_props_cache[model] = load(PROP_DIR + model + ".glb")
	var n: Node3D = (_props_cache[model] as PackedScene).instantiate()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var sm := m.mesh.surface_get_material(i)
			if sm:
				m.set_surface_override_material(i, Mats.get_mat(sm.resource_name, profile.wear, true, false))
	n.position = pos
	n.rotation = rot
	add_child(n)
	return n

## Visual geometry of the storey comes from the Blender template (tools/blender/floor_template.py).
## Node prefixes: S_ always, T_ finish (tiles, treads, skirting), R_ steel railing.
func _template() -> void:
	var t: Node3D = TEMPLATE.instantiate()
	t.name = "Template"
	add_child(t)
	var unfinished := profile.wear >= 4
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if unfinished and (m.name.begins_with("T_") or m.name.begins_with("R_")):
			m.queue_free()
			continue
		if m.name.begins_with("R_"):
			apply_template_mats(m, profile.wear, false)   # steel: real-time lamps + reflections
			continue
		apply_template_mats(m, profile.wear, true)
		m.layers = LM_LAYER
		_lm_meshes.append(m)
	# steel railings and wet tiles need something to reflect: one static probe per storey
	var rp := ReflectionProbe.new()
	rp.name = "Reflections"
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	rp.interior = true
	rp.box_projection = true
	rp.size = Vector3(D.W + 0.3, D.FH + 0.4, D.ZM1 + 0.3)
	rp.position = Vector3(D.W * 0.5, 0.0, D.ZM1 * 0.5)
	rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	rp.intensity = 0.0
	add_child(rp)
	_probe = rp

## Render layer of lightmapped storey geometry: ceiling lamps' real lights skip it (their light is baked).
const LM_LAYER := 2

static func apply_template_mats(m: MeshInstance3D, wear: int, lightmapped := false) -> void:
	for i in m.mesh.get_surface_count():
		var sm := m.mesh.surface_get_material(i)
		if sm == null:
			continue
		var key := sm.resource_name
		if key == "diffuser":
			continue
		m.set_surface_override_material(i, Mats.get_mat(key, wear, false, lightmapped and key != "steel"))

func _door_wall() -> void:
	var x1 := D.DOOR_X1
	var x0 := D.DOOR_X0
	var led := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.012, 0.006)
	led.mesh = bm
	var led_mat := Mats.emissive(Color(0.1, 0.35, 1.0), 6.0)
	led.material_override = led_mat
	led.position = Vector3(x1 + 0.18, 1.275, 0.028)
	add_child(led)
	door = Door.new()
	door.name = "Door"
	door.position = Vector3(x0, 0, -0.065)
	add_child(door)
	door.setup(profile.door_kind, f, led_mat)

func _hall() -> void:
	var k := _kit
	var z0 := -5.0
	var zw := -D.WT
	k.box("tile", Vector3(-1.2, -0.05, z0), Vector3(D.W + 1.2, 0, zw))
	k.box("hall", Vector3(-1.2, 3.0, z0), Vector3(D.W + 1.2, 3.05, zw))
	k.box("hall", Vector3(-1.3, 0, z0), Vector3(-1.2, 3.0, zw))
	k.box("hall", Vector3(D.W + 1.2, 0, z0), Vector3(D.W + 1.3, 3.0, zw))
	k.box("hall", Vector3(-1.3, 0, z0 - 0.1), Vector3(D.W + 1.3, 3.0, z0))
	if profile.door_kind == "intro" or profile.door_kind == "true_exit":
		# the real hall from the videos: green route line, plants, wooden slats, wall clock 17:11
		k.box("green_line", Vector3(0.75, 0.0, z0 + 0.2), Vector3(0.83, 0.003, zw))
		k.box("green_line", Vector3(0.75, 0.0, -2.6), Vector3(D.W + 1.1, 0.003, -2.52))
		var plants := ["potted_plant_01", "potted_plant_02", "potted_plant_04", "potted_plant_02"]
		for i in plants.size():
			_ph(plants[i], Vector3(-0.95 + i * 0.5, 0, -4.45 + (i % 2) * 0.2), rng.randf() * TAU)
		for j in 4:
			k.box("wood", Vector3(D.W + 0.2, 0.25 + j * 0.16, -4.6), Vector3(D.W + 1.15, 0.33 + j * 0.16, -2.9))
		k.cyl("black", Vector3(0.8, 2.6, -D.WT - 0.01), Vector3(0.8, 2.6, -D.WT - 0.05), 0.2, 20)
		var clock := Label3D.new()
		clock.text = "17:11"
		clock.font_size = 64
		clock.pixel_size = 0.0022
		clock.modulate = Color(0.9, 0.2, 0.15)
		clock.position = Vector3(0.8, 2.6, -D.WT - 0.06)
		clock.rotation.y = PI
		add_child(clock)
		var hl := OmniLight3D.new()
		hl.name = "HallLight"
		hl.light_color = Color(1.0, 0.92, 0.8)
		hl.light_energy = 1.4
		hl.omni_range = 9.0
		hl.light_cull_mask = 0xFFFFF & ~LM_LAYER   # lights the hall only, not the stairwell behind the wall
		hl.position = Vector3(1.2, 2.6, -2.6)
		add_child(hl)
		var panel := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.2, 0.02, 0.6)
		panel.mesh = pm
		panel.material_override = Mats.emissive(Color(1, 0.95, 0.85), 2.5)
		panel.position = Vector3(1.2, 2.99, -2.6)
		panel.name = "HallPanel"
		add_child(panel)

func _signs() -> void:
	var p := profile
	if p.number_text != "":
		var lab := Label3D.new()
		lab.text = p.number_text
		lab.font_size = 220
		lab.outline_size = 0
		lab.pixel_size = 0.0014
		lab.shaded = true
		lab.modulate = Color(0.92, 0.92, 0.88)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.position = Vector3(1.75, 2.7, 0.006)
		add_child(lab)
		var right := 1.75 + 0.17 * p.number_text.length() + 0.06
		_kit.box("plastic", Vector3(right, 2.62, 0.0), Vector3(right + 0.035, 2.93, 0.008))
		_kit.box("plastic", Vector3(right - 0.13, 2.9, 0.0), Vector3(right + 0.035, 2.93, 0.008))
	var ex := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.36, 0.17)
	ex.mesh = qm
	ex.material_override = Mats.get_mat("exit_sign")
	ex.position = Vector3(D.W - 0.0315, 1.9, 0.9)
	ex.rotation.y = -PI / 2
	if "mirrored_exit" in p.anomalies:
		ex.scale.x = -1.0
	add_child(ex)
	if "writing" in p.anomalies or "extra_writing" in p.anomalies or (p.story == "chase" and rng.randf() < 0.5):
		_writing(FloorProfile.WRITINGS[rng.randi() % FloorProfile.WRITINGS.size()], Vector3(D.W - 0.004, -D.HALF + 1.4, 5.6), -PI / 2)
	if "extra_writing" in p.anomalies:
		_writing(FloorProfile.WRITINGS[rng.randi() % FloorProfile.WRITINGS.size()], Vector3(1.4, -D.HALF + 1.6, D.ZM1 - 0.004), PI)

func _writing(t: String, pos: Vector3, rot_y: float, col := Color(0.12, 0.05, 0.04, 0.85)) -> void:
	var lab := Label3D.new()
	lab.text = t
	lab.font_size = 72
	lab.pixel_size = 0.003
	lab.shaded = true
	lab.modulate = col
	lab.outline_size = 0
	lab.position = pos
	lab.rotation = Vector3(0, rot_y, deg_to_rad(rng.randf_range(-4, 4)))
	add_child(lab)

# ------------------------------------------------------------------ props
## Walls things can stand against: [start (x,z), end (x,z), inward normal, floor y, landing 0/1].
## Door swing (x 0.3..1.3, z 0..1.05 on the floor landing) and the walking lines stay free.
const WALLS := [
	[Vector2(D.W, 0.15), Vector2(D.W, D.YL - 0.12), Vector2(-1, 0), 0.0, 0],
	[Vector2(1.55, 0.0), Vector2(D.W - 0.05, 0.0), Vector2(0, 1), 0.0, 0],
	[Vector2(0.0, 1.1), Vector2(0.0, D.YL - 0.08), Vector2(1, 0), 0.0, 0],
	[Vector2(0.1, D.ZM1), Vector2(D.W - 0.1, D.ZM1), Vector2(0, -1), -D.HALF, 1],
	[Vector2(0.0, D.ZM0 + 0.5), Vector2(0.0, D.ZM1 - 0.05), Vector2(1, 0), -D.HALF, 1],
	[Vector2(D.W, D.ZM0 + 0.5), Vector2(D.W, D.ZM1 - 0.05), Vector2(-1, 0), -D.HALF, 1],
]
const AREAS := [Rect2(0.02, 0.02, D.W - 0.04, D.YL - 0.04), Rect2(0.02, D.ZM0 + 0.02, D.W - 0.04, D.ZM1 - D.ZM0 - 0.04)]
var _occupied: Array[Rect2] = []
static var _model_sizes: Dictionary = {}
var _loot_i := 0

## A free place against a wall for a footprint `w` (along the wall) x `d` (away from it).
## Returns the transform (model +Z faces away from the wall) or one with origin.x = -99.
func _wall_slot(w: float, d: float, landing := -1, gap := 0.015, jitter := 0.0) -> Transform3D:
	var cand: Array[int] = []
	var weights: Array[float] = []
	var total := 0.0
	for i in WALLS.size():
		if landing >= 0 and WALLS[i][4] != landing:
			continue
		var L: float = (WALLS[i][0] as Vector2).distance_to(WALLS[i][1])
		if L >= w + 0.04:
			cand.append(i)
			weights.append(L)
			total += L
	if cand.is_empty():
		return Transform3D(Basis(), Vector3(-99, 0, 0))
	for _attempt in 28:
		var r := rng.randf() * total
		var wi := cand[0]
		for j in cand.size():
			r -= weights[j]
			if r <= 0.0:
				wi = cand[j]
				break
		var seg: Array = WALLS[wi]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var n: Vector2 = seg[2]
		var along := (b - a).normalized()
		var L := a.distance_to(b)
		var yaw_j := rng.randf_range(-jitter, jitter)
		# footprint grows a little when the thing is turned off the wall
		var ww := w * absf(cos(yaw_j)) + d * absf(sin(yaw_j))
		var dd := d * absf(cos(yaw_j)) + w * absf(sin(yaw_j))
		if L < ww + 0.04:
			continue
		var t := rng.randf_range(ww * 0.5 + 0.02, L - ww * 0.5 - 0.02)
		var c := a + along * t + n * (dd * 0.5 + gap)
		var ext := Vector2(absf(along.x) * ww + absf(n.x) * dd, absf(along.y) * ww + absf(n.y) * dd)
		var rect := Rect2(c - ext * 0.5, ext)
		if not (AREAS[seg[4]] as Rect2).encloses(rect):
			continue
		var free := true
		for o in _occupied:
			if o.grow(0.025).intersects(rect):
				free = false
				break
		if not free:
			continue
		_occupied.append(rect)
		return Transform3D(Basis(Vector3.UP, atan2(n.x, n.y) + yaw_j), Vector3(c.x, seg[3], c.y))
	return Transform3D(Basis(), Vector3(-99, 0, 0))

func _model_size(model: String, parts: Array = [], scale := 1.0) -> Vector3:
	var key := "%s|%s|%s" % [model, str(parts), scale]
	if not _model_sizes.has(key):
		var n := ItemModels.model_node(model, parts, scale)
		_model_sizes[key] = ItemModels.bounds(n).size if n else Vector3(0.3, 0.3, 0.3)
		if n:
			n.free()
	return _model_sizes[key]

## Level dressing: a real model (Poly Haven CC0 or our props) standing against a wall.
## The model's long side goes along the wall unless `face` (its front, +Z) must point into the room.
func _deco(model: String, landing := -1, parts: Array = [], scale := 1.0, jitter := 0.25, face := false) -> Node3D:
	var sz := _model_size(model, parts, scale)
	var turn := not face and sz.z > sz.x * 1.15
	var w := sz.z if turn else sz.x
	var d := sz.x if turn else sz.z
	var t := _wall_slot(w, d, landing, 0.015, jitter)
	if t.origin.x < -50:
		return null
	var n := ItemModels.model_node(model, parts, scale, Color.WHITE, profile.wear)
	if turn:
		t.basis = t.basis * Basis(Vector3.UP, PI / 2)
	n.transform = t
	n.set_meta("deco", true)
	add_child(n)
	return n

## A loot item lying on the floor near a wall (real model + physics, see WorldItem).
func _loot_item(id: String, landing := -1) -> WorldItem:
	_loot_i += 1
	var key := "i%d:%d:%d" % [Game.epoch, f, _loot_i]
	if Game.flags.get("taken", {}).has(key):
		return null
	var sz := ItemModels.size(id)
	var foot := maxf(sz.x, sz.z)
	var t := _wall_slot(foot, foot, landing, 0.03)
	if t.origin.x < -50:
		return null
	var w := WorldItem.make(id, 1)
	w.key = key
	w.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), t.origin + Vector3(0, 0.005, 0))
	add_child(w)
	w.sleeping = true
	return w

static func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match key:
		"butt":
			var c3 := CylinderMesh.new(); c3.top_radius = 0.004; c3.bottom_radius = 0.004; c3.height = 0.03; c3.radial_segments = 5
			m = c3
		"paper":
			var b := BoxMesh.new(); b.size = Vector3(0.08, 0.002, 0.1)
			m = b
		"note":
			var b3 := BoxMesh.new(); b3.size = Vector3(0.15, 0.003, 0.2)
			m = b3
	_meshes[key] = m
	return m

## A stack of paint cans against a wall.
func _bucket(stack: int, tipped := false, landing := -1) -> void:
	var t := _wall_slot(0.34, 0.34, landing, 0.02)
	if t.origin.x < -50:
		return
	var pos := t.origin
	if tipped:
		_prop("paint_can_dented" if rng.randf() < 0.5 else "paint_can_open", pos + Vector3(0, 0.155, 0), Vector3(PI / 2, rng.randf() * TAU, 0))
		return
	for i in stack:
		var model := "paint_can"
		if i == stack - 1 and rng.randf() < 0.25 + profile.wear * 0.15:
			model = "paint_can_open" if rng.randf() < 0.6 else "paint_can_dented"
		var p := pos + Vector3(rng.randf_range(-0.015, 0.015), i * 0.302, rng.randf_range(-0.015, 0.015))
		_prop(model, p, Vector3(rng.randf_range(-0.03, 0.03) * profile.wear, rng.randf() * TAU, 0))

func _scatter(key: String, mat: Material, count: int, area_min: Vector3, area_max: Vector3, y: float) -> void:
	if count <= 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh(key)
	mm.instance_count = count
	for i in count:
		var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(
			rng.randf_range(area_min.x, area_max.x), y, rng.randf_range(area_min.z, area_max.z)))
		if key == "butt":
			t.basis = t.basis * Basis(Vector3.RIGHT, PI / 2)
			t.origin.y += 0.004
		mm.set_instance_transform(i, t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

## Tile / plasterboard sheets leaning on a wall.
func _boards(landing := -1) -> void:
	var t := _wall_slot(0.66, 0.3, landing, 0.0)
	if t.origin.x < -50:
		return
	for i in rng.randi_range(2, 4):
		var chipped := rng.randf() < 0.2 + profile.wear * 0.15
		var bn := _prop("tile_board_chipped" if chipped else "tile_board", Vector3.ZERO)
		# the sheet's back leans on the wall: stand it at the wall line, foot pulled out by the lean
		var lean := 0.16 + 0.035 * i
		var n := t.basis.z
		bn.transform = Transform3D(t.basis * Basis(Vector3.RIGHT, lean), t.origin - n * 0.15 + n * (0.012 * i + 0.02))

const CONTAINERS := {
	"toolbox": ["ph:metal_toolbox", "ящик с инструментами", ["nails", "screwdriver", "duct_tape", "wire", "hammer", "pliers"]],
	"crate": ["ph:plastic_crate_01", "пластиковый ящик", []],
	"crate2": ["ph:plastic_crate_02", "пластиковый ящик", []],
	"box": ["ph:cardboard_box_01", "коробка", []],
	"cabinet": ["ph:medical_box", "аптечка на полу", ["bandage", "pills", "medkit"]],
	"wood_crate": ["ph:wooden_crate_01", "деревянный ящик", ["plank", "nails"]],
	"military": ["ph:old_military_crate", "армейский ящик", ["canned_beans", "battery", "condensed_milk"]],
	"suitcase": ["ph:vintage_suitcase", "чемодан", ["notepad", "cigarettes", "thermos"]],
	"trashbag": ["ph:trashbag", "мешок с мусором", ["empty_bottle", "rag", "croissant", "bread"]],
}
const CONTAINER_PARTS := {"military": ["old_military_crate_lid_a", "old_military_crate_loop_a", "old_military_crate_latch_a",
	"old_military_crate_cloth_a", "old_military_crate_a"], "suitcase": ["vintage_suitcase_01_*"]}

func _container(kind: String, zone: String) -> void:
	var def: Array = CONTAINERS[kind]
	var parts: Array = CONTAINER_PARTS.get(kind, [])
	var sz := _model_size(def[0], parts)
	var turn := sz.z > sz.x * 1.15
	var t := _wall_slot(sz.z if turn else sz.x, sz.x if turn else sz.z, -1, 0.02, 0.2)
	if t.origin.x < -50:
		return
	if turn:
		t.basis = t.basis * Basis(Vector3.UP, PI / 2)
	var lb := Props.LootBox.new()
	lb.label = def[1]
	lb.key = "c%d:%d:%d" % [Game.epoch, f, _loot_i]
	_loot_i += 1
	if Game.flags.get("broken", {}).has(lb.key):
		return
	lb.opened = Game.flags.get("taken", {}).has(lb.key)
	var own: Array = def[2]
	for j in rng.randi_range(1, 3):
		if rng.randf() < 0.85:
			lb.loot.append(own[rng.randi() % own.size()] if not own.is_empty() and rng.randf() < 0.6 else Items.roll(zone, rng))
	lb.breakable = kind in ["wood_crate", "military", "box", "trashbag"]
	lb.wooden = kind in ["wood_crate", "military"]
	lb.add_child(ItemModels.model_node(def[0], parts, 1.0, Color.WHITE, profile.wear))
	lb.add_box_shape(sz + Vector3(0.04, 0.04, 0.04), Vector3(0, sz.y * 0.5, 0))
	lb.transform = t
	add_child(lb)

func _props() -> void:
	var p := profile
	match p.story:
		"painters":
			for i in rng.randi_range(1, 3):
				_bucket(rng.randi_range(1, 3))
			_boards()
			if rng.randf() < 0.7:
				for i in rng.randi_range(1, 3):
					var t := _wall_slot(0.25, 0.25, -1, 0.02)
					if t.origin.x > -50:
						_prop("corner_strip", t.origin, Vector3(0, rng.randf() * TAU, 0))
			if rng.randf() < 0.5:
				var t2 := _wall_slot(0.36, 0.36, -1, 0.02)
				if t2.origin.x > -50:
					_prop("bucket_blue_cracked" if profile.wear >= 2 else "bucket_blue", t2.origin, Vector3(0, rng.randf() * TAU, 0))
			for m in ["ph:cement_bag", "ph:plastic_broom", "ph:dustpan", "ph:ladder_sectioned_01"]:
				if rng.randf() < 0.3:
					_deco(m)
			_scatter("paper", Mats.get_mat("plastic"), rng.randi_range(2, 6), Vector3(0.3, 0, 5.0), Vector3(2.5, 0, 6.3), -D.HALF + 0.002)
		"smokers":
			_bucket(1)
			_scatter("butt", Mats.get_mat("plastic"), rng.randi_range(10, 30), Vector3(0.3, 0, 5.0), Vector3(2.5, 0, 6.3), -D.HALF)
			_deco("ph:can_rusted")
			if rng.randf() < 0.6:
				_deco("ph:plastic_monobloc_chair_01", 1, [], 1.0, 0.5, true)
			for i in rng.randi_range(1, 3):
				_loot_item("empty_bottle", 1)
		"chase":
			for i in 2:
				_bucket(1, true)
			for i in 6:
				var z := D.YL + 0.3 + i * 0.5
				_kit.box("rust", Vector3(2.0 + rng.randf() * 0.4, -0.5 * (z - D.YL) + 0.001, z), Vector3(2.15 + rng.randf() * 0.4, -0.5 * (z - D.YL) + 0.004, z + 0.12))
		"camp":
			pass
		"clean":
			if rng.randf() < 0.4:
				var t3 := _wall_slot(0.45, 0.4, -1, 0.02)
				if t3.origin.x > -50:
					_prop("carton", t3.origin, Vector3(0, rng.randf_range(-0.4, 0.4), 0))
	# detail layer: dust/trash grows with wear
	_scatter("paper", Mats.get_mat("plastic", p.wear), p.wear * 2, Vector3(0.2, 0, 0.2), Vector3(2.6, 0, 1.4), 0.002)
	_scatter("butt", Mats.get_mat("plastic", p.wear), p.wear * 4, Vector3(0.2, 0, 0.2), Vector3(2.6, 0, 1.4), 0.0)
	# stray rats: more of them deeper down, some of them hungry
	if p.landing != "rat_nest" and rng.randf() < clampf(0.12 + p.depth * 0.012, 0.0, 0.7):
		for i in rng.randi_range(1, 2):
			var on_mid := rng.randf() < 0.6
			var area := Rect2(0.15, D.ZM0 + 0.1, D.W - 0.3, D.ZM1 - D.ZM0 - 0.25) if on_mid else Rect2(0.15, 0.15, D.W - 0.3, D.YL - 0.3)
			var rt := Props.Rat.new()
			add_child(rt)
			rt.setup(Vector3(rng.randf_range(area.position.x, area.end.x), -D.HALF if on_mid else 0.0, rng.randf_range(area.position.y, area.end.y)),
				p.seed_value + 50 + i, area, p.zone in ["D", "E"] and rng.randf() < 0.4)
	if "bucket_center" in p.anomalies:
		_bucket_at(Vector3(1.4, -D.HALF, 5.65), 3)
	if "jacket_on_rail" in p.anomalies:
		_jacket_mesh(self)
	# containers: what kind depends on depth
	var kinds: Array = {"A": ["box", "crate", "trashbag", "toolbox"], "B": ["toolbox", "crate", "crate2", "box", "wood_crate", "trashbag"],
		"C": ["wood_crate", "toolbox", "crate2", "cabinet", "trashbag"], "D": ["military", "suitcase", "wood_crate", "cabinet"],
		"E": ["military", "suitcase", "cabinet"]}[p.zone]
	for i in p.containers:
		_container(kinds[rng.randi() % kinds.size()], p.zone)
	for i in p.floor_pickups:
		_loot_item(Items.roll(p.zone, rng))
	if p.note_id >= 0:
		var t4 := _wall_slot(0.2, 0.2, -1, 0.03)
		if t4.origin.x > -50:
			var pk := _pickup("note", t4.origin + Vector3(0, 0.002, 0))
			pk.note_id = p.note_id

func _bucket_at(pos: Vector3, stack: int) -> void:
	for i in stack:
		_prop("paint_can", pos + Vector3(0, i * 0.302, 0), Vector3(0, rng.randf() * TAU, 0))

func _pickup(id: String, pos: Vector3) -> Props.Pickup:
	var pk := Props.Pickup.new()
	pk.setup(id, _mesh("note"), Mats.get_mat("plastic"), Vector3(0.15, 0.06, 0.2))
	pk.position = pos
	add_child(pk)
	return pk

func _jacket_mesh(parent: Node3D) -> Node3D:
	# a puffer jacket thrown over the landing handrail (cloth sim, tools/blender/jacket.py); origin = rail axis
	if not _props_cache.has("jacket_rail"):
		_props_cache["jacket_rail"] = load(PROP_DIR + "jacket_rail.glb")
	var n: Node3D = (_props_cache["jacket_rail"] as PackedScene).instantiate()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = Mats.get_mat("jacket")
	n.position = Vector3((D.XB1 + D.XA0) * 0.5, D.RAIL_H, D.YL - 0.12)
	parent.add_child(n)
	return n

func _landing_special() -> void:
	var p := profile
	var k := _kit
	var mid := Vector3(1.4, -D.HALF, 5.65)
	if p.door_kind == "intro" and not Game.flags.get("intro_done", false):
		var jk := Props.Pickup.new()
		jk.item = "jacket"
		jk.prompt = "Взять куртку"
		_jacket_mesh(jk)
		jk.add_box_shape(Vector3(0.7, 0.7, 0.3), Vector3((D.XB1 + D.XA0) * 0.5, D.RAIL_H - 0.25, D.YL - 0.12))
		add_child(jk)
	match p.landing:
		"leak":
			_occupied.append(Rect2(1.1, 5.3, 1.2, 0.9))
			var puddle := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.55; cm.bottom_radius = 0.55; cm.height = 0.004
			puddle.mesh = cm
			var wm := StandardMaterial3D.new()
			wm.albedo_color = Color(0.05, 0.06, 0.05, 0.85)
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.roughness = 0.02
			wm.metallic = 0.3
			puddle.material_override = wm
			puddle.position = mid + Vector3(0.3, 0.003, 0.1)
			puddle.scale = Vector3(1.0, 1.0, 0.7)
			add_child(puddle)
			k.box("rust", Vector3(1.6, D.FH - D.HALF - D.SLAB - 0.01, 5.6), Vector3(1.8, D.FH - D.HALF - D.SLAB, 5.95))
			var lk := Props.Leak.new()
			lk.add_box_shape(Vector3(1.0, 0.3, 0.8), Vector3(0, 0.15, 0))
			lk.position = mid + Vector3(0.3, 0, 0.1)
			add_child(lk)
		"rat_nest":
			_occupied.append(Rect2(1.95, 5.95, 0.7, 0.45))
			k.box("cloth", mid + Vector3(0.6, 0, 0.35), mid + Vector3(1.2, 0.12, 0.7))
			k.box("cardboard", mid + Vector3(0.75, 0.12, 0.4), mid + Vector3(1.1, 0.2, 0.65))
			for i in rng.randi_range(2, 4):
				var r := Props.Rat.new()
				add_child(r)
				r.setup(mid + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.4, 0.4)), p.seed_value + i,
					Rect2(0.15, D.ZM0 + 0.1, D.W - 0.3, D.ZM1 - D.ZM0 - 0.25), p.zone in ["D", "E"] and rng.randf() < 0.5)
		"camp":
			_occupied.append(Rect2(0.15, 5.7, 0.95, 0.7))
			_occupied.append(Rect2(1.6, 5.15, 0.8, 0.8))
			_deco("ph:pot_enamel_01", 1)
			_deco("ph:vintage_suitcase", 1, ["vintage_suitcase_02_*"])
			k.box("cloth", mid + Vector3(-1.2, 0, 0.1), mid + Vector3(-0.35, 0.08, 0.7))
			k.box("jacket", mid + Vector3(-1.15, 0.08, 0.15), mid + Vector3(-0.5, 0.14, 0.45))
			k.cyl("black", mid + Vector3(0.6, 0.0, -0.1), mid + Vector3(0.6, 0.004, -0.1), 0.35, 16)
			for i in rng.randi_range(2, 6):
				var tally := ""
				for j in rng.randi_range(3, 9):
					tally += "||||/ "
				_writing(tally, Vector3(0.004, -D.HALF + 0.6 + i * 0.18, 5.2 + rng.randf_range(-0.2, 0.6)), PI / 2, Color(0.7, 0.72, 0.62, 0.8))
			var sp := Props.SleepSpot.new()
			sp.add_box_shape(Vector3(0.9, 0.3, 0.7), Vector3(0, 0.15, 0))
			sp.position = mid + Vector3(-0.78, 0, 0.4)
			add_child(sp)
		"generator":
			_occupied.append(Rect2(1.85, 5.8, 0.95, 0.62))
			_occupied.append(Rect2(0.15, 5.7, 0.95, 0.7))
			var gen := ItemModels.model_node("ph:portable_generator", [], 1.0, Color.WHITE, p.wear)
			gen.position = Vector3(2.3, -D.HALF, 6.08)
			gen.rotation.y = PI + rng.randf_range(-0.1, 0.1)
			add_child(gen)
			var hum := AudioStreamPlayer3D.new()
			hum.stream = Audio.stream("lamp_hum_loop", true)
			hum.bus = "SFX"
			hum.volume_db = -4.0
			hum.unit_size = 2.0
			hum.position = Vector3(D.W - 0.2, -D.HALF + 1.0, 6.2)
			hum.autoplay = true
			add_child(hum)
			var sp2 := Props.SleepSpot.new()
			sp2.add_box_shape(Vector3(0.9, 0.3, 0.7), Vector3(0, 0.15, 0))
			sp2.position = mid + Vector3(-0.8, 0, 0.4)
			add_child(sp2)

func _wall_rails() -> void:
	# double wooden rails on the outer walls (W_rail_i in the template, baked); each can be broken off for firewood
	var defs := [
		[Vector3(D.W - 0.05, 0.88, D.YL - 0.3), Vector3(D.W - 0.05, -D.HALF + 0.88, D.ZM0 + 0.3)],
		[Vector3(D.W - 0.05, 0.68, D.YL - 0.3), Vector3(D.W - 0.05, -D.HALF + 0.68, D.ZM0 + 0.3)],
		[Vector3(0.05, -D.HALF + 0.88, D.ZM0 + 0.3), Vector3(0.05, -D.FH + 0.88, D.YL - 0.3)],
		[Vector3(0.05, -D.HALF + 0.68, D.ZM0 + 0.3), Vector3(0.05, -D.FH + 0.68, D.YL - 0.3)]]
	var tpl := get_node_or_null("Template")
	for i in defs.size():
		var key := "rail_%d_%d_%d" % [Game.epoch, f, i]
		var mesh: Node3D = tpl.find_child("W_rail_%d" % i, true, false) if tpl else null
		if Game.flags.get(key, false) or (profile.wear >= 4 and rng.randf() < 0.5):
			if mesh:
				for mi in mesh.find_children("*", "MeshInstance3D", true, false) + ([mesh] if mesh is MeshInstance3D else []):
					_lm_meshes.erase(mi)
				mesh.queue_free()
			continue
		var a: Vector3 = defs[i][0]
		var b: Vector3 = defs[i][1]
		var wr := Props.WallRail.new()
		wr.key = key
		wr.mesh_node = mesh
		wr.add_box_shape(Vector3(0.12, 0.12, a.distance_to(b)))
		wr.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
		add_child(wr)

# ------------------------------------------------------------------ collision
func _colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.set_meta("surface", "concrete" if profile.wear >= 4 else "tile")
	add_child(body)
	var add := func(size: Vector3, pos: Vector3, basis := Basis()) -> void:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.transform = Transform3D(basis, pos)
		body.add_child(cs)
	add.call(Vector3(D.W, 0.2, D.YL + D.WT + 0.05), Vector3(D.W * 0.5, -0.1, (D.YL - D.WT - 0.05) * 0.5))
	add.call(Vector3(D.W, 0.2, D.ZM1 - D.ZM0), Vector3(D.W * 0.5, -D.HALF - 0.1, (D.ZM0 + D.ZM1) * 0.5))
	var L := D.FLIGHT_LEN
	var run := D.TR * D.NST
	# ramp A: top surface follows the nosing line (YL,0) -> (ZM0,-HALF)
	var dA := Vector3(0, -D.HALF, run) / L
	var nA := Vector3(0, run, D.HALF) / L
	var cA := Vector3((D.XA0 + D.W) * 0.5, -D.HALF * 0.5, (D.YL + D.ZM0) * 0.5) - nA * 0.1
	add.call(Vector3(D.W - D.XA0, 0.2, L), cA, Basis(Vector3.RIGHT, nA, dA))
	var dB := Vector3(0, -D.HALF, -run) / L
	var nB := Vector3(0, run, -D.HALF) / L
	var cB := Vector3(D.XB1 * 0.5, -D.HALF * 1.5, (D.YL + D.ZM0) * 0.5) - nB * 0.1
	add.call(Vector3(D.XB1, 0.2, L), cB, Basis(Vector3.LEFT, nB, dB))
	# walls
	add.call(Vector3(D.WT, D.FH, D.ZM1 + 2 * D.WT), Vector3(-D.WT * 0.5, D.FH * 0.5, D.ZM1 * 0.5))
	add.call(Vector3(D.WT, D.FH, D.ZM1 + 2 * D.WT), Vector3(D.W + D.WT * 0.5, D.FH * 0.5, D.ZM1 * 0.5))
	add.call(Vector3(D.W, D.FH, D.WT), Vector3(D.W * 0.5, D.FH * 0.5, D.ZM1 + D.WT * 0.5))
	var x0 := D.DOOR_X0
	var x1 := D.DOOR_X1
	add.call(Vector3(x0 + D.WT, D.FH, D.WT), Vector3((x0 - D.WT) * 0.5, D.FH * 0.5, -D.WT * 0.5))
	add.call(Vector3(D.W + D.WT - x1, D.FH, D.WT), Vector3((x1 + D.W + D.WT) * 0.5, D.FH * 0.5, -D.WT * 0.5))
	add.call(Vector3(x1 - x0, D.FH - D.DOOR_H, D.WT), Vector3((x0 + x1) * 0.5, (D.DOOR_H + D.FH) * 0.5, -D.WT * 0.5))
	# stair well + railings: nobody walks into the gap
	var gz0 := D.YL - 0.14
	var gz1 := D.ZM0 + 0.14
	add.call(Vector3(D.XA0 - D.XB1 + 0.08, D.FH + 1.0, gz1 - gz0), Vector3((D.XA0 + D.XB1) * 0.5, (-D.FH + 1.0) * 0.5, (gz0 + gz1) * 0.5))
	# hall behind the door
	add.call(Vector3(D.W + 2.4, 0.1, 5.0 - D.WT), Vector3(D.W * 0.5, -0.05, (-5.0 - D.WT) * 0.5))
	add.call(Vector3(0.1, 3.0, 5.0), Vector3(-1.25, 1.5, -2.5))
	add.call(Vector3(0.1, 3.0, 5.0), Vector3(D.W + 1.25, 1.5, -2.5))
	add.call(Vector3(D.W + 2.6, 3.0, 0.1), Vector3(D.W * 0.5, 1.5, -5.05))

# ------------------------------------------------------------------ lamps
func _lamps() -> void:
	var p := profile
	var red := "red_lamp" in p.anomalies
	var pos := [Vector3(1.4, D.FH - D.SLAB, 0.8), Vector3(1.4, D.FH - D.HALF - D.SLAB, 5.65)]
	for i in 2:
		var l := Lamp.new()
		l.name = "Lamp%d" % i
		l.position = pos[i]
		add_child(l)
		l.setup(p.seed_value + 100 + i, p.lamp_dead[i], p.lamp_faulty[i], red and i == 1)
		l.floor_y = 0.0 if i == 0 else -D.HALF
		l.stable = p.landing == "generator"
		lamps.append(l)
