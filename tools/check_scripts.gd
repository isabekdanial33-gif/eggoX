extends Node
## godot --headless --path . res://tools/check_scripts.tscn  -> loads every script, reports failures.
func _ready() -> void:
	var bad := 0
	for p in _scan("res://src") + _scan("res://tests"):
		var s: Script = load(p)
		if s == null or not s.can_instantiate():
			bad += 1
			printerr("BAD: ", p)
	print("checked, bad=", bad)
	get_tree().quit(1 if bad else 0)

func _scan(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out += _scan(dir + "/" + d)
	return out
