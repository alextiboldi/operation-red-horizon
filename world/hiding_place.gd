@tool
class_name HidingPlace
extends Area3D
## Mud or foliage. Someone who lies still in it is hard to see. Foliage also weakens the view of what's behind it.

const FOLIAGE: int = 0b10000  ## Layer 5.
const CAMOUFLAGE: int = 0b1000000  ## Layer 7.

@export var size: Vector3 = Vector3.ONE:
	set(value):
		size = value
		_shape.size = value
@export var blocks_sight: bool = true:
	set(value):
		blocks_sight = value
		collision_layer = CAMOUFLAGE | (FOLIAGE if value else 0)

var _shape: BoxShape3D = BoxShape3D.new()


func _init() -> void:
	collision_layer = CAMOUFLAGE | FOLIAGE
	collision_mask = 0
	monitoring = false
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = _shape
	add_child(collision, false, INTERNAL_MODE_FRONT)
