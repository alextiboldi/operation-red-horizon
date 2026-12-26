class_name DetectionComponent
extends Node
## The eyes and ears of a guard.
##
## The closer someone is, and the easier to see, the faster it notices them. It only looks at the squad, a
## handful of people, so it goes through them instead of keeping an area around every guard.

## Only what the other side does. `is_loud` tells gunfire and explosions from footsteps and suppressed shots.
signal heard(at: Vector3, is_loud: bool)

const EVERY_TICKS: int = 8
const WORLD: int = 1
## It sees well this far to either side, and nothing beyond the second angle.
const CLEAR_ANGLE: float = deg_to_rad(30.0)
const CONE_ANGLE: float = deg_to_rad(62.0)
const AT_THE_EDGE: float = 0.3
## Someone this close is noticed whichever way it looks.
const TOUCH_M: float = 1.2
## With the head or the body behind something, the rest shows from this share of the distance.
const HALF_HIDDEN: float = 0.6
## Each bush in between halves how far it sees, and nobody sees through this many.
const THROUGH_FOLIAGE: float = 0.5
const TOO_MUCH_FOLIAGE: int = 3
## How long it takes to notice someone right in front of it, and someone at the end of its sight.
const FASTEST_SECONDS: float = 0.3
const SLOWEST_SECONDS: float = 5.0
const FORGET_SECONDS: float = 8.0
## A sound that carries this far is loud.
const LOUD_M: float = 60.0

## How far it sees someone who walks upright in broad daylight.
@export var sight_m: float = 80.0

## How sure it is of each squad member, from 0 to 1.
var noticed: Dictionary[Operator, float] = {}
## Above 1 for someone who already knows there's trouble.
var alertness: float = 1.0
## Whom it saw when it last looked.
var _visible: Array[Operator] = []
var _turn: int = Turns.take(&"eyes")

@onready var _operator: Operator = get_parent()
@onready var _climate: Climate = Climate.of(self)


func _ready() -> void:
	SignalBus.sound_made.connect(_on_sound_made)


func _physics_process(delta: float) -> void:
	if Turns.is_up(_turn, EVERY_TICKS):
		_look(delta * EVERY_TICKS)


## How clearly it sees this one right now: 0 is not at all, 1 is right in front of its nose.
func clarity_of(target: Operator) -> float:
	if target.health.state != HealthComponent.State.UP or _operator.is_blind():
		return 0.0
	var eye: Transform3D = _operator.sight()
	var middle: Vector3 = target.middle()
	var distance: float = eye.origin.distance_to(middle)
	if distance < TOUCH_M:
		return 1.0
	var reach: float = sight_m * alertness * target.exposure.value * (_climate.sight() if _climate else 1.0)
	var angle: float = (-eye.basis.z).angle_to(middle - eye.origin)
	if distance > reach or angle > CONE_ANGLE:
		return 0.0
	reach = _past_what_hides(reach * remap(maxf(angle, CLEAR_ANGLE), CLEAR_ANGLE, CONE_ANGLE, 1.0, AT_THE_EDGE), target.sight().origin, middle)
	return 1.0 - distance / reach if distance < reach else 0.0


## Whether it would see somebody with their head and their middle there, who's that easy to see, if it looked that way.
func could_see(head: Vector3, middle: Vector3, exposure: float) -> bool:
	var reach: float = sight_m * alertness * exposure * (_climate.sight() if _climate else 1.0)
	var distance: float = eye().distance_to(middle)
	return distance < reach and distance < _past_what_hides(reach, head, middle)


func eye() -> Vector3:
	return _operator.sight().origin


## What's left of how far it sees, with walls and bushes in between.
func _past_what_hides(reach: float, head: Vector3, middle: Vector3) -> float:
	var parts: int = int(_operator.sees_past(eye(), head)) + int(_operator.sees_past(eye(), middle))
	if parts < 2:
		reach *= HALF_HIDDEN * parts
	if eye().distance_to(middle) < reach:
		reach *= through_foliage(_operator.get_world_3d().direct_space_state, eye(), middle)
	return reach


## Whether it sees this point in good light from no further than `reach_m`.
func sees(point: Vector3, reach_m: float) -> bool:
	var eye: Transform3D = _operator.sight()
	return (eye.origin.distance_to(point) < reach_m and (-eye.basis.z).angle_to(point - eye.origin) < CONE_ANGLE
			and _operator.sees_past(eye.origin, point))


## Whom it's most sure of, among those it can see, or null.
func most_noticed() -> Operator:
	var most: Operator = null
	var surest: float = 0.0
	for target: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		if target in _visible and noticed.get(target, 0.0) > surest:
			most = target
			surest = noticed[target]
	return most


## Whom it sees best right now, or null.
func clearest() -> Operator:
	var best: Operator = null
	var clearest_so_far: float = 0.0
	for target: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		var clarity: float = clarity_of(target)
		if clarity > clearest_so_far:
			best = target
			clearest_so_far = clarity
	return best


func _look(seconds: float) -> void:
	# A new list every time, so nobody stays in it who has left or died.
	var now: Dictionary[Operator, float] = {}
	_visible.clear()
	for target: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		var clarity: float = clarity_of(target)
		if clarity > 0.0:
			_visible.append(target)
		now[target] = surer(noticed.get(target, 0.0), clarity, seconds, alertness)
	noticed = now


## How sure somebody is of someone after so many seconds of seeing them this clearly, or not at all.
static func surer(sure: float, clarity: float, seconds: float, alertness_: float = 1.0) -> float:
	var change: float = seconds * alertness_ / lerpf(SLOWEST_SECONDS, FASTEST_SECONDS, clarity) if clarity > 0.0 else -seconds / FORGET_SECONDS
	return clampf(sure + change, 0.0, 1.0)


## What's left of how far someone sees, with bushes in between.
static func through_foliage(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, HidingPlace.FOLIAGE)
	ray.collide_with_areas = true
	ray.collide_with_bodies = false
	var passed: Array[RID] = []
	while passed.size() < TOO_MUCH_FOLIAGE:
		var found: Dictionary = space.intersect_ray(ray)
		if not found:
			return pow(THROUGH_FOLIAGE, passed.size())
		passed.append(found["rid"])
		ray.exclude = passed
	return 0.0


## Whether it hears something from there that carries this far, in this weather and past the machines around here.
func hears(at: Vector3, radius: float) -> bool:
	var reach: float = radius * (_climate.hearing() if _climate else 1.0)
	if radius < LOUD_M and _operator.global_position.distance_to(at) < reach:
		reach *= minf(Din.left_at(at, get_tree()), Din.left_at(_operator.global_position, get_tree()))
	return _operator.global_position.distance_to(at) < reach


func _on_sound_made(at: Vector3, radius: float, maker: Operator) -> void:
	if (not maker or maker.side != _operator.side) and hears(at, radius):
		heard.emit(at, radius >= LOUD_M)
