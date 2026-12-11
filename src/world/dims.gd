class_name Dims
## Stairwell template dimensions (metres). Godot axes: X = width, Y = up, Z = depth.
## Taken from the reference videos: U-shaped (switchback) stair, two flights per floor.

const W := 2.8            # inner width
const FW := 1.25          # flight width
const GAP := 0.36         # stair well gap between flights
const XB1 := FW           # flight B: x in [0, XB1]
const XA0 := FW + GAP     # flight A: x in [XA0, W]
const YL := 1.6           # floor landing depth (z in [0, YL])
const NST := 11           # risers per flight
const TR := 0.30          # tread
const RI := 0.15          # riser
const ZM0 := YL + TR * NST          # 4.9  mid landing start
const ZM1 := ZM0 + 1.5              # 6.4  back wall
const FH := RI * NST * 2            # 3.3  floor height
const HALF := FH * 0.5              # 1.65
const SLAB := 0.2
const WT := 0.15
const DOOR_X0 := 0.3
const DOOR_X1 := 1.3
const DOOR_H := 2.15
const RAIL_H := 0.95
const FLIGHT_LEN := sqrt((TR * NST) * (TR * NST) + HALF * HALF)

## Height of the walkable surface at local (x,z) for floor-local candidates.
## Returns heights (local to floor f) of every surface under that point.
static func surfaces_at(x: float, z: float) -> Array[float]:
	var r: Array[float] = []
	if z < YL:
		r.append(0.0)
	elif z > ZM0:
		r.append(-HALF)
	else:
		if x >= XA0 - 0.05:
			r.append(-0.5 * (z - YL))
		if x <= XB1 + 0.05:
			r.append(-HALF - 0.5 * (ZM0 - z))
	return r

## Floor index for a world-space height (feet).
static func floor_of(y: float) -> int:
	return roundi(y / FH)

## Depth zone letter for a floor index (0 = start floor, negative = down).
static func zone_of(f: int) -> String:
	var d := -f
	if d < 10: return "A"
	if d < 30: return "B"
	if d < 60: return "C"
	if d < 100: return "D"
	return "E"
