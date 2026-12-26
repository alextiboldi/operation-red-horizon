class_name Pulse
extends MeshInstance3D
## What a drone's pulse leaves behind: for a while, no lamp and no alarm works around there. Whatever needs electricity is in
## the group "electric", gets told with feel_power() when a pulse begins or ends, and asks covers().

const SECONDS: float = 20.0
## Along the ground, so it works from any height that a drone reaches.
const REACH_M: float = 25.0
## The flash itself, and how big that gets.
const FLASH_SECONDS: float = 0.6
const FLASH_M: float = 9.0
const COLOR: Color = Color(0.5, 0.95, 1.0)
const LOUD_M: float = 40.0

static var _all: Array[Pulse] = []

var _seconds: float = 0.0


static func set_off(to: Node, at: Vector3) -> void:
	var pulse: Pulse = Pulse.new()
	to.add_child(pulse)
	pulse.global_position = at
	Sounds.play(pulse, &"pulse", at, 0.0, LOUD_M)
	to.get_tree().call_group(&"electric", &"feel_power")


## Whether nothing electric works there right now.
static func covers(point: Vector3) -> bool:
	return _all.any(func(one: Pulse) -> bool: return _reaches(one.global_position, point))


## How many of them one from there would turn off.
static func count_below(from: Vector3, tree: SceneTree) -> int:
	return tree.get_nodes_in_group(&"electric").filter(func(one: Node3D) -> bool: return _reaches(from, one.global_position)).size()


static func _reaches(from: Vector3, point: Vector3) -> bool:
	return Vector2(from.x - point.x, from.z - point.z).length() < REACH_M


func _init() -> void:
	mesh = Lamp.halo(COLOR, FLASH_M)
	material_override = preload("res://look/halo.tres")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _physics_process(delta: float) -> void:
	_seconds += delta
	visible = _seconds < FLASH_SECONDS
	if _seconds >= SECONDS:
		_all.erase(self)
		get_tree().call_group(&"electric", &"feel_power")
		queue_free()
