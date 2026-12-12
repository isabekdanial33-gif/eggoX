class_name Items
## Item database. Effects are applied by Inventory.use(); weapons by Player.
## kind: food | drink | light | weapon | tool | material | lore | wear | medical | placeable | junk
## model: "ph:<poly haven id>" (assets/models/ph, CC0), "prop:<name>" (assets/models/props), "" = simple box
##   parts: only these mesh nodes of the model ("name*" = prefix), scale: model scale, size: box size if no model
## stack: how many fit in one slot. weight: kg (throw / physics).
## weapon: dmg (hit points), rate (s per swing), reach (m). tool flags: pry, chop, saw, hammer, cut, opener.

const DB := {
	# --- special
	"jacket":        {"name": "Куртка", "kind": "wear", "stack": 1, "size": Vector3(0.45, 0.12, 0.35), "color": Color(0.05, 0.05, 0.06),
		"desc": "Твоя. Единственное, что держит тепло."},
	"note":          {"name": "Записка", "kind": "lore", "size": Vector3(0.15, 0.003, 0.2), "color": Color(0.86, 0.84, 0.78)},
	# --- food
	"snack_bar":     {"name": "Батончик", "kind": "food", "hunger": 18, "stack": 8, "size": Vector3(0.12, 0.02, 0.04), "color": Color(0.45, 0.1, 0.08),
		"desc": "Шоколадный батончик. Помятый."},
	"crackers":      {"name": "Сухарики", "kind": "food", "hunger": 12, "thirst": -6, "stack": 8, "size": Vector3(0.12, 0.17, 0.04), "color": Color(0.85, 0.6, 0.1),
		"desc": "Солёные. Пить захочется."},
	"noodles":       {"name": "Лапша б/п", "kind": "food", "hunger": 25, "needs": "boiled_water", "stack": 6, "size": Vector3(0.1, 0.1, 0.1), "color": Color(0.8, 0.2, 0.1),
		"desc": "Нужна кипячёная вода."},
	"croissant":     {"name": "Круассан", "kind": "food", "hunger": 12, "risk": 0.1, "stack": 6, "model": "ph:croissant",
		"desc": "Из кофейни на первом этаже. Чёрствый."},
	"bread":         {"name": "Булка", "kind": "food", "hunger": 15, "risk": 0.35, "stack": 6, "model": "ph:hamburger_buns", "parts": ["hamburger_buns_02"],
		"desc": "Есть пятна плесени?"},
	"banana":        {"name": "Банан", "kind": "food", "hunger": 10, "stack": 6, "model": "ph:bananas", "parts": ["bananas_a"],
		"desc": "Почти чёрный, но ещё съедобный."},
	"apple":         {"name": "Яблоко", "kind": "food", "hunger": 8, "thirst": 4, "stack": 6, "model": "ph:food_apple_01"},
	"cheese":        {"name": "Плавленый сыр", "kind": "food", "hunger": 14, "stack": 6, "model": "ph:CheeseBox_01"},
	"canned_fish":   {"name": "Рыбные консервы", "kind": "food", "hunger": 30, "opener": true, "stack": 6,
		"model": "ph:russian_food_cans_01", "parts": ["russian_food_cans_01_can_fish"], "desc": "Нужно чем-то открыть: нож, лом, отвёртка."},
	"condensed_milk": {"name": "Сгущёнка", "kind": "food", "hunger": 25, "sanity": 5, "opener": true, "stack": 6,
		"model": "ph:russian_food_cans_01", "parts": ["russian_food_cans_01_can_cond"], "desc": "Вкус детства. Нужно открыть."},
	"canned_beans":  {"name": "Фасоль", "kind": "food", "hunger": 28, "opener": true, "stack": 6,
		"model": "ph:long_life_food", "parts": ["long_life_food_beans"], "desc": "Банка. Нужно открыть."},
	"canned_tomatoes": {"name": "Томаты в банке", "kind": "food", "hunger": 14, "thirst": 10, "opener": true, "stack": 6,
		"model": "ph:long_life_food", "parts": ["long_life_food_tomatoes"]},
	"sardines":      {"name": "Сардины", "kind": "food", "hunger": 24, "thirst": -4, "stack": 6,
		"model": "ph:long_life_food", "parts": ["long_life_food_sardines"], "desc": "С ключом-открывашкой."},
	"rat_raw":       {"name": "Крыса (сырая)", "kind": "food", "hunger": 14, "risk": 0.7, "sanity": -6, "stack": 4, "model": "ph:street_rat", "scale": 2.4,
		"desc": "Лучше пожарить."},
	"rat_cooked":    {"name": "Крыса (жареная)", "kind": "food", "hunger": 22, "sanity": -2, "stack": 4, "model": "ph:street_rat", "scale": 2.4, "tint": Color(0.35, 0.2, 0.12),
		"desc": "Мясо. Просто мясо."},
	# --- drink
	"water_bottle":  {"name": "Бутылка воды", "kind": "drink", "thirst": 35, "returns": "empty_bottle", "stack": 6,
		"size": Vector3(0.065, 0.22, 0.065), "color": Color(0.55, 0.7, 0.8), "desc": "0,5 л."},
	"empty_bottle":  {"name": "Пустая бутылка", "kind": "junk", "stack": 6, "size": Vector3(0.065, 0.22, 0.065), "color": Color(0.7, 0.78, 0.82)},
	"water_jug":     {"name": "Бутыль воды", "kind": "drink", "thirst": 30, "uses": 5, "returns": "empty_jug", "stack": 1, "weight": 4.0,
		"model": "ph:plastic_bottle_gallon", "desc": "Четыре литра. Хватит на несколько дней."},
	"empty_jug":     {"name": "Пустая бутыль", "kind": "material", "stack": 2, "model": "ph:plastic_bottle_gallon", "desc": "Можно набрать воды в протечке."},
	"long_life_milk": {"name": "Молоко", "kind": "drink", "thirst": 25, "hunger": 8, "stack": 4,
		"model": "ph:long_life_food", "parts": ["long_life_food_milk"], "desc": "Долгого хранения. Срок вышел давно."},
	"thermos":       {"name": "Термос с чаем", "kind": "drink", "thirst": 30, "sanity": 8, "stack": 1, "model": "ph:plastic_thermos",
		"desc": "Ещё тёплый. Кто-то здесь был недавно."},
	"dirty_water":   {"name": "Мутная вода", "kind": "drink", "thirst": 30, "risk": 0.45, "returns": "bucket_clean", "stack": 2,
		"model": "prop:paint_can_open", "desc": "Из протечки. Лучше вскипятить."},
	"boiled_water":  {"name": "Кипячёная вода", "kind": "drink", "thirst": 30, "returns": "bucket_clean", "stack": 2,
		"model": "prop:paint_can_open", "desc": "Тёплая, пахнет дымом."},
	"bucket_dirty":  {"name": "Банка из-под краски", "kind": "material", "stack": 2, "model": "prop:paint_can_open",
		"desc": "Внутри засохшая краска. Отмыть растворителем."},
	"bucket_clean":  {"name": "Чистая банка", "kind": "material", "stack": 2, "model": "prop:paint_can_open", "desc": "Можно набрать воду."},
	# --- light
	"matches":       {"name": "Спички", "kind": "light", "charges": 20, "stack": 5, "size": Vector3(0.05, 0.015, 0.035), "color": Color(0.75, 0.55, 0.2),
		"desc": "Одна спичка — несколько секунд света."},
	"lighter":       {"name": "Зажигалка", "kind": "light", "charges": 240, "stack": 3, "model": "ph:vintage_lighter", "desc": "Газ на исходе."},
	"flashlight":    {"name": "Фонарик", "kind": "light", "needs": "battery", "stack": 1, "model": "ph:small_plastic_torch", "desc": "Нужны батарейки."},
	"big_flashlight": {"name": "Старый фонарь", "kind": "light", "needs": "battery", "stack": 1, "model": "ph:vintage_flashlight",
		"desc": "Тяжёлый, бьёт далеко. Батарейки ест быстро."},
	"battery":       {"name": "Батарейки", "kind": "material", "charges": 300, "stack": 10, "size": Vector3(0.03, 0.05, 0.015), "color": Color(0.1, 0.1, 0.1),
		"desc": "Пара АА. На ~5 часов света."},
	"torch":         {"name": "Факел", "kind": "light", "charges": 45, "stack": 3, "size": Vector3(0.05, 0.5, 0.05), "color": Color(0.35, 0.22, 0.12),
		"desc": "Поручень, тряпка, растворитель. Отгоняет тех, кто боится света."},
	"oil_lamp":      {"name": "Керосиновая лампа", "kind": "light", "needs": "kerosene", "stack": 1, "model": "ph:vintage_oil_lamp", "scale": 0.5,
		"desc": "Светит во все стороны. Нужен керосин."},
	"kerosene":      {"name": "Керосин", "kind": "material", "charges": 600, "stack": 2, "weight": 2.0, "model": "ph:oil_tin",
		"desc": "Топливо для лампы. Хорошо горит."},
	"lightbulb":     {"name": "Лампочка", "kind": "junk", "stack": 6, "model": "ph:lightbulb_01", "desc": "Целая. Где-то же она горела."},
	# --- weapons and tools
	"rebar":         {"name": "Арматура", "kind": "weapon", "dmg": 24, "rate": 0.85, "reach": 1.6, "pry": true, "opener": true, "stack": 1, "weight": 2.0,
		"size": Vector3(0.025, 0.9, 0.025), "color": Color(0.32, 0.2, 0.12), "desc": "Лом, оружие, открывашка."},
	"crowbar":       {"name": "Лом", "kind": "weapon", "dmg": 30, "rate": 0.9, "reach": 1.5, "pry": true, "opener": true, "stack": 1, "weight": 2.5,
		"model": "ph:crowbar_01", "desc": "Вскрывает ящики, отрывает поручни. Бьёт сильно."},
	"hammer":        {"name": "Молоток", "kind": "weapon", "dmg": 18, "rate": 0.55, "reach": 1.2, "hammer": true, "stack": 1, "weight": 1.0,
		"model": "ph:cross_pein_hammer", "desc": "Нужен для стройки."},
	"hatchet":       {"name": "Топорик", "kind": "weapon", "dmg": 34, "rate": 0.8, "reach": 1.3, "chop": true, "pry": true, "stack": 1, "weight": 1.2,
		"model": "ph:hatchet", "desc": "Рубит ящики и поручни на доски."},
	"machete":       {"name": "Мачете", "kind": "weapon", "dmg": 38, "rate": 0.75, "reach": 1.6, "cut": true, "chop": true, "stack": 1, "weight": 1.0,
		"model": "ph:machete"},
	"bat":           {"name": "Бита", "kind": "weapon", "dmg": 30, "rate": 0.85, "reach": 1.7, "stack": 1, "weight": 1.0, "model": "ph:baseball_bat"},
	"nail_bat":      {"name": "Бита с гвоздями", "kind": "weapon", "dmg": 44, "rate": 0.9, "reach": 1.7, "stack": 1, "weight": 1.2, "model": "ph:baseball_bat",
		"tint": Color(0.55, 0.45, 0.4), "desc": "Самодельная. Страшная."},
	"pipe_wrench":   {"name": "Газовый ключ", "kind": "weapon", "dmg": 26, "rate": 0.8, "reach": 1.3, "stack": 1, "weight": 1.8, "model": "ph:pipe_wrench"},
	"sledgehammer":  {"name": "Кувалда", "kind": "weapon", "dmg": 60, "rate": 1.6, "reach": 1.6, "pry": true, "stack": 1, "weight": 5.0,
		"model": "ph:sledgehammer_01", "desc": "Медленно. Ломает кладку."},
	"knife":         {"name": "Нож", "kind": "weapon", "dmg": 16, "rate": 0.4, "reach": 1.1, "cut": true, "opener": true, "stack": 1, "weight": 0.2,
		"model": "ph:fish_knife", "desc": "Режет, открывает банки."},
	"spear":         {"name": "Копьё", "kind": "weapon", "dmg": 36, "rate": 0.85, "reach": 2.2, "stack": 1, "weight": 2.2,
		"size": Vector3(0.03, 1.6, 0.03), "color": Color(0.3, 0.22, 0.15), "desc": "Арматура, нож и изолента. Держит на расстоянии."},
	"screwdriver":   {"name": "Отвёртка", "kind": "weapon", "dmg": 10, "rate": 0.45, "reach": 1.0, "opener": true, "stack": 1, "weight": 0.2, "model": "ph:screwdriver"},
	"trowel":        {"name": "Мастерок", "kind": "weapon", "dmg": 9, "rate": 0.5, "reach": 1.0, "stack": 1, "weight": 0.4, "model": "ph:trowel_01"},
	"pliers":        {"name": "Плоскогубцы", "kind": "tool", "stack": 1, "model": "ph:pliers", "desc": "Гнуть проволоку, делать ловушки."},
	"bolt_cutters":  {"name": "Болторез", "kind": "tool", "stack": 1, "weight": 2.0, "model": "ph:bolt_cutters_01", "desc": "Перекусывает цепи и замки."},
	"saw":           {"name": "Ножовка", "kind": "tool", "saw": true, "stack": 1, "model": "ph:handsaw_wood", "desc": "Распилить брус на доски."},
	# --- medical
	"medkit":        {"name": "Аптечка", "kind": "medical", "health": 40, "stack": 2, "weight": 1.5, "model": "ph:medical_box", "scale": 0.6,
		"desc": "Бинты, таблетки."},
	"bandage":       {"name": "Пластырь", "kind": "medical", "health": 10, "stack": 8, "model": "ph:medical_tape"},
	"pills":         {"name": "Таблетки", "kind": "medical", "health": 10, "sickness": -1, "stack": 8, "size": Vector3(0.06, 0.02, 0.09), "color": Color(0.9, 0.9, 0.92),
		"desc": "От отравления."},
	"cigarettes":    {"name": "Сигареты", "kind": "medical", "sanity": 8, "stack": 5, "model": "ph:cigarette_pack", "desc": "Руки перестают дрожать."},
	# --- materials
	"wood":          {"name": "Деревянный брус", "kind": "material", "stack": 10, "weight": 1.5, "size": Vector3(0.05, 0.05, 0.9), "color": Color(0.36, 0.2, 0.1),
		"desc": "Отломан от поручня на стене. Горит, из него строят."},
	"plank":         {"name": "Доска", "kind": "material", "stack": 10, "weight": 2.0, "size": Vector3(0.15, 0.025, 1.2), "color": Color(0.6, 0.48, 0.32),
		"desc": "Для стройки: стены, баррикады, лежанка."},
	"nails":         {"name": "Гвозди", "kind": "material", "stack": 50, "size": Vector3(0.07, 0.04, 0.05), "color": Color(0.5, 0.5, 0.52),
		"desc": "Без них доски не держатся."},
	"rag":           {"name": "Тряпка", "kind": "material", "stack": 10, "size": Vector3(0.2, 0.02, 0.15), "color": Color(0.55, 0.5, 0.42)},
	"solvent":       {"name": "Растворитель", "kind": "material", "stack": 4, "model": "ph:multi_cleaner_bottle", "desc": "Горит. Отмывает краску."},
	"spray_paint":   {"name": "Баллончик краски", "kind": "material", "stack": 4, "model": "ph:spray_paint_bottles", "parts": ["spray_paint_bottles"],
		"desc": "Помечать этажи. С зажигалкой — огонь."},
	"duct_tape":     {"name": "Изолента", "kind": "material", "stack": 6, "size": Vector3(0.07, 0.03, 0.07), "color": Color(0.1, 0.1, 0.12)},
	"wire":          {"name": "Проволока", "kind": "material", "stack": 10, "size": Vector3(0.1, 0.03, 0.1), "color": Color(0.55, 0.45, 0.35)},
	"chalk":         {"name": "Мел", "kind": "tool", "stack": 10, "size": Vector3(0.08, 0.012, 0.012), "color": Color(0.95, 0.95, 0.92), "desc": "Метки на стенах."},
	"gloves":        {"name": "Рабочие перчатки", "kind": "wear", "stack": 1, "model": "ph:garden_gloves_01", "desc": "Крысы не прокусят. Поручни отрывать легче."},
	"gas_mask":      {"name": "Противогаз", "kind": "wear", "stack": 1, "model": "ph:old_gas_mask", "desc": "Внизу воздух плохой."},
	"boots":         {"name": "Резиновые сапоги", "kind": "wear", "stack": 1, "model": "ph:rubber_boots", "parts": ["rubber_boots_dirty_l", "rubber_boots_dirt_r"],
		"desc": "По воде шаги тише."},
	"notepad":       {"name": "Блокнот", "kind": "junk", "stack": 3, "model": "ph:office_notepads", "parts": ["office_notepads_yellow_pad"],
		"desc": "Чистый. Можно вести счёт дней."},
	"tape_measure":  {"name": "Рулетка", "kind": "junk", "stack": 2, "model": "ph:measuring_tape_01"},
	"rat_trap":      {"name": "Крысоловка", "kind": "placeable", "stack": 4, "model": "ph:mousetrap", "scale": 1.6, "desc": "Поставь у гнезда и жди."},
	"campfire_kit":  {"name": "Костёр (набор)", "kind": "placeable", "stack": 2, "size": Vector3(0.4, 0.15, 0.3), "color": Color(0.3, 0.2, 0.12),
		"desc": "Дрова и розжиг. Поставить на площадке."},
}

const KIND_NAME := {"food": "еда", "drink": "питьё", "light": "свет", "weapon": "оружие", "tool": "инструмент", "material": "материал",
	"lore": "записка", "wear": "одежда", "medical": "лечение", "placeable": "можно поставить", "junk": "хлам"}

static func name_of(id: String) -> String:
	return DB.get(id, {}).get("name", id)

static func info(id: String) -> Dictionary:
	return DB.get(id, {})

static func stack_of(id: String) -> int:
	return int(DB.get(id, {}).get("stack", 5))

static func is_weapon(id: String) -> bool:
	return DB.get(id, {}).get("kind", "") == "weapon"

## Any item in `inv` that has the tool flag (pry, chop, saw, hammer, cut, opener).
static func tool_with(flag: String, inv) -> String:
	for id in inv.items.keys():
		if DB.get(id, {}).get(flag, false):
			return id
	return ""

## Loot tables by depth zone: [id, weight]. Deeper = better tools, more food, more danger.
const LOOT := {
	"A": [["water_bottle", 4], ["croissant", 3], ["snack_bar", 3], ["crackers", 2], ["apple", 2], ["banana", 2], ["matches", 2], ["rag", 3],
		["chalk", 2], ["cigarettes", 2], ["spray_paint", 1], ["solvent", 2], ["duct_tape", 1], ["screwdriver", 1], ["trowel", 1], ["gloves", 1],
		["nails", 2], ["notepad", 1], ["lightbulb", 2], ["tape_measure", 1], ["bandage", 1]],
	"B": [["water_bottle", 3], ["snack_bar", 2], ["bread", 2], ["cheese", 2], ["condensed_milk", 1], ["crackers", 2], ["thermos", 1],
		["matches", 2], ["rag", 3], ["solvent", 2], ["duct_tape", 2], ["wire", 2], ["nails", 3], ["plank", 2], ["hammer", 1], ["saw", 1],
		["pliers", 1], ["knife", 1], ["flashlight", 1], ["battery", 2], ["kerosene", 1], ["bucket_dirty", 2], ["crowbar", 1], ["noodles", 1],
		["bandage", 2], ["spray_paint", 1]],
	"C": [["canned_beans", 3], ["canned_fish", 2], ["sardines", 2], ["water_jug", 2], ["bread", 1], ["noodles", 2], ["lighter", 1],
		["battery", 2], ["rebar", 2], ["crowbar", 1], ["hatchet", 1], ["pipe_wrench", 1], ["bat", 1], ["wire", 2], ["solvent", 2],
		["medkit", 1], ["pills", 1], ["bandage", 2], ["oil_lamp", 1], ["kerosene", 2], ["bolt_cutters", 1], ["nails", 2], ["plank", 2]],
	"D": [["canned_beans", 3], ["canned_tomatoes", 2], ["sardines", 2], ["long_life_milk", 2], ["condensed_milk", 2], ["water_jug", 2],
		["battery", 3], ["lighter", 2], ["medkit", 2], ["pills", 2], ["machete", 1], ["sledgehammer", 1], ["big_flashlight", 1],
		["gas_mask", 1], ["kerosene", 2], ["rebar", 1], ["torch", 1]],
	"E": [["canned_beans", 3], ["condensed_milk", 2], ["long_life_milk", 2], ["battery", 3], ["medkit", 3], ["lighter", 2], ["pills", 2],
		["machete", 1], ["big_flashlight", 1], ["boots", 1]],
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
