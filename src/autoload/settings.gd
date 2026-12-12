extends Node
## User settings + input map + graphics presets (target: stable 60 FPS on weak PCs).

const PATH := "user://settings.cfg"

var quality := "medium"          # low | medium | high | ultra
var mouse_sens := 0.0022
var invert_y := false
var fov := 80.0
var vol_master := 0.9
var vol_music := 0.7
var vol_sfx := 0.9
var fullscreen := false
var subtitles := true
var show_fps := false
var debug_keys := true           # F-keys for testing (teleport, time skip). Turn off for release.

signal changed

func _ready() -> void:
	_register_inputs()
	load_settings()
	apply_window()

func _register_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "jump": [KEY_SPACE],
		"interact": [KEY_E], "light": [KEY_F], "inventory": [KEY_TAB, KEY_I],
		"pause": [KEY_ESCAPE], "lean_look": [KEY_Q],
		"debug_down": [KEY_F2], "debug_up": [KEY_F1], "debug_time": [KEY_F5],
		"debug_overlay": [KEY_F3], "debug_blackout": [KEY_F6], "debug_monster": [KEY_F7],
		"drop": [KEY_G], "build": [KEY_B], "rotate": [KEY_R],
		"hot_1": [KEY_1], "hot_2": [KEY_2], "hot_3": [KEY_3], "hot_4": [KEY_4], "hot_5": [KEY_5], "hot_6": [KEY_6],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	var mouse := {"attack": MOUSE_BUTTON_LEFT, "alt": MOUSE_BUTTON_RIGHT, "next_item": MOUSE_BUTTON_WHEEL_DOWN, "prev_item": MOUSE_BUTTON_WHEEL_UP}
	for a in mouse:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse[a]
		InputMap.action_add_event(a, mb)
	# gamepad
	var pad := {
		"interact": JOY_BUTTON_A, "light": JOY_BUTTON_Y, "inventory": JOY_BUTTON_BACK,
		"pause": JOY_BUTTON_START, "sprint": JOY_BUTTON_LEFT_STICK, "crouch": JOY_BUTTON_B, "jump": JOY_BUTTON_X,
	}
	for a in pad:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pad[a]
		InputMap.action_add_event(a, ev)
	var axes := {"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0]}
	for a in axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axes[a][0]; ev.axis_value = axes[a][1]
		InputMap.action_add_event(a, ev)

func load_settings() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		quality = detect_quality()
		return
	quality = c.get_value("gfx", "quality", quality)
	fov = c.get_value("gfx", "fov", fov)
	fullscreen = c.get_value("gfx", "fullscreen", fullscreen)
	show_fps = c.get_value("gfx", "show_fps", show_fps)
	mouse_sens = c.get_value("input", "mouse_sens", mouse_sens)
	invert_y = c.get_value("input", "invert_y", invert_y)
	vol_master = c.get_value("audio", "master", vol_master)
	vol_music = c.get_value("audio", "music", vol_music)
	vol_sfx = c.get_value("audio", "sfx", vol_sfx)
	subtitles = c.get_value("ui", "subtitles", subtitles)

func save_settings() -> void:
	var c := ConfigFile.new()
	c.set_value("gfx", "quality", quality)
	c.set_value("gfx", "fov", fov)
	c.set_value("gfx", "fullscreen", fullscreen)
	c.set_value("gfx", "show_fps", show_fps)
	c.set_value("input", "mouse_sens", mouse_sens)
	c.set_value("input", "invert_y", invert_y)
	c.set_value("audio", "master", vol_master)
	c.set_value("audio", "music", vol_music)
	c.set_value("audio", "sfx", vol_sfx)
	c.set_value("ui", "subtitles", subtitles)
	c.save(PATH)
	changed.emit()

func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)

## First launch: strong GPUs start on "ultra" (maximum), others on "medium" (60 FPS on weak PCs).
func detect_quality() -> String:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return "medium"
	var gpu := RenderingServer.get_video_adapter_name().to_upper()
	for tag in ["RTX 30", "RTX 40", "RTX 50", "RX 68", "RX 69", "RX 7", "RX 9", "ARC B"]:
		if gpu.contains(tag):
			return "ultra"
	return "medium"

## How many lamps get a real OmniLight (others are emissive only).
func light_budget() -> int:
	return {"low": 4, "medium": 6, "high": 8, "ultra": 16}.get(quality, 6)

func shadow_lights() -> int:
	return {"low": 0, "medium": 1, "high": 2, "ultra": 6}.get(quality, 1)

func apply_graphics(env: Environment, vp: Viewport) -> void:
	var q := quality
	env.ssao_enabled = q in ["high", "ultra"]
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.ssil_enabled = q == "ultra"
	env.ssr_enabled = q == "ultra"
	env.ssr_max_steps = 96
	env.glow_enabled = q != "low"
	# ultra = maximum: dusty air in the stairwell catches the lamp light (volumetric fog)
	env.volumetric_fog_enabled = q == "ultra"
	env.volumetric_fog_density = 0.007
	env.volumetric_fog_albedo = Color(0.85, 0.85, 0.8)
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_detail_spread = 1.5
	env.volumetric_fog_ambient_inject = 0.0
	RenderingServer.positional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_SOFT_ULTRA if q == "ultra" else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
	if vp:
		# Compatibility (OpenGL) renderer: used automatically on PCs without Vulkan. No FSR / FXAA there.
		var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		var scale: float = {"low": 0.67, "medium": 0.85, "high": 1.0, "ultra": 1.0}.get(q, 1.0)
		if compat:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = maxf(scale, 0.8)
			vp.msaa_3d = Viewport.MSAA_DISABLED if q == "low" else Viewport.MSAA_2X
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if q in ["low", "medium"] else Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = scale
			vp.msaa_3d = Viewport.MSAA_4X if q == "ultra" else Viewport.MSAA_DISABLED
			vp.use_taa = q == "ultra"
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q != "ultra" else Viewport.SCREEN_SPACE_AA_DISABLED
			vp.mesh_lod_threshold = 0.0 if q == "ultra" else 1.0
		vp.positional_shadow_atlas_size = {"low": 1024, "medium": 1024, "high": 2048, "ultra": 4096}.get(q, 2048)

func db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))
