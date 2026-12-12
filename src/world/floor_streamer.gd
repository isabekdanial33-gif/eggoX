class_name FloorStreamer
extends Node3D
## Keeps only the floors around the player in memory (endless in both directions).
## Builds at most one floor per frame. On a rupture (epoch change) everything is rebuilt.

signal floor_built(f: int)
signal floor_freed(f: int)

const BELOW := 4
const ABOVE := 2

var floors: Dictionary = {}       # f -> StairFloor
var _queue: Array[int] = []
var center := 0

func _ready() -> void:
	Game.epoch_changed.connect(_on_epoch)

func set_center(f: int, immediate := false) -> void:
	center = f
	for fl in floors.keys():
		if fl < f - BELOW - 1 or fl > f + ABOVE + 1:
			floor_freed.emit(fl)
			floors[fl].queue_free()
			floors.erase(fl)
	var want: Array[int] = []
	for fl in range(f + ABOVE, f - BELOW - 1, -1):
		if not floors.has(fl) and not fl in _queue:
			want.append(fl)
	# nearest first
	want.sort_custom(func(a, b): return absi(a - f) < absi(b - f))
	_queue.append_array(want)
	if immediate:
		while not _queue.is_empty():
			_build_next()

func _process(_delta: float) -> void:
	if not _queue.is_empty():
		_build_next()

func _build_next() -> void:
	var fl: int = _queue.pop_front()
	if floors.has(fl) or fl < center - BELOW - 1 or fl > center + ABOVE + 1:
		return
	var sf := StairFloor.new()
	add_child(sf)
	sf.build(FloorProfile.generate(fl))
	floors[fl] = sf
	floor_built.emit(fl)

func _on_epoch(_e: int) -> void:
	for fl in floors.keys():
		floor_freed.emit(fl)
		floors[fl].queue_free()
	floors.clear()
	_queue.clear()
	set_center(center, true)

func get_floor(f: int) -> StairFloor:
	return floors.get(f)

func all_lamps() -> Array[Lamp]:
	var r: Array[Lamp] = []
	for fl in floors.values():
		if is_instance_valid(fl):
			r.append_array(fl.lamps)
	return r
