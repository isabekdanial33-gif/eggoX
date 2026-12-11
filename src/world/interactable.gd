class_name Interactable
extends StaticBody3D
## Anything the player can use with [E]. Lives on physics layer 2 (raycast) and
## optionally layer 1 (blocks movement).

@export var prompt := "Использовать"
var enabled := true

func _init() -> void:
	collision_layer = 2
	collision_mask = 0

func set_blocking(b: bool) -> void:
	collision_layer = 3 if b else 2

func get_prompt(_player: Node) -> String:
	return prompt if enabled else ""

func interact(_player: Node) -> void:
	pass

func add_box_shape(size: Vector3, offset := Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = offset
	add_child(cs)
	return cs
