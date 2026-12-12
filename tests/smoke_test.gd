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
	# nothing generated sticks into a wall: every item / box / dressing model stays inside the shaft
	var bad := []
	var placed := 0
	for fl in streamer.floors.keys():
		var sfl: StairFloor = streamer.floors[fl]
		for c in sfl.get_children():
			if not (c is WorldItem or c is Props.LootBox or (c is Node3D and c.has_meta("deco"))):
				continue
			placed += 1
			var bb := ItemModels.bounds(c)
			var xf: Transform3D = (c as Node3D).transform
			var wb := xf * bb
			if wb.position.x < -0.012 or wb.end.x > Dims.W + 0.012 or wb.position.z < -0.012 or wb.end.z > Dims.ZM1 + 0.012:
				bad.append("%s f%d %s" % [c.name, fl, str(wb)])
	check(placed > 10, "floors carry items and dressing (%d)" % placed)
	check(bad.is_empty(), "nothing placed inside a wall %s" % str(bad.slice(0, 4)))
	# real items: pick one up from the floor, hold it, drop and throw it
	var wi: WorldItem = null
	for fl in streamer.floors.keys():
		for c in streamer.floors[fl].get_children():
			if c is WorldItem and wi == null:
				wi = c
	check(wi != null, "loot lies on the floors as real items")
	if wi:
		var id0 := wi.item
		var before := Game.inventory.count(id0)
		wi.interact(player)
		check(Game.inventory.count(id0) == before + 1, "picked up %s into the inventory" % id0)
	Game.inventory.add("crowbar")
	var slot := Game.inventory.hotbar.find("crowbar")
	check(slot >= 0, "a weapon goes to a quick slot")
	player.hands.select(slot)
	await frames(2)
	check(player.hands._model != null, "the held crowbar is visible in the hand")
	var iw: ItemWorld = root.get("items")
	var n_items: int = iw.get_child_count()
	player.hands.drop_held(0.8)
	await frames(30)
	check(iw.get_child_count() == n_items + 1 and not Game.inventory.has("crowbar"), "threw the crowbar into the world")
	check(iw.snapshot().size() >= 1, "thrown items are kept for the save")
	# rats: real animated model; a hit kills one and leaves meat on the floor
	var rats := get_tree().get_nodes_in_group("rat")
	check(rats.size() > 0, "rats live on the deep floors (%d)" % rats.size())
	if rats.size() > 0:
		var rt: Node3D = rats[0]
		var ap := rt.find_child("AnimationPlayer", true, false) as AnimationPlayer
		check(ap != null and ap.has_animation("run") and ap.has_animation("idle"), "rat has run and idle animations")
		var n0: int = iw.get_child_count()
		rt.call("take_hit", 20.0, Vector3.FORWARD)
		await frames(3)
		check(iw.get_child_count() == n0 + 1, "a killed rat drops raw meat")
	# combat: a crawler comes in the dark, strikes (hurts, does not kill outright), dies to blows
	Game.inventory.light_on = false
	var cr := Crawler.new()
	cr.player = player
	cr.lighting = root.lighting
	cr.s = StairPath.project(player.global_position) + 0.6
	root.monsters.add_child(cr)
	cr.global_position = StairPath.point(cr.s)
	var hp0 := Game.stats.health
	await get_tree().create_timer(2.5).timeout
	check(Game.stats.health < hp0 and not Game.dead, "a crawler strikes: health %.0f -> %.0f, still alive" % [hp0, Game.stats.health])
	Game.stats.health = 100.0
	for i in 2:
		cr.take_hit(30.0, Vector3.FORWARD)
	check(cr.dead, "two crowbar blows kill a crawler")
	check(get_tree().get_nodes_in_group("monster").is_empty(), "a dead monster no longer counts")
	cr.queue_free()
	for kind in [Flickerer, Painter]:
		var mm: Monster = kind.new()
		mm.player = player
		mm.lighting = root.lighting
		mm.s = StairPath.project(player.global_position) + 6.0
		root.monsters.add_child(mm)
		mm.take_hit(20.0, Vector3.FORWARD)
		check(not mm.dead and mm.hp < 200.0, "%s takes a hit and keeps standing" % mm.get_class())
		mm.queue_free()
	await frames(3)
	# building: a barricade across flight A, made of boards; a crawler below has to break it
	var bw: BuildWorld = root.get("builds")
	Game.inventory.add("hammer")
	Game.inventory.add("plank", 6)
	Game.inventory.add("nails", 12)
	player.global_position = Vector3(2.2, 0.1, 0.9)
	player.rotation.y = PI
	player.look_pitch = deg_to_rad(-35)
	player.head.rotation.x = player.look_pitch
	await frames(5)
	player.build.enter()
	await frames(5)
	check(player.build._valid, "a barricade fits on flight A (%s)" % player.build._why)
	var planks0 := Game.inventory.count("plank")
	player.build.try_place()
	await get_tree().create_timer(1.2).timeout
	player.build.leave()
	var built := get_tree().get_nodes_in_group("built")
	check(built.size() == 1, "the barricade stands (%d)" % built.size())
	check(Game.inventory.count("plank") == planks0 - 3, "it used three planks")
	if built.size() == 1:
		var bar: BuiltPiece = built[0]
		check(bar.on_path and bar.blocks(), "the barricade blocks the stair path (s=%.2f)" % bar.path_s)
		check(Game.flags.get("built", {}).size() == 1, "the barricade is kept for the save")
		var cr2 := Crawler.new()
		cr2.player = player
		cr2.lighting = root.lighting
		cr2.s = bar.path_s + 2.5
		root.monsters.add_child(cr2)
		cr2.global_position = StairPath.point(cr2.s)
		Game.inventory.light_on = false
		player.global_position = StairPath.point(bar.path_s - 1.2) + Vector3(0, 0.1, 0)
		var hp_bar := bar.hp
		await get_tree().create_timer(4.0).timeout
		check(cr2.s > bar.path_s + 0.3, "the crawler stops at the barricade (s %.2f vs %.2f)" % [cr2.s, bar.path_s])
		check(is_instance_valid(bar) and bar.hp < hp_bar, "it is breaking the barricade (hp %.0f)" % (bar.hp if is_instance_valid(bar) else -1.0))
		check(Game.stats.health >= 99.0, "the player behind the boards is not hurt")
		cr2.queue_free()
		if is_instance_valid(bar):
			player.crouching = true
			bar.interact(player)
			player.crouching = false
		await frames(3)
		check(get_tree().get_nodes_in_group("built").is_empty() and (Game.flags["built"] as Dictionary).values().all(func(a): return (a as Array).is_empty()), "crouch + E takes it apart")
	# furniture on the mid landing (1.5 m deep): the bed lies across the view, the shelf goes flush to the wall
	Game.inventory.add("plank", 6)
	Game.inventory.add("nails", 8)
	Game.inventory.add("rag", 2)
	var ym := -Dims.HALF
	for job in [["bed", Vector3(1.0, ym + 0.05, 5.0), Vector3(1.0, ym, 5.85)],
			["shelf", Vector3(2.0, ym + 0.05, 5.2), Vector3(2.35, ym + 0.5, 6.4)]]:
		var feet: Vector3 = job[1]
		var d: Vector3 = job[2] - (feet + Vector3(0, 1.62, 0))
		player.global_position = feet
		player.velocity = Vector3.ZERO
		player.rotation.y = atan2(-d.x, -d.z)
		player.look_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		player.head.rotation.x = player.look_pitch
		player.build.idx = BuildPieces.ORDER.find(job[0])
		player.build.enter()
		await frames(5)
		player.global_position = feet
		await frames(2)
		check(player.build._valid, "a %s fits on the mid landing (%s)" % [job[0], player.build._why])
		player.build.try_place()
		await get_tree().create_timer(1.2).timeout
		player.build.leave()
	var furn := get_tree().get_nodes_in_group("built")
	check(furn.size() == 2, "bed and shelf stand (%d)" % furn.size())
	for b in furn:
		(b as BuiltPiece).dismantle()
	await frames(3)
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
