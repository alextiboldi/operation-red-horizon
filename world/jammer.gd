class_name Jammer
extends Device
## Keeps drones away. Within its reach nobody can fly one, and nothing there shows up in a drone's picture, until somebody
## stops it or cuts its power. It makes so much noise on the radio that everyone knows where it stands.

const SIZE: Vector3 = Vector3(1.1, 2.7, 1.1)
const TOUGHNESS: float = 120.0
const CUT_SECONDS: float = 2.5
const HUM_M: float = 20.0
## Along the ground, so no drone gets over it.
const REACH_M: float = 42.0
## A drone turns back this much earlier, because it takes a while to stop.
const KEEPS_OFF_M: float = 5.0
const PUSHES_PER_SECOND: float = 2.0
## From so much further away, its picture begins to break up.
const FADES_M: float = 25.0
## Whoever flies around it turns by this much at every corner. The corners are far enough out that no line between two of them
## comes too close.
const CORNER: float = PI / 6.0
const ROOM_M: float = 0.5

## Those that work.
static var _all: Array[Jammer] = []

var _hum: AudioStreamPlayer3D


func _init() -> void:
	super("jammer", SIZE, TOUGHNESS, "cut the jammer", CUT_SECONDS, Taggable.Kind.JAMMER)
	_tag.is_tagged = true


func _enter_tree() -> void:
	if works:
		_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _ready() -> void:
	_hum = Sounds.loop(self, &"jammer_hum", HUM_M)


func stop() -> void:
	if works:
		super()
		_all.erase(self)
		_hum.stop()


## Whether no drone can be there.
static func covers(point: Vector3) -> bool:
	return _all.any(func(one: Jammer) -> bool: return one._out_to(point).length() < REACH_M)


## How much of a drone's picture is lost there, from 0 to 1.
static func noise_at(point: Vector3) -> float:
	var most: float = 0.0
	for one: Jammer in _all:
		most = maxf(most, 1.0 - (one._out_to(point).length() - REACH_M) / FADES_M)
	return minf(most, 1.0)


## What's left of the way that somebody there wants to fly: along the edge at most, and a little outward.
static func keep_off(at: Vector3, wanted: Vector3) -> Vector3:
	for one: Jammer in _all:
		var out: Vector2 = one._out_to(at)
		var too_close: float = REACH_M + KEEPS_OFF_M - out.length()
		var way: Vector3 = Vector3(out.x, 0.0, out.y).normalized()
		if too_close > 0.0 and wanted.dot(way) < 0.0:
			wanted = wanted.slide(way) + way * too_close * PUSHES_PER_SECOND
	return wanted


## The closest place to this one where a drone can be.
static func outside(point: Vector3) -> Vector3:
	for one: Jammer in _all:
		var out: Vector2 = one._out_to(point)
		if out.length() < REACH_M:
			point = one._on_the_ring(out.normalized(), point.y)
	return point


## The corners to pass on the way from one place to the other. None if nothing is in the way.
## ponytail: it goes around one after the other. Two that stand close together would need a real path.
static func around(from: Vector3, to: Vector3) -> PackedVector3Array:
	var corners: PackedVector3Array = []
	for one: Jammer in _all:
		var start: Vector2 = one._out_to(from)
		var end: Vector2 = one._out_to(to)
		if Geometry2D.get_closest_point_to_segment(Vector2.ZERO, start, end).length() >= REACH_M:
			continue
		# From where a straight line from the start touches the ring, to where one from the end does.
		var turn: float = start.angle_to(end)
		var last: float = maxf(absf(turn) - acos(minf(_ring_m() / end.length(), 1.0)), 0.0)
		var first: float = minf(acos(minf(_ring_m() / start.length(), 1.0)), last)
		var pieces: int = ceili((last - first) / CORNER)
		for i: int in pieces + 1:
			var way: Vector2 = start.normalized().rotated(signf(turn) * lerpf(last, first, float(pieces - i) / maxi(pieces, 1)))
			corners.append(one._on_the_ring(way, from.y))
	return corners


## Where the corners are.
static func _ring_m() -> float:
	return (REACH_M + ROOM_M) / cos(CORNER / 2.0)


func _on_the_ring(way: Vector2, high: float) -> Vector3:
	return Vector3(global_position.x + way.x * _ring_m(), high, global_position.z + way.y * _ring_m())


## From here to there, along the ground.
func _out_to(point: Vector3) -> Vector2:
	return Vector2(point.x - global_position.x, point.z - global_position.z)
