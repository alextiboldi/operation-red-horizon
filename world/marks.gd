class_name Marks
extends MultiMeshInstance3D
## Flat marks, such as bullet holes, all drawn in one go. When they run out, the oldest one moves.
##
## Anything can leave one by calling its group: get_tree().call_group("holes", "add", at, normal).
## Godot's decals would wrap around corners, but a browser draws at most 8 of them on one surface.

## Keeps a mark from flickering in and out of the surface it lies on.
const OFF_SURFACE_M: float = 0.004

@export var most: int = 60
## How long one lasts. 0 is until it has to make room.
@export var seconds: float = 0.0
## It grows from the first size to the second, in metres, and fades out on the way.
@export var size_from: float = 0.05
@export var size_to: float = 0.05
## How fast it rises, in metres per second.
@export var rises: float = 0.0

var places: Array[Transform3D] = []

var _ages: PackedFloat32Array = []
var _scales: PackedFloat32Array = []
## Picks the picture and how it's turned.
var _randoms: PackedFloat32Array = []
var _oldest: int = 0


func _ready() -> void:
	multimesh.instance_count = most
	multimesh.visible_instance_count = 0


## `scale_` makes this one bigger or smaller than the others.
func add(at: Vector3, normal: Vector3, scale_: float = 1.0) -> void:
	var up: Vector3 = Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT
	var turned: Basis = Basis.looking_at(-normal, up).rotated(normal, randf() * TAU)
	var index: int = places.size()
	if index < most:
		places.append(Transform3D())
		_ages.append(0.0)
		_scales.append(1.0)
		_randoms.append(0.0)
	else:
		index = _oldest
		_oldest = (_oldest + 1) % most
	places[index] = Transform3D(turned, at + normal * OFF_SURFACE_M)
	_ages[index] = 0.0
	_scales[index] = scale_
	_randoms[index] = randf()
	multimesh.visible_instance_count = places.size()
	_show(index)
	set_process(seconds > 0.0)


func _process(delta: float) -> void:
	var is_busy: bool = false
	for index: int in places.size():
		if _ages[index] < seconds:
			_ages[index] += delta
			places[index].origin.y += rises * delta
			_show(index)
			is_busy = true
	set_process(is_busy)


func _show(index: int) -> void:
	var age: float = minf(_ages[index] / seconds, 1.0) if seconds > 0.0 else 0.0
	multimesh.set_instance_transform(index, places[index].scaled_local(Vector3.ONE * lerpf(size_from, size_to, sqrt(age)) * _scales[index]))
	# What rises, such as smoke, takes a moment to show.
	multimesh.set_instance_color(index, Color(_randoms[index], 1.0, 1.0, (1.0 - age) * (minf(age * 9.0, 1.0) if rises and seconds > 1.0 else 1.0)))
