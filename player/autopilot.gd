class_name Autopilot
extends RefCounted
## Finds the way for a drone: up over the roofs, across, and down again. Out of a building it goes back the way it came.

const WORLD: int = 1
## A little less than the drone itself, which may brush along a wall.
const ROOM_M: float = 0.25
## Nothing in a level is higher than this above whoever stands in it.
const SKY_M: float = 80.0
## The steps in which it looks for a height without anything in the way, and in which it remembers how it got in.
const CLIMB_M: float = 2.0
const CRUMB_M: float = 0.5
## Through doors it flies this high above the floor.
const DOOR_M: float = 1.3
## Where it hands itself over: in front of the chest, or this far to the side of someone who stands under an edge.
const HANDS_M: float = 1.2
const ASIDE_M: float = 1.8
## How far from someone indoors it looks for a place outside, and how much higher that may be. What's higher is a roof.
const OUTSIDE_M: Array[float] = [4.0, 8.0, 13.0, 20.0, 30.0]
const SAME_FLOOR_M: float = 3.0
const DIRECTIONS: int = 8
## Straight to a place this close, or no further up or down than that. Else it goes across at the greater height, where nobody
## hears it.
const NEAR_M: float = 8.0
## Turning a corner takes this long.
const TURN_SECONDS: float = 0.6

## Never higher than this, in the world.
var ceiling: float = INF

var _drone: Node3D
var _sphere: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
## Where it has been since it was last in the open. The first one is in the open, if it ever was.
var _crumbs: PackedVector3Array = []
## The lowest height without anything in the way, when it last looked.
var _height: float = -INF


func _init(drone: Node3D) -> void:
	_drone = drone
	_sphere.shape = SphereShape3D.new()
	(_sphere.shape as SphereShape3D).radius = ROOM_M
	_sphere.collision_mask = WORLD


## Forgets how it got where it is.
func start() -> void:
	_crumbs.clear()
	_height = -INF


## Keeps track of the way out for as long as there's a roof above.
func remember(at: Vector3) -> void:
	if is_open(at):
		_crumbs = [at]
		return
	for i: int in _crumbs.size():
		if _crumbs[i].distance_to(at) < CRUMB_M:
			_crumbs = _crumbs.slice(0, i + 1)
			return
	_crumbs.append(at)


## Whether there's nothing but sky above.
func is_open(at: Vector3) -> bool:
	return is_clear(at, at + Vector3.UP * SKY_M)


## Whether it fits through from one point to the other.
func is_clear(from: Vector3, to: Vector3) -> bool:
	_sphere.transform.origin = from
	_sphere.motion = to - from
	return _drone.get_world_3d().direct_space_state.cast_motion(_sphere)[0] >= 1.0


## The way to a place in the open, or to one it can fly straight to: points to pass one after another.
func way_to(place: Vector3) -> PackedVector3Array:
	var at: Vector3 = _drone.global_position
	var to: Vector3 = place - at
	if (absf(to.y) < NEAR_M or Vector2(to.x, to.z).length() < NEAR_M) and is_clear(at, place) and not Jammer.around(at, place):
		return [place]
	var way: PackedVector3Array = []
	if not is_open(at):
		way = _way_out(place)
		if not way:
			return [place]
		at = way[-1]
		if not is_open(at):
			return way
	way.append_array(_over(at, place))
	return way


## How long it takes from there, at these speeds.
func seconds_for(from: Vector3, way: PackedVector3Array, across: float, up: float) -> float:
	var seconds: float = 0.0
	var at: Vector3 = from
	for next: Vector3 in way:
		var leg: Vector3 = (next - at).abs()
		seconds += maxf(Vector2(leg.x, leg.z).length() / across, leg.y / up) + TURN_SECONDS
		at = next
	return seconds


## About the same without looking at every wall, for a drone that isn't on its way yet.
func seconds_home(home: Vector3, across: float, up: float) -> float:
	var at: Vector3 = _drone.global_position
	var seconds: float = 0.0
	if _crumbs.size() > 1:
		at = _crumbs[0]
		for i: int in _crumbs.size() - 1:
			# Slowly, because there are walls everywhere.
			seconds += _crumbs[i].distance_to(_crumbs[i + 1]) * 3.0 / across
	return seconds + (seconds_for(at, _over(at, home), across, up) if at.distance_to(home) > ASIDE_M else 0.0)


## Where it can come down next to somebody, or INF if they're indoors.
func beside(who: Operator) -> Vector3:
	var spot: Vector3 = who.global_position + Vector3.UP * HANDS_M
	if is_open(spot):
		return spot
	for i: int in DIRECTIONS:
		var aside: Vector3 = spot + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS) * ASIDE_M
		if is_open(aside) and who.is_clear(aside, who.middle()):
			return aside
	return Vector3.INF


## The ground at the nearest way into the building that somebody is in. INF if there's none.
func door_of(who: Operator) -> Vector3:
	var here: Vector3 = who.global_position
	for distance: float in OUTSIDE_M:
		for i: int in DIRECTIONS:
			var outside: Vector3 = ground_below(here + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS) * distance + Vector3.UP * SKY_M)
			if outside.y - here.y > SAME_FLOOR_M:
				continue
			# Whoever walks there leaves through the nearest door. That's where the sky begins.
			var way: PackedVector3Array = _on_foot(here, outside)
			for j: int in way.size() - 1:
				var steps: int = ceili(way[j].distance_to(way[j + 1]))
				for step: int in steps:
					var place: Vector3 = way[j].lerp(way[j + 1], (step + 1.0) / steps)
					if is_open(place + Vector3.UP * ROOM_M * 2.0):
						return ground_below(place + Vector3.UP)
	return Vector3.INF


func ground_below(point: Vector3) -> Vector3:
	var fall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * SKY_M * 2.0, WORLD)
	return _drone.get_world_3d().direct_space_state.intersect_ray(fall).get("position", Vector3.INF)


## Up, across at the lowest height that has nothing in the way, around jammers, and down.
func _over(at: Vector3, place: Vector3) -> PackedVector3Array:
	var across: PackedVector3Array = [at]
	across.append_array(Jammer.around(at, place))
	across.append(place)
	var lowest: float = maxf(at.y, place.y)
	# From a bit below the last time, because that's most likely still right.
	var height: float = maxf(_height - CLIMB_M, lowest)
	while height < ceiling and not _is_clear_across(across, height):
		height += CLIMB_M
	_height = minf(height, maxf(ceiling, lowest))
	var way: PackedVector3Array = []
	for corner: Vector3 in across:
		way.append(Vector3(corner.x, _height, corner.z))
	way.append(place)
	return way


func _is_clear_across(corners: PackedVector3Array, height: float) -> bool:
	for i: int in corners.size() - 1:
		if not is_clear(Vector3(corners[i].x, height, corners[i].z), Vector3(corners[i + 1].x, height, corners[i + 1].z)):
			return false
	return true


## Back along the way it came, as straight as there's room. If that isn't enough, on through the doors to that place.
func _way_out(place: Vector3) -> PackedVector3Array:
	var way: PackedVector3Array = []
	var at: Vector3 = _drone.global_position
	var left: int = _crumbs.size()
	while left > 0:
		var next: int = 0
		while next < left - 1 and not is_clear(at, _crumbs[next]):
			next = (next + left) / 2
		at = _crumbs[next]
		way.append(at)
		left = next
	if not is_open(at):
		for point: Vector3 in _on_foot(at, place):
			way.append(point + Vector3.UP * DOOR_M)
			if is_open(way[-1]):
				break
	return way


## How someone would walk there, or nothing.
func _on_foot(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map: RID = _drone.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return []
	var way: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
	return way if way and way[0].distance_to(from) < HANDS_M + SAME_FLOOR_M else PackedVector3Array()
