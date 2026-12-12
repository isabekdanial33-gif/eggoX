class_name WorldItem
extends RigidBody3D
## An item lying in the world: its real model, a physics box, [E] to pick it up.
## Thrown or dropped items tumble, knock and make noise (monsters that hunt by sound hear it).
## key != "": generated loot (once taken it never comes back); key == "": dropped by the player,
## kept by ItemWorld while its floor is unloaded.

const LAYER := 2 | 8          # interaction ray (2) + items (8)
var item := ""
var count := 1
var charges := -1.0           # fuel/uses travelling with this stack, -1 = fresh
var key := ""
var _impact_cd := 0.0
var _age := 0.0

static func make(id: String, n := 1, ch := -1.0) -> WorldItem:
	var w := WorldItem.new()
	w.item = id
	w.count = n
	w.charges = ch
	w.name = "Item_" + id
	return w

func _ready() -> void:
	add_to_group("world_item")
	collision_layer = LAYER
	collision_mask = 1 | 8
	var it := Items.info(item)
	mass = clampf(float(it.get("weight", 0.4)), 0.05, 8.0)
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.85
	pm.bounce = 0.12
	physics_material_override = pm
	angular_damp = 1.2
	linear_damp = 0.15
	add_child(ItemModels.instance(item))
	var sz := ItemModels.size(item).max(Vector3(0.03, 0.02, 0.03))
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	cs.position.y = sz.y * 0.5
	add_child(cs)
	body_entered.connect(_on_hit)

func _physics_process(delta: float) -> void:
	_age += delta
	_impact_cd -= delta
	# fell through a gap or out of the stairwell: stop it somewhere sane
	if global_position.y < -100000.0:
		queue_free()

func _on_hit(_b: Node) -> void:
	var v := linear_velocity.length()
	if v < 1.2 or _impact_cd > 0.0:
		return
	_impact_cd = 0.25
	var heavy := mass > 1.5
	Audio.play_at("debris_fall" if heavy else "pickup", global_position, clampf(-16.0 + v * 2.5, -16.0, 2.0), 0.2)
	Game.noise.emit(global_position, clampf(v / 6.0, 0.15, 1.2) * (1.4 if heavy else 1.0))

func get_prompt(_p: Node) -> String:
	var s := "Взять: " + Items.name_of(item)
	if count > 1:
		s += " ×%d" % count
	return s

func interact(_p: Node) -> void:
	var added := Game.inventory.add(item, count, charges)
	if added <= 0:
		Game.notify("Рюкзак полон.")
		return
	Audio.play_at("pickup", global_position, -4.0)
	Game.notify("+ %s%s" % [Items.name_of(item), (" ×%d" % added) if added > 1 else ""])
	if charges >= 0.0:
		charges *= float(count - added) / float(count)
	count -= added
	if count <= 0:
		if key != "":
			var t: Dictionary = Game.flags.get("taken", {})
			t[key] = true
			Game.flags["taken"] = t
		queue_free()

func to_dict() -> Dictionary:
	var p := global_position
	return {"id": item, "n": count, "c": charges, "p": [p.x, p.y, p.z], "r": global_rotation.y}
