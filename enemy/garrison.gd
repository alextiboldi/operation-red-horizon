class_name Garrison
extends Node3D
## The guards of one place, and what they know together. Guards below it in the scene belong to it, so do alarms,
## and reinforcements arrive at one of its markers.
##
## In a fight, whoever spots someone shouts. After a while one of them radios those who aren't far away, and then one
## runs for the alarm, which brings everybody. When the enemy stays behind the same cover, some go around it.
##
## In a place with walls within walls, each ring deals with its own trouble. It has alarms of its own, and only those bring
## help from further out. One of them is enough.

signal reinforced(newcomers: Array[Operator])

const EVERY_SECONDS: float = 0.5
const SHOUT_M: float = 35.0
const RADIO_AFTER_SECONDS: float = 3.0
const RADIO_SECONDS: float = 3.0
const RADIO_M: float = 70.0
const ALARM_WITHIN_M: float = 90.0
## Someone who hasn't moved further than this for so long gets flanked.
const HOLDING_M: float = 5.0
const FLANK_AFTER_SECONDS: float = 4.0
## Where flankers go: how far to the side of the line of fire, and how far from their target.
const FLANK_ANGLES: Array[float] = [100.0, 75.0, 130.0]
const FLANK_M: Array[float] = [14.0, 9.0, 20.0]
const WORLD: int = 1

@export var reinforcements: int = 4
@export var arrive_seconds: float = 25.0
## The areas inside each wall as seen from above, from the outermost to the innermost.
var rings: Array[Rect2] = []

## Where they last saw someone, and how long ago.
var last_seen: Vector3
var seen_ago: float = INF
## The dead they already know about.
var found: Array[Operator] = []

var _guards: Array[EnemyAI] = []
var _until_next: float = 0.0
var _fighting_seconds: float = 0.0
var _anchor: Vector3 = Vector3.INF
var _holding_seconds: float = 0.0
var _caller: EnemyAI
var _call_left: float = 0.0
var _has_radioed: bool = false
var _arrive_left: float = INF
## Alarms that someone already pulled, whether they worked or not.
var _tried: Array[Alarm] = []
## How far in the enemy was when an alarm last rang.
var _warned_depth: int = 0


## The garrison this node belongs to, or null.
static func of(node: Node) -> Garrison:
	while node and not node is Garrison:
		node = node.get_parent()
	return node


func _ready() -> void:
	add_to_group(&"garrisons")


func is_alarm_ringing() -> bool:
	return get_tree().get_nodes_in_group("alarms").any(func(alarm: Alarm) -> bool: return alarm.is_ringing and is_ancestor_of(alarm))


func join(guard: EnemyAI) -> void:
	_guards.append(guard)


## For somebody who isn't here any more.
func leave(guard: EnemyAI) -> void:
	_guards.erase(guard)


func saw(at: Vector3) -> void:
	last_seen = at
	seen_ago = 0.0


## How many walls there are around this place.
func depth_of(at: Vector3) -> int:
	var here: Vector3 = to_local(at)
	return rings.filter(func(ring: Rect2) -> bool: return ring.has_point(Vector2(here.x, here.z))).size()


## Whether trouble over there is any business of someone who guards this place.
func is_needed(home: Vector3, at: Vector3) -> bool:
	# Just outside the first ring counts as inside.
	var ring: int = maxi(depth_of(home), 1)
	var trouble: int = maxi(depth_of(at), 1)
	return ring == trouble or (ring < trouble and trouble <= _warned_depth)


## Tells everyone within `reach_m` of `from` where someone is.
func tell(from: Vector3, at: Vector3, reach_m: float = INF) -> void:
	for guard: EnemyAI in standing():
		if guard.global_position().distance_to(from) < reach_m:
			guard.hear_of(at)


## Everyone who can hear it knows where to go. Next to a machine that's hardly anyone.
func shout(from: Vector3, at: Vector3) -> void:
	var left: float = Din.left_at(from, get_tree())
	for guard: EnemyAI in standing():
		var ears: Vector3 = guard.global_position()
		if ears.distance_to(from) < SHOUT_M * minf(left, Din.left_at(ears, get_tree())):
			guard.hear_of(at)


## Something stopped working there, or made a noise. The nearest guard with nothing better to do goes to look.
func send_one_to(at: Vector3, within_m: float = INF) -> void:
	if not is_physics_processing():
		# On a page, where a server decides what guards do.
		return
	var nearest: EnemyAI = null
	for guard: EnemyAI in standing():
		var distance: float = guard.global_position().distance_to(at)
		if guard.state == EnemyAI.State.PATROL and guard.runs_errands and not guard.holds_post and distance < within_m:
			nearest = guard
			within_m = distance
	if nearest:
		nearest.look_into(at)


func standing() -> Array[EnemyAI]:
	return _guards.filter(func(guard: EnemyAI) -> bool: return guard.is_standing())


## Somewhere to the side of whoever hides, with a clear view of them. INF if there's no such place.
func flank_of(guard: EnemyAI) -> Vector3:
	var front: Vector3 = Vector3.ZERO
	for other: EnemyAI in standing():
		if other.state == EnemyAI.State.COMBAT:
			front += last_seen.direction_to(other.global_position())
	front = (front * Vector3(1.0, 0.0, 1.0)).normalized()
	if front.is_zero_approx():
		return Vector3.INF
	# Whichever side the guard is on already.
	var side: float = signf(front.signed_angle_to(last_seen.direction_to(guard.global_position()), Vector3.UP))
	for angle: float in FLANK_ANGLES:
		for turn: float in [side if side else 1.0, -side if side else -1.0] as Array[float]:
			for distance: float in FLANK_M:
				var wanted: Vector3 = last_seen + front.rotated(Vector3.UP, turn * deg_to_rad(angle)) * distance
				var ground: Vector3 = guard.path.ground_at(wanted)
				if ground == Vector3.INF or not _is_clear(ground + Vector3.UP * 1.5, last_seen + Vector3.UP * 0.8):
					continue
				var spot: Vector3 = guard.path.nearest_to(ground)
				if spot.distance_to(ground) < 3.0 and _is_clear(spot + Vector3.UP * 1.5, last_seen + Vector3.UP * 0.8):
					return spot
	return Vector3.INF


func _physics_process(delta: float) -> void:
	seen_ago += delta
	_arrive_left -= delta
	if _arrive_left <= 0.0:
		_arrive_left = INF
		reinforce()
	_until_next -= delta
	if _until_next <= 0.0:
		_until_next = EVERY_SECONDS
		_direct()


func _direct() -> void:
	var fighters: Array[EnemyAI] = standing().filter(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.COMBAT and guard.role != EnemyAI.Role.FLEE)
	if fighters.is_empty():
		_fighting_seconds = 0.0
		_has_radioed = false
		return
	_fighting_seconds += EVERY_SECONDS
	_holding_seconds += EVERY_SECONDS
	if last_seen.distance_to(_anchor) > HOLDING_M:
		_anchor = last_seen
		_holding_seconds = 0.0
	_call_for_help(fighters)
	_send_around(fighters)


## One guard at a time: first the radio, then the alarm. If something happens to them, the next one takes over.
func _call_for_help(fighters: Array[EnemyAI]) -> void:
	if _caller and not _caller.is_standing():
		_caller = null
	if not _has_radioed:
		if _caller:
			_call_left -= EVERY_SECONDS
			if _call_left <= 0.0:
				_caller.role = EnemyAI.Role.HOLD
				_caller = null
				_has_radioed = true
				tell(last_seen, last_seen, RADIO_M)
		elif _fighting_seconds > RADIO_AFTER_SECONDS:
			_caller = _furthest(fighters)
			_caller.role = EnemyAI.Role.RADIO
			_call_left = RADIO_SECONDS
		return
	if _caller and _caller.role == EnemyAI.Role.ALARM:
		return
	_caller = null
	var depth: int = _reached_depth()
	if depth <= _warned_depth:
		return
	for alarm: Alarm in find_children("*", "Alarm", true, false):
		if alarm in _tried or depth_of(alarm.global_position) > depth:
			continue
		var closest: float = ALARM_WITHIN_M
		for guard: EnemyAI in standing():
			var distance: float = guard.global_position().distance_to(alarm.global_position)
			if distance < closest and not guard.holds_post and guard.role != EnemyAI.Role.FLEE and depth_of(guard.global_position()) <= depth:
				closest = distance
				_caller = guard
		if _caller:
			_caller.run_to(alarm)
			return


## A guard reached this alarm and pulled the handle.
func pull(alarm: Alarm) -> void:
	alarm.ring()
	if alarm.is_ringing:
		_warned_depth = _reached_depth()
		_arrive_left = arrive_seconds
		tell(global_position, last_seen)
	_tried.append(alarm)
	_caller = null


## How many rings the enemy has reached. Just outside the first one counts as well.
func _reached_depth() -> int:
	return maxi(depth_of(last_seen), 1)


func _furthest(guards: Array[EnemyAI]) -> EnemyAI:
	var furthest: EnemyAI = guards[0]
	for guard: EnemyAI in guards:
		if guard.global_position().distance_to(last_seen) > furthest.global_position().distance_to(last_seen):
			furthest = guard
	return furthest


func _send_around(fighters: Array[EnemyAI]) -> void:
	var mobile: Array[EnemyAI] = fighters.filter(func(guard: EnemyAI) -> bool: return not guard.holds_post and guard != _caller)
	var around: int = mobile.size() / 2 if _holding_seconds > FLANK_AFTER_SECONDS else 0
	for guard: EnemyAI in mobile:
		if guard.role == EnemyAI.Role.FLANK:
			if _holding_seconds > FLANK_AFTER_SECONDS:
				around -= 1
			else:
				guard.role = EnemyAI.Role.HOLD
	for guard: EnemyAI in mobile:
		if around > 0 and guard.role == EnemyAI.Role.HOLD:
			guard.role = EnemyAI.Role.FLANK
			around -= 1


## More guards arrive, who know where the enemy was last seen.
func reinforce() -> void:
	var newcomers: Array[Operator] = []
	var entry: Vector3 = way_in_for_help()
	# Loaded here, because a guard's own script refers back to this one.
	var scene: PackedScene = load("res://enemy/guard.tscn")
	for i: int in reinforcements:
		var guard: Operator = scene.instantiate()
		add_child(guard)
		var mind: EnemyAI = guard.get_node("EnemyAI")
		guard.global_position = mind.path.nearest_to(entry + Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * 0.8 * sqrt(i))
		mind.hear_of(last_seen)
		newcomers.append(guard)
	reinforced.emit(newcomers)


## As far from the squad as possible, so nobody turns up right next to them.
func way_in_for_help() -> Vector3:
	var best: Vector3 = global_position
	var furthest: float = -1.0
	for entry: Marker3D in find_children("*", "Marker3D", false, false):
		var closest: float = INF
		for one: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
			closest = minf(closest, one.global_position.distance_to(entry.global_position))
		if closest > furthest:
			best = entry.global_position
			furthest = closest
	return best


func _is_clear(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD)).is_empty()
