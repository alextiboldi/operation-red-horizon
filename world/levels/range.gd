extends Level
## Story 6.1: a flat lane in the woods with steel plates, to try weapons out on.

## How far away each plate is, and how far to the side.
const PLATES: Dictionary[int, float] = {10: -2.6, 25: 3.4, 50: -5.0, 100: 6.0, 150: -7.0, 200: 2.0}
## One more is as warm as a person, and stands behind bushes.
const WARM: Vector2 = Vector2(38.0, 9.2)
## Where whoever shoots stands.
const SPOT: Vector2 = Vector2(0.0, 98.0)

var _hills: FastNoiseLite = FastNoiseLite.new()


func _init() -> void:
	is_training = true
	haze = Color(0.56, 0.55, 0.53)
	zenith = Color(0.27, 0.28, 0.32)
	city = Color(0.55, 0.75, 0.9)
	accent = Color(0.25, 0.9, 1.0)
	smog = 0.4
	seen_from = Vector3(16.0, 5.5, 118.0)
	seen_toward = Vector3(0.0, 1.0, 60.0)


func _lay_out() -> void:
	_hills.seed = 21
	_hills.frequency = 0.012
	add_ground(240.0, _land)
	await breathe()
	ground.level(Rect2(-17.0, -108.0, 34.0, 222.0), 0.0, 14.0)
	ground.road(PackedVector2Array([Vector2(0, 92), Vector2(0, -104)]), 5.0)
	ground.road(PackedVector2Array([Vector2(-16, 106), Vector2(16, 106)]), 8.0)
	await ground.build(breathe)
	await breathe()
	close_off()
	_stand()
	for away: int in PLATES:
		await breathe()
		_plate(away, PLATES[away])
	_plate(roundi(WARM.x), WARM.y, true)
	thicket(8.0, 66.0, 2.4)
	await _scenery()


## Earth on both sides stops what goes astray, and the hills behind it hide where the world ends.
func _land(x: float, z: float) -> float:
	return (_hills.get_noise_2d(x, z) * 4.0 + 1.0 + 6.0 * exp(-pow((absf(x) - 33.0) / 8.0, 2.0))
			+ 15.0 * smoothstep(92.0, 120.0, maxf(absf(x), absf(z) if z < 0.0 else absf(z) - 8.0)))


func _stand() -> void:
	take(SPOT.x, SPOT.y, 12.0)
	var stand: Solid = add_solid(Vector3(SPOT.x, 0.0, SPOT.y), 0.0, &"metal")
	stand.box(Vector3(15.0, 0.2, 8.0), Vector3(0.0, 0.0, 1.0), FLOOR)
	for x: float in [-7.0, -2.4, 2.4, 7.0] as Array[float]:
		stand.box(Vector3(0.16, 3.2, 0.16), Vector3(x, 1.6, 4.6), STEEL)
	for x: float in [-7.0, 7.0] as Array[float]:
		stand.box(Vector3(0.16, 3.4, 0.16), Vector3(x, 1.7, -2.6), STEEL)
	stand.box(Vector3(15.6, 0.12, 9.0), Vector3(0.0, 3.4, 1.0), TIN, Basis(Vector3.RIGHT, 0.05))
	stand.box(Vector3(15.0, 1.0, 0.1), Vector3(0.0, 0.6, 4.7), PANELS)
	put("table", SPOT.x + 5.4, SPOT.y - 1.6, 0.0).position.y += 0.1
	put("table", SPOT.x - 5.4, SPOT.y - 1.6, 0.0).position.y += 0.1
	put("crate_2", SPOT.x + 6.2, SPOT.y + 3.6, 0.2).position.y += 0.1
	put("crate_2", SPOT.x + 5.4, SPOT.y + 3.8, 1.3).position.y += 0.1
	put("sandbags", SPOT.x - 3.6, SPOT.y - 3.6, 0.0)
	put("sandbags", SPOT.x + 3.6, SPOT.y - 3.6, 0.0)
	lamp(Vector3(SPOT.x, 3.0, SPOT.y), 10.0)


func _plate(away: int, aside: float, is_warm: bool = false) -> void:
	var plate: Plate = Plate.new()
	plate.is_warm = is_warm
	plate.distance_m = away
	plate.position = Vector3(SPOT.x + aside, 0.0, SPOT.y - sqrt(away * away - aside * aside))
	add_child(plate)
	# The further away, the bigger the sign.
	var tall: float = 0.3 + away * 0.0085
	var at: Vector3 = plate.position + Vector3(signf(aside) * (0.9 + tall), 0.0, -0.4)
	var board: Solid = add_solid(at, 0.0, &"metal")
	board.box(Vector3(tall * 2.1, tall * 1.25, 0.08), Vector3(0.0, 0.5 + tall * 0.62, 0.0), DARK_PANELS.darkened(0.55))
	for x: float in [-0.8, 0.8] as Array[float]:
		board.box(Vector3(0.09, 0.6, 0.06), Vector3(x * tall, 0.25, -0.02), STEEL)
	var number: Label3D = Label3D.new()
	number.text = str(away)
	number.font = preload("res://ui/fonts/BarlowCondensed-SemiBold.ttf")
	number.font_size = 96
	number.pixel_size = tall / 82.0
	number.outline_size = 0
	number.double_sided = false
	number.shaded = true
	# From far away, a number right on its board would flicker.
	number.position = Vector3(0.0, 0.5 + tall * 0.62, 0.05 + away * 0.001)
	board.add_child(number)
	take(at.x, at.z, 3.0)


func _scenery() -> void:
	put("tank_wreck", -13.0, -24.0, 0.9)
	put("car_wreck", 12.6, 22.0, 2.2)
	put("container_long", 14.0, -62.0, 0.2)
	put("barrier_concrete", -11.0, 40.0, 0.1)
	put("barrier_concrete", 10.0, 58.0, -0.2)
	put("pickup", -12.0, 107.0, 1.7)
	put("tent", 14.0, 108.0, -0.6)
	put("log", -9.0, 70.0, 0.6)
	await scatter(["pine_1", "pine_2", "pine_3", "pine_4"], 620, _beside_the_lane, 0.26)
	await scatter(["birch_1", "birch_2"], 130, _beside_the_lane, 0.2)
	await scatter(["bush_1", "bush_2", "bush_3"], 160, _beside_the_lane, 0.0, 80.0)
	await grow_grass(1500, func(x: float, _z: float) -> float: return 0.8 if absf(x) > 5.0 else 0.25)


func _beside_the_lane(x: float, _z: float) -> float:
	return smoothstep(21.0, 30.0, absf(x))


func _populate() -> void:
	# The leader gets out 3.4 m to the right of the last point, and 1 m behind it.
	way_in(Arrival.Kind.FOOT, [Vector3(SPOT.x - 3.4, 0.0, SPOT.y + 9.0), Vector3(SPOT.x - 3.4, 0.1, SPOT.y - 1.0)] as Array[Vector3])
