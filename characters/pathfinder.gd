class_name Pathfinder
extends NavigationAgent3D
## Walks its operator to a place, around whatever is in the way.

const STUCK_M_PER_S: float = 0.3
const STUCK_SECONDS: float = 0.8
const SIDESTEP_SECONDS: float = 0.4
## Where it looks for cover: this far away, in this many directions.
const COVER_M: Array[float] = [3.0, 6.0, 10.0]
const COVER_DIRECTIONS: int = 12
const CLOSEST_COVER_M: float = 8.0
## Someone who goes from cover to cover looks for the next one this far along their way, and this far to the left of it, or
## to the right if negative. The further it gets them, the better.
const HOPS_M: Array[float] = [12.0, 9.0, 6.0, 4.0]
const ASIDE_M: Array[float] = [0.0, 2.0, -2.0, 4.0, -4.0, 6.0, -6.0]
const GROUND_M: float = 1.6
const CLOSE_M: float = 0.8
## A way this many times as long as the straight line is still a good one.
const DETOUR: float = 1.5
const WORLD: int = 1

var _is_going: bool = false
var _pace: float = 1.0
var _stuck_seconds: float = 0.0
var _flees: Charge

@onready var _operator: Operator = get_parent()


func _init() -> void:
	# Any further, and it would cut the corner at the foot of a flight of stairs and walk past underneath.
	path_desired_distance = 0.4
	target_desired_distance = 0.6
	# The walking map is drawn a little above the ground.
	path_height_offset = 0.2
	path_postprocessing = NavigationPathQueryParameters3D.PATH_POSTPROCESSING_CORRIDORFUNNEL
	# Across a whole level.
	path_search_max_polygons = 0


## Sets off. `pace` is the share of full speed.
func go(to: Vector3, pace: float = 1.0, sprint: bool = false) -> void:
	_pace = pace
	_operator.sprint = sprint
	if not _is_going or to.distance_squared_to(target_position) > 0.1:
		target_position = to
		_stuck_seconds = 0.0
	_is_going = true


func stop() -> void:
	_is_going = false
	_operator.move = Vector3.ZERO
	_operator.sprint = false


## Whether it has arrived, or got as close as it can.
func is_there() -> bool:
	return not _is_going


## The ground below a point, whether anyone can stand there or not. INF if there's none. In a browser this costs a
## fiftieth of nearest_to(), so look at many places with it, and check only the best with stand_at().
func ground_at(point: Vector3) -> Vector3:
	var fall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(point + Vector3.UP * GROUND_M, point + Vector3.DOWN * GROUND_M * 2.0, WORLD)
	return _operator.get_world_3d().direct_space_state.intersect_ray(fall).get("position", Vector3.INF)


## Where it could stand right there, or INF if that isn't close by.
func stand_at(ground: Vector3) -> Vector3:
	var place: Vector3 = nearest_to(ground)
	return place if place.distance_to(ground) < CLOSE_M else Vector3.INF


## The nearest place it could stand.
func nearest_to(point: Vector3) -> Vector3:
	var map: RID = get_navigation_map()
	# In a zone's very first moment there's no map yet.
	return NavigationServer3D.map_get_closest_point(map, point) if NavigationServer3D.map_get_iteration_id(map) else point


## Gets away from a charge that's about to go off, by the first way that isn't much of a detour. True once it's far
## enough away.
func get_clear_of(charge: Charge) -> bool:
	var here: Vector3 = _operator.global_position
	if charge.global_position.distance_to(here) > charge.clear_m + Charge.MARGIN_M:
		stop()
		return true
	if charge == _flees and _is_going:
		return false
	_flees = charge
	_operator.aiming = false
	_operator.take_stance(Operator.Stance.STAND)
	var refuge: Vector3 = here
	for place: Vector3 in charge.ways_out(here):
		var ground: Vector3 = nearest_to(place)
		if charge.global_position.distance_to(ground) > charge.clear_m and _walk_m(ground) < here.distance_to(ground) * DETOUR:
			refuge = ground
			break
	go(refuge, 1.0, true)
	return false


## How far it is on foot. Endless, if there's no way.
func _walk_m(to: Vector3) -> float:
	var way: NavigationPathQueryResult3D = _ask_the_way(to, _operator.global_position)
	return way.path_length if way.path and way.path[-1].distance_to(to) < CLOSE_M else INF


## Every corner on the way from there to there.
func way_to(to: Vector3, from: Vector3) -> PackedVector3Array:
	return _ask_the_way(to, from).path


func _ask_the_way(to: Vector3, from: Vector3) -> NavigationPathQueryResult3D:
	var query: NavigationPathQueryParameters3D = NavigationPathQueryParameters3D.new()
	query.map = get_navigation_map()
	query.start_position = from
	query.target_position = to
	query.path_search_max_polygons = 0
	var result: NavigationPathQueryResult3D = NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	return result


## Where someone crouching is out of sight of an eye at `threat`, and standing up isn't. INF if there's nothing close.
func cover_from(threat: Vector3, within_m: float = INF) -> Vector3:
	var here: Vector3 = _operator.global_position
	var spots: Array[Vector3] = [here]
	for distance: float in COVER_M.filter(func(away: float) -> bool: return away < within_m):
		for i: int in COVER_DIRECTIONS:
			spots.append(here + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / COVER_DIRECTIONS) * distance)
	# The nearest come first, so the first that will do is the best.
	for spot: Vector3 in spots:
		var ground: Vector3 = ground_at(spot)
		if ground != Vector3.INF and is_cover(threat, ground):
			var place: Vector3 = stand_at(ground)
			if place != Vector3.INF and is_cover(threat, place):
				return place
	return Vector3.INF


## The next place on its way: behind something, seen from an eye at `threat`, or out in the open if there's nothing. INF if
## none of them will do. `is_free` decides about that.
func next_cover_to(goal: Vector3, threat: Vector3, is_free: Callable) -> Vector3:
	var way: PackedVector3Array = way_to(goal, _operator.global_position)
	var open: Vector3 = Vector3.INF
	for ahead: float in HOPS_M:
		var at: Vector3 = _along(way, ahead)
		var left: Vector3 = Vector3.UP.cross(_operator.global_position.direction_to(at)).normalized()
		for aside: float in ASIDE_M:
			var ground: Vector3 = ground_at(at + left * aside)
			if ground == Vector3.INF or open != Vector3.INF and not is_cover(threat, ground) or not is_free.call(ground):
				continue
			var place: Vector3 = stand_at(ground)
			if place != Vector3.INF and is_cover(threat, place):
				return place
			if open == Vector3.INF:
				open = place
	return open


## The point so many metres along this way, or its end.
func _along(way: PackedVector3Array, metres: float) -> Vector3:
	var at: Vector3 = _operator.global_position
	for corner: Vector3 in way:
		var leg: float = at.distance_to(corner)
		if leg >= metres:
			return at.move_toward(corner, metres)
		metres -= leg
		at = corner
	return at


func is_cover(threat: Vector3, ground: Vector3) -> bool:
	return (ground.distance_to(threat) > CLOSEST_COVER_M and not _operator.is_clear(threat, ground + Vector3.UP * 0.7)
			and _operator.is_clear(threat, ground + Vector3.UP * 1.55))


func _physics_process(delta: float) -> void:
	if not _is_going:
		return
	var next: Vector3 = get_next_path_position()
	if is_navigation_finished():
		stop()
		return
	var way: Vector3 = (next - _operator.global_position) * Vector3(1.0, 0.0, 1.0)
	_stuck_seconds = _stuck_seconds + delta if _operator.get_real_velocity().length() < STUCK_M_PER_S else maxf(_stuck_seconds - delta, 0.0)
	if _stuck_seconds > STUCK_SECONDS:
		# Something that isn't on the map is in the way. Step aside, then look for the way again.
		way = way.rotated(Vector3.UP, PI / 2.0)
		if _stuck_seconds > STUCK_SECONDS + SIDESTEP_SECONDS:
			_stuck_seconds = 0.0
			target_position = target_position
	_operator.move = way.normalized() * _pace
