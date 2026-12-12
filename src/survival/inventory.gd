class_name Inventory
extends RefCounted
## Counts per item id + per-item charges (light fuel, batteries).

signal changed

const SLOTS := 24                # backpack + pockets: stacks, each up to Items.stack_of(id)
const HOTBAR := 6

var items: Dictionary = {}      # id -> count
var charges: Dictionary = {}    # id -> remaining minutes of light / uses
var notes: Array = []           # collected note texts
var light_on := false
var light_item := ""
var hotbar: Array = ["", "", "", "", "", ""]   # quick slots 1..6 (item ids)
var selected := 0                              # active quick slot (what is in your hand)

## Slots used by the current stacks.
func used_slots() -> int:
	var n := 0
	for id in items:
		n += ceili(float(items[id]) / maxf(1.0, Items.stack_of(id)))
	return n

## How many of `id` still fit.
func room_for(id: String) -> int:
	var st := maxi(1, Items.stack_of(id))
	var have: int = items.get(id, 0)
	var in_last := (st - have % st) % st
	return in_last + (SLOTS - used_slots()) * st

## Adds up to n (as many as fit); `ch` = fuel/uses carried in (-1 = new items). Returns how many were added.
func add(id: String, n: int = 1, ch := -1.0) -> int:
	var k := mini(n, room_for(id))
	if k <= 0:
		return 0
	items[id] = items.get(id, 0) + k
	var c: float = float(Items.info(id).get("charges", Items.info(id).get("uses", 0)))
	if ch >= 0.0:
		charges[id] = charges.get(id, 0.0) + ch * float(k) / float(n)
	elif c > 0:
		charges[id] = charges.get(id, 0.0) + c * k
	_auto_hotbar(id)
	changed.emit()
	return k

func remove(id: String, n: int = 1) -> bool:
	if items.get(id, 0) < n:
		return false
	var before: int = items[id]
	items[id] -= n
	if charges.has(id) and before > 0:
		charges[id] = charges[id] * float(items[id]) / float(before)
	if items[id] <= 0:
		items.erase(id)
		charges.erase(id)
		for i in HOTBAR:
			if hotbar[i] == id:
				hotbar[i] = ""
	changed.emit()
	return true

## Takes n items out (for dropping); returns the fuel/uses that leave with them.
func take(id: String, n: int = 1) -> float:
	var have: int = items.get(id, 0)
	if have < n or n <= 0:
		return -1.0
	var ch := -1.0
	if charges.has(id):
		ch = charges[id] * float(n) / float(have)
	remove(id, n)
	return ch

func _auto_hotbar(id: String) -> void:
	if id in hotbar:
		return
	if not Items.info(id).get("kind", "") in ["weapon", "tool", "light", "placeable", "medical"]:
		return
	for i in HOTBAR:
		if hotbar[i] == "":
			hotbar[i] = id
			return

func held() -> String:
	return hotbar[selected] if selected >= 0 and selected < HOTBAR else ""

func set_hotbar(slot: int, id: String) -> void:
	for i in HOTBAR:
		if hotbar[i] == id:
			hotbar[i] = ""
	hotbar[slot] = id
	changed.emit()

func count(id: String) -> int:
	return items.get(id, 0)

func has(id: String) -> bool:
	return count(id) > 0

## Best available light source, or "".
func pick_light() -> String:
	for id in ["big_flashlight", "flashlight"]:
		if has(id) and charges.get("battery", 0.0) > 0.0:
			return id
	if has("oil_lamp") and charges.get("kerosene", 0.0) > 0.0:
		return "oil_lamp"
	for id in ["torch", "lighter", "matches"]:
		if has(id) and charges.get(id, 0.0) > 0.0:
			return id
	return ""

## The fuel a light source burns.
static func fuel_of(id: String) -> String:
	return Items.info(id).get("needs", id)

## Consume light fuel for `minutes` of in-game time. Returns false when it ran out.
func burn_light(minutes: float) -> bool:
	if not light_on or light_item == "":
		return false
	var fuel_id := fuel_of(light_item)
	if light_item == "big_flashlight":
		minutes *= 1.6
	charges[fuel_id] = charges.get(fuel_id, 0.0) - minutes
	if charges[fuel_id] <= 0.0:
		charges[fuel_id] = 0.0
		if fuel_id in ["torch", "matches"]:
			remove(fuel_id, count(fuel_id))
		elif fuel_id in ["battery", "kerosene"]:
			remove(fuel_id, count(fuel_id))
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
			if it.get("opener", false) and Items.tool_with("opener", self) == "":
				return "Нечем открыть. Нужен нож, отвёртка или лом."
			if it.has("needs"):
				remove(it["needs"])
			if it.has("uses"):
				charges[id] = charges.get(id, float(it["uses"])) - 1.0
				if charges[id] <= 0.01:
					remove(id)
					if it.has("returns"):
						add(it["returns"])
				changed.emit()
			else:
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
			st.sanity = clampf(st.sanity + it.get("sanity", 0), 0, 100)
			if it.get("sickness", 0) < 0:
				st.sickness = 0
			return ""
		"light":
			if it.has("needs") and charges.get(it["needs"], 0.0) <= 0.0:
				return "Нужно: %s" % Items.name_of(it["needs"])
			light_item = id
			light_on = true
			changed.emit()
			return ""
		"lore":
			return "note"
	return "Это нельзя использовать так."

func to_dict() -> Dictionary:
	return {"items": items, "charges": charges, "notes": notes, "hotbar": hotbar, "selected": selected}

func from_dict(d: Dictionary) -> void:
	items = d.get("items", {})
	charges = d.get("charges", {})
	notes = d.get("notes", [])
	var hb: Array = d.get("hotbar", [])
	hotbar = ["", "", "", "", "", ""]
	for i in mini(hb.size(), HOTBAR):
		hotbar[i] = String(hb[i])
	selected = int(d.get("selected", 0))
	for k in items.keys():
		items[k] = int(items[k])
	changed.emit()
