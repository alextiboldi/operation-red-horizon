extends TestCase
## Milestone 10: mates who see for themselves, and say so.

const HUD: PackedScene = preload("res://ui/hud.tscn")


func test_a_mate_sees_like_a_guard() -> void:
	add_floor()
	var climate: Climate = add_climate(0.0)
	var squad: Squad = add_squad(Vector3.ZERO)
	var mate: SquadMate = _only_mate(squad, false)
	mate.operator.position = Vector3.ZERO
	mate.operator.aim_at = to_global(Vector3(0.0, 1.5, -100.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -95.0))
	await wait(0.2)
	expect(mate.sees(guard), "doesn't see 95 m, with night vision and in clear weather")
	guard.position = Vector3(0.0, 0.0, -105.0)
	expect(await _sees_now(mate, guard) == false, "sees further than 100 m")
	guard.position = Vector3(-16.0, 0.0, -12.0)
	expect(await _sees_now(mate, guard), "doesn't see 53° to the side")
	guard.position = Vector3(-19.0, 0.0, -6.0)
	expect(await _sees_now(mate, guard) == false, "sees 72° to the side")
	guard.position = Vector3(0.0, 0.0, 2.0)
	expect(await _sees_now(mate, guard) == false, "sees what's right behind it")
	guard.position = Vector3(0.0, 0.0, -60.0)
	climate.fog = 0.75
	expect(await _sees_now(mate, guard) == false, "sees 60 m in thick fog")
	climate.fog = 0.0
	expect(await _sees_now(mate, guard), "doesn't see 60 m once it has lifted")
	add_hiding_place(Vector3(4.0, 1.7, 4.0), Vector3(0.0, 0.8, -30.0))
	expect(await _sees_now(mate, guard) == false, "sees through a bush")


func test_a_mate_sent_round_the_back_marks_a_patrol() -> void:
	# A long wall, so nobody sees the patrol from where the squad is.
	add_ground(Vector2(80.0, 120.0), [AABB(Vector3(-40.0, 0.0, -10.0), Vector3(58.0, 4.0, 0.5))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 6.0))
	var patrol: Array[Operator] = [add_still_guard(Vector3(-6.0, 0.0, -34.0)), add_still_guard(Vector3(-4.0, 0.0, -34.0))]
	await wait(3.0)
	expect(not patrol.any(_is_marked), "somebody sees through the wall")
	squad.give(Squad.Order.MOVE, to_global(Vector3(24.0, 0.0, -14.0)))
	await until(func() -> bool: return patrol.all(_is_marked), 20.0)
	expect(patrol.all(_is_marked), "the mates say nothing about the patrol they walk up to")
	expect(patrol.all(func(guard: Operator) -> bool: return guard.health.health == guard.health.maximum), "somebody shot first")


func test_mates_only_shoot_at_whom_they_see() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var mate: SquadMate = _only_mate(squad, true)
	# It follows, and watches the right side.
	var guard: Operator = add_still_guard(Vector3(-22.0, 0.0, 12.0))
	guard.health.damage_share = 0.0
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(6.0)
	expect(not _is_marked(guard) and mate.operator.weapon.rounds == mate.operator.weapon.data.magazine_size, "it has eyes in the back of its head")
	# Somebody else has seen that guard.
	(guard.get_node("Tag") as Taggable).is_tagged = true
	await wait(3.0)
	expect(mate.operator.weapon.rounds < mate.operator.weapon.data.magazine_size, "it doesn't turn to somebody it knows of")


func test_mates_watch_all_sides_on_the_way() -> void:
	add_ground(Vector2(120.0, 160.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	var around: Dictionary[String, Operator] = {"on the left": add_still_guard(Vector3(-45.0, 0.0, 0.0)), "on the right": add_still_guard(Vector3(45.0, 0.0, 0.0)),
			"behind": add_still_guard(Vector3(0.0, 0.0, 72.0)), "ahead": add_still_guard(Vector3(0.0, 0.0, -60.0))}
	squad.leader.move = Vector3.FORWARD * 0.6
	await until(func() -> bool: return around.values().all(_is_marked), 10.0)
	for where: String in around:
		expect(_is_marked(around[where]), "nobody sees the one " + where)


## Story 10.2.
func test_someone_behind_a_mate_is_only_known_once_they_attack() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	_make_tough(squad)
	# It watches the right side, and they come up on the left.
	var mate: SquadMate = _only_mate(squad, true)
	squad.give(Squad.Order.HOLD_FIRE)
	var route: Path3D = Path3D.new()
	route.curve = Curve3D.new()
	for point: Vector3 in [Vector3(-26.0, 0.0, 6.0), Vector3(-1.5, 0.0, 3.0)] as Array[Vector3]:
		route.curve.add_point(point)
	add_child(route)
	var pair: Array[EnemyAI] = []
	for i: int in 2:
		var guard: EnemyAI = add_guard(Vector3(-26.0 - i * 2.0, 0.0, 6.0), Vector3(0.0, 0.0, 3.0))
		guard.senses.process_mode = Node.PROCESS_MODE_DISABLED
		pair.append(guard)
	pair[0].route = route
	# Behind a wall, because it may see them while it turns.
	var bystander: Operator = add_still_guard(Vector3(6.0, 0.0, 45.0))
	add_box(Vector3(12.0, 4.0, 0.5), Vector3(6.0, 2.0, 42.0))
	await until(func() -> bool: return pair[0].global_position().distance_to(mate.operator.global_position) < 5.0, 30.0)
	expect(pair[0].global_position().distance_to(mate.operator.global_position) < 5.0, "the guard doesn't walk up to anyone")
	expect(not pair.any(func(guard: EnemyAI) -> bool: return _is_marked(guard.get_parent())), "it notices who's behind it")
	(pair[1].get_parent() as Operator).global_position = pair[0].global_position() + Vector3(-3.0, 0.0, 0.0)
	pair[0].senses.process_mode = Node.PROCESS_MODE_INHERIT
	pair[0]._engage(mate.operator)
	var shots: Array[int] = [0]
	(pair[0].get_parent() as Operator).fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	await until(func() -> bool: return shots[0] > 0, 6.0)
	await wait(0.2)
	expect(_is_marked(pair[0].get_parent()), "a shot from behind, and nobody knows from whom")
	expect(_is_marked(pair[1].get_parent()), "says nothing about the one who's with them")
	expect(not _is_marked(bystander), "knows of somebody 40 m away as well")
	await wait(0.8)
	expect(mate.sees(pair[0].get_parent()), "doesn't turn round")
	expect(mate.operator.weapon.rounds == mate.operator.weapon.data.magazine_size, "shoots although it may not")


## Story 10.3.
func test_a_call_says_who_and_where() -> void:
	add_ground(Vector2(140.0, 140.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var hud: Hud = HUD.instantiate()
	hud.player = add_player_for(squad)
	add_child(hud)
	for i: int in 2:
		add_still_guard(Vector3(-43.0 + i * 2.0, 0.0, -42.0))
	await until(func() -> bool: return not _lines_of(hud).is_empty(), 8.0)
	expect(_lines_of(hud).size() == 1 and _lines_of(hud)[0].ends_with(": two guards, north-west, 60 metres."), "says %s" % [_lines_of(hud)])


func test_a_patrol_is_one_call() -> void:
	add_ground(Vector2(140.0, 140.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var calls: Array[String] = _listen_to(squad)
	for i: int in 4:
		add_still_guard(Vector3(-3.0 + i * 2.0, 0.0, -50.0))
	await wait(9.0)
	expect(calls == (["four guards"] as Array[String]), "four who walk together are %s" % [calls])


func test_an_attack_is_called_first() -> void:
	add_ground(Vector2(140.0, 140.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	_only_mate(squad, false)
	var calls: Array[String] = _listen_to(squad)
	var kite: Operator = squad.mates[1].operator
	squad.calls.report(kite, add_still_guard(Vector3(40.0, 0.0, 0.0)), false)
	squad.calls.report(kite, add_still_guard(Vector3(-40.0, 0.0, 0.0)), false)
	squad.calls.report(kite, add_still_guard(Vector3(0.0, 0.0, 50.0)), true)
	await wait(12.0)
	expect(calls.size() == 3 and calls[0] == "contact! A guard" and calls[1] == "a guard", "calls %s" % [calls])


## Whoever plays with friends asks the room, and only what the room says is marked.
func test_a_spotter_can_ask_instead() -> void:
	add_floor()
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -40.0))
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 1.0, 0.0)
	add_child(camera)
	var spotter: Spotter = Spotter.new()
	spotter.asks = true
	var asked: Array[Taggable] = []
	var tagged: Array[Taggable] = []
	spotter.asked.connect(func(tag: Taggable) -> void: asked.append(tag))
	spotter.tagged.connect(func(tag: Taggable) -> void: tagged.append(tag))
	await wait(0.1)
	for i: int in 10:
		spotter.look(camera, 0.1, guard.is_clear, 0.1)
	expect(asked.size() == 2 and tagged.is_empty() and not _is_marked(guard), "asks %d times in a second" % asked.size())
	(guard.get_node("Tag") as Taggable).is_tagged = true
	for i: int in 10:
		spotter.look(camera, 0.1, guard.is_clear, 0.1)
	expect(asked.size() == 2 and tagged.size() == 1, "says %d times that it worked" % tagged.size())


func test_ten_guards_dont_flood_the_radio() -> void:
	add_ground(Vector2(200.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	_only_mate(squad, false)
	var hud: Hud = HUD.instantiate()
	hud.player = add_player_for(squad)
	add_child(hud)
	var calls: Array[String] = _listen_to(squad)
	var most: int = 0
	for i: int in 10:
		squad.calls.report(squad.mates[i % 3].operator, add_still_guard(Vector3(-90.0 + i * 20.0, 0.0, -20.0)), false)
		for step: int in 10:
			await wait(0.1)
			most = maxi(most, _lines_of(hud).size())
	expect(calls.size() in [2, 3], "ten guards in ten seconds are %d calls" % calls.size())
	expect(most <= 2, "%d lines at once" % most)


func test_a_call_counts_everyone_by_what_they_are() -> void:
	expect(RadioCalls.words_for([Taggable.Kind.GUARD]) == "a guard", RadioCalls.words_for([Taggable.Kind.GUARD]))
	var mixed: Array[Taggable.Kind] = [Taggable.Kind.SNIPER, Taggable.Kind.GUARD, Taggable.Kind.OFFICER, Taggable.Kind.GUARD]
	expect(RadioCalls.words_for(mixed) == "two guards, a sniper and an officer", RadioCalls.words_for(mixed))


## Story 10.4. Until mates take a stance on order, this has to do it for them.
func test_a_mate_you_sent_is_judged_by_what_it_does_itself() -> void:
	add_ground(Vector2(80.0, 120.0))
	add_climate(0.0)
	add_lamp(Vector3(0.0, 3.0, -10.0))
	add_hiding_place(Vector3(5.0, 0.8, 5.0), Vector3(0.0, 0.3, -10.0), false)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 40.0))
	var mate: SquadMate = _only_mate(squad, true)
	squad.give(Squad.Order.HOLD_FIRE)
	squad.leader.take_stance(Operator.Stance.CROUCH)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, -10.0)))
	await until(func() -> bool: return mate.operator.global_position.distance_to(to_global(Vector3(1.0, 0.0, -10.0))) < 2.0 and mate.path.is_there(), 40.0)
	expect(mate.path.is_there(), "never gets there")
	mate.process_mode = Node.PROCESS_MODE_DISABLED
	mate.operator.take_stance(Operator.Stance.PRONE)
	await wait(2.0)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, 0.0))
	await wait(6.0)
	expect(guard.state == EnemyAI.State.PATROL and guard.senses.noticed.get(mate.operator, 0.0) < 0.2, "lying still in tall grass, it's noticed from 20 m: %.2f" % guard.senses.noticed.get(mate.operator, 0.0))
	mate.operator.take_stance(Operator.Stance.STAND)
	await wait(6.0)
	expect(guard.state != EnemyAI.State.PATROL, "nobody notices someone standing in lamplight, 20 m away")


func _make_tough(squad: Squad) -> void:
	for one: Operator in squad.everyone():
		one.health.damage_share = 0.0


## What gets called over the radio from now on, without from where.
func _listen_to(squad: Squad) -> Array[String]:
	var calls: Array[String] = []
	squad.called.connect(func(_who: Operator, what: String, _at: Vector3) -> void: calls.append(what))
	return calls


func _lines_of(hud: Hud) -> Array[String]:
	var lines: Array[String] = []
	for label: Label in hud.radio.get_children():
		if not label.is_queued_for_deletion():
			lines.append(label.text)
	return lines


func _is_marked(guard: Operator) -> bool:
	return (guard.get_node("Tag") as Taggable).is_tagged


## Everybody else stops thinking, and so does this one unless it `thinks`.
func _only_mate(squad: Squad, thinks: bool) -> SquadMate:
	for mate: SquadMate in squad.mates:
		if mate != squad.mates[0] or not thinks:
			mate.process_mode = Node.PROCESS_MODE_DISABLED
			mate.gunner.process_mode = Node.PROCESS_MODE_DISABLED
	return squad.mates[0]


func _sees_now(mate: SquadMate, guard: Operator) -> bool:
	await wait(0.1)
	return mate.sees(guard)
