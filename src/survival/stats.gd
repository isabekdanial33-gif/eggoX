class_name SurvivalStats
extends RefCounted
## Hidden survival stats (0..100). No numbers on screen: the HUD shows them as
## vignette, breathing, shaking, voice lines.

var health := 100.0
var hunger := 85.0      # 100 = full
var thirst := 85.0
var energy := 80.0      # sleep
var warmth := 80.0
var sanity := 90.0
var sickness := 0       # 0/1 — food poisoning, fever

## Per in-game hour.
const HUNGER_RATE := 1.7      # ~2.5 days to starve
const THIRST_RATE := 2.6      # ~1.5 days
const ENERGY_RATE := 4.0      # ~20 h awake

## ctx: in_light, near_fire, jacket, depth, running, sleeping
func tick(minutes: float, ctx: Dictionary) -> void:
	var h := minutes / 60.0
	var run_k := 1.6 if ctx.get("running", false) else 1.0
	hunger = maxf(0.0, hunger - HUNGER_RATE * h * run_k)
	thirst = maxf(0.0, thirst - THIRST_RATE * h * run_k * (1.5 if sickness else 1.0))
	if ctx.get("sleeping", false):
		energy = minf(100.0, energy + 12.0 * h)
	else:
		energy = maxf(0.0, energy - ENERGY_RATE * h * run_k)
	# warmth drifts towards a target
	var depth: int = ctx.get("depth", 0)
	var target := 70.0 - clampf(depth * 0.25, 0.0, 35.0)
	if ctx.get("jacket", false): target += 25.0
	if ctx.get("near_fire", false): target = 100.0
	warmth = move_toward(warmth, clampf(target, 0, 100), 12.0 * h)
	# sanity: darkness and depth eat it, light/fire restore it
	var ds := -1.0 - depth * 0.02
	if ctx.get("in_light", false): ds += 1.6
	if ctx.get("near_fire", false): ds += 4.0
	if energy < 15.0: ds -= 2.0
	sanity = clampf(sanity + ds * h, 0.0, 100.0)
	# health
	var dmg := 0.0
	for v in [hunger, thirst, warmth]:
		if v <= 0.0: dmg += 4.0
	if sickness: dmg += 1.5
	if dmg > 0.0:
		health = maxf(0.0, health - dmg * h)
	elif hunger > 30 and thirst > 30 and warmth > 30:
		health = minf(100.0, health + 1.0 * h)
	if sickness and randf() < 0.04 * h:
		sickness = 0

func stamina_mult() -> float:
	return clampf(0.45 + 0.55 * minf(minf(hunger, thirst), energy) / 60.0, 0.45, 1.0)

## 0..1 how bad the player feels (drives screen effects).
func distress() -> float:
	var worst := minf(minf(hunger, thirst), minf(warmth, energy))
	return clampf(1.0 - minf(worst / 30.0, health / 50.0), 0.0, 1.0)

func to_dict() -> Dictionary:
	return {"health": health, "hunger": hunger, "thirst": thirst, "energy": energy,
		"warmth": warmth, "sanity": sanity, "sickness": sickness}

func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
	sickness = int(sickness)
