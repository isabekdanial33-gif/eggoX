class_name StairPath
## The stairwell is topologically a line: s = distance walked downward from floor 0's landing.
## Monsters move along s; the player is projected onto it.

const LOCAL := [
	Vector3(1.4, 0.0, 0.8), Vector3(2.2, 0.0, Dims.YL), Vector3(2.2, -Dims.HALF, Dims.ZM0),
	Vector3(1.4, -Dims.HALF, 5.65), Vector3(0.62, -Dims.HALF, Dims.ZM0), Vector3(0.62, -Dims.FH, Dims.YL),
	Vector3(1.4, -Dims.FH, 0.8)]

static var _seg: Array[float] = []
static var _len := 0.0

static func _init_lengths() -> void:
	if _len > 0.0:
		return
	for i in LOCAL.size() - 1:
		var l: float = (LOCAL[i + 1] - LOCAL[i]).length()
		_seg.append(l)
		_len += l

static func floor_len() -> float:
	_init_lengths()
	return _len

static func point(s: float) -> Vector3:
	_init_lengths()
	var k := floori(s / _len)
	var local := s - k * _len
	var base := Vector3(0, -k * Dims.FH, 0)
	for i in _seg.size():
		if local <= _seg[i] or i == _seg.size() - 1:
			var t := clampf(local / _seg[i], 0.0, 1.0)
			return base + LOCAL[i].lerp(LOCAL[i + 1], t)
		local -= _seg[i]
	return base + LOCAL[0]

static func project(pos: Vector3) -> float:
	_init_lengths()
	var best := INF
	var best_s := 0.0
	var fc := Dims.floor_of(pos.y)
	for fl in [fc + 1, fc, fc - 1]:
		var acc: float = -fl * _len
		var base := Vector3(0, fl * Dims.FH, 0)
		for i in _seg.size():
			var a: Vector3 = base + LOCAL[i]
			var b: Vector3 = base + LOCAL[i + 1]
			var ab := b - a
			var t := clampf((pos - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var q := a + ab * t
			var d := q.distance_squared_to(pos)
			if d < best:
				best = d
				best_s = acc + t * _seg[i]
			acc += _seg[i]
	return best_s
