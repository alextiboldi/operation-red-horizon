class_name Step
extends RefCounted
## What somebody should do somewhere: how fast to get there, how to stand there, which way to look, and when to shoot.

## Low all the way, or carefully once somebody is near, or as fast as they can whatever happens.
enum Speed { SNEAK, CAREFUL, RUN }

## A plan has no more of them.
const MOST: int = 8
## An arrow that nobody has aimed is this long, and begins this high above the ground.
const ARROW_M: float = 25.0
const EYE_M: float = 1.2

var at: Vector3
var stance: Operator.Stance
var speed: Speed = Speed.CAREFUL
## The end of the arrow. Whoever advances goes there.
var looks_at: Vector3
## Somebody said what to look at. Otherwise it's only a direction, and they look around.
var is_aimed: bool = false
## Counts from when they're there, until the next step.
var fire: Squad.Fire = Squad.Fire.RETURN
## Nobody sets off for it before they hear "Go".
var waits: bool = false
## They lay a charge there and then get clear of it.
var lays: bool = false
## What to see to once they're there, if anything is within reach.
var task: Usable
## The same one on every screen, however often it's moved.
var id: int = randi() >> 1


## `way` is where the arrow points until somebody aims it.
func _init(at_: Vector3, stance_: Operator.Stance, way: Vector3) -> void:
	at = at_
	stance = stance_
	point(way)


## Plain data, to keep or to send: where each step is and what it watches, seen from the stage, a number for the rest, and
## which one it is.
static func pack(steps: Array[Step], stage: Node3D) -> Array:
	var points: PackedVector3Array = []
	var ways: PackedByteArray = []
	var ids: PackedInt32Array = []
	for step: Step in steps:
		ids.append(step.id)
		points.append(stage.to_local(step.at))
		points.append(stage.to_local(step.looks_at))
		ways.append(step.stance + step.speed * 3 + step.fire * 9 | int(step.lays) << 5 | int(step.waits) << 6 | int(step.is_aimed) << 7)
	return [points, ways, ids]


## Steps in `known` that are among them stay the same objects.
static func unpack(packed: Array, stage: Node3D, known: Array[Step] = []) -> Array[Step]:
	var points: PackedVector3Array = packed[0]
	var ways: PackedByteArray = packed[1]
	var ids: PackedInt32Array = packed[2]
	var steps: Array[Step] = []
	for i: int in ways.size():
		var same: int = known.find_custom(func(old: Step) -> bool: return old.id == ids[i])
		var step: Step = known[same] if same >= 0 else Step.new(Vector3.ZERO, Operator.Stance.STAND, Vector3.FORWARD)
		step.id = ids[i]
		step.at = stage.to_global(points[i * 2])
		step.looks_at = stage.to_global(points[i * 2 + 1])
		# Three times one of three things is less than what fits into five bits.
		var three: int = mini(ways[i] & 31, 26)
		step.stance = three % 3 as Operator.Stance
		step.speed = three / 3 % 3 as Speed
		step.fire = three / 9 as Squad.Fire
		step.lays = ways[i] & 32
		step.waits = ways[i] & 64
		step.is_aimed = ways[i] & 128
		steps.append(step)
	return steps


## Whoever gets there sees to what's within reach.
func find_task(tree: SceneTree) -> void:
	if not task or not task.enabled or task.nearest_to(at).distance_to(at) > Operator.REACH_M:
		task = Usable.task_at(at, tree)


## Somebody who's to be captured walks around.
func keep_up_with_task(path: Pathfinder) -> void:
	if task and task.enabled and task.get_parent() is Operator:
		at = path.nearest_to((task.get_parent() as Operator).global_position)


func point(way: Vector3) -> void:
	looks_at = at + (way * Vector3(1.0, 0.0, 1.0)).normalized() * ARROW_M + Vector3.UP * EYE_M
