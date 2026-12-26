extends TestCase
## Story 5.5: the clock and the weather change how far enemies see and hear.


func test_the_same_guard_spots_you_later_at_night() -> void:
	add_floor()
	var climate: Climate = add_climate(12.0)
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	add_operator(Vector3(0.0, 0.0, -14.0))
	var by_day: float = await _seconds_to_notice(senses)
	climate.hour = 1.0
	await wait(0.3)
	var by_night: float = await _seconds_to_notice(senses)
	expect(by_day < 4.0, "takes %.1f s in broad daylight" % by_day)
	expect(by_night > by_day * 1.5, "takes %.1f s at night, and %.1f s by day" % [by_night, by_day])


func test_fog_hides_what_is_far_away() -> void:
	add_floor()
	var climate: Climate = add_climate(12.0)
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var far: Operator = add_operator(Vector3(0.0, 0.0, -45.0))
	var near: Operator = add_operator(Vector3(2.0, 0.0, -12.0))
	await wait(0.2)
	expect(senses.clarity_of(far) > 0.0, "doesn't see 45 m on a clear day")
	climate.fog = 1.0
	expect(senses.clarity_of(far) == 0.0, "sees 45 m through thick fog")
	expect(senses.clarity_of(near) > 0.0, "doesn't even see 12 m in fog")


func test_rain_drowns_out_footsteps_but_not_gunfire() -> void:
	add_floor()
	var climate: Climate = add_climate(12.0)
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var heard: Array[bool] = []
	senses.heard.connect(func(_at: Vector3, is_loud: bool) -> void: heard.append(is_loud))
	var runner: Operator = add_operator(Vector3(0.0, 0.0, 14.0))
	runner.move = Vector3.RIGHT
	runner.sprint = true
	await wait(0.6)
	expect(not heard.is_empty(), "doesn't hear someone run 14 m away")
	climate.rain = 1.0
	heard.clear()
	runner.move = Vector3.LEFT
	await wait(0.6)
	expect(heard.is_empty(), "hears footsteps 14 m away in pouring rain")
	SignalBus.sound_made.emit(to_global(Vector3(0.0, 0.0, 60.0)), 150.0, runner)
	expect(heard == ([true] as Array[bool]), "rain drowns out gunfire 60 m away")


func test_wind_carries_footsteps_away() -> void:
	var climate: Climate = add_climate(12.0)
	var calm: float = climate.hearing()
	climate.wind = 1.0
	expect(climate.hearing() < calm * 0.8 and climate.hearing() > calm * 0.4, "in a storm sounds carry %.2f as far" % (climate.hearing() / calm))


## Two guards, as far from the runner as each other, but one of them stands next to a machine.
func test_a_loud_machine_covers_footsteps_until_its_power_goes() -> void:
	add_box(Vector3(80.0, 1.0, 80.0), Vector3(0.0, -0.5, 0.0))
	var din: Din = Din.new()
	din.reach_m = 16.0
	din.position = Vector3(2.0, 1.0, 14.0)
	add_child(din)
	var generator: Generator = Generator.new()
	generator.dins = [din]
	generator.position = Vector3(30.0, 0.0, 30.0)
	add_child(generator)
	var heard: Dictionary[String, Array] = {"next to it": [], "far from it": []}
	for who: String in heard:
		var senses: DetectionComponent = add_senses(Vector3(0.0, 0.0, 14.0 if who == "next to it" else -14.0))
		senses.heard.connect(func(_at: Vector3, is_loud: bool) -> void: heard[who].append(is_loud))
	var runner: Operator = add_operator()
	runner.sprint = true
	runner.move = Vector3.RIGHT
	await wait(0.6)
	expect(heard["next to it"].is_empty(), "hears someone run 14 m away over a machine")
	expect(not heard["far from it"].is_empty(), "the machine can be heard everywhere")
	SignalBus.sound_made.emit(runner.global_position, 150.0, runner)
	expect(heard["next to it"] == [true], "the machine drowns out gunfire")
	generator.stop()
	heard["next to it"].clear()
	runner.move = Vector3.LEFT
	await wait(0.6)
	expect(not heard["next to it"].is_empty() and not din.is_on, "the machine still runs without power")


func test_the_clock_runs_and_the_sun_moves() -> void:
	var climate: Climate = add_climate(23.9)
	climate.hours_per_minute = 60.0
	await wait(1.0)
	expect(climate.hour > 0.5 and climate.hour < 1.3, "one second later it's %.1f" % climate.hour)
	climate.hours_per_minute = 0.0
	expect(Climate.sun_at(12.0).y > 0.7, "the sun is low at noon")
	expect(absf(Climate.sun_at(6.0).y) < 0.1 and Climate.sun_at(6.0).x > 0.9, "the sun doesn't rise in the east")
	expect(Climate.sun_at(18.0).x < -0.9, "the sun doesn't set in the west")
	for hour: int in 24:
		expect(Climate.light_from(hour).y > 0.1, "at %d the light comes from below" % hour)


func _seconds_to_notice(senses: DetectionComponent) -> float:
	senses.noticed.clear()
	var target: Operator = null
	for other: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		if is_ancestor_of(other):
			target = other
	var seconds: float = 0.0
	while senses.noticed.get(target, 0.0) < 1.0 and seconds < 20.0:
		await wait(0.1)
		seconds += 0.1
	return seconds


func test_low_quality_draws_fewer_shadows_and_less_grass() -> void:
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	add_child(climate)
	var level: Level = Level.new()
	add_child(level)
	var grass: MultiMeshInstance3D = MultiMeshInstance3D.new()
	level.grass.append(grass)
	level.add_child(grass)
	var light: DirectionalLight3D = climate.view.get_node("Light")
	var seen: Array[Vector3] = []
	for quality: int in 3:
		climate.view.show_quality(quality)
		level.show_quality(quality)
		seen.append(Vector3(light.directional_shadow_mode, light.directional_shadow_max_distance, grass.visibility_range_end))
	for i: int in 2:
		expect(seen[i].x < seen[i + 1].x and seen[i].y < seen[i + 1].y and seen[i].z < seen[i + 1].z, "quality %d draws as much as %d: %s" % [i, i + 1, seen])


func test_a_roof_on_posts_is_lighter_than_a_room() -> void:
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	add_child(climate)
	var eye: Vector3 = to_global(Vector3(0.0, 1.6, 0.0))
	var enclosed: Array[float] = [climate.view.enclosed_at(eye)]
	add_box(Vector3(8.0, 0.2, 8.0), Vector3(0.0, 3.0, 0.0))
	await wait(0.1)
	enclosed.append(climate.view.enclosed_at(eye))
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK] as Array[Vector3]:
		add_box(Vector3(0.2, 3.0, 8.0) if side.x else Vector3(8.0, 3.0, 0.2), side * 4.0 + Vector3.UP * 1.5)
	await wait(0.1)
	enclosed.append(climate.view.enclosed_at(eye))
	expect(enclosed[0] == 0.0 and enclosed[1] > 0.0 and enclosed[1] < 0.5 and enclosed[2] == 1.0, "outside, under a roof and in a room it's %s" % [enclosed])
