class_name NetClock
extends RefCounted
## Which moment of another computer's time to show right now. That's a little behind its news, which arrives unevenly.

## Further off than this, it jumps instead of catching up.
const JUMPS_FROM: float = 30.0
## How much of what it's off by it makes up for with every tick. All at once, everyone who walks would jerk.
const EASE: float = 0.017

## In that computer's physics ticks.
var now: float = -INF

var _late: float
## How far off it still is, going by the last piece of news.
var _off: float = 0.0


## `late` is how far to stay behind the news.
func _init(late: float) -> void:
	_late = late


func hear(tick: int) -> void:
	var wanted: float = tick - _late
	_off = wanted - now
	if absf(_off) > JUMPS_FROM:
		now = wanted
		_off = 0.0


## One tick of its own.
func advance() -> void:
	var step: float = _off * EASE
	_off -= step
	now += 1.0 + step
