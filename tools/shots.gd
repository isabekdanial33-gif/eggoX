extends Node
## xvfb-run godot --path . res://tools/shots.tscn -- <outdir>   : saves gameplay screenshots
var out := "user://shots"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Game.new_game(777)
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await _frames(60)
	await _shot("01_hall")
	var p: Player = root.player
	# turn to the door / jacket
	p.global_position = Vector3(0.8, 0.05, -1.4); p.rotation.y = 0.0
	await _frames(30); await _shot("02_door")
	p.global_position = Vector3(1.4, 0.05, 1.0); p.rotation.y = PI * 0.75
	await _frames(30); await _shot("03_landing")
	p.global_position = Vector3(2.2, 0.05, 1.4); p.rotation.y = PI
	p.camera.rotation.x = -0.35
	await _frames(30); await _shot("04_flight_down")
	for f in [-14, -45, -110]:
		root._teleport(f)
		await _frames(40)
		p.global_position = Vector3(1.4, f * Dims.FH + 0.05, 1.2); p.rotation.y = PI * 0.6
		p.camera.rotation.x = -0.1
		await _frames(30); await _shot("05_floor_%d" % -f)
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)
