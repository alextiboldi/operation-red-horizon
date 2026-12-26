extends TestCase
## Stories 4.3 to 4.6: three squadmates who follow, fight, help and shoot together.

const HUD: PackedScene = preload("res://ui/hud.tscn")

var _lines: Array[String] = []


func test_mates_follow_and_match_the_stance() -> void:
	# A wall across the way, with a door in it.
	add_ground(Vector2(60.0, 120.0), [AABB(Vector3(-30.0, 0.0, -20.0), Vector3(28.0, 3.0, 0.5)),
		AABB(Vector3(-0.6, 0.0, -20.0), Vector3(30.6, 3.0, 0.5))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(-1.3, 0.0, 0.0))
	var leader: Operator = squad.leader
	await wait(1.0)
	leader.move = Vector3(0.0, 0.0, -1.0)
	await wait(11.0)
	leader.move = Vector3.ZERO
	leader.take_stance(Operator.Stance.CROUCH)
	# The last few metres take a while when everyone crouches.
	await wait(6.5)
	expect(leader.position.z < -35.0, "the leader got stuck at %s" % leader.position)
	for mate: SquadMate in squad.mates:
		var body: Operator = mate.operator
		expect(_flat(body, leader) < 7.0, "%s is %.0f m behind" % [body.call_sign, _flat(body, leader)])
		expect(body.stance == Operator.Stance.CROUCH, "%s doesn't crouch" % body.call_sign)
		expect(body.velocity.length() < 0.2, "%s doesn't settle down" % body.call_sign)
		for other: SquadMate in squad.mates:
			expect(other == mate or _flat(other.operator, body) > 1.0, "two mates stand in the same spot")
	leader.take_stance(Operator.Stance.PRONE)
	await wait(2.5)
	for mate: SquadMate in squad.mates:
		expect(mate.operator.stance == Operator.Stance.PRONE, "%s doesn't lie down" % mate.operator.call_sign)


func test_mates_go_where_they_are_told_and_come_back() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	await wait(0.5)
	squad.give(Squad.Order.MOVE, to_global(Vector3(20.0, 0.0, -20.0)))
	await wait(9.0)
	for mate: SquadMate in squad.mates:
		expect(mate.operator.position.distance_to(Vector3(20.0, 0.0, -20.0)) < 4.0, "%s didn't go" % mate.operator.call_sign)
	squad.leader.position = Vector3(-10.0, 0.0, 10.0)
	await wait(3.0)
	for mate: SquadMate in squad.mates:
		expect(mate.operator.position.distance_to(Vector3(20.0, 0.0, -20.0)) < 4.0, "%s didn't stay" % mate.operator.call_sign)
	squad.give(Squad.Order.REGROUP)
	await wait(12.0)
	for mate: SquadMate in squad.mates:
		expect(_flat(mate.operator, squad.leader) < 7.0, "%s didn't come back" % mate.operator.call_sign)


func test_mates_only_fire_when_they_may() -> void:
	add_ground(Vector2(60.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, 50.0)).get_parent()
	guard.health.maximum = 100000.0
	guard.health.health = 100000.0
	squad.give(Squad.Order.HOLD_FIRE)
	await wait(6.0)
	expect((guard.get_node("EnemyAI") as EnemyAI).state == EnemyAI.State.COMBAT, "the guard doesn't fight, so this proves nothing")
	expect(guard.health.health == 100000.0, "someone fired on hold")
	for mate: SquadMate in squad.mates:
		expect(mate.operator.weapon.rounds == mate.operator.weapon.data.magazine_size, "%s fired on hold" % mate.operator.call_sign)
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(4.0)
	expect(guard.health.health < 100000.0, "nobody fires when told to")


func test_mates_wait_until_a_fight_breaks_out() -> void:
	add_ground(Vector2(60.0, 120.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -90.0))
	await wait(3.0)
	expect(guard.state == EnemyAI.State.PATROL and guard.is_standing(), "they shot someone who hadn't seen them")
	guard.hear_of(squad.leader.global_position)
	await wait(12.0)
	expect(not guard.is_standing(), "they don't fight back")


func test_mates_shoot_on_the_move() -> void:
	add_ground(Vector2(100.0, 100.0))
	var squad: Squad = add_squad(Vector3(20.0, 0.0, 40.0))
	var target: Operator = add_senses(Vector3(-20.0, 0.0, 0.0)).get_parent()
	target.health.maximum = 100000.0
	target.health.health = 100000.0
	var on_the_move: Array[int] = [0]
	for mate: SquadMate in squad.mates:
		mate.operator.weapon.fired.connect(func(_kick: Vector2) -> void: on_the_move[0] += int(mate.operator.velocity.length() > 1.5))
	squad.give(Squad.Order.OPEN_FIRE)
	squad.leader.move = Vector3.FORWARD
	await wait(15.0)
	expect(on_the_move[0] > 25, "%d rounds in 15 seconds" % on_the_move[0])


func test_mates_stay_with_a_target() -> void:
	add_ground(Vector2(100.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	# Two that take turns being the closest.
	var pair: Array[Operator] = [add_senses(Vector3(-6.0, 0.0, -18.0)).get_parent(), add_senses(Vector3(6.0, 0.0, -22.0)).get_parent()]
	for one: Operator in pair:
		one.health.maximum = 100000.0
		one.health.health = 100000.0
	for other: SquadMate in squad.mates.slice(1):
		other.process_mode = Node.PROCESS_MODE_DISABLED
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(0.5)
	var switches: int = 0
	var last: Operator = squad.mates[0].gunner.target
	for step: int in 60:
		for i: int in 2:
			pair[i].move = Vector3.FORWARD if (step / 10 + i) % 2 == 0 else Vector3.BACK
		await wait(0.1)
		var now: Operator = squad.mates[0].gunner.target
		switches += int(now != last)
		last = now
	expect(last != null and switches <= 1, "changed its mind %d times in 6 seconds" % switches)


func test_a_mate_who_cant_get_through_turns_up_anyway() -> void:
	# Shut in by four walls.
	add_ground(Vector2(60.0, 140.0), [AABB(Vector3(-4.0, 0.0, 47.0), Vector3(8.0, 3.0, 0.4)), AABB(Vector3(-4.0, 0.0, 54.6), Vector3(8.0, 3.0, 0.4)),
			AABB(Vector3(-4.0, 0.0, 47.0), Vector3(0.4, 3.0, 8.0)), AABB(Vector3(3.6, 0.0, 47.0), Vector3(0.4, 3.0, 8.0))])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 50.0))
	await wait(0.3)
	squad.leader.global_position = to_global(Vector3(0.0, 0.1, -20.0))
	await wait(SquadMate.LOST_SECONDS - 4.0)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.operator.position.z + squad.position.z > 40.0), "gives up too soon")
	await wait(10.0)
	for mate: SquadMate in squad.mates:
		expect(mate.operator.global_position.distance_to(squad.leader.global_position) < 15.0, "%s is still %.0f m away" % [mate.operator.call_sign, mate.operator.global_position.distance_to(squad.leader.global_position)])


func test_mates_dont_waste_rounds_on_a_vest_that_stops_them() -> void:
	add_ground(Vector2(100.0, 100.0))
	var squad: Squad = add_equal_squad(Vector3(0.0, 0.0, 20.0))
	var heavy: Operator = add_senses(Vector3(0.0, 0.0, -5.0)).get_parent()
	heavy.health.maximum = 100000.0
	heavy.health.health = 100000.0
	squad.give(Squad.Order.OPEN_FIRE)
	for vest: int in [2, 4] as Array[int]:
		heavy.health.armour = vest
		await wait(1.0)
		var aims_at_head: bool = squad.mates[0].gunner.gaze.distance_to(heavy.body.head()) < 0.25
		expect(aims_at_head == (vest == 4), "a vest of class %d, and it aims at the %s" % [vest, "head" if aims_at_head else "vest"])


func test_mates_help_whoever_goes_down() -> void:
	add_ground(Vector2(60.0, 60.0), [AABB(Vector3(-5.0, 0.0, -3.0), Vector3(10.0, 3.0, 0.5))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 0.0))
	await wait(0.5)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, 12.0)))
	await wait(5.0)
	squad.leader.position = Vector3(0.0, 0.0, -6.0)
	var hit: WeaponData = WeaponData.new()
	hit.damage = 1000.0
	hit.penetration = 9
	squad.leader.health.take_hit(hit, Hitbox.Zone.HEAD)
	squad.mates[0].operator.health.take_hit(hit, Hitbox.Zone.HEAD)
	await wait(24.0)
	expect(squad.leader.health.state == HealthComponent.State.UP, "nobody helped the leader")
	expect(squad.mates[0].operator.health.state == HealthComponent.State.UP, "nobody helped a mate")


## Whoever kneels down in front of a guard is the next one on the ground.
func test_mates_deal_with_a_guard_before_they_help() -> void:
	add_ground(Vector2(60.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 50.0)).get_parent()
	guard.health.health = 100000.0
	squad.give(Squad.Order.OPEN_FIRE)
	squad.leader.position.z = -10.0
	squad.leader.health.take_damage(1000000.0)
	var helped: int = 0
	for i: int in 60:
		await wait(0.1)
		helped += int(squad.mates.any(func(mate: SquadMate) -> bool: return mate.doing() == "Helping"))
	expect(helped == 0, "somebody helped for %.1f of 6 seconds, with a guard right there" % (helped / 10.0))
	guard.health.health = 1.0
	await wait(14.0)
	expect(guard.health.state != HealthComponent.State.UP, "nobody shot the guard")
	expect(squad.leader.health.state == HealthComponent.State.UP, "nobody helped the leader afterwards")


func test_mates_take_the_risk_before_someone_dies() -> void:
	add_ground(Vector2(60.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 50.0)).get_parent()
	guard.health.health = 100000.0
	squad.give(Squad.Order.OPEN_FIRE)
	squad.leader.position.z = -10.0
	squad.leader.health.take_damage(1000000.0)
	squad.leader.health.bleed_out_left = SquadMate.LAST_CHANCE_SECONDS + 4.0
	await wait(SquadMate.LAST_CHANCE_SECONDS + 3.0)
	expect(squad.leader.health.state == HealthComponent.State.UP, "they let the leader die")


func test_mates_keep_up_with_an_attack() -> void:
	# Someone is close by the whole time, but behind a wall.
	add_ground(Vector2(80.0, 120.0), [AABB(Vector3(12.0, 0.0, -40.0), Vector3(0.5, 3.0, 80.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	add_senses(Vector3(20.0, 0.0, 0.0))
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(0.5)
	squad.leader.move = Vector3.FORWARD
	await wait(12.0)
	for mate: SquadMate in squad.mates:
		expect(_flat(mate.operator, squad.leader) < 12.0, "%s is %.0f m behind" % [mate.operator.call_sign, _flat(mate.operator, squad.leader)])


func test_mates_get_clear_of_a_charge_by_themselves() -> void:
	# A wall right behind them, so the shortest way out isn't straight away from it.
	add_ground(Vector2(80.0, 80.0), [AABB(Vector3(-14.0, 0.0, 6.0), Vector3(28.0, 3.0, 0.5))] as Array[AABB])
	var squad: Squad = add_squad(Vector3.ZERO)
	await wait(1.0)
	var charge: Charge = Charge.new()
	charge.position = Vector3(0.0, 1.0, -2.0)
	charge.clear_m = 11.0
	# Nobody should get hurt here, not even the leader, who has no intention of leaving.
	charge.damage = 0.0
	add_child(charge)
	await wait(Charge.SECONDS - 0.2)
	for mate: SquadMate in squad.mates:
		expect(mate.operator.position.distance_to(charge.position) > 11.0, "%s is still only %.1f m away" % [mate.operator.call_sign, mate.operator.position.distance_to(charge.position)])
	await wait(6.0)
	for mate: SquadMate in squad.mates:
		expect(_flat(mate.operator, squad.leader) < 7.0, "%s doesn't come back" % mate.operator.call_sign)


func test_a_following_mate_is_only_seen_from_close_by() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	squad.leader.take_stance(Operator.Stance.CROUCH)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -90.0))
	await wait(1.5)
	var mate: Operator = squad.mates[0].operator
	expect(mate.stance == Operator.Stance.CROUCH, "the mate doesn't crouch")
	expect(guard.senses.sight_m * mate.exposure.value < 9.0, "it's seen from %.0f m" % (guard.senses.sight_m * mate.exposure.value))
	expect(guard.senses.sight_m * squad.leader.exposure.value > 30.0, "the leader is only seen from %.0f m" % (guard.senses.sight_m * squad.leader.exposure.value))


func test_mates_dont_give_a_hidden_leader_away() -> void:
	add_ground(Vector2(80.0, 80.0))
	add_hiding_place(Vector3(3.0, 0.6, 3.0), Vector3(0.0, 0.3, 0.0), false)
	var squad: Squad = add_squad(Vector3.ZERO)
	squad.leader.take_stance(Operator.Stance.PRONE)
	await wait(4.0)
	var route: Path3D = Path3D.new()
	route.curve = Curve3D.new()
	route.curve.add_point(Vector3(-25.0, 0.0, -8.0))
	route.curve.add_point(Vector3(25.0, 0.0, -8.0))
	add_child(route)
	var guard: EnemyAI = add_guard(Vector3(-24.0, 0.0, -8.0), Vector3(30.0, 0.0, -8.0))
	guard.route = route
	for i: int in 60:
		await wait(0.5)
		if guard.state != EnemyAI.State.PATROL:
			break
	expect(guard.state == EnemyAI.State.PATROL, "a patrol 8 m away became %s" % EnemyAI.State.find_key(guard.state))


func test_three_guards_drop_together() -> void:
	# Three guards who can't see each other, one more who would hear a shot, and an alarm.
	add_ground(Vector2(100.0, 120.0), [AABB(Vector3(-8.0, 0.0, -45.0), Vector3(0.5, 3.0, 20.0)),
		AABB(Vector3(8.0, 0.0, -45.0), Vector3(0.5, 3.0, 20.0)), AABB(Vector3(-20.0, 0.0, -50.0), Vector3(40.0, 3.0, 0.5))] as Array[AABB])
	var squad: Squad = add_equal_squad(Vector3(0.0, 0.0, 15.0))
	_listen_to(squad)
	squad.leader.take_stance(Operator.Stance.CROUCH)
	var garrison: Garrison = Garrison.new()
	add_child(garrison)
	var guards: Array[EnemyAI] = []
	for x: float in [-15.0, 0.0, 15.0] as Array[float]:
		guards.append(add_guard(Vector3(x, 0.0, -32.0), Vector3(x, 0.0, -90.0), garrison))
	var witness: EnemyAI = add_guard(Vector3(0.0, 0.0, -56.0), Vector3(0.0, 0.0, -100.0), garrison)
	await wait(1.5)
	for guard: EnemyAI in guards:
		squad.sync.mark(guard.get_parent())
	expect(squad.sync.shots.size() == 3, "marked %d of 3" % squad.sync.shots.size())
	await _until(func() -> bool: return squad.sync.is_ready(), 12.0)
	expect(squad.sync.is_ready(), "not everyone is locked: %s" % squad.sync.describe())
	expect(guards.all(func(guard: EnemyAI) -> bool: return guard.is_standing()), "someone shot early")
	expect(_lines.any(func(line: String) -> bool: return "Locked" in line), "nobody reports Locked: %s" % [_lines])
	squad.give(Squad.Order.SYNC_SHOT)
	var fell: PackedFloat32Array = []
	for tick: int in 60:
		await get_tree().physics_frame
		while fell.size() < guards.filter(func(guard: EnemyAI) -> bool: return not guard.is_standing()).size():
			fell.append(tick / 60.0)
	expect(fell.size() == 3, "%d of 3 fell" % fell.size())
	expect(fell.is_empty() or fell[-1] - fell[0] < 0.2, "they fell %.2f s apart" % (fell[-1] - fell[0] if fell else 0.0))
	await wait(3.0)
	expect(witness.state == EnemyAI.State.PATROL, "the fourth guard is %s" % EnemyAI.State.find_key(witness.state))


## Nobody shoots past a friend's ear, so with the leader in the line of fire a mate needs another place.
func test_a_mate_steps_out_from_behind_the_leader_for_a_shot() -> void:
	add_ground(Vector2(60.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	squad.leader.take_stance(Operator.Stance.CROUCH)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -90.0))
	for mate: SquadMate in squad.mates:
		mate.operator.position = Vector3(0.0, 0.0, 2.0 + mate.operator.get_index())
	await get_tree().physics_frame
	squad.sync.mark(guard.get_parent())
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	expect(squad.sync.is_ready(), "after 8 s it's still %s" % squad.sync.describe())


func test_mates_shoot_over_someone_on_the_ground() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var mate: SquadMate = squad.mates[0]
	for one: SquadMate in squad.mates:
		one.process_mode = Node.PROCESS_MODE_DISABLED
	squad.mates[1].operator.position = Vector3(20.0, 0.0, 0.0)
	squad.mates[2].operator.position = Vector3(-20.0, 0.0, 0.0)
	mate.operator.position = Vector3(0.0, 0.0, 3.0)
	await wait(0.5)
	var eye: Vector3 = mate.operator.sight().origin
	var guard: Vector3 = to_global(Vector3(0.0, 1.2, -20.0))
	expect(not mate.gunner.is_free_of_friends(eye, guard), "would shoot the leader in the back")
	squad.leader.health.take_damage(1000.0)
	await wait(1.5)
	expect(mate.gunner.is_free_of_friends(eye, guard), "doesn't dare to shoot over somebody who lies there")


## The same in an ordinary fight, where nobody has marked anything.
func test_a_mate_steps_out_from_behind_the_leader_in_a_fight() -> void:
	add_ground(Vector2(60.0, 120.0))
	var squad: Squad = add_equal_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -45.0), Vector3(0.0, 0.0, -90.0))
	(guard.get_parent() as Operator).health.damage_share = 0.0
	var rounds: Dictionary[SquadMate, int] = {}
	for mate: SquadMate in squad.mates:
		mate.operator.position = Vector3(0.0, 0.0, 2.0 + mate.operator.get_index())
		rounds[mate] = 0
		mate.operator.fired.connect(func(_kick: Vector2) -> void: rounds[mate] += 1)
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(12.0)
	expect(rounds.values().min() > 5, "they stand in each other's way, and fire %s rounds in 12 s" % [rounds.values()])


func test_the_first_shot_sets_off_the_others() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	var guards: Array[Operator] = []
	for x: float in [-8.0, 0.0] as Array[float]:
		guards.append(add_guard(Vector3(x, 0.0, -25.0), Vector3(x, 0.0, -90.0)).get_parent())
	await wait(0.5)
	squad.sync.mark(guards[0])
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	squad.leader.aim_at = guards[1].body.head()
	squad.leader.trigger = true
	await wait(0.6)
	squad.leader.trigger = false
	expect(guards[0].health.state != HealthComponent.State.UP, "the mate didn't fire along")
	expect(squad.sync.shots.is_empty(), "the marks stay after the shot")


## Whoever was ready gets something else to do, and the order to fire comes right after that.
func test_a_shot_is_gone_with_whoever_had_it() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -25.0))
	await wait(0.5)
	squad.sync.mark(guard)
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	expect(squad.sync.is_ready(), "nobody is ready after 8 s")
	squad.give(Squad.Order.MOVE, to_global(Vector3(10.0, 0.0, 20.0)), squad.sync.shots[0].mate)
	expect(not squad.sync.is_ready(), "ready, with nobody who has the shot")
	squad.give(Squad.Order.SYNC_SHOT)
	await wait(0.3)
	expect(squad.sync.shots.size() == 1 and guard.health.state == HealthComponent.State.UP, "forgets a mark that nobody shot at")


## Two people, two mates and three marked guards. Whoever holds their sights on one takes it off the computer's hands.
func test_a_mixed_team_drops_three_guards_together() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_equal_squad(Vector3(0.0, 0.0, 10.0))
	var person: Operator = squad.mates[0].operator
	squad.mates[0].is_resting = true
	person.position = Vector3(6.0, 0.0, 0.0)
	_listen_to(squad)
	var guards: Array[Operator] = []
	var fell_at: Array[float] = []
	var alarmed: Array[bool] = [false]
	for x: float in [-9.0, 0.0, 9.0] as Array[float]:
		var guard: EnemyAI = add_guard(Vector3(x, 0.0, -25.0), Vector3(x, 0.0, -90.0))
		guards.append(guard.get_parent())
		# One that hears the others' shots a moment before its own may well get curious.
		guard.changed_state.connect(func(_from: EnemyAI.State) -> void: alarmed[0] = alarmed[0] or guard.state > EnemyAI.State.SUSPICIOUS)
		guards[-1].health.died.connect(func() -> void: fell_at.append(Engine.get_physics_frames() / 60.0))
	await wait(0.5)
	for guard: Operator in guards:
		squad.sync.mark(guard)
	var holds: Dictionary[Operator, Operator] = {squad.leader: guards[1], person: guards[2]}
	for one: Operator in holds:
		one.aiming = true
		one.aim_at = holds[one].body.head()
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	expect(squad.sync.is_ready(), "after 8 s it's still %s" % squad.sync.describe())
	for one: Operator in holds:
		var shot: SyncShotManager.Shot = squad.sync.shot_of(squad.mind_of(one))
		expect(shot != null and shot.target == holds[one], "a person doesn't get the guard they aim at")
	expect(squad.mind_of(person).doing() == "Locked, 3", "the list says %s" % squad.mind_of(person).doing())
	# On the order somebody counts down, and people fire on zero.
	squad.give(Squad.Order.SYNC_SHOT)
	await wait(0.5)
	expect(fell_at.is_empty(), "the computer doesn't wait for zero")
	await _until(func() -> bool: return "Zero!" in _lines, 4.0)
	for one: Operator in holds:
		one.trigger = true
	await wait(0.1)
	for one: Operator in holds:
		one.trigger = false
	await wait(0.5)
	expect(fell_at.size() == 3 and fell_at.max() - fell_at.min() < 0.3, "%d fell, at %s" % [fell_at.size(), fell_at])
	expect(not alarmed[0], "someone noticed")
	expect(squad.sync.shots.is_empty(), "the marks stay")


## From the boots to a hand's width above the head. When a single round has to do, people aim high.
func test_a_person_keeps_a_guard_wherever_they_aim_at_it() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	squad.mates[0].is_resting = true
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -90.0)).get_parent()
	await wait(0.5)
	squad.sync.mark(guard)
	squad.leader.aiming = true
	squad.leader.aim_at = guard.body.head()
	await wait(1.0)
	for off: Vector3 in [Vector3.UP * 0.2, Vector3.UP * -1.5, Vector3.RIGHT * 0.3] as Array[Vector3]:
		squad.leader.aim_at = guard.body.head() + off
		await wait(SyncShotManager.KEEPS_SECONDS + 0.5)
		var shot: SyncShotManager.Shot = squad.sync.shots[0]
		expect(shot.mate == squad.mind_of(squad.leader) and shot.state == SyncShotManager.State.LOCKED, "aiming %s from the head, it's %s" % [off, shot.describe()])
	squad.leader.aim_at = guard.body.head() + Vector3.RIGHT * 1.5
	await wait(0.5)
	expect(squad.sync.shots[0].state != SyncShotManager.State.LOCKED, "aiming past it counts")


func test_the_computer_takes_a_mark_back_from_a_person_who_looks_away() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	squad.mates[0].is_resting = true
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -90.0)).get_parent()
	await wait(0.5)
	squad.sync.mark(guard)
	squad.leader.aiming = true
	squad.leader.aim_at = guard.body.head()
	await wait(1.0)
	expect(squad.sync.shots[0].mate == squad.mind_of(squad.leader), "a person who aims at it doesn't get it")
	squad.leader.aim_at = guard.body.head() + Vector3.RIGHT * 10.0
	await wait(0.5)
	expect(not squad.sync.is_ready(), "it still counts as aimed at")
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	expect(squad.sync.shots[0].mate in squad.mates.slice(1), "nobody else takes it")
	# Any person's shot sets off the rest, not only the leader's.
	squad.mates[0].operator.trigger = true
	await wait(0.5)
	squad.mates[0].operator.trigger = false
	expect(guard.health.state != HealthComponent.State.UP, "the mate didn't fire along with a person who doesn't lead")


func test_a_fight_comes_before_the_marks() -> void:
	add_ground(Vector2(140.0, 140.0))
	var guards: Array[EnemyAI] = []
	for i: int in 4:
		guards.append(add_guard(Vector3(-15.0 + i * 10.0, 0.0, -35.0), Vector3(-15.0 + i * 10.0, 0.0, -90.0)))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 12.0))
	_make_tough(squad)
	await wait(1.0)
	for i: int in 3:
		squad.sync.mark(guards[i].get_parent())
	await wait(0.4)
	# Right then, while they line up, the fourth one sees the leader.
	guards[3].look_toward(to_global(Vector3(0.0, 0.0, 12.0)))
	guards[3]._engage(squad.leader)
	await _until(func() -> bool: return not guards[3].is_standing(), 12.0)
	expect(not guards[3].is_standing(), "nobody defends the squad: %s" % [squad.mates.map(func(mate: SquadMate) -> String: return mate.doing())])
	expect(squad.sync.shots.is_empty(), "the marks are still there")


func test_mates_leave_whoever_is_tied_up_alone() -> void:
	add_ground(Vector2(120.0, 120.0))
	var officer: Operator = (load("res://enemy/officer.tscn") as PackedScene).instantiate()
	officer.position = Vector3(3.0, 0.0, -12.0)
	add_child(officer)
	var guard: EnemyAI = add_guard(Vector3(-4.0, 0.0, -45.0), Vector3(-4.0, 0.0, 0.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_make_tough(squad)
	officer.health.restrain()
	await wait(0.5)
	squad.give(Squad.Order.OPEN_FIRE)
	var aimed: int = 0
	for i: int in 60:
		await wait(0.2)
		aimed += squad.mates.filter(func(mate: SquadMate) -> bool: return mate.gunner.target == officer).size()
	expect(aimed == 0, "mates aimed at the captive %d times" % aimed)
	expect(not guard.is_standing(), "and ignored the guard who shoots at them")


## Guards see no further in it, and the player doesn't either.
func test_fog_blinds_mates_too() -> void:
	var climate: Climate = add_climate(12.0)
	climate.fog = 0.75
	add_ground(Vector2(80.0, 220.0))
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -75.0), Vector3(0.0, 0.0, -100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(6.0)
	expect(guard.is_standing() and squad.mates.all(func(mate: SquadMate) -> bool: return mate.gunner.target == null), "mates shoot at someone 85 m away in thick fog")
	climate.fog = 0.0
	await _until(func() -> bool: return not guard.is_standing(), 10.0)
	expect(not guard.is_standing(), "and nobody shoots once it has lifted")


## Pages show these before there's a squad.
func test_everyone_goes_by_their_call_sign() -> void:
	var squad: Squad = add_squad(Vector3.ZERO)
	expect(squad.minds.map(func(mind: SquadMate) -> String: return mind.operator.call_sign) == Array(Squad.CALL_SIGNS), "they're called %s" % [squad.minds.map(func(mind: SquadMate) -> String: return mind.operator.call_sign)])


func test_a_blocked_mate_says_so() -> void:
	add_ground(Vector2(80.0, 100.0), [AABB(Vector3(-3.0, 0.0, -33.0), Vector3(6.0, 3.0, 0.5)), AABB(Vector3(-3.0, 0.0, -27.0), Vector3(6.0, 3.0, 0.5)),
		AABB(Vector3(-3.0, 0.0, -33.0), Vector3(0.5, 3.0, 6.0)), AABB(Vector3(2.5, 0.0, -33.0), Vector3(0.5, 3.0, 6.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	_listen_to(squad)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -90.0)).get_parent()
	await wait(0.5)
	squad.sync.mark(guard)
	await wait(4.0)
	expect(squad.sync.shots.size() == 1 and squad.sync.shots[0].state == SyncShotManager.State.BLOCKED, "nobody notices the walls: %s" % squad.sync.describe())
	expect(_lines.any(func(line: String) -> bool: return "No clear shot" in line), "nobody says so: %s" % [_lines])
	squad.sync.mark(guard)
	expect(squad.sync.shots.is_empty(), "marking someone again doesn't clear the mark")


func test_nobody_is_sent_into_the_sky() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	player.mortar = Mortar.new()
	add_child(player.mortar)
	player.look(0.0, 0.3)
	player.is_spotting = true
	await wait(1.5)
	expect(player.rig.zoom >= 1.0, "doesn't look through the binoculars")
	expect(not player.call_mortar() and player.mortar.strikes == 2, "a strike on the sky costs one of two")
	player.wheel.open()
	player.wheel.flick(Vector2.UP * 60.0)
	player.wheel.close()
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.post == null), "sends the squad somewhere")
	player.look(0.0, -0.2)
	await wait(0.2)
	player.wheel.open()
	player.wheel.flick(Vector2.UP * 60.0)
	player.wheel.close()
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.post != null), "doesn't send them anywhere any more")


func test_one_key_and_a_flick_give_any_order() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	# A move needs a place on the ground.
	player.look(0.0, -0.2)
	await wait(0.3)
	var given: Array[Squad.Order] = []
	squad.ordered.connect(func(order: Squad.Order, _whom: SquadMate, _by: Operator, _at: Vector3) -> void: given.append(order))
	var yaw: float = player.rig.rotation.y
	for order: Squad.Order in CommandWheel.ORDERS:
		player.wheel.open()
		player.wheel.flick(Vector2.UP.rotated(TAU * CommandWheel.ORDERS.find(order) / CommandWheel.ORDERS.size()) * 60.0)
		player.wheel.close()
	expect(given == CommandWheel.ORDERS, "gave %s" % [given])
	# "Go" has a key of its own.
	expect(Squad.Order.values().all(func(order: Squad.Order) -> bool: return order in CommandWheel.ORDERS or order in CommandWheel.THROWS or order == Squad.Order.GO), "some orders aren't on the wheel")
	player.wheel.open()
	player.wheel.close()
	expect(given.size() == CommandWheel.ORDERS.size(), "gives an order without a flick")
	expect(player.rig.rotation.y == yaw, "the flick also turns the view")


func _until(is_done: Callable, seconds: float) -> void:
	for i: int in ceili(seconds * 10.0):
		if is_done.call():
			return
		await wait(0.1)


## In a room anyone can leave at any time, the leader too.
func test_the_computer_steers_whoever_has_no_person() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var first: Operator = squad.leader
	var second: Operator = squad.mates[1].operator
	await wait(0.5)
	expect(squad.mind_of(first).is_resting and not squad.mind_of(second).is_resting, "someone steers the leader besides the player")
	# The second one is taken over by a person, who then gives the orders.
	squad.mind_of(second).is_resting = true
	squad.lead(second)
	squad.mind_of(first).is_resting = false
	expect(squad.leader == second and squad.mates.size() == 3 and squad.mind_of(second) not in squad.mates, "the wrong ones follow")
	second.put_at(to_global(Vector3(20.0, 0.0, -20.0)), to_global(Vector3(20.0, 1.5, -50.0)))
	await wait(9.0)
	expect(second.position.distance_to(Vector3(20.0, 0.0, -20.0)) < 0.5, "the person's soldier walks off by itself, to %s" % second.position)
	for mate: SquadMate in squad.mates:
		expect(_flat(mate.operator, second) < 7.0, "%s doesn't follow the new leader" % mate.operator.call_sign)
	# With nobody at the controls at all, they hold out where they are.
	squad.mind_of(second).is_resting = false
	await wait(2.0)
	expect(_flat(second, second) < 1.0 and second.velocity.length() < 0.2, "a leader without a person wanders off")
	var guard: EnemyAI = add_guard(Vector3(20.0, 0.0, -38.0), Vector3(20.0, 0.0, 0.0))
	guard.gunner.first_error = 60.0
	guard.gunner.settled_error = 60.0
	squad.give(Squad.Order.OPEN_FIRE)
	await wait(10.0)
	expect(not guard.is_standing(), "nobody fights without a person")


func test_someone_who_rests_doesnt_get_jobs() -> void:
	add_ground(Vector2(60.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	for one: SquadMate in squad.mates:
		one.is_resting = one != squad.mates[2]
	await wait(0.3)
	var before: Vector3 = squad.mates[0].operator.global_position
	squad.give(Squad.Order.MOVE, to_global(Vector3(10.0, 0.0, 0.0)))
	squad.leader.health.take_damage(1000.0)
	expect(squad.patient_of(squad.mates[0]) == null and squad.patient_of(squad.mates[2]) == squad.leader, "a person is sent to help")
	await wait(8.0)
	expect(squad.mates[0].operator.global_position.distance_to(before) < 0.1, "a person's soldier obeys orders by itself")
	expect(squad.leader.health.state == HealthComponent.State.UP, "nobody helped")
	expect(squad.mates[0].doing() == "Player", "the list says that a person is %s" % squad.mates[0].doing())


func _flat(one: Operator, other: Operator) -> float:
	return ((one.position - other.position) * Vector3(1.0, 0.0, 1.0)).length()


func _make_tough(squad: Squad) -> void:
	for one: Operator in squad.everyone():
		one.health.maximum = 100000.0
		one.health.health = 100000.0


func _listen_to(squad: Squad) -> void:
	squad.said.connect(func(_who: Operator, line: String) -> void: _lines.append(line))


func test_the_hud_shows_the_squad_and_its_marks() -> void:
	add_ground(Vector2(60.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	var player: PlayerController = add_player_for(squad)
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -90.0)).get_parent()
	await wait(0.5)
	expect(_texts(hud).has("Ash") and _texts(hud).has("Kite") and _texts(hud).has("Vega"), "doesn't list the squad: %s" % [_texts(hud)])
	expect(_texts(hud).has("Following"), "doesn't say what they're doing: %s" % [_texts(hud)])
	squad.sync.mark(guard)
	await wait(0.3)
	expect(hud.markers.places.has(guard.get_node("Tag")), "a marked guard has no mark")
	await _until(func() -> bool: return squad.sync.is_ready(), 8.0)
	await wait(0.1)
	expect(_texts(hud).has("Locked, 1"), "doesn't show who is locked: %s" % [_texts(hud)])
	expect(_texts(hud).any(func(text: String) -> bool: return "Locked on 1." in text), "doesn't write out the radio: %s" % [_texts(hud)])
	player.wheel.open()
	await wait(0.1)
	for text: String in ["Look there", "Open fire", "Sync shot", "Regroup", "Hold fire"]:
		expect(text in hud.wheel_view.labels(), "the wheel doesn't show %s" % text)
	expect(hud.wheel_view.visible, "the wheel stays hidden")
	player.wheel.close()
	await wait(0.1)
	expect(not hud.wheel_view.visible, "the wheel stays open")


func _texts(hud: Hud) -> Array[String]:
	var texts: Array[String] = []
	for label: Label in hud.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			texts.append(label.text)
	return texts
