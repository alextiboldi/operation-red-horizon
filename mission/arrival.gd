class_name Arrival
extends Node3D
## How the squad gets to a level: it just is there, or it rides in on a truck or a helicopter, which guards can hear.

signal finished

enum Kind { FOOT, TRUCK, HELICOPTER }

const MODELS: Dictionary[Kind, String] = {Kind.TRUCK: "truck", Kind.HELICOPTER: "helicopter"}
const CARRIES_M: Dictionary[Kind, float] = {Kind.FOOT: 0.0, Kind.TRUCK: 55.0, Kind.HELICOPTER: 130.0}
const RIDE_SECONDS: float = 8.0
const LONGEST_SECONDS: float = 10.0
## Where everyone stands once they're out, seen from the vehicle.
const PLACES: Array[Vector3] = [Vector3(3.4, 0.0, 1.0), Vector3(4.6, 0.0, 3.0), Vector3(3.2, 0.0, 4.2), Vector3(-3.2, 0.0, 3.4)]
const CAMERA_BEHIND: Vector3 = Vector3(3.0, 4.2, 12.0)

var squad: Squad
var kind: Kind = Kind.FOOT
## The way in. The last point is where they get out.
var way: PackedVector3Array

var camera: Camera3D = Camera3D.new()

var _vehicle: Vehicle
var _curve: Curve3D = Curve3D.new()
var _seconds: float = 0.0
var _is_leaving: bool = false


func _ready() -> void:
	camera.fov = 60.0
	camera.far = 500.0
	add_child(camera)
	set_physics_process(false)


func begin() -> void:
	for point: Vector3 in way:
		_curve.add_point(point)
	if kind == Kind.FOOT:
		_get_out()
		return
	squad.stand_by()
	_vehicle = Vehicle.new(MODELS[kind], CARRIES_M[kind])
	add_child(_vehicle)
	_drive(0.0)
	camera.global_position = _vehicle.global_transform * CAMERA_BEHIND
	camera.make_current()
	set_physics_process(true)


## Ends the ride right away.
func skip() -> void:
	if not _is_leaving:
		_seconds = RIDE_SECONDS


func _physics_process(delta: float) -> void:
	_seconds += delta
	if _is_leaving:
		_drive(1.0 - smoothstep(0.0, RIDE_SECONDS, _seconds - 1.5))
		if _seconds > RIDE_SECONDS:
			_vehicle.queue_free()
			set_physics_process(false)
		return
	_drive(sin(minf(_seconds / RIDE_SECONDS, 1.0) * PI / 2.0))
	camera.global_position = camera.global_position.lerp(_vehicle.global_transform * CAMERA_BEHIND, 1.0 - exp(-3.0 * delta))
	camera.look_at(_vehicle.global_position + Vector3.UP * 1.6)
	if _seconds >= RIDE_SECONDS:
		_is_leaving = true
		_seconds = 0.0
		_get_out()


## Puts the vehicle this share of the way along, looking where it's going.
func _drive(share: float) -> void:
	var length: float = _curve.get_baked_length()
	var at: Vector3 = _curve.sample_baked(length * share)
	var ahead: Vector3 = _curve.sample_baked(minf(length * share + 2.0, length)) - _curve.sample_baked(maxf(length * share - 2.0, 0.0))
	_vehicle.position = at
	ahead = Vector3(ahead.x, ahead.y * (1.0 if kind == Kind.TRUCK else 0.0), ahead.z)
	if ahead.length() > 0.01:
		_vehicle.basis = Basis.looking_at(ahead)


func _get_out() -> void:
	squad.come_in()
	var last: Vector3 = way[-1]
	var ahead: Vector3 = (last - way[-2]) * Vector3(1.0, 0.0, 1.0) if way.size() > 1 else Vector3.FORWARD
	var turn: Basis = Basis.looking_at(ahead)
	var everyone: Array[Operator] = squad.everyone()
	for i: int in everyone.size():
		var spot: Vector3 = to_global(last + turn * PLACES[i])
		everyone[i].put_at(squad.mates[0].path.nearest_to(spot), to_global(last + ahead.normalized() * 100.0))
	squad.start_over()
	finished.emit()
