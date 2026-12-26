extends TestCase
## Story 5.1: the pieces zones are made of work as what they look like.


func test_people_stand_on_hills_as_they_are_drawn() -> void:
	var ground: Ground = Ground.new()
	ground.size_m = 80.0
	ground.land = func(x: float, z: float) -> float: return 3.0 * sin(x * 0.12) + 2.0 * cos(z * 0.1)
	ground.level(Rect2(10.0, 10.0, 10.0, 10.0), 1.0, 6.0)
	ground.build()
	add_child(ground)
	var people: Array[Operator] = []
	for at: Vector2 in [Vector2(-20.0, 5.0), Vector2(3.0, -13.0), Vector2(15.0, 15.0)]:
		people.append(add_operator(Vector3(at.x, ground.height_at(at.x, at.y) + 0.5, at.y)))
	await wait(1.0)
	for one: Operator in people:
		var height: float = ground.height_at(one.position.x, one.position.z)
		expect(absf(one.position.y - height) < 0.12, "stands at %.2f m where the ground is at %.2f m" % [one.position.y, height])
	expect(absf(people[2].position.y - 1.0) < 0.02, "a level place isn't level")


func test_a_ramp_leads_from_one_height_to_another() -> void:
	var ground: Ground = Ground.new()
	ground.land = func(_x: float, _z: float) -> float: return 2.0
	ground.ramp(Vector3(0.0, 0.0, 10.0), Vector3(20.0, 8.0, 10.0), 4.0, 2.0)
	for at: Vector3 in [Vector3(0, 0, 10), Vector3(10, 4, 10), Vector3(10, 4, 11.9), Vector3(20, 8, 10), Vector3(10, 2, 14.1), Vector3(-5, 2, 10)] as Array[Vector3]:
		expect(is_equal_approx(ground.height_at(at.x, at.z), at.y), "it's %.2f m high at (%.0f, %.0f) instead of %.0f m" % [ground.height_at(at.x, at.z), at.x, at.z, at.y])
	ground.free()


func test_each_generator_feeds_its_own_lamps() -> void:
	var level: Level = Level.new()
	add_child(level)
	level.add_garrison(0)
	var first: Lamp = level.lamp(Vector3.ZERO)
	level.generator(Vector3(5.0, 0.0, 0.0))
	var second: Lamp = level.lamp(Vector3(10.0, 0.0, 0.0))
	level.generator(Vector3(15.0, 0.0, 0.0))
	(level.garrison.find_children("*", "Generator", true, false)[1] as Generator).stop()
	expect(first.is_on and not second.is_on, "the first lamp is on: %s, the second: %s" % [first.is_on, second.is_on])


func test_a_jammer_needs_power() -> void:
	add_floor()
	var level: Level = Level.new()
	level.is_scenery_only = true
	add_child(level)
	level.garrison = Garrison.new()
	level.add_child(level.garrison)
	level.jammer(Vector3(0.0, 0.0, -20.0))
	level.generator(Vector3(8.0, 0.0, -20.0))
	level.jammer(Vector3(0.0, 0.0, 200.0))
	level.generator(Vector3(8.0, 0.0, 200.0))
	await wait(0.1)
	var all: Array[Node] = level.find_children("*", "Jammer", true, false)
	(level.find_children("*", "Generator", true, false)[0] as Generator).stop()
	expect(not (all[0] as Jammer).works and (all[1] as Jammer).works, "cutting the power doesn't stop the one it feeds, or stops another one")
	expect(not Jammer.covers(level.to_global(Vector3(0.0, 0.0, -20.0))) and Jammer.covers(level.to_global(Vector3(0.0, 0.0, 200.0))), "the wrong one keeps drones out")


func test_a_guard_finds_the_way_through_a_door_and_up_the_stairs() -> void:
	var zone: Level = Level.new()
	var ground: Ground = zone.add_ground(60.0, func(_x: float, _z: float) -> float: return 0.0)
	ground.build()
	var house: Solid = zone.add_solid(Vector3(0.0, 0.0, 0.0))
	house.wall(Vector3(-5.0, 0.0, 4.0), Vector3(5.0, 0.0, 4.0), 6.0, Color.GRAY, [Level.door(3.0), Level.window(7.0)])
	house.wall(Vector3(5.0, 0.0, 4.0), Vector3(5.0, 0.0, -4.0), 6.0, Color.GRAY)
	house.wall(Vector3(5.0, 0.0, -4.0), Vector3(-5.0, 0.0, -4.0), 6.0, Color.GRAY)
	house.wall(Vector3(-5.0, 0.0, -4.0), Vector3(-5.0, 0.0, 4.0), 6.0, Color.GRAY)
	house.stairs(Vector3(-3.0, 0.0, -3.0), Vector3.RIGHT, 3.0, 1.4, Color.GRAY)
	house.box(Vector3(10.0, 0.2, 5.6), Vector3(0.0, 2.9, 1.2), Color.GRAY)
	house.box(Vector3(3.6, 0.2, 2.6), Vector3(3.2, 2.9, -2.8), Color.GRAY)
	zone.navigation_mesh = (load("res://world/walkable.tres") as NavigationMesh).duplicate()
	add_child(zone)
	zone.bake_navigation_mesh(false)
	await wait(0.2)
	var walker: Operator = (add_guard(Vector3(2.0, 0.0, 12.0), Vector3(2.0, 0.0, -50.0)).get_parent())
	walker.get_node("EnemyAI").process_mode = Node.PROCESS_MODE_DISABLED
	(walker.get_node("Pathfinder") as Pathfinder).go(to_global(Vector3(3.0, 3.0, 2.0)))
	await wait(16.0)
	expect(walker.position.y > 2.8, "didn't get upstairs, it's at %s" % walker.position)


func test_windows_let_shots_through_and_walls_dont() -> void:
	add_floor()
	var wall: Solid = Solid.new()
	wall.wall(Vector3(-6.0, 0.0, -10.0), Vector3(6.0, 0.0, -10.0), 3.0, Color.GRAY, [Level.window(6.0)])
	add_child(wall)
	var shooter: Operator = add_operator()
	var behind_window: Operator = add_operator(Vector3(0.0, 0.0, -14.0))
	var behind_wall: Operator = add_operator(Vector3(3.0, 0.0, -14.0))
	for target: Operator in [behind_window, behind_wall]:
		await wait(0.3)
		shooter.aim_at = target.body.head()
		shooter.aiming = true
		await wait(0.6)
		shooter.trigger = true
		await wait(0.3)
		shooter.trigger = false
	expect(behind_window.health.health < 100.0, "a window stops bullets")
	expect(behind_wall.health.health == 100.0, "a wall doesn't stop bullets")


func test_a_building_is_drawn_as_big_as_it_is_solid() -> void:
	var level: Level = Level.new()
	add_child(level)
	var house: Solid = level.add_solid(Vector3.ZERO)
	house.box(Vector3(4.0, 3.0, 2.0), Vector3(1.0, 1.5, 0.0), Color.GRAY)
	await wait(0.1)
	var drawn: AABB = AABB()
	for view: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		drawn = view.get_aabb()
	expect(drawn.is_equal_approx(AABB(Vector3(-1.0, 0.0, -1.0), Vector3(4.0, 3.0, 2.0))), "what's drawn is %s" % drawn)


func test_windows_above_each_other_are_both_open() -> void:
	var wall: Solid = Solid.new()
	wall.wall(Vector3(-5.0, 0.0, 0.0), Vector3(5.0, 0.0, 0.0), 6.2, Color.GRAY, [Level.window(3.0), Level.door(7.0), Level.window(3.2, 1.6, 1), Level.window(7.0, 1.6, 1)])
	add_child(wall)
	await wait(0.1)
	for open: Vector2 in [Vector2(-2.0, 1.5), Vector2(-1.8, 4.5), Vector2(2.0, 1.0), Vector2(2.0, 4.5)]:
		expect(_is_open(open), "no opening at %s" % open)
	for closed: Vector2 in [Vector2(-2.0, 0.5), Vector2(-2.0, 3.0), Vector2(-1.8, 5.6), Vector2(2.0, 3.0), Vector2(0.0, 1.5), Vector2(4.5, 4.5)]:
		expect(not _is_open(closed), "a hole at %s" % closed)


func _is_open(at: Vector2) -> bool:
	var from: Vector3 = to_global(Vector3(at.x, at.y, 2.0))
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.FORWARD * 4.0, 1)).is_empty()


func test_the_walking_maps_fit_their_levels() -> void:
	# Exports don't contain the tools, and the maps are the same everywhere.
	if OS.has_feature("web"):
		return
	for file: String in ResourceLoader.list_directory("res://world/levels"):
		if file.get_extension() != "tscn":
			continue
		var level: Level = (load("res://world/levels/" + file) as PackedScene).instantiate()
		var saved: NavigationMesh = level.navigation_mesh
		var fresh: NavigationMesh = await (load("res://tools/bake.gd") as GDScript).survey(level, self)
		expect(saved and _missing(fresh, saved) < 0.02 and _missing(saved, fresh) < 0.02, "%s has changed. Run: uv run tools/web.py bake" % file)


## The share of one map's corners that the other hasn't got, give or take half a metre.
func _missing(map: NavigationMesh, other: NavigationMesh) -> float:
	var known: Dictionary[Vector3i, bool] = {}
	for corner: Vector3 in other.get_vertices():
		var cell: Vector3i = Vector3i((corner * 2.0).round())
		for x: int in [-1, 0, 1] as Array[int]:
			for z: int in [-1, 0, 1] as Array[int]:
				for y: int in [-1, 0, 1] as Array[int]:
					known[cell + Vector3i(x, y, z)] = true
	var corners: PackedVector3Array = map.get_vertices()
	var missing: int = 0
	for corner: Vector3 in corners:
		missing += int(Vector3i((corner * 2.0).round()) not in known)
	return float(missing) / maxi(corners.size(), 1)
