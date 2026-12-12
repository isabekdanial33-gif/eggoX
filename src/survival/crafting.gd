class_name Crafting
## Simple recipes: inputs consumed, output added. "near" = requirement (fire).

## "tool": a tool flag that some item in the backpack must have (Items: saw, hammer, cut, pry). "n": output count.
const RECIPES := [
	{"out": "torch", "in": {"wood": 1, "rag": 1, "solvent": 1}, "label": "Факел"},
	{"out": "campfire_kit", "in": {"wood": 3, "solvent": 1}, "label": "Костёр (набор)"},
	{"out": "plank", "n": 2, "in": {"wood": 1}, "tool": "saw", "label": "Распилить брус на доски"},
	{"out": "spear", "in": {"rebar": 1, "knife": 1, "duct_tape": 1}, "label": "Копьё"},
	{"out": "nail_bat", "in": {"bat": 1, "nails": 10}, "tool": "hammer", "label": "Бита с гвоздями"},
	{"out": "bandage", "n": 2, "in": {"rag": 2}, "label": "Перевязка из тряпок"},
	{"out": "rat_trap", "in": {"wire": 1, "wood": 1}, "tool": "cut", "label": "Ловушка для крыс"},
	{"out": "bucket_clean", "in": {"bucket_dirty": 1, "rag": 1, "solvent": 1}, "label": "Отмыть банку"},
	{"out": "rat_cooked", "in": {"rat_raw": 1}, "near": "fire", "label": "Пожарить крысу"},
	{"out": "boiled_water", "in": {"dirty_water": 1}, "near": "fire", "label": "Вскипятить воду"},
]

static func can_craft(r: Dictionary, inv: Inventory, near_fire: bool) -> bool:
	if r.get("near", "") == "fire" and not near_fire:
		return false
	if r.has("tool") and Items.tool_with(r["tool"], inv) == "":
		return false
	for id in r["in"]:
		if inv.count(id) < r["in"][id]:
			return false
	return true

static func craft(r: Dictionary, inv: Inventory) -> void:
	for id in r["in"]:
		inv.remove(id, r["in"][id])
	inv.add(r["out"], int(r.get("n", 1)))
