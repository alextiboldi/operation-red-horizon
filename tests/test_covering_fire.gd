extends TestCase
## Story 14.5: rounds that pass close keep guards' heads down, so the others can move.

## As high as somebody who crouches behind it.
const LOW_WALL: AABB = AABB(Vector3(-3.0, 0.0, -20.0), Vector3(6.0, 1.25, 0.3))


## As it says there: behind a wall it stays down while Ash fires, and looks up 3 s after.
func test_a_guard_stays_down_while_ash_fires() -> void:
	add_ground(Vector2(60.0, 90.0), [LOW_WALL] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(12.0, 0.0, 25.0))
	var ash: SquadMate = squad.minds[1]
	ash.operator.put_at(to_global(Vector3(0.0, 0.0, 20.0)), global_position)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -20.8), Vector3(0.0, 0.0, 20.0))
	var operator: Operator = guard.get_parent()
	# Or it goes and looks for whoever makes that noise. A lucky round would end this early, too.
	guard.holds_post = true
	operator.health.damage_share = 0.0
	var shots: Array[float] = []
	operator.fired.connect(func(_kick: Vector2) -> void: shots.append(0.0))
	await wait(0.3)
	var mark: Taggable = operator.get_node("Tag")
	mark.is_tagged = true
	ash.is_resting = false
	squad.give(Squad.Order.OPEN_FIRE, mark.target(), ash)
	expect(ash.covers == mark and ash.fire == Squad.Fire.OPEN, "doesn't take it for the mark")
	await until(func() -> bool: return operator.stance == Operator.Stance.CROUCH, 6.0)
	await wait(0.5)
	expect(operator.stance == Operator.Stance.CROUCH and ash.doing() == "Covering", "the guard doesn't duck, and Ash is %s" % ash.doing())
	# Someone else crosses the open ground meanwhile.
	squad.leader.put_at(to_global(Vector3(14.0, 0.0, 6.0)), global_position)
	shots.clear()
	var looked_up: int = 0
	for i: int in 50:
		await wait(0.1)
		looked_up += int(operator.stance != Operator.Stance.CROUCH)
	expect(looked_up == 0 and shots.is_empty(), "it looks up %d times of 50 and shoots %d times" % [looked_up, shots.size()])
	squad.give(Squad.Order.HOLD_FIRE, Vector3.INF, ash)
	ash.is_resting = true
	var seconds: float = 0.0
	while seconds < 6.0 and operator.stance == Operator.Stance.CROUCH:
		await wait(0.1)
		seconds += 0.1
	expect(seconds > 2.0 and seconds < 4.5, "it looks up after %.1f s" % seconds)


## Even a silent one, and even somebody who has no idea that anyone is there.
func test_a_near_miss_doesnt_go_unnoticed() -> void:
	add_ground(Vector2(60.0, 90.0), [AABB(Vector3(10.0, 0.0, 24.0), Vector3(12.0, 3.0, 0.3))] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(16.0, 0.0, 30.0))
	squad.leader.put_at(to_global(Vector3(0.0, 0.0, 25.0)), global_position)
	var guards: Array[EnemyAI] = [add_guard(Vector3(1.0, 0.0, -20.0), Vector3(1.0, 0.0, -60.0)), add_guard(Vector3(-4.0, 0.0, -20.0), Vector3(-4.0, 0.0, -60.0))]
	await wait(0.3)
	# Between the two of them, 1 m from one and 4 m from the other.
	squad.leader.aim_at = to_global(Vector3(0.0, 1.6, -20.0))
	squad.leader.aiming = true
	await wait(1.0)
	squad.leader.trigger = true
	await wait(0.05)
	squad.leader.trigger = false
	squad.leader.put_at(to_global(Vector3(14.0, 0.0, 28.0)), global_position)
	await wait(0.6)
	expect(guards[0].state == EnemyAI.State.SEARCHING and (guards[0].get_parent() as Operator).stance == Operator.Stance.CROUCH, "the one next to it is in state %d" % guards[0].state)
	expect(guards[1].state == EnemyAI.State.PATROL, "the one further away is in state %d" % guards[1].state)
	await wait(3.5)
	expect((guards[0].get_parent() as Operator).stance == Operator.Stance.STAND, "it never gets up again")


## What the player looks at decides, whether they see it or only its mark.
func test_open_fire_at_a_mark_is_about_that_mark() -> void:
	add_ground(Vector2(60.0, 90.0), [AABB(Vector3(-3.0, 0.0, -20.0), Vector3(6.0, 3.0, 0.3))] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 10.0))
	var player: PlayerController = add_player_for(squad)
	player.set_process(true)
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -23.0))
	var ash: SquadMate = squad.minds[1]
	ash.is_resting = false
	await wait(0.3)
	player.look(0.0, 0.0)
	await wait(0.2)
	expect(player.mark_there() == null, "gives away somebody whom nobody has marked")
	(guard.get_node("Tag") as Taggable).is_tagged = true
	expect(player.mark_there() == guard.get_node("Tag"), "misses the mark in the middle of the view")
	expect(WheelView.title_of(Squad.Order.OPEN_FIRE, null, player.mark_there()) == "Pin them down", "the wheel doesn't say what that would be")
	var lines: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: lines.append(who.call_sign + ": " + line))
	player.wheel.open()
	player.wheel.pick(0)
	player.wheel.chosen.emit(Squad.Order.OPEN_FIRE)
	player.wheel.close()
	expect(ash.covers == guard.get_node("Tag"), "Ash wasn't told where")
	# A wall that's 3 m high and 3 m in front of them: no round gets close.
	await wait(6.0)
	expect(ash.covers == null and lines == (["Ash: No line of fire from here."] as Array[String]), "with a wall in between, they say %s" % [lines])
	player.look(PI / 2.0, 0.0)
	await wait(0.2)
	player.wheel.chosen.emit(Squad.Order.OPEN_FIRE)
	expect(player.mark_there() == null and ash.covers == null and ash.fire == Squad.Fire.OPEN, "without a mark it's about one all the same")


## The other half of what it's good for. Fuel burns, and then there's nothing left to shoot at.
func test_they_shoot_at_fuel_until_its_gone() -> void:
	add_ground(Vector2(60.0, 90.0))
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 25.0))
	var fuel: Sabotage = Sabotage.new()
	fuel.position = Vector3(0.0, 0.0, -20.0)
	add_child(fuel)
	await wait(0.3)
	var mark: Taggable = fuel.find_children("*", "Taggable", true, false)[0]
	mark.is_tagged = true
	var ash: SquadMate = squad.minds[1]
	ash.is_resting = false
	squad.give(Squad.Order.OPEN_FIRE, mark.target(), ash)
	await until(func() -> bool: return fuel.state == Objective.State.DONE, 15.0)
	expect(fuel.state == Objective.State.DONE, "it still stands, and Ash is %s" % ash.doing())
	await wait(1.0)
	expect(ash.covers == null and not ash.operator.trigger and ash.doing() == "Holding", "Ash is %s" % ash.doing())


## What they can hide behind is often a few steps from where they were sent. They used to walk there and back all the time.
func test_cover_a_few_steps_away_will_do() -> void:
	add_ground(Vector2(60.0, 90.0), [LOW_WALL, AABB(Vector3(2.0, 0.0, 17.5), Vector3(2.5, 1.25, 0.3))] as Array[AABB])
	var ash: SquadMate = _add_puppets(Vector3(-14.0, 0.0, 30.0)).minds[1]
	var mark: Taggable = _add_a_mark(Vector3(0.0, 0.0, -21.5))
	(mark.get_parent() as Operator).take_stance(Operator.Stance.CROUCH)
	ash.operator.put_at(to_global(Vector3(0.0, 0.0, 18.4)), global_position)
	await wait(0.3)
	ash.is_resting = false
	ash.squad.give(Squad.Order.STAY, Vector3.INF, ash)
	ash.squad.give(Squad.Order.OPEN_FIRE, mark.target(), ash)
	await wait(5.0)
	var walked: float = 0.0
	var was: Vector3 = ash.operator.global_position
	for i: int in 150:
		await wait(0.1)
		walked += ash.operator.global_position.distance_to(was)
		was = ash.operator.global_position
	expect(was.distance_to(ash.post.at) > SquadMate.AWAY_M and walked < 1.0, "Ash is at %s, and has walked %.1f m in 15 s" % [to_local(was), walked])
	expect(ash.covers == mark and ash.doing() == "Covering", "and is %s" % ash.doing())


## The same goes for any fight. While somebody ducks, they don't see whom they fight, and that used to send them back as well.
func test_whoever_ducks_stays_behind_their_cover() -> void:
	add_ground(Vector2(80.0, 110.0), [AABB(Vector3(-13.0, 0.0, 17.5), Vector3(2.5, 1.25, 0.3)), AABB(Vector3(11.0, 0.0, 17.5), Vector3(2.5, 1.25, 0.3))] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 45.0))
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, 20.0))
	guard.holds_post = true
	(guard.get_parent() as Operator).health.damage_share = 0.0
	(guard.get_node("../Tag") as Taggable).is_tagged = true
	var two: Array[SquadMate] = [squad.minds[1], squad.minds[2]]
	for i: int in 2:
		two[i].operator.put_at(to_global(Vector3(-15.0 + 24.0 * i, 0.0, 18.4)), global_position)
	squad.leader.put_at(to_global(Vector3(8.0, 0.0, 20.0)), global_position)
	squad.start_over()
	await wait(0.3)
	for mind: SquadMate in two:
		mind.is_resting = false
		mind.fire = Squad.Fire.OPEN
	# One was told to stay there, and the other follows the leader.
	squad.give(Squad.Order.STAY, Vector3.INF, two[0])
	await until(func() -> bool: return two.all(func(mind: SquadMate) -> bool: return mind.gunner.target != null), 5.0)
	await wait(4.0)
	var walked: Array[float] = [0.0, 0.0]
	var was: Array[Vector3] = [two[0].operator.global_position, two[1].operator.global_position]
	for i: int in 150:
		await wait(0.1)
		for k: int in 2:
			walked[k] += two[k].operator.global_position.distance_to(was[k])
			was[k] = two[k].operator.global_position
	expect(walked.max() < 1.0, "they've walked %s m in 15 s, and are at %s" % [walked, was.map(func(at: Vector3) -> Vector3: return to_local(at))])


## With more to do after that, they go on once there's nothing left to shoot at.
func test_the_next_step_waits_until_its_done() -> void:
	add_ground(Vector2(60.0, 90.0))
	var ash: SquadMate = _add_puppets(Vector3(-14.0, 0.0, 30.0)).minds[1]
	var mark: Taggable = _add_a_mark(Vector3(0.0, 0.0, -20.0))
	ash.operator.put_at(to_global(Vector3(0.0, 0.0, 26.0)), global_position)
	await wait(0.3)
	ash.is_resting = false
	ash.carry_out([Step.new(to_global(Vector3(0.0, 0.0, 18.0)), Operator.Stance.STAND, Vector3.FORWARD), Step.new(to_global(Vector3(12.0, 0.0, 18.0)), Operator.Stance.STAND, Vector3.FORWARD)] as Array[Step])
	ash.squad.give(Squad.Order.OPEN_FIRE, mark.target(), ash)
	await wait(8.0)
	expect(ash.covers == mark and to_local(ash.operator.global_position).distance_to(Vector3(0.0, 0.0, 18.0)) < SquadMate.SHORT_LEASH_M, "Ash is %s at %s" % [ash.doing(), to_local(ash.operator.global_position)])
	(mark.get_parent() as Operator).health.take_damage(INF)
	await until(func() -> bool: return to_local(ash.operator.global_position).distance_to(Vector3(12.0, 0.0, 18.0)) < 2.0, 12.0)
	expect(to_local(ash.operator.global_position).distance_to(Vector3(12.0, 0.0, 18.0)) < 2.0, "and never gets to the next one")


func test_whoever_was_told_to_lie_down_covers_from_there() -> void:
	add_ground(Vector2(60.0, 90.0), [LOW_WALL] as Array[AABB])
	var ash: SquadMate = _add_puppets(Vector3(-14.0, 0.0, 30.0)).minds[1]
	var mark: Taggable = _add_a_mark(Vector3(0.0, 0.0, -21.5))
	(mark.get_parent() as Operator).take_stance(Operator.Stance.CROUCH)
	ash.operator.put_at(to_global(Vector3(0.0, 0.0, 18.0)), global_position)
	ash.operator.take_stance(Operator.Stance.PRONE)
	await wait(0.6)
	ash.is_resting = false
	ash.squad.give(Squad.Order.STAY, Vector3.INF, ash)
	var shots: Array[float] = []
	ash.operator.fired.connect(func(_kick: Vector2) -> void: shots.append(0.0))
	ash.squad.give(Squad.Order.OPEN_FIRE, mark.target(), ash)
	var got_up: int = 0
	for i: int in 60:
		await wait(0.1)
		got_up += int(ash.operator.stance != Operator.Stance.PRONE)
	expect(got_up == 0 and shots.size() > 5, "Ash gets up %d times of 60, and fires %d rounds" % [got_up, shots.size()])


func test_other_orders_end_it() -> void:
	add_ground(Vector2(60.0, 90.0), [LOW_WALL] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 20.0))
	var ash: SquadMate = squad.minds[1]
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -20.8))
	(guard.get_node("Tag") as Taggable).is_tagged = true
	guard.stance = Operator.Stance.CROUCH
	await wait(0.3)
	ash.is_resting = false
	for order: Squad.Order in [Squad.Order.STAY, Squad.Order.HOLD_FIRE, Squad.Order.MOVE, Squad.Order.REGROUP, Squad.Order.OPEN_FIRE] as Array[Squad.Order]:
		squad.give(Squad.Order.OPEN_FIRE, guard.middle(), ash)
		expect(ash.covers != null, "doesn't start again")
		squad.give(order, to_global(Vector3(3.0, 0.0, 20.0)) if order == Squad.Order.MOVE else Vector3.INF, ash)
		expect(ash.covers == null, "%s doesn't end it" % Squad.Order.find_key(order))


## Somebody who doesn't mind being shot at, and whom everybody knows of.
func _add_a_mark(at: Vector3) -> Taggable:
	var guard: Operator = add_still_guard(at)
	guard.health.damage_share = 0.0
	(guard.get_node("Tag") as Taggable).is_tagged = true
	return guard.get_node("Tag")


## Four who only do what the test says.
func _add_puppets(at: Vector3) -> Squad:
	var squad: Squad = add_squad(at)
	for mind: SquadMate in squad.minds:
		mind.is_resting = true
		mind.operator.health.damage_share = 0.0
	return squad
