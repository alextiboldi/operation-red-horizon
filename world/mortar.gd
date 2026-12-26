class_name Mortar
extends Node3D
## Friends far away with a mortar. Whoever calls them had better not stand close.

signal called(points: PackedVector3Array)

const DELAY_SECONDS: float = 6.0
const ROUNDS: int = 4
const APART_SECONDS: float = 0.9
const SCATTER_M: float = 5.0
const RADIUS_M: float = 8.0
const DAMAGE: float = 170.0
## Its whistle starts this long before it lands.
const WHISTLE_SECONDS: float = 1.3
const SKY_M: float = 60.0
const WORLD: int = 1

@export var strikes: int = 2


## One round on its way.
class Round:
	var at: Vector3
	var seconds_left: float
	var whistled: bool = false


var _rounds: Array[Round] = []


func is_free() -> bool:
	return strikes > 0 and _rounds.is_empty()


## Returns whether they'll fire.
func call_on(at: Vector3) -> bool:
	if not is_free():
		return false
	strikes -= 1
	var points: PackedVector3Array = []
	for i: int in ROUNDS:
		points.append(at + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * sqrt(randf()) * SCATTER_M)
	fire(points)
	return true


## One round after the other, each at its own point.
func fire(points: PackedVector3Array) -> void:
	for i: int in points.size():
		var one: Round = Round.new()
		one.at = points[i]
		one.seconds_left = DELAY_SECONDS + i * APART_SECONDS
		_rounds.append(one)
	Sounds.play(self, &"mortar_launch_far", points[0] + Vector3(120.0, 0.0, 120.0), 6.0)
	called.emit(points)


func _physics_process(delta: float) -> void:
	for one: Round in _rounds.duplicate():
		one.seconds_left -= delta
		if one.seconds_left < WHISTLE_SECONDS and not one.whistled:
			one.whistled = true
			Sounds.play(self, &"mortar_whistle", one.at + Vector3.UP * 10.0)
		if one.seconds_left <= 0.0:
			_rounds.erase(one)
			Explosion.set_off(self, _lands_on(one.at) + Vector3.UP * 0.3, RADIUS_M, DAMAGE)


## The first thing in its way from above: a roof, or the ground.
func _lands_on(at: Vector3) -> Vector3:
	var fall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP * SKY_M, at + Vector3.DOWN * SKY_M, WORLD)
	return get_world_3d().direct_space_state.intersect_ray(fall).get("position", at)
