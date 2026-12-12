class_name BuildWorld
extends Node
## Everything the player has built, floor by floor. Pieces live under their StairFloor node (so they
## stream out with it); their state is kept in Game.flags["built"]["<floor>"] and always up to date.
## Built pieces survive epoch changes: what you nailed together stays.

var streamer: FloorStreamer

func _ready() -> void:
	add_to_group("build_world")
	streamer.floor_built.connect(_on_built)
	for f in streamer.floors.keys():
		_on_built(f)

func _store() -> Dictionary:
	if not Game.flags.has("built"):
		Game.flags["built"] = {}
	return Game.flags["built"]

func _on_built(f: int) -> void:
	var fl := streamer.get_floor(f)
	if fl == null:
		return
	for d in _store().get(str(f), []):
		_spawn(fl, d)

func _spawn(fl: Node3D, d: Dictionary) -> BuiltPiece:
	var bp := BuiltPiece.new()
	bp.uid = int(d["uid"])
	bp.setup(String(d["id"]), bp.uid)
	bp.hp = float(d.get("hp", bp.max_hp))
	bp.is_open = bool(d.get("open", false))
	bp.position = Vector3(d["p"][0], d["p"][1], d["p"][2])
	bp.rotation.y = float(d.get("r", 0.0))
	fl.add_child(bp)
	return bp

## Build a piece at a world transform (materials are taken by the caller).
func place(id: String, xf: Transform3D) -> BuiltPiece:
	var f := Dims.floor_of(xf.origin.y + 0.3)
	var fl := streamer.get_floor(f)
	if fl == null:
		return null
	var uid := int(Game.flags.get("built_uid", 1))
	Game.flags["built_uid"] = uid + 1
	var lp := fl.to_local(xf.origin)
	var d := {"uid": uid, "id": id, "p": [lp.x, lp.y, lp.z], "r": xf.basis.get_euler().y, "hp": float(BuildPieces.DEFS[id]["hp"]), "open": false}
	var st := _store()
	var arr: Array = st.get(str(f), [])
	arr.append(d)
	st[str(f)] = arr
	return _spawn(fl, d)

func update_piece(bp: BuiltPiece) -> void:
	var f := Dims.floor_of(bp.global_position.y + 0.3)
	var arr: Array = _store().get(str(f), [])
	for i in arr.size():
		if int(arr[i]["uid"]) == bp.uid:
			arr[i] = bp.to_dict()
			return

func remove_piece(bp: BuiltPiece) -> void:
	var f := Dims.floor_of(bp.global_position.y + 0.3)
	var arr: Array = _store().get(str(f), [])
	for i in range(arr.size() - 1, -1, -1):
		if int(arr[i]["uid"]) == bp.uid:
			arr.remove_at(i)

## The first standing piece that blocks the stair path between a and b (going from a towards b).
func blocker_between(a: float, b: float) -> BuiltPiece:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	var best: BuiltPiece = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("built"):
		var bp := n as BuiltPiece
		if bp == null or not bp.blocks():
			continue
		if bp.path_s >= lo and bp.path_s <= hi:
			var d := absf(bp.path_s - a)
			if d < best_d:
				best_d = d
				best = bp
	return best
