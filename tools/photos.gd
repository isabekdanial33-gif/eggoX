extends Node
## «Фото» для автора: максимальная графика, все лампы горят ровно («нормальное освещение»), без интерфейса.
## godot --path . --audio-driver Dummy res://tools/photos.tscn -- <outdir> [quality=ultra]

var out := "user://photos"

## [имя, этаж, глаз, точка взгляда] в координатах этажа (этаж 0: пол площадки y=0, дверь у z=0, марши уходят к +z)
const VIEWS := [
	["01_landing_door", 0, Vector3(1.9, 1.6, 1.45), Vector3(0.9, 1.25, -0.4)],
	["02_flight_down", 0, Vector3(2.25, 1.65, 1.2), Vector3(2.0, -0.9, 4.6)],
	["03_mid_landing", 0, Vector3(2.15, 0.55, 4.0), Vector3(0.7, -1.3, 6.2)],
	["04_flight_up", 0, Vector3(0.7, -0.05, 5.6), Vector3(0.8, 1.4, 1.4)],
	["05_well_down", 0, Vector3(1.42, 1.75, 2.1), Vector3(1.4, -12.0, 3.4)],
	["06_well_up", 0, Vector3(1.42, -1.6 + 1.6, 3.2), Vector3(1.4, 14.0, 3.3)],
	["07_hall", 0, Vector3(0.8, 1.6, -3.4), Vector3(0.8, 1.35, 0.5)],
	["08_floor_m3", -3, Vector3(1.9, 1.6, 1.45), Vector3(0.6, 1.1, 3.0)],
	["09_floor_m14", -14, Vector3(2.2, 1.6, 0.4), Vector3(1.0, 0.6, 3.6)],
	["10_floor_m45", -45, Vector3(2.2, 1.6, 0.4), Vector3(1.0, 0.6, 3.6)],
]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	get_window().unfocusable = true          # не забирать фокус и мышь у человека за компьютером
	Settings.quality = args[1] if args.size() > 1 else "ultra"
	get_window().size = Vector2i(1920, 1080)
	Game.new_game(777)
	Game.flags["intro_done"] = true
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await _frames(30)
	root._apply_gfx()
	_hide_hud(root)
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.05
	root.add_child(cam)
	var p: Player = root.player
	p.set_physics_process(false)
	p.set_process(false)
	var cur_floor := 0
	for v in VIEWS:
		var fl: int = v[1]
		if fl != cur_floor:
			root._teleport(fl)
			cur_floor = fl
			await _frames(60)
		var y0 := fl * Dims.FH
		var eye: Vector3 = v[2] + Vector3(0, y0, 0)
		var at: Vector3 = v[3] + Vector3(0, y0, 0)
		p.global_position = eye - Vector3(0, 1.6, 0)
		var up := Vector3.UP if absf((at - eye).normalized().y) < 0.95 else Vector3(0, 0, 1)
		cam.global_transform = Transform3D(Basis.looking_at(at - eye, up), eye)
		cam.make_current()
		_hide_hud(root)
		for i in 6:                       # лампы рядом включаются, свет и адаптация глаз успокаиваются
			_lamps_on(root)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			await _frames(40)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out + "/" + v[0] + ".png")
		print("photo ", v[0])
	get_tree().quit()

func _lamps_on(root: Node) -> void:
	for l in root.streamer.all_lamps():
		l.dead = false
		l.forced_off = false
		l.stable = true
		l.timeout = 1e9
		l.state = Lamp.S.ON

func _hide_hud(root: Node) -> void:
	root.hud.visible = false
	for c in root.hud.get_children():
		if c is CanvasItem:
			c.visible = false

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
