extends Level
## Story 6.5: a fortress on a hill, with a wall within a wall, a keep inside both, and alarms in every ring. The general
## waits at the top of the keep.
##
## Besides the gates, rubble leads up onto the western wall, a charge opens a weak spot in it, and a path up the cliff
## ends at a door in the north that skips the outer ring. From the walls around the court, a bridge leads to the keep.

## How high the outer yard and the inner court lie.
const YARD: float = 7.0
const COURT: float = 9.5
## How far above them people walk on the walls. The keep's upper floor is level with the inner ones.
const WALL: float = 3.4
const INNER_WALL: float = 4.1
const THICK: float = 2.4
const PARAPET: float = 0.35
const KEEP: Vector3 = Vector3(0.0, COURT, -31.0)
const STONE: Color = Color(0.44, 0.42, 0.41, Solid.CONCRETE)
const DARK_STONE: Color = Color(0.26, 0.255, 0.26, Solid.CONCRETE)
const ARMOUR: Color = Color(0.17, 0.165, 0.17, Solid.PLATE)
const BLACK: Color = Color(0.05, 0.05, 0.055, Solid.PLATE)
## About how far apart the ribs on the walls are.
const RIBS_M: float = 6.2
const TREES: Array[String] = ["pine_2", "pine_3", "birch_2", "birch_3"]

var _hills: FastNoiseLite = FastNoiseLite.new()
var _woods: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	haze = Color(0.52, 0.39, 0.36)
	zenith = Color(0.24, 0.22, 0.27)
	city = Color(1.0, 0.18, 0.1)
	skyline = 3
	accent = Color(1.0, 0.07, 0.03)
	seen_from = Vector3(-58.0, 36.0, 62.0)
	seen_toward = Vector3(2.0, 9.0, -14.0)
	var middle: Vector2 = Vector2(0.0, -7.0)
	floors = [Floor.new("Upper floor", middle, 96.0, 16.6), Floor.new("Court", middle, 96.0, 11.7), Floor.new("Yard", middle, 96.0, 9.2)]


func _lay_out() -> void:
	_hills.seed = 47
	_hills.frequency = 0.02
	_woods.seed = 21
	_woods.frequency = 0.03
	add_ground(240.0, _land)
	ground.soil = Color(1.0, 0.93, 0.9)
	ground.dry_soil = Color(1.0, 0.83, 0.75)
	ground.rock_slope = 0.24
	await breathe()
	ground.level(Rect2(-50.0, -51.0, 100.0, 89.0), YARD, 5.0)
	# Rubble up to the top of the western wall. The yard behind that is as flat as everywhere else.
	ground.ramp(Vector3(-65.0, 4.4, -16.0), Vector3(-48.4, YARD + WALL, -16.0), 4.0, 4.0)
	ground.level(Rect2(-46.0, -48.0, 92.0, 82.0), YARD, 1.0)
	ground.level(Rect2(-27.0, -50.0, 54.0, 48.0), COURT, 6.0)
	ground.ramp(Vector3(-10.0, YARD, 13.0), Vector3(-10.0, COURT, -3.0), 5.0, 3.0)
	# The path up the cliff.
	ground.ramp(Vector3(-32.0, 0.8, -67.0), Vector3(13.0, COURT, -53.4), 4.0, 3.0)
	# In front of the door there's room for four people side by side.
	ground.level(Rect2(8.0, -57.4, 15.0, 8.0), COURT, 2.0)
	# Where helicopters land, for the way in and the way out.
	ground.level(Rect2(-40.0, -108.0, 20.0, 17.0), 0.6, 8.0)
	ground.level(Rect2(79.0, -20.0, 19.0, 19.0), 1.0, 12.0)
	# A bank of earth hides the place where trucks stop.
	ground.level(Rect2(-34.0, 86.0, 20.0, 4.0), 5.0, 6.0)
	ground.road(PackedVector2Array([Vector2(-32, 125), Vector2(-28, 104), Vector2(-8, 97), Vector2(1, 80), Vector2(12, 60), Vector2(14, 33)]), 6.0)
	ground.road(PackedVector2Array([Vector2(14, 33), Vector2(14, 20), Vector2(-8, 13), Vector2(-10, -3)]), 5.0)
	ground.road(PackedVector2Array([Vector2(-38, 23), Vector2(40, 23)]), 15.0)
	ground.road(PackedVector2Array([Vector2(-40, 20), Vector2(-40, -42)]), 8.0)
	ground.road(PackedVector2Array([Vector2(40, 20), Vector2(40, -42)]), 8.0)
	ground.road(PackedVector2Array([Vector2(-32, -67), Vector2(13, -53), Vector2(17, -50)]), 2.4, Ground.Kind.TRACK)
	ground.road(PackedVector2Array([Vector2(-90, 10), Vector2(-74, -6), Vector2(-64, -16)]), 1.6, Ground.Kind.TRACK)
	ground.road(PackedVector2Array([Vector2(47, -14), Vector2(62, -13), Vector2(80, -10)]), 2.6, Ground.Kind.TRACK)
	await ground.build(breathe)
	await breathe()
	close_off()
	for part: Callable in [_outer_walls, _inner_walls, _bridge, _keep, _keep_inside, _yard, _court, _outside, _plants] as Array[Callable]:
		await breathe()
		await part.call()


func _land(x: float, z: float) -> float:
	var out: float = maxf(absf(x), absf(z))
	var height: float = _hills.get_noise_2d(x, z) * 4.0
	# The hill it stands on. In the north that ends in a cliff.
	var away: Vector2 = Vector2(maxf(absf(x) - 51.0, 0.0) / 30.0, maxf(z - 39.0, 0.0) / 32.0 + maxf(-52.0 - z, 0.0) / 7.0)
	height += YARD * (1.0 - smoothstep(0.0, 1.0, away.length()))
	# Ridges that keep whoever arrives in the west and north out of sight.
	height += 6.0 * exp(-pow((x + 80.0) / 6.0, 2.0)) * smoothstep(40.0, 24.0, absf(z - 14.0))
	height += 7.0 * exp(-pow((z + 82.0) / 6.0, 2.0)) * smoothstep(42.0, 27.0, absf(x + 4.0))
	if absf(x + 31.0) < 14.0 and z > 0.0:
		out = absf(x)
	return height + (24.0 + _hills.get_noise_2d(x * 2.0, z * 2.0) * 16.0) * smoothstep(97.0, 121.0, out)


## A wall that people can walk on, from one point on the ground to another, with a parapet on its `out` side. `openings`
## are doors, as in any other wall. `gaps` are holes in the parapet, from one end to the other: how far along each one's
## middle is, and how wide it is.
func _rampart(from: Vector3, to: Vector3, height: float, out: Vector3, openings: Array[Vector4] = [], gaps: Array[Vector2] = []) -> void:
	var rampart: Solid = add_solid(from)
	var way: Vector3 = to - from
	var turn: Basis = Basis(Vector3.UP, atan2(-way.z, way.x))
	rampart.wall(Vector3.ZERO, way, height, STONE, openings, THICK)
	rampart.box(Vector3(way.length(), 0.18, THICK + 0.24), way / 2.0 + Vector3.UP * (height - 0.32), DARK_STONE, turn, false)
	var ends: Array[float] = [0.0]
	for gap: Vector2 in gaps:
		ends.append_array([gap.x - gap.y / 2.0, gap.x + gap.y / 2.0])
	ends.append(way.length())
	for i: int in ends.size() / 2:
		_parapet(rampart, way.normalized() * ends[i * 2] + out * (THICK - PARAPET) / 2.0 + Vector3.UP * height,
				way.normalized() * ends[i * 2 + 1] + out * (THICK - PARAPET) / 2.0 + Vector3.UP * height)
	# Ribs with lights in them, and a line of light under the walkway.
	var ribs: int = floori(way.length() / RIBS_M)
	for i: int in ribs:
		var along: float = way.length() * (i + 0.5) / ribs
		if openings.any(func(hole: Vector4) -> bool: return absf(hole.x - along) < hole.y / 2.0 + 0.6):
			continue
		var foot: Vector3 = way.normalized() * along + out * THICK / 2.0
		rampart.box(Vector3(0.8, height + 0.5, 0.5), foot + Vector3.UP * (height - 0.1) / 2.0, ARMOUR, turn, false)
		rampart.strip(Solid.Trim.LIGHT, foot + out * 0.25 + Vector3.UP * height * 0.3, foot + out * 0.25 + Vector3.UP * (height - 0.3), 0.1, out, accent)
		if i % 3 == 1:
			rampart.decal(Solid.Sign.LOUVRES if i % 2 else Solid.Sign.NUMBER, foot + way.normalized() * 2.6 + Vector3.UP * height * 0.5, Vector2(1.3, 1.3), out, STONE)
	var ledge: Vector3 = out * (THICK / 2.0 + 0.12) + Vector3.UP * (height - 0.32)
	rampart.strip(Solid.Trim.LIGHT, ledge, ledge + way, 0.05, out, accent)


## Hides whoever crouches behind it. Between the blocks and under the rail there's room to shoot.
func _parapet(on: Solid, from: Vector3, to: Vector3, color: Color = STONE) -> void:
	var way: Vector3 = to - from
	var turn: Basis = Basis(Vector3.UP, atan2(-way.z, way.x))
	on.box(Vector3(way.length(), 0.95, PARAPET), (from + to) / 2.0 + Vector3.UP * 0.475, color, turn)
	var teeth: int = maxi(floori(way.length() / 2.4), 1)
	for i: int in teeth:
		on.box(Vector3(1.2, 0.75, PARAPET), from.lerp(to, (i + 0.5) / teeth) + Vector3.UP * 1.325, ARMOUR, turn)
	on.box(Vector3(way.length(), 0.2, PARAPET + 0.3), (from + to) / 2.0 + Vector3.UP * 1.78, ARMOUR, turn, false)


## A round tower nobody can enter. The big ones have a gun on top that waits for aircraft.
func _turret(at: Vector3, radius: float, height: float) -> void:
	var turret: Solid = add_solid(at)
	var roof: float = height + 0.34 + radius * 0.14
	turret.drum(radius, height, Vector3.ZERO, STONE.darkened(0.05), radius * 0.95)
	turret.drum(radius * 1.06, 0.9, Vector3.UP * (height - 0.9), ARMOUR)
	turret.drum(radius * 0.86, 0.34, Vector3.UP * height, BLACK)
	turret.drum(radius, radius * 0.14, Vector3.UP * (height + 0.34), ARMOUR, radius * 0.86)
	turret.ring(Solid.Trim.LIGHT, radius * 1.065, Vector3.UP * (height - 0.45), 0.1, accent)
	for i: int in 4:
		var way: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * (i * 5 + 2.5) / Solid.DRUM_SIDES)
		turret.strip(Solid.Trim.LIGHT, way * radius * 0.982 + Vector3.UP * 1.4, way * radius * 0.948 + Vector3.UP * (height - 1.3), 0.12, way, accent)
	if radius < 3.0:
		turret.pipe(Vector3.UP * roof, Vector3.UP * (roof + radius * 1.6), 0.05, STEEL)
		return
	var aim: Basis = Basis(Vector3.UP, atan2(-at.x, -at.z))
	turret.box(Vector3(2.5, 1.0, 3.0), Vector3.UP * (roof + 0.5), ARMOUR, aim)
	turret.box(Vector3(1.3, 0.5, 1.8), Vector3.UP * (roof + 1.2) + aim.z * 0.4, DARK_PANELS, aim)
	turret.strip(Solid.Trim.LIGHT, Vector3.UP * (roof + 1.22) + aim * Vector3(-0.4, 0.0, -0.5), Vector3.UP * (roof + 1.22) + aim * Vector3(0.4, 0.0, -0.5), 0.1, -aim.z, accent)
	for side: float in [-0.62, 0.62] as Array[float]:
		var from: Vector3 = Vector3.UP * (roof + 0.62) + aim * Vector3(side, 0.0, -1.4)
		var to: Vector3 = from + aim * Vector3(0.0, 0.55, -4.2)
		turret.pipe(from, to, 0.1, STEEL)
		turret.pipe(from.lerp(to, 0.86), to, 0.17, ARMOUR)
		turret.pipe(from, from.lerp(to, 0.3), 0.19, ARMOUR)


func _outer_walls() -> void:
	_rampart(Vector3(-46.0, YARD, 34.0), Vector3(7.8, YARD, 34.0), WALL, Vector3.BACK)
	_rampart(Vector3(20.2, YARD, 34.0), Vector3(46.0, YARD, 34.0), WALL, Vector3.BACK)
	_rampart(Vector3(-46.0, YARD, 34.0), Vector3(-46.0, YARD, -48.0), WALL, Vector3.LEFT, [Vector4(20.0, 2.2, 0.0, 2.6)], [Vector2(50.0, 3.0)] as Array[Vector2])
	_rampart(Vector3(46.0, YARD, -48.0), Vector3(46.0, YARD, 34.0), WALL, Vector3.RIGHT, [Vector4(34.0, 2.6, 0.0, 2.8)])
	# As high as the walls around the court, which it's a part of.
	_rampart(Vector3(-46.0, YARD, -48.0), Vector3(46.0, YARD, -48.0), COURT - YARD + INNER_WALL, Vector3.FORWARD, [Vector4(63.0, 2.4, COURT - YARD, COURT - YARD + 2.5)])
	for corner: Vector3 in [Vector3(-46, YARD - 1.0, 34), Vector3(46, YARD - 1.0, 34), Vector3(46, YARD - 1.0, -48), Vector3(-46, YARD - 1.0, -48)] as Array[Vector3]:
		_turret(corner, 3.8, 9.4 if corner.z < 0.0 else 7.4)
	var weak: Breachable = Breachable.new()
	weak.position = Vector3(-46.9, YARD, 14.0)
	weak.rotation.y = PI / 2.0
	add_child(weak)
	# A piece that fell out of the western wall, with a way over it.
	var fallen: Solid = add_solid(Vector3(-46.0, YARD, 0.0))
	fallen.box(Vector3(3.4, 0.4, 3.0), Vector3(-2.7, WALL - 0.2, -16.0), DARK_STONE)
	for spot: Vector3 in [Vector3(-4.6, 2.6, -13.2), Vector3(-6.4, 1.9, -19.0), Vector3(-8.6, 1.6, -13.6), Vector3(-3.2, 3.0, -19.0)] as Array[Vector3]:
		fallen.box(Vector3(1.3, 0.8, 0.9), spot, STONE.darkened(0.12), Basis.from_euler(Vector3(0.3, spot.x, 0.2)))
	# Down from there, and up to the southern wall.
	fallen.stairs(Vector3(1.95, 0.0, 9.0), Vector3.FORWARD, WALL, 1.5, DARK_STONE)
	fallen.box(Vector3(1.5, 0.2, 1.8), Vector3(1.95, WALL - 0.1, 3.34), DARK_STONE)
	var south: Solid = add_solid(Vector3(0.0, YARD, 34.0))
	south.stairs(Vector3(-16.0, 0.0, -1.95), Vector3.RIGHT, WALL, 1.5, DARK_STONE)
	south.box(Vector3(1.8, 0.2, 1.5), Vector3(-10.34, WALL - 0.1, -1.95), DARK_STONE)
	# The gatehouse.
	for side: float in [-1.0, 1.0] as Array[float]:
		var x: float = 14.0 + side * 4.7
		south.box(Vector3(3.4, 8.4, 5.0), Vector3(x, 4.2, 0.0), STONE)
		south.box(Vector3(3.7, 0.3, 5.3), Vector3(x, 7.6, 0.0), DARK_STONE, Basis.IDENTITY, false)
		_parapet(south, Vector3(x - 1.7, 8.4, 2.3), Vector3(x + 1.7, 8.4, 2.3))
		_parapet(south, Vector3(x - 1.7, 8.4, -2.3), Vector3(x + 1.7, 8.4, -2.3))
		_banner(south, Vector3(x, 5.4, 2.54), 0.0)
		for edge: float in [-1.5, 1.5] as Array[float]:
			south.box(Vector3(0.5, 9.4, 0.5), Vector3(x + edge, 4.7, 2.5), ARMOUR, Basis.IDENTITY, false)
			south.strip(Solid.Trim.LIGHT, Vector3(x + edge, 3.2, 2.75), Vector3(x + edge, 9.0, 2.75), 0.1, Vector3.BACK, accent)
	south.box(Vector3(6.0, 2.0, 3.0), Vector3(14.0, 5.6, 0.0), STONE.darkened(0.06))
	south.box(Vector3(6.4, 0.7, 0.5), Vector3(14.0, 4.9, 1.5), ARMOUR, Basis.IDENTITY, false)
	south.strip(Solid.Trim.HAZARD, Vector3(10.9, 4.9, 1.75), Vector3(17.1, 4.9, 1.75), 0.4, Vector3.BACK, ARMOUR)
	south.decal(Solid.Sign.HOLOGRAM, Vector3(14.0, 7.5, 1.6), Vector2(2.6, 2.6), Vector3.BACK, accent)
	south.box(Vector3(2.8, 2.8, 0.12), Vector3(14.0, 7.5, 1.53), BLACK, Basis.IDENTITY, false)
	_parapet(south, Vector3(11.0, 6.6, 1.3), Vector3(17.0, 6.6, 1.3))
	for i: int in 9:
		south.box(Vector3(0.1, 0.9, 0.1), Vector3(11.4 + i * 0.65, 4.2, 0.0), STEEL, Basis.IDENTITY, false)


## Red Horizon's colours. They hang on something that faces `turn`.
func _banner(on: Solid, at: Vector3, turn: float) -> void:
	var facing: Basis = Basis(Vector3.UP, turn)
	on.box(Vector3(1.3, 3.2, 0.06), at, Color(0.05, 0.05, 0.055, Solid.PLATE), facing, false)
	on.box(Vector3(1.6, 0.1, 0.1), at + Vector3.UP * 1.62, STEEL, facing, false)
	for side: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = facing.z * side
		on.decal(Solid.Sign.HOLOGRAM, at + out * 0.03 + Vector3.UP * 0.75, Vector2(1.2, 1.2), out, accent)
		on.decal(Solid.Sign.TEXT, at + out * 0.03 + Vector3.DOWN * 0.5, Vector2(1.0, 1.0), out, accent)
		on.strip(Solid.Trim.LIGHT, at + out * 0.03 + facing.x * 0.56 + Vector3.DOWN * 1.5, at + out * 0.03 + facing.x * 0.56 + Vector3.UP * 1.5, 0.06, out, accent)


func _inner_walls() -> void:
	_rampart(Vector3(-25.0, COURT, -46.8), Vector3(-25.0, COURT, -2.8), INNER_WALL, Vector3.LEFT)
	_rampart(Vector3(25.0, COURT, -46.8), Vector3(25.0, COURT, -2.8), INNER_WALL, Vector3.RIGHT, [door(24.8)])
	_rampart(Vector3(-23.8, COURT, -4.0), Vector3(23.8, COURT, -4.0), INNER_WALL, Vector3.BACK, [Vector4(13.8, 4.4, 0.0, 3.0)])
	var more: Solid = add_solid(Vector3(0.0, COURT, 0.0))
	for side: float in [-1.0, 1.0] as Array[float]:
		_parapet(more, Vector3(side * 25.0 - 1.2, INNER_WALL, -2.975), Vector3(side * 25.0 + 1.2, INNER_WALL, -2.975))
		_turret(Vector3(side * 27.1, YARD - 0.5, -1.9), 1.5, 9.6)
		# Either side of the gate.
		more.box(Vector3(1.2, 4.4, 1.0), Vector3(-10.0 + side * 2.9, 1.4, -2.6), DARK_STONE)
		_banner(more, Vector3(-10.0 + side * 4.6, 1.9, -2.74), 0.0)
	# Up to the northern wall.
	more.stairs(Vector3(-20.6, 0.04, -46.05), Vector3.RIGHT, INNER_WALL - 0.04, 1.5, DARK_STONE)
	more.box(Vector3(2.0, 0.2, 1.5), Vector3(-14.0, INNER_WALL - 0.1, -46.05), DARK_STONE)


func _bridge() -> void:
	var bridge: Solid = add_solid(Vector3(8.0, COURT, -42.4))
	bridge.box(Vector3(2.4, 0.3, 8.8), Vector3(0.0, INNER_WALL - 0.15, 0.0), DARK_STONE)
	bridge.box(Vector3(1.8, INNER_WALL - 0.3, 1.1), Vector3(0.0, (INNER_WALL - 0.3) / 2.0, 0.0), STONE)
	for side: float in [-1.1, 1.1] as Array[float]:
		bridge.box(Vector3(0.2, 0.9, 8.8), Vector3(side, INNER_WALL + 0.45, 0.0), STONE)


## 24 by 14 m, with a hall below, the map room above it, and stairs in the eastern part that connect them.
func _keep() -> void:
	take(KEEP.x, KEEP.z, 15.0)
	var keep: Solid = add_solid(KEEP)
	var tall: float = 7.4
	var low: Callable = func(along: float) -> Vector4: return Vector4(along, 1.2, 1.2, 2.5)
	var high: Callable = func(along: float) -> Vector4: return Vector4(along, 1.2, INNER_WALL + 1.0, INNER_WALL + 2.3)
	var bridge: Vector4 = Vector4(4.0, 1.5, INNER_WALL, INNER_WALL + 2.3)
	var balcony: Vector4 = Vector4(9.0, 1.5, INNER_WALL, INNER_WALL + 2.3)
	keep.box(Vector3(24.0, 0.5, 14.0), Vector3(0.0, -0.15, 0.0), FLOOR)
	keep.wall(Vector3(-12, 0, 7), Vector3(12, 0, 7), tall, STONE, [low.call(3.0), Vector4(9.0, 2.4, 0.0, 2.9), low.call(15.0), low.call(20.0), high.call(4.0), balcony, high.call(14.0), high.call(20.0)], 0.5)
	keep.wall(Vector3(12, 0, 7), Vector3(12, 0, -7), tall, STONE, [door(11.5), high.call(3.0), high.call(11.0)], 0.5)
	keep.wall(Vector3(12, 0, -7), Vector3(-12, 0, -7), tall, STONE, [low.call(16.0), bridge, high.call(14.0), high.call(20.0)], 0.5)
	keep.wall(Vector3(-12, 0, -7), Vector3(-12, 0, 7), tall, STONE, [door(10.0), low.call(4.0), high.call(4.0), high.call(10.0)], 0.5)
	# The stairs and the upper floor around them.
	keep.wall(Vector3(5, 0.1, 6.75), Vector3(5, 0.1, -6.75), 3.8, DARK_STONE, [door(2.2)], 0.3)
	keep.wall(Vector3(5, INNER_WALL, 6.75), Vector3(5, INNER_WALL, -6.75), 3.2, DARK_STONE, [door(11.4)], 0.3)
	keep.stairs(Vector3(10.9, 0.1, 3.4), Vector3.FORWARD, INNER_WALL - 0.1, 1.7, DARK_STONE)
	keep.box(Vector3(22.0, 0.2, 14.0), Vector3(-1.0, INNER_WALL - 0.1, 0.0), FLOOR)
	keep.box(Vector3(2.0, 0.2, 5.4), Vector3(11.0, INNER_WALL - 0.1, 4.3), FLOOR)
	keep.box(Vector3(2.0, 0.2, 4.8), Vector3(11.0, INNER_WALL - 0.1, -4.6), FLOOR)
	keep.box(Vector3(0.1, 0.9, 3.7), Vector3(9.95, INNER_WALL + 0.45, -0.25), STEEL)
	keep.box(Vector3(1.8, 0.9, 0.1), Vector3(10.9, INNER_WALL + 0.45, 1.65), STEEL)
	# The balcony over the main door.
	keep.box(Vector3(6.0, 0.24, 2.2), Vector3(-3.0, INNER_WALL - 0.12, 8.3), DARK_STONE)
	keep.box(Vector3(6.0, 0.95, 0.2), Vector3(-3.0, INNER_WALL + 0.47, 9.3), STONE)
	for side: float in [-1.0, 1.0] as Array[float]:
		keep.box(Vector3(0.2, 0.95, 2.0), Vector3(-3.0 + side * 2.9, INNER_WALL + 0.47, 8.2), STONE)
		keep.box(Vector3(0.5, INNER_WALL - 0.24, 0.5), Vector3(-3.0 + side * 2.7, (INNER_WALL - 0.24) / 2.0, 9.1), DARK_STONE)
		_banner(keep, Vector3(-3.0 + side * 4.6, 5.0, 7.3), 0.0)
	keep.box(Vector3(24.8, 0.3, 14.8), Vector3(0.0, tall + 0.1, 0.0), DARK_STONE)
	for side: float in [-1.0, 1.0] as Array[float]:
		_parapet(keep, Vector3(-12.2, tall + 0.25, side * 7.2), Vector3(12.2, tall + 0.25, side * 7.2))
		_parapet(keep, Vector3(side * 12.2, tall + 0.25, -7.2), Vector3(side * 12.2, tall + 0.25, 7.2))
		for z: float in [-1.0, 1.0] as Array[float]:
			_turret(KEEP + Vector3(side * 12.5, -0.3, z * 7.5), 1.6, 10.4)
	mast(KEEP + Vector3(-6.0, tall + 0.25, -2.0), 13.0)
	_spire(keep, Vector3(-1.2, tall + 0.25, -2.8))
	prop("satellite_dish", Vector3(4.0, tall + 0.25, 2.0), 0.4, keep)
	keep.box(Vector3(0.12, 7.0, 0.12), Vector3(8.0, tall + 3.7, 4.0), STEEL, Basis.IDENTITY, false)
	for side: float in [-1.0, 1.0] as Array[float]:
		keep.decal(Solid.Sign.HOLOGRAM, Vector3(9.9, tall + 5.6, 4.0), Vector2(3.4, 3.4), Vector3.BACK * side, accent)


## Stands on the keep's roof, where everybody can see who's in charge.
func _spire(on: Solid, at: Vector3) -> void:
	on.box(Vector3(6.4, 7.0, 5.0), at + Vector3.UP * 3.5, STONE.darkened(0.15))
	on.box(Vector3(4.4, 6.0, 3.6), at + Vector3.UP * 10.0, ARMOUR)
	on.box(Vector3(2.2, 5.0, 2.0), at + Vector3.UP * 15.5, ARMOUR)
	on.pipe(at + Vector3.UP * 18.0, at + Vector3.UP * 25.0, 0.08, STEEL)
	for x: float in [-1.0, 1.0] as Array[float]:
		for z: float in [-1.0, 1.0] as Array[float]:
			on.box(Vector3(0.6, 9.4, 0.6), at + Vector3(x * 3.0, 4.7, z * 2.3), ARMOUR, Basis.IDENTITY, false)
			on.box(Vector3(0.4, 7.6, 0.4), at + Vector3(x * 2.1, 10.8, z * 1.7), DARK_PANELS, Basis.IDENTITY, false)
	for z: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = Vector3.BACK * z
		on.strip(Solid.Trim.LIGHT, at + out * 2.5 + Vector3.UP * 0.4, at + out * 2.5 + Vector3.UP * 7.0, 0.3, out, accent)
		on.decal(Solid.Sign.HOLOGRAM, at + out * 1.8 + Vector3.UP * 10.0, Vector2(3.6, 3.6), out, accent)
		on.strip(Solid.Trim.LIGHT, at + out + Vector3.UP * 13.0, at + out + Vector3.UP * 18.0, 0.2, out, accent)
	for x: float in [-1.0, 1.0] as Array[float]:
		var out: Vector3 = Vector3.RIGHT * x
		on.strip(Solid.Trim.LIGHT, at + out * 3.2 + Vector3.UP * 0.4, at + out * 3.2 + Vector3.UP * 7.0, 0.3, out, accent)
		on.decal(Solid.Sign.HOLOGRAM, at + out * 2.2 + Vector3.UP * 10.0, Vector2(3.0, 3.0), out, accent)
	beacon(on.position + at + Vector3.UP * 25.1)


func _keep_inside() -> void:
	var inside: Solid = add_solid(KEEP, 0.0, &"metal")
	for x: float in [-7.0, -1.0] as Array[float]:
		for z: float in [-2.6, 2.6] as Array[float]:
			inside.box(Vector3(0.6, 3.8, 0.6), Vector3(x, 2.0, z), DARK_STONE)
	# A long table in the hall, and the map table upstairs.
	inside.box(Vector3(5.4, 0.1, 1.3), Vector3(-4.0, 0.9, -0.1), STEEL)
	inside.box(Vector3(4.8, 0.76, 0.2), Vector3(-4.0, 0.48, -0.1), STEEL.darkened(0.2))
	inside.box(Vector3(3.6, 0.1, 1.9), Vector3(-4.6, INNER_WALL + 0.86, -0.4), DARK_PANELS)
	inside.box(Vector3(3.2, 0.03, 1.5), Vector3(-4.6, INNER_WALL + 0.92, -0.4), Color(0.03, 0.03, 0.035, Solid.PLATE), Basis.IDENTITY, false)
	for x: float in [-0.76, 0.76] as Array[float]:
		inside.decal(Solid.Sign.MAP, Vector3(-4.6 + x, INNER_WALL + 0.94, -0.4), Vector2(1.44, 1.44), Vector3.UP, accent, Vector3.FORWARD)
	inside.box(Vector3(3.0, 0.8, 1.3), Vector3(-4.6, INNER_WALL + 0.4, -0.4), STEEL)
	for spot: Vector3 in [Vector3(-10.6, 0.1, -5.6), Vector3(-9.6, 0.1, -5.7), Vector3(-10.4, 1.0, -5.6), Vector3(3.8, 0.1, -5.8)] as Array[Vector3]:
		prop("crate_1", spot, spot.x, inside)
	prop("crate_2", Vector3(7.2, 0.1, -5.6), 0.2, inside)
	prop("table", Vector3(-10.8, INNER_WALL, 2.0), PI / 2.0, inside)
	prop("computer", Vector3(-10.8, INNER_WALL + 0.76, 1.6), PI / 2.0, inside)
	prop("radio", Vector3(-10.8, INNER_WALL + 0.76, 2.5), PI / 2.0, inside)
	prop("table", Vector3(1.6, INNER_WALL, -5.9), 0.0, inside)
	prop("computer", Vector3(1.6, INNER_WALL + 0.76, -5.9), 0.0, inside)
	prop("cardboard_1", Vector3(3.9, INNER_WALL, 5.6), 0.3, inside)
	_banner(inside, Vector3(-11.7, 2.2, -1.0), PI / 2.0)
	_banner(inside, Vector3(4.8, INNER_WALL + 1.9, 1.0), PI / 2.0)


func _yard() -> void:
	# Where the crew sleeps, and what it shoots with.
	house(Vector3(-32.0, YARD, 24.4), Vector3(13.0, 2.8, 6.0), 0.0, PANELS, DARK_PANELS, [[window(3.0), window(6.5), window(10.0)], [door(3.0)], [door(3.4), window(8.0), window(11.0)], [window(3.0)]], 1.5)
	house(Vector3(-29.0, YARD, 12.6), Vector3(10.0, 2.8, 5.6), 0.0, PANELS, DARK_PANELS, [[window(2.6), door(5.4), window(8.0)], [window(2.8)], [window(5.0)], [door(2.8)]], 1.4)
	house(Vector3(-39.6, YARD, -37.0), Vector3(7.6, 3.0, 9.0), 0.0, STONE, DARK_CONCRETE, [[door(5.6)], [window(4.5)], [window(3.8)], []])
	# Power for the outer ring.
	house(Vector3(39.6, YARD, -38.0), Vector3(7.0, 3.0, 6.4), 0.0, STONE, DARK_CONCRETE, [[door(3.4)], [window(3.2)], [], [window(3.2)]])
	for spot: Vector3 in [Vector3(-41.6, -34.6, 0.2), Vector3(-41.8, -35.8, 0.0), Vector3(-37.4, -39.8, 0.7), Vector3(-26.4, 14.0, 0.2), Vector3(-6.0, 29.4, 0.3), Vector3(-7.2, 29.8, 1.0), Vector3(36.6, -22.0, 0.1), Vector3(37.8, -21.4, 0.6)] as Array[Vector3]:
		put("crate_1", spot.x, spot.y, spot.z)
	put("crate_2", -41.4, -40.0, PI / 2.0)
	put("table", -34.0, 25.6)
	put("mortar", -40.4, -6.0, 0.4)
	put("mortar", -40.0, -1.6, 0.2)
	put("sandbags", -43.2, -4.0, PI / 2.0)
	put("sandbags_small", -38.0, 1.6, 0.2)
	put("truck", -2.0, 27.0, PI / 2.0 + 0.1)
	put("pickup", 22.0, 9.6, 0.5)
	put("container_long", 40.6, -26.0, PI / 2.0)
	put("container_small", 37.0, -7.0, 0.2)
	put("container_small", 42.4, 1.4, 0.0)
	put("water_tank", 42.6, 9.4)
	put("barrel_red", 41.0, 9.8)
	put("barrel_red", 41.2, 11.0)
	put("gas_can", 40.4, 10.6)
	put("tent", -14.0, 15.6, 0.3)
	put("barrier_concrete", 11.6, 28.0, 0.2)
	put("barrier_concrete", 16.6, 24.4, -0.2)
	put("sandbags", 4.0, 18.6, 0.5)
	put("sandbags", 21.0, 17.0, -0.6)
	put("siren_pole", 22.4, 30.0)
	put("trash_container", -24.0, 30.0, 0.1)
	put("street_light", -20.0, 20.0, PI)
	# Where the general's helicopter stands.
	var pad: Solid = add_solid(Vector3(33.0, YARD - 0.1, 21.0))
	pad.box(Vector3(13.0, 0.32, 14.0), Vector3.ZERO, DARK_CONCRETE)
	for side: float in [-1.0, 1.0] as Array[float]:
		pad.box(Vector3(0.5, 0.02, 6.0), Vector3(side * 3.2, 0.17, 0.0), CONCRETE.lightened(0.2), Basis.IDENTITY, false)
		for z: float in [-6.6, 6.6] as Array[float]:
			glow(Vector3(0.2, 0.1, 0.2), Vector3(33.0 + side * 6.1, YARD + 0.1, 21.0 + z), Color(1.0, 0.7, 0.2))
	take(33.0, 21.0, 10.0)


func _court() -> void:
	# Stone all over, in pieces, because each piece only gets light from the eight nearest lamps.
	for column: int in 4:
		for row: int in 4:
			add_solid(Vector3(-17.85 + column * 11.9, COURT - 0.11, -41.6 + row * 10.4)).box(Vector3(11.9, 0.3, 10.4), Vector3.ZERO, DARK_STONE.lightened(random.randf() * 0.08))
	take(0.0, -26.0, 34.0)
	# The guardhouse, with the power for everything in here.
	house(Vector3(17.6, COURT, -12.4), Vector3(8.6, 3.0, 7.4), 0.0, STONE, DARK_PANELS, [[window(2.6), window(6.2)], [door(5.2)], [window(4.3)], [door(5.4)]], 1.7)
	var well: Solid = add_solid(Vector3(-16.6, COURT, -13.0))
	well.drum(1.5, 0.95, Vector3.ZERO, STONE)
	well.drum(1.2, 0.02, Vector3.UP * 0.96, Color(0.05, 0.06, 0.07, Solid.PLATE))
	well.ring(Solid.Trim.LIGHT, 1.48, Vector3.UP * 0.8, 0.1, accent)
	for side: float in [-1.3, 1.3] as Array[float]:
		well.box(Vector3(0.16, 2.6, 0.16), Vector3(side, 1.3, 0.0), STEEL)
	well.box(Vector3(3.2, 0.12, 1.9), Vector3(0.0, 2.7, 0.0), DARK_PANELS)
	for spot: Array in [["sandbags", -4.0, -14.6, 0.15], ["sandbags", 4.4, -12.0, -0.2], ["sandbags_small", -14.6, -19.4, 0.5], ["pickup", -19.4, -23.6, 0.3], ["container_small", -20.8, -36.0, 0.1],
			["crate_1", -21.4, -31.0, 0.2], ["crate_1", -20.4, -31.4, 0.8], ["container_long", 17.6, -25.6, 0.2], ["container_small", 19.6, -38.4, 0.2], ["crate_1", 17.4, -39.2, 0.4],
			["sandbags", 13.4, -40.6, 0.1], ["barrel", 11.6, -45.6, 0.0], ["antenna_2", 21.8, -43.4, 0.0]] as Array[Array]:
		put(spot[0], spot[1], spot[2], spot[3]).position.y += 0.04


func _outside() -> void:
	put("barrier_concrete", 5.4, 65.0, 0.5)
	put("barrier_concrete", 13.4, 62.4, 0.4)
	put("sandbags", 4.4, 59.4, 0.3)
	put("sandbags", 15.8, 57.6, 0.4)
	put("sign", 15.8, 66.4, 0.3)
	put("street_light", 17.6, 60.0, -PI / 2.0)
	# Something to hide behind on the way up the cliff.
	for spot: Vector3 in [Vector3(-25.5, -67.6, 2), Vector3(-17.0, -65.1, 3), Vector3(-9.2, -62.8, 2), Vector3(-0.4, -60.0, 3), Vector3(7.0, -57.9, 2)] as Array[Vector3]:
		put("rock_%d" % int(spot.z), spot.x, spot.y, spot.x)
	put("sandbags_small", -5.6, -58.2, PI / 2.0 - 0.3)
	put("sandbags", 13.4, -55.2, 0.2)
	put("sandbags", 20.4, -55.6, -0.15)
	put("sandbags", 9.6, 38.6, 0.1)
	put("sandbags", 18.8, 38.8, -0.1)
	put("tank_wreck", 38.0, 62.0, 0.8)
	put("tank_wreck", -30.0, 54.0, 2.3)
	put("car_wreck", -14.0, 72.0, 1.0)
	put("car_wreck", 70.0, -34.0, 0.4)
	put("truck", 26.0, 84.0, 2.2)
	for spot: Vector2 in [Vector2(-60, 22), Vector2(-66, -2), Vector2(-58, -30), Vector2(-64, -44), Vector2(-52, 44), Vector2(-24, 47), Vector2(-4, 56), Vector2(26, 48), Vector2(44, 46), Vector2(58, 30), Vector2(60, 4),
			Vector2(56, -28), Vector2(66, -20), Vector2(-40, -70), Vector2(-16, -72), Vector2(11, -73), Vector2(30, -70), Vector2(-70, 40), Vector2(-20, 66), Vector2(74, 10)] as Array[Vector2]:
		put("rock_%d" % random.randi_range(3, 5), spot.x, spot.y, random.randf() * TAU)
		put("rock_%d" % random.randi_range(1, 3), spot.x + 1.9, spot.y + random.randf_range(-1.6, 1.6), random.randf() * TAU)


func _plants() -> void:
	take(88.0, -10.0, 12.0)
	take(-30.0, -99.0, 12.0)
	take(-27.0, 101.0, 8.0)
	take(-88.0, 10.0, 6.0)
	for spot: Vector3 in [Vector3(-54, 13, 2.0), Vector3(-62, 6, 2.2), Vector3(-70, -14, 2.4), Vector3(-56, -24, 2.0), Vector3(-54, 34, 2.0), Vector3(-34, 44, 2.0), Vector3(-10, 44, 2.0), Vector3(-16, 58, 2.2), Vector3(30, 42, 2.0),
			Vector3(22, 60, 2.2), Vector3(52, 16, 2.0), Vector3(54, -8, 2.0), Vector3(64, -6, 2.2), Vector3(-38, -74, 2.2), Vector3(-24, -72, 2.0), Vector3(-2, -67, 2.0), Vector3(-44, -62, 2.0)] as Array[Vector3]:
		thicket(spot.x, spot.y, spot.z)
	for spot: Vector3 in [Vector3(-60, 38, 5.0), Vector3(-44, 60, 5.0), Vector3(-6, 72, 5.0), Vector3(40, 76, 5.0), Vector3(62, 44, 5.0), Vector3(62, -44, 5.0), Vector3(-66, -30, 4.6)] as Array[Vector3]:
		meadow(spot.x, spot.y, spot.z)
	mud(-70.0, 4.0, 8.0, 3.6, 0.6)
	mud(6.0, 50.0, 7.0, 3.4, 0.2)
	await scatter(TREES, 900, func(x: float, z: float) -> float:
			return smoothstep(58.0, 82.0, maxf(absf(x), absf(z + 4.0))) * smoothstep(-0.35, 0.2, _woods.get_noise_2d(x, z)), 0.24)
	await scatter(["bush_1", "bush_2", "bush_3"] as Array[String], 260, func(x: float, z: float) -> float: return 0.0 if absf(x) < 51.0 and z > -53.0 and z < 40.0 else 0.8, 0.0, 80.0)
	await grow_grass(2600, func(x: float, z: float) -> float: return 0.0 if absf(x) < 48.0 and z > -50.0 and z < 36.0 else 1.0)


func _populate() -> void:
	add_garrison(5)
	garrison.rings = [Rect2(-46.0, -48.0, 92.0, 82.0), Rect2(-25.0, -48.0, 50.0, 44.0), Rect2(-12.2, -38.2, 24.4, 14.4)]
	_power()
	alarm(Vector3(18.7, YARD + 1.5, 31.4), PI)
	alarm(Vector3(-29.6, YARD + 1.5, 21.3), PI)
	alarm(Vector3(-35.7, YARD + 1.5, -39.6), PI / 2.0)
	alarm(Vector3(13.2, COURT + 1.5, -9.8), -PI / 2.0)
	alarm(Vector3(0.6, COURT + 1.5, -23.65), 0.0)
	alarm(Vector3(4.75, COURT + 1.6, -33.0), -PI / 2.0)

	# On the walls.
	guard("sniper", -3.0, 34.0, Vector2(0.0, 90.0), [], WALL)
	guard("sniper", -30.0, 34.0, Vector2(-60.0, 80.0), [], WALL)
	guard("guard", 3.0, -4.0, Vector2(6.0, 40.0), [], INNER_WALL)
	guard("guard", 25.0, -14.0, Vector2(80.0, -12.0), [], INNER_WALL)
	guard("guard", -45.8, -30.0, Vector2(-70.0, -30.0), PackedVector2Array([Vector2(-45.8, -32), Vector2(-45.8, 0)]), WALL)
	# The road up, and the outer gate.
	guard("guard", 7.4, 61.0, Vector2(0.0, 90.0))
	guard("guard", 12.0, 56.0, Vector2(6.0, 80.0), PackedVector2Array([Vector2(12, 54), Vector2(7, 72), Vector2(1, 82), Vector2(7, 72)]))
	guard("heavy", 12.0, 36.8, Vector2(10.0, 70.0))
	guard("guard", 16.4, 37.2, Vector2(20.0, 70.0))
	# Around the hill in the west, and halfway up the cliff.
	guard("guard", -57.0, 20.0, Vector2(-80.0, 20.0), PackedVector2Array([Vector2(-56, 28), Vector2(-58, 2), Vector2(-56, -36), Vector2(-58, 2)]))
	guard("guard", -4.0, -58.6, Vector2(-30.0, -70.0))
	# The yard.
	guard("guard", -18.0, 11.0, Vector2(0.0, 20.0), PackedVector2Array([Vector2(-20, 19), Vector2(2, 22), Vector2(22, 14), Vector2(2, 22)]))
	guard("guard", 39.0, -4.0, Vector2(39.0, 10.0), PackedVector2Array([Vector2(39, 6), Vector2(38, -31), Vector2(33, -44), Vector2(38, -31)]))
	guard("guard", -35.0, 23.0, Vector2(-28.0, 24.0), [], 0.1)
	guard("guard", 25.6, 25.0, Vector2(20.0, 40.0))
	guard("guard", -38.0, -30.6, Vector2(-40.0, -10.0))
	guard("guard", 43.0, -11.0, Vector2(60.0, -14.0))
	# The inner gate and the court.
	guard("heavy", -13.4, 3.0, Vector2(-8.0, 20.0))
	guard("guard", -7.2, -9.0, Vector2(-10.0, 0.0), [], 0.04)
	guard("guard", 8.0, -17.0, Vector2(0.0, -10.0), PackedVector2Array([Vector2(8, -18), Vector2(-17, -17), Vector2(-17, -41), Vector2(-17, -17)]))
	guard("guard", -14.0, -43.0, Vector2(0.0, -43.0), [], 0.04)
	# The keep: one in the hall, and two upstairs with the general.
	guard("guard", -8.6, -28.6, Vector2(-3.0, -22.0), [], 0.1)
	guard("guard", -9.0, -27.6, Vector2(0.0, -20.0), [], INNER_WALL)
	guard("heavy", 0.6, -28.0, Vector2(4.6, -36.0), [], INNER_WALL)

	var general: Target = Target.new()
	general.rank = "director"
	general.officer = guard("officer", -6.6, -33.6, Vector2(-3.0, -20.0), [], INNER_WALL)
	goal(general, general.officer.position)
	var orders: Intel = Intel.new()
	orders.title = "Take the director's files"
	goal(orders, KEEP + Vector3(-4.2, INNER_WALL + 0.95, -0.2), true)
	var helicopter: Sabotage = Sabotage.new("helicopter", Taggable.Kind.HELICOPTER)
	helicopter.title = "Blow up the director's helicopter"
	helicopter.won_text = "The helicopter is gone."
	goal(helicopter, Vector3(33.0, YARD + 0.06, 21.0), true)

	supplies(Supplies.Kind.FIRST_AID, Vector3(-37.0, YARD + 0.1, 25.6), 0.4)
	supplies(Supplies.Kind.FIRST_AID, KEEP + Vector3(6.4, 0.1, 5.4), 0.0)
	supplies(Supplies.Kind.AMMUNITION, Vector3(-38.4, YARD + 0.1, -37.0), 0.3)
	supplies(Supplies.Kind.AMMUNITION, Vector3(15.0, COURT + 0.1, -14.6), 0.0)

	pick_up_at(88.5, -10.5)
	way_in(Arrival.Kind.FOOT, [Vector3(-97.0, 0.0, 14.0), Vector3(-88.0, 0.0, 10.0)] as Array[Vector3])
	way_in(Arrival.Kind.TRUCK, [Vector3(-32.0, 0.0, 122.0), Vector3(-30.0, 0.0, 111.0), Vector3(-27.0, 0.0, 101.0)] as Array[Vector3])
	way_in(Arrival.Kind.HELICOPTER, [Vector3(44.0, 34.0, -112.0), Vector3(0.0, 24.0, -106.0), Vector3(-30.0, 0.0, -99.0)] as Array[Vector3])


## Each ring has its own.
func _power() -> void:
	floodlight(20.0, 27.0, 0.7)
	floodlight(-22.0, 8.0, PI)
	lamp(Vector3(14.0, YARD + 4.2, 31.6), 10.0)
	lamp(Vector3(-32.0, YARD + 2.6, 24.4), 8.0)
	lamp(Vector3(-29.0, YARD + 2.6, 12.6), 8.0)
	lamp(Vector3(-39.6, YARD + 2.6, -37.0), 7.0)
	lamp(Vector3(-39.4, YARD + 2.8, -31.4), 8.0)
	lamp(Vector3(43.8, YARD + 3.0, -14.0), 9.0)
	lamp(Vector3(39.4, YARD + 2.8, -34.0), 8.0)
	generator(Vector3(39.6, YARD + 0.1, -39.0), 0.0)
	floodlight(12.4, -19.8, PI * 0.75)
	lamp(Vector3(-10.0, COURT + 3.4, -6.4), 10.0)
	lamp(Vector3(16.0, COURT + 3.0, -45.6), 8.0)
	lamp(Vector3(17.6, COURT + 2.6, -12.4), 8.0)
	lamp(KEEP + Vector3(-3.0, 3.2, 8.4), 9.0)
	for at: Vector2 in [Vector2(-8.0, 0.0), Vector2(1.0, 0.0), Vector2(8.0, 2.0)] as Array[Vector2]:
		lamp(KEEP + Vector3(at.x, 3.4, at.y), 9.0)
		lamp(KEEP + Vector3(at.x, INNER_WALL + 2.8, at.y - 1.0), 9.0)
	# In front of the keep, where whoever wants to get to it has to cross the court.
	jammer(Vector3(5.6, COURT + 0.04, -21.2))
	generator(Vector3(19.4, COURT + 0.1, -13.6), PI / 2.0)
