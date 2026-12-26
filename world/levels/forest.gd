extends Level
## Story 5.1: a guarded compound in the woods, with a road to its gate, a ridge that looks down on it, a ravine that
## leads up to a hole in its fence, and a wall in the back that a charge can open.

const YARD: Rect2 = Rect2(-40.0, -32.0, 80.0, 64.0)

var _hills: FastNoiseLite = FastNoiseLite.new()
var _woods: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	haze = Color(0.53, 0.54, 0.49)
	zenith = Color(0.27, 0.31, 0.33)
	floors = [Floor.new("Upstairs", Vector2.ZERO, 84.0, 5.9), Floor.new("Ground floor", Vector2.ZERO, 84.0, 2.35),
			Floor.new("Checkpoint", Vector2(20.5, 66.0), 24.0, 3.2)]


func _lay_out() -> void:
	_hills.seed = 5
	_hills.frequency = 0.013
	_woods.seed = 9
	_woods.frequency = 0.03
	add_ground(240.0, _land)
	await breathe()
	ground.level(YARD, 0.0, 15.0)
	ground.level(Rect2(4.0, 60.0, 20.0, 12.0), 0.8, 9.0)
	ground.level(Rect2(-92.0, 32.0, 26.0, 20.0), 2.0, 10.0)
	# Behind the crest of the ridge, out of the snipers' sight.
	ground.level(Rect2(-86.0, -101.0, 18.0, 17.0), 9.0, 10.0)
	ground.level(Rect2(82.0, -74.0, 16.0, 16.0), 5.0, 12.0)
	ground.road(PackedVector2Array([Vector2(36, 125), Vector2(41, 101), Vector2(35, 82), Vector2(16, 68), Vector2(3, 46), Vector2(0, 30)]), 6.5)
	ground.road(PackedVector2Array([Vector2(0, 32), Vector2(0, -6), Vector2(-2, -20)]), 10.0)
	ground.road(PackedVector2Array([Vector2(-26, 3), Vector2(26, 3)]), 9.0)
	ground.road(PackedVector2Array([Vector2(2, 48), Vector2(-36, 56), Vector2(-66, 46), Vector2(-82, 42)]), 3.6, Ground.Kind.TRACK)
	ground.road(PackedVector2Array([Vector2(38, 13), Vector2(58, 6), Vector2(72, -30), Vector2(88, -62)]), 2.6, Ground.Kind.TRACK)
	mud(-57.0, 14.0, 9.0, 4.0, 1.2)
	mud(-49.0, -12.0, 7.0, 4.0, 0.3)
	mud(54.0, -22.0, 8.0, 4.0, 1.8)
	await ground.build(breathe)
	await breathe()
	close_off()
	for part: Callable in [_fences, _headquarters, _quarters, _yard, _outposts, _woodland] as Array[Callable]:
		await breathe()
		await part.call()


func _land(x: float, z: float) -> float:
	var height: float = _hills.get_noise_2d(x, z) * 5.0 + 1.5
	# The ridge in the north, the ravine in the west, and hills all around that hide where the world ends.
	height += 14.0 * exp(-pow((z + 82.0 + x * 0.08) / 20.0, 2.0)) * smoothstep(118.0, 60.0, absf(x))
	height -= 5.0 * exp(-pow((x + 59.0 + 7.0 * sin(z * 0.045)) / 5.5, 2.0)) * smoothstep(95.0, 70.0, absf(z))
	# A knoll in the bend of the road, so nobody at the checkpoint sees who gets off a truck.
	height += 6.5 * exp(-(pow(x - 25.0, 2.0) + pow(z - 92.0, 2.0)) / 70.0)
	height += 16.0 * smoothstep(96.0, 121.0, maxf(absf(x), absf(z)) if absf(x - 36.0) > 14.0 or z < 0.0 else absf(x))
	return height


func _fences() -> void:
	fence(PackedVector2Array([Vector2(-4.5, 30), Vector2(-38, 30), Vector2(-38, 10.2)]))
	fence(PackedVector2Array([Vector2(-38, 8.4), Vector2(-38, -30), Vector2(-26.1, -30)]))
	fence(PackedVector2Array([Vector2(-23.9, -30), Vector2(38, -30), Vector2(38, -21.5)]))
	var weak: Breachable = Breachable.new()
	weak.position = Vector3(-25.0, 0.0, -30.0)
	add_child(weak)
	fence(PackedVector2Array([Vector2(38, -18.5), Vector2(38, 11.4)]))
	fence(PackedVector2Array([Vector2(38, 14.6), Vector2(38, 30), Vector2(4.5, 30)]))
	# The way in through the ravine.
	thicket(-40.5, 7.6, 1.7)
	thicket(-41.0, 11.4, 1.8)
	put("pallet", -36.9, 8.2, 0.3)


## Two storeys of concrete. What the squad came for is upstairs.
func _headquarters() -> void:
	var hq: Solid = office(Vector3(-16.0, 0.0, -14.0), 0.0, CONCRETE)
	var tall: float = STOREY * 2.0 + 0.3
	hq.box(Vector3(5.0, 1.2, 0.1), Vector3(-3.6, tall + 0.9, 5.12), DARK_PANELS, Basis.IDENTITY, false)
	hq.decal(Solid.Sign.HOLOGRAM, Vector3(-5.2, tall + 0.9, 5.17), Vector2(1.1, 1.1), Vector3.BACK, accent)
	hq.strip(Solid.Trim.LETTERS, Vector3(-4.5, tall + 0.9, 5.17), Vector3(-1.3, tall + 0.9, 5.17), 0.5, Vector3.BACK, DARK_PANELS)
	prop("table", Vector3(4.6, 3.1, 2.6), PI / 2.0, hq)
	prop("computer", Vector3(4.6, 3.86, 2.2), -PI / 2.0, hq)
	prop("table", Vector3(-4.0, 3.1, 3.6), 0.0, hq)
	prop("radio", Vector3(-4.4, 3.86, 3.6), PI, hq)
	prop("cardboard_1", Vector3(6.2, 3.1, -4.0), 0.4, hq)
	prop("crate_1", Vector3(-6.2, 0.1, 3.9), 0.1, hq)
	prop("crate_2", Vector3(-4.8, 0.1, 4.2), 0.0, hq)
	prop("table", Vector3(5.0, 0.1, 2.4), 0.0, hq)
	prop("ac_unit", Vector3(4.0, tall + 0.2, -2.0), 0.0, hq)
	prop("satellite_dish", Vector3(-4.0, tall + 0.2, 1.0), 2.4, hq)


func _quarters() -> void:
	var cabin: Color = PANELS.darkened(0.12)
	house(Vector3(-27.0, 0.0, 17.0), Vector3(8.0, 2.8, 6.0), 0.0, PANELS, DARK_PANELS,
			[[window(2.0), door(5.6)], [window(3.0)], [window(4.0)], [door(3.0)]], 1.7)
	put("table", -28.6, 16.0, 0.2).position.y += 0.1
	for row: int in 2:
		house(Vector3(17.0, 0.0, -21.0 + row * 9.5), Vector3(14.0, 2.7, 5.0), 0.0, cabin, TIN,
				[[door(3.0), window(7.0), window(11.0)], [window(2.5)], [window(4.0), window(10.0)], [door(2.5)]], 1.4)
	house(Vector3(22.0, 0.0, 20.0), Vector3(13.0, 3.5, 7.0), 0.0, CONCRETE, TIN, [[window(6.5, 2.0)], [door(3.5)], [gate(3.4, 4.4), gate(9.6, 4.4)], []])
	put("pickup", 18.6, 20.4, 0.0).position.y += 0.1
	put("barrel", 27.0, 22.4, 0.0).position.y += 0.1
	put("crate_1", 26.0, 22.6, 0.3).position.y += 0.1
	house(Vector3(1.0, 0.0, -26.0), Vector3(5.0, 2.7, 4.0), 0.0, DARK_CONCRETE, TIN, [[door(1.6), window(3.8, 1.2)], [], [], [window(2.0)]])
	put("antenna_2", 5.6, -26.5, 0.0)
	put("siren_pole", -2.8, -24.0, 0.0)
	# A roof over the generator.
	var shed: Solid = add_solid(Vector3(33.0, 0.0, -25.5), 0.0, &"metal")
	take(33.0, -25.5, 4.0)
	for x: float in [-2.0, 2.0] as Array[float]:
		for z: float in [-1.6, 1.6] as Array[float]:
			shed.box(Vector3(0.14, 2.5, 0.14), Vector3(x, 1.25, z), STEEL)
	shed.box(Vector3(4.6, 0.1, 3.8), Vector3(0.0, 2.55, 0.0), TIN, Basis(Vector3.RIGHT, 0.08))
	tower(Vector3(-34.0, 0.0, 26.5), 0.0)
	tower(Vector3(34.0, 0.0, -13.5), PI)


func _yard() -> void:
	# Fuel, in a ring of sandbags. The tank in the middle comes with the mission.
	take(31.0, 4.0, 2.0)
	put("water_tank", 33.8, 4.8, 1.0)
	for i: int in 5:
		put("barrel_red" if i % 2 else "barrel", 29.4 + (i % 3) * 0.85, 0.8 + (i / 3) * 0.85, i)
	put("propane_tank", 33.4, 1.2, 0.0)
	put("propane_tank", 34.0, 1.2, 0.0)
	put("sandbags", 27.4, 3.4, PI / 2.0)
	put("sandbags", 30.4, -1.4, 0.0)
	put("sandbags_small", 28.0, 7.2, 0.6)
	# Cover in the open middle.
	put("container_long", -4.5, 18.0, 0.12)
	put("container_small", 9.8, 12.5, PI / 2.0)
	put("truck", 9.5, -3.6, 0.35)
	put("crate_1", -8.4, 7.4, 0.2)
	put("crate_1", -7.3, 7.9, 0.9)
	prop("crate_1", on_ground(-7.9, 7.6, 0.9), 0.5)
	put("crate_2", 3.6, -11.0, 1.4)
	put("barrier_concrete", -13.0, 0.2, 0.1)
	put("barrier_concrete", -10.6, 0.4, -0.1)
	put("sandbags", 3.0, 22.5, 0.2)
	put("sandbags", -9.0, 25.0, -0.3)
	put("pallet", 13.0, 9.4, 0.6)
	put("pipes", -30.0, -4.0, PI / 2.0)
	put("trash_container", -26.4, -8.0, PI / 2.0)
	put("tent", -31.0, 4.4, 0.3)
	put("tent", -31.6, -14.0, -0.2)
	put("log", -20.0, 6.6, 0.4)
	put("table", -21.8, 9.4, 0.5)
	put("gas_can", 26.0, 13.8, 0.4)
	put("backpack", -19.4, 7.4, 1.0)


func _populate() -> void:
	add_garrison(5)
	_lights()
	alarm(Vector3(-11.4, 1.5, -8.85), 0.0)
	alarm(Vector3(12.0, 1.5, -8.85), 0.0)
	alarm(Vector3(4.6, 1.5, 29.75), PI)
	generator(Vector3(33.0, 0.0, -25.5))

	# Two in the towers, two at the gate, one at the back gate, and the checkpoint down the road.
	guard("sniper", -34.0, 26.5, Vector2(-34.0, 60.0), [], 5.0)
	guard("sniper", 34.0, -13.5, Vector2(70.0, -20.0), [], 5.0)
	guard("guard", 3.2, 31.5, Vector2(4.0, 60.0))
	guard("guard", -3.4, 28.0, Vector2(-1.0, 60.0))
	guard("guard", 39.4, 13.6, Vector2(60.0, 8.0))
	guard("guard", 12.6, 66.8, Vector2(28.0, 90.0))
	guard("guard", 18.4, 68.6, Vector2(30.0, 88.0), PackedVector2Array([Vector2(18.4, 69.4), Vector2(10.0, 65.0), Vector2(22.0, 78.0)]))
	# One round inside the fence, two outside, one on the ridge.
	guard("guard", 2.0, 24.0, Vector2(20.0, 10.0), PackedVector2Array([Vector2(2, 24), Vector2(12, 8), Vector2(24, 8), Vector2(26, -8), Vector2(2, -13), Vector2(-24, -4), Vector2(-20, 11)]))
	guard("guard", 26.0, -6.5, Vector2(0.0, -6.0), PackedVector2Array([Vector2(26, -6.5), Vector2(6, -7), Vector2(-24, -6), Vector2(-33, -24), Vector2(-4, -26), Vector2(26, -26.6)]))
	guard("guard", 0.0, 34.0, Vector2(44.0, 34.0), PackedVector2Array([Vector2(0, 35), Vector2(43, 34), Vector2(43, 0), Vector2(43, -34), Vector2(0, -34.5), Vector2(43, -34), Vector2(43, 0), Vector2(43, 34)]))
	guard("guard", -20.0, -34.5, Vector2(-43.0, -35.0), PackedVector2Array([Vector2(-20, -34.5), Vector2(-43, -35), Vector2(-43, 0), Vector2(-44, 35), Vector2(-10, 35), Vector2(-44, 35), Vector2(-43, 0), Vector2(-43, -35)]))
	# At the far end first, or it meets a helicopter's passengers before they're out of the door.
	guard("guard", 51.0, -57.0, Vector2(26.0, -66.0), PackedVector2Array([Vector2(52, -58), Vector2(26, -66), Vector2(-10, -66), Vector2(26, -66)]))
	# Around the headquarters, and in the houses.
	guard("heavy", -6.6, -6.4, Vector2(0.0, 10.0))
	guard("guard", -20.0, -11.0, Vector2(-9.0, -9.0), [], 0.1)
	guard("guard", -19.0, -11.4, Vector2(-9.0, -16.0), [], 3.1)
	guard("guard", 14.0, -20.6, Vector2(24.0, -21.0), [], 0.1)
	guard("guard", 30.6, 7.4, Vector2(0.0, 6.0))

	var papers: Intel = Intel.new()
	papers.title = "Take the data core from the headquarters"
	goal(papers, Vector3(-11.4, 3.86, -10.8))
	goal(officer(-27.6, 18.6, Vector2(-20.0, 24.0), PackedVector2Array([Vector2(-25.4, 21.6), Vector2(-10, 12), Vector2(-9.0, -7.0), Vector2(-10, 12)]), Vector2(6.6, 24.4), 2.9), Vector3.ZERO, true)
	var fuel: Sabotage = Sabotage.new()
	fuel.leaves_after_hours = 4.0
	goal(fuel, Vector3(31.0, 0.0, 4.0), true)

	supplies(Supplies.Kind.FIRST_AID, Vector3(-29.2, 0.86, 15.6), 0.5)
	supplies(Supplies.Kind.FIRST_AID, Vector3(20.6, 0.1, -13.2), 1.2)
	supplies(Supplies.Kind.AMMUNITION, Vector3(25.4, 0.1, 18.4), 0.2)

	pick_up_at(90.0, -66.0)
	way_in(Arrival.Kind.FOOT, [Vector3(-88.0, 0.0, 66.0), Vector3(-76.0, 0.0, 60.0)] as Array[Vector3])
	way_in(Arrival.Kind.TRUCK, [Vector3(36.5, 0.0, 122.0), Vector3(39.0, 0.0, 112.0), Vector3(40.6, 0.0, 103.0)] as Array[Vector3])
	way_in(Arrival.Kind.HELICOPTER, [Vector3(-110.0, 30.0, -20.0), Vector3(-100.0, 16.0, -60.0), Vector3(-77.0, 0.0, -92.0)] as Array[Vector3])


func _lights() -> void:
	floodlight(-8.4, 20.6, PI * 0.75)
	floodlight(8.6, 5.6, PI)
	floodlight(25.4, -11.4, PI * 0.9)
	floodlight(-27.6, -4.0, -PI * 0.6)
	lamp(Vector3(-16.0, 2.7, -8.4), 9.0)
	lamp(Vector3(4.8, 2.9, 30.8), 11.0)
	lamp(Vector3(38.8, 2.8, 13.0), 9.0)
	lamp(on_ground(20.0, 64.0, 2.9), 10.0)
	# Inside.
	lamp(Vector3(-19.0, 2.7, -13.0), 8.0)
	lamp(Vector3(-11.4, 2.7, -13.0), 7.0)
	lamp(Vector3(-19.0, 5.8, -13.0), 8.0)
	lamp(Vector3(-11.4, 5.8, -13.0), 7.0)
	lamp(Vector3(-27.0, 2.6, 17.0), 7.0)
	lamp(Vector3(17.0, 2.5, -21.0), 8.0)
	lamp(Vector3(22.0, 3.2, 20.0), 9.0)


func _outposts() -> void:
	# The checkpoint on the road.
	house(Vector3(21.0, 0.8, 66.0), Vector3(3.4, 2.5, 3.0), 0.1, PANELS, DARK_PANELS, [[window(1.7)], [], [window(1.7)], [door(1.5)]])
	put("barrier_concrete", 11.0, 63.0, 0.5)
	put("barrier_concrete", 15.6, 71.0, 0.5)
	put("sandbags", 9.4, 67.8, 1.1)
	put("barrel", 18.6, 63.2, 0.0)
	put("pickup", 5.0, 72.0, -0.6)
	# Woodcutters used to work here.
	put("tent", -88.0, 38.0, 0.7)
	put("tent", -84.0, 47.0, 2.2)
	for i: int in 4:
		put("log", -72.0 + i * 0.75, 38.0, PI / 2.0 + 0.06 * i)
	put("log", -80.4, 41.6, 0.2)
	for i: int in 9:
		put("stump", random.randf_range(-94.0, -66.0), random.randf_range(30.0, 58.0), i)
	put("pickup", -76.0, 48.6, 1.9)
	put("car_wreck", 40.0, 78.0, 0.8)
	take(40.5, 104.0, 9.0)
	take(-76.0, 60.0, 7.0)
	# Rocks to watch from on the ridge, and to hide behind elsewhere.
	for spot: Vector3 in [Vector3(-8, -70, 0.4), Vector3(-3, -71, 2.0), Vector3(14, -73, 1.0), Vector3(30, -70, 3.0), Vector3(-34, -72, 0.0),
			Vector3(-46, 40, 1.0), Vector3(-30, 78, 2.0), Vector3(60, 40, 0.2), Vector3(70, -4, 1.2), Vector3(52, -44, 2.4), Vector3(-90, -30, 0.6)]:
		put(["rock_3", "rock_4", "rock_5"][roundi(spot.z * 5.0) % 3], spot.x, spot.y, spot.z)
	for i: int in 26:
		var angle: float = random.randf() * TAU
		var away: float = random.randf_range(55.0, 100.0)
		put("rock_2" if i % 3 else "rock_3", cos(angle) * away, sin(angle) * away, angle)


func _woodland() -> void:
	for spot: Vector3 in [Vector3(-46, 16, 2.4), Vector3(-52, 4, 2.6), Vector3(-47, -8, 2.0), Vector3(-44, -22, 2.4), Vector3(-20, -38, 2.2), Vector3(10, -40, 2.4),
			Vector3(44, -20, 2.0), Vector3(47, -10, 2.4), Vector3(48, 18, 2.4), Vector3(-14, 42, 2.4), Vector3(14, 44, 2.2), Vector3(30, 52, 2.6), Vector3(-26, 48, 2.0),
			Vector3(-60, 34, 2.4), Vector3(-2, 60, 2.0), Vector3(34, 74, 2.4), Vector3(62, -36, 2.2), Vector3(-66, -40, 2.6)]:
		thicket(spot.x, spot.y, spot.z)
	for spot: Vector3 in [Vector3(-12, -58, 7), Vector3(22, -56, 6), Vector3(56, 24, 7), Vector3(-36, 66, 7), Vector3(40, 40, 6), Vector3(76, -48, 6)]:
		meadow(spot.x, spot.y, spot.z)
	take(-77.0, -92.0, 11.0)
	take(90.0, -66.0, 10.0)
	await scatter(["pine_1", "pine_2", "pine_3", "pine_4"], 900, func(x: float, z: float) -> float:
			return smoothstep(-0.25, 0.25, _woods.get_noise_2d(x, z)) * _outside_the_fence(x, z), 0.26)
	await scatter(["birch_1", "birch_2", "tree_1"], 260, func(x: float, z: float) -> float:
			return smoothstep(0.1, -0.2, _woods.get_noise_2d(x, z)) * _outside_the_fence(x, z), 0.2)
	await scatter(["bush_1", "bush_2", "bush_3"], 260, func(x: float, z: float) -> float: return 0.8 * _outside_the_fence(x, z), 0.0, 80.0)
	await grow_grass(3200, func(x: float, z: float) -> float:
			return 0.35 + 0.65 * smoothstep(0.2, -0.3, _woods.get_noise_2d(x * 1.7, z * 1.7)))


## Nothing big grows close to the fence, or people could climb over it, and guards could see less.
func _outside_the_fence(x: float, z: float) -> float:
	return 0.0 if YARD.grow(5.0).has_point(Vector2(x, z)) else 1.0
