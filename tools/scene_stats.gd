extends Node
## Headless: what the renderer would have to draw around the player (no GPU needed).
## godot --headless --path . res://tools/scene_stats.tscn -- [floor]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var fl := int(a[0]) if a.size() > 0 else -14
	Settings.quality = "ultra"
	Game.new_game(777)
	Game.flags["intro_done"] = true
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await get_tree().process_frame
	root._teleport(fl)
	for i in 60:
		await get_tree().process_frame
	var floors := {}
	var meshes := 0
	var surfaces := 0
	var tris := 0
	var by_floor := {}
	var shadow_casters := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		meshes += 1
		surfaces += m.mesh.get_surface_count()
		if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_casters += 1
		var t := 0
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		tris += t
		var f := m.get_path().get_concatenated_names()
		var key := "other"
		for part in String(f).split("/"):
			if part.begins_with("Floor_"):
				key = part
		if not by_floor.has(key):
			by_floor[key] = [0, 0, 0]
		by_floor[key][0] += 1
		by_floor[key][1] += m.mesh.get_surface_count()
		by_floor[key][2] += t
	print("STATS meshes ", meshes, " surfaces ", surfaces, " triangles ", tris, " shadow casters ", shadow_casters)
	var keys := by_floor.keys()
	keys.sort()
	for k in keys:
		print("STATS   ", k, " meshes ", by_floor[k][0], " surfaces ", by_floor[k][1], " tris ", by_floor[k][2])
	var omni := 0
	var omni_sh := 0
	var omni_vis := 0
	for l in root.find_children("*", "Light3D", true, false):
		var li := l as Light3D
		omni += 1
		if li.is_visible_in_tree() and li.light_energy > 0.001:
			omni_vis += 1
			if li.shadow_enabled:
				omni_sh += 1
	print("STATS lights ", omni, " visible ", omni_vis, " with shadows ", omni_sh)
	print("STATS reflection probes ", root.find_children("*", "ReflectionProbe", true, false).size(), " decals ", root.find_children("*", "Decal", true, false).size(),
		" particles ", root.find_children("*", "GPUParticles3D", true, false).size() + root.find_children("*", "CPUParticles3D", true, false).size(),
		" label3d ", root.find_children("*", "Label3D", true, false).size(), " fog volumes ", root.find_children("*", "FogVolume", true, false).size())
	get_tree().quit()
