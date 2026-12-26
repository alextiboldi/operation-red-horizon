extends TestCase
## Stories 5.6 and 5.7: cutting the power, breaching charges and mortar strikes.


func test_an_explosion_hurts_less_further_away_and_behind_walls() -> void:
	add_floor()
	add_box(Vector3(3.0, 3.0, 0.3), Vector3(0.0, 1.5, 2.0))
	var close: Operator = add_operator(Vector3(1.5, 0.0, 0.0))
	var further: Operator = add_operator(Vector3(-4.5, 0.0, 0.0))
	var sheltered: Operator = add_operator(Vector3(0.0, 0.0, 3.0))
	var away: Operator = add_operator(Vector3(0.0, 0.0, -12.0))
	await wait(0.2)
	Explosion.set_off(self, to_global(Vector3(0.0, 0.3, 0.0)), 6.0, 150.0)
	await wait(0.1)
	expect(close.health.state != HealthComponent.State.UP, "still standing 1.5 m away")
	expect(further.health.health < 100.0 and further.health.health > 0.0, "%.0f health left 4.5 m away" % further.health.health)
	expect(sheltered.health.health > further.health.health, "a wall doesn't help")
	expect(away.health.health == 100.0, "reaches further than its radius")


func test_a_charge_opens_a_new_way_in() -> void:
	add_ground(Vector2(60.0, 60.0), [AABB(Vector3(-30.0, 0.0, -0.1), Vector3(28.9, 3.0, 0.2)), AABB(Vector3(1.1, 0.0, -0.1), Vector3(28.9, 3.0, 0.2)),
			AABB(Vector3(-1.1, 0.0, -0.1), Vector3(2.2, 3.0, 0.2))])
	# The navigation map was made with the wall whole. The part in the middle is the one that breaks.
	var region: NavigationRegion3D = find_children("*", "NavigationRegion3D", false, false)[0]
	region.get_child(-1).queue_free()
	var panel: Breachable = Breachable.new()
	add_child(panel)
	var senses: DetectionComponent = add_senses(Vector3(20.0, 0.0, -25.0))
	var loud: Array[bool] = []
	senses.heard.connect(func(_at: Vector3, is_loud: bool) -> void: loud.append(is_loud))
	var sapper: Operator = add_operator(Vector3(0.0, 0.0, 1.4))
	sapper.charges = 1
	var walker: EnemyAI = add_guard(Vector3(6.0, 0.0, 12.0), Vector3(6.0, 0.0, 50.0))
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.3)
	expect(sapper.usable() != null, "can't place a charge")
	walker.path.go(to_global(Vector3(0.0, 0.0, -10.0)))
	await wait(4.0)
	expect(walker.global_position().z > global_position.z, "got through the wall before it was opened")
	walker.path.go(to_global(Vector3(6.0, 0.0, 12.0)))
	sapper.use = true
	await wait(Breachable.PLACE_SECONDS + 0.3)
	sapper.use = false
	expect(not panel.is_open, "goes off in their hands")
	sapper.move = Vector3.BACK
	sapper.sprint = true
	await wait(Charge.SECONDS)
	expect(panel.is_open, "the wall is still there")
	expect(sapper.health.health == 100.0, "no time to get away")
	expect(loud == ([true] as Array[bool]), "a guard 30 m away heard %s" % [loud])
	walker.path.go(to_global(Vector3(0.0, 0.0, -10.0)))
	await wait(9.0)
	expect(walker.global_position().z < global_position.z - 5.0, "doesn't use the new way, it's at %s" % to_local(walker.global_position()))


func test_mortars_land_where_they_were_called_and_run_out() -> void:
	add_floor()
	var senses: DetectionComponent = add_senses(Vector3(0.0, 0.0, 80.0))
	var heard: Array[Vector3] = []
	senses.heard.connect(func(at: Vector3, _is_loud: bool) -> void: heard.append(to_local(at)))
	var mortar: Mortar = Mortar.new()
	mortar.strikes = 1
	add_child(mortar)
	var victim: Operator = add_operator(Vector3(0.0, 0.0, -60.0))
	await wait(0.1)
	expect(mortar.call_on(to_global(Vector3(0.0, 0.0, -60.0))), "refuses")
	expect(not mortar.call_on(to_global(Vector3.ZERO)), "never runs out")
	await wait(Mortar.DELAY_SECONDS - 1.0)
	expect(heard.is_empty(), "lands too soon")
	await wait(1.5 + Mortar.ROUNDS * Mortar.APART_SECONDS)
	expect(heard.size() == Mortar.ROUNDS, "%d rounds landed" % heard.size())
	for at: Vector3 in heard:
		expect(Vector2(at.x, at.z + 60.0).length() <= Mortar.SCATTER_M + 0.1, "one landed at %s" % at)
	expect(victim.health.state != HealthComponent.State.UP, "whoever stands there is fine")


func test_a_dead_generator_leaves_its_lamps_dark() -> void:
	add_floor()
	add_climate(0.0)
	var lamp: Lamp = add_lamp(Vector3(0.0, 3.0, -20.0))
	var generator: Generator = Generator.new()
	generator.position = Vector3(8.0, 0.0, 6.0)
	generator.lamps = [lamp]
	add_child(generator)
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var target: Operator = add_operator(Vector3(0.0, 0.0, -20.0))
	var sapper: Operator = add_operator(Vector3(8.0, 0.0, 7.6))
	await wait(0.3)
	var clear: float = senses.clarity_of(target)
	expect(clear > 0.0, "can't even see someone under a lamp")
	sapper.use = true
	await wait(Generator.CUT_SECONDS + 0.3)
	expect(not generator.works and not lamp.is_on, "still runs")
	await wait(0.3)
	expect(senses.clarity_of(target) < clear * 0.5, "sees them as well as before")


func test_someone_comes_to_look_when_the_power_goes() -> void:
	add_ground(Vector2(80.0, 80.0))
	var garrison: Garrison = Garrison.new()
	add_child(garrison)
	var generator: Generator = Generator.new()
	generator.position = Vector3(0.0, 0.0, -10.0)
	garrison.add_child(generator)
	var near: EnemyAI = add_guard(Vector3(8.0, 0.0, 5.0), Vector3(8.0, 0.0, 50.0), garrison)
	var far: EnemyAI = add_guard(Vector3(-30.0, 0.0, 30.0), Vector3(-30.0, 0.0, 50.0), garrison)
	await wait(0.3)
	generator.stop()
	await wait(0.3)
	expect(near.state == EnemyAI.State.SUSPICIOUS, "nobody wonders")
	expect(far.state == EnemyAI.State.PATROL, "all of them wonder")
	await wait(12.0)
	expect(near.global_position().distance_to(generator.global_position) < 4.0, "didn't go to look")


func test_supplies_heal_and_refill_once_each() -> void:
	add_floor()
	var hurt: Operator = add_operator()
	await wait(0.1)
	hurt.health.take_damage(60.0)
	hurt.weapon.spare_rounds = 0
	var kit: Supplies = Supplies.new()
	kit.kind = Supplies.Kind.FIRST_AID
	kit.position = Vector3(0.0, 0.0, -1.0)
	add_child(kit)
	hurt.use = true
	await wait(Supplies.SECONDS + 0.3)
	expect(hurt.health.health == 100.0, "%.0f health after first aid" % hurt.health.health)
	expect(hurt.usable() == null, "never runs out")
	var crate: Supplies = Supplies.new()
	crate.kind = Supplies.Kind.AMMUNITION
	crate.position = Vector3(0.0, 0.0, 1.0)
	add_child(crate)
	await wait(Supplies.SECONDS + 0.4)
	expect(hurt.weapon.spare_rounds == hurt.weapon.data.magazine_size * hurt.weapon.data.spare_magazines, "%d spare rounds" % hurt.weapon.spare_rounds)
