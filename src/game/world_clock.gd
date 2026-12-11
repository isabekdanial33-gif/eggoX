class_name WorldClock
extends RefCounted
## In-game time. One in-game day = 40 real minutes. Time can be accelerated (sleep / wait).
## Starts on day 1 at 17:11 — the moment the door shut.

const REAL_SEC_TO_GAME_MIN := 1440.0 / (40.0 * 60.0)   # 0.6 game-min per real second
const START_MIN := 17 * 60 + 11

var total_min := float(START_MIN)
var scale := 1.0

func advance_real(delta: float) -> float:
	var m := delta * REAL_SEC_TO_GAME_MIN * scale
	total_min += m
	return m

func advance_minutes(m: float) -> void:
	total_min += m

func day() -> int: return int(total_min / 1440.0) + 1
func hour() -> int: return int(fmod(total_min, 1440.0) / 60.0)
func minute() -> int: return int(fmod(total_min, 60.0))
func years() -> float: return (total_min - START_MIN) / (1440.0 * 365.0)
func is_night() -> bool:
	var h := hour()
	return h >= 22 or h < 6
func text() -> String: return "День %d, %02d:%02d" % [day(), hour(), minute()]
