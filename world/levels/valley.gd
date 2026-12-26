extends Level
## Story 6.4: a steelworks that never stops. Machines drown out footsteps, the roofs can be crossed from a slag heap in
## the west to the big hall, and an old drain leads from the stream to the pump house, right under the yard.

## The yard's concrete lies this high.
const YARD: float = 0.06
## The floor of the drain, and of the stream it empties into.
const DEEP: float = -3.2
const DRAIN_Z: float = 18.0
## Where the drain's stairs come up through the yard.
const SHAFT: Rect2 = Rect2(-13.4, 16.55, 4.5, 2.9)
## Roofs that can be crossed are this high, and so are the walkways.
const ROOFS: float = 3.14
const HALL: Vector3 = Vector3(13.0, YARD, -19.0)
const HALL_ROOF: float = 9.2
const RUST: Color = Color(0.36, 0.2, 0.12, Solid.PLATE)
const SHEET: Color = Color(0.36, 0.38, 0.36, Solid.RIBBED)
const BRICK: Color = Color(0.4, 0.36, 0.31, Solid.CONCRETE)
const TREES: Array[String] = ["birch_1", "birch_2", "pine_1", "pine_3"]

var _hills: FastNoiseLite = FastNoiseLite.new()
var _woods: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	haze = Color(0.56, 0.53, 0.42)
	zenith = Color(0.25, 0.29, 0.29)
	city = Color(1.0, 0.5, 0.14)
	skyline = 2
	accent = Color(1.0, 0.42, 0.05)
	seen_from = Vector3(-62.0, 31.0, 58.0)
	seen_toward = Vector3(2.0, 3.0, -8.0)
	var works: Vector2 = Vector2(-7.0, -8.0)
	floors = [Floor.new("Upstairs", works, 96.0, 6.1), Floor.new("Ground floor", works, 96.0, 2.35), Floor.new("Drain", works, 96.0, -0.45)]


func _lay_out() -> void:
	_hills.seed = 31
	_hills.frequency = 0.018
	_woods.seed = 9
	_woods.frequency = 0.03
	add_ground(240.0, _land)
	ground.soil = Color(0.96, 0.92, 0.8)
	ground.dry_soil = Color(1.0, 0.86, 0.56)
	await breathe()
	ground.level(Rect2(-41.0, -37.0, 82.0, 74.0), 0.0, 9.0)
	# The stream, the drain and the two slag heaps that make good ramps.
	ground.level(Rect2(-61.0, 8.0, 4.0, 22.0), DEEP, 6.0)
	ground.level(Rect2(-60.0, DRAIN_Z - 2.0, 50.0, 4.0), DEEP, 2.0)
	ground.level(Rect2(-49.0, 1.0, 5.0, 6.0), ROOFS + YARD, 5.0)
	ground.level(Rect2(17.0, -68.0, 12.0, 10.0), 4.2, 7.0)
	# Where helicopters land, for the way in and the way out.
	ground.level(Rect2(-6.0, -108.0, 20.0, 17.0), 0.6, 8.0)
	ground.level(Rect2(74.0, 30.0, 19.0, 19.0), 9.0, 11.0)
	# A bank of earth hides the bend where trucks stop.
	ground.level(Rect2(-2.0, 80.0, 13.0, 5.0), 3.6, 5.0)
	ground.road(PackedVector2Array([Vector2(10, 125), Vector2(14, 103), Vector2(23, 86), Vector2(5, 66), Vector2(10, 48), Vector2(10, 33)]), 6.5)
	ground.road(PackedVector2Array([Vector2(38, -1), Vector2(56, 4), Vector2(70, 26), Vector2(83, 39)]), 4.0, Ground.Kind.TRACK)
	ground.road(PackedVector2Array([Vector2(-88, 20), Vector2(-72, 12), Vector2(-59, 16)]), 1.6, Ground.Kind.TRACK)
	ground.road(PackedVector2Array([Vector2(46, -86), Vector2(46, 44)]), 4.6, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(-48, 4), Vector2(-45, 4)]), 13.0, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(18, -64), Vector2(28, -62)]), 26.0, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(-16, -79), Vector2(44, -79)]), 17.0, Ground.Kind.BARE)
	mud(-59.0, 13.0, 9.0, 3.6, PI / 2.0)
	mud(-59.4, 27.0, 7.0, 3.4, PI / 2.0)
	mud(53.0, -14.0, 9.0, 4.0, PI / 2.0)
	mud(-4.0, -55.0, 9.0, 4.0, 0.3)
	await ground.build(breathe)
	await breathe()
	close_off()
	for part: Callable in [_pave, _drain, _hall, _hall_machines, _offices, _workshops, _south, _landmarks, _clutter, _slopes] as Array[Callable]:
		await breathe()
		await part.call()


func _land(x: float, z: float) -> float:
	var out: float = maxf(absf(x), absf(z))
	var height: float = _hills.get_noise_2d(x, z) * 3.0 * smoothstep(42.0, 64.0, out)
	height += 17.0 * smoothstep(52.0, 104.0, absf(x))
	# A long heap in the north, which keeps whoever lands behind it out of sight.
	height += 8.0 * exp(-pow((z + 79.0) / 7.0, 2.0)) * smoothstep(60.0, 40.0, absf(x - 14.0))
	if absf(x - 11.0) < 14.0 and z > 0.0:
		out = absf(x)
	return height + (22.0 + _hills.get_noise_2d(x * 2.0, z * 2.0) * 14.0) * smoothstep(97.0, 121.0, out)


## Concrete all over, in pieces, because each piece only gets light from the eight nearest lamps. The one with the shaft
## has a hole in it.
func _pave() -> void:
	var rows: Array[float] = [-34.0, -17.0, 0.0, 13.6, 34.0]
	for column: int in 4:
		for row: int in 4:
			var tile: Rect2 = Rect2(-38.0 + column * 19.0, rows[row], 19.0, rows[row + 1] - rows[row])
			if not tile.encloses(SHAFT):
				_slab(tile)
				continue
			_slab(Rect2(tile.position, Vector2(tile.size.x, SHAFT.position.y - tile.position.y)))
			_slab(Rect2(tile.position.x, SHAFT.end.y, tile.size.x, tile.end.y - SHAFT.end.y))
			_slab(Rect2(tile.position.x, SHAFT.position.y, SHAFT.position.x - tile.position.x, SHAFT.size.y))
			_slab(Rect2(SHAFT.end.x, SHAFT.position.y, tile.end.x - SHAFT.end.x, SHAFT.size.y))
	# Over the drain, up to where it opens.
	_slab(Rect2(-51.0, 13.6, 13.0, 8.8))
	fence(PackedVector2Array([Vector2(-38, -34), Vector2(-38, -21.1)]))
	fence(PackedVector2Array([Vector2(-38, -18.9), Vector2(-38, 13.8)]))
	fence(PackedVector2Array([Vector2(-38, 22.2), Vector2(-38, 34), Vector2(5.6, 34)]))
	# Over the drain it stands on the concrete.
	add_solid(Vector3(-38.0, YARD, DRAIN_Z)).box(Vector3(0.14, FENCE, 8.6), Vector3(0.0, FENCE / 2.0, 0.0), DARK_CONCRETE.darkened(0.06))
	fence(PackedVector2Array([Vector2(14.4, 34), Vector2(38, 34), Vector2(38, 2)]))
	fence(PackedVector2Array([Vector2(38, -4), Vector2(38, -34), Vector2(-38, -34)]))
	var weak: Breachable = Breachable.new()
	weak.position = Vector3(-38.0, 0.0, -20.0)
	weak.rotation.y = PI / 2.0
	add_child(weak)
	thicket(-40.6, -17.0, 1.6)
	thicket(-41.2, -23.0, 1.8)


func _slab(area: Rect2) -> void:
	var middle: Vector2 = area.get_center()
	add_solid(Vector3(middle.x, YARD - 0.15, middle.y)).box(Vector3(area.size.x, 0.3, area.size.y), Vector3.ZERO, DARK_CONCRETE.darkened(random.randf() * 0.08))


func _drain() -> void:
	var drain: Solid = add_solid(Vector3(0.0, DEEP, DRAIN_Z))
	var tall: float = YARD - 0.3 - DEEP
	for side: float in [-1.6, 1.6] as Array[float]:
		drain.wall(Vector3(-51.0, 0.0, side), Vector3(SHAFT.end.x + 0.1, 0.0, side), tall, DARK_CONCRETE, [], 0.3)
		# The face of the hole it comes out of.
		drain.box(Vector3(0.4, tall + 0.3, 3.0), Vector3(-51.0, (tall + 0.3) / 2.0, side * 2.0), CONCRETE.darkened(0.15))
	drain.box(Vector3(0.44, 0.7, 7.2), Vector3(-51.1, tall + 0.2, 0.0), CONCRETE.darkened(0.15))
	drain.box(Vector3(37.8, 0.2, 2.9), Vector3(-32.2, -0.06, 0.0), DARK_CONCRETE.darkened(0.25))
	drain.stairs(Vector3(SHAFT.position.x, 0.04, 0.0), Vector3.RIGHT, YARD - DEEP - 0.04, 2.9, DARK_CONCRETE)
	# The pump house over the shaft.
	take(-9.0, DRAIN_Z, 7.0)
	var house_: Solid = add_solid(Vector3(-9.0, YARD, DRAIN_Z))
	var corners: Array[Vector3] = [Vector3(-5, 0, 4), Vector3(5, 0, 4), Vector3(5, 0, -4), Vector3(-5, 0, -4)]
	var openings: Array[Array] = [[window(3.0), window(7.0)], [door(4.0)], [door(2.2), window(6.6)], [window(4.0)]]
	for side: int in 4:
		var holes: Array[Vector4] = []
		holes.assign(openings[side])
		house_.wall(corners[side], corners[(side + 1) % 4], 3.2, BRICK, holes)
	house_.box(Vector3(10.5, 0.2, 8.5), Vector3(0.0, 3.3, 0.0), DARK_CONCRETE)
	for side: float in [-1.55, 1.55] as Array[float]:
		house_.box(Vector3(4.4, 0.95, 0.08), Vector3(-2.2, 0.47, side), RUST)
	house_.box(Vector3(0.08, 0.95, 3.1), Vector3(-4.45, 0.47, 0.0), RUST)
	house_.drum(0.7, 1.7, Vector3(3.4, 0.0, -2.6), TIN)
	house_.drum(0.7, 1.7, Vector3(3.4, 0.0, 2.8), TIN)
	house_.box(Vector3(0.24, 0.24, 7.4), Vector3(4.4, 1.9, 0.0), RUST, Basis.IDENTITY, false)


## A hall that a crane fits into. A walkway runs along its west and north walls, and stairs lead on to the roof.
func _hall() -> void:
	take(HALL.x, HALL.z, 24.0)
	var hall: Solid = add_solid(HALL, 0.0, &"metal")
	var high: float = HALL_ROOF - 0.2
	var strip: Callable = func(along: float) -> Vector4: return Vector4(along, 5.0, 5.8, 7.4)
	hall.box(Vector3(38.0, 0.2, 22.0), Vector3(0.0, -0.06, 0.0), FLOOR.darkened(0.2))
	hall.wall(Vector3(-19, 0, 11), Vector3(19, 0, 11), high, SHEET, [Vector4(16.0, 5.0, 0.0, 4.4), door(33.0), strip.call(5.0), strip.call(14.0), strip.call(24.0), strip.call(33.0)])
	hall.wall(Vector3(19, 0, 11), Vector3(19, 0, -11), high, SHEET, [Vector4(7.0, 4.2, 0.0, 4.0), strip.call(15.0)])
	hall.wall(Vector3(19, 0, -11), Vector3(-19, 0, -11), high, SHEET, [door(26.0), strip.call(6.0), strip.call(16.0), strip.call(33.0)])
	hall.wall(Vector3(-19, 0, -11), Vector3(-19, 0, 11), high, SHEET, [Vector4(5.75, 1.6, ROOFS, ROOFS + 2.3), door(10.0), strip.call(16.0)])
	# The walkways, with a way up at each end.
	hall.box(Vector3(2.0, 0.14, 15.0), Vector3(-17.9, ROOFS - 0.07, -3.4), TIN)
	hall.box(Vector3(35.8, 0.14, 2.6), Vector3(1.0, ROOFS - 0.07, -9.6), TIN)
	hall.stairs(Vector3(-17.9, 0.04, 8.58), Vector3.FORWARD, ROOFS - 0.04, 1.7, TIN.darkened(0.2))
	hall.stairs(Vector3(17.9, 0.04, -3.82), Vector3.FORWARD, ROOFS - 0.04, 1.7, TIN.darkened(0.2))
	_rail(hall, Vector3(-16.9, ROOFS, 4.1), Vector3(-16.9, ROOFS, -8.3))
	_rail(hall, Vector3(-16.9, ROOFS, -8.3), Vector3(17.0, ROOFS, -8.3))
	# Up to the roof.
	hall.stairs(Vector3(9.0, ROOFS, -10.4), Vector3.LEFT, HALL_ROOF - ROOFS, 0.95, TIN.darkened(0.2))
	hall.box(Vector3(38.5, 0.2, 20.95), Vector3(0.0, HALL_ROOF - 0.1, 0.775), DARK_CONCRETE.darkened(0.2))
	hall.box(Vector3(19.75, 0.2, 1.55), Vector3(-9.375, HALL_ROOF - 0.1, -10.475), DARK_CONCRETE.darkened(0.2))
	hall.box(Vector3(15.25, 0.2, 1.55), Vector3(11.625, HALL_ROOF - 0.1, -10.475), DARK_CONCRETE.darkened(0.2))
	hall.box(Vector3(38.5, 0.55, 0.2), Vector3(0.0, HALL_ROOF + 0.27, 11.15), RUST)
	for side: float in [-19.15, 19.15] as Array[float]:
		hall.box(Vector3(0.2, 0.55, 22.4), Vector3(side, HALL_ROOF + 0.27, 0.0), RUST)
	for x: float in [-13.0, -4.0, 13.5] as Array[float]:
		hall.box(Vector3(4.0, 0.9, 2.0), Vector3(x, HALL_ROOF + 0.45, 3.0), TIN)
	prop("ac_unit", Vector3(-15.0, HALL_ROOF, -6.0), 0.2, hall)
	prop("ac_unit", Vector3(2.0, HALL_ROOF, 7.6), 0.0, hall)
	# What carries coal up from the heap in the north. Its end lies on the roof.
	var belt: Solid = add_solid(Vector3.ZERO, 0.0, &"metal")
	var low: Vector3 = Vector3(23.0, 4.16, -59.0)
	var up: Vector3 = Vector3(23.0, HALL_ROOF + YARD - 0.02, -29.8)
	var tilt: Basis = Basis(Vector3.RIGHT, atan2(up.y - low.y, up.z - low.z) * -1.0)
	belt.box(Vector3(2.4, 0.2, low.distance_to(up)), (low + up) / 2.0 - Vector3.UP * 0.1, TIN.darkened(0.25), tilt)
	for side: float in [-1.25, 1.25] as Array[float]:
		belt.box(Vector3(0.12, 0.5, low.distance_to(up)), (low + up) / 2.0 + Vector3(side, 0.2, 0.0), RUST, tilt)
		for z: float in [-40.0, -49.0] as Array[float]:
			var under: float = lerpf(low.y, up.y, inverse_lerp(low.z, up.z, z)) - 0.2
			belt.box(Vector3(0.24, under + 1.0, 0.24), Vector3(low.x + side, under / 2.0 - 0.5, z), RUST)


func _hall_machines() -> void:
	var line: Solid = add_solid(HALL, 0.0, &"metal")
	# The furnace, and its chimney through the roof.
	line.box(Vector3(7.0, 6.0, 5.5), Vector3(8.0, 3.0, -2.6), Color(0.2, 0.19, 0.19, Solid.PANELS))
	line.box(Vector3(7.6, 0.5, 6.1), Vector3(8.0, 6.1, -2.6), RUST)
	line.drum(1.3, 20.0, Vector3(8.0, 6.3, -2.6), CONCRETE.darkened(0.25), 0.95)
	line.drum(1.12, 1.6, Vector3(8.0, 23.0, -2.6), RED, 1.05)
	beacon(HALL + Vector3(8.0, 26.6, -2.6))
	smoke(HALL + Vector3(8.0, 25.0, -2.6), 38.0, 4.2, 0.75, 0.8)
	glow(Vector3(2.6, 1.3, 0.1), HALL + Vector3(8.0, 1.5, 0.16), Color(1.0, 0.5, 0.14))
	line.box(Vector3(3.2, 0.3, 0.5), Vector3(8.0, 2.4, 0.3), DARK_CONCRETE)
	# The rolling line, which plates for armoured cars come out of.
	line.box(Vector3(13.0, 0.9, 1.8), Vector3(-6.0, 0.45, -3.6), TIN)
	for x: float in [-11.0, -6.5, -2.0] as Array[float]:
		line.box(Vector3(1.6, 2.6, 2.6), Vector3(x, 1.3, -3.6), RUST.lightened(0.05))
		line.drum(0.35, 0.8, Vector3(x, 2.6, -3.6), TIN)
	glow(Vector3(3.0, 0.08, 1.1), HALL + Vector3(-4.2, 0.95, -3.6), Color(0.95, 0.32, 0.1))
	line.box(Vector3(37.4, 0.5, 0.7), Vector3(0.0, 7.7, 3.4), YELLOW, Basis.IDENTITY, false)
	line.box(Vector3(1.4, 0.9, 1.4), Vector3(-7.0, 7.1, 3.4), DARK_CONCRETE, Basis.IDENTITY, false)
	line.box(Vector3(0.06, 2.6, 0.06), Vector3(-7.0, 5.4, 3.4), DARK_CONCRETE, Basis.IDENTITY, false)
	var floor_: float = 0.04
	prop("crate_1", Vector3(-5.4, floor_, 7.6), 0.2, line)
	prop("crate_1", Vector3(-5.6, floor_ + 0.9, 7.6), 0.7, line)
	prop("crate_1", Vector3(-6.5, floor_, 7.9), 0.1, line)
	prop("crate_2", Vector3(2.8, floor_, 8.4), 0.5, line)
	prop("pallet", Vector3(3.8, floor_, 5.2), 0.3, line)
	prop("pipes", Vector3(13.6, floor_, 8.8), PI / 2.0, line)
	prop("pipes", Vector3(1.2, floor_, 0.6), 0.2, line)
	prop("barrel", Vector3(14.6, floor_, -5.6), 0.0, line)
	prop("barrel_red", Vector3(15.4, floor_, -5.2), 0.0, line)


## Bars at hip height. Nobody can lean on them, but they show where the edge is.
func _rail(on: Solid, from: Vector3, to: Vector3) -> void:
	var way: Vector3 = to - from
	var turn: Basis = Basis(Vector3.UP, atan2(-way.z, way.x))
	for height: float in [0.5, 1.0] as Array[float]:
		on.box(Vector3(way.length(), 0.05, 0.05), (from + to) / 2.0 + Vector3.UP * height, YELLOW, turn, false)
	for i: int in ceili(way.length() / 2.5) + 1:
		on.box(Vector3(0.05, 1.0, 0.05), from.lerp(to, float(i) / ceili(way.length() / 2.5)) + Vector3.UP * 0.5, YELLOW, turn, false)


func _offices() -> void:
	# A bridge leads from its upper floor to the hall, and a pipe to the workshops.
	var offices: Solid = office(Vector3(-22.0, YARD, -24.0), 0.0, BRICK, [[Vector4(4.8, 1.4, 3.1, 5.4)], [Vector4(5.25, 1.4, 3.1, 5.4)], [], []])
	prop("table", Vector3(4.6, 3.1, 2.6), PI / 2.0, offices)
	prop("computer", Vector3(4.6, 3.86, 2.2), -PI / 2.0, offices)
	prop("table", Vector3(-3.6, 3.1, 3.4), 0.0, offices)
	prop("radio", Vector3(-3.9, 3.86, 3.4), PI, offices)
	prop("cardboard_2", Vector3(6.0, 3.1, -3.8), 0.4, offices)
	prop("table", Vector3(5.0, 0.1, 2.4), 0.0, offices)
	prop("crate_2", Vector3(-5.2, 0.1, 4.1), 0.0, offices)
	prop("ac_unit", Vector3(-4.0, 6.5, 1.0), 0.0, offices)
	var bridges: Solid = add_solid(Vector3.ZERO, 0.0, &"metal")
	bridges.box(Vector3(9.2, 0.14, 1.8), Vector3(-10.5, ROOFS + YARD - 0.07, -24.25), TIN)
	_rail(bridges, Vector3(-14.9, ROOFS + YARD, -23.4), Vector3(-6.1, ROOFS + YARD, -23.4))
	_rail(bridges, Vector3(-14.9, ROOFS + YARD, -25.1), Vector3(-6.1, ROOFS + YARD, -25.1))
	bridges.box(Vector3(1.5, 0.14, 9.6), Vector3(-24.2, ROOFS + YARD - 0.07, -14.1), RUST)
	bridges.box(Vector3(0.4, 0.4, 9.6), Vector3(-24.2, ROOFS + YARD - 0.34, -14.1), TIN, Basis.IDENTITY, false)
	# From the first workshop to the second, and from there over the wall to the slag heap.
	bridges.box(Vector3(1.6, 0.1, 3.0), Vector3(-26.0, ROOFS + YARD - 0.03, 0.75), TREAD)
	bridges.box(Vector3(12.4, 0.14, 1.8), Vector3(-39.2, ROOFS + YARD - 0.05, 4.0), TIN)


func _workshops() -> void:
	var size: Vector3 = Vector3(12.0, ROOFS - 0.2, 9.0)
	house(Vector3(-27.0, YARD, -5.0), size, 0.0, BRICK, DARK_CONCRETE, [[window(3.0), window(9.0)], [door(3.0), window(6.4)], [window(6.0)], [window(4.5)]])
	var second: Solid = house(Vector3(-27.0, YARD, 6.5), size, 0.0, BRICK, DARK_CONCRETE, [[gate(4.0, 4.0), window(9.4)], [window(6.8)], [window(6.0)], [window(4.5)]])
	second.stairs(Vector3(6.95, 0.0, 4.4), Vector3.FORWARD, ROOFS, 1.4, DARK_CONCRETE)
	second.box(Vector3(1.4, 0.2, 1.8), Vector3(6.95, ROOFS - 0.1, -0.98), DARK_CONCRETE)
	prop("ac_unit", Vector3(-4.2, ROOFS, 3.0), 0.0, second)
	prop("sandbags_small", Vector3(3.6, ROOFS, -3.4), PI / 2.0, second)
	put("pickup", -29.4, 7.4).position.y += YARD + 0.1
	for spot: Vector3 in [Vector3(-23.2, 3.8, 0.3), Vector3(-31.4, -7.6, 0.0), Vector3(-22.6, -7.4, 0.8)] as Array[Vector3]:
		prop("crate_1", Vector3(spot.x, YARD + 0.1, spot.y), spot.z)
	prop("table", Vector3(-28.0, YARD + 0.1, -8.4))
	prop("gas_can", Vector3(-30.6, YARD + 0.1, -3.0))


func _south() -> void:
	# The loading ramp.
	var roof: Solid = add_solid(Vector3(24.0, YARD, 12.0), 0.0, &"metal")
	take(24.0, 12.0, 9.0)
	for x: float in [-7.0, 0.0, 7.0] as Array[float]:
		for z: float in [-4.6, 4.6] as Array[float]:
			roof.box(Vector3(0.24, 5.0, 0.24), Vector3(x, 2.5, z), RUST)
	roof.box(Vector3(15.0, 0.16, 10.4), Vector3(0.0, 5.05, 0.0), TIN, Basis(Vector3.RIGHT, 0.05))
	# Power, the gate, and where the crew sleeps.
	house(Vector3(32.4, YARD, 24.0), Vector3(7.0, 3.0, 6.0), 0.0, DARK_CONCRETE, DARK_CONCRETE, [[window(3.5)], [], [window(2.0)], [door(3.0)]])
	house(Vector3(17.4, YARD, 30.6), Vector3(3.6, 2.6, 3.0), 0.0, CONCRETE, DARK_CONCRETE, [[window(1.8)], [], [window(1.8)], [door(1.5)]])
	house(Vector3(-26.0, YARD, 27.6), Vector3(13.0, 2.7, 5.6), 0.0, BRICK, TIN, [[window(3.0), window(6.5), window(10.0)], [door(2.8)], [door(3.4), window(8.0), window(11.0)], []], 1.3)
	tower(Vector3(31.0, YARD, 31.0), PI)
	var tanks: Solid = add_solid(Vector3(-8.0, YARD, 29.4), 0.0, &"metal")
	for x: float in [-3.4, 2.4] as Array[float]:
		tanks.drum(2.4, 5.6, Vector3(x, 0.0, 0.0), CONCRETE.darkened(0.12))
		tanks.drum(2.5, 0.2, Vector3(x, 5.5, 0.0), RUST, 0.6)
		take(-8.0 + x, 29.4, 3.0)
	tanks.box(Vector3(5.8, 0.3, 0.3), Vector3(-0.5, 4.6, 0.0), RUST, Basis.IDENTITY, false)


func _landmarks() -> void:
	var tall: Solid = add_solid(Vector3(35.0, 0.0, -31.2))
	tall.drum(1.7, 27.0, Vector3.ZERO, CONCRETE.darkened(0.2), 1.1)
	for y: float in [21.0, 24.6] as Array[float]:
		tall.drum(1.36 - (y - 21.0) * 0.02, 1.6, Vector3(0.0, y, 0.0), RED, 1.3 - (y - 21.0) * 0.02)
	beacon(Vector3(35.0, 27.5, -31.2))
	var tower_: Solid = add_solid(on_ground(66.0, -42.0, -2.0))
	tower_.drum(10.0, 12.0, Vector3.ZERO, CONCRETE.darkened(0.08), 7.2)
	tower_.drum(7.2, 10.0, Vector3.UP * 12.0, CONCRETE.darkened(0.12), 7.8)
	take(66.0, -42.0, 13.0)
	# Pipes across the yard, from the hall to the pump house.
	var pipes: Solid = add_solid(Vector3(-4.6, YARD, 0.0), 0.0, &"metal")
	for z: float in [-3.0, 3.6, 10.2] as Array[float]:
		for x: float in [-0.9, 0.9] as Array[float]:
			pipes.box(Vector3(0.2, 4.6, 0.2), Vector3(x, 2.3, z), RUST)
		pipes.box(Vector3(2.4, 0.2, 0.2), Vector3(0.0, 4.6, z), RUST)
	for x: float in [-0.6, 0.0, 0.6] as Array[float]:
		pipes.box(Vector3(0.36, 0.36, 22.4), Vector3(x, 4.9, 3.2), TIN if x else RED.darkened(0.2), Basis.IDENTITY, false)
	# The railway in the east, with two wagons that make good cover.
	var rails: Solid = add_solid(Vector3.ZERO, 0.0, &"metal")
	for side: float in [-0.75, 0.75] as Array[float]:
		for i: int in 13:
			var z: float = -80.0 + i * 10.0
			var from: Vector3 = on_ground(46.0 + side, z, 0.1)
			var to: Vector3 = on_ground(46.0 + side, z + 10.0, 0.1)
			rails.box(Vector3(0.09, 0.14, from.distance_to(to)), (from + to) / 2.0, RUST, Basis.looking_at(to - from), false)
	for z: float in [-23.0, -13.6] as Array[float]:
		var wagon: Vector3 = on_ground(46.0, z)
		rails.box(Vector3(2.7, 0.5, 8.4), wagon + Vector3.UP * 0.85, DARK_CONCRETE.darkened(0.4))
		for end: float in [-2.8, 2.8] as Array[float]:
			rails.box(Vector3(2.0, 0.7, 1.4), wagon + Vector3(0.0, 0.35, end), DARK_CONCRETE.darkened(0.5))
		prop("container_long", wagon + Vector3.UP * 1.1, PI / 2.0)


func _clutter() -> void:
	put("container_long", 4.0, 8.4, 0.1).position.y += YARD
	put("container_long", 4.4, 5.4, 0.0).position.y += YARD
	prop("container_long", Vector3(4.2, YARD + 2.6, 6.9), 0.06)
	put("container_small", -14.4, 4.6, 0.3).position.y += YARD
	put("container_small", 33.6, 8.0, 0.1).position.y += YARD
	put("trash_container", -19.0, -13.4, 0.2)
	put("trash_container", 24.0, 22.6, PI / 2.0)
	for spot: Vector3 in [Vector3(17.6, 8.4, 0.2), Vector3(18.6, 8.6, 1.0), Vector3(30.2, 15.6, 0.4), Vector3(-12.6, -6.0, 0.1), Vector3(-11.4, -5.8, 0.8)] as Array[Vector3]:
		put("crate_1", spot.x, spot.y, spot.z).position.y += YARD
	put("pipes", -14.0, -14.6, 0.1)
	put("pipes", 16.2, 24.4, PI / 2.0)
	put("pallet", 19.4, 5.8, 0.3)
	put("barrel_red", 34.6, 12.2, 0.0)
	put("barrel_red", 35.4, 12.6, 0.0)
	put("barrel", 34.8, 13.2, 0.0)
	put("barrier_concrete", 6.8, 28.4, 0.3)
	put("barrier_concrete", 13.4, 26.6, -0.3)
	put("sandbags", 3.8, 31.0, 0.1)
	put("sandbags", 35.0, -5.8, 0.1)
	put("sandbags_small", 0.6, -5.0, 0.4)
	put("truck", -3.6, 23.2, PI / 2.0).position.y += YARD
	put("siren_pole", 21.0, 31.8, 0.0)
	put("street_light", 36.6, 3.4, -PI / 2.0)
	# Outside: what a works like this throws away.
	put("car_wreck", -52.0, -30.0, 0.7)
	put("car_wreck", 31.0, 52.0, 2.0)
	put("tank_wreck", 57.0, -66.0, 0.9)
	put("tank_wreck", -20.0, -50.0, 2.2)
	put("container_small", 54.0, 12.0, 0.5)
	put("trash_container", -50.0, -12.0, 1.2)
	for spot: Vector2 in [Vector2(-46, -40), Vector2(-30, -46), Vector2(4, -46), Vector2(36, -48), Vector2(52, -4), Vector2(56, 24), Vector2(42, 44), Vector2(-18, 46), Vector2(-42, 42), Vector2(-68, 34), Vector2(-66, 2)]:
		put("rock_%d" % random.randi_range(3, 5), spot.x, spot.y, random.randf() * TAU)
		put("rock_%d" % random.randi_range(1, 3), spot.x + 1.8, spot.y + random.randf_range(-1.5, 1.5), random.randf() * TAU)


func _slopes() -> void:
	take(84.0, 40.0, 11.0)
	take(4.0, -99.0, 11.0)
	take(14.0, 101.0, 7.0)
	take(-88.0, 20.0, 6.0)
	for spot: Vector3 in [Vector3(-70, 22, 2.4), Vector3(-64, -10, 2.2), Vector3(-52, 34, 2.0), Vector3(-46, -30, 2.0), Vector3(-30, 42, 2.0), Vector3(-8, 44, 2.2), Vector3(26, 44, 2.0),
			Vector3(-14, -66, 2.0), Vector3(40, -58, 2.0), Vector3(8, -50, 1.8), Vector3(54, -30, 2.0), Vector3(60, 14, 2.2), Vector3(72, 20, 2.2), Vector3(48, 34, 2.0)] as Array[Vector3]:
		thicket(spot.x, spot.y, spot.z)
	for spot: Vector3 in [Vector3(-74, 6, 5.0), Vector3(-54, 52, 5.0), Vector3(20, 60, 5.0), Vector3(-34, -58, 5.0), Vector3(62, -10, 4.6)] as Array[Vector3]:
		meadow(spot.x, spot.y, spot.z)
	await scatter(TREES, 900, func(x: float, z: float) -> float:
			return smoothstep(50.0, 72.0, maxf(absf(x), absf(z) * 0.86)) * smoothstep(-0.4, 0.15, _woods.get_noise_2d(x, z)), 0.24)
	await scatter(["bush_1", "bush_2", "bush_3"] as Array[String], 220, func(x: float, z: float) -> float: return 0.9 if maxf(absf(x), absf(z)) > 43.0 else 0.0, 0.0, 80.0)
	await grow_grass(2600, func(x: float, z: float) -> float: return 1.0 if maxf(absf(x), absf(z) + 3.0) > 41.0 and not (x > -62.0 and x < 0.0 and absf(z - DRAIN_Z) < 6.0) else 0.0)


func _populate() -> void:
	add_garrison(5)
	# One above the yard and one around the walls. They keep clear of the chimney and the cooling tower.
	sentinel([Vector3(-16.0, 15.0, 12.0), Vector3(-14.0, 15.0, -8.0), Vector3(10.0, 15.0, 2.0), Vector3(30.0, 15.0, 4.0), Vector3(30.0, 15.0, 26.0), Vector3(8.0, 15.0, 26.0)])
	sentinel([Vector3(-44.0, 15.0, -30.0), Vector3(-44.0, 15.0, 30.0), Vector3(-10.0, 15.0, 42.0), Vector3(30.0, 15.0, 40.0), Vector3(50.0, 15.0, 20.0), Vector3(50.0, 15.0, -20.0), Vector3(32.0, 15.0, -44.0)])
	_power()
	alarm(Vector3(-13.2, YARD + 1.5, -18.85), 0.0)
	alarm(Vector3(15.4, YARD + 1.5, 30.6), -PI / 2.0)
	alarm(Vector3(32.15, YARD + 1.5, -19.4), PI / 2.0)
	generator(Vector3(33.4, YARD + 0.1, 24.0), PI / 2.0)

	# On the hall's roof and in the tower.
	guard("sniper", 27.0, -10.0, Vector2(30.0, 60.0), [], HALL_ROOF + YARD)
	guard("sniper", 31.0, 31.0, Vector2(80.0, 10.0), [], 5.0 + YARD)
	# The gate, and two on the road.
	guard("guard", 6.6, 36.4, Vector2(8.0, 80.0))
	guard("heavy", 13.0, 31.6, Vector2(10.0, 70.0))
	var road: PackedVector2Array = PackedVector2Array([Vector2(8, 44), Vector2(5, 60), Vector2(-20, 50), Vector2(5, 60)])
	guard("guard", 8.0, 46.0, Vector2(4.0, 90.0), road)
	guard("guard", 10.4, 47.0, Vector2(4.0, 90.0), road)
	# Outside: past the drain in the west, and around the coal heap in the north.
	guard("guard", -43.0, 28.0, Vector2(-60.0, 20.0), PackedVector2Array([Vector2(-42, 30), Vector2(-42, 10), Vector2(-41, -28), Vector2(-42, 10)]))
	guard("guard", 14.0, -42.0, Vector2(0.0, -60.0), PackedVector2Array([Vector2(32, -44), Vector2(-24, -40), Vector2(10, -52)]))
	# The yard.
	guard("guard", -17.0, -2.0, Vector2(-17.0, 30.0), PackedVector2Array([Vector2(-17, -14), Vector2(-17, 11), Vector2(0, 11), Vector2(-1, -5)]))
	guard("guard", 12.0, 20.0, Vector2(10.0, 0.0), PackedVector2Array([Vector2(12, 24), Vector2(12, 2), Vector2(34, -1), Vector2(12, 2)]))
	guard("guard", -1.6, 25.4, Vector2(10.0, 30.0))
	guard("guard", 19.6, 13.0, Vector2(18.0, 40.0))
	guard("heavy", 27.6, 8.4, Vector2(36.0, -10.0))
	guard("guard", 27.6, 25.0, Vector2(10.0, 28.0))
	# In the hall, where nobody hears much: two on the floor and one on the walkway.
	guard("guard", 6.0, -12.0, Vector2(12.0, -4.0))
	guard("guard", 26.0, -14.0, Vector2(20.0, -14.0), PackedVector2Array([Vector2(28, -12), Vector2(12, -13), Vector2(-3, -20), Vector2(12, -13)]))
	guard("guard", 14.0, -28.0, Vector2(6.0, -14.0), [], ROOFS + YARD)
	# In the offices and in the crew's quarters.
	guard("guard", -25.0, -21.0, Vector2(-22.0, -10.0), [], YARD + 0.1)
	guard("guard", -18.4, -26.6, Vector2(-18.0, -20.0), [], YARD + 3.1)
	guard("guard", -28.0, 27.4, Vector2(-20.0, 27.0), [], YARD + 0.1)
	guard("guard", -22.0, 28.6, Vector2(-23.0, 20.0), [], YARD + 0.1)

	var press: Sabotage = _cargo("Blow up the armour in the hall", "The plates in the hall are scrap now.", "container_long")
	press.rotation.y = 0.1
	goal(press, Vector3(1.4, YARD + 0.04, -13.2))
	var truck: Sabotage = _cargo("Blow up the loaded truck", "That truck isn't going anywhere.", "truck")
	truck.rotation.y = -0.1
	goal(truck, Vector3(24.0, YARD, 12.4))
	var list: Intel = Intel.new()
	list.title = "Take the delivery records from the office"
	goal(list, Vector3(-17.4, YARD + 3.86, -20.8), true)

	supplies(Supplies.Kind.FIRST_AID, Vector3(-5.2, YARD, 14.8), 0.4)
	supplies(Supplies.Kind.FIRST_AID, Vector3(30.4, YARD + 0.04, -27.0), 0.0)
	supplies(Supplies.Kind.AMMUNITION, Vector3(-32.0, YARD + 0.1, 3.4), 0.3)

	pick_up_at(83.5, 39.5)
	way_in(Arrival.Kind.FOOT, [Vector3(-97.0, 0.0, 26.0), Vector3(-88.0, 0.0, 20.0)] as Array[Vector3])
	way_in(Arrival.Kind.TRUCK, [Vector3(10.0, 0.0, 122.0), Vector3(12.0, 0.0, 110.0), Vector3(15.0, 0.0, 100.0)] as Array[Vector3])
	way_in(Arrival.Kind.HELICOPTER, [Vector3(-70.0, 34.0, -112.0), Vector3(-26.0, 24.0, -106.0), Vector3(4.0, 0.0, -99.0)] as Array[Vector3])


func _cargo(title: String, done: String, model: String) -> Sabotage:
	var cargo: Sabotage = Sabotage.new(model, Taggable.Kind.CARGO)
	cargo.title = title
	cargo.won_text = done
	return cargo


## Lamps, and the machines that cover every step as long as the power is on.
func _power() -> void:
	din(HALL + Vector3(2.0, 3.0, -2.0), 32.0)
	din(Vector3(-6.0, YARD + 1.0, DRAIN_Z), 17.0)
	din(Vector3(33.4, YARD + 1.0, 24.0), 13.0)
	floodlight(16.0, 26.4, 0.5)
	floodlight(17.4, 5.0, PI * 1.2)
	floodlight(-12.4, -9.4, PI * 0.75)
	lamp(Vector3(10.0, YARD + 4.6, -7.4), 11.0)
	lamp(Vector3(33.0, YARD + 4.2, -14.8), 10.0)
	lamp(Vector3(-15.0, YARD + 2.7, -18.4), 8.0)
	lamp(Vector3(-20.4, YARD + 2.7, 12.4), 8.0)
	lamp(Vector3(36.4, YARD + 5.6, 1.4), 11.0)
	# Inside.
	lamp(HALL + Vector3(8.0, 1.8, 1.4), 12.0, self, Color(1.0, 0.52, 0.2))
	for at: Vector2 in [Vector2(-12.0, 2.0), Vector2(0.0, 6.0), Vector2(14.0, 4.0)] as Array[Vector2]:
		lamp(HALL + Vector3(at.x, 6.6, at.y), 13.0)
	lamp(HALL + Vector3(-6.0, 5.6, -9.6), 8.0)
	lamp(Vector3(-24.0, YARD + 2.7, -23.4), 7.0)
	lamp(Vector3(-17.6, YARD + 5.8, -23.4), 7.0)
	lamp(Vector3(-27.0, YARD + 2.6, -5.0), 8.0)
	lamp(Vector3(-27.0, YARD + 2.6, 27.6), 8.0)
	# None in the pump house, so nobody sees who comes out of the drain.
	for x: float in [-45.0, -27.0] as Array[float]:
		lamp(Vector3(x, DEEP + 2.7, DRAIN_Z), 6.0)
