class_name Turns
extends Object
## Lets everyone who thinks only now and then do so in turns, rather than all in the same tick.

static var _given: Dictionary[StringName, int] = {}


## The next free turn among all of a kind.
static func take(kind: StringName) -> int:
	_given[kind] = _given.get(kind, -1) + 1
	return _given[kind]


static func is_up(turn: int, every_ticks: int) -> bool:
	return (Engine.get_physics_frames() + turn) % every_ticks == 0
