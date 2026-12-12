extends Node
## Global game state: world seed, epoch (irreversibility), clock, survival, inventory, flags.

signal message(text: String, seconds: float)
signal subtitle(text: String, seconds: float)
signal epoch_changed(epoch: int)
signal floor_changed(f: int)
signal player_died(reason: String)
signal ending(kind: String)
signal noise(pos: Vector3, loudness: float)

const DEMOLITION_YEARS := 34.0
const NOTES_TOTAL := 12  # = Notes.TEXTS.size(); GDD target 40
const START_AGE := 16

var world_seed := 0
var epoch := 0
var current_floor := 0
var deepest := 0
var clock := WorldClock.new()
var stats := SurvivalStats.new()
var inventory := Inventory.new()
var flags: Dictionary = {}
var loaded_player_pos := Vector3.INF
var paused := false
var dead := false

func new_game(seed_value: int = -1) -> void:
	world_seed = seed_value if seed_value >= 0 else randi()
	epoch = 0
	current_floor = 0
	deepest = 0
	clock = WorldClock.new()
	stats = SurvivalStats.new()
	inventory = Inventory.new()
	flags = {}
	loaded_player_pos = Vector3.INF
	dead = false

func set_floor(f: int) -> void:
	if f == current_floor:
		return
	current_floor = f
	if f < deepest:
		deepest = f
		if -deepest % 5 == 0 and flags.get("intro_done", false):
			autosave()
	floor_changed.emit(f)

## The world shifts: everything regenerates and there is no way back.
func rupture() -> void:
	epoch += 1
	epoch_changed.emit(epoch)

func say(text: String, seconds: float = 3.5) -> void:
	subtitle.emit(text, seconds)

func notify(text: String, seconds: float = 2.5) -> void:
	message.emit(text, seconds)

func age_years() -> int:
	return START_AGE + int(clock.years())

func floor_seed(f: int) -> int:
	return hash("%d|%d|%d" % [world_seed, epoch, f])

func kill(reason: String) -> void:
	if dead:
		return
	dead = true
	player_died.emit(reason)

func to_dict(player_pos: Vector3) -> Dictionary:
	return {
		"version": 1, "world_seed": world_seed, "epoch": epoch, "deepest": deepest,
		"clock": clock.total_min, "stats": stats.to_dict(), "inventory": inventory.to_dict(),
		"flags": _flags_for_save(), "pos": [player_pos.x, player_pos.y, player_pos.z],
	}

var item_world: Node = null      # ItemWorld of the running game (dropped items)

func _flags_for_save() -> Dictionary:
	var fl := flags.duplicate(true)
	if item_world and is_instance_valid(item_world):
		fl["dropped"] = item_world.call("snapshot")
	return fl

func from_dict(d: Dictionary) -> void:
	new_game(int(d.get("world_seed", 0)))
	epoch = int(d.get("epoch", 0))
	deepest = int(d.get("deepest", 0))
	clock.total_min = float(d.get("clock", clock.total_min))
	stats.from_dict(d.get("stats", {}))
	inventory.from_dict(d.get("inventory", {}))
	flags = d.get("flags", {})
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		loaded_player_pos = Vector3(p[0], p[1], p[2])
		current_floor = Dims.floor_of(loaded_player_pos.y)

var _player_ref: WeakRef
func register_player(p: Node3D) -> void:
	_player_ref = weakref(p)

func autosave() -> void:
	if _player_ref and _player_ref.get_ref():
		SaveSystem.save_game(to_dict((_player_ref.get_ref() as Node3D).global_position))
		notify("Сохранено", 1.5)
