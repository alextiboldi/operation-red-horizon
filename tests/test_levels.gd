extends TestCase
## Story 5.1, for the level that --level names: everybody has somewhere to stand, and every goal can be reached from every way in.


func test_every_goal_in_every_level_can_be_reached() -> void:
	var level: Level = await _load_level()
	var name: String = level.name
	expect(level.entries.size() >= 2, "%s has %d ways in" % [name, level.entries.size()])
	var goals: Dictionary[String, Vector3] = {"the extraction": level.extraction.global_position}
	var big: Dictionary[String, Usable] = {}
	for objective: Objective in level.objectives:
		var target: Target = objective as Target
		goals[objective.title] = target.officer.global_position if target else objective.global_position
		if target and target.car != Vector3.INF:
			goals["the officer's car"] = target.car
		elif objective is Sabotage:
			big[objective.title] = objective.find_children("*", "Usable", true, false)[0]
	for kind: Arrival.Kind in level.entries:
		var from: Vector3 = level.to_global(level.entries[kind][-1])
		for goal: String in goals:
			var way: PackedVector3Array = _way(level, from, goals[goal])
			var end: Vector3 = way[-1] if way else from
			# Something big can be used from any side.
			var missing: Vector3 = (big[goal].nearest_to(end) if goal in big else goals[goal]) - end
			expect(Vector2(missing.x, missing.z).length() < 1.8 and absf(missing.y) < 1.4, "%s: from the way in by %s to %s, %.1f m are missing" % [
					name, Arrival.Kind.find_key(kind), goal, missing.length()])


## On roofs and towers as well. The map is all one piece, so being on it is enough.
func test_every_guard_can_be_reached_on_foot() -> void:
	var level: Level = await _load_level()
	for guard: EnemyAI in level.garrison.standing():
		var post: Vector3 = guard.global_position()
		var nearest: Vector3 = NavigationServer3D.map_get_closest_point(level.get_navigation_map(), post)
		expect(nearest.distance_to(post) < 0.9, "nobody can walk to the guard at %s, only to %s" % [level.to_local(post).snapped(Vector3.ONE * 0.1), level.to_local(nearest).snapped(Vector3.ONE * 0.1)])


## However the squad came in, help comes from somewhere else, and all of it gets to where the trouble is.
func test_help_arrives() -> void:
	var level: Level = await _load_level()
	var trouble: Vector3 = Vector3.INF
	for objective: Objective in level.objectives:
		if trouble == Vector3.INF and not objective.is_optional:
			trouble = (objective as Target).officer.global_position if objective is Target else objective.global_position
	var before: Array[EnemyAI] = level.garrison.standing()
	var someone: Operator = add_operator(level.global_position - global_position + level.entries.values()[0][-1])
	someone.process_mode = Node.PROCESS_MODE_DISABLED
	for kind: Arrival.Kind in level.entries:
		someone.global_position = level.to_global(level.entries[kind][-1])
		var spot: Vector3 = level.garrison.way_in_for_help()
		expect(spot.distance_to(someone.global_position) > 60.0, "%s: help turns up %.0f m from those who came by %s" % [level.name, spot.distance_to(someone.global_position), Arrival.Kind.find_key(kind)])
	level.garrison.saw(trouble)
	level.garrison._warned_depth = 9
	level.garrison.reinforce()
	var closest: Dictionary[EnemyAI, float] = {}
	for guard: EnemyAI in level.garrison.standing():
		if guard not in before:
			closest[guard] = INF
	expect(closest.size() == level.garrison.reinforcements and closest.size() >= 3, "%s: %d come" % [level.name, closest.size()])
	for i: int in 150:
		await wait(0.5)
		for guard: EnemyAI in closest:
			closest[guard] = minf(closest[guard], guard.global_position().distance_to(trouble))
		if closest.values().max() < 20.0:
			break
	expect(closest.values().max() < 20.0, "%s: they never get closer than %s m" % [level.name, closest.values().map(roundi)])


func test_nobody_is_sent_through_something_solid() -> void:
	var level: Level = await _load_level()
	var map: RID = level.get_navigation_map()
	var inside: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()
	inside.collision_mask = 1
	var looked_at: int = 0
	for one: Node in level.find_children("*", "CollisionShape3D", true, false):
		var middle: Vector3 = (one as CollisionShape3D).global_position
		var place: Vector3 = NavigationServer3D.map_get_closest_point(map, middle)
		if not one.get_parent() is StaticBody3D or Vector2(place.x - middle.x, place.z - middle.z).length() > 0.25:
			continue
		looked_at += 1
		inside.position = place + Vector3.UP * 0.7
		expect(level.get_world_3d().direct_space_state.intersect_point(inside, 1).is_empty(), "%s: the way leads through something at %s" % [level.name, level.to_local(place).snapped(Vector3.ONE * 0.1)])
	expect(looked_at > 5, "looked at nothing")


## Someone who follows a path only gets on once they're close to its next point, up and down as well.
func test_ways_follow_the_ground() -> void:
	var level: Level = await _load_level()
	var path: Pathfinder = level.garrison.standing()[0].path
	var space: PhysicsDirectSpaceState3D = level.get_world_3d().direct_space_state
	var corners: PackedVector3Array = level.navigation_mesh.get_vertices()
	var worst: float = 0.0
	var worst_at: Vector3
	for corner: Vector3 in corners:
		var from: Vector3 = level.to_global(corner)
		var ground: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, from + Vector3.DOWN * 3.0, 1))
		var off: float = absf(from.y - path.path_height_offset - (ground["position"] as Vector3).y) if ground else INF
		if off > worst:
			worst = off
			worst_at = corner
	expect(worst < path.path_desired_distance - 0.05, "%s: the way is %.2f m off the ground at %s" % [level.name, worst, worst_at.snapped(Vector3.ONE * 0.1)])


func test_every_guard_in_every_level_stands_and_walks() -> void:
	var level: Level = await _load_level()
	await wait(1.5)
	var before: Dictionary[EnemyAI, Vector3] = {}
	for guard: EnemyAI in level.garrison.standing():
		before[guard] = guard.global_position()
		var operator: Operator = guard.get_parent()
		expect(operator.is_on_floor(), "%s: a guard hangs in the air at %s" % [level.name, level.to_local(guard.global_position())])
	expect(before.size() >= 10, "%s has only %d guards" % [level.name, before.size()])
	await wait(25.0)
	for guard: EnemyAI in before:
		expect(guard.state == EnemyAI.State.PATROL, "%s: a guard at %s got nervous" % [level.name, level.to_local(guard.global_position())])
		if guard.route:
			expect(guard.global_position().distance_to(before[guard]) > 1.0 or not guard.path.is_there(), "%s: a patrol at %s doesn't move" % [level.name, level.to_local(guard.global_position())])


## Broad daylight is the worst case. Guards may come and look, but nobody should be shot at while getting out.
func test_no_way_in_leads_straight_into_a_fight() -> void:
	for kind: Arrival.Kind in Plan.WAYS_IN:
		var stage: Stage = Stage.new()
		add_child(stage)
		stage.prepare(StringName(_level_name()))
		await stage.prepared
		if kind in stage.level.entries:
			stage.set_moment(12.0, 0.0, 0.0)
			stage.deploy(kind)
			if not stage.mission:
				await stage.deployed
			await wait(6.0)
			for guard: EnemyAI in stage.level.garrison.standing():
				expect(guard.state != EnemyAI.State.COMBAT, "%s, by %s: a guard %.0f m away fights at once" % [
						_level_name(), Arrival.Kind.find_key(kind), guard.global_position().distance_to(stage.squad.leader.global_position)])
		stage.queue_free()
		await wait(0.1)


## Story 11.4: from every corner, or as far out as it flies, to wherever its operator may be. With 1% in its battery.
func test_a_drone_gets_home_from_every_corner() -> void:
	var level: Level = await _load_level()
	_put_to_sleep(level)
	var homes: Dictionary[String, Vector3] = {"the middle": Vector3.ZERO, "the extraction": level.extraction.position}
	for kind: Arrival.Kind in level.entries:
		homes["the way in by %s" % Arrival.Kind.find_key(kind)] = level.entries[kind][-1]
	var out: Dictionary[Drone, String] = {}
	for home: String in homes:
		var at: Vector3 = NavigationServer3D.map_get_closest_point(level.get_navigation_map(), level.to_global(homes[home]))
		if Jammer.covers(at):
			continue
		for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)] as Array[Vector2]:
			var operator: Operator = add_operator(to_local(at))
			var corner: Vector2 = side * (level.size_m / 2.0 - 8.0)
			var from: Vector3 = level.to_local(at) * Vector3(1.0, 0.0, 1.0)
			var flat: Vector3 = from.move_toward(Vector3(corner.x, 0.0, corner.y), Drone.KINDS[&"drone"].range_m - 12.0)
			operator.drone.fly()
			operator.drone.let_go()
			# Above whatever stands there.
			operator.drone.global_position = operator.drone._pilot.ground_below(level.to_global(flat + Vector3.UP * Autopilot.SKY_M)) + Vector3.UP * 3.0
			out[operator.drone] = "%s to %s" % [flat.snapped(Vector3.ONE), home]
	await wait(0.7)
	for drone: Drone in out:
		expect(drone.battery > 0.5, "from %s takes %.0f%% of its battery" % [out[drone], 100.0 - drone.battery * 100.0])
		drone.charge -= drone.battery - Drone.GOES_HOME_AT
	await until(func() -> bool: return out.keys().all(_is_home), 60.0)
	for drone: Drone in out:
		expect(_is_home(drone), "from %s it only gets to %s" % [out[drone], level.to_local(drone.global_position).snapped(Vector3.ONE * 0.1)])
		expect(drone.charge > 0.0, "from %s, 1%% isn't enough" % out[drone])


## Story 17.2: from all around and from any height, the best drone there is finds nobody in The Citadel's court.
func test_no_drone_sees_into_the_court_until_its_jammer_is_off() -> void:
	var level: Level = await _load_level()
	var jammers: Array[Node] = level.find_children("*", "Jammer", true, false)
	if _level_name() != "stronghold":
		expect(jammers.is_empty(), "there's a jammer here")
		return
	_put_to_sleep(level)
	var jammer: Jammer = jammers[0]
	var court: Rect2 = level.garrison.rings[1]
	var inside: Array[Operator] = []
	for guard: EnemyAI in level.garrison.standing():
		var at: Vector3 = level.to_local(guard.global_position())
		if court.has_point(Vector2(at.x, at.z)):
			inside.append(guard.get_parent())
	expect(inside.size() >= 6, "only %d guards are in there" % inside.size())
	for corner: Vector2 in [court.position, court.end, Vector2(court.position.x, court.end.y), Vector2(court.end.x, court.position.y)] as Array[Vector2]:
		expect(Jammer.covers(level.to_global(Vector3(corner.x, 0.0, corner.y))), "it doesn't reach the corner at %s" % corner)
	var one: Operator = add_operator(to_local(level.to_global(level.entries[Arrival.Kind.FOOT][-1])))
	one.carry(Loadout.from_words(["rifle", "pistol", "drone_long 1", "thermal_camera 1"]))
	one.drone.fly()
	one.drone.let_go()
	var look: Callable = func() -> int:
		var seen: int = 0
		for turn: int in 24:
			for high: float in [6.0, 15.0, 30.0, 45.0] as Array[float]:
				one.drone.global_position = jammer.global_position + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 24.0) * (Jammer.REACH_M + 1.0) + Vector3.UP * high
				seen += inside.filter(func(guard: Operator) -> bool: return one.drone.can_see(guard.middle())).size()
		return seen
	var before: int = look.call()
	expect(before == 0, "it sees somebody in there %d times" % before)
	# The generator in the guardhouse feeds it.
	for generator: Generator in level.find_children("*", "Generator", true, false):
		var at: Vector3 = level.to_local(generator.global_position)
		if court.has_point(Vector2(at.x, at.z)):
			generator.stop()
	expect(not jammer.works, "it works without power")
	var after: int = look.call()
	expect(after > 50, "without the jammer it only sees somebody %d times" % after)


## Story 17.3. They fly their rounds without bumping into anything, and leave no goal out.
func test_only_foundry_9_has_drones_of_its_own() -> void:
	var level: Level = await _load_level()
	var sentinels: Array[Sentinel] = Sentinel.all_of(level)
	expect(sentinels.size() == (2 if _level_name() == "valley" else 0), "there are %d" % sentinels.size())
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = 1.0
	for sentinel: Sentinel in sentinels:
		for i: int in sentinel.route.size():
			var way: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
			way.shape = ball
			way.collision_mask = Sentinel.WORLD | Drone.TREETOPS
			way.transform.origin = level.garrison.to_global(sentinel.route[i])
			way.motion = sentinel.route[(i + 1) % sentinel.route.size()] - sentinel.route[i]
			var free: float = get_world_3d().direct_space_state.cast_motion(way)[0]
			expect(free == 1.0, "something is in its way %.1f m after %s" % [way.motion.length() * free, sentinel.route[i]])


## Wherever somebody is indoors, on every floor: they can walk to where their drone waits for them.
func test_a_drone_waits_where_its_operator_gets_it() -> void:
	var level: Level = await _load_level()
	_put_to_sleep(level)
	var operator: Operator = add_operator(to_local(level.extraction.global_position))
	operator.process_mode = Node.PROCESS_MODE_DISABLED
	var pilot: Autopilot = operator.drone._pilot
	var points: PackedVector3Array = level.navigation_mesh.get_vertices()
	var looked_at: int = 0
	var missing: PackedStringArray = []
	for i: int in level.navigation_mesh.get_polygon_count():
		var at: Vector3 = Vector3.ZERO
		var corners: PackedInt32Array = level.navigation_mesh.get_polygon(i)
		for corner: int in corners:
			at += points[corner] / corners.size()
		operator.global_position = level.to_global(at)
		if pilot.beside(operator) != Vector3.INF:
			continue
		looked_at += 1
		var door: Vector3 = pilot.door_of(operator)
		var way: PackedVector3Array = NavigationServer3D.map_get_path(level.get_navigation_map(), operator.global_position, door, true) if door.is_finite() else PackedVector3Array()
		if not way or way[-1].distance_to(door) > Drone.PICKS_UP_M:
			missing.append("from %s to %s" % [at.snapped(Vector3.ONE * 0.1), level.to_local(door).snapped(Vector3.ONE * 0.1) if door.is_finite() else "the roof"])
	expect(looked_at > 3 and missing.is_empty(), "%s: %d of %d can't get it: %s" % [level.name, missing.size(), looked_at, ", ".join(missing)])


func test_a_drone_finds_its_way_out_of_the_hall() -> void:
	var level: Level = await _load_level()
	if _level_name() != "valley":
		return
	_put_to_sleep(level)
	var operator: Operator = add_operator(to_local(level.to_global(Vector3(12.0, 0.1, 4.0))))
	await wait(0.2)
	operator.drone.fly()
	for stop: Vector3 in [Vector3(12.5, 2.4, -4.0), Vector3(12.5, 2.4, -12.5), Vector3(-1.0, 2.4, -12.5), Vector3(-1.0, 6.5, -12.5), Vector3(-1.0, 6.5, -26.5), Vector3(22.0, 6.5, -26.5)] as Array[Vector3]:
		await steer_to(operator.drone, level.to_global(stop))
	expect(level.to_local(operator.drone.global_position).distance_to(Vector3(22.0, 6.5, -26.5)) < 1.0, "the test doesn't get in, only to %s" % level.to_local(operator.drone.global_position))
	operator.drone.come_home()
	await until(func() -> bool: return _is_home(operator.drone), 40.0)
	expect(operator.drone.state == Drone.State.PACKED, "it only gets to %s" % level.to_local(operator.drone.global_position).snapped(Vector3.ONE * 0.1))


## Story 11.2.
## Story 13.3: from above, or with one of the floors opened up, the map reaches every place that somebody can walk to.
func test_the_map_shows_every_place_to_walk() -> void:
	var level: Level = await _load_level()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var points: PackedVector3Array = level.navigation_mesh.get_vertices()
	var missing: Array[Vector3] = []
	for i: int in level.navigation_mesh.get_polygon_count():
		var at: Vector3 = Vector3.ZERO
		var corners: PackedInt32Array = level.navigation_mesh.get_polygon(i)
		for corner: int in corners:
			at += points[corner] / corners.size()
		var tops: Array[float] = [Planner.HIGH_M]
		for one: Floor in level.floors:
			if one.area.has_point(Vector2(at.x, at.z)):
				tops.append(one.top_m)
		if not tops.any(func(top: float) -> bool:
				var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(level.to_global(Vector3(at.x, top, at.z)), level.to_global(Vector3(at.x, -Planner.HIGH_M, at.z)), Pathfinder.WORLD)
				return absf(level.to_local(space.intersect_ray(ray).get("position", Vector3.INF)).y - at.y) < Pathfinder.CLOSE_M):
			missing.append(at.snapped(Vector3.ONE * 0.1))
	expect(missing.size() < 4, "%s: %d places are under something on every picture, such as %s" % [level.name, missing.size(), missing.slice(0, 6)])


func test_trees_hide_people_from_a_drone() -> void:
	var level: Level = await _load_level()
	_put_to_sleep(level)
	var trees: Array[Vector3] = []
	for body: Node in level.find_children("*", "StaticBody3D", true, false):
		if (body as StaticBody3D).collision_layer == Drone.TREETOPS:
			trees.append((body.get_child(0) as Node3D).global_position)
	expect(trees.size() > 10, "there are only %d groups of trees" % trees.size())
	var drone: Drone = add_operator(to_local(trees[0])).drone
	drone.fly()
	drone.let_go()
	var hidden: int = 0
	var seen: int = 0
	for tree: Vector3 in trees.slice(0, 12):
		var guard: Operator = add_still_guard(to_local(tree + Vector3(0.9, 0.3, 0.0)))
		drone.global_position = tree + Vector3(4.0, 15.0, 4.0)
		await wait(0.1)
		hidden += int(not drone.can_see(guard.middle()))
		# The same, with every treetop out of the way.
		seen += int(guard.is_clear(drone.global_position, guard.middle()))
		guard.queue_free()
	expect(hidden == mini(trees.size(), 12), "sees %d of 12 people under trees" % (12 - hidden))
	expect(seen > 6, "trunks alone hide all but %d of them" % seen)


func _is_home(drone: Drone) -> bool:
	return drone.state == Drone.State.PACKED or drone.state == Drone.State.WAITS and drone._pilot.beside(drone.get_parent() as Operator) == Vector3.INF


## Nobody shoots.
func _put_to_sleep(level: Level) -> void:
	for guard: EnemyAI in level.garrison.standing():
		guard.get_parent().process_mode = Node.PROCESS_MODE_DISABLED


func _way(level: Level, from: Vector3, to: Vector3) -> PackedVector3Array:
	var query: NavigationPathQueryParameters3D = NavigationPathQueryParameters3D.new()
	query.map = level.get_navigation_map()
	query.start_position = from
	query.target_position = to
	# The whole map, as Pathfinder does.
	query.path_search_max_polygons = 0
	var result: NavigationPathQueryResult3D = NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(query, result)
	return result.path


## The level this run is about, ready to walk around in.
func _load_level() -> Level:
	var level: Level = (load("res://world/levels/%s.tscn" % _level_name()) as PackedScene).instantiate()
	add_child(level)
	if not level.is_laid_out:
		await level.laid_out
	# Its map gets ready in the background, however fast the game runs.
	var map: RID = level.get_navigation_map()
	while NavigationServer3D.map_get_iteration_id(map) == 0 or not NavigationServer3D.map_get_closest_point_owner(map, level.extraction.global_position).is_valid():
		await get_tree().physics_frame
	await wait(0.3)
	return level


func _level_name() -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--level="):
			return argument.trim_prefix("--level=")
	return ""
