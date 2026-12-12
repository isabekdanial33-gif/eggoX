extends Node
## Item icons rendered from the items' own 3D models (one SubViewport, one icon per frame),
## cached as textures. get_icon() returns null until the icon is ready; then icon_ready fires.

signal icon_ready(id: String)

const SIZE := 192
var _cache: Dictionary = {}
var _queue: Array[String] = []
var _busy := false
var _vp: SubViewport
var _cam: Camera3D
var _holder: Node3D
var _enabled := true

func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless"
	if not _enabled:
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.77, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-48), deg_to_rad(30), 0)
	key.light_energy = 2.2
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-20), deg_to_rad(200), 0)
	rim.light_energy = 1.2
	rim.light_color = Color(0.8, 0.88, 1.0)
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.current = true
	_vp.add_child(_cam)
	_holder = Node3D.new()
	_vp.add_child(_holder)

func get_icon(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	if _enabled and not id in _queue and Items.DB.has(id):
		_queue.append(id)
	return null

func _process(_d: float) -> void:
	if not _enabled or _busy or _queue.is_empty():
		return
	_busy = true
	_render(_queue.pop_front())

func _render(id: String) -> void:
	for c in _holder.get_children():
		c.queue_free()
	var m := ItemModels.instance(id)
	var sz := ItemModels.size(id)
	var pivot := Node3D.new()
	_holder.add_child(pivot)
	pivot.add_child(m)
	m.position = -Vector3(0, sz.y * 0.5, 0)
	# long things lie diagonally across the icon, everything else at a 3/4 view
	var longest := maxf(sz.x, maxf(sz.y, sz.z))
	if sz.y >= longest * 0.99 and sz.y > maxf(sz.x, sz.z) * 2.0:
		pivot.rotation = Vector3(0, 0.5, deg_to_rad(-45))
	elif sz.z >= longest * 0.99 and sz.z > sz.x * 2.0:
		pivot.rotation = Vector3(0, deg_to_rad(-45 + 90), 0)
	else:
		pivot.rotation = Vector3(0, deg_to_rad(-35), 0)
	var r := sz.length() * 0.5
	var dir := Vector3(0.0, 0.42, 1.0).normalized()
	var d := r / sin(deg_to_rad(_cam.fov * 0.5)) * 1.02
	_cam.position = dir * d
	_cam.look_at(Vector3.ZERO, Vector3.UP)
	_cam.near = maxf(0.01, d - r * 2.0)
	_cam.far = d + r * 2.0
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	if img:
		_cache[id] = ImageTexture.create_from_image(img)
		icon_ready.emit(id)
	_busy = false

## Queue every item so the inventory never shows blanks.
func warm_up() -> void:
	for id in Items.DB.keys():
		get_icon(id)
