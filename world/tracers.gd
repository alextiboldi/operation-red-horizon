class_name Tracers
extends MultiMeshInstance3D
## What can be seen of bullets in flight: lines of light, all drawn in one go. When they run out, the oldest one moves.
##
## Bullets call the group: get_tree().call_group("tracers", "add", from, to, color).

const MOST: int = 48
const SECONDS: float = 0.07
const SHORTEST_M: float = 0.5

var _colors: PackedColorArray = []
var _left: PackedFloat32Array = []
var _next: int = 0


func _ready() -> void:
	# A flat strip along z, from 0 to 1.
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var strip: ArrayMesh = ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = strip
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	_colors.resize(MOST)
	_left.resize(MOST)
	set_process(false)


func add(from: Vector3, to: Vector3, color: Color) -> void:
	var way: Vector3 = to - from
	if way.length() < SHORTEST_M:
		return
	var along: Vector3 = way.normalized()
	var aside: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	multimesh.set_instance_transform(_next, Transform3D(aside, aside.cross(along), way, from))
	_colors[_next] = color
	_left[_next] = SECONDS
	_next = (_next + 1) % MOST
	multimesh.visible_instance_count = MOST
	set_process(true)


func _process(delta: float) -> void:
	var is_busy: bool = false
	for i: int in MOST:
		_left[i] = maxf(_left[i] - delta, 0.0)
		is_busy = is_busy or _left[i] > 0.0
		multimesh.set_instance_color(i, Color(_colors[i], _colors[i].a * _left[i] / SECONDS))
	if not is_busy:
		multimesh.visible_instance_count = 0
		set_process(false)
