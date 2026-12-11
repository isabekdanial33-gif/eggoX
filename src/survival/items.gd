class_name Items
## Item database. Effects are applied by Inventory.use().
## kind: food | drink | light | tool | material | lore | wear | medical | placeable

const DB := {
	"jacket":        {"name": "Куртка", "kind": "wear", "desc": "Твоя. Единственное, что держит тепло."},
	"snack_bar":     {"name": "Батончик", "kind": "food", "hunger": 18, "desc": "Шоколадный батончик. Помятый."},
	"crackers":      {"name": "Сухарики", "kind": "food", "hunger": 12, "thirst": -6, "desc": "Солёные. Пить захочется."},
	"noodles":       {"name": "Лапша б/п", "kind": "food", "hunger": 25, "needs": "boiled_water", "desc": "Нужна кипячёная вода."},
	"canned_stew":   {"name": "Тушёнка", "kind": "food", "hunger": 40, "needs_tool": "rebar", "desc": "Чем-то нужно открыть."},
	"bread":         {"name": "Хлеб", "kind": "food", "hunger": 15, "risk": 0.35, "desc": "Есть пятна плесени?"},
	"rat_raw":       {"name": "Крыса (сырая)", "kind": "food", "hunger": 14, "risk": 0.7, "sanity": -6, "desc": "Лучше пожарить."},
	"rat_cooked":    {"name": "Крыса (жареная)", "kind": "food", "hunger": 22, "sanity": -2, "desc": "Мясо. Просто мясо."},
	"water_bottle":  {"name": "Бутылка воды", "kind": "drink", "thirst": 35, "returns": "empty_bottle", "desc": "0,5 л."},
	"dirty_water":   {"name": "Вода из протечки", "kind": "drink", "thirst": 30, "risk": 0.45, "returns": "bucket_clean", "desc": "Мутная. Лучше вскипятить."},
	"boiled_water":  {"name": "Кипячёная вода", "kind": "drink", "thirst": 30, "returns": "bucket_clean", "desc": "Тёплая, пахнет дымом."},
	"empty_bottle":  {"name": "Пустая бутылка", "kind": "material"},
	"bucket_dirty":  {"name": "Банка из-под краски", "kind": "material", "desc": "Внутри засохшая краска. Отмыть растворителем."},
	"bucket_clean":  {"name": "Чистая банка", "kind": "material", "desc": "Можно собрать воду."},
	"matches":       {"name": "Спички", "kind": "light", "charges": 20, "burn_min": 1.0, "desc": "Одна спичка — несколько секунд света."},
	"lighter":       {"name": "Зажигалка", "kind": "light", "charges": 240, "burn_min": 1.0, "desc": "Газ на исходе."},
	"flashlight":    {"name": "Фонарик", "kind": "light", "needs": "battery", "desc": "Нужны батарейки."},
	"battery":       {"name": "Батарейки", "kind": "material", "charges": 300, "desc": "Пара АА. На ~5 часов света."},
	"torch":         {"name": "Факел", "kind": "light", "charges": 45, "burn_min": 1.0, "desc": "Поручень, тряпка, растворитель."},
	"wood":          {"name": "Деревянный брус", "kind": "material", "desc": "Отломан от поручня на стене."},
	"rag":           {"name": "Тряпка", "kind": "material"},
	"solvent":       {"name": "Растворитель", "kind": "material", "desc": "Горит. Отмывает краску."},
	"duct_tape":     {"name": "Изолента", "kind": "material"},
	"wire":          {"name": "Проволока", "kind": "material"},
	"rebar":         {"name": "Арматура", "kind": "tool", "desc": "Лом, оружие, открывашка."},
	"rat_trap":      {"name": "Ловушка для крыс", "kind": "placeable", "desc": "Поставь у гнезда и жди."},
	"campfire_kit":  {"name": "Костёр (набор)", "kind": "placeable", "desc": "Дрова и розжиг. Поставить на площадке."},
	"medkit":        {"name": "Аптечка", "kind": "medical", "health": 40, "desc": "Бинты, таблетки."},
	"pills":         {"name": "Таблетки", "kind": "medical", "health": 10, "sickness": -1, "desc": "От отравления."},
	"chalk":         {"name": "Мел", "kind": "tool", "desc": "Метки на стенах."},
	"note":          {"name": "Записка", "kind": "lore"},
}

static func name_of(id: String) -> String:
	return DB.get(id, {}).get("name", id)

static func info(id: String) -> Dictionary:
	return DB.get(id, {})

## Loot tables by depth zone: [id, weight]
const LOOT := {
	"A": [["snack_bar", 3], ["water_bottle", 3], ["crackers", 2], ["matches", 1], ["rag", 2], ["chalk", 1]],
	"B": [["snack_bar", 3], ["water_bottle", 3], ["crackers", 2], ["bread", 2], ["matches", 2], ["rag", 3], ["solvent", 2],
		["duct_tape", 1], ["wire", 2], ["bucket_dirty", 2], ["battery", 1], ["flashlight", 1], ["noodles", 1]],
	"C": [["canned_stew", 3], ["water_bottle", 2], ["bread", 2], ["noodles", 2], ["lighter", 1], ["battery", 2], ["rebar", 2],
		["wire", 2], ["solvent", 2], ["medkit", 1], ["pills", 1], ["bucket_dirty", 2]],
	"D": [["canned_stew", 4], ["noodles", 2], ["battery", 3], ["lighter", 2], ["medkit", 2], ["pills", 2], ["rebar", 1], ["torch", 1]],
	"E": [["canned_stew", 3], ["battery", 3], ["medkit", 3], ["lighter", 2], ["pills", 2]],
}

static func roll(zone: String, rng: RandomNumberGenerator) -> String:
	var t: Array = LOOT.get(zone, LOOT["A"])
	var total := 0
	for e in t: total += e[1]
	var r := rng.randi_range(1, total)
	for e in t:
		r -= e[1]
		if r <= 0:
			return e[0]
	return t[0][0]
