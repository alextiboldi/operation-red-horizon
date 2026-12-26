class_name MapView
extends Control
## The level from above, with what the squad knows about it: goals, ways in and out, whoever is tagged, and during a
## mission themselves. Whoever has something to do goes from one step to the next, with an arrow to what they watch there.

const FRAME: Color = Color(0.91, 0.93, 0.9, 0.35)
const CORNER_PX: float = 22.0
const PAPER: Shader = preload("res://ui/map.gdshader")
const PLACE_SIZE: float = 24.0
const PERSON_SIZE: float = 9.0
const MATE: Color = Color(0.45, 0.85, 1.0)
## Where a drone's battery stands, below its operator.
const BELOW_PX: float = 19.0
const STEP_SIZE: float = 9.0
## So much of a floor is on the map at once.
const CLOSE_UP_M: float = 45.0
## How strong the colours of whatever is on another floor are.
const ELSEWHERE: float = 0.3
const LINE_PX: float = 20.0
## Walls are cut open this far below the top of a floor, where neither windows nor doors are closed.
const CUT_M: float = 1.0
const WALL: Color = Color(0.78, 0.9, 0.87, 0.9)
## Anything flatter than this is a floor or a step.
const WALL_M: float = 0.7
## So much of every frame may go into finding out where a route can be seen from.
const LOOKS_USEC: int = 2000
const NUMBER_SIZE: int = 14

var stage: Stage
## Whom the player steers, once there's a mission.
var own: Operator
## The way in that's picked, before the mission.
var way_in: Arrival.Kind = Arrival.Kind.FOOT
## Whose plan the player works on, if anyone's, and which of its steps is picked, or -1.
var whom: SquadMate
var number: int = -1
## Where the cursor is, or INF, and where somebody could stand closest to it, or INF.
var hover: Vector2 = Vector2.INF
var spot: Vector3 = Vector3.INF
## What they would see to there, if anything.
var offer: String = ""
## Where their drone would watch it from, or INF if the next click isn't about that.
var sees_from: Vector3 = Vector3.INF
## The floor that's shown, and what's in the middle of the map. Without one, it's the whole level from above.
var floor_: Floor
var middle: Vector2 = Vector2.ZERO

## The photo, behind everything that's drawn on it.
var _photo: TextureRect = TextureRect.new()
## Its walls, for one floor. They only change with the floor.
var _walls: Control = Control.new()
var _walls_of: Array = []
## How everyone gets to each of their steps, and the lines for that. They're only drawn again once something is different.
var _routes: Dictionary[Step, Route] = {}
var _lines: Control = Control.new()
var _lines_of: Array = []
## What's drawn has to be kept by someone, or it's gone before it reaches the screen.
var _icons: Dictionary[String, Texture2D] = {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.show_behind_parent = true
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.clip_contents = true
	_photo.material = ShaderMaterial.new()
	(_photo.material as ShaderMaterial).shader = PAPER
	add_child(_photo)
	_walls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_walls.draw.connect(_draw_walls)
	_photo.add_child(_walls)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_routes)
	_photo.add_child(_lines)


func _process(_delta: float) -> void:
	if is_visible_in_tree() and is_instance_valid(stage) and stage.is_prepared:
		_look_at_the_routes()
		queue_redraw()


## Finds the way to every new step, and where on it an enemy could see somebody.
func _look_at_the_routes() -> void:
	var before: Dictionary[Step, Route] = _routes
	_routes = {}
	for mind: SquadMate in stage.squad.minds:
		var steps: Array[Step] = mind.steps()
		for i: int in steps.size():
			var from: Vector3 = steps[i - 1].at if i > 0 else start_of(mind)
			var route: Route = before.get(steps[i])
			_routes[steps[i]] = route if route and route.fits(from, steps[i]) else Route.new(mind, from, steps[i])
	var known: Array[DetectionComponent] = []
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and tag.kind in Markers.PEOPLE and stage.is_ancestor_of(tag):
			known.append(tag.get_node("../DetectionComponent"))
	var until: int = Time.get_ticks_usec() + LOOKS_USEC
	var all: Array[Route] = _routes.values()
	while all and Time.get_ticks_usec() < until:
		# Whichever has waited longest.
		all.sort_custom(func(a: Route, b: Route) -> bool: return a.rounds < b.rounds)
		var rounds: int = all[0].rounds
		while all[0].rounds == rounds and Time.get_ticks_usec() < until:
			all[0].look(known)


## How somebody gets to this step, from where they are before it.
func route_to(step: Step) -> Route:
	return _routes.get(step)


## Why something about this step is red, if anything is.
func trouble_with(step: Step) -> String:
	var route: Route = route_to(step)
	if step.task and step.task.enabled and whom and not step.task.is_for(whom.operator):
		return "%s has no charge for that" % whom.operator.call_sign
	if route and route.is_friend_in_front:
		return "A friend is in the line of fire"
	return "In sight of a guard" if route and route.is_seen_anywhere() else ""


## Where a point in the world is on the map. North, -z, is up.
func to_map(point: Vector3) -> Vector2:
	var local: Vector3 = stage.to_local(point)
	return size / 2.0 + (Vector2(local.x, local.z) - middle) / wide_m() * minf(size.x, size.y)


## The other way round, as high as the stage's middle.
func to_ground(at: Vector2) -> Vector3:
	var local: Vector2 = (at - size / 2.0) / minf(size.x, size.y) * wide_m() + middle
	return stage.to_global(Vector3(local.x, 0.0, local.y))


## Where somebody's route begins: at the way in, as long as they aren't there yet.
func start_of(mind: SquadMate) -> Vector3:
	return mind.operator.global_position if stage.arrival else stage.to_global(stage.level.entries[way_in][-1])


func wide_m() -> float:
	return minf(floor_.area.size.x, CLOSE_UP_M) if floor_ else stage.level.photo_m


## One floor down. From above, that leads into whatever is closest to this place on the map.
func go_down(at: Vector2) -> void:
	if floor_:
		var next: Floor = _next_floor(1)
		floor_ = next if next else floor_
		return
	var here: Vector3 = stage.to_local(to_ground(at))
	var place: Vector2 = Vector2(here.x, here.z)
	var closest: float = INF
	for one: Floor in stage.level.floors:
		var away: float = place.distance_to(place.clamp(one.area.position, one.area.end))
		if away < closest:
			closest = away
			floor_ = one
	if floor_:
		var inside: Rect2 = floor_.area.grow(-wide_m() / 2.0)
		middle = place.clamp(inside.position, inside.end)


## One floor up, and at last out again.
func go_up() -> void:
	floor_ = _next_floor(-1)
	if not floor_:
		middle = Vector2.ZERO


## The one above or below, in the same part of the level.
func _next_floor(way: int) -> Floor:
	var i: int = stage.level.floors.find(floor_) + way
	return stage.level.floors[i] if floor_ and i >= 0 and i < stage.level.floors.size() and stage.level.floors[i].area == floor_.area else null


## Whether a place is on the floor that's shown. From above, every place is.
func is_shown(point: Vector3) -> bool:
	var height: float = stage.to_local(point).y
	var below: Floor = _next_floor(1)
	return not floor_ or height < floor_.top_m and (not below or height >= below.top_m)


## What to draw something with that's at this place.
func _faded(color: Color, point: Vector3) -> Color:
	return color if is_shown(point) else Color(color, color.a * ELSEWHERE)


func _draw() -> void:
	if not is_instance_valid(stage) or not stage.is_prepared:
		return
	var side: float = minf(size.x, size.y)
	var frame: Rect2 = Rect2((size - Vector2.ONE * side) / 2.0, Vector2.ONE * side)
	_photo.texture = floor_.photo if floor_ else stage.photo
	_photo.position = frame.position
	_photo.size = frame.size
	var part: Vector3 = Vector3(0.0, 0.0, 1.0)
	if floor_:
		var start: Vector2 = (middle - Vector2.ONE * wide_m() / 2.0 - floor_.area.position) / floor_.area.size
		part = Vector3(start.x, start.y, wide_m() / floor_.area.size.x)
	var paper: ShaderMaterial = _photo.material
	paper.set_shader_parameter("wide_m", wide_m())
	paper.set_shader_parameter("middle_m", middle)
	paper.set_shader_parameter("part", part)
	_walls.position = -frame.position
	if _walls_of != [floor_, middle, size]:
		_walls_of = [floor_, middle, size]
		_walls.queue_redraw()
	_lines.position = -frame.position
	var lines_of: Array = [floor_, middle, size, whom]
	for route: Route in _routes.values():
		lines_of.append_array([route, route.points.size(), route.seen])
	if _lines_of != lines_of:
		_lines_of = lines_of
		_lines.queue_redraw()
	if not stage.arrival:
		_draw_way_in()
	var exit: Extraction = stage.level.extraction
	if exit:
		_draw_place("helicopter", exit.global_position, Color.WHITE)
	for objective: Objective in stage.level.objectives:
		var place: Vector3 = objective.place()
		if objective.state == Objective.State.OPEN and place != Vector3.INF:
			_draw_place(objective.icon().resource_path.get_file().get_basename(), place, Markers.color_of(&"goal"))
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and stage.is_ancestor_of(tag):
			var is_person: bool = tag.kind in Markers.PEOPLE
			if tag.kind == Taggable.Kind.JAMMER:
				_draw_jammer(tag.global_position)
			draw_circle(to_map(tag.global_position), 5.0, _faded(Markers.SHADE, tag.global_position))
			draw_circle(to_map(tag.global_position), 3.6, _faded(Markers.color_of(&"enemy" if is_person else &"device"), tag.global_position))
	for mind: SquadMate in stage.squad.minds:
		if mind != whom and mind.operator.health.state != HealthComponent.State.DEAD:
			_draw_steps(mind)
	for charge: Charge in stage.squad.laid:
		_draw_place("bomb", charge.global_position, MATE)
	if stage.arrival:
		for one: Operator in stage.squad.everyone():
			if one.drone.watches != Vector3.INF:
				_draw_watch(one, Color.WHITE if one == own else MATE)
			if one.drone.is_out():
				_draw_drone(one.drone, Color.WHITE if one == own else MATE)
				Markers.write(self, to_map(one.global_position) + Vector2.DOWN * BELOW_PX, Hud.battery_of(one.drone), Hud.WARNING if one.drone.battery < Hud.LOW_BATTERY else Color.WHITE)
			if one.health.state != HealthComponent.State.DEAD:
				_draw_person(one, Color.WHITE if one == own else MATE)
		if whom:
			draw_arc(to_map(whom.operator.global_position), PERSON_SIZE * 1.7, 0.0, TAU, 32, Color.WHITE, 1.5, true)
	if whom:
		# On top of everyone else's.
		_draw_steps(whom)
	if whom and hover != Vector2.INF:
		draw_arc(hover if spot == Vector3.INF else to_map(spot), STEP_SIZE, 0.0, TAU, 24, Hud.WARNING if spot == Vector3.INF else Color.WHITE, 2.0, true)
		Markers.write(self, hover + Vector2.UP * BELOW_PX, offer)
		if sees_from != Vector3.INF:
			draw_arc(hover, hover.distance_to(to_map(sees_from + Vector3.RIGHT * whom.operator.drone.sees_around_m(sees_from))), 0.0, TAU, 64, Color.WHITE, 1.5, true)
	if stage.level.floors and mouse_filter == Control.MOUSE_FILTER_STOP:
		_draw_floors(frame.position + Vector2(16.0, side - 16.0))
	draw_rect(frame, FRAME, false, 1.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)] as Array[Vector2]:
		var at: Vector2 = frame.position + corner * side
		var inward: Vector2 = (Vector2.ONE - corner * 2.0) * CORNER_PX
		draw_line(at, at + Vector2(inward.x, 0.0), Color(FRAME, 1.0), 3.0)
		draw_line(at, at + Vector2(0.0, inward.y), Color(FRAME, 1.0), 3.0)


func _draw_way_in() -> void:
	for kind: Arrival.Kind in stage.level.entries:
		var way: PackedVector3Array = stage.level.entries[kind]
		var is_picked: bool = kind == way_in
		var end: Vector2 = to_map(stage.to_global(way[-1]))
		if is_picked:
			for i: int in way.size() - 1:
				draw_dashed_line(to_map(stage.to_global(way[i])), to_map(stage.to_global(way[i + 1])), Color.WHITE, 2.0, 7.0)
		_draw_place(Plan.WAYS_IN[kind].icon, stage.to_global(way[-1]), Color.WHITE if is_picked else Color(1.0, 1.0, 1.0, 0.45))
		if is_picked:
			draw_arc(end, PLACE_SIZE, 0.0, TAU, 32, Color.WHITE, 2.0, true)


## Cut open, as on a builder's plan.
func _draw_walls() -> void:
	if not floor_:
		return
	var cut: Plane = Plane(Vector3.UP, floor_.top_m - CUT_M)
	for wall: Solid in stage.level.find_children("*", "Solid", true, false):
		for part: Node in wall.get_children():
			var box: BoxShape3D = (part as CollisionShape3D).shape as BoxShape3D if part is CollisionShape3D else null
			var at: Transform3D = stage.global_transform.affine_inverse() * (part as Node3D).global_transform
			if not box or box.size.y < WALL_M or absf(cut.distance_to(at.origin)) > box.size.y / 2.0 or at.basis.y.dot(Vector3.UP) < 0.99:
				continue
			var corners: PackedVector2Array = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)] as Array[Vector2]:
				corners.append(to_map(stage.to_global(at * (Vector3(corner.x, 0.0, corner.y) * box.size / 2.0))))
			_walls.draw_colored_polygon(corners, WALL)


## Every floor that the wheel leads to from here, with a light on this one.
func _draw_floors(at: Vector2) -> void:
	var names: PackedStringArray = ["From above"]
	for one: Floor in stage.level.floors:
		if floor_ and one.area == floor_.area:
			names.append(one.title)
	for i: int in range(names.size() - 1, -1, -1):
		var is_this: bool = names[i] == (floor_.title if floor_ else names[0])
		var font: Font = get_theme_default_font()
		draw_string_outline(font, at + Vector2(24.0, 0.0), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE + 2, 6, Markers.SHADE)
		draw_string(font, at + Vector2(24.0, 0.0), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE + 2, Color(Color.WHITE, 1.0 if is_this else 0.5))
		if is_this:
			_draw_icon("mouse", at + Vector2(9.0, -5.0), LINE_PX, Color.WHITE)
		at.y -= LINE_PX


func _draw_place(icon: String, point: Vector3, color_: Color) -> void:
	var at: Vector2 = to_map(point)
	var color: Color = _faded(color_, point)
	Markers.draw_small_plate(self, at, PLACE_SIZE * 0.76, color)
	_draw_icon(icon, at, PLACE_SIZE * 0.84, color)


func _draw_icon(icon: String, at: Vector2, wide: float, color: Color) -> void:
	if icon not in _icons:
		_icons[icon] = load(Kit.ICON % icon)
	draw_texture_rect(_icons[icon], Rect2(at - Vector2.ONE * wide / 2.0, Vector2.ONE * wide), false, color)


## Where somebody was sent, one step after the other, with an arrow to what they watch from each.
func _draw_steps(mind: SquadMate) -> void:
	var steps: Array[Step] = mind.steps()
	for i: int in steps.size():
		var at: Vector2 = to_map(steps[i].at)
		var end: Vector2 = end_of(steps[i])
		var ahead: Vector2 = at.direction_to(end)
		var is_picked: bool = mind == whom and i == number
		var color: Color = _faded(Color.WHITE if mind == whom else MATE, steps[i].at)
		var route: Route = route_to(steps[i])
		var arrow: Color = Color(Hud.WARNING, color.a) if route and route.is_friend_in_front else color
		draw_line(at + ahead * STEP_SIZE, end, Color(arrow, arrow.a * (1.0 if is_picked else 0.6)), 1.5, true)
		draw_colored_polygon([end + ahead * STEP_SIZE * 0.6, end + ahead.orthogonal() * STEP_SIZE * 0.5, end - ahead.orthogonal() * STEP_SIZE * 0.5], arrow)
		draw_circle(at, STEP_SIZE, color if is_picked else Color(Markers.SHADE, color.a * 0.85))
		draw_arc(at, STEP_SIZE + (2.0 if is_picked else 0.0), 0.0, TAU, 24, Color(Hud.WARNING, color.a) if route and route.is_seen_there else color, 2.0, true)
		_write_number(at, str(i + 1), Color(Markers.SHADE, 1.0) if is_picked else color)
		var signs: Array[String] = []
		if steps[i].waits:
			signs.append("hourglass")
		if steps[i].task and steps[i].task.enabled:
			signs.append("wrench")
		if steps[i].lays:
			signs.append("bomb")
		for j: int in signs.size():
			_draw_icon(signs[j], at + Vector2(j - (signs.size() - 1) / 2.0, 1.0) * STEP_SIZE * 2.0, STEP_SIZE * 1.6, color)
		if i == 0:
			Markers.write(self, at - ahead * BELOW_PX, mind.operator.call_sign, color)


## Everyone's way from step to step, one dash for every other piece of it.
func _draw_routes() -> void:
	if not is_instance_valid(stage):
		return
	for mind: SquadMate in stage.squad.minds:
		var dashes: Dictionary[Color, PackedVector2Array] = {}
		for step: Step in mind.steps():
			var route: Route = route_to(step)
			if not route:
				continue
			for i: int in range(0, route.points.size() - 1, 2):
				var is_seen: bool = i + 1 < route.seen.size() and (route.seen[i] or route.seen[i + 1])
				var color: Color = _faded(Hud.WARNING if is_seen else Color.WHITE if mind == whom else MATE, route.points[i])
				var dash: PackedVector2Array = dashes.get_or_add(color, PackedVector2Array())
				dash.append(to_map(route.points[i]))
				dash.append(to_map(route.points[i + 1]))
				dashes[color] = dash
		for color: Color in dashes:
			_lines.draw_multiline(dashes[color], color, 2.0, true)


## Where a step's arrow ends: at what they watch, or at the edge of the map, where the cursor can still take hold of it.
func end_of(step: Step) -> Vector2:
	var at: Vector2 = to_map(step.at)
	var way: Vector2 = to_map(step.looks_at) - at
	var part: float = 1.0
	for axis: int in 2:
		if not is_zero_approx(way[axis]):
			part = minf(part, ((size[axis] - STEP_SIZE if way[axis] > 0.0 else STEP_SIZE) - at[axis]) / way[axis])
	return at + way * maxf(part, 0.0)


## In the middle of a step's dot.
func _write_number(at: Vector2, text: String, color: Color) -> void:
	var font: Font = get_theme_default_font()
	draw_string(font, at + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE).x / 2.0, NUMBER_SIZE * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_SIZE, color)


## Where it is, and how far around it sees by itself.
func _draw_drone(drone: Drone, color: Color) -> void:
	var at: Vector2 = to_map(drone.global_position)
	var around_px: float = at.distance_to(to_map(drone.global_position + Vector3.RIGHT * drone.sees_around_m()))
	draw_circle(at, around_px, Color(color, 0.08))
	draw_arc(at, around_px, 0.0, TAU, 64, Color(color, 0.7), 1.5, true)
	_draw_place("drone", drone.global_position, color)


## Where it keeps drones out.
func _draw_jammer(point: Vector3) -> void:
	var color: Color = Markers.color_of(&"device")
	var reach_px: float = Jammer.REACH_M / wide_m() * minf(size.x, size.y)
	draw_circle(to_map(point), reach_px, Color(color, 0.1))
	draw_arc(to_map(point), reach_px, 0.0, TAU, 96, Color(color, 0.8), 1.5, true)


## Where it was sent, from wherever it is.
func _draw_watch(one: Operator, color: Color) -> void:
	var from: Vector2 = to_map(one.global_position if one.drone.state == Drone.State.PACKED else one.drone.global_position)
	var to: Vector2 = to_map(one.drone.watches)
	draw_dashed_line(from, to, Color(color, 0.7), 1.5, 6.0)
	draw_arc(to, STEP_SIZE, 0.0, TAU, 24, color, 1.5, true)


## An arrowhead that points where they look.
func _draw_person(one: Operator, color_: Color) -> void:
	var at: Vector2 = to_map(one.global_position)
	var color: Color = _faded(color_, one.global_position)
	var ahead: Vector2 = Vector2.UP.rotated(-one.facing()) * PERSON_SIZE
	var aside: Vector2 = ahead.orthogonal() * 0.62
	draw_colored_polygon([at + ahead * 1.5, at - ahead * 1.1 + aside * 1.5, at - ahead * 1.1 - aside * 1.5], Color(Markers.SHADE, Markers.SHADE.a * color.a))
	draw_colored_polygon([at + ahead, at - ahead * 0.8 + aside, at - ahead * 0.8 - aside], color)
