class_name Plate
extends Node3D
## A steel target as wide as someone's chest. It falls over when it's hit, and gets up again after a while.

const LIES_SECONDS: float = 2.5
const FALLS_PER_SECOND: float = 7.0
const RISES_PER_SECOND: float = 1.6
const POST_M: float = 0.78
const SIZE: Vector3 = Vector3(0.46, 0.62, 0.02)
const HEAD: Vector3 = Vector3(0.2, 0.24, 0.02)
const WHITE: Color = Color(0.86, 0.85, 0.8)
const HITBOXES: int = 8
## The class of a heavy vest, which it tells whether a round gets through.
const VEST: int = 4

## What the sign next to it says.
var distance_m: int = 0
## As warm as a person, for thermal sights.
var is_warm: bool = false
var is_down: bool = false

var _hinge: Hitbox = Hitbox.new()
var _lies_for: float = 0.0


## Steel doesn't care what hits it, but remembers what that would have done to somebody's chest.
class Steel:
	extends HealthComponent

	var took: float = 0.0
	var is_pierced: bool = false

	func take_hit(data: WeaponData, zone: Hitbox.Zone) -> bool:
		took = data.damage * DAMAGE_TAKEN[zone]
		is_pierced = not stops(data)
		hurt.emit()
		return false

	func take_damage(_amount: float) -> void:
		hurt.emit()


func _ready() -> void:
	var post: Solid = Solid.new()
	post.box(Vector3(0.07, POST_M, 0.05), Vector3(0.0, POST_M / 2.0, -0.05), Level.STEEL)
	add_child(post)
	var steel: Solid = Solid.new()
	if is_warm:
		steel.material = preload("res://look/gear.tres")
	var parts: Dictionary[Vector3, Vector3] = {SIZE: Vector3(0.0, SIZE.y / 2.0, 0.0), HEAD: Vector3(0.0, SIZE.y + HEAD.y / 2.0, 0.0)}
	for size: Vector3 in parts:
		steel.box(size, parts[size], WHITE, Basis.IDENTITY, false)
		var shape: BoxShape3D = BoxShape3D.new()
		# Thick enough to be there for a round that comes in at an angle.
		shape.size = size + Vector3(0.0, 0.0, 0.04)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.position = parts[size]
		_hinge.add_child(collision)
	steel.box(Vector3(0.15, 0.15, 0.004), Vector3(0.0, SIZE.y * 0.62, SIZE.z / 2.0 + 0.002), Level.RED, Basis.IDENTITY, false)
	_hinge.add_child(steel)
	_hinge.position.y = POST_M
	_hinge.collision_layer = HITBOXES
	_hinge.monitoring = false
	_hinge.health = Steel.new()
	_hinge.health.armour = VEST
	_hinge.health.hurt.connect(_fall)
	add_child(_hinge)
	add_child(_hinge.health)


func middle() -> Vector3:
	return to_global(Vector3(0.0, POST_M + SIZE.y * 0.62, 0.0))


func _fall() -> void:
	is_down = true
	_lies_for = LIES_SECONDS


func _physics_process(delta: float) -> void:
	_lies_for -= delta
	is_down = _lies_for > 0.0
	_hinge.rotation.x = move_toward(_hinge.rotation.x, -PI / 2.0 if is_down else 0.0, (FALLS_PER_SECOND if is_down else RISES_PER_SECOND) * delta)
