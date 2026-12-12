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
	get_window().unfocusable = true          # не забирать фокус и мышь у человека за компьютером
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
	var perf_only := args.has("perf")      # -- <outdir> perf : skip the shots, only measure (shorter window time)
	for key in (VIEWS.keys() if not perf_only else []):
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
		for _i in 5:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			await _frames(30)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.flip_x()
		img.save_png(out + "/game_" + key + ".png")
		print("shot ", key)
	# baked light follows the lamps: same stair view with the landing lamp dead, then a blackout
	var v2: Array = VIEWS["0080"]
	var m2: Array = v2[1]
	p.global_position = sw(v2[0]) - Vector3(0, 1.6, 0)
	cam.global_transform = Transform3D(Basis.looking_at(sw(-Vector3(m2[0][2], m2[1][2], m2[2][2])), sw(Vector3(m2[0][1], m2[1][1], m2[2][1]))), sw(v2[0]))
	cam.make_current()
	if not perf_only:
		var lamps0: Array[Lamp] = f0.lamps
		lamps0[0].force(true)
		await _frames(20)
		await _save("game_lamp_off")
		for l in root.streamer.all_lamps():
			l.force(true)
		await _frames(20)
		await _save("game_blackout")
		for l in root.streamer.all_lamps():
			l.force(false)
	await _frames(90)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# rough performance check from the stair view (vsync off)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _frames(120)
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await _frames(30)
	var t0 := Time.get_ticks_usec()
	var gpu := 0.0
	var cpu := 0.0
	for i in 600:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
	print("PERF render gpu %.2f ms, render cpu %.2f ms, process %.2f ms" % [gpu / 600.0, cpu / 600.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	print("PERF avg fps: %.0f  (%s)" % [600.0 / ((Time.get_ticks_usec() - t0) / 1e6), RenderingServer.get_video_adapter_name()])
	print("PERF draw calls %d, objects %d, primitives %d" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	var lit := 0
	for l in root.streamer.all_lamps():
		lit += int(l.brightness > 0.5)
	print("PERF lamps lit %d, quality %s, msaa %d, taa %s, volumetric fog %s, ssr %s, ssil %s" % [lit, Settings.quality,
		get_viewport().msaa_3d, get_viewport().use_taa, root.env.volumetric_fog_enabled, root.env.ssr_enabled, root.env.ssil_enabled])
	# each variant switches one more thing off (cumulative), so the fps steps show what each costs
	for variant in ["no_probes", "no_shadows", "no_post", "no_volfog", "no_ssr_ssil", "no_aa"]:
		match variant:
			"no_probes":
				for pr in root.find_children("*", "ReflectionProbe", true, false):
					(pr as ReflectionProbe).visible = false
			"no_shadows":
				for lt in root.find_children("*", "Light3D", true, false):
					(lt as Light3D).shadow_enabled = false
				root.lighting.set_process(false)
			"no_post":
				root.env.glow_enabled = false
				root.env.fog_enabled = false
				root.env.ssao_enabled = false
			"no_volfog":
				root.env.volumetric_fog_enabled = false
			"no_ssr_ssil":
				root.env.ssr_enabled = false
				root.env.ssil_enabled = false
			"no_aa":
				get_viewport().msaa_3d = Viewport.MSAA_DISABLED
				get_viewport().use_taa = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await _frames(60)
		var t1 := Time.get_ticks_usec()
		await _frames(300)
		print("PERF %s: %.0f fps" % [variant, 300.0 / ((Time.get_ticks_usec() - t1) / 1e6)])
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.flip_x()
	img.save_png(out + "/" + n + ".png")
	print("shot ", n)
