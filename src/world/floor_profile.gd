class_name FloorProfile
extends RefCounted
## Everything random about one floor, derived deterministically from (world seed, epoch, floor).
## Same seed => same floor, so going back up shows the same place — until a rupture changes the epoch.

var f := 0
var depth := 0
var zone := "A"
var seed_value := 0
var wear := 0                 # 0 new .. 4 unfinished concrete
var story := "clean"          # clean | painters | smokers | camp | chase | empty
var landing := "normal"       # normal | leak | rat_nest | camp | generator
var number_text := "2"
var anomalies: Array[String] = []
var door_kind := "locked"     # locked | intro | knock_back | voice | brick | breathing | void | true_exit
var lamp_dead: Array[bool] = [false, false]
var lamp_faulty: Array[float] = [0.0, 0.0]
var containers := 0
var floor_pickups := 0
var note_id := -1
var is_true_floor := false

const WRITINGS := ["НЕ ВЕРЬ УЛИЦЕ", "ВНИЗ НЕЛЬЗЯ", "ОНО В ТЕМНОТЕ", "ты здесь уже был", "СЧИТАЙ ЭТАЖИ",
	"где моя куртка", "мама прости", "НЕ ОТКРЫВАЙ ЕМУ", "2 2 2 2 2", "свет = жизнь", "БЕГИ", "это не 2 этаж"]

static func _pick_w(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var total := 0.0
	for k in table: total += table[k]
	var r := rng.randf() * total
	for k in table:
		r -= table[k]
		if r <= 0.0:
			return k
	return table.keys()[0]

static func generate(fl: int) -> FloorProfile:
	var p := FloorProfile.new()
	p.f = fl
	p.depth = maxi(-fl, 0)
	p.zone = Dims.zone_of(fl)
	p.seed_value = Game.floor_seed(fl)
	var rng := RandomNumberGenerator.new()
	rng.seed = p.seed_value
	var d := p.depth

	if fl == 0 and Game.epoch == 0:
		p.door_kind = "intro"
		p.story = "painters"
		p.lamp_faulty = [0.05, 0.15]
		return p

	# wear
	var wear_t := {
		"A": {0: 0.6, 1: 0.4}, "B": {1: 0.4, 2: 0.5, 3: 0.1}, "C": {2: 0.3, 3: 0.4, 4: 0.3},
		"D": {3: 0.5, 4: 0.5}, "E": {4: 1.0}}
	var wt: Dictionary = wear_t[p.zone]
	var wt_s := {}
	for k in wt: wt_s[str(k)] = wt[k]
	p.wear = int(_pick_w(rng, wt_s))
	if fl > 0:
		p.wear = 0 if rng.randf() < 0.7 else 1

	# floor story
	var story_t := {
		"A": {"clean": 0.4, "painters": 0.35, "smokers": 0.25},
		"B": {"painters": 0.35, "smokers": 0.2, "camp": 0.1, "chase": 0.15, "clean": 0.2},
		"C": {"painters": 0.2, "camp": 0.25, "chase": 0.2, "empty": 0.15, "smokers": 0.2},
		"D": {"camp": 0.35, "chase": 0.25, "empty": 0.25, "painters": 0.15},
		"E": {"empty": 0.5, "camp": 0.3, "chase": 0.2}}
	p.story = _pick_w(rng, story_t[p.zone])

	# landing type
	var land_t := {
		"A": {"normal": 1.0},
		"B": {"normal": 0.7, "leak": 0.15, "rat_nest": 0.1, "generator": 0.05},
		"C": {"normal": 0.45, "leak": 0.2, "rat_nest": 0.2, "generator": 0.05, "camp": 0.1},
		"D": {"normal": 0.35, "leak": 0.2, "rat_nest": 0.25, "camp": 0.15, "generator": 0.05},
		"E": {"normal": 0.4, "leak": 0.25, "rat_nest": 0.25, "camp": 0.1}}
	p.landing = _pick_w(rng, land_t[p.zone])
	if p.story == "camp":
		p.landing = "camp"

	# lamps
	for i in 2:
		p.lamp_dead[i] = rng.randf() < clampf(0.1 + d * 0.008, 0.0, 0.7)
		p.lamp_faulty[i] = clampf(0.3 + d * 0.012, 0.0, 1.0) if rng.randf() < clampf(0.35 + d * 0.01, 0.0, 0.95) else 0.0
	if p.landing == "generator":
		p.lamp_dead = [false, false]
		p.lamp_faulty = [0.0, 0.0]

	# anomalies (none above the start floor except rare)
	var chance := clampf(0.04 + d * 0.012, 0.0, 0.8)
	if fl > 0:
		chance = 0.03
	var pool := [["wrong_number", 0], ["mirrored_exit", 3], ["bucket_center", 5], ["red_lamp", 8],
		["writing", 6], ["jacket_on_rail", 12], ["door_ajar_void", 15], ["no_number", 20], ["extra_writing", 25]]
	for i in 3:
		if rng.randf() < chance:
			var cand := pool.filter(func(e): return d >= e[1])
			var a: String = cand[rng.randi() % cand.size()][0]
			if not a in p.anomalies:
				p.anomalies.append(a)
	if "wrong_number" in p.anomalies:
		var opts := ["21", "22", "-2", "12", "20", "2 2", "?", str(-d), "222", "02"]
		p.number_text = opts[rng.randi() % opts.size()]
	if "no_number" in p.anomalies:
		p.number_text = ""

	# doors (false entrances)
	if d >= 10 and rng.randf() < clampf(0.15 + d * 0.004, 0.0, 0.5):
		var door_t := {"knock_back": 0.35, "brick": 0.25}
		if d >= 30: door_t["voice"] = 0.25
		if d >= 60: door_t["breathing"] = 0.2
		p.door_kind = _pick_w(rng, door_t)
	if "door_ajar_void" in p.anomalies:
		p.door_kind = "void"

	# loot
	var cmin := {"A": 1, "B": 1, "C": 2, "D": 2, "E": 2}
	var cmax := {"A": 2, "B": 3, "C": 3, "D": 4, "E": 4}
	p.containers = rng.randi_range(cmin[p.zone], cmax[p.zone])
	if fl > 0:
		p.containers = 0 if rng.randf() < 0.7 else 1
	p.floor_pickups = rng.randi_range(2, 4 if d > 5 else 3)
	if d >= 10 and rng.randf() < (0.5 if p.landing == "camp" else 0.15):
		p.note_id = rng.randi() % Game.NOTES_TOTAL
		if Game.inventory.notes.has(p.note_id):
			p.note_id = -1

	# the secret "real floor 2": no anomalies at all
	if Game.inventory.notes.size() >= Game.NOTES_TOTAL and Game.stats.sanity > 60.0 and d > 20 and rng.randf() < 0.1:
		p.is_true_floor = true
		p.anomalies.clear()
		p.number_text = "2"
		p.wear = 0
		p.story = "clean"
		p.landing = "normal"
		p.door_kind = "true_exit"
		p.lamp_dead = [false, false]
		p.lamp_faulty = [0.0, 0.0]
	return p

func describe() -> String:
	return "этаж %d  зона %s  износ %d  история %s  площадка %s  дверь %s  аномалии %s" % [
		f, zone, wear, story, landing, door_kind, ",".join(anomalies)]
