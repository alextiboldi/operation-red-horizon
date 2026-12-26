extends TestCase
## Milestone 12: one order, one operator.

const HUD: PackedScene = preload("res://ui/hud.tscn")
## Where the mates are on three sides of a camp, and how.
const SIDES: Array[Vector3] = [Vector3(-35.0, 0.0, 0.0), Vector3(35.0, 0.0, 0.0), Vector3(4.0, 0.0, -45.0)]
const STANCES: Array[Operator.Stance] = [Operator.Stance.PRONE, Operator.Stance.STAND, Operator.Stance.CROUCH]


## Story 12.1: three sides of a camp, while the player walks around it and does what they like.
func test_everyone_keeps_their_own_place_and_stance() -> void:
	add_ground(Vector2(80.0, 80.0), [AABB(Vector3(-6.0, 0.0, -6.0), Vector3(12.0, 3.0, 12.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 22.0))
	# They used to crouch near anybody.
	add_still_guard(Vector3(0.0, 0.0, -12.0))
	await wait(0.5)
	var places: Array[Vector3] = [Vector3(-16.0, 0.0, 0.0), Vector3(16.0, 0.0, 0.0), Vector3(0.0, 0.0, -18.0)]
	var stances: Array[Operator.Stance] = [Operator.Stance.CROUCH, Operator.Stance.PRONE, Operator.Stance.STAND]
	for i: int in 3:
		squad.leader.take_stance(stances[i])
		squad.give(Squad.Order.MOVE, to_global(places[i]), squad.mates[i])
	squad.leader.take_stance(Operator.Stance.STAND)
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.doing() == "Holding"), 40.0)
	await wait(1.5)
	var restless: Array[String] = []
	var is_walking: Array[bool] = [true]
	_walk(squad.leader, [Vector3(24.0, 0.0, 22.0), Vector3(24.0, 0.0, -24.0), Vector3(-24.0, 0.0, -24.0)], is_walking)
	while is_walking[0]:
		squad.leader.take_stance(Operator.Stance.CROUCH if Engine.get_physics_frames() % 240 < 40 else Operator.Stance.STAND)
		for i: int in 3:
			var one: Operator = squad.mates[i].operator
			var away: float = to_local(one.global_position).distance_to(places[i])
			if away > 1.5 or one.stance != stances[i]:
				restless.append("%s is %s, %.1f m from their place" % [one.call_sign, Operator.Stance.find_key(one.stance), away])
		await wait(0.1)
	expect(restless.is_empty(), "%d times somebody didn't stay as they were: %s" % [restless.size(), restless.slice(0, 3)])
	expect(to_local(squad.leader.global_position).distance_to(Vector3(-24.0, 0.0, -24.0)) < 2.0, "the test doesn't get round, only to %s" % to_local(squad.leader.global_position))


func test_an_order_for_one_leaves_the_others_alone() -> void:
	add_ground(Vector2(80.0, 120.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var vega: SquadMate = squad.mates[2]
	await wait(0.5)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, 0.0)), vega)
	await until(func() -> bool: return vega.doing() == "Holding", 15.0)
	expect(_is_at(vega, Vector3.ZERO), "Vega is at %s" % to_local(vega.operator.global_position))
	for other: SquadMate in squad.mates.slice(0, 2):
		expect(other.doing() == "Following" and other.operator.global_position.distance_to(squad.leader.global_position) < 6.0, "%s is %s" % [other.operator.call_sign, other.doing()])
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -40.0))
	guard.health.damage_share = 0.0
	await wait(1.0)
	squad.give(Squad.Order.OPEN_FIRE, Vector3.INF, vega)
	await wait(4.0)
	expect(_has_fired(vega), "Vega doesn't open fire")
	expect(not squad.mates.slice(0, 2).any(_has_fired), "somebody else fires, too")
	squad.give(Squad.Order.HOLD_FIRE, Vector3.INF, vega)
	squad.give(Squad.Order.REGROUP, Vector3.INF, vega)
	await until(func() -> bool: return vega.operator.global_position.distance_to(squad.leader.global_position) < 6.0, 15.0)
	expect(vega.doing() == "Following" and vega.operator.global_position.distance_to(squad.leader.global_position) < 6.0, "Vega doesn't come back, but is %s" % vega.doing())


func test_everyone_can_be_sent_at_once_and_told_to_stay() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	await wait(0.5)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, -20.0)))
	await wait(3.0)
	squad.give(Squad.Order.STAY)
	await wait(0.5)
	var where: Array = squad.mates.map(func(mate: SquadMate) -> Vector3: return to_local(mate.operator.global_position))
	await wait(4.0)
	for i: int in 3:
		var now: Vector3 = to_local(squad.mates[i].operator.global_position)
		expect(now.z < 18.0 and now.z > -16.0 and now.distance_to(where[i]) < 1.0, "%s goes on to %s" % [squad.mates[i].operator.call_sign, now])
		expect(squad.mates[i].doing() == "Holding", "%s is %s" % [squad.mates[i].operator.call_sign, squad.mates[i].doing()])
	var arrows: Array = squad.mates.map(func(mate: SquadMate) -> Vector3: return (mate.post.looks_at - mate.post.at).normalized())
	expect((arrows[0] as Vector3).angle_to(arrows[1]) > 1.5 and (arrows[1] as Vector3).angle_to(arrows[2]) > 1.5, "they all look the same way: %s" % [arrows])


## Whoever holds a place and lies down there doesn't get up to fight, either.
func test_someone_who_lies_down_on_your_orders_fights_from_there() -> void:
	add_ground(Vector2(80.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	var vega: SquadMate = squad.mates[2]
	vega.operator.health.damage_share = 0.0
	squad.leader.take_stance(Operator.Stance.PRONE)
	squad.give(Squad.Order.MOVE, to_global(Vector3(6.0, 0.0, 12.0)), vega)
	await until(func() -> bool: return vega.doing() == "Holding", 40.0)
	var guard: EnemyAI = add_guard(Vector3(6.0, 0.0, -25.0), Vector3(6.0, 0.0, 12.0))
	(guard.get_parent() as Operator).health.damage_share = 0.0
	guard._engage(vega.operator)
	var got_up: int = 0
	for i: int in 60:
		await wait(0.1)
		got_up += int(vega.operator.stance != Operator.Stance.PRONE)
	expect(_has_fired(vega), "doesn't fight back")
	expect(got_up == 0, "gets up for %.1f of 6 seconds" % (got_up / 10.0))
	expect(_is_at(vega, Vector3(6.0, 0.0, 12.0)), "leaves her place for %s" % to_local(vega.operator.global_position))


## Story 12.2: one key, a number, and a flick.
func test_a_number_picks_whom_an_order_is_for() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	player.look(0.0, -0.2)
	await wait(0.3)
	_order(player, Squad.Order.MOVE, &"pick_3")
	expect(squad.mates.map(func(mate: SquadMate) -> bool: return mate.post != null) == [false, false, true], "3 isn't Vega")
	expect(squad.leader.weapon == squad.leader.weapons[0], "a number also takes out a weapon")
	_order(player, Squad.Order.STAY, &"pick_1")
	expect(squad.mates.map(func(mate: SquadMate) -> bool: return mate.post != null) == [true, false, true], "1 isn't Ash")
	_order(player, Squad.Order.REGROUP)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.post == null), "without a number, it isn't for everyone")
	player.wheel.open()
	_press(player, &"pick_2")
	_press(player, &"pick_2")
	expect(player.wheel.whom < 0, "the same number again doesn't let go of them")
	player.wheel.close()
	_press(player, &"weapon_2")
	expect(squad.leader.weapon == squad.leader.weapons[1], "without the wheel, 2 isn't the second weapon any more")


## The example from the plan: to a rock, down on the ground, and watch the gate.
func test_two_flicks_send_vega_to_a_rock_to_watch_the_gate() -> void:
	var rock: Vector3 = Vector3(16.0, 0.0, -8.0)
	var gate: Vector3 = Vector3(-14.0, 1.0, -34.0)
	add_ground(Vector2(80.0, 100.0), [
		AABB(rock + Vector3(-1.0, 0.0, -2.6), Vector3(2.0, 0.4, 1.2)),
		AABB(gate + Vector3(-2.0, -1.0, 0.0), Vector3(4.0, 2.5, 0.4)),
	] as Array[AABB])
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	var vega: SquadMate = squad.mates[2]
	await wait(0.5)
	squad.leader.take_stance(Operator.Stance.PRONE)
	await wait(1.0)
	await _point_at(player, rock)
	_order(player, Squad.Order.MOVE, &"pick_3")
	await _point_at(player, gate)
	_order(player, Squad.Order.LOOK, &"pick_3")
	squad.leader.take_stance(Operator.Stance.STAND)
	await until(func() -> bool: return vega.doing() == "Holding", 40.0)
	await wait(2.0)
	expect(to_local(vega.operator.global_position).distance_to(rock) < 2.0, "Vega is at %s" % to_local(vega.operator.global_position))
	var worst: float = 0.0
	for i: int in 50:
		await wait(0.1)
		var sight: Transform3D = vega.operator.sight()
		worst = maxf(worst, (-sight.basis.z).angle_to(to_global(gate) - sight.origin))
	expect(vega.operator.stance == Operator.Stance.PRONE, "she doesn't lie down")
	expect(worst < deg_to_rad(15.0), "looks up to %.0f° past the gate" % rad_to_deg(worst))


## Story 12.3: from three sides toward the middle, from one crate to the next.
func test_three_mates_tighten_a_ring() -> void:
	var crates: Array[AABB] = []
	for i: int in 24:
		crates.append(AABB(Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * (7.0 + i * 1.4) - Vector3(1.0, 0.0, 1.0), Vector3(2.0, 1.1, 2.0)))
	add_ground(Vector2(100.0, 100.0), crates)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 44.0))
	var from: Array[Vector3] = [Vector3(-40.0, 0.0, 3.0), Vector3(40.0, 0.0, 6.0), Vector3(2.0, 0.0, -40.0)]
	await wait(0.3)
	for i: int in 3:
		squad.mates[i].operator.put_at(to_global(from[i]), to_global(Vector3.UP))
		squad.give(Squad.Order.MOVE, to_global(from[i]), squad.mates[i])
		squad.give(Squad.Order.LOOK, to_global(Vector3.UP), squad.mates[i])
	await wait(0.5)
	squad.give(Squad.Order.ADVANCE, to_global(Vector3(0.0, 0.0, 60.0)))
	var in_the_way: Array[String] = []
	var rests: Dictionary[String, bool] = {}
	for i: int in 700:
		await wait(0.1)
		for mate: SquadMate in squad.mates:
			var one: Operator = mate.operator
			var here: Vector3 = to_local(one.global_position)
			if mate.doing() == "Advancing" and here.length() < 15.5:
				squad.give(Squad.Order.STAY, Vector3.INF, mate)
			elif mate.doing() == "Advancing" and one.velocity.length() < 0.1 and here.length() < 38.0:
				rests["%s %s" % [one.call_sign, here.round()]] = not one.is_clear(to_global(Vector3.UP * 1.5), one.global_position + Vector3.UP * 0.7)
			for other: Operator in squad.everyone():
				if other != one and _is_in_line(one, mate.post.looks_at, other):
					in_the_way.append("%s is in front of %s, at %s and %s" % [other.call_sign, one.call_sign, to_local(other.global_position).round(), here.round()])
		if squad.mates.all(func(mate: SquadMate) -> bool: return mate.doing() == "Holding"):
			break
	for i: int in 3:
		var here: Vector3 = to_local(squad.mates[i].operator.global_position)
		expect(here.length() > 9.0 and here.length() < 17.0, "%s ends up %.0f m from the middle" % [squad.mates[i].operator.call_sign, here.length()])
		expect(here.angle_to(from[i]) < deg_to_rad(40.0), "%s comes from another side, %.0f° away" % [squad.mates[i].operator.call_sign, rad_to_deg(here.angle_to(from[i]))])
	expect(in_the_way.is_empty(), "%d times: %s" % [in_the_way.size(), in_the_way.slice(0, 3)])
	expect(rests.size() >= 4 and rests.values().count(true) > rests.size() * 0.7, "%d of %d stops are behind something" % [rests.values().count(true), rests.size()])


## A guard behind a wall, whom Vega only sees once she's nearly past it.
func test_whoever_advances_stops_at_the_first_enemy_they_see() -> void:
	add_ground(Vector2(60.0, 120.0), [AABB(Vector3(-20.0, 0.0, -11.0), Vector3(22.0, 3.0, 1.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(20.0, 0.0, 50.0))
	var vega: SquadMate = squad.mates[2]
	var known: Operator = add_still_guard(Vector3(8.0, 0.0, -45.0))
	var hidden: Operator = add_still_guard(Vector3(-8.0, 0.0, -20.0))
	for guard: Operator in [known, hidden] as Array[Operator]:
		guard.health.damage_share = 0.0
	await wait(0.3)
	vega.operator.put_at(to_global(Vector3(6.0, 0.0, 30.0)), to_global(Vector3(6.0, 1.0, -40.0)))
	squad.give(Squad.Order.MOVE, to_global(Vector3(6.0, 0.0, 30.0)), vega)
	squad.give(Squad.Order.LOOK, to_global(Vector3(6.0, 1.0, -40.0)), vega)
	await wait(1.0)
	expect(vega.sees(known) and not vega.sees(hidden), "the test begins with the wrong ones in sight")
	squad.give(Squad.Order.ADVANCE, Vector3.INF, vega)
	await until(func() -> bool: return vega.doing() == "Advancing", 1.0)
	var said: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: said.append("%s: %s" % [who.call_sign, line]))
	await until(func() -> bool: return vega.doing() != "Advancing", 60.0)
	var here: Vector3 = to_local(vega.operator.global_position)
	expect(vega.doing() == "Holding" and vega._makes_out(hidden), "at %s, she's %s" % [here, vega.doing()])
	expect(here.z < 25.0 and here.z > -12.0, "stops at %s" % here)
	expect(said.has("Vega: Enemy ahead. Holding here."), "doesn't say why: %s" % [said])
	await wait(2.0)
	expect(to_local(vega.operator.global_position).distance_to(here) < 1.0, "goes on")
	# With "Open fire" nobody stops for them.
	squad.give(Squad.Order.OPEN_FIRE, Vector3.INF, vega)
	squad.give(Squad.Order.ADVANCE, Vector3.INF, vega)
	await wait(2.0)
	var rounds_fired: Array[int] = [0]
	vega.operator.fired.connect(func(_kick: Vector2) -> void: rounds_fired[0] += int(vega.operator.velocity.length() > 0.5))
	await until(func() -> bool: return vega.doing() != "Advancing" and to_local(vega.operator.global_position).z < -30.0, 60.0)
	expect(to_local(vega.operator.global_position).z < -30.0, "only gets to %s" % to_local(vega.operator.global_position))
	expect(rounds_fired[0] > 0, "doesn't shoot on the way")


func test_an_advance_ends_where_the_arrow_does() -> void:
	add_ground(Vector2(60.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	await wait(0.3)
	# Nobody has told them what to look at, so they go to what the leader looks at.
	squad.leader.take_stance(Operator.Stance.PRONE)
	squad.give(Squad.Order.ADVANCE, to_global(Vector3(0.0, 0.0, 6.0)))
	await wait(1.0)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.doing() == "Advancing"), "they don't set off")
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.doing() == "Holding"), 60.0)
	for mate: SquadMate in squad.mates:
		var here: Vector3 = to_local(mate.operator.global_position)
		expect(here.distance_to(Vector3(0.0, 0.0, 6.0)) < 6.0, "%s ends up at %s, %s" % [mate.operator.call_sign, here, mate.doing()])
		expect(squad.mates.all(func(other: SquadMate) -> bool: return other == mate or not _is_in_line(mate.operator, mate.post.looks_at, other.operator)), "%s looks at a friend" % mate.operator.call_sign)


## Story 12.4: three mates on three sides. Ash is the only one who can see the guard in the west, but also the nearest to
## the one that's marked first.
func test_three_sides_fire_together_from_where_they_are() -> void:
	var squad: Squad = _add_three_sides()
	var west: Operator = add_still_guard(Vector3(-12.0, 0.0, 0.0))
	var east: Operator = add_still_guard(Vector3(12.0, 0.0, 0.0))
	var north: Operator = add_still_guard(Vector3(-14.0, 0.0, -16.0))
	var guards: Array[Operator] = [north, west, east]
	await _settle_on_three_sides(squad)
	for guard: Operator in guards:
		squad.sync.mark(guard)
	await until(squad.sync.is_ready, 15.0)
	expect(squad.sync.is_ready(), "nobody is ready: %s" % squad.sync.describe())
	expect(squad.sync.shot_of(squad.mates[0]).target == west, "Ash doesn't take the one that only he can see")
	await wait(2.0)
	_expect_on_three_sides(squad)
	# First only one of them.
	squad.give(Squad.Order.SYNC_SHOT, Vector3.INF, squad.mates[0])
	await wait(1.0)
	expect(west.health.state == HealthComponent.State.DEAD and north.health.state == HealthComponent.State.UP and east.health.state == HealthComponent.State.UP, "an order for Ash isn't only for him")
	expect(squad.sync.shots.size() == 2 and squad.sync.is_ready(), "the others forget theirs: %s" % squad.sync.describe())
	squad.give(Squad.Order.SYNC_SHOT)
	await wait(1.0)
	expect(guards.all(func(guard: Operator) -> bool: return guard.health.state == HealthComponent.State.DEAD), "somebody is still standing")
	_expect_on_three_sides(squad)


## A flash blinds the ones they aim at. That's no reason to lose them.
func test_blind_guards_keep_their_marks() -> void:
	var squad: Squad = _add_three_sides()
	var west: Operator = add_still_guard(Vector3(-12.0, 0.0, 0.0))
	await _settle_on_three_sides(squad)
	squad.sync.mark(west)
	await until(squad.sync.is_ready, 15.0)
	expect(squad.sync.is_ready(), "nobody is ready: %s" % squad.sync.describe())
	west.blind_left = Operator.BLIND_SECONDS
	var lost: int = 0
	for i: int in 25:
		await wait(0.1)
		lost += int(not squad.sync.is_ready())
	expect(lost == 0, "nobody has a shot at somebody blind, %d times of 25" % lost)


## The wheel and "Go" send somebody away from a sync shot, and so does the map. What comes later doesn't.
func test_a_step_on_the_map_ends_a_sync_shot() -> void:
	var squad: Squad = _add_three_sides()
	var west: Operator = add_still_guard(Vector3(-12.0, 0.0, 0.0))
	await _settle_on_three_sides(squad)
	squad.sync.mark(west)
	await until(squad.sync.is_ready, 15.0)
	var ash: SquadMate = squad.mates[0]
	expect(squad.sync.is_ready() and squad.sync.shot_of(ash) != null, "Ash isn't ready: %s" % squad.sync.describe())
	var away: Step = Step.new(ash.post.at + Vector3(0.0, 0.0, 18.0), Operator.Stance.STAND, Vector3.FORWARD)
	away.waits = true
	ash.carry_out(ash.steps() + ([away] as Array[Step]))
	await wait(1.0)
	expect(squad.sync.shot_of(ash) != null, "forgets the mark because of something that comes later")
	away.waits = false
	ash.carry_out([away] as Array[Step])
	await until(ash.is_in_place, 15.0)
	expect(ash.operator.global_position.distance_to(away.at) < 2.0, "Ash is %s, %.0f m away from there" % [ash.doing(), ash.operator.global_position.distance_to(away.at)])


func test_whoever_has_no_shot_from_their_place_says_so_and_stays() -> void:
	var squad: Squad = _add_three_sides()
	add_box(Vector3(1.0, 3.0, 8.0), Vector3(-19.0, 1.5, 0.0))
	var west: Operator = add_still_guard(Vector3(-12.0, 0.0, 0.0))
	await _settle_on_three_sides(squad)
	var said: Array[String] = []
	squad.said.connect(func(_who: Operator, line: String) -> void: said.append(line))
	squad.sync.mark(west)
	await wait(8.0)
	expect(squad.sync.describe() == "No shot, 1", "says %s" % squad.sync.describe())
	expect(said == (["No clear shot on 1."] as Array[String]), "says %s on the radio" % [said])
	_expect_on_three_sides(squad)
	squad.give(Squad.Order.SYNC_SHOT, Vector3.INF, squad.mates[0])
	expect(said.has("I have no shot."), "doesn't say that he can't")


## A camp with a block in the middle. In the west and in the east there's a place that can only be seen from that side, and
## in the northwest one that can't be seen from the east.
func _add_three_sides() -> Squad:
	add_ground(Vector2(100.0, 110.0), [
		AABB(Vector3(-5.0, 0.0, -5.0), Vector3(10.0, 3.0, 10.0)),
		AABB(Vector3(-16.0, 0.0, -4.0), Vector3(11.0, 3.0, 1.0)),
		AABB(Vector3(-16.0, 0.0, 3.0), Vector3(11.0, 3.0, 1.0)),
		AABB(Vector3(5.0, 0.0, -4.0), Vector3(11.0, 3.0, 1.0)),
		AABB(Vector3(5.0, 0.0, 3.0), Vector3(11.0, 3.0, 1.0)),
		AABB(Vector3(-10.0, 0.0, -20.0), Vector3(1.0, 3.0, 10.0)),
	] as Array[AABB])
	return add_squad(Vector3(0.0, 0.0, 44.0))


func _settle_on_three_sides(squad: Squad) -> void:
	await wait(0.3)
	for i: int in 3:
		squad.mates[i].operator.put_at(to_global(SIDES[i]), to_global(Vector3.UP))
		squad.leader.take_stance(STANCES[i])
		squad.give(Squad.Order.MOVE, to_global(SIDES[i]), squad.mates[i])
		squad.give(Squad.Order.LOOK, to_global(Vector3.UP), squad.mates[i])
	await wait(2.0)


func _expect_on_three_sides(squad: Squad) -> void:
	for i: int in 3:
		var one: Operator = squad.mates[i].operator
		var away: float = to_local(one.global_position).distance_to(SIDES[i])
		expect(away < 3.8 and one.stance == STANCES[i], "%s is %.1f m from his place, and %s" % [one.call_sign, away, Operator.Stance.find_key(one.stance)])


## Whether a bullet that's meant for this point would hit a friend on the way, or behind it.
func _is_in_line(one: Operator, at: Vector3, other: Operator) -> bool:
	var eye: Vector3 = one.sight().origin
	var way: Vector3 = ((at - eye) * Vector3(1.0, 0.0, 1.0)).normalized()
	var to: Vector3 = (other.global_position - eye) * Vector3(1.0, 0.0, 1.0)
	return to.dot(way) > 0.0 and to.distance_to(way * to.dot(way)) < 0.5 and one.is_clear(eye, other.middle())


## Story 12.5: the far side of a camp, from behind one's own cover.
func test_a_helmet_camera_shows_what_a_mate_sees() -> void:
	add_ground(Vector2(80.0, 80.0), [AABB(Vector3(-15.0, 0.0, -2.0), Vector3(30.0, 4.0, 2.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 12.0))
	var player: PlayerController = add_player_for(squad)
	player.set_physics_process(true)
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	var guard: Operator = add_still_guard(Vector3(-4.0, 0.0, -14.0))
	var vega: SquadMate = squad.mates[2]
	await wait(0.3)
	vega.operator.put_at(to_global(Vector3(25.0, 0.0, -14.0)), guard.middle())
	squad.give(Squad.Order.MOVE, vega.operator.global_position, vega)
	squad.give(Squad.Order.LOOK, guard.middle(), vega)
	await wait(1.0)
	expect(not squad.leader.is_clear(squad.leader.sight().origin, guard.middle()), "could see the guard anyway")
	_press(player, &"helmet")
	_press(player, &"pick_3")
	await wait(0.3)
	# Which camera is current isn't up to this player alone, because other tests have players as well.
	expect(player.watched == vega and player.camera() == player.remote, "shows the camera of %s" % (player.watched.operator.call_sign if player.watched else "nobody"))
	var eye: Transform3D = vega.operator.sight()
	expect(player.remote.global_position.distance_to(eye.origin) < 0.1 and player.remote.global_basis.z.angle_to(eye.basis.z) < 0.1, "looks from elsewhere")
	expect(player.guard_in_sight() == guard, "can't mark whom Vega sees")
	expect(squad.leader.weapon == squad.leader.weapons[0], "a number also takes out a weapon")
	expect(hud._lens.visible and hud._lens_text.text == "Vega" and not hud._crosshair.visible, "the display doesn't say whose camera it is")
	# Their own operator stands still, and turns nowhere.
	var before: Vector3 = squad.leader.global_position
	var yaw: float = player.rig.rotation.y
	await take_the_keyboard()
	Input.action_press(&"move_forward")
	await wait(0.6)
	Input.action_release(&"move_forward")
	expect(squad.leader.global_position.distance_to(before) < 0.05 and player.rig.rotation.y == yaw, "walks on without looking")
	# An order goes to where Vega looks.
	_order(player, Squad.Order.LOOK, &"pick_1")
	expect(squad.mates[0].post != null and squad.mates[0].post.looks_at.distance_to(player.looks_at()) < 1.0 and player.looks_at().z < before.z, "an order from there is about something else")
	_press(player, &"helmet", false)
	expect(player.watched == null and player.rig.camera.is_current(), "letting go of the key doesn't bring them back")
	# The next time, it's Vega again.
	_press(player, &"helmet")
	expect(player.watched == vega, "forgets who it was")
	squad.leader.health.take_damage(10.0)
	expect(player.watched == null and player.rig.camera.is_current(), "someone who gets shot keeps watching")
	_press(player, &"helmet", false)
	vega.operator.health.take_damage(INF)
	vega.operator.health.bleed_out_left = 0.01
	await wait(0.1)
	_press(player, &"helmet")
	expect(player.watched == squad.mates[0], "shows the camera of someone dead")
	_press(player, &"helmet", false)


## Story 12.7: to a person, an order is only a wish.
func test_an_order_from_a_friend_is_text_and_a_mark_on_the_compass() -> void:
	add_ground(Vector2(80.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var hud: Hud = HUD.instantiate()
	hud.player = add_player_for(squad)
	add_child(hud)
	var ash: Operator = squad.mates[0].operator
	var at: Vector3 = to_global(Vector3(30.0, 0.0, 0.0))
	await wait(0.2)
	squad.give(Squad.Order.STAY, Vector3.INF, squad.mates[1], ash)
	squad.give(Squad.Order.MOVE, at, squad.mates[2], squad.leader)
	await wait(0.1)
	expect(hud.radio.get_child_count() == 0 and hud.compass.asked_for == Vector3.INF, "tells them of orders that aren't for them")
	squad.give(Squad.Order.MOVE, at, squad.minds[0], ash)
	squad.give(Squad.Order.HOLD_FIRE, Vector3.INF, null, ash)
	await wait(0.1)
	var lines: Array = hud.radio.get_children().map(func(line: Label) -> String: return line.text)
	expect(lines == ["Ash: Move, east, 30 metres.", "Ash: Everyone, hold fire."], "says %s" % [lines])
	expect(hud.compass.asked_for == at, "isn't on the compass")
	expect(squad.minds[0].post == null, "sends a person somewhere")
	squad.leader.put_at(at, at + Vector3.FORWARD)
	await wait(0.1)
	expect(hud.compass.asked_for == Vector3.INF, "still points there when they've arrived")


func test_the_squad_list_says_who_has_which_number_and_who_holds_fire() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var hud: Hud = HUD.instantiate()
	hud.player = add_player_for(squad)
	add_child(hud)
	squad.give(Squad.Order.HOLD_FIRE, Vector3.INF, squad.mates[1])
	squad.give(Squad.Order.OPEN_FIRE, Vector3.INF, squad.mates[2])
	await wait(0.2)
	hud.player.wheel.open()
	await wait(0.1)
	expect(not hud._crosshair.visible, "the crosshair covers whom an order is for")
	hud.player.wheel.close()
	var list: SquadList = hud.get_node("Left/Squad/SquadList")
	var texts: Array = list.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	for i: int in 3:
		expect(texts.find(str(i + 1)) == texts.find(squad.mates[i].operator.call_sign) - 1, "%d isn't next to %s: %s" % [i + 1, squad.mates[i].operator.call_sign, texts])
	var fires: Array[Texture2D] = list.fires()
	expect(fires[0] == null and fires[1] == WheelView.ICONS[Squad.Order.HOLD_FIRE] and fires[2] == WheelView.ICONS[Squad.Order.OPEN_FIRE], "doesn't show who may shoot: %s" % [fires])


func _is_at(mate: SquadMate, place: Vector3) -> bool:
	return to_local(mate.operator.global_position).distance_to(place) < 1.5


func _has_fired(mate: SquadMate) -> bool:
	return mate.operator.weapon.rounds < mate.operator.weapon.data.magazine_size


## Runs from one place to the next. `is_walking` turns false at the end.
func _walk(one: Operator, places: Array[Vector3], is_walking: Array[bool]) -> void:
	for place: Vector3 in places:
		for tick: int in 900:
			var way: Vector3 = (to_global(place) - one.global_position) * Vector3(1.0, 0.0, 1.0)
			if way.length() < 1.0:
				break
			one.move = way.normalized()
			one.sprint = true
			await get_tree().physics_frame
	one.move = Vector3.ZERO
	one.sprint = false
	is_walking[0] = false


func _press(player: PlayerController, action: StringName, is_down: bool = true) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = is_down
	player._unhandled_input(event)


## What somebody at the keyboard does for an order.
func _order(player: PlayerController, order: Squad.Order, pick: StringName = &"") -> void:
	_press(player, &"command")
	if pick:
		_press(player, pick)
	player.wheel.flick(Vector2.UP.rotated(TAU * CommandWheel.ORDERS.find(order) / CommandWheel.ORDERS.size()) * 60.0)
	_press(player, &"command", false)


## Until the crosshair is on it.
func _point_at(player: PlayerController, place: Vector3) -> void:
	for i: int in 20:
		var way: Vector3 = to_global(place) - player.rig.camera.global_position
		player.look(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
		await get_tree().process_frame
	await wait(0.1)
