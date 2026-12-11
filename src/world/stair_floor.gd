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
var _used_spots: Array[int] = []

const LAND_SPOTS := [Vector3(2.5, 0, 0.35), Vector3(2.55, 0, 1.15), Vector3(0.12, 0, 1.3)]
const MID_SPOTS := [Vector3(0.35, -1.65, 6.1), Vector3(2.45, -1.65, 6.1), Vector3(1.4, -1.65, 6.2),
	Vector3(2.6, -1.65, 5.25), Vector3(0.22, -1.65, 5.3)]

static var _meshes: Dictionary = {}

func build(p: FloorProfile) -> void:
	profile = p
	f = p.f
	name = "Floor_%d" % f
	position = Vector3(0, f * D.FH, 0)
	rng.seed = p.seed_value + 7
	_kit = Kit.new()
	_structure()
	_railings()
	_door_wall()
	_hall()
	_signs()
	_props()
	_landing_special()
	var mi := MeshInstance3D.new()
	mi.name = "Static"
	mi.mesh = _kit.build(Mats.table(p.wear))
	add_child(mi)
	_wall_rails()
	_colliders()
	_lamps()

# ------------------------------------------------------------------ structure
func _structure() -> void:
	var k := _kit
	# floor landing + mid landing slabs
	k.box("ceiling", Vector3(0, -D.SLAB, 0), Vector3(D.W, -0.02, D.YL))
	k.box("tile", Vector3(0, -0.02, -D.WT), Vector3(D.W, 0, D.YL))
	k.box("ceiling", Vector3(0, -D.HALF - D.SLAB, D.ZM0), Vector3(D.W, -D.HALF - 0.02, D.ZM1))
	k.box("tile", Vector3(0, -D.HALF - 0.02, D.ZM0), Vector3(D.W, -D.HALF, D.ZM1))
	# flight A (x XA0..W) down along +z
	for i in D.NST - 1:
		var z0 := D.YL + D.TR * i
		var top := -D.RI * (i + 1)
		k.prism_x("step", D.XA0, D.W, [Vector2(z0, top), Vector2(z0 + D.TR, top), Vector2(z0 + D.TR, top - 0.40), Vector2(z0, top - 0.25)])
	k.prism_x("ceiling", D.XA0, D.W, [Vector2(D.YL, -0.17), Vector2(D.YL, -0.42), Vector2(D.ZM0, -D.HALF - 0.42), Vector2(D.ZM0, -D.HALF - 0.17)])
	# flight B (x 0..XB1) down along -z
	for i in D.NST - 1:
		var z1 := D.ZM0 - D.TR * i
		var top := -D.HALF - D.RI * (i + 1)
		k.prism_x("step", 0.0, D.XB1, [Vector2(z1 - D.TR, top), Vector2(z1, top), Vector2(z1, top - 0.25), Vector2(z1 - D.TR, top - 0.40)])
	k.prism_x("ceiling", 0.0, D.XB1, [Vector2(D.YL, -D.FH - 0.17), Vector2(D.YL, -D.FH - 0.42), Vector2(D.ZM0, -D.HALF - 0.42), Vector2(D.ZM0, -D.HALF - 0.17)])
	# side + back walls for y 0..FH
	k.box("wall", Vector3(-D.WT, 0, -D.WT), Vector3(0, D.FH, D.ZM1 + D.WT))
	k.box("wall", Vector3(D.W, 0, -D.WT), Vector3(D.W + D.WT, D.FH, D.ZM1 + D.WT))
	k.box("wall", Vector3(0, 0, D.ZM1), Vector3(D.W, D.FH, D.ZM1 + D.WT))
	# ceiling details: smoke detector, cable channel over landing
	k.cyl("plastic", Vector3(0.6, D.FH - D.SLAB - 0.04, 0.6), Vector3(0.6, D.FH - D.SLAB, 0.6), 0.055, 14)
	k.box("plastic", Vector3(0.0, D.FH - D.SLAB - 0.03, 0.0), Vector3(0.035, D.FH - D.SLAB, D.YL))
	k.box("plastic", Vector3(0.0, 0.0, 0.0), Vector3(0.012, 2.3, 0.03))   # vertical cable channel
	# plinth strips (wear shows)
	if profile.wear < 4:
		k.box("tile", Vector3(0.0, 0.0, 0.0), Vector3(0.012, 0.08, D.YL))
		k.box("tile", Vector3(D.W - 0.012, 0.0, 0.0), Vector3(D.W, 0.08, D.YL))
		k.box("tile", Vector3(0.0, -D.HALF, D.ZM1 - 0.012), Vector3(D.W, -D.HALF + 0.08, D.ZM1))

func _railings() -> void:
	var k := _kit
	var h := D.RAIL_H
	var miss: float = [0.0, 0.0, 0.05, 0.3, 0.6][profile.wear]
	_rail_run(Vector3(D.XA0 + 0.04, -0.075, D.YL + 0.15), Vector3(D.XA0 + 0.04, -D.HALF + 0.075, D.ZM0 - 0.15), miss)
	_rail_run(Vector3(D.XB1 - 0.04, -D.HALF - 0.075, D.ZM0 - 0.15), Vector3(D.XB1 - 0.04, -D.FH + 0.075, D.YL + 0.15), miss)
	# turn around the well end at the mid landing
	var xa := D.XB1 - 0.04
	var xb := D.XA0 + 0.04
	var zz := D.ZM0 + 0.12
	var ym := -D.HALF
	k.cyl("steel", Vector3(xa, ym - 0.075 + h, D.ZM0 - 0.15), Vector3(xa, ym + h, zz), 0.024, 10)
	k.cyl("steel", Vector3(xb, ym + 0.075 + h, D.ZM0 - 0.15), Vector3(xb, ym + h, zz), 0.024, 10)
	k.cyl("steel", Vector3(xa, ym + h, zz), Vector3(xb, ym + h, zz), 0.024, 10)
	for px in [xa, xb]:
		k.cyl("steel", Vector3(px, ym, zz), Vector3(px, ym + h, zz), 0.02, 8)
	for hh in [0.18, 0.36, 0.54, 0.72]:
		k.cyl("steel", Vector3(xa, ym + hh, zz), Vector3(xb, ym + hh, zz), 0.008, 6)
	# turn at the floor landing (joins flight A of this floor with flight B arriving from above)
	zz = D.YL - 0.12
	k.cyl("steel", Vector3(xb, -0.075 + h, D.YL + 0.15), Vector3(xb, h, zz), 0.024, 10)
	k.cyl("steel", Vector3(xa, 0.075 + h, D.YL + 0.15), Vector3(xa, h, zz), 0.024, 10)
	k.cyl("steel", Vector3(xa, h, zz), Vector3(xb, h, zz), 0.024, 10)
	for px in [xa, xb]:
		k.cyl("steel", Vector3(px, 0, zz), Vector3(px, h, zz), 0.02, 8)

func _rail_run(a: Vector3, b: Vector3, miss: float) -> void:
	var h := D.RAIL_H
	for i in 4:
		var t := i / 3.0
		var p := a.lerp(b, t)
		_kit.cyl("steel", p, p + Vector3(0, h, 0), 0.02, 8)
	_kit.cyl("steel", a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.024, 10)
	for hh in [0.18, 0.36, 0.54, 0.72]:
		if rng.randf() >= miss:
			_kit.cyl("steel", a + Vector3(0, hh, 0), b + Vector3(0, hh, 0), 0.008, 6)

func _door_wall() -> void:
	var k := _kit
	var x0 := D.DOOR_X0
	var x1 := D.DOOR_X1
	k.box("wall", Vector3(-D.WT, 0, -D.WT), Vector3(x0 - 0.06, 2.25, 0))
	k.box("wall", Vector3(x1 + 0.06, 0, -D.WT), Vector3(D.W + D.WT, 2.25, 0))
	k.box("wall", Vector3(x0 - 0.06, D.DOOR_H + 0.06, -D.WT), Vector3(x1 + 0.06, 2.25, 0))
	k.box("black", Vector3(-D.WT, 2.25, -D.WT), Vector3(D.W + D.WT, D.FH, 0.003))
	# frame
	k.box("black", Vector3(x0 - 0.06, 0, -D.WT - 0.01), Vector3(x0, D.DOOR_H + 0.06, 0.01))
	k.box("black", Vector3(x1, 0, -D.WT - 0.01), Vector3(x1 + 0.06, D.DOOR_H + 0.06, 0.01))
	k.box("black", Vector3(x0, D.DOOR_H, -D.WT - 0.01), Vector3(x1, D.DOOR_H + 0.06, 0.01))
	# card reader
	k.box("black", Vector3(x1 + 0.14, 1.15, 0.0), Vector3(x1 + 0.22, 1.3, 0.025))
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
		for i in 3:
			var px := -0.9 + i * 0.45
			k.cyl("rust", Vector3(px, 0, -4.4), Vector3(px, 0.42, -4.4), 0.17, 14)
			var leaves := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.32; sm.height = 0.7
			leaves.mesh = sm
			leaves.material_override = Mats.emissive(Color(0.08, 0.22, 0.08), 0.0)
			leaves.position = Vector3(px, 0.85 + 0.1 * i, -4.4)
			add_child(leaves)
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
	qm.size = Vector2(0.34, 0.17)
	ex.mesh = qm
	ex.material_override = Mats.get_mat("exit_sign")
	ex.position = Vector3(D.W - 0.006, 1.9, 0.9)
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
func _spot() -> Vector3:
	var all := LAND_SPOTS + MID_SPOTS
	for _i in 12:
		var i := rng.randi() % all.size()
		if not i in _used_spots:
			_used_spots.append(i)
			return all[i]
	return Vector3(-99, 0, 0)

static func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match key:
		"bucket":
			var c := CylinderMesh.new(); c.top_radius = 0.15; c.bottom_radius = 0.14; c.height = 0.3; c.radial_segments = 28
			m = c
		"lid":
			var c2 := CylinderMesh.new(); c2.top_radius = 0.156; c2.bottom_radius = 0.156; c2.height = 0.025; c2.radial_segments = 28
			m = c2
		"butt":
			var c3 := CylinderMesh.new(); c3.top_radius = 0.004; c3.bottom_radius = 0.004; c3.height = 0.03; c3.radial_segments = 5
			m = c3
		"paper":
			var b := BoxMesh.new(); b.size = Vector3(0.08, 0.002, 0.1)
			m = b
		"bottle":
			var c4 := CylinderMesh.new(); c4.top_radius = 0.035; c4.bottom_radius = 0.035; c4.height = 0.26; c4.radial_segments = 10
			m = c4
		"item":
			var b2 := BoxMesh.new(); b2.size = Vector3(0.14, 0.06, 0.1)
			m = b2
		"note":
			var b3 := BoxMesh.new(); b3.size = Vector3(0.15, 0.003, 0.2)
			m = b3
	_meshes[key] = m
	return m

func _bucket(pos: Vector3, stack: int, tipped := false) -> void:
	if pos.x < -50:
		return
	for i in stack:
		var b := MeshInstance3D.new()
		b.mesh = _mesh("bucket")
		b.material_override = Mats.get_mat("label")
		var lid := MeshInstance3D.new()
		lid.mesh = _mesh("lid")
		lid.material_override = Mats.get_mat("lid")
		lid.position.y = 0.16
		b.add_child(lid)
		b.position = pos + Vector3(rng.randf_range(-0.02, 0.02), 0.15 + i * 0.325, rng.randf_range(-0.02, 0.02))
		b.rotation.y = rng.randf() * TAU
		if tipped:
			b.rotation = Vector3(PI / 2, rng.randf() * TAU, 0)
			b.position.y = 0.15
		add_child(b)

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

func _props() -> void:
	var p := profile
	var k := _kit
	match p.story:
		"painters":
			for i in rng.randi_range(1, 3):
				var s := _spot()
				_bucket(s, rng.randi_range(1, 3))
				if rng.randf() < 0.5:
					_bucket(s + Vector3(-0.33, 0, 0.05), 1)
			var sb := _spot()
			if sb.x > -50:
				for i in 3:
					var bas := Basis(Vector3.UP, PI / 2 if sb.x > 1.4 else -PI / 2) * Basis(Vector3.RIGHT, -0.2 - 0.04 * i)
					k.obox("board", sb + Vector3(0, 0.3, 0.05 * i), bas, Vector3(0.6, 0.6, 0.012))
			_scatter("paper", Mats.get_mat("plastic"), rng.randi_range(2, 6), Vector3(0.3, 0, 5.0), Vector3(2.5, 0, 6.3), -D.HALF + 0.002)
		"smokers":
			var s2 := _spot()
			_bucket(s2, 1, false)
			_scatter("butt", Mats.get_mat("plastic"), rng.randi_range(10, 30), Vector3(0.3, 0, 5.0), Vector3(2.5, 0, 6.3), -D.HALF)
			for i in rng.randi_range(1, 3):
				var bt := MeshInstance3D.new()
				bt.mesh = _mesh("bottle")
				bt.material_override = Mats.emissive(Color(0.05, 0.18, 0.08), 0.0)
				bt.position = s2 + Vector3(rng.randf_range(-0.4, 0.4), 0.13, rng.randf_range(-0.3, 0.3))
				add_child(bt)
		"chase":
			for i in 2:
				_bucket(_spot(), 1, true)
			for i in 6:
				var z := D.YL + 0.3 + i * 0.5
				k.box("rust", Vector3(2.0 + rng.randf() * 0.4, -0.5 * (z - D.YL) + 0.001, z), Vector3(2.15 + rng.randf() * 0.4, -0.5 * (z - D.YL) + 0.004, z + 0.12))
		"camp":
			pass
		"clean":
			if rng.randf() < 0.4:
				var s3 := _spot()
				k.box("cardboard", s3 + Vector3(-0.2, 0, -0.15), s3 + Vector3(0.2, 0.3, 0.15))
	# detail layer: dust/trash grows with wear
	_scatter("paper", Mats.get_mat("plastic", p.wear), p.wear * 2, Vector3(0.2, 0, 0.2), Vector3(2.6, 0, 1.4), 0.002)
	_scatter("butt", Mats.get_mat("plastic", p.wear), p.wear * 4, Vector3(0.2, 0, 0.2), Vector3(2.6, 0, 1.4), 0.0)
	if "bucket_center" in p.anomalies:
		_bucket(Vector3(1.4, -D.HALF, 5.65), 3)
	if "jacket_on_rail" in p.anomalies:
		_jacket_mesh(self)
	# containers
	var labels := {"toolbox": "ящик с инструментами", "backpack": "чужой рюкзак", "box": "коробка", "cabinet": "пожарный шкаф"}
	for i in p.containers:
		var s := _spot()
		if s.x < -50:
			break
		var lb := Props.LootBox.new()
		var kind: String = ["toolbox", "backpack", "box", "cabinet"][rng.randi() % 4]
		lb.label = labels[kind]
		for j in rng.randi_range(1, 3):
			if rng.randf() < 0.85:
				lb.loot.append(Items.roll(p.zone, rng))
		var size: Vector3 = {"toolbox": Vector3(0.45, 0.22, 0.22), "backpack": Vector3(0.32, 0.42, 0.2),
			"box": Vector3(0.4, 0.3, 0.3), "cabinet": Vector3(0.55, 0.8, 0.25)}[kind]
		var mat: String = {"toolbox": "rust", "backpack": "cloth", "box": "cardboard", "cabinet": "rust"}[kind]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = Mats.get_mat(mat, p.wear)
		lb.add_child(mi)
		lb.add_box_shape(size + Vector3(0.05, 0.05, 0.05))
		lb.position = s + Vector3(0, size.y * 0.5, 0)
		lb.rotation.y = rng.randf_range(-0.4, 0.4)
		add_child(lb)
	for i in p.floor_pickups:
		var s := _spot()
		if s.x < -50:
			break
		_pickup(Items.roll(p.zone, rng), s + Vector3(rng.randf_range(-0.1, 0.1), 0.03, 0))
	if p.note_id >= 0:
		var s4 := _spot()
		if s4.x > -50:
			var pk := _pickup("note", s4 + Vector3(0, 0.002, 0))
			pk.note_id = p.note_id

func _pickup(id: String, pos: Vector3) -> Props.Pickup:
	var pk := Props.Pickup.new()
	var mat: Material
	var kind: String = Items.info(id).get("kind", "")
	match kind:
		"food": mat = Mats.emissive(Color(0.55, 0.12, 0.1), 0.0)
		"drink": mat = Mats.get_mat("glass")
		"light": mat = Mats.emissive(Color(0.6, 0.5, 0.1), 0.0)
		"medical": mat = Mats.emissive(Color(0.8, 0.8, 0.8), 0.0)
		_: mat = Mats.get_mat("cloth")
	pk.setup(id, _mesh("note" if id == "note" else "item"), Mats.get_mat("plastic") if id == "note" else mat, Vector3(0.15, 0.06, 0.2))
	pk.position = pos
	add_child(pk)
	return pk

func _jacket_mesh(parent: Node3D) -> MeshInstance3D:
	var kj := Kit.new()
	var x := (D.XB1 + D.XA0) * 0.5
	var zz := D.YL - 0.12
	kj.box("jacket", Vector3(x - 0.28, D.RAIL_H - 0.55, zz - 0.07), Vector3(x + 0.28, D.RAIL_H + 0.02, zz - 0.02))
	kj.box("jacket", Vector3(x - 0.28, D.RAIL_H - 0.45, zz + 0.02), Vector3(x + 0.28, D.RAIL_H + 0.02, zz + 0.07))
	kj.box("jacket", Vector3(x - 0.28, D.RAIL_H + 0.0, zz - 0.07), Vector3(x + 0.28, D.RAIL_H + 0.05, zz + 0.07))
	kj.box("jacket", Vector3(x - 0.42, D.RAIL_H - 0.6, zz - 0.06), Vector3(x - 0.28, D.RAIL_H - 0.02, zz - 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = kj.build({"jacket": Mats.get_mat("jacket")})
	parent.add_child(mi)
	return mi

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
			k.box("cloth", mid + Vector3(0.6, 0, 0.35), mid + Vector3(1.2, 0.12, 0.7))
			k.box("cardboard", mid + Vector3(0.75, 0.12, 0.4), mid + Vector3(1.1, 0.2, 0.65))
			for i in rng.randi_range(1, 3):
				var r := Props.Rat.new()
				add_child(r)
				r.setup(mid + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.4, 0.4)), p.seed_value + i)
		"camp":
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
			k.box("rust", Vector3(D.W - 0.35, -D.HALF, 6.0), Vector3(D.W, -D.HALF + 1.6, 6.35))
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
	# double wooden rails on the outer walls; each beam can be broken off for firewood
	var defs := [
		[Vector3(D.W - 0.05, 0.88, D.YL - 0.3), Vector3(D.W - 0.05, -D.HALF + 0.88, D.ZM0 + 0.3)],
		[Vector3(D.W - 0.05, 0.68, D.YL - 0.3), Vector3(D.W - 0.05, -D.HALF + 0.68, D.ZM0 + 0.3)],
		[Vector3(0.05, -D.HALF + 0.88, D.ZM0 + 0.3), Vector3(0.05, -D.FH + 0.88, D.YL - 0.3)],
		[Vector3(0.05, -D.HALF + 0.68, D.ZM0 + 0.3), Vector3(0.05, -D.FH + 0.68, D.YL - 0.3)]]
	var mats := {"wood": Mats.get_mat("wood", profile.wear)}
	for i in defs.size():
		var key := "rail_%d_%d_%d" % [Game.epoch, f, i]
		if Game.flags.get(key, false):
			continue
		if profile.wear >= 4 and rng.randf() < 0.5:
			continue
		var kk := Kit.new()
		kk.beam("wood", defs[i][0], defs[i][1], 0.045, 0.07)
		var mi := MeshInstance3D.new()
		mi.mesh = kk.build(mats)
		add_child(mi)
		var wr := Props.WallRail.new()
		wr.key = key
		wr.mesh_node = mi
		var a: Vector3 = defs[i][0]
		var b: Vector3 = defs[i][1]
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
		l.stable = p.landing == "generator"
		lamps.append(l)
