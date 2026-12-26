extends TestCase
## Stories 3.2, 3.5 and 3.6: what guards do about what they see and hear.

const RIFLE: WeaponData = preload("res://weapons/rifle.tres")


## The one in the middle sees somebody. Of the other two, as far away as each other, one works next to a machine.
func test_nobody_hears_a_shout_next_to_a_machine() -> void:
	add_ground(Vector2(80.0, 80.0))
	var din: Din = Din.new()
	din.reach_m = 16.0
	din.position = Vector3(26.0, 1.0, 0.0)
	add_child(din)
	var garrison: Garrison = Garrison.new()
	add_child(garrison)
	var finder: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -30.0), garrison)
	var in_quiet: EnemyAI = add_guard(Vector3(-24.0, 0.0, 0.0), Vector3(-60.0, 0.0, 0.0), garrison)
	var in_noise: EnemyAI = add_guard(Vector3(24.0, 0.0, 0.0), Vector3(60.0, 0.0, 0.0), garrison)
	add_operator(Vector3(0.0, 0.0, -8.0))
	await wait(1.6)
	expect(finder.state == EnemyAI.State.COMBAT, "overlooks someone 8 m away")
	expect(in_quiet.state == EnemyAI.State.SEARCHING, "didn't hear the shout")
	expect(in_noise.state == EnemyAI.State.PATROL, "heard a shout over a machine")


## A wall within a wall. The fight is outside, so the inner alarm stays silent and the guard inside stays there.
func test_an_outer_alarm_leaves_the_inner_ring_guarded() -> void:
	add_ground(Vector2(120.0, 120.0), [AABB(Vector3(13.0, 0.0, 12.0), Vector3(30.0, 3.0, 0.5))] as Array[AABB])
	var garrison: Garrison = Garrison.new()
	garrison.rings = [Rect2(-60.0, -10.0, 120.0, 70.0), Rect2(15.0, 12.0, 30.0, 30.0)]
	garrison.reinforcements = 0
	add_child(garrison)
	var inner_alarm: Alarm = Alarm.new()
	inner_alarm.position = Vector3(24.0, 1.2, 14.0)
	garrison.add_child(inner_alarm)
	var outer_alarm: Alarm = Alarm.new()
	# Nobody is closer to it than the guard inside.
	outer_alarm.position = Vector3(12.0, 1.2, 14.0)
	garrison.add_child(outer_alarm)
	add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -30.0), garrison)
	var inner: EnemyAI = add_guard(Vector3(20.0, 0.0, 18.0), Vector3(30.0, 0.0, 50.0), garrison)
	var outer: EnemyAI = add_guard(Vector3(-40.0, 0.0, 30.0), Vector3(-40.0, 0.0, 50.0), garrison)
	var sharp: float = inner.senses.alertness
	var target: Operator = add_operator(Vector3(0.0, 0.0, -24.0))
	target.health.maximum = 100000.0
	target.health.health = 100000.0
	await wait(19.0)
	expect(outer_alarm.is_ringing and not inner_alarm.is_ringing, "the outer alarm rings: %s, the inner one: %s" % [outer_alarm.is_ringing, inner_alarm.is_ringing])
	expect(outer.state != EnemyAI.State.PATROL, "nobody comes from outside")
	expect(inner.state == EnemyAI.State.PATROL and inner.global_position().distance_to(to_global(Vector3(20.0, 0.0, 18.0))) < 1.0, "the inner ring is empty now")
	expect(inner.senses.alertness > sharp, "whoever stays isn't any more alert")
	garrison.saw(to_global(Vector3(30.0, 0.0, 30.0)))
	garrison.pull(inner_alarm)
	await wait(0.3)
	expect(inner.state != EnemyAI.State.PATROL, "nobody minds that they're inside now")


## Whoever walks into a guard gets a moment to react.
func test_a_guard_misses_someone_who_suddenly_stands_in_front_of_it() -> void:
	add_floor()
	# Rounds and hits, in the first second of a fight and after it has settled down.
	var counts: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]
	for i: int in 36:
		# Three rows, too far apart to matter to each other.
		var at: Vector3 = Vector3(i % 12 * 4.0 - 22.0, 0.0, (i / 12 - 1) * 200.0)
		var target: Operator = add_operator(at + Vector3.FORWARD * 3.0)
		target.health.maximum = 100000.0
		target.health.health = 100000.0
		target.aim_at = to_global(at + Vector3(0.0, 1.5, 50.0))
		_count_hits(add_guard(at, at + Vector3.FORWARD * 30.0), counts)
	await wait(7.0)
	var shares: Array[float] = [float(counts[0].y) / counts[0].x, float(counts[1].y) / counts[1].x]
	# It's usually about half, give or take 7%.
	expect(shares[0] > 0.2 and shares[0] < 0.75, "%d%% of the first rounds hit" % (shares[0] * 100.0))
	expect(shares[1] > 0.85, "%d%% of the later ones do" % (shares[1] * 100.0))


func _count_hits(guard: EnemyAI, counts: Array[Vector2i]) -> void:
	var weapon: WeaponComponent = (guard.get_parent() as Operator).weapon
	var began: Array[int] = []
	var add: Callable = func(count: Vector2i) -> void:
		if began.is_empty():
			began.append(Engine.get_physics_frames())
		var ticks: int = Engine.get_physics_frames() - began[0]
		if ticks < 60:
			counts[0] += count
		elif ticks > 200:
			counts[1] += count
	weapon.fired.connect(func(_kick: Vector2) -> void: add.call(Vector2i(1, 0)))
	weapon.hit.connect(func(what: Object, _at: Vector3) -> void: add.call(Vector2i(0, int(what is Hitbox))))


func test_nobody_ducks_from_someone_right_in_front() -> void:
	add_ground(Vector2(60.0, 60.0), [AABB(Vector3(-1.5, 0.0, -1.0), Vector3(3.0, 1.1, 0.4))] as Array[AABB])
	var operator: Operator = add_operator()
	var path: Pathfinder = Pathfinder.new()
	var gunner: Gunner = Gunner.new()
	operator.add_child(path)
	operator.add_child(gunner)
	await wait(0.3)
	var ducked: Array[int] = [0, 0]
	for i: int in 2:
		var threat: Vector3 = to_global([Vector3(0.0, 1.6, -14.0), Vector3(0.0, 1.6, -4.0)][i])
		for think: int in 40:
			gunner.fight_from_cover(path, threat, 0.125)
			await wait(0.125)
			ducked[i] += int(operator.stance == Operator.Stance.CROUCH)
	expect(ducked[0] > 5, "it never ducks from someone 14 m away")
	expect(ducked[1] == 0, "it ducks from someone 4 m away, %d times out of 40" % ducked[1])


func test_each_ring_deals_with_its_own_trouble_until_the_alarm_rings() -> void:
	add_ground(Vector2(100.0, 100.0))
	var garrison: Garrison = Garrison.new()
	garrison.rings = [Rect2(-50.0, -50.0, 100.0, 100.0), Rect2(0.0, -50.0, 50.0, 100.0)]
	garrison.reinforcements = 0
	add_child(garrison)
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(20.0, 1.2, 40.0)
	garrison.add_child(alarm)
	var outer: EnemyAI = add_guard(Vector3(-20.0, 0.0, 0.0), Vector3(-90.0, 0.0, 0.0), garrison)
	var inner: EnemyAI = add_guard(Vector3(30.0, 0.0, 20.0), Vector3(90.0, 0.0, 20.0), garrison)
	await wait(0.3)
	var trouble: Vector3 = to_global(Vector3(10.0, 0.0, -10.0))
	garrison.saw(trouble)
	garrison.tell(trouble, trouble)
	await wait(0.5)
	expect(inner.state == EnemyAI.State.SEARCHING, "the ring with the trouble in it doesn't mind")
	expect(outer.state == EnemyAI.State.PATROL, "someone leaves the outer ring before the alarm rings")
	garrison.pull(alarm)
	await wait(0.5)
	expect(outer.state == EnemyAI.State.SEARCHING, "nobody comes from the outer ring when the alarm rings")


func test_one_alarm_is_enough() -> void:
	add_ground(Vector2(80.0, 80.0))
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = 0
	add_child(garrison)
	var alarms: Array[Alarm] = []
	for x: float in [-12.0, 12.0] as Array[float]:
		alarms.append(Alarm.new())
		alarms[-1].position = Vector3(x, 1.2, 0.0)
		garrison.add_child(alarms[-1])
	add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -30.0), garrison)
	add_guard(Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, -30.0), garrison)
	var target: Operator = add_operator(Vector3(0.0, 0.0, -24.0))
	target.health.maximum = 100000.0
	target.health.health = 100000.0
	await wait(24.0)
	var ringing: int = alarms.filter(func(alarm: Alarm) -> bool: return alarm.is_ringing).size()
	expect(ringing == 1, "%d alarms ring" % ringing)


func test_a_sniper_stays_at_its_post() -> void:
	add_ground(Vector2(80.0, 80.0))
	var sniper: Operator = (load("res://enemy/sniper.tscn") as PackedScene).instantiate()
	add_child(sniper)
	await wait(0.3)
	SignalBus.sound_made.emit(to_global(Vector3(20.0, 0.0, 20.0)), 150.0, null)
	await wait(5.0)
	expect((sniper.get_node("EnemyAI") as EnemyAI).state == EnemyAI.State.SEARCHING, "doesn't mind a shot")
	expect(sniper.position.length() < 1.0, "leaves its post for a shot, and goes %.0f m" % sniper.position.length())


func test_a_second_noise_draws_a_guard_on() -> void:
	add_ground(Vector2(60.0, 60.0))
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -20.0))
	await wait(0.3)
	SignalBus.sound_made.emit(to_global(Vector3(8.0, 0.0, 0.0)), 30.0, null)
	await wait(8.0)
	expect(guard.global_position().distance_to(to_global(Vector3(8.0, 0.0, 0.0))) < 2.5, "didn't go to look at the first")
	expect(guard.state == EnemyAI.State.SUSPICIOUS, "has already forgotten about it")
	SignalBus.sound_made.emit(to_global(Vector3(-6.0, 0.0, 8.0)), 30.0, null)
	await wait(12.0)
	expect(guard.global_position().distance_to(to_global(Vector3(-6.0, 0.0, 8.0))) < 2.5, "stays %.0f m away from the second" % guard.global_position().distance_to(to_global(Vector3(-6.0, 0.0, 8.0))))


func test_one_guard_goes_through_all_states_and_calms_down() -> void:
	add_ground(Vector2(60.0, 60.0), [AABB(Vector3(8.0, 0.0, -6.0), Vector3(1.0, 3.0, 12.0))] as Array[AABB])
	var route: Path3D = Path3D.new()
	route.curve = Curve3D.new()
	route.curve.add_point(Vector3(-15.0, 0.0, 10.0))
	route.curve.add_point(Vector3(-15.0, 0.0, -10.0))
	add_child(route)
	var guard: EnemyAI = add_guard(Vector3(-15.0, 0.0, 9.0), Vector3(-15.0, 0.0, -50.0))
	guard.route = route
	guard.search_seconds = 5.0
	guard.lose_seconds = 1.0
	var body: Operator = guard.get_parent()
	var intruder: Operator = add_operator(Vector3(20.0, 0.0, 0.0))
	intruder.health.maximum = 100000.0
	intruder.health.health = 100000.0
	await wait(3.0)
	expect(guard.state == EnemyAI.State.PATROL, "starts out as %s" % EnemyAI.State.find_key(guard.state))
	expect(body.position.z < 7.0, "doesn't walk its route")
	expect(body.velocity.length() < 2.0, "patrols at %.1f m/s" % body.velocity.length())

	SignalBus.sound_made.emit(to_global(Vector3(-5.0, 0.0, 0.0)), 25.0, intruder)
	await wait(0.5)
	expect(guard.state == EnemyAI.State.SUSPICIOUS, "a footstep makes it %s" % EnemyAI.State.find_key(guard.state))
	await wait(4.0)
	expect(body.position.x > -14.0, "doesn't go and look")
	expect(guard.state == EnemyAI.State.SUSPICIOUS, "gives up before it had a look")

	intruder.position = body.position + Vector3(8.0, 0.0, 0.0)
	await wait(2.0)
	expect(guard.state == EnemyAI.State.COMBAT, "someone right in front of it makes it %s" % EnemyAI.State.find_key(guard.state))
	await wait(2.0)
	expect(intruder.health.health < 100000.0, "doesn't hit someone 8 m away in 2 seconds")

	intruder.position = Vector3(0.0, 0.0, 300.0)
	await wait(3.0)
	expect(guard.state == EnemyAI.State.SEARCHING, "having lost them makes it %s" % EnemyAI.State.find_key(guard.state))
	await wait(9.0)
	expect(guard.state == EnemyAI.State.PATROL, "never calms down, it's still %s" % EnemyAI.State.find_key(guard.state))
	# It strolls back from wherever its search ended.
	await wait(20.0)
	expect(absf(body.position.x + 15.0) < 2.0, "doesn't go back to its route, it's at %s" % body.position)


func test_a_loud_shot_starts_a_search() -> void:
	add_ground(Vector2(40.0, 200.0), [AABB(Vector3(-20.0, 0.0, -30.0), Vector3(30.0, 4.0, 1.0))] as Array[AABB])
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, 40.0), Vector3(0.0, 0.0, 90.0))
	var shooter: Operator = add_operator(Vector3(0.0, 0.0, -50.0))
	var quiet: WeaponData = RIFLE.duplicate()
	quiet.is_suppressed = true
	quiet.audible_radius = 30.0
	await wait(0.3)
	shooter.weapon.data = quiet
	shooter.trigger = true
	await wait(0.8)
	expect(guard.state == EnemyAI.State.PATROL, "a suppressed shot 90 m away makes it %s" % EnemyAI.State.find_key(guard.state))
	shooter.weapon.data = RIFLE
	await wait(0.4)
	shooter.trigger = false
	expect(guard.state == EnemyAI.State.SEARCHING, "a loud shot makes it %s" % EnemyAI.State.find_key(guard.state))
	var start: Vector3 = (guard.get_parent() as Operator).position
	await wait(5.0)
	expect((guard.get_parent() as Operator).position.z < start.z - 8.0, "doesn't run toward the shot")


func test_staying_behind_one_piece_of_cover_gets_you_flanked() -> void:
	# A wall that hides someone completely from the front.
	add_ground(Vector2(90.0, 90.0), [AABB(Vector3(-3.0, 0.0, 9.0), Vector3(6.0, 3.0, 0.6)),
		AABB(Vector3(-14.0, 0.0, -14.0), Vector3(5.0, 1.1, 0.8)), AABB(Vector3(9.0, 0.0, -14.0), Vector3(5.0, 1.1, 0.8))] as Array[AABB])
	var garrison: Garrison = _add_garrison(0)
	var guards: Array[EnemyAI] = []
	for x: float in [-9.0, -3.0, 3.0, 9.0] as Array[float]:
		guards.append(add_guard(Vector3(x, 0.0, -18.0), Vector3(x, 0.0, 50.0), garrison))
	var victim: Operator = add_operator(Vector3(0.0, 0.0, 4.0))
	victim.health.maximum = 100000.0
	victim.health.health = 100000.0
	await wait(2.5)
	expect(guards.any(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.COMBAT), "nobody saw someone in the open")
	victim.position = Vector3(4.0, 0.0, 11.0)
	await wait(0.5)
	victim.position = Vector3(0.0, 0.0, 11.0)
	var widest: float = 0.0
	for tick: int in 60 * 22:
		await get_tree().physics_frame
		for guard: EnemyAI in guards:
			var body: Operator = guard.get_parent()
			if (guard.get_node("../DetectionComponent") as DetectionComponent).clarity_of(victim) > 0.0:
				widest = maxf(widest, absf(Vector3.FORWARD.angle_to(body.position - victim.position)))
	expect(rad_to_deg(widest) > 60.0, "after 22 s behind the same wall, nobody came around it (%.0f degrees)" % rad_to_deg(widest))


func test_cutting_the_alarm_stops_the_call_for_help() -> void:
	var sites: Array[Array] = []
	for x: float in [-150.0, 150.0] as Array[float]:
		var site: TestCase = TestCase.new()
		site.position = Vector3(x, 0.0, 0.0)
		add_child(site)
		site.add_ground(Vector2(60.0, 60.0))
		var garrison: Garrison = _add_garrison(3, site)
		var alarm: Alarm = Alarm.new()
		alarm.position = Vector3(10.0, 1.2, -20.0)
		garrison.add_child(alarm)
		for i: int in 2:
			site.add_guard(Vector3(i * 4.0, 0.0, -15.0), Vector3(i * 4.0, 0.0, 50.0), garrison)
		var intruder: Operator = site.add_operator(Vector3(0.0, 0.0, 10.0))
		intruder.health.maximum = 100000.0
		intruder.health.health = 100000.0
		sites.append([garrison, alarm])
	var cutter: Operator = add_operator(Vector3(150.0 + 10.0, 0.0, -21.0))
	(sites[0][0] as Garrison).process_mode = Node.PROCESS_MODE_DISABLED
	(sites[1][0] as Garrison).process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.3)
	cutter.use = true
	await wait(3.0)
	expect((sites[0][1] as Alarm).works and not (sites[1][1] as Alarm).works, "holding the use key doesn't cut the alarm")
	cutter.queue_free()
	(sites[0][0] as Garrison).process_mode = Node.PROCESS_MODE_INHERIT
	(sites[1][0] as Garrison).process_mode = Node.PROCESS_MODE_INHERIT
	await wait(25.0)
	expect((sites[0][1] as Alarm).is_ringing, "nobody raised the alarm")
	expect(_guards_in(sites[0][0]) == 5, "%d guards instead of 2 and 3 more" % _guards_in(sites[0][0]))
	expect(not (sites[1][1] as Alarm).is_ringing, "a cut alarm rings")
	expect(_guards_in(sites[1][0]) == 2, "%d guards, though the alarm was cut" % _guards_in(sites[1][0]))


func test_only_the_alarm_brings_guards_from_far_away() -> void:
	add_ground(Vector2(60.0, 240.0))
	var garrison: Garrison = _add_garrison(0)
	add_guard(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, 50.0), garrison)
	var near: EnemyAI = add_guard(Vector3(20.0, 0.0, -50.0), Vector3(20.0, 0.0, -100.0), garrison)
	var far: EnemyAI = add_guard(Vector3(0.0, 0.0, -110.0), Vector3(0.0, 0.0, -115.0), garrison)
	var intruder: Operator = add_operator(Vector3(0.0, 0.0, 5.0))
	intruder.health.maximum = 100000.0
	intruder.health.health = 100000.0
	await wait(12.0)
	expect(near.state != EnemyAI.State.PATROL, "the call doesn't reach a guard close by")
	expect(far.state == EnemyAI.State.PATROL, "the call brings everybody")
	var alarm: Alarm = Alarm.new()
	garrison.add_child(alarm)
	await wait(0.1)
	garrison.pull(alarm)
	await wait(0.2)
	expect(far.state != EnemyAI.State.PATROL, "the alarm brings nobody")


func test_a_guard_who_is_called_from_far_away_gets_there() -> void:
	add_ground(Vector2(40.0, 160.0))
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -70.0), Vector3(0.0, 0.0, -75.0))
	guard.search_seconds = 3.0
	await wait(0.3)
	guard.hear_of(to_global(Vector3(0.0, 0.0, 60.0)))
	var closest: float = INF
	for i: int in 90:
		await wait(0.5)
		closest = minf(closest, guard.global_position().distance_to(to_global(Vector3(0.0, 0.0, 60.0))))
		if closest < 3.0:
			break
	expect(closest < 3.0, "gives up %.0f m away" % closest)
	await wait(1.0)
	expect(guard.state == EnemyAI.State.SEARCHING, "doesn't look around there")
	await wait(4.0)
	expect(guard.state == EnemyAI.State.PATROL, "searches forever")


## Finding a way takes a while, so a garrison that starts looking for sixteen of them at once makes the game stutter.
func test_guards_dont_all_react_in_the_same_tick() -> void:
	add_ground(Vector2(80.0, 80.0))
	var garrison: Garrison = _add_garrison(0)
	var guards: Array[EnemyAI] = []
	for i: int in 16:
		guards.append(add_guard(Vector3((i % 4) * 4.0, 0.0, (i / 4) * 4.0), Vector3(0.0, 0.0, 50.0), garrison))
	await wait(0.5)
	for news: String in ["a bang", "a call"]:
		if news == "a bang":
			SignalBus.sound_made.emit(to_global(Vector3(-30.0, 0.0, -30.0)), 200.0, null)
		else:
			garrison.tell(garrison.global_position, to_global(Vector3(30.0, 0.0, -30.0)))
		var last: int = 0
		var most: int = 0
		for tick: int in EnemyAI.EVERY_TICKS + 2:
			await get_tree().physics_frame
			var ready: int = guards.filter(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.SEARCHING).size()
			most = maxi(most, ready - last)
			last = ready
		expect(last == 16, "only %d of 16 react to %s" % [last, news])
		expect(most <= 3, "%d guards react to %s at once" % [most, news])
		for guard: EnemyAI in guards:
			guard._change(EnemyAI.State.PATROL)


func test_shooting_an_alarm_breaks_it() -> void:
	add_floor()
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(0.0, 1.4, -20.0)
	add_child(alarm)
	var shooter: Operator = add_operator()
	shooter.aim_at = alarm.global_position
	shooter.aiming = true
	await wait(0.5)
	shooter.trigger = true
	await wait(0.5)
	expect(not alarm.works, "still works after being shot")


func test_a_guard_needs_a_moment_to_grasp_that_someone_fell() -> void:
	add_ground(Vector2(60.0, 60.0))
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -50.0))
	var other: Operator = add_guard(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, -50.0)).get_parent()
	await wait(1.0)
	other.health.take_damage(INF)
	await wait(0.5)
	expect(guard.state == EnemyAI.State.PATROL, "reacts faster than anyone could")
	await wait(1.0)
	expect(guard.state == EnemyAI.State.SEARCHING, "doesn't care that someone fell")


func test_guards_dont_shoot_each_other() -> void:
	add_ground(Vector2(30.0, 80.0))
	var garrison: Garrison = _add_garrison(0)
	var guards: Array[EnemyAI] = []
	for i: int in 4:
		guards.append(add_guard(Vector3(0.0, 0.0, -10.0 - i * 3.0), Vector3(0.0, 0.0, 50.0), garrison))
	var intruder: Operator = add_operator(Vector3(0.0, 0.0, 12.0))
	intruder.health.maximum = 100000.0
	intruder.health.health = 100000.0
	await wait(10.0)
	expect(intruder.health.health < 100000.0, "nobody shot the intruder")
	for guard: EnemyAI in guards:
		var health: HealthComponent = (guard.get_parent() as Operator).health
		expect(health.health == health.maximum, "a guard was shot by its own side")


func test_finding_a_body_starts_a_search() -> void:
	add_ground(Vector2(40.0, 60.0))
	var garrison: Garrison = _add_garrison(0)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, 15.0), Vector3(0.0, 0.0, 50.0), garrison)
	var victim: EnemyAI = add_guard(Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -50.0), garrison)
	await wait(0.3)
	var round_data: WeaponData = RIFLE.duplicate()
	round_data.damage = 1000.0
	(victim.get_parent() as Operator).health.take_hit(round_data, Hitbox.Zone.HEAD)
	await wait(1.5)
	expect(guard.state == EnemyAI.State.PATROL, "noticed without looking")
	guard.look_toward(to_global(Vector3(0.0, 1.0, -30.0)))
	await wait(2.5)
	expect(guard.state == EnemyAI.State.SEARCHING, "a body in plain sight makes it %s" % EnemyAI.State.find_key(guard.state))


func _add_garrison(reinforcements: int, site: TestCase = self) -> Garrison:
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = reinforcements
	garrison.arrive_seconds = 2.0
	var entry: Marker3D = Marker3D.new()
	entry.position = Vector3(-20.0, 0.0, -25.0)
	garrison.add_child(entry)
	site.add_child(garrison)
	return garrison


func _guards_in(garrison: Garrison) -> int:
	return garrison.find_children("*", "EnemyAI", true, false).size()


func test_a_guard_looks_where_it_was_told_from_the_start() -> void:
	add_ground(Vector2(40.0, 40.0))
	# Away from the middle of the world, which is where nobody told it to look.
	var away: Vector3 = global_position.normalized() * 50.0
	var guard: EnemyAI = add_guard(Vector3.ZERO, away)
	var wanted: float = atan2(-away.x, -away.z)
	var furthest: float = 0.0
	for tick: int in 60:
		await get_tree().physics_frame
		furthest = maxf(furthest, absf(angle_difference(guard.gunner.yaw(), wanted)))
	expect(furthest < 1.0, "first turned %d degrees away from its post" % rad_to_deg(furthest))


func test_a_burst_climbs() -> void:
	add_floor()
	var shooter: Operator = add_operator()
	var target: Operator = add_senses(Vector3(0.0, 0.0, -90.0)).get_parent()
	var gunner: Gunner = Gunner.new()
	gunner.first_error = 0.0
	gunner.settled_error = 0.0
	shooter.add_child(gunner)
	gunner.target = target
	var slopes: Array[float] = []
	shooter.weapon.fired.connect(func(_kick: Vector2) -> void: slopes.append(shooter.sight().origin.direction_to(shooter.aim_at).y))
	for tick: int in 75 * 12:
		await get_tree().physics_frame
		gunner.gaze = target.middle()
		gunner.wants_fire = true
		shooter.aiming = true
		target.health.heal()
		if not shooter.trigger:
			if slopes.size() >= 4:
				break
			slopes.clear()
	expect(slopes.size() >= 4 and slopes[3] > slopes[0] + 0.004, "the rounds of a burst go up by %s" % [slopes])
