extends Level
## Story 6.3: a radar station on a snowy ridge. Whoever climbs the open slope can be seen from far away, so the other
## ways matter: a gully in the west, a steep climb in the north, and the bends of the road.

const TOP: float = 26.0
const STATION: Rect2 = Rect2(-38.0, -54.0, 76.0, 50.0)
const PINES: Array[String] = ["alpine/pine_snow_1", "alpine/pine_snow_2", "alpine/pine_snow_3", "alpine/pine_snow_4"]
const ROCKS: Array[String] = ["alpine/rock_snow_3", "alpine/rock_snow_4", "alpine/rock_snow_5"]
const BUSHES: Array[String] = ["alpine/bush_snow_1", "alpine/bush_snow_2"]

var _hills: FastNoiseLite = FastNoiseLite.new()
var _woods: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	wind = 0.6
	haze = Color(0.5, 0.57, 0.63)
	zenith = Color(0.25, 0.3, 0.37)
	city = Color(0.3, 0.72, 0.85)
	skyline = 1
	smog = 0.75
	accent = Color(0.2, 0.85, 1.0)
	seen_from = Vector3(56.0, 45.0, 34.0)
	seen_toward = Vector3(-4.0, TOP + 2.0, -30.0)
	var tower_: Vector2 = Vector2(-74.0, -4.0)
	floors = [Floor.new("Watchtower", tower_, 30.0, 35.5), Floor.new("Below it", tower_, 30.0, 32.8),
			Floor.new("Ground floor", Vector2(0.0, -29.0), 82.0, 28.2), Floor.new("Checkpoint", Vector2(29.0, 55.0), 24.0, 13.0)]


func _lay_out() -> void:
	_hills.seed = 14
	_hills.frequency = 0.016
	_woods.seed = 4
	_woods.frequency = 0.028
	add_ground(240.0, _land)
	ground.surface = &"snow"
	ground.paint = preload("res://look/land_snow.tres")
	ground.soil = Color(0.9, 0.93, 0.97)
	ground.dry_soil = Color(0.76, 0.83, 0.92)
	ground.rock_slope = 0.2
	await breathe()
	ground.level(STATION, TOP, 9.0)
	ground.level(Rect2(26.0, 44.0, 20.0, 14.0), 10.8, 8.0)
	ground.level(Rect2(-79.0, -9.0, 10.0, 10.0), 30.5, 7.0)
	ground.level(Rect2(64.0, -50.0, 11.0, 11.0), 31.0, 7.0)
	# Where helicopters land: one hollow behind the ridge for the way in, and one for the way out.
	ground.level(Rect2(-41.0, -110.0, 20.0, 17.0), 9.0, 9.0)
	ground.level(Rect2(78.0, -92.0, 20.0, 18.0), 10.5, 10.0)
	ground.road(PackedVector2Array([Vector2(60, 125), Vector2(58, 104), Vector2(65, 84), Vector2(52, 62), Vector2(35, 51), Vector2(43, 34),
			Vector2(50, 20), Vector2(36, 7), Vector2(20, 2), Vector2(19, -8), Vector2(12, -20)]), 5.6)
	ground.road(PackedVector2Array([Vector2(-26, -24), Vector2(12, -22), Vector2(24, -30)]), 6.0, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(-36, -24), Vector2(-47, -14), Vector2(-54, 14), Vector2(-46, 40), Vector2(-56, 66), Vector2(-76, 84)]), 1.8, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(-24, -51), Vector2(-27, -72), Vector2(-31, -96)]), 1.8, Ground.Kind.BARE)
	ground.road(PackedVector2Array([Vector2(36, -29.5), Vector2(50, -34), Vector2(62, -62), Vector2(84, -82)]), 1.8, Ground.Kind.BARE)
	mud(-42.0, -6.0, 8.0, 3.6, 0.9)
	mud(-8.0, 4.0, 9.0, 3.6, 0.1)
	mud(30.0, -60.0, 8.0, 3.4, 0.2)
	mud(-30.0, 22.0, 9.0, 4.0, 0.4)
	await ground.build(breathe)
	await breathe()
	close_off()
	for part: Callable in [_fences, _station, _yard, _outposts, _slopes] as Array[Callable]:
		await breathe()
		await part.call()


func _land(x: float, z: float) -> float:
	var height: float = _hills.get_noise_2d(x, z) * 4.0
	# A long slope up to the ridge, and a steep way down behind it.
	height += TOP * smoothstep(100.0, -8.0, z) - 15.0 * smoothstep(-60.0, -92.0, z)
	# A spur in the west and a knoll in the east, from where snipers look down.
	height += 5.0 * exp(-(pow(x + 74.0, 2.0) / 200.0 + pow(z + 4.0, 2.0) / 260.0))
	height += 6.0 * exp(-(pow(x - 70.0, 2.0) / 220.0 + pow(z + 44.0, 2.0) / 260.0))
	# The gully that leads from the trees to the station's west side.
	height -= 5.5 * exp(-pow((x + 51.0 + 6.0 * sin(z * 0.06)) / 5.0, 2.0)) * smoothstep(-26.0, -8.0, z) * smoothstep(86.0, 66.0, z)
	# A rib of rock between the two hollows in the north, which keeps whoever lands there out of sight.
	height += 10.0 * exp(-pow((x - 14.0) / 10.0, 2.0)) * smoothstep(-60.0, -78.0, z)
	# Peaks all around hide where the world ends, except where the road comes in.
	var out: float = maxf(absf(x), absf(z)) if absf(x - 60.0) > 13.0 or z < 0.0 else absf(x)
	return height + (26.0 + _hills.get_noise_2d(x * 2.0, z * 2.0) * 16.0) * smoothstep(97.0, 121.0, out)


func _fences() -> void:
	var color: Color = PANELS.darkened(0.12)
	fence(PackedVector2Array([Vector2(-36, -6), Vector2(-36, -22)]), color)
	fence(PackedVector2Array([Vector2(-36, -25.6), Vector2(-36, -52), Vector2(-26, -52)]), color)
	fence(PackedVector2Array([Vector2(-22, -52), Vector2(-1.1, -52)]), color)
	fence(PackedVector2Array([Vector2(1.1, -52), Vector2(36, -52), Vector2(36, -31.4)]), color)
	fence(PackedVector2Array([Vector2(36, -28), Vector2(36, -6), Vector2(23.2, -6)]), color)
	fence(PackedVector2Array([Vector2(14.8, -6), Vector2(-36, -6)]), color)
	var weak: Breachable = Breachable.new()
	weak.position = Vector3(0.0, TOP, -52.0)
	add_child(weak)
	thicket(-38.6, -21.0, 1.6, BUSHES)
	thicket(-39.0, -27.6, 1.8, BUSHES)


func _station() -> void:
	# The hall with the instruments. Its roof looks down the whole slope, and stairs lead up on its east side.
	var hall: Solid = house(Vector3(-14.0, TOP, -34.0), Vector3(16.0, 3.6, 10.0), 0.0, CONCRETE, DARK_CONCRETE,
			[[window(2.6), door(8.0), window(12.6)], [window(2.6), window(7.0)], [door(3.0), window(8.0), window(13.0)], [window(5.0)]])
	hall.stairs(Vector3(8.95, 0.0, 4.6), Vector3.FORWARD, 3.8, 1.3, DARK_CONCRETE)
	hall.wall(Vector3(1.8, 0.1, 5.0), Vector3(1.8, 0.1, -5.0), 3.5, DARK_CONCRETE, [door(5.0)], 0.14)
	hall.box(Vector3(16.5, 0.5, 0.2), Vector3(0.0, 4.05, -5.15), CONCRETE)
	hall.box(Vector3(0.2, 0.5, 10.5), Vector3(-8.15, 4.05, 0.0), CONCRETE)
	prop("sandbags", Vector3(-3.4, 3.8, 4.4), 0.0, hall)
	prop("sandbags_small", Vector3(3.6, 3.8, 4.5), 0.0, hall)
	prop("satellite_dish", Vector3(-5.0, 3.8, -2.4), 2.6, hall)
	prop("ac_unit", Vector3(3.4, 3.8, -2.8), 0.0, hall)
	prop("table", Vector3(-5.4, 0.1, -3.4), 0.0, hall)
	prop("computer", Vector3(-5.6, 0.86, -3.4), 0.0, hall)
	prop("table", Vector3(-2.2, 0.1, -3.6), 0.0, hall)
	prop("radio", Vector3(-2.4, 0.86, -3.6), 0.0, hall)
	prop("crate_1", Vector3(6.8, 0.1, -3.9), 0.2, hall)
	prop("crate_2", Vector3(5.2, 0.1, -4.2), 0.0, hall)
	mast(Vector3(7.0, TOP, -44.0), 24.0)
	# The officer's hut, the barracks and a shed for the machines.
	house(Vector3(-28.0, TOP, -14.0), Vector3(8.0, 2.8, 5.6), 0.0, PANELS, TIN, [[window(2.0), door(5.8)], [window(2.8)], [window(4.0)], [door(2.8)]], 1.9)
	house(Vector3(28.4, TOP, -15.6), Vector3(13.0, 2.7, 5.6), PI / 2.0, PANELS.darkened(0.1), TIN,
			[[door(3.4), window(8.0), window(10.8)], [window(2.8)], [window(3.4), window(9.4)], [door(2.8)]], 1.8)
	house(Vector3(27.0, TOP, -43.4), Vector3(11.0, 3.3, 7.0), 0.0, DARK_PANELS, TIN, [[gate(3.2, 4.2), window(8.2)], [], [window(5.5, 2.0)], [door(3.4)]], 1.4)
	put("table", -29.4, -14.8, 0.1).position.y += 0.1


func _yard() -> void:
	put("sandbags", -7.0, -42.4, 0.3)
	put("sandbags", 1.4, -45.6, PI / 2.0)
	put("container_long", 5.4, -10.4, 0.1)
	put("container_small", -9.0, -13.4, 0.5)
	put("crate_1", -5.6, -11.8, 0.2)
	put("crate_1", -4.4, -12.0, 1.0)
	prop("crate_1", on_ground(-5.0, -11.9, 0.9), 0.6)
	put("barrier_concrete", 9.0, -26.0, 0.4)
	put("barrier_concrete", 0.6, -24.0, -0.2)
	put("barrel", 17.6, -36.0, 0.0)
	put("barrel", 18.4, -36.6, 1.0)
	put("barrel_red", 17.8, -37.2, 2.0)
	put("pallet", 14.4, -39.0, 0.4)
	put("alpine/log_snow", -21.0, -20.4, 0.3)
	put("tent", 14.8, -30.4, 2.5)
	put("antenna_1", -31.6, -42.0, 0.0)
	put("antenna_2", -29.0, -46.6, 0.7)
	put("siren_pole", 11.0, -8.4, 0.0)
	put("sandbags", 14.0, -3.4, 0.25)
	put("sandbags", 24.6, -3.4, -0.3)
	put("truck", -22.0, -28.0, 0.1)


func _outposts() -> void:
	# The checkpoint in the bend of the road.
	var road: float = 10.8
	house(Vector3(29.4, road, 55.0), Vector3(3.6, 2.5, 3.0), 0.2, PANELS, DARK_PANELS, [[], [window(1.5)], [window(1.8)], [door(1.5)]], 0.9)
	put("barrier_concrete", 39.4, 52.6, 0.9)
	put("barrier_concrete", 33.0, 46.4, 0.4)
	put("sandbags", 42.0, 48.8, 1.2)
	put("barrel", 31.6, 57.4, 0.0)
	put("pickup", 44.0, 56.0, 2.2)
	# Two places to look down from.
	tower(Vector3(-74.0, 30.5, -4.0), PI, 3.2)
	put("sandbags", 67.0, -46.8, 0.3)
	put("sandbags", 71.0, -48.0, -0.2)
	put("sandbags_small", 65.4, -43.6, 1.4)
	put("tent", 72.0, -41.6, 1.0)
	put("crate_2", 68.6, -41.2, 0.4)
	take(62.0, 94.0, 10.0)
	take(-82.0, 88.0, 8.0)
	take(-31.0, -101.0, 11.0)
	take(88.0, -83.0, 10.0)


func _slopes() -> void:
	for spot: Vector3 in [Vector3(-56, 8, 2.0), Vector3(-44, 28, 2.2), Vector3(-48, 52, 2.4), Vector3(-20, 44, 2.2), Vector3(4, 58, 2.4), Vector3(22, 30, 2.0),
			Vector3(56, 40, 2.2), Vector3(44, -18, 1.8), Vector3(46, -46, 2.0), Vector3(-18, -58, 1.8), Vector3(-34, -80, 2.2), Vector3(54, -58, 2.0), Vector3(76, -68, 2.2)]:
		thicket(spot.x, spot.y, spot.z, BUSHES)
	# What little cover there is on the open slope, and more of it off the beaten track.
	for spot: Vector2 in [Vector2(-24, 10), Vector2(-14, 26), Vector2(2, 14), Vector2(-4, 40), Vector2(14, 44), Vector2(18, 20), Vector2(-34, 36), Vector2(30, 26),
			Vector2(-10, 16), Vector2(8, 30), Vector2(-26, 20), Vector2(22, 38), Vector2(-20, 34), Vector2(10, 10), Vector2(0, 50), Vector2(-62, 24), Vector2(-66, 44),
			Vector2(56, 6), Vector2(-60, -14), Vector2(-46, -40), Vector2(-20, -66), Vector2(-36, -64), Vector2(12, -64), Vector2(40, -62), Vector2(60, -30), Vector2(78, -56)]:
		for i: int in 3:
			_rock(spot.x + random.randf_range(-2.2, 2.2), spot.y + random.randf_range(-2.2, 2.2))
	for i: int in 34:
		var angle: float = random.randf() * TAU
		var away: float = random.randf_range(62.0, 104.0)
		if _is_free(cos(angle) * away, sin(angle) * away, 1.0):
			_rock(cos(angle) * away, sin(angle) * away)
	await scatter(PINES, 1150, func(x: float, z: float) -> float:
			return smoothstep(19.0, 11.0, ground.height_at(x, z)) * smoothstep(-0.35, 0.2, _woods.get_noise_2d(x, z)), 0.26)
	# A few made it above the tree line.
	await scatter(PINES, 150, func(x: float, z: float) -> float: return 0.6 if not STATION.grow(6.0).has_point(Vector2(x, z)) and ground.height_at(x, z) < 36.0 else 0.0, 0.26)
	await scatter(BUSHES, 150, func(x: float, z: float) -> float: return 0.8 if not STATION.grow(4.0).has_point(Vector2(x, z)) else 0.0, 0.0, 80.0)


func _rock(x: float, z: float) -> void:
	put(ROCKS[random.randi() % ROCKS.size()], x, z, random.randf() * TAU).position.y -= 0.15


func _populate() -> void:
	add_garrison(5)
	_lights()
	alarm(Vector3(-17.4, TOP + 1.5, -28.85), 0.0)
	alarm(Vector3(25.55, TOP + 1.5, -14.0), -PI / 2.0)
	alarm(Vector3(31.25, 12.2, 54.0), PI / 2.0 + 0.2)
	generator(Vector3(31.0, TOP, -35.0))

	# On the roof, on the spur and on the knoll. They see further than anyone else.
	guard("sniper", -16.0, -30.6, Vector2(-8.0, 60.0), [], 3.85)
	guard("sniper", -74.0, -4.0, Vector2(-24.0, 50.0), [], 3.2)
	guard("sniper", 69.0, -45.4, Vector2(40.0, -100.0))
	# The road: two at the checkpoint, one between there and the gate, two at the gate.
	guard("guard", 34.6, 57.0, Vector2(56.0, 74.0))
	guard("guard", 41.0, 46.0, Vector2(60.0, 60.0))
	guard("guard", 45.0, 30.0, Vector2(30.0, 60.0), PackedVector2Array([Vector2(43, 34), Vector2(50, 20), Vector2(36, 8), Vector2(24, 3), Vector2(36, 8), Vector2(50, 20)]))
	guard("heavy", 16.4, -8.4, Vector2(24.0, 30.0))
	guard("guard", 22.0, -3.8, Vector2(40.0, 12.0))
	# One round inside, one on each side outside, and one across the open slope.
	guard("guard", 6.0, -15.0, Vector2(20.0, -20.0), PackedVector2Array([Vector2(6, -15), Vector2(16, -26), Vector2(12, -34), Vector2(-2, -38), Vector2(-3, -20)]))
	guard("guard", -30.0, -1.6, Vector2(-41.0, 0.0), PackedVector2Array([Vector2(8, -2), Vector2(-39, -2), Vector2(-40.5, -34), Vector2(-39, -2)]))
	guard("guard", 20.0, -56.0, Vector2(-10.0, -56.0), PackedVector2Array([Vector2(32, -55), Vector2(-34, -55.4), Vector2(-24, -58)]))
	guard("guard", 40.0, -12.0, Vector2(60.0, -20.0), PackedVector2Array([Vector2(40, -10), Vector2(41, -30), Vector2(40, -50), Vector2(41, -30)]))
	var slope: PackedVector2Array = PackedVector2Array([Vector2(-30, 28), Vector2(-8, 33), Vector2(12, 26), Vector2(-8, 33)])
	guard("guard", -12.0, 32.0, Vector2(-30.0, 60.0), slope)
	guard("guard", -9.0, 32.6, Vector2(-30.0, 60.0), slope)
	# At the radar, in the hall and in the barracks.
	guard("heavy", -2.4, -41.0, Vector2(-14.0, -60.0))
	guard("guard", 2.6, -47.6, Vector2(6.0, -70.0))
	guard("guard", -18.0, -34.0, Vector2(-14.0, -20.0), [], 0.1)
	guard("guard", 28.4, -12.6, Vector2(20.0, -12.0), [], 0.1)
	guard("guard", 27.6, -18.4, Vector2(20.0, -18.0), [], 0.1)
	guard("guard", -33.0, -45.0, Vector2(-50.0, -60.0))

	var radar: Sabotage = Sabotage.new("radar_dish", Taggable.Kind.RADAR)
	radar.title = "Blow up the uplink"
	radar.won_text = "Their drones are blind."
	goal(radar, Vector3(-3.4, TOP, -45.0))
	var codes: Intel = Intel.new()
	codes.title = "Take the access codes from the officer's hut"
	goal(codes, Vector3(-29.4, TOP + 0.96, -14.8), true)
	goal(officer(-26.4, -13.0, Vector2(-20.0, -10.0), PackedVector2Array([Vector2(-24.6, -9.6), Vector2(-12, -20), Vector2(-14, -25), Vector2(-12, -20)]), Vector2(12.0, -14.6), 0.4), Vector3.ZERO, true)

	supplies(Supplies.Kind.FIRST_AID, Vector3(30.0, TOP + 0.1, -20.4), 0.5)
	supplies(Supplies.Kind.FIRST_AID, Vector3(-21.0, TOP + 0.1, -37.6), 1.2)
	supplies(Supplies.Kind.AMMUNITION, Vector3(30.8, TOP + 0.1, -45.6), 0.2)

	pick_up_at(88.0, -83.0)
	way_in(Arrival.Kind.FOOT, [Vector3(-90.0, 0.0, 96.0), Vector3(-82.0, 0.0, 88.0)] as Array[Vector3])
	way_in(Arrival.Kind.TRUCK, [Vector3(60.0, 0.0, 122.0), Vector3(58.0, 0.0, 106.0), Vector3(62.0, 0.0, 94.0)] as Array[Vector3])
	way_in(Arrival.Kind.HELICOPTER, [Vector3(-112.0, 34.0, -50.0), Vector3(-84.0, 26.0, -92.0), Vector3(-31.0, 0.0, -101.0)] as Array[Vector3])


func _lights() -> void:
	floodlight(12.0, -28.6, PI * 0.8)
	floodlight(-22.0, -47.0, 0.4)
	floodlight(31.6, 46.0, PI * 0.75)
	lamp(Vector3(19.0, TOP + 3.0, -5.0), 11.0)
	lamp(Vector3(-14.0, TOP + 2.7, -28.4), 9.0)
	lamp(Vector3(-4.0, TOP + 2.8, -42.0), 9.0)
	lamp(Vector3(-28.0, TOP + 2.6, -10.6), 7.0)
	# Inside.
	lamp(Vector3(-17.0, TOP + 3.2, -34.0), 9.0)
	lamp(Vector3(-9.0, TOP + 3.2, -34.0), 7.0)
	lamp(Vector3(-28.0, TOP + 2.6, -14.0), 7.0)
	lamp(Vector3(28.4, TOP + 2.5, -15.6), 8.0)
	lamp(Vector3(27.0, TOP + 3.0, -43.4), 8.0)
