extends Node
## Gameplay shots for the author, with the real HUD: menu, loot on a landing, a weapon in hand,
## the backpack, building, a finished barricade + bed + shelf, rats, a deep floor by torchlight.
## godot --path . --audio-driver Dummy res://tools/showcase.tscn -- <outdir>

var out := "user://showcase"
var root: Node3D
var p: Player

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	get_window().unfocusable = true          # never take focus or the mouse from the person at the PC
	get_window().size = Vector2i(1600, 900)
	Settings.quality = "high"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# 1) main menu over the live stairwell
	var menu: Control = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await _frames(240)
	await _shot("01_menu")
	menu.queue_free()
	await _frames(5)
	# the game
	Game.new_game(777)
	Game.flags["intro_done"] = true
	root = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await _frames(30)
	root._apply_gfx()
	root.fear.set_process(false)
	p = root.player
	Game.flags["jacket_worn"] = true
	Game.inventory.add("jacket")
	# 2) loot lying on a landing, aimed at
	root._teleport(-3)
	await _frames(60)
	var item := _nearest_item(-3)
	if item:
		var feet := item.global_position + Vector3(0.0, 0.0, -1.0)
		feet.y = -3 * Dims.FH + 0.05
		await _look(feet, item.global_position)
	await _shot("02_loot_on_landing")
	# 3) a weapon in hand, quick slots
	for id in ["crowbar", "bat", "flashlight", "canned_beans", "water_bottle", "bandage", "hammer"]:
		Game.inventory.add(id)
	Game.inventory.add("plank", 8)
	Game.inventory.add("nails", 20)
	Game.inventory.add("battery", 2)
	Game.inventory.add("rag", 3)
	var slot := Game.inventory.hotbar.find("crowbar")
	if slot >= 0:
		p.hands.select(slot)
	await _look(Vector3(2.2, -3 * Dims.FH + 0.05, 1.0), Vector3(2.1, -3 * Dims.FH - 1.2, 4.5))
	await _frames(30)
	await _shot("03_crowbar_in_hand")
	# 4) the backpack
	root.hud.open_inventory(false)
	await _frames(90)
	await _shot("04_backpack")
	root.hud.close_panels()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(10)
	# 5) building: the barricade ghost across flight A
	var hs := Game.inventory.hotbar.find("hammer")
	if hs >= 0:
		p.hands.select(hs)
	await _look(Vector3(2.2, -3 * Dims.FH + 0.05, 0.9), Vector3(2.2, -3 * Dims.FH - 0.9, 3.4))
	p.build.enter()
	await _frames(30)
	await _shot("05_build_barricade")
	p.build.try_place()
	await _frames(60)
	# 6) a corner of a "home" on the mid landing: the bed along the back, the shelf flush to the wall
	var ym := -3 * Dims.FH - Dims.HALF
	p.build.idx = BuildPieces.ORDER.find("bed")
	await _look(Vector3(1.0, ym + 0.05, 5.0), Vector3(1.0, ym, 5.85))
	await _frames(20)
	p.build.try_place()
	await _frames(20)
	p.build.idx = BuildPieces.ORDER.find("shelf")
	await _look(Vector3(2.0, ym + 0.05, 5.2), Vector3(2.35, ym + 0.5, 6.4))
	await _frames(20)
	p.build.try_place()
	await _frames(80)
	p.build.leave()
	var ws := Game.inventory.hotbar.find("crowbar")
	if ws >= 0:
		p.hands.select(ws)
	await _look(Vector3(2.4, ym + 0.05, 4.95), Vector3(1.3, ym + 0.3, 6.3))
	await _frames(40)
	await _shot("06_bed_and_shelf")
	await _look(Vector3(2.2, -3 * Dims.FH - 0.9, 3.6), Vector3(2.2, -3 * Dims.FH + 0.5, 1.2))
	await _frames(40)
	await _shot("07_barricade_built")
	# 7) rats on a nest landing
	var nest := 0
	for f in range(-10, -80, -1):
		if FloorProfile.generate(f).landing == "rat_nest":
			nest = f
			break
	if nest != 0:
		root._teleport(nest)
		await _frames(90)
		var y0 := nest * Dims.FH
		await _look(Vector3(2.3, y0 - 0.55, 3.9), Vector3(1.6, y0 - Dims.HALF, 5.8))
		await _frames(30)
		await _shot("08_rats_f%d" % nest)
	# 8) deep down, lamps dead, a flashlight
	root._teleport(-45)
	await _frames(90)
	for l in root.streamer.all_lamps():
		l.dead = true
		l.state = Lamp.S.OFF
	Game.inventory.light_item = "flashlight"
	Game.inventory.light_on = true
	await _look(Vector3(2.2, -45 * Dims.FH + 0.05, 1.0), Vector3(2.1, -45 * Dims.FH - 1.4, 4.6))
	await _frames(60)
	await _shot("09_floor45_torch")
	# 9) a crawler on the stairs below, in the beam
	var cr := Crawler.new()
	cr.player = p
	cr.lighting = root.lighting
	cr.s = StairPath.project(p.global_position) + 2.6
	root.monsters.add_child(cr)
	await _stand(cr)
	await _shot("10_crawler")
	cr.queue_free()
	# 10) the painter and the flickerer on a lit flight (floor -3, lamps on, no torch)
	Game.inventory.light_on = false
	root._teleport(-3)
	await _frames(60)
	for kind in [Painter, Flickerer]:
		await _look(Vector3(2.2, -3 * Dims.FH + 0.05, 0.7), Vector3(2.1, -3 * Dims.FH - 0.6, 4.2))
		var m: Monster = kind.new()
		m.player = p
		m.lighting = root.lighting
		m.s = StairPath.project(p.global_position) + 2.4
		root.monsters.add_child(m)
		await _stand(m)
		await _frames(40)
		await _shot("11_painter" if kind == Painter else "12_flickerer")
		m.queue_free()
		await _frames(5)
	get_tree().quit()

## Freeze a monster in place on the path, facing the player, idling (its brain off).
func _stand(m: Monster) -> void:
	m.set_physics_process(false)
	m.global_position = StairPath.point(m.s)
	var to := p.global_position - m.global_position
	to.y = 0.0
	m.look_at(m.global_position + to, Vector3.UP)
	await _frames(2)
	for i in 3:
		m._animate(1.0)
	await _frames(20)

func _nearest_item(f: int) -> Node3D:
	var best: Node3D = null
	var bd := INF
	var c := Vector3(1.4, f * Dims.FH, 1.0)
	for n in root.items.get_children():
		var w := n as Node3D
		if w == null or absf(w.global_position.y - f * Dims.FH) > 0.4:
			continue
		var d := w.global_position.distance_to(c)
		if d < bd:
			bd = d
			best = w
	return best

## Stand at feet, look at a point; keep the lamps of that landing lit.
func _look(feet: Vector3, at: Vector3) -> void:
	p.global_position = feet
	p.velocity = Vector3.ZERO
	var eye := feet + Vector3(0, 1.62, 0)
	var d := at - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.look_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.head.rotation.x = p.look_pitch
	for i in 8:
		p.global_position = feet
		p.velocity = Vector3.ZERO
		_lamps_here()
		await _frames(5)

func _lamps_here() -> void:
	for l in root.streamer.all_lamps():
		if l.sees(p.global_position) and not Game.inventory.light_on:
			l.dead = false
			l.timeout = 1e9
			if l.state == Lamp.S.OFF:
				l.state = Lamp.S.ON

func _shot(name: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)

func _frames(n: int) -> void:
	for i in n:
		if root and p:
			p.global_position = p.global_position
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await get_tree().process_frame
