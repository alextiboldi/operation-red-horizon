class_name Extraction
extends Node3D
## Where a helicopter picks the squad up. It's called once there's nothing left to win, or whenever somebody wants to leave.
## It comes as soon as a person or the leader is close, and it waits for everyone who's still alive.

signal opened

const RADIUS_M: float = 9.0
const COMES_WITHIN_M: float = 70.0
const LAND_SECONDS: float = 8.0
const BOARD_SECONDS: float = 3.0
const COMES_FROM: Vector3 = Vector3(30.0, 38.0, 60.0)

var is_open: bool = false
## Everyone got on.
var is_done: bool = false

## For how many seconds the helicopter has been on its way down.
var landing: float = 0.0

var _boarding: float = 0.0
var _helicopter: Vehicle


func open() -> void:
	if not is_open:
		is_open = true
		opened.emit()


## Whom it's still waiting for.
func missing(squad: Squad) -> Array[Operator]:
	return squad.everyone().filter(func(one: Operator) -> bool:
			return one.health.state != HealthComponent.State.DEAD and not _is_here(one))


func has_landed() -> bool:
	return landing >= LAND_SECONDS


## Runs it for one tick.
func pick_up(squad: Squad, delta: float) -> void:
	var callers: Array = [squad.leader] + squad.people().map(func(mind: SquadMate) -> Operator: return mind.operator)
	if not is_open or is_done or (not _helicopter and not callers.any(func(one: Operator) -> bool: return global_position.distance_to(one.global_position) < COMES_WITHIN_M)):
		return
	show_landing(landing + delta)
	_boarding = _boarding + delta if has_landed() and missing(squad).is_empty() else 0.0
	is_done = _boarding >= BOARD_SECONDS


## Puts the helicopter where it is after so many seconds.
func show_landing(seconds: float) -> void:
	landing = seconds
	if not _helicopter:
		_helicopter = Vehicle.new("helicopter", 130.0)
		add_child(_helicopter)
	var left: float = 1.0 - smoothstep(0.0, LAND_SECONDS, landing)
	_helicopter.position = COMES_FROM * left * Vector3(left, 1.0, left)
	_helicopter.rotation = Vector3(-0.2 * left, atan2(COMES_FROM.x, COMES_FROM.z), 0.0)


func _is_here(one: Operator) -> bool:
	return one.health.state == HealthComponent.State.UP and one.global_position.distance_to(global_position) < RADIUS_M
