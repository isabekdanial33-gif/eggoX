class_name ItemWorld
extends Node3D
## Keeps the items the player dropped or threw. Floors stream in and out, so items on a floor that
## is unloaded are stored in Game.flags["dropped"] and come back when the floor is built again.

var streamer: FloorStreamer

func _ready() -> void:
	add_to_group("item_world")
	Game.item_world = self
	streamer.floor_built.connect(_on_built)
	streamer.floor_freed.connect(_on_freed)

## Drop / throw an item from the inventory into the world.
func spawn(id: String, n: int, ch: float, pos: Vector3, vel := Vector3.ZERO, spin := Vector3.ZERO) -> WorldItem:
	var w := WorldItem.make(id, n, ch)
	add_child(w)
	w.global_position = pos
	w.rotation.y = randf() * TAU
	w.linear_velocity = vel
	w.angular_velocity = spin
	return w

func _store() -> Array:
	return Game.flags.get("dropped", [])

func _on_built(f: int) -> void:
	var keep: Array = []
	for d in _store():
		if Dims.floor_of(float(d["p"][1]) + 0.1) == f:
			var w := spawn(d["id"], int(d["n"]), float(d.get("c", -1.0)), Vector3(d["p"][0], d["p"][1] + 0.02, d["p"][2]))
			w.rotation.y = float(d.get("r", 0.0))
			w.sleeping = true
		else:
			keep.append(d)
	Game.flags["dropped"] = keep

func _on_freed(f: int) -> void:
	var st := _store()
	for w in get_children():
		if w is WorldItem and not w.is_queued_for_deletion() and Dims.floor_of(w.global_position.y + 0.1) == f:
			st.append(w.to_dict())
			w.queue_free()
	Game.flags["dropped"] = st

## Everything (live + stored) for the save file (does not change the live state).
func snapshot() -> Array:
	var st: Array = []
	var live_floors := {}
	for f in streamer.floors.keys():
		live_floors[f] = true
	for d in _store():
		if not live_floors.has(Dims.floor_of(float(d["p"][1]) + 0.1)):
			st.append(d)
	for w in get_children():
		if w is WorldItem and not w.is_queued_for_deletion():
			st.append(w.to_dict())
	return st
