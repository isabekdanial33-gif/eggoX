extends Node
## Отладка без окна: что за видимые объекты стоят на луче взгляда.
## godot --headless --path . res://tools/probe.tscn -- <этаж> <глаз x,y,z> <цель x,y,z>   (координаты этажа)
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var fl := int(a[0]) if a.size() > 0 else -14
	var eye := _v(a[1]) if a.size() > 1 else Vector3(2.2, 1.6, 0.4)
	var at := _v(a[2]) if a.size() > 2 else Vector3(1.0, 0.6, 3.6)
	Game.new_game(777)
	Game.flags["intro_done"] = true
	var root: Node3D = load("res://scenes/game.tscn").instantiate()
	add_child(root)
	await get_tree().process_frame
	root._teleport(fl)
	for i in 30:
		await get_tree().process_frame
	var y0 := fl * Dims.FH
	eye.y += y0
	at.y += y0
	var dir := (at - eye).normalized()
	var hits := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		var box := m.global_transform * m.get_aabb()
		for s in range(2, 30):
			var p := eye + dir * (s * 0.1)
			if box.has_point(p):
				hits[m.get_path()] = "%.1f m  size %s  pos %s" % [s * 0.1, box.size, box.position]
				break
	for k in hits:
		print("HIT ", k, "  ", hits[k])
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m2 := mi as MeshInstance3D
		if not m2.is_visible_in_tree() or m2.mesh == null:
			continue
		var bx := m2.global_transform * m2.get_aabb()
		var c := bx.get_center()
		if c.distance_to(eye) < 3.2 and bx.size.x < 1.3 and bx.size.y < 1.3 and bx.size.z < 1.3 and (c - eye).normalized().dot(dir) > 0.5:
			print("NEAR ", m2.get_path(), " center ", c - Vector3(0, y0, 0), " size ", bx.size, " mesh ", m2.mesh.get_class())
	var fnode: Node = root.streamer.get_floor(fl)
	for n in fnode.find_children("*", "Node3D", true, false):
		var sp: String = n.scene_file_path
		if sp.contains("props/") or sp.contains("/ph/"):
			var mats := []
			for mm in n.find_children("*", "MeshInstance3D", true, false):
				var mt: Material = (mm as MeshInstance3D).get_surface_override_material(0)
				if mt == null and (mm as MeshInstance3D).mesh:
					mt = (mm as MeshInstance3D).mesh.surface_get_material(0)
				mats.append(mt.resource_name if mt else "none")
				if mt is ShaderMaterial:
					mats.append("lm=" + str((mt as ShaderMaterial).get_shader_parameter("use_lightmap")))
			var gb := AABB()
			var first := true
			for mm in n.find_children("*", "MeshInstance3D", true, false):
				var bb: AABB = (mm as MeshInstance3D).global_transform * (mm as MeshInstance3D).get_aabb()
				gb = bb if first else gb.merge(bb)
				first = false
			print("PROP ", sp.get_file(), " parent ", n.get_parent().name, " global ", (n as Node3D).global_position - Vector3(0, y0, 0), " aabb(local to floor) ", AABB(gb.position - Vector3(0, y0, 0), gb.size), " ", mats.slice(0, 2))
	get_tree().quit()

func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))
