class_name Usable
extends Node3D
## Something an operator can do right here by holding one key: help someone up, cut an alarm, take data.

signal used(by: Operator)

## Something this close to its own surface is still within reach, such as a switch on a wall.
const SWITCH_DEPTH_M: float = 0.5
## Where somebody could stand to use it: this far away, in one of so many directions.
const STANDS_OFF_M: float = 0.8
const DIRECTIONS: int = 8

## What the screen offers, as in "Hold F to help".
@export var action: String = "use this"
@export var seconds: float = 2.0
## Who can do it.
@export var side: StringName = Operator.SQUAD
@export var enabled: bool = true
## How much of what's around it is just as good a place to use it, for things too big to reach the middle of.
var size: Vector3 = Vector3.ZERO
## For things that aren't of use to everyone: gets an operator, and says whether it is.
var is_wanted_by: Callable
## What they hear whom it's no use to, if that's worth a word.
var takes: String = ""

## What marks it. Somebody can only be sent to things that have one.
var tag: Taggable

## Who is busy with it.
var user: Operator


## What somebody who's sent to this place should see to there, or null.
static func task_at(place: Vector3, tree: SceneTree) -> Usable:
	var nearest: Usable = null
	var closest: float = Operator.REACH_M
	for thing: Usable in tree.get_nodes_in_group("usables"):
		if not thing.tag or not thing.enabled:
			continue
		var distance: float = place.distance_to(thing.nearest_to(place))
		# Nobody can know where someone is who isn't marked.
		if (distance < closest and (thing.tag.is_tagged or thing.tag.kind not in Markers.PEOPLE)
				and thing.is_free_from(place + Vector3.UP * Operator.HEIGHT[Operator.Stance.CROUCH] / 2.0)):
			nearest = thing
			closest = distance
	return nearest


func _ready() -> void:
	add_to_group("usables")


## Where somebody who comes from there could stand to use it, or INF.
func place_for(from: Vector3, path: Pathfinder) -> Vector3:
	var edge: Vector3 = nearest_to(from)
	var way: Vector3 = ((from - edge) * Vector3(1.0, 0.0, 1.0)).normalized()
	for i: int in DIRECTIONS:
		# On their side first, and then further and further round it.
		var place: Vector3 = path.nearest_to(edge + way.rotated(Vector3.UP, TAU / DIRECTIONS * ceili(i / 2.0) * (1.0 if i % 2 else -1.0)) * STANDS_OFF_M)
		if task_at(place, get_tree()) == self:
			return place
	return Vector3.INF


## What it's for, as the title of something.
func title() -> String:
	return action[0].to_upper() + action.substr(1)


## Whether it's of any use to this one.
func is_for(one: Operator) -> bool:
	return not is_wanted_by or is_wanted_by.call(one)


## The part of it that's closest to this point.
func nearest_to(point: Vector3) -> Vector3:
	return to_global(to_local(point).clamp(-size / 2.0, size / 2.0))


## Whether nothing is in between, except for the machine that it's part of.
func is_free_from(point: Vector3) -> bool:
	var way: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(point, nearest_to(point).move_toward(point, SWITCH_DEPTH_M), Operator.WORLD)
	if get_parent() is CollisionObject3D:
		way.exclude = [(get_parent() as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(way).is_empty()
