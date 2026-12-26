class_name Route
extends RefCounted
## How somebody gets from one place to their next step, and where on the way an enemy whom the squad knows about could see
## them. Finding that out takes a while, so it happens bit by bit. Then it starts again, because people move.

const PIECE_M: float = 2.5
## It's still the same route once they've walked so much of it.
const SAME_M: float = 3.0

## Every so many metres from there to there, and for each of these points, whether they'd be seen. Both are empty until
## it's known.
var points: PackedVector3Array = []
var seen: PackedByteArray = []
## The same for the place itself, the way they'll stand there.
var is_seen_there: bool = false
var is_friend_in_front: bool = false
## How often it has looked at all of it.
var rounds: int = 0

var _mate: SquadMate
var _from: Vector3
## What the step was like when this began.
var _step: Array = []
var _to: Step
var _now: PackedByteArray = []


func _init(mate: SquadMate, from: Vector3, to: Step) -> void:
	_mate = mate
	_from = from
	_to = to
	_step = _gist_of(to)


## Whether it still leads from here to this step.
func fits(from: Vector3, to: Step) -> bool:
	return _from.distance_to(from) < SAME_M and _step == _gist_of(to)


func is_seen_anywhere() -> bool:
	return is_seen_there or seen.has(1)


## Finds the way, or looks at one more piece of it. `known` are the eyes of every enemy who's been found.
func look(known: Array[DetectionComponent]) -> void:
	if points.is_empty():
		points = _in_pieces(_mate.path.way_to(_to.at, _from))
		return
	var climate: Climate = Climate.of(_mate)
	if _now.size() < points.size():
		var here: Vector3 = points[_now.size()]
		var is_close: bool = known.any(func(eyes: DetectionComponent) -> bool: return eyes.eye().distance_to(here) < SquadMate.CAREFUL_M)
		var stance: Operator.Stance = Operator.Stance.STAND
		if _to.speed == Step.Speed.SNEAK or _to.speed == Step.Speed.CAREFUL and is_close:
			stance = Operator.Stance.CROUCH
		_now.append(int(_could_be_seen(here, stance, ExposureComponent.SPRINTING if _to.speed == Step.Speed.RUN else 1.0, climate, known)))
		return
	seen = _now
	_now = []
	is_seen_there = _could_be_seen(_to.at, _to.stance, ExposureComponent.STANDING_STILL, climate, known)
	is_friend_in_front = _mate.squad.is_friend_in_front(_mate, _to.at, _to.looks_at)
	rounds += 1


func _could_be_seen(at: Vector3, stance: Operator.Stance, factor: float, climate: Climate, known: Array[DetectionComponent]) -> bool:
	if known.is_empty():
		return false
	var head: Vector3 = at + Vector3.UP * Operator.EYE_HEIGHT[stance]
	var light: float = climate.light_at(head) if climate else 1.0
	var exposure: float = ExposureComponent.STANCES[stance] * lerpf(ExposureComponent.IN_THE_DARK, 1.0, light) * factor
	return known.any(func(eyes: DetectionComponent) -> bool: return eyes.could_see(head, at + Vector3.UP * Operator.HEIGHT[stance] / 2.0, exposure))


func _in_pieces(way: PackedVector3Array) -> PackedVector3Array:
	var pieces: PackedVector3Array = [_from]
	for corner: Vector3 in way + PackedVector3Array([_to.at]):
		var leg: float = pieces[-1].distance_to(corner)
		var start: Vector3 = pieces[-1]
		for i: int in ceili(leg / PIECE_M):
			pieces.append(start.lerp(corner, float(i + 1) / ceili(leg / PIECE_M)))
	return pieces


func _gist_of(step: Step) -> Array:
	return [step.at, step.looks_at, step.stance, step.speed]
