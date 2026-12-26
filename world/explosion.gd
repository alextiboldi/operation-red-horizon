class_name Explosion
extends Object
## What a blast does to everyone and everything around it.

const CARRIES_M: float = 250.0
## The share of it that gets around a wall.
const BEHIND_COVER: float = 0.15
const WORLD: int = 1


## `node` is anything in the same world. `damage` is what it does right in the middle.
static func set_off(node: Node3D, at: Vector3, radius: float, damage: float) -> void:
	var space: PhysicsDirectSpaceState3D = node.get_world_3d().direct_space_state
	for health: HealthComponent in node.get_tree().get_nodes_in_group("healths"):
		var middle: Vector3 = health.middle()
		var share: float = 1.0 - at.distance_to(middle) / radius
		if share <= 0.0:
			continue
		var way: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at, middle, WORLD)
		if health.get_parent() is CollisionObject3D:
			way.exclude = [(health.get_parent() as CollisionObject3D).get_rid()]
		if not space.intersect_ray(way).is_empty():
			share *= BEHIND_COVER
		health.take_damage(damage * share)
	SignalBus.sound_made.emit(at, CARRIES_M, null)
	SignalBus.exploded.emit(at, radius)
