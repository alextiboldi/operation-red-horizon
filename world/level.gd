class_name Level
extends NavigationRegion3D
## A place to play in. Each level lays itself out in `_lay_out()` with the pieces below, and puts guards and goals
## into it in `_populate()`. Where people can walk is worked out ahead of time by tools/bake.gd, because that
## takes a browser too long.

const PATCH_M: float = 40.0
## Paints. Their alpha says what's under them, see Solid.
const CONCRETE: Color = Color(0.56, 0.55, 0.53, Solid.CONCRETE)
const DARK_CONCRETE: Color = Color(0.38, 0.38, 0.38, Solid.CONCRETE)
const PANELS: Color = Color(0.4, 0.39, 0.36, Solid.PANELS)
const DARK_PANELS: Color = Color(0.24, 0.25, 0.26, Solid.PANELS)
const TIN: Color = Color(0.42, 0.42, 0.41, Solid.RIBBED)
const STEEL: Color = Color(0.3, 0.31, 0.32, Solid.STEEL)
const TREAD: Color = Color(0.45, 0.45, 0.45, Solid.TREAD)
const RED: Color = Color(0.5, 0.1, 0.06, Solid.PLATE)
const YELLOW: Color = Color(0.72, 0.42, 0.06, Solid.PLATE)
const FLOOR: Color = Color(0.4, 0.4, 0.39, Solid.SLAB)
const GRASS: Shader = preload("res://world/grass.gdshader")
const GLOW: Shader = preload("res://look/glow.gdshader")
## How far away grass is still drawn at low, medium and high quality.
const GRASS_SEEN_M: Array[float] = [22.0, 40.0, 58.0]
## A tuft patch is this wide, and this many of them cover the ground.
const TUFTS_M: float = 5.0
const TUFTS: int = 46
const BLADES: int = 5
const STOREY: float = 3.0
const FENCE: float = 2.6
## What has burnt out, and still smokes.
const SMOKING: Array[String] = ["tank_wreck", "car_wreck"]
## How many puffs make a column of smoke.
const PUFFS: int = 24

## Everything is in place, and people can come in.
signal laid_out

## Building a level takes long enough to notice, so it lets the screen catch up this often.
const WORKS_FOR_MSEC: int = 12

## Without guards and goals, for the editor.
var is_scenery_only: bool = Engine.is_editor_hint()
var is_laid_out: bool = false
## Somewhere to practise. It has no guards, no goals and no end.
var is_training: bool = false
## How hard the wind blows, from 0 to 1.
var wind: float = 0.0
var size_m: float = 240.0
## How wide the photo from above is.
var photo_m: float = 220.0
## Whatever lies under a roof or under another place, from the highest floor to the lowest. A level may have several parts.
var floors: Array[Floor] = []
## Where the camera stands that shows the level before a mission, and what it looks at.
var seen_from: Vector3 = Vector3(70.0, 24.0, 30.0)
var seen_toward: Vector3 = Vector3(-10.0, 3.0, 0.0)
var ground: Ground
var garrison: Garrison
## What the next generator will feed.
var lamps: Array[Lamp] = []
var dins: Array[Din] = []
var jammers: Array[Jammer] = []
## Only there to look nice. The tall grass that people hide in isn't part of this.
var grass: Array[GeometryInstance3D] = []
var objectives: Array[Objective] = []
var extraction: Extraction
var entries: Dictionary[Arrival.Kind, PackedVector3Array] = {}
var random: RandomNumberGenerator = RandomNumberGenerator.new()
## The air: its colour by day at the horizon and overhead, what the city lights add to the horizon, and which row of
## look/skyline stands there.
var haze: Color = Color(0.7, 0.4, 0.25)
var zenith: Color = Color(0.33, 0.24, 0.22)
var city: Color = Color(1.0, 0.42, 0.2)
var skyline: int = 0
## How thick its smog is on a clear day. 1 is usual.
var smog: float = 1.0
## Red Horizon's lights here, and the paint of its doors and signs.
var accent: Color = Color(1.0, 0.2, 0.06)
var weeds: Color = Color(0.3, 0.27, 0.22)
var dry_weeds: Color = Color(0.4, 0.34, 0.25)

## Decides what hangs on walls. Not `random`, because that decides where things stand.
var _looks: RandomNumberGenerator = RandomNumberGenerator.new()

static var _glowing: Dictionary[String, ShaderMaterial] = {}

## Where every puff of smoke rises, and how. See look/plume.gdshader.
var _puffs: Array[Transform3D] = []
var _puff_looks: PackedColorArray = []

## What's in the way of trees: x, z and a radius.
var _taken: Array[Vector3] = []
var _worked_since: int = 0


func _ready() -> void:
	random.seed = 11
	_looks.seed = 5
	_worked_since = Time.get_ticks_msec()
	await _lay_out()
	await breathe()
	if not is_scenery_only:
		await _populate()
	_let_it_smoke()
	show_quality(Settings.quality)
	Settings.changed.connect(func() -> void: show_quality(Settings.quality))
	is_laid_out = true
	laid_out.emit()


func show_quality(quality: int) -> void:
	for patch: GeometryInstance3D in grass:
		patch.visibility_range_end = GRASS_SEEN_M[quality]


## To be called between two pieces of work, as in `await breathe()`.
func breathe() -> void:
	if Time.get_ticks_msec() - _worked_since > WORKS_FOR_MSEC:
		await get_tree().process_frame
		_worked_since = Time.get_ticks_msec()


## The scenery. Each level has its own.
func _lay_out() -> void:
	pass


## Guards, alarms and what the mission is about.
func _populate() -> void:
	pass


# People and machines. They need `garrison`, so it comes first.

func add_garrison(reinforcements: int) -> void:
	garrison = Garrison.new()
	garrison.reinforcements = reinforcements
	add_child(garrison)


## A guard, sniper, heavy or officer at (x, z), looking at a point. With a route it walks from point to point. All of
## that is `above` the ground, on a roof or a wall.
func guard(kind: String, x: float, z: float, toward: Vector2, route: PackedVector2Array = [], above: float = 0.0) -> Operator:
	var one: Operator = (load("res://enemy/%s.tscn" % kind) as PackedScene).instantiate()
	one.position = on_ground(x, z, above + 0.05)
	var mind: EnemyAI = one.get_node("EnemyAI")
	if route:
		mind.route = Path3D.new()
		mind.route.curve = Curve3D.new()
		for point: Vector2 in route:
			mind.route.curve.add_point(on_ground(point.x, point.y, above))
		add_child(mind.route)
	garrison.add_child(one)
	one.aim_at = to_global(Vector3(toward.x, one.position.y + 1.5, toward.y))
	return one


## A light that a generator can feed. `reach` is how far it shines.
func lamp(at: Vector3, reach: float = 11.0, parent: Node3D = self, color: Color = Lamp.COLD) -> Lamp:
	var one: Lamp = Lamp.new()
	one.position = at
	one.reach_m = reach
	one.color = color
	parent.add_child(one)
	lamps.append(one)
	return one


## A light on a tall post.
func floodlight(x: float, z: float, turn: float = 0.0) -> void:
	put("floodlight", x, z, turn)
	var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, turn)
	lamp(on_ground(x, z, 4.7) + ahead * 0.9, 19.0).shine(ahead * -0.55 + Vector3.UP * 0.12, ahead * 5.0 + Vector3.DOWN * 4.6, 2.6)


## The box that calls for help. It hangs on something at this height, facing that way.
func alarm(at: Vector3, turn: float) -> void:
	var one: Alarm = Alarm.new()
	one.position = at
	one.rotation.y = turn
	garrison.add_child(one)


## A machine that covers quiet sounds this far around it.
func din(at: Vector3, reach: float) -> void:
	var one: Din = Din.new()
	one.position = at
	one.reach_m = reach
	add_child(one)
	dins.append(one)


## A machine that keeps drones away from everything around it.
func jammer(at: Vector3, turn: float = 0.0) -> void:
	var one: Jammer = Jammer.new()
	one.position = at
	one.rotation.y = turn
	garrison.add_child(one)
	jammers.append(one)


## One of their drones, which flies from point to point, and then from the start again.
func sentinel(route: PackedVector3Array) -> void:
	var one: Sentinel = Sentinel.new()
	one.route = route
	garrison.add_child(one)


## Feeds every lamp, every noisy machine and every jammer that came after the last generator.
func generator(at: Vector3, turn: float = 0.0) -> void:
	var one: Generator = Generator.new()
	one.position = at
	one.rotation.y = turn
	one.lamps = lamps
	one.dins = dins
	one.jammers = jammers
	lamps = []
	dins = []
	jammers = []
	garrison.add_child(one)


func supplies(kind: Supplies.Kind, at: Vector3, turn: float = 0.0) -> void:
	var one: Supplies = Supplies.new()
	one.kind = kind
	one.position = at
	one.rotation.y = turn
	add_child(one)


## Something to get done. The first one that isn't optional decides the mission.
func goal(objective: Objective, at: Vector3, is_optional: bool = false) -> void:
	objective.position = at
	objective.is_optional = is_optional
	objectives.append(objective)
	garrison.add_child(objective)


## An officer to catch, with a car to run to.
func officer(x: float, z: float, toward: Vector2, route: PackedVector2Array, car: Vector2, car_turn: float, above: float = 0.0) -> Target:
	var target: Target = Target.new()
	target.officer = guard("officer", x, z, toward, route, above)
	target.car_model = put("pickup", car.x, car.y, car_turn)
	# They get in on the driver's side.
	target.car = to_global(on_ground(car.x, car.y) + Vector3(-1.9, 0.0, 0.0).rotated(Vector3.UP, car_turn))
	return target


func pick_up_at(x: float, z: float) -> void:
	extraction = Extraction.new()
	extraction.position = on_ground(x, z)
	add_child(extraction)


## A way in: points on the map, and for helicopters how high above the ground each one is.
## For the squad, and also for the guards' reinforcements.
func way_in(kind: Arrival.Kind, points: Array[Vector3]) -> void:
	var way: PackedVector3Array = []
	for point: Vector3 in points:
		way.append(on_ground(point.x, point.z, point.y))
	entries[kind] = way
	if garrison:
		var marker: Marker3D = Marker3D.new()
		marker.position = way[-1]
		garrison.add_child(marker)


# Openings in a wall: how far along its middle is, how wide it is, and where it starts and ends.

static func door(along: float) -> Vector4:
	return Vector4(along, 1.4, 0.0, 2.3)


static func gate(along: float, width: float) -> Vector4:
	return Vector4(along, width, 0.0, 2.8)


static func window(along: float, width: float = 1.4, storey: int = 0) -> Vector4:
	return Vector4(along, width, 1.0 + storey * STOREY, 2.1 + storey * STOREY)


func add_ground(size: float, land: Callable) -> Ground:
	size_m = size
	ground = Ground.new()
	ground.size_m = size
	ground.land = land
	add_child(ground)
	return ground


## A point on the ground.
func on_ground(x: float, z: float, above: float = 0.0) -> Vector3:
	return Vector3(x, ground.height_at(x, z) + above, z)


func add_solid(at: Vector3, turn: float = 0.0, surface: StringName = &"concrete") -> Solid:
	var solid: Solid = Solid.new()
	solid.set_meta(&"surface", surface)
	solid.accent = accent
	solid.position = at
	solid.rotation.y = turn
	add_child(solid)
	return solid


## Keeps trees and grass out of here.
func take(x: float, z: float, radius: float) -> void:
	_taken.append(Vector3(x, z, radius))


## Four walls, a floor and a roof. The openings are for the walls in the south, east, north and west, each from left to
## right as seen from outside. `pitch` is how high the roof rises, and 0 makes it flat.
func house(at: Vector3, size: Vector3, turn: float, walls: Color, roof: Color, openings: Array[Array], pitch: float = 0.0) -> Solid:
	take(at.x, at.z, Vector2(size.x, size.z).length() / 2.0 + 1.0)
	var house_: Solid = add_solid(at, turn, Solid.sound_of(walls))
	var x: float = size.x / 2.0
	var z: float = size.z / 2.0
	var corners: Array[Vector3] = [Vector3(-x, 0.0, z), Vector3(x, 0.0, z), Vector3(x, 0.0, -z), Vector3(-x, 0.0, -z)]
	house_.box(Vector3(size.x, 0.5, size.z), Vector3(0.0, -0.15, 0.0), FLOOR, Basis.IDENTITY, true, Vector3.UP)
	for side: int in 4:
		var holes: Array[Vector4] = []
		holes.assign(openings[side])
		house_.wall(corners[side], corners[(side + 1) % 4], size.y, walls, holes, Solid.THICK, true)
		_dress(house_, corners[side], corners[(side + 1) % 4], size.y, holes, walls)
	if pitch > 0.0:
		house_.pitched_roof(Vector2(size.x, size.z), size.y, pitch, roof, walls)
		house_.pipe(Vector3(-x - 0.4, size.y + pitch + 0.1, 0.0), Vector3(x + 0.4, size.y + pitch + 0.1, 0.0), 0.09, STEEL)
	else:
		house_.box(Vector3(size.x + 0.5, 0.2, size.z + 0.5), Vector3(0.0, size.y + 0.1, 0.0), roof, Basis.IDENTITY, true, Vector3.DOWN)
		_edge(house_, Vector2(size.x + 0.5, size.z + 0.5), size.y + 0.1)
	return house_


## Steel along the rim of a flat roof.
func _edge(on: Solid, size: Vector2, height: float) -> void:
	for side: float in [-1.0, 1.0] as Array[float]:
		on.box(Vector3(size.x + 0.08, 0.26, 0.08), Vector3(0.0, height, side * size.y / 2.0), STEEL, Basis.IDENTITY, false)
		on.box(Vector3(0.08, 0.26, size.y + 0.08), Vector3(side * size.x / 2.0, height, 0.0), STEEL, Basis.IDENTITY, false)


## What hangs on a wall from outside: posts at its ends, pipes, vents, cables, and signs where there's room between the
## openings. Nobody can touch any of it.
func _dress(on: Solid, from: Vector3, to: Vector3, height: float, holes: Array[Vector4], walls: Color) -> void:
	var way: Vector3 = (to - from).normalized()
	var out: Vector3 = way.cross(Vector3.UP)
	var long: float = from.distance_to(to)
	var face: Vector3 = out * Solid.THICK / 2.0
	on.box(Vector3(0.36, height, 0.36), from + Vector3.UP * height / 2.0, Color(walls.darkened(0.35), Solid.PLATE), Basis.IDENTITY, false)
	on.strip(Solid.Trim.BOLTS, from + face + Vector3.UP * (height - 0.14), to + face + Vector3.UP * (height - 0.14), 0.24, out, walls.darkened(0.3))
	on.pipe(from + way * 0.3 + face * 1.7 + Vector3.UP * (height - 0.42), to - way * 0.3 + face * 1.7 + Vector3.UP * (height - 0.42), 0.035, Color(0.08, 0.08, 0.085, Solid.PLATE), 5)
	# From one opening to the next.
	var ends: Array[float] = [0.3]
	var low: Array[Vector4] = holes.duplicate()
	low.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x < b.x)
	for hole: Vector4 in low:
		if hole.z < STOREY - 0.5:
			ends.append_array([hole.x - hole.y / 2.0 - 0.1, hole.x + hole.y / 2.0 + 0.1])
	ends.append(long - 0.3)
	for i: int in ends.size() / 2:
		var room: float = ends[i * 2 + 1] - ends[i * 2]
		var at: Vector3 = from + way * (ends[i * 2] + ends[i * 2 + 1]) / 2.0 + face
		if room > 0.7:
			_hang_up(on, at, way, out, room, height, walls)


## One thing on a free piece of wall, `room` metres wide.
func _hang_up(on: Solid, at: Vector3, way: Vector3, out: Vector3, room: float, height: float, walls: Color) -> void:
	var dark: Color = walls.darkened(0.45)
	var turn: Basis = Basis(way, Vector3.UP, out)
	match _looks.randi() % (7 if room > 1.5 else 4):
		0:
			for i: int in 2:
				var x: Vector3 = at + way * (i * 0.17 - 0.08) + out * 0.08
				on.pipe(x + Vector3.UP * 0.1, x + Vector3.UP * (height - 0.3), 0.055 - i * 0.02, STEEL if i else RED)
			on.box(Vector3(0.44, 0.09, 0.12), at + out * 0.06 + Vector3.UP * 0.8, STEEL, turn, false)
			on.box(Vector3(0.44, 0.09, 0.12), at + out * 0.06 + Vector3.UP * (height - 0.7), STEEL, turn, false)
		1:
			on.decal(Solid.Sign.LOUVRES, at + Vector3.UP * minf(1.9, height - 0.8), Vector2(0.62, 0.62), out, dark.lightened(0.15))
			on.decal(Solid.Sign.WARNING, at + Vector3.UP * 1.1, Vector2(0.3, 0.3), out, Color(1.0, 0.55, 0.1))
		2:
			on.box(Vector3(0.5, 0.72, 0.2), at + out * 0.1 + Vector3.UP * 1.35, Color(dark, Solid.PLATE), turn, false)
			on.decal(Solid.Sign.HATCH, at + out * 0.2 + Vector3.UP * 1.35, Vector2(0.46, 0.66), out, walls)
			on.pipe(at + out * 0.08 + Vector3.UP * 1.7, at + out * 0.08 + Vector3.UP * (height - 0.42), 0.03, STEEL, 5)
		3:
			on.decal(Solid.Sign.NUMBER, at + Vector3.UP * minf(1.6, height - 0.8), Vector2(0.6, 0.6), out, walls)
		4:
			on.box(Vector3(1.0, 0.66, 0.4), at + out * 0.2 + Vector3.UP * minf(2.1, height - 0.7), Color(walls.darkened(0.2), Solid.PLATE), turn, false)
			on.decal(Solid.Sign.FAN, at + out * 0.4 - way * 0.18 + Vector3.UP * minf(2.1, height - 0.7), Vector2(0.58, 0.58), out, walls)
			on.pipe(at + way * 0.6 + out * 0.1 + Vector3.UP * 0.2, at + way * 0.6 + out * 0.1 + Vector3.UP * (height - 0.42), 0.045, STEEL)
			if on.get_parent() == self:
				smoke(on.transform * (at + out * 0.5 + Vector3.UP * minf(2.2, height - 0.6)), 4.6, 0.5, 0.0, 0.75)
		5:
			on.decal(Solid.Sign.EMBLEM, at + Vector3.UP * minf(1.7, height - 0.9), Vector2(1.1, 1.1), out, accent.darkened(0.25))
		6:
			var mid: float = minf(1.75, height - 0.8)
			on.box(Vector3(1.1, 0.7, 0.1), at + out * 0.05 + Vector3.UP * mid, Color(0.07, 0.07, 0.08, Solid.PLATE), turn, false)
			on.decal(Solid.Sign.TEXT if _looks.randi() % 2 else Solid.Sign.MAP, at + out * 0.1 - way * 0.22 + Vector3.UP * mid, Vector2(0.6, 0.6), out, accent)
			on.decal(Solid.Sign.BUTTONS, at + out * 0.1 + way * 0.3 + Vector3.UP * mid, Vector2(0.36, 0.36), out, accent)


## Two storeys, 14 by 10 m, with a flat roof and stairs inside. `more` adds openings to its walls, in the same order as
## for a house.
func office(at: Vector3, turn: float, walls: Color, more: Array[Array] = [[], [], [], []]) -> Solid:
	take(at.x, at.z, 10.5)
	var office_: Solid = add_solid(at, turn)
	var tall: float = STOREY * 2.0 + 0.3
	var openings: Array[Array] = [
		[window(2.6), door(7.0), window(11.4), window(2.6, 1.6, 1), window(7.0, 1.6, 1), window(11.4, 1.6, 1)],
		[window(3.0), window(3.0, 1.4, 1), window(7.5, 1.4, 1)],
		[door(2.2), window(6.0), window(3.4, 1.4, 1)],
		[window(7.0), window(6.0, 1.4, 1)]]
	var corners: Array[Vector3] = [Vector3(-7, 0, 5), Vector3(7, 0, 5), Vector3(7, 0, -5), Vector3(-7, 0, -5)]
	office_.box(Vector3(14.0, 0.5, 10.0), Vector3(0.0, -0.15, 0.0), FLOOR, Basis.IDENTITY, true, Vector3.UP)
	for side: int in 4:
		var holes: Array[Vector4] = []
		holes.assign(openings[side] + more[side])
		office_.wall(corners[side], corners[(side + 1) % 4], tall, walls, holes, Solid.THICK, true)
		_dress(office_, corners[side], corners[(side + 1) % 4], tall, holes, walls)
		# A ledge between the storeys, with a light under it.
		var way: Vector3 = (corners[(side + 1) % 4] - corners[side]).normalized()
		var out: Vector3 = way.cross(Vector3.UP)
		var ledge: Vector3 = (corners[side] + corners[(side + 1) % 4]) / 2.0 + out * 0.2 + Vector3.UP * 2.86
		var long: float = corners[side].distance_to(corners[(side + 1) % 4])
		office_.box(Vector3(long + 0.5, 0.2, 0.26), ledge, Color(walls.darkened(0.4), Solid.PLATE), Basis(way, Vector3.UP, out), false)
		office_.strip(Solid.Trim.LIGHT, ledge - way * long * 0.5 + out * 0.13, ledge + way * long * 0.5 + out * 0.13, 0.07, out, accent)
	var inner: Color = Solid.LINING.darkened(0.15)
	office_.wall(Vector3(2.2, 0.1, 5), Vector3(2.2, 0.1, -5), 2.8, inner, [door(6.8)], 0.14)
	office_.wall(Vector3(2.2, 3.1, 5), Vector3(2.2, 3.1, -5), 3.2, inner, [door(5.6)], 0.14)
	office_.stairs(Vector3(-5.0, 0.1, -4.05), Vector3.RIGHT, 3.0, 1.5, Color(TREAD, Solid.TREAD + Solid.INDOORS))
	var floor_: Color = Color(FLOOR, Solid.SLAB + Solid.INDOORS)
	office_.box(Vector3(14.0, 0.2, 8.1), Vector3(0.0, 3.0, 0.95), floor_)
	office_.box(Vector3(7.8, 0.2, 1.9), Vector3(3.1, 3.0, -4.05), floor_)
	office_.box(Vector3(1.8, 0.2, 1.9), Vector3(-6.1, 3.0, -4.05), floor_)
	office_.box(Vector3(4.4, 0.9, 0.08), Vector3(-3.0, 3.55, -3.1), Color(STEEL, Solid.STEEL + Solid.INDOORS))
	office_.box(Vector3(14.4, 0.24, 10.4), Vector3(0.0, tall + 0.1, 0.0), DARK_CONCRETE, Basis.IDENTITY, true, Vector3.DOWN)
	for side: float in [-1.0, 1.0] as Array[float]:
		office_.box(Vector3(14.4, 0.6, 0.2), Vector3(0.0, tall + 0.4, side * 5.1), walls)
		office_.box(Vector3(0.2, 0.6, 10.4), Vector3(side * 7.1, tall + 0.4, 0.0), walls)
	return office_


## A platform on posts, with a railing, a roof, and stairs up its side.
func tower(at: Vector3, turn: float, height: float = 5.0) -> Solid:
	take(at.x, at.z, 5.0)
	var tower_: Solid = add_solid(at, turn, &"metal")
	for x: float in [-1.4, 1.4] as Array[float]:
		for z: float in [-1.4, 1.4] as Array[float]:
			tower_.box(Vector3(0.22, height + 3.0, 0.22), Vector3(x, height / 2.0 + 0.5, z), STEEL)
	tower_.box(Vector3(3.2, 0.2, 3.2), Vector3(0.0, height - 0.1, 0.0), TREAD)
	tower_.box(Vector3(3.8, 0.12, 3.8), Vector3(0.0, height + 2.1, 0.0), DARK_PANELS)
	_edge(tower_, Vector2(3.8, 3.8), height + 2.1)
	# Struts, a searchlight on the roof, and a line of light that shows who it belongs to.
	for side: int in 4:
		var facing: Basis = Basis(Vector3.UP, side * PI / 2.0)
		tower_.pipe(facing * Vector3(-1.4, 0.2, 1.4), facing * Vector3(1.4, height - 0.3, 1.4), 0.04, STEEL, 5)
		tower_.pipe(facing * Vector3(1.4, 0.2, 1.4), facing * Vector3(-1.4, height - 0.3, 1.4), 0.04, STEEL, 5)
		tower_.strip(Solid.Trim.LIGHT, facing * Vector3(-1.6, height + 2.1, 1.94), facing * Vector3(1.6, height + 2.1, 1.94), 0.06, facing * Vector3.BACK, accent)
	tower_.pipe(Vector3(1.2, height + 2.1, -1.2), Vector3(1.2, height + 4.4, -1.2), 0.025, STEEL, 5)
	tower_.box(Vector3(0.7, 0.42, 0.5), Vector3(-0.9, height + 2.4, 0.9), Color(0.1, 0.1, 0.1, Solid.PLATE), Basis.IDENTITY, false)
	tower_.decal(Solid.Sign.LAMP, Vector3(-0.9, height + 2.4, 1.15), Vector2(0.4, 0.4), Vector3.BACK, Lamp.COLD)
	for side: float in [-1.5, 1.5] as Array[float]:
		tower_.box(Vector3(3.2, 0.9, 0.08), Vector3(0.0, height + 0.45, side), PANELS)
	tower_.box(Vector3(0.08, 0.9, 3.2), Vector3(-1.5, height + 0.45, 0.0), PANELS)
	tower_.box(Vector3(0.08, 0.9, 1.35), Vector3(1.5, height + 0.45, 0.93), PANELS)
	var run: float = roundi(height / Solid.STEP_UP) * Solid.STEP_IN
	tower_.stairs(Vector3(1.6 + run, 0.0, -0.65), Vector3.LEFT, height, 1.5, TREAD)
	tower_.box(Vector3(run, 0.08, 0.08), Vector3(1.6 + run / 2.0, height / 2.0 + 0.9, 0.12), STEEL, Basis(Vector3.BACK, -atan2(height, run)), false)
	return tower_


## A lattice of steel that can be seen from everywhere, with a red light on top.
func mast(at: Vector3, height: float, wide: float = 2.2) -> Solid:
	take(at.x, at.z, wide)
	var mast_: Solid = add_solid(at, 0.0, &"metal")
	var leaning: float = atan2(wide * 0.36, height)
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)] as Array[Vector2]:
		var foot: Vector3 = Vector3(side.x, 0.0, side.y) * wide / 2.0
		mast_.box(Vector3(0.14, height, 0.14), foot * 0.64 + Vector3.UP * height / 2.0, RED if side.x > 0.0 else STEEL,
				Basis(Vector3(side.y, 0.0, -side.x).normalized(), -leaning))
	var floors: int = roundi(height / 2.4)
	for i: int in floors:
		var share: float = (i + 1.0) / floors
		var reach: float = wide * lerpf(1.0, 0.28, share)
		for turn: int in 4:
			var facing: Basis = Basis(Vector3.UP, turn * PI / 2.0)
			var up: Vector3 = Vector3.UP * height * share
			mast_.box(Vector3(reach, 0.07, 0.07), facing * Vector3(0.0, 0.0, reach / 2.0) + up, STEEL, facing, false)
			var rise: float = height / floors
			mast_.box(Vector3(Vector2(reach, rise).length(), 0.05, 0.05), facing * Vector3(0.0, 0.0, reach / 2.0) + up - Vector3.UP * rise / 2.0, STEEL,
					facing * Basis(Vector3.BACK, atan2(rise, reach) * (1.0 if i % 2 else -1.0)), false)
	beacon(at + Vector3.UP * (height + 0.2))
	return mast_


## A small red light that only marks a place, and blinks.
func beacon(at: Vector3) -> void:
	var bulb: SphereMesh = SphereMesh.new()
	bulb.radius = 0.2
	bulb.height = 0.4
	bulb.radial_segments = 8
	bulb.rings = 4
	_glow(bulb, at, Color(1.0, 0.1, 0.04), true)


## Something that's hot, or a lit panel. It lights up nothing by itself.
func glow(size: Vector3, at: Vector3, color: Color) -> void:
	var panel: BoxMesh = BoxMesh.new()
	panel.size = size
	_glow(panel, at, color)


func _glow(mesh: PrimitiveMesh, at: Vector3, color: Color, blinks: bool = false) -> void:
	mesh.material = paint_that_glows(color, blinks)
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## The same one for the same colour, so there's less to warm up.
static func paint_that_glows(color: Color, blinks: bool = false) -> ShaderMaterial:
	var key: String = color.to_html() + str(blinks)
	if key not in _glowing:
		var paint: ShaderMaterial = ShaderMaterial.new()
		paint.shader = GLOW
		paint.set_shader_parameter("color", color)
		paint.set_shader_parameter("blinks", float(blinks))
		_glowing[key] = paint
	return _glowing[key]


## Panels between posts that follow the ground from point to point.
func fence(points: PackedVector2Array, color: Color = DARK_CONCRETE, height: float = FENCE, thick: float = 0.14) -> void:
	for i: int in points.size() - 1:
		var length: float = points[i].distance_to(points[i + 1])
		var panels: int = maxi(roundi(length / 4.0), 1)
		var solid: Solid = add_solid(Vector3.ZERO)
		for panel: int in panels:
			var from: Vector2 = points[i].lerp(points[i + 1], float(panel) / panels)
			var to: Vector2 = points[i].lerp(points[i + 1], float(panel + 1) / panels)
			var low: float = minf(ground.height_at(from.x, from.y), ground.height_at(to.x, to.y))
			solid.wall(Vector3(from.x, low - 0.4, from.y), Vector3(to.x, low - 0.4, to.y), height + 0.4, color.darkened(random.randf() * 0.12), [], thick)
			solid.box(Vector3(0.24, height + 0.6, 0.24), Vector3(from.x, low + height / 2.0 - 0.2, from.y), Color(color.darkened(0.45), Solid.PLATE))
			_dress_fence(solid, from, to, low, height, thick, panel)
			take(from.x, from.y, 3.0)
			take(to.x, to.y, 3.0)


## Steel on top of a panel, and now and then a line of light, a sign or a pair of pipes on either side of it.
func _dress_fence(on: Solid, from: Vector2, to: Vector2, low: float, height: float, thick: float, panel: int) -> void:
	var start: Vector3 = Vector3(from.x, low, from.y)
	var end: Vector3 = Vector3(to.x, low, to.y)
	var way: Vector3 = (end - start).normalized()
	var top: Vector3 = Vector3.UP * height
	on.box(Vector3(start.distance_to(end), 0.1, thick + 0.12), (start + end) / 2.0 + top, STEEL, Basis(way, Vector3.UP, way.cross(Vector3.UP)), false)
	for side: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = way.cross(Vector3.UP) * side
		var face: Vector3 = out * thick / 2.0
		on.strip(Solid.Trim.HAZARD, start + way * 0.2 + face + Vector3.UP * 0.5, end - way * 0.2 + face + Vector3.UP * 0.5, 0.16, out)
		if panel % 3 == 1:
			on.strip(Solid.Trim.LIGHT, start + way * 0.5 + face + top * 0.93, end - way * 0.5 + face + top * 0.93, 0.05, out, accent)
		match _looks.randi() % 9:
			0:
				on.decal(Solid.Sign.EMBLEM, (start + end) / 2.0 + face + top * 0.56, Vector2(1.2, 1.2), out, accent.darkened(0.25))
			1:
				on.decal(Solid.Sign.NUMBER, (start + end) / 2.0 + face + top * 0.55, Vector2(0.9, 0.9), out, DARK_CONCRETE)
			2:
				on.strip(Solid.Trim.LETTERS, start + way * 0.4 + face + top * 0.62, end - way * 0.4 + face + top * 0.62, 0.34, out, DARK_CONCRETE)
			3:
				for k: int in 2:
					on.pipe(start + way * 0.1 + out * (thick / 2.0 + 0.07) + top * (0.3 + k * 0.07), end + out * (thick / 2.0 + 0.07) + top * (0.3 + k * 0.07), 0.05, STEEL, 6)


## One model from world/props/, on the ground unless `at` says otherwise.
func prop(name: String, at: Vector3, turn: float = 0.0, parent: Node3D = self) -> Node3D:
	var node: Node3D = Prop.create(name)
	node.position = at
	node.rotation.y = turn
	parent.add_child(node)
	if parent == self:
		take(at.x, at.z, Prop.mesh_of(name).get_aabb().get_longest_axis_size() / 2.0 + 0.4)
	return node


## The same, by its place on the map.
func put(name: String, x: float, z: float, turn: float = 0.0) -> Node3D:
	if name in SMOKING:
		smoke(on_ground(x, z, 1.0), _looks.randf_range(14.0, 22.0), _looks.randf_range(1.6, 2.4))
	return prop(name, on_ground(x, z), turn)


## A column of smoke that rises so high and starts so wide. `dark` goes from steam to burning oil. Nobody can hide in it.
func smoke(at: Vector3, high: float, wide: float, dark: float = 0.85, much: float = 0.6) -> void:
	for i: int in PUFFS:
		_puffs.append(Transform3D(Basis.from_scale(Vector3.ONE * high), at))
		_puff_looks.append(Color((i + _looks.randf() * 0.6) / PUFFS, wide, dark, much))


## All of the smoke, drawn in one go.
func _let_it_smoke() -> void:
	if not _puffs:
		return
	var puffs: MultiMesh = MultiMesh.new()
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.use_custom_data = true
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = _puffs.size()
	for i: int in _puffs.size():
		puffs.set_instance_transform(i, _puffs[i])
		puffs.set_instance_custom_data(i, _puff_looks[i])
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.multimesh = puffs
	view.material_override = preload("res://look/plume.tres")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves them far from where they start.
	view.custom_aabb = AABB(Vector3(-size_m, -40.0, -size_m) / 2.0, Vector3(size_m, 160.0, size_m))
	add_child(view)


## Bushes close together. Whoever lies still between them is hard to see, and so is what's behind them.
func thicket(x: float, z: float, radius: float, kinds: Array[String] = ["bush_1", "bush_2", "bush_3"]) -> void:
	var count: int = roundi(radius * radius * 2.2)
	var spots: Array[Transform3D] = []
	for i: int in count:
		var away: Vector2 = Vector2.from_angle(random.randf() * TAU) * sqrt(random.randf()) * radius
		spots.append(_planted(x + away.x, z + away.y, random.randf_range(0.8, 1.3)))
	copies(kinds[random.randi() % kinds.size()], spots, 90.0)
	add_hiding_place(Vector3(radius * 1.9, 1.7, radius * 1.9), on_ground(x, z, 0.8), true)
	take(x, z, radius)


## Tall grass. It hides someone who lies in it, but nobody else.
func meadow(x: float, z: float, radius: float) -> void:
	var spots: Array[Transform3D] = []
	for i: int in roundi(radius * radius * 0.45):
		var away: Vector2 = Vector2.from_angle(random.randf() * TAU) * sqrt(random.randf()) * maxf(radius - TUFTS_M / 2.0, 1.0)
		spots.append(_laid(x + away.x, z + away.y))
	_copy(_tufts(0.85, dry_weeds), spots, 50.0, false)
	add_hiding_place(Vector3(radius * 1.8, 0.7, radius * 1.8), on_ground(x, z, 0.3), false)
	take(x, z, radius)


## Mud, or anything else that's soft enough to sink into. Whoever lies in it is hard to see.
func mud(x: float, z: float, length: float, width: float, turn: float = 0.0, kind: Ground.Kind = Ground.Kind.MUD) -> void:
	var half: Vector2 = Vector2.from_angle(-turn) * length / 2.0
	ground.road(PackedVector2Array([Vector2(x, z) - half, Vector2(x, z) + half]), width, kind)
	add_hiding_place(Vector3(length, 0.7, width), on_ground(x, z, 0.3), false).rotation.y = turn
	take(x, z, length / 2.0)


func add_hiding_place(size: Vector3, at: Vector3, blocks_sight: bool) -> HidingPlace:
	var place: HidingPlace = HidingPlace.new()
	place.size = size
	place.blocks_sight = blocks_sight
	place.position = at
	add_child(place)
	return place


## Short grass on up to `count` patches, wherever `wants` allows it.
func grow_grass(count: int, wants: Callable) -> void:
	var half: float = size_m / 2.0 - TUFTS_M
	var kinds: Array[Mesh] = [_tufts(0.3, weeds), _tufts(0.42, dry_weeds)]
	var patches: Dictionary[Vector3i, Array] = {}
	for i: int in count:
		await breathe()
		var x: float = random.randf_range(-half, half)
		var z: float = random.randf_range(-half, half)
		if random.randf() > (wants.call(x, z) as float) or not _is_free(x, z, 0.0) or ground.off_road(Vector2(x, z)) < 1.6:
			continue
		var key: Vector3i = Vector3i(floori(x / PATCH_M * 2.0), floori(z / PATCH_M * 2.0), random.randi() % kinds.size())
		if key not in patches:
			patches[key] = []
		patches[key].append(_laid(x, z))
	for key: Vector3i in patches:
		var spots: Array[Transform3D] = []
		spots.assign(patches[key])
		await breathe()
		grass.append(_copy(kinds[key.z], spots, GRASS_SEEN_M[-1], false))


## Tufts on a square of ground, as one mesh.
func _tufts(tall: float, color: Color) -> Mesh:
	var drawing: SurfaceTool = SurfaceTool.new()
	drawing.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tuft: int in TUFTS:
		var root: Vector3 = Vector3(random.randf_range(-0.5, 0.5), 0.0, random.randf_range(-0.5, 0.5)) * TUFTS_M
		var shade: Color = color.darkened(random.randf() * 0.25)
		for blade: int in BLADES:
			var turn: float = random.randf() * TAU
			var lean: float = random.randf_range(0.15, 0.5)
			var height: float = random.randf_range(0.7, 1.15)
			# More draws from `random` would move whatever is planted after this, so two smaller ones follow from the first.
			for less: float in [0.0, 0.24, 0.45] as Array[float]:
				var out: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, turn + less * 9.0)
				_blade(drawing, root + out * 0.05, out * tall * lean * (1.0 + less * 1.6), tall * height * (1.0 - less), shade.darkened(less * 0.4))
	var mesh: Mesh = drawing.commit()
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = GRASS
	mesh.surface_set_material(0, paint)
	return mesh


## One that bends over. Its corners all lie on its middle, and the shader makes it wider: thin nearby, and further away
## just wide enough not to flicker.
func _blade(drawing: SurfaceTool, foot: Vector3, bend: Vector3, tall: float, color: Color) -> void:
	var side: Vector3 = bend.cross(Vector3.UP).normalized()
	var corners: Array[Vector3] = []
	for up: float in [0.0, 0.0, 0.55, 0.55, 1.0] as Array[float]:
		corners.append(Vector3(up, 1.0 - up * up, -1.0 if corners.size() % 2 else 1.0))
	for i: int in [0, 1, 2, 1, 3, 2, 2, 3, 4] as Array[int]:
		var up: float = corners[i].x
		drawing.set_color(Color(color.darkened(0.55 * (1.0 - up)), up))
		drawing.set_normal(side * corners[i].z)
		drawing.set_uv(Vector2(corners[i].y * tall * 0.026, 0.0))
		drawing.add_vertex(foot + bend * up * up + Vector3.UP * tall * up)


## Flat on the slope there.
func _laid(x: float, z: float) -> Transform3D:
	var slope: Vector3 = Vector3(ground.height_at(x - 1.0, z) - ground.height_at(x + 1.0, z), 2.0,
			ground.height_at(x, z - 1.0) - ground.height_at(x, z + 1.0)).normalized()
	return Transform3D(Basis(Quaternion(Vector3.UP, slope)) * Basis(Vector3.UP, random.randf() * TAU), on_ground(x, z, -0.02))


## How big a patch is that vanishes in one go. What vanishes sooner needs smaller ones.
static func patch_m(seen_m: float) -> float:
	return PATCH_M if seen_m > 100.0 else PATCH_M / 2.0


## Plants up to `count` of these wherever `wants` allows it: a function of x and z that gives the chance, from 0 to 1.
## With a `trunk`, a radius in metres, people and bullets can't pass.
func scatter(names: Array[String], count: int, wants: Callable, trunk: float = 0.0, seen_m: float = 200.0, shadows: bool = true) -> void:
	var half: float = size_m / 2.0 - 1.0
	var patches: Dictionary[Vector3i, Array] = {}
	for i: int in count:
		await breathe()
		var x: float = random.randf_range(-half, half)
		var z: float = random.randf_range(-half, half)
		if random.randf() > (wants.call(x, z) as float) or not _is_free(x, z, trunk):
			continue
		# Two kinds in each patch look varied enough, and draw faster than all of them.
		var patch: Vector2i = Vector2i(floori(x / patch_m(seen_m)), floori(z / patch_m(seen_m)))
		var kind: int = posmod(patch.x * 7 + patch.y * 3 + random.randi() % 2, names.size())
		var key: Vector3i = Vector3i(patch.x, patch.y, kind)
		if key not in patches:
			patches[key] = []
		patches[key].append(_planted(x, z, random.randf_range(0.8, 1.2)))
		if trunk > 0.0:
			take(x, z, 1.3)
	for key: Vector3i in patches:
		var spots: Array[Transform3D] = []
		spots.assign(patches[key])
		await breathe()
		copies(names[key.z], spots, seen_m, shadows)
		if trunk > 0.0:
			_add_trunks(spots, trunk)
			_add_treetops(Prop.shape_of(names[key.z]), spots)


## Many of the same, drawn in one go. They vanish together, `seen_m` from their middle.
func copies(name: String, spots: Array[Transform3D], seen_m: float, shadows: bool = true) -> void:
	_copy(Prop.mesh_of(name), spots, seen_m, shadows)


func _copy(mesh: Mesh, spots: Array[Transform3D], seen_m: float, shadows: bool) -> MultiMeshInstance3D:
	var middle: Vector3 = Vector3.ZERO
	for spot: Transform3D in spots:
		middle += spot.origin / spots.size()
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i: int in spots.size():
		many.set_instance_transform(i, spots[i].translated(-middle))
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.multimesh = many
	view.position = middle
	view.visibility_range_end = seen_m
	if not shadows:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


## Walls nobody sees at the edge of the zone, higher than any drone flies.
func close_off(margin: float = 5.0) -> void:
	var half: float = size_m / 2.0 - margin
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD] as Array[Vector3]:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = Vector3(1.0 if side.x else size_m, 220.0, 1.0 if side.z else size_m)
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		var body: StaticBody3D = StaticBody3D.new()
		body.position = side * half
		body.add_child(collision)
		add_child(body)


func _planted(x: float, z: float, scale_: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * scale_), on_ground(x, z, -0.05))


func _is_free(x: float, z: float, trunk: float) -> bool:
	if ground.off_road(Vector2(x, z)) < (1.5 if trunk > 0.0 else 1.1):
		return false
	for spot: Vector3 in _taken:
		if Vector2(spot.x - x, spot.y - z).length_squared() < spot.z * spot.z:
			return false
	return true


func _add_trunks(spots: Array[Transform3D], radius: float) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", &"wood")
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(radius * 1.8, 5.0, radius * 1.8)
	for spot: Transform3D in spots:
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.position = spot.origin + Vector3.UP * 2.0
		body.add_child(collision)
	add_child(body)


## Only drones ask about these: whoever is under them can't be seen from above.
func _add_treetops(shape: Shape3D, spots: Array[Transform3D]) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Drone.TREETOPS
	body.collision_mask = 0
	for spot: Transform3D in spots:
		var collision: CollisionShape3D = CollisionShape3D.new()
		collision.shape = shape
		collision.transform = spot
		body.add_child(collision)
	add_child(body)
