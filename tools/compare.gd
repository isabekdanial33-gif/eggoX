extends Node
## Renders the game from the exact camera points of the Blender target stills (docs/target_look).
## godot --path . res://tools/compare.tscn -- <outdir>
## Blender -> game axes: game (x, y, z) = blender (x, z, y)  (the game world is the mirror image,
## so the shots are flipped back horizontally before saving).

const VIEWS := {
	"0006": [Vector3(1.2941, 1.2971, 1.6206), [[-0.97982, -0.00384, 0.19984], [0.19985, -0.00352, 0.97982], [-0.00306, 0.99999, 0.00421]]],
	"0080": [Vector3(2.156, 1.763, 1.5393), [[0.99946, -0.02755, 0.01817], [0.03121, 0.61059, -0.79133], [0.01071, 0.79147, 0.61112]]],
	"0176": [Vector3(1.4199, 4.9751, -0.294), [[-0.99995, -0.00211, 0.00936], [0.00438, -0.96804, 0.25074], [0.00853, 0.25077, 0.96801]]],
	"0262": [Vector3(0.6356, 2.484, -1.2239), [[-0.88983, -0.10388, -0.44432], [-0.4562, 0.18185, 0.8711], [-0.00969, 0.97782, -0.20921]]],
}
var out := "user://compare"

static func sw(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, v.y)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	Game.new_game(777)
	Game.flags["intro_done"] = true
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await _frames(30)
	root.hud.visible = false
	for c in root.hud.get_children():
		if c is CanvasItem:
			c.visible = false
	var f0: StairFloor = root.streamer.get_floor(0)
	if f0 and f0.door:
		f0.door.set_open(0.0)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = rad_to_deg(2.0 * atan(18.0 / 22.0))
	cam.near = 0.05
	root.add_child(cam)
	var p: Player = root.player
	p.set_physics_process(false)
	p.set_process(false)
	for key in VIEWS:
		var v: Array = VIEWS[key]
		var m: Array = v[1]
		var pos := sw(v[0])
		var col1 := Vector3(m[0][1], m[1][1], m[2][1])
		var col2 := Vector3(m[0][2], m[1][2], m[2][2])
		var fwd := sw(-col2)
		var up := sw(col1)
		p.global_position = pos - Vector3(0, 1.6, 0)
		cam.global_transform = Transform3D(Basis.looking_at(fwd, up), pos)
		cam.make_current()
		await _frames(150)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.flip_x()
		img.save_png(out + "/game_" + key + ".png")
		print("shot ", key)
	# rough performance check from the stair view (vsync off)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _frames(120)
	var t0 := Time.get_ticks_usec()
	await _frames(600)
	print("PERF avg fps: %.0f  (%s)" % [600.0 / ((Time.get_ticks_usec() - t0) / 1e6), RenderingServer.get_video_adapter_name()])
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
