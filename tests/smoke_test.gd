extends Node
## Headless smoke test: godot --headless --path . res://tests/smoke_test.tscn
## Plays through the core loop programmatically and exits with code 0 on success.

var fails: Array[String] = []

func check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		printerr("FAIL: ", what)
	else:
		print("ok: ", what)

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	Game.new_game(12345)
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await frames(20)
	var streamer: FloorStreamer = root.streamer
	var player: Player = root.player
	check(streamer.floors.size() >= 5, "floors streamed around start (%d)" % streamer.floors.size())
	check(streamer.get_floor(0).door.kind == "intro", "floor 0 has the intro door")
	# geometry sanity: a downward ray from each landing hits collision
	var space := root.get_world_3d().direct_space_state
	for f in [0, -1, -2]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(1.4, f * Dims.FH + 1.0, 0.8), Vector3(1.4, f * Dims.FH - 1.0, 0.8))
		var hit := space.intersect_ray(q)
		check(not hit.is_empty() and absf(hit.position.y - f * Dims.FH) < 0.05, "landing collider floor %d" % f)
		var q2 := PhysicsRayQueryParameters3D.create(Vector3(2.2, f * Dims.FH + 1.0, 3.25), Vector3(2.2, f * Dims.FH - 3.0, 3.25))
		var hit2 := space.intersect_ray(q2)
		check(not hit2.is_empty() and absf(hit2.position.y - (f * Dims.FH - 0.825)) < 0.12, "flight A ramp floor %d" % f)
	# intro: take the jacket
	var jacket: Node = null
	for c in streamer.get_floor(0).get_children():
		if c is Props.Pickup and c.item == "jacket":
			jacket = c
	check(jacket != null, "jacket pickup exists")
	if jacket:
		jacket.interact(player)
	await frames(90)
	check(Game.flags.get("intro_done", false), "intro done after jacket")
	check(Game.inventory.has("jacket"), "jacket in inventory")
	# walk: physics actually moves the player down a flight
	player.global_position = Vector3(2.2, 0.1, 1.2)
	player.rotation.y = PI
	Input.action_press("move_forward")
	await frames(150)
	Input.action_release("move_forward")
	check(player.global_position.y < -0.5, "player walked down flight A (y=%.2f z=%.2f)" % [player.global_position.y, player.global_position.z])
	# deep dive: generate many floors through all zones
	var zones := {}
	for f in [-5, -12, -31, -61, -101, -140]:
		root._teleport(f)
		await frames(12)
		var sf := streamer.get_floor(f)
		check(sf != null and sf.lamps.size() == 2, "floor %d built" % f)
		if sf:
			zones[sf.profile.zone] = true
			print("   ", sf.profile.describe())
	check(zones.size() == 5, "all depth zones A..E seen: %s" % str(zones.keys()))
	# stair path round trip
	var s := StairPath.project(player.global_position)
	check(StairPath.point(s).distance_to(player.global_position) < 2.5, "stair path projection")
	# lighting: blackout + rupture changes epoch
	var e0 := Game.epoch
	root.lighting.start_blackout(0.3, true)
	await get_tree().create_timer(0.6).timeout
	await frames(15)
	check(Game.epoch == e0 + 1, "rupture increments epoch")
	check(streamer.floors.size() >= 5, "floors rebuilt after rupture")
	# monster spawn + kill rule
	root.fear.spawn_monster(40)
	await frames(5)
	check(root.monsters.get_child_count() == 1, "monster spawned")
	# survival: crafting, eating, sleeping
	var inv := Game.inventory
	inv.add("wood", 4); inv.add("rag"); inv.add("solvent", 2); inv.add("snack_bar")
	var torch_r: Dictionary = Crafting.RECIPES[0]
	check(Crafting.can_craft(torch_r, inv, false), "can craft torch")
	Crafting.craft(torch_r, inv)
	check(inv.has("torch"), "torch crafted")
	var h0 := Game.stats.hunger
	inv.use("snack_bar", {"stats": Game.stats})
	check(Game.stats.hunger > h0 or h0 >= 99.0, "eating raises hunger")
	Game.stats.tick(600.0, {"depth": 40})
	check(Game.stats.hunger < h0, "stats decay over 10 h")
	# save / load round trip
	var d := Game.to_dict(player.global_position)
	SaveSystem.save_game(d)
	var d2 := SaveSystem.load_game()
	check(int(d2.get("epoch", -1)) == Game.epoch, "save/load round trip")
	# ending trigger path
	Game.clock.advance_minutes(35 * 365 * 1440)
	await frames(5)
	check(Game.flags.get("demolition", false), "demolition starts after 34 years")
	print("\n==== SMOKE TEST: %s (%d failures) ====" % ["PASS" if fails.is_empty() else "FAIL", fails.size()])
	SaveSystem.delete_save()
	get_tree().quit(0 if fails.is_empty() else 1)
