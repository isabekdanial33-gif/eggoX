class_name Inventory
extends RefCounted
## Counts per item id + per-item charges (light fuel, batteries).

signal changed

var items: Dictionary = {}      # id -> count
var charges: Dictionary = {}    # id -> remaining minutes of light / uses
var notes: Array = []           # collected note texts
var light_on := false
var light_item := ""

func add(id: String, n: int = 1) -> void:
	items[id] = items.get(id, 0) + n
	var c: int = Items.info(id).get("charges", 0)
	if c > 0:
		charges[id] = charges.get(id, 0.0) + c * n
	changed.emit()

func remove(id: String, n: int = 1) -> bool:
	if items.get(id, 0) < n:
		return false
	items[id] -= n
	if items[id] <= 0:
		items.erase(id)
	changed.emit()
	return true

func count(id: String) -> int:
	return items.get(id, 0)

func has(id: String) -> bool:
	return count(id) > 0

## Best available light source, or "".
func pick_light() -> String:
	if has("flashlight") and charges.get("battery", 0.0) > 0.0:
		return "flashlight"
	for id in ["torch", "lighter", "matches"]:
		if has(id) and charges.get(id, 0.0) > 0.0:
			return id
	return ""

## Consume light fuel for `minutes` of in-game time. Returns false when it ran out.
func burn_light(minutes: float) -> bool:
	if not light_on or light_item == "":
		return false
	var fuel_id := "battery" if light_item == "flashlight" else light_item
	charges[fuel_id] = charges.get(fuel_id, 0.0) - minutes
	if charges[fuel_id] <= 0.0:
		charges[fuel_id] = 0.0
		if fuel_id in ["torch", "matches"]:
			remove(fuel_id, count(fuel_id))
		elif fuel_id == "battery":
			remove("battery", count("battery"))
		light_on = false
		light_item = ""
		changed.emit()
		return false
	return true

## Use an item. ctx: {stats: SurvivalStats, near_fire: bool}. Returns a message.
func use(id: String, ctx: Dictionary) -> String:
	var it := Items.info(id)
	var st: SurvivalStats = ctx.get("stats")
	if it.is_empty() or not has(id):
		return ""
	match it.get("kind", ""):
		"food", "drink":
			if it.has("needs") and not has(it["needs"]):
				return "Нужно: %s" % Items.name_of(it["needs"])
			if it.has("needs_tool") and not has(it["needs_tool"]):
				return "Нечем открыть."
			if it.has("needs"):
				remove(it["needs"])
			remove(id)
			if it.has("returns"):
				add(it["returns"])
			st.hunger = clampf(st.hunger + it.get("hunger", 0), 0, 100)
			st.thirst = clampf(st.thirst + it.get("thirst", 0), 0, 100)
			st.sanity = clampf(st.sanity + it.get("sanity", 0), 0, 100)
			if randf() < it.get("risk", 0.0):
				st.sickness = 1
				return "Желудок сводит…"
			return ""
		"medical":
			remove(id)
			st.health = clampf(st.health + it.get("health", 0), 0, 100)
			if it.get("sickness", 0) < 0:
				st.sickness = 0
			return ""
		"light":
			if id == "flashlight" and charges.get("battery", 0.0) <= 0.0:
				return "Нет батареек."
			light_item = id
			light_on = true
			changed.emit()
			return ""
		"lore":
			return "note"
	return "Это нельзя использовать так."

func to_dict() -> Dictionary:
	return {"items": items, "charges": charges, "notes": notes}

func from_dict(d: Dictionary) -> void:
	items = d.get("items", {})
	charges = d.get("charges", {})
	notes = d.get("notes", [])
	for k in items.keys():
		items[k] = int(items[k])
	changed.emit()
