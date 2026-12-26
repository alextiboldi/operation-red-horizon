class_name Device
extends StaticBody3D
## A machine that someone can stop by hand, or break with bullets and explosives.

signal stopped

const HITBOXES: int = 8
const HAND_HEIGHT_M: float = 1.1

var works: bool = true
var health: HealthComponent = HealthComponent.new()

var _switch: Usable = Usable.new()
var _tag: Taggable = Taggable.new()
var _hitbox: Hitbox = Hitbox.new()


## `size` is its case, which stands on the ground, or hangs around its middle if it's `on_wall`.
func _init(model: String, size: Vector3, toughness: float, action: String, seconds: float, kind: Taggable.Kind, on_wall: bool = false) -> void:
	var middle: Vector3 = Vector3.ZERO if on_wall else Vector3.UP * size.y / 2.0
	health.maximum = toughness
	health.middle_m = middle.y
	health.bleed_out_seconds = 0.0
	health.died.connect(stop)
	add_child(health)
	# Bullets look for hitboxes, so it has one just outside its case.
	_hitbox.health = health
	_hitbox.collision_layer = HITBOXES
	_hitbox.monitoring = false
	add_child(_hitbox)
	for parent: CollisionObject3D in [self, _hitbox] as Array[CollisionObject3D]:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size * (1.0 if parent == self else 1.1)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.position = middle
		parent.add_child(collision)
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = Prop.mesh_of(model)
	view.position.y = -size.y / 2.0 if on_wall else 0.0
	add_child(view)
	_switch.action = action
	_switch.seconds = seconds
	_switch.position = Vector3.UP * minf(middle.y, HAND_HEIGHT_M)
	_switch.tag = _tag
	_switch.used.connect(_on_used)
	add_child(_switch)
	_tag.kind = kind
	_tag.position = middle + Vector3.UP * (0.0 if on_wall else size.y / 2.0 + 0.3)
	add_child(_tag)


func _on_used(_by: Operator) -> void:
	stop()


func stop() -> void:
	if not works:
		return
	works = false
	_switch.enabled = false
	_tag.clear()
	stopped.emit()


## Nothing is left of it, and nothing gets caught in it any more.
func vanish() -> void:
	hide()
	collision_layer = 0
	_hitbox.collision_layer = 0
