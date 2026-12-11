class_name Crafting
## Simple recipes: inputs consumed, output added. "near" = requirement (fire).

const RECIPES := [
	{"out": "torch", "in": {"wood": 1, "rag": 1, "solvent": 1}, "label": "Факел"},
	{"out": "campfire_kit", "in": {"wood": 3, "solvent": 1}, "label": "Костёр (набор)"},
	{"out": "rat_trap", "in": {"wire": 1, "wood": 1}, "label": "Ловушка для крыс"},
	{"out": "bucket_clean", "in": {"bucket_dirty": 1, "rag": 1, "solvent": 1}, "label": "Отмыть банку"},
	{"out": "rat_cooked", "in": {"rat_raw": 1}, "near": "fire", "label": "Пожарить крысу"},
	{"out": "boiled_water", "in": {"dirty_water": 1}, "near": "fire", "label": "Вскипятить воду"},
]

static func can_craft(r: Dictionary, inv: Inventory, near_fire: bool) -> bool:
	if r.get("near", "") == "fire" and not near_fire:
		return false
	for id in r["in"]:
		if inv.count(id) < r["in"][id]:
			return false
	return true

static func craft(r: Dictionary, inv: Inventory) -> void:
	for id in r["in"]:
		inv.remove(id, r["in"][id])
	inv.add(r["out"], 1)
