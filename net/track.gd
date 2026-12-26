class_name Track
extends RefCounted
## Where something was on another computer, moment by moment, to show it moving evenly although news comes in pieces.

## Whatever gets this far between two pieces of news didn't fly there.
const JUMP_M: float = 6.0

var _ticks: PackedInt64Array = []
var _places: PackedVector3Array = []


func hear(tick: int, at: Vector3) -> void:
	_ticks.append(tick)
	_places.append(at)


## Where it was at this moment of the other computer's time. INF if nobody has said yet.
func at(now: float) -> Vector3:
	while _ticks.size() > 2 and _ticks[1] <= now:
		_ticks.remove_at(0)
		_places.remove_at(0)
	if _ticks.size() < 2 or _places[0].distance_to(_places[1]) > JUMP_M:
		return _places[-1] if _places else Vector3.INF
	return _places[0].lerp(_places[1], clampf(inverse_lerp(_ticks[0], _ticks[1], now), 0.0, 1.0))
