extends TestCase
## Stories 5.3 and 5.4: arriving, goals that can be won and lost, and getting out again.


func test_papers_can_be_taken_or_burnt() -> void:
	add_ground(Vector2(60.0, 60.0))
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = 0
	add_child(garrison)
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(20.0, 1.5, 0.0)
	garrison.add_child(alarm)
	var first: Intel = Intel.new()
	first.position = Vector3(0.0, 0.8, -1.2)
	var second: Intel = Intel.new()
	second.position = Vector3(10.0, 0.8, 0.0)
	second.burn_seconds = 3.0
	garrison.add_child(first)
	garrison.add_child(second)
	var thief: Operator = add_operator()
	await wait(0.2)
	thief.use = true
	await wait(Intel.TAKE_SECONDS + 0.3)
	expect(first.state == Objective.State.DONE, "can't take the papers")
	expect(second.state == Objective.State.OPEN, "the others are settled as well")
	alarm.ring()
	await wait(2.0)
	expect(second.state == Objective.State.OPEN and second.note() != "", "burnt at once, or without a warning")
	await wait(1.5)
	expect(second.state == Objective.State.LOST and second.outcome != "", "nobody burns the papers")
	expect(first.state == Objective.State.DONE, "loses papers that are already taken")


func test_the_officer_can_be_captured() -> void:
	add_ground(Vector2(60.0, 60.0))
	var target: Target = _add_target(Vector3(0.0, 0.0, -6.0), Vector3(20.0, 0.0, -20.0))
	var sneak: Operator = add_operator(Vector3(0.0, 0.0, -1.0))
	sneak.stance = Operator.Stance.CROUCH
	await wait(0.2)
	sneak.move = Vector3.FORWARD
	await wait(2.2)
	sneak.move = Vector3.ZERO
	sneak.use = true
	await wait(Target.CAPTURE_SECONDS + 0.4)
	expect(target.state == Objective.State.DONE and target.is_captured, "can't be captured from behind")
	expect(target.officer.health.state == HealthComponent.State.DOWN, "walks away after that")
	await wait(3.0)
	expect(target.officer.health.state == HealthComponent.State.DOWN, "bleeds to death from being tied up")


func test_the_officer_can_be_killed() -> void:
	add_ground(Vector2(60.0, 60.0))
	var target: Target = _add_target(Vector3(0.0, 0.0, -10.0), Vector3(20.0, 0.0, -20.0))
	await wait(0.2)
	target.officer.health.take_damage(500.0)
	await wait(0.1)
	expect(target.state == Objective.State.OPEN, "counts as killed while still alive")
	target.officer.health.bleed_out_left = 0.01
	await wait(0.1)
	expect(target.state == Objective.State.DONE and not target.is_captured, "killing them doesn't count")


func test_the_officer_gets_away_when_warned() -> void:
	add_ground(Vector2(60.0, 60.0))
	var target: Target = _add_target(Vector3(0.0, 0.0, -10.0), Vector3(18.0, 0.0, -10.0))
	await wait(0.2)
	SignalBus.sound_made.emit(to_global(Vector3(-10.0, 0.0, 0.0)), 150.0, null)
	await wait(1.0)
	expect(target.state == Objective.State.OPEN, "is gone in a second")
	expect(target.note() != "", "nobody says that they're running")
	await wait(6.0)
	expect(target.state == Objective.State.LOST, "never reaches the car, %.1f m away" % target.officer.global_position.distance_to(to_global(Vector3(18.0, 0.0, -10.0))) if is_instance_valid(target.officer) else "gone, but not lost")


## An officer who runs at the sound of an explosion hasn't seen anybody.
func test_a_bang_isnt_a_fight() -> void:
	add_ground(Vector2(200.0, 200.0))
	var target: Target = _add_target(Vector3(0.0, 0.0, -60.0), Vector3(60.0, 0.0, -60.0))
	var mission: Mission = _add_mission(Vector3.ZERO)
	var fired: Array[int] = [0]
	for mate: SquadMate in mission.squad.mates:
		mate.operator.fired.connect(func(_kick: Vector2) -> void: fired[0] += 1)
	await wait(1.0)
	SignalBus.sound_made.emit(to_global(Vector3(20.0, 0.0, -90.0)), Explosion.CARRIES_M, null)
	await wait(3.0)
	expect(target.note() != "", "doesn't run")
	expect(not mission.squad.is_under_attack() and fired[0] == 0, "mates open fire on their own, %d rounds" % fired[0])
	mission.objectives[0].win("Done.")
	await _wait_for_the_end(mission)
	expect(mission.report().lines.any(func(line: Array) -> bool: return line[0] == "unseen"), "counts as seen: %s" % [mission.report().lines])


func test_an_officer_who_got_away_leaves_no_marks() -> void:
	add_ground(Vector2(60.0, 60.0))
	var target: Target = _add_target(Vector3(0.0, 0.0, -10.0), Vector3(8.0, 0.0, -10.0))
	var tag: Taggable = target.officer.get_node("Tag")
	tag.is_tagged = true
	await wait(0.2)
	SignalBus.sound_made.emit(to_global(Vector3(-10.0, 0.0, 0.0)), 150.0, null)
	await wait(5.0)
	expect(target.state == Objective.State.LOST, "never gets away")
	expect(not tag.is_tagged and not tag.is_in_group("taggables"), "the mark stays")
	expect(get_tree().get_nodes_in_group("guards").all(func(guard: EnemyAI) -> bool: return guard.get_parent() != target.officer), "is still one of the guards")
	# Else there'd be music for a fight until the end of the mission.
	expect(Garrison.of(target).standing().is_empty(), "their garrison still counts on them")


func test_an_officer_without_a_car_stays_where_they_are() -> void:
	add_ground(Vector2(80.0, 80.0))
	var garrison: Garrison = Garrison.new()
	add_child(garrison)
	var target: Target = Target.new()
	target.officer = (load("res://enemy/officer.tscn") as PackedScene).instantiate()
	garrison.add_child(target.officer)
	garrison.add_child(target)
	await wait(0.3)
	expect(target.place() == target.global_position, "nobody knows where to find them")
	(target.officer.get_node("EnemyAI") as EnemyAI).hear_of(to_global(Vector3(0.0, 0.0, 30.0)))
	await wait(6.0)
	expect(target.officer.position.length() < 3.0, "went %.0f m" % target.officer.position.length())
	expect(target.state == Objective.State.OPEN and target.note() == "", "is said to be: %s" % target.note())


func test_fuel_can_be_blown_up_or_leave_in_time() -> void:
	add_ground(Vector2(60.0, 60.0))
	var climate: Climate = add_climate(4.9)
	var first: Sabotage = Sabotage.new()
	first.position = Vector3(0.0, 0.0, -1.5)
	var second: Sabotage = Sabotage.new()
	second.position = Vector3(25.0, 0.0, 25.0)
	for one: Sabotage in [first, second] as Array[Sabotage]:
		one.deadline_hour = 5.0
		add_child(one)
	var sapper: Operator = add_operator(Vector3(0.0, 0.0, -0.1))
	await wait(0.2)
	sapper.use = true
	await wait(Sabotage.PLACE_SECONDS + 0.3)
	sapper.use = false
	sapper.move = Vector3.BACK
	sapper.sprint = true
	expect(first.state == Objective.State.OPEN, "counts before it blows up")
	await wait(Charge.SECONDS)
	expect(first.state == Objective.State.DONE, "still there")
	expect(sapper.health.state == HealthComponent.State.UP, "nobody can get away in time")
	climate.hour = 5.1
	await wait(0.3)
	expect(second.state == Objective.State.LOST, "waits forever")
	expect(first.state == Objective.State.DONE, "loses what's already blown up")


func test_other_things_can_be_blown_up_too() -> void:
	add_ground(Vector2(60.0, 60.0))
	var dish: Sabotage = Sabotage.new("radar_dish", Taggable.Kind.RADAR)
	dish.title = "Blow up the radar"
	dish.won_text = "Their radar is gone."
	dish.position = Vector3(0.0, 0.0, -1.5)
	add_child(dish)
	var sapper: Operator = add_operator(Vector3(0.0, 0.0, -0.1))
	await wait(0.2)
	expect(sapper.usable() != null, "can't reach it")
	sapper.use = true
	await wait(Sabotage.PLACE_SECONDS + 0.3)
	sapper.use = false
	sapper.move = Vector3.BACK
	sapper.sprint = true
	await wait(Charge.SECONDS)
	expect(dish.state == Objective.State.DONE and dish.outcome == "Their radar is gone.", "ends with: %s" % dish.outcome)
	expect(dish.icon() == Markers.ICONS[Taggable.Kind.RADAR], "has the wrong icon")


## Five metres long, and its middle is out of reach from everywhere.
func test_a_big_thing_can_be_blown_up_from_any_side() -> void:
	add_ground(Vector2(60.0, 60.0))
	var cargo: Sabotage = Sabotage.new("container_long", Taggable.Kind.CARGO)
	cargo.rotation.y = 0.4
	add_child(cargo)
	var size: Vector3 = Prop.mesh_of("container_long").get_aabb().size
	for side: Vector3 in [Vector3(size.x / 2.0, 0.0, 0.0), Vector3(-1.2, 0.0, -size.z / 2.0)] as Array[Vector3]:
		var out: Vector3 = Vector3(signf(side.x), 0.0, 0.0) if side.z == 0.0 else Vector3.FORWARD
		var sapper: Operator = add_operator(cargo.transform * (side + out * 0.45))
		await wait(0.2)
		expect(sapper.usable() != null, "out of reach from %s" % side)
		sapper.use = true
		await wait(Sabotage.PLACE_SECONDS + 0.2)
		var charges: Array[Node] = cargo.find_children("*", "Charge", true, false)
		expect(charges.size() == 1, "placed %d charges" % charges.size())
		if charges:
			var at: Vector3 = cargo.to_local((charges[0] as Charge).global_position)
			expect(absf((at - side).dot(out)) < 0.1 and absf((at - side).cross(out).y) < 0.5, "from %s it's placed at %s" % [side, at])
			charges[0].free()
			(cargo.find_children("*", "Usable", true, false)[0] as Usable).enabled = true
		sapper.queue_free()


func test_bullets_burst_fuel_but_not_a_radar() -> void:
	add_ground(Vector2(60.0, 60.0))
	var fuel: Sabotage = Sabotage.new()
	fuel.position = Vector3(-6.0, 0.0, -20.0)
	var radar: Sabotage = Sabotage.new("radar_dish", Taggable.Kind.RADAR)
	radar.position = Vector3(6.0, 0.0, -20.0)
	for one: Sabotage in [fuel, radar] as Array[Sabotage]:
		add_child(one)
		await wait(0.1)
		for shot: int in 12:
			var bullet: Bullet = WeaponComponent.BULLET.instantiate()
			add_child(bullet)
			var from: Vector3 = to_global(Vector3(one.position.x, 1.0, 0.0))
			bullet.launch(load("res://weapons/sniper.tres") as WeaponData, from, Vector3.FORWARD)
		await wait(0.3)
	expect(fuel.state == Objective.State.DONE, "fuel withstands a dozen rounds")
	expect(radar.state == Objective.State.OPEN, "a radar can be shot to pieces")
	Explosion.set_off(self, to_global(Vector3(6.0, 0.3, -18.0)), Mortar.RADIUS_M, Mortar.DAMAGE * 2.0)
	await wait(0.3)
	expect(radar.state == Objective.State.DONE, "a radar withstands explosions")


func test_nothing_is_left_of_what_was_blown_up() -> void:
	add_floor()
	var fuel: Sabotage = Sabotage.new()
	fuel.position = Vector3(0.0, 0.0, -14.0)
	add_child(fuel)
	var shooter: Operator = add_operator()
	var behind: Operator = add_operator(Vector3(0.0, 0.0, -34.0))
	behind.health.maximum = 5000.0
	behind.health.health = 5000.0
	await wait(0.3)
	# Somebody has just placed a charge when something else gets it.
	(fuel._thing as Sabotage.Thing)._on_used(shooter)
	await wait(0.2)
	(fuel._thing as Device).health.take_damage(INF)
	await wait(0.2)
	var bangs: Array[int] = [0]
	var count: Callable = func(at: Vector3, _radius: float) -> void: bangs[0] += int(at.distance_to(fuel.global_position) < 5.0)
	SignalBus.exploded.connect(count)
	shooter.aim_at = behind.body.head()
	shooter.aiming = true
	await wait(0.8)
	shooter.trigger = true
	await wait(0.6)
	shooter.trigger = false
	await wait(Charge.SECONDS)
	SignalBus.exploded.disconnect(count)
	expect(behind.health.health < 5000.0, "shots stop in thin air")
	expect(bangs[0] == 0, "the charge goes off all the same")


func test_a_mortar_strike_destroys_fuel() -> void:
	add_ground(Vector2(60.0, 60.0))
	var fuel: Sabotage = Sabotage.new()
	fuel.position = Vector3(0.0, 0.0, -20.0)
	add_child(fuel)
	await wait(0.2)
	for i: int in 3:
		Explosion.set_off(self, to_global(Vector3(1.5 * i - 1.5, 0.3, -17.0)), Mortar.RADIUS_M, Mortar.DAMAGE)
		await wait(0.3)
	expect(fuel.state == Objective.State.DONE, "fuel doesn't mind explosions")


func test_a_mission_is_won_by_getting_everyone_out() -> void:
	add_ground(Vector2(80.0, 80.0))
	var mission: Mission = _add_mission(Vector3(0.0, 0.0, -25.0))
	var results: Array[bool] = []
	mission.ended.connect(func(is_won: bool) -> void: results.append(is_won))
	await wait(0.3)
	expect(not mission.extraction.is_open, "the helicopter waits before anything is done")
	mission.objectives[0].win("Done.")
	await wait(0.2)
	expect(mission.extraction.is_open, "nobody comes to pick them up")
	expect(results.is_empty(), "won before leaving")
	mission.squad.leader.aim_at = to_global(Vector3(0.0, 1.5, -50.0))
	mission.squad.leader.move = Vector3.FORWARD
	await wait(6.0)
	mission.squad.leader.move = Vector3.ZERO
	await wait(Extraction.BOARD_SECONDS + 5.0)
	expect(results == ([true] as Array[bool]), "the mission ended with %s" % [results])
	expect(mission.report().state == Mission.State.WON and mission.report().points > 0, "the report disagrees")


func test_a_mission_is_lost_with_its_leader_or_the_whole_squad() -> void:
	add_ground(Vector2(80.0, 80.0))
	for way: String in ["optional", "leader", "squad"] as Array[String]:
		var mission: Mission = _add_mission(Vector3(0.0, 0.0, -25.0))
		var results: Array[bool] = []
		mission.ended.connect(func(is_won: bool) -> void: results.append(is_won))
		await wait(0.2)
		match way:
			"optional":
				mission.objectives[1].lose("Gone.")
			"leader":
				mission.squad.leader.health.take_damage(1000.0)
				mission.squad.leader.health.bleed_out_left = 0.01
			"squad":
				for one: Operator in mission.squad.everyone():
					one.health.take_damage(1000.0)
		await wait(0.4)
		if way == "optional":
			expect(results.is_empty() and not mission.extraction.is_open, "losing something optional ends the mission")
		else:
			expect(results == ([false] as Array[bool]) and mission.state == Mission.State.LOST, "after losing the %s it ended with %s" % [way, results])
			expect(mission.outcome != "", "doesn't say why")
		mission.squad.queue_free()
		mission.queue_free()
		await wait(0.1)


## Trucks and helicopters come and go here, so nobody runs for the alarm, or for their car.
func test_two_goals_are_worth_as_much_as_one() -> void:
	add_floor()
	var mission: Mission = Mission.new()
	mission.squad = add_squad(Vector3.ZERO)
	mission.extraction = Extraction.new()
	add_child(mission.extraction)
	for i: int in 3:
		var goal: Objective = Objective.new()
		goal.title = "Goal %d" % i
		goal.is_optional = i == 2
		mission.objectives.append(goal)
		add_child(goal)
	add_child(mission)
	for goal: Objective in mission.objectives.slice(0, 2):
		goal.win("Done.")
	mission.state = Mission.State.WON
	expect(mission.report().points == Mission.POINTS + Mission.POINTS_UNSEEN + Mission.POINTS_EVERYONE, "two goals are worth %d points" % mission.report().points)


func test_guards_within_earshot_go_to_look_at_a_helicopter() -> void:
	add_ground(Vector2(160.0, 60.0))
	var target: Target = _add_target(Vector3(20.0, 0.0, 4.0), Vector3(60.0, 0.0, 4.0))
	var garrison: Garrison = Garrison.of(target)
	var near: EnemyAI = add_guard(Vector3(-10.0, 0.0, 0.0), Vector3(-10.0, 0.0, 50.0), garrison)
	var far: EnemyAI = add_guard(Vector3(70.0, 0.0, 0.0), Vector3(70.0, 0.0, 50.0), garrison)
	var helicopter: Vehicle = Vehicle.new("helicopter", 100.0)
	helicopter.position = Vector3(-50.0, 0.0, 0.0)
	add_child(helicopter)
	await wait(Vehicle.EVERY_SECONDS * 2.0 + 0.5)
	expect(near.state == EnemyAI.State.SUSPICIOUS, "the nearest guard is %s" % EnemyAI.State.find_key(near.state))
	expect(far.state == EnemyAI.State.PATROL, "someone out of earshot is %s" % EnemyAI.State.find_key(far.state))
	expect(target.note() == "" and (target.officer.get_node("EnemyAI") as EnemyAI).state == EnemyAI.State.PATROL, "the officer panics")


func test_every_way_in_puts_the_squad_on_its_feet() -> void:
	add_ground(Vector2(120.0, 120.0))
	for kind: Arrival.Kind in [Arrival.Kind.FOOT, Arrival.Kind.TRUCK, Arrival.Kind.HELICOPTER] as Array[Arrival.Kind]:
		var squad: Squad = add_squad(Vector3(0.0, 0.0, 50.0))
		var arrival: Arrival = Arrival.new()
		arrival.squad = squad
		arrival.kind = kind
		arrival.way = PackedVector3Array([Vector3(0.0, 0.0, 50.0), Vector3(0.0, 0.0, 10.0), Vector3(10.0, 0.0, 0.0)])
		add_child(arrival)
		var is_over: Array[bool] = [false]
		arrival.finished.connect(func() -> void: is_over[0] = true)
		arrival.begin()
		await wait(0.5)
		if kind != Arrival.Kind.FOOT:
			expect(not squad.leader.is_visible_in_tree() and not is_over[0], "arrives by %d in no time" % kind)
		await wait(Arrival.LONGEST_SECONDS)
		expect(is_over[0], "never arrives by %d" % kind)
		for one: Operator in squad.everyone():
			expect(one.is_visible_in_tree() and one.global_position.distance_to(to_global(Vector3(10.0, 0.0, 0.0))) < 12.0,
					"by %d, one of them is at %s" % [kind, to_local(one.global_position)])
		var before: Vector3 = squad.leader.global_position
		squad.leader.move = Vector3.RIGHT
		await wait(1.0)
		expect(squad.leader.global_position.distance_to(before) > 1.5, "by %d, the leader can't walk" % kind)
		squad.queue_free()
		arrival.queue_free()
		await wait(0.1)


func _wait_for_the_end(mission: Mission) -> void:
	for i: int in 300:
		if mission.state != Mission.State.ACTIVE:
			return
		await wait(0.1)


func _add_target(at: Vector3, car: Vector3) -> Target:
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = 0
	add_child(garrison)
	var target: Target = Target.new()
	target.officer = (load("res://enemy/officer.tscn") as PackedScene).instantiate()
	target.car = to_global(car)
	target.officer.position = at
	garrison.add_child(target.officer)
	target.officer.aim_at = to_global(at + Vector3(0.0, 1.5, -50.0))
	garrison.add_child(target)
	return target


func _add_mission(out: Vector3) -> Mission:
	var mission: Mission = Mission.new()
	mission.squad = add_squad(Vector3.ZERO)
	var goal: Objective = Objective.new()
	goal.title = "Do it"
	var extra: Objective = Objective.new()
	extra.is_optional = true
	mission.objectives = [goal, extra]
	add_child(goal)
	add_child(extra)
	mission.extraction = Extraction.new()
	mission.extraction.position = out
	add_child(mission.extraction)
	add_child(mission)
	return mission
