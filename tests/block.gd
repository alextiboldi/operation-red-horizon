@tool
class_name Block
extends StaticBody3D
## A solid box, for laying out places before they get real art.

@export var size: Vector3 = Vector3.ONE:
	set(value):
		size = value
		_mesh.size = value
		_shape.size = value
@export var color: Color = Color(0.42, 0.42, 0.4):
	set(value):
		color = value
		_paint.albedo_color = value

var _mesh: BoxMesh = BoxMesh.new()
var _shape: BoxShape3D = BoxShape3D.new()
var _paint: StandardMaterial3D = StandardMaterial3D.new()


func _init() -> void:
	_paint.roughness = 0.9
	_paint.albedo_color = color
	_mesh.material = _paint
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = _mesh
	add_child(view, false, INTERNAL_MODE_FRONT)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = _shape
	add_child(collision, false, INTERNAL_MODE_FRONT)
