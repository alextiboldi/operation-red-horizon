extends TestCase
## Milestone 13: what was planned on the map, one step after the other.

## A wall with a way round it in the west, a rock behind it, and the gate that can be seen from there.
const WALL: AABB = AABB(Vector3(-4.0, 0.0, 0.0), Vector3(40.0, 3.0, 1.0))
const CORNER: Vector3 = Vector3(-7.0, 0.0, 0.0)
const ROCK: Vector3 = Vector3(10.0, 0.0, -12.0)
const GATE: Vector3 = Vector3(-14.0, 1.0, -34.0)
const SIDES: Array[Vector3] = [Vector3(-35.0, 0.0, 0.0), Vector3(35.0, 0.0, 0.0), Vector3(4.0, 0.0, -45.0)]


## The example from story 13.1: she goes to the rock, lies down, and watches the gate.
func test_vega_takes_one_step_after_the_other() -> void:
	add_ground(Vector2(80.0, 100.0), [WALL, AABB(ROCK + Vector3(-1.0, 0.0, -2.6), Vector3(2.0, 0.4, 1.2))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(12.0, 0.0, 20.0))
	var vega: SquadMate = squad.mates[2]
	await wait(0.3)
	var first: Step = _step(CORNER, Operator.Stance.CROUCH)
	first.fire = Squad.Fire.HOLD
	var second: Step = _step(ROCK, Operator.Stance.PRONE, GATE)
	second.fire = Squad.Fire.OPEN
	vega.carry_out([first, second] as Array[Step])
	expect(vega.post == first and vega.plan == ([second] as Array[Step]), "doesn't begin with the first")
	await until(func() -> bool: return vega.post == second, 30.0)
	expect(_is_at(vega, CORNER), "leaves for the second from %s" % to_local(vega.operator.global_position))
	await wait(0.5)
	expect(vega.fire == Squad.Fire.HOLD, "doesn't hold fire until the second")
	await until(vega.is_in_place, 40.0)
	await wait(2.0)
	expect(_is_at(vega, ROCK), "ends up at %s" % to_local(vega.operator.global_position))
	expect(vega.operator.stance == Operator.Stance.PRONE, "she doesn't lie down")
	expect(vega.fire == Squad.Fire.OPEN and vega.plan.is_empty(), "doesn't do what the second says")
	var worst: float = 0.0
	for i: int in 30:
		await wait(0.1)
		var sight: Transform3D = vega.operator.sight()
		worst = maxf(worst, (-sight.basis.z).angle_to(to_global(GATE) - sight.origin))
	expect(worst < deg_to_rad(15.0), "looks up to %.0f° past the gate" % rad_to_deg(worst))


## Somebody is close to where they go, so whoever takes care ducks on the way.
func test_a_step_says_how_fast_to_go() -> void:
	add_ground(Vector2(100.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 40.0))
	add_still_guard(Vector3(0.0, 0.0, -30.0))
	await wait(0.3)
	for i: int in 3:
		var step: Step = _step(Vector3(i * 12.0 - 12.0, 0.0, -5.0), Operator.Stance.STAND)
		step.speed = i as Step.Speed
		squad.mates[i].carry_out([step] as Array[Step])
	await wait(0.5)
	var upright: Array[int] = [0, 0, 0]
	var low: Array[int] = [0, 0, 0]
	var slowest: Array[float] = [INF, INF, INF]
	for tick: int in 2400:
		await get_tree().physics_frame
		for i: int in 3:
			if squad.mates[i].operator.global_position.distance_to(squad.mates[i].post.at) > 4.0:
				upright[i] += int(squad.mates[i].operator.stance == Operator.Stance.STAND)
				low[i] += int(squad.mates[i].operator.stance != Operator.Stance.STAND)
				slowest[i] = minf(slowest[i], squad.mates[i].operator.velocity.length())
		if squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place()):
			break
	expect(upright[0] == 0 and low[0] > 600, "someone who sneaks is up for %d and low for %d ticks" % [upright[0], low[0]])
	expect(upright[1] > 60 and low[1] > 60, "someone careful is up for %d and low for %d ticks" % [upright[1], low[1]])
	expect(low[2] == 0 and slowest[2] > 5.0, "someone who runs is low for %d ticks, and goes at %.1f m/s" % [low[2], slowest[2]])
	await wait(0.3)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place() and mate.operator.stance == Operator.Stance.STAND), "they don't all stand where they should")


func test_the_wheel_has_the_last_word() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var vega: SquadMate = squad.mates[2]
	await wait(0.3)
	for order: Squad.Order in [Squad.Order.MOVE, Squad.Order.ADVANCE, Squad.Order.STAY, Squad.Order.REGROUP] as Array[Squad.Order]:
		vega.carry_out([_step(Vector3(-8.0, 0.0, 0.0)), _step(Vector3(8.0, 0.0, 0.0))] as Array[Step])
		squad.give(order, to_global(Vector3(0.0, 0.0, -10.0)), vega)
		expect(vega.plan.is_empty(), "after \"%s\" there's still something to do" % Squad.Order.find_key(order))
	# These two only change what she does right now.
	var steps: Array[Step] = [_step(Vector3(0.0, 0.0, 12.0)), _step(Vector3(8.0, 0.0, 0.0))]
	steps[1].fire = Squad.Fire.OPEN
	steps[1].waits = true
	vega.carry_out(steps)
	squad.give(Squad.Order.LOOK, to_global(GATE), vega)
	squad.give(Squad.Order.HOLD_FIRE, Vector3.INF, vega)
	expect(vega.post == steps[0] and vega.post.looks_at.is_equal_approx(to_global(GATE)) and vega.plan.size() == 1, "\"Look\" changes more than the arrow")
	await until(vega.is_in_place, 20.0)
	await wait(0.3)
	expect(vega.fire == Squad.Fire.HOLD, "\"Hold fire\" is forgotten as soon as she's there")
	squad.give(Squad.Order.GO, Vector3.INF, vega)
	await until(func() -> bool: return vega.post == steps[1] and vega.is_in_place(), 20.0)
	await wait(0.3)
	expect(vega.fire == Squad.Fire.OPEN, "and after the next step, it still counts")
	vega.carry_out([] as Array[Step])
	await wait(0.3)
	expect(vega.doing() == "Following", "with nothing to do, she's %s" % vega.doing())


## Story 13.2.
func test_three_people_set_off_from_three_sides_at_once() -> void:
	add_ground(Vector2(100.0, 110.0), [AABB(Vector3(-5.0, 0.0, -5.0), Vector3(10.0, 3.0, 10.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 44.0))
	await wait(0.3)
	for i: int in 3:
		squad.mates[i].operator.put_at(to_global(SIDES[i] * 0.9), to_global(Vector3.UP))
		var second: Step = _step(SIDES[i] * 0.4)
		second.waits = true
		squad.mates[i].carry_out([_step(SIDES[i]), second] as Array[Step])
	var said: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: said.append("%s: %s" % [who.call_sign, line]))
	await wait(0.2)
	squad.give(Squad.Order.GO, Vector3.INF, squad.mates[0])
	expect(said == (["Ash: Not in place yet."] as Array[String]), "says %s on the way there" % [said])
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place()), 20.0)
	await wait(2.0)
	for i: int in 3:
		expect(_is_at(squad.mates[i], SIDES[i]) and squad.mates[i].plan.size() == 1, "%s doesn't wait" % squad.mates[i].operator.call_sign)
	squad.give(Squad.Order.GO)
	var left_at: Array[int] = [-1, -1, -1]
	for tick: int in 120:
		await get_tree().physics_frame
		for i: int in 3:
			if left_at[i] < 0 and squad.mates[i].operator.velocity.length() > 0.5:
				left_at[i] = tick
	expect(left_at.min() >= 0 and left_at.max() - left_at.min() <= SquadMate.EVERY_TICKS + 1, "they set off after %s ticks" % [left_at])
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place()), 30.0)
	for i: int in 3:
		expect(_is_at(squad.mates[i], SIDES[i] * 0.4), "%s only gets to %s" % [squad.mates[i].operator.call_sign, to_local(squad.mates[i].operator.global_position)])


func test_go_can_be_for_one_of_them() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	await wait(0.3)
	for i: int in 3:
		var step: Step = _step(Vector3(i * 10.0 - 10.0, 0.0, 0.0))
		step.waits = true
		squad.mates[i].carry_out([step] as Array[Step])
	await wait(0.5)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.doing() == "Following"), "they don't follow until they may go")
	squad.give(Squad.Order.GO, Vector3.INF, squad.mates[1])
	await wait(0.5)
	expect(squad.mates.map(func(mate: SquadMate) -> bool: return mate.post != null) == [false, true, false], "somebody else goes, too")


## One key for everyone, or only for whoever is picked: on the wheel, through their helmet camera, or on the map.
func test_one_key_says_go() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var player: PlayerController = add_player_for(squad)
	await wait(0.3)
	for how: String in ["everyone", "wheel", "helmet"] as Array[String]:
		for i: int in 3:
			var step: Step = _step(Vector3(i * 10.0 - 10.0, 0.0, 0.0))
			step.waits = true
			squad.mates[i].carry_out([step] as Array[Step])
		if how == "wheel":
			player.wheel.open()
			player.wheel.pick(1)
		elif how == "helmet":
			player.watch(squad.mates[1])
		_press(player, &"go")
		player.wheel.close()
		player.stop_watching()
		var gone: Array = squad.mates.map(func(mate: SquadMate) -> bool: return mate.post != null)
		expect(gone == ([true, true, true] if how == "everyone" else [false, true, false]), "%s: %s" % [how, gone])


## Only one of them can stand right there, and in a corner the last of four stays furthest away.
func test_all_can_meet_in_the_same_corner() -> void:
	add_ground(Vector2(80.0, 80.0), [AABB(Vector3(-10.0, 0.0, -1.0), Vector3(20.0, 3.0, 1.0)), AABB(Vector3(-1.0, 0.0, 0.0), Vector3(1.0, 3.0, 10.0))])
	var squad: Squad = add_squad(Vector3(12.0, 0.0, 20.0))
	await wait(0.3)
	var corner: Vector3 = squad.minds[0].path.stand_at(to_global(Vector3(0.4, 0.0, 0.4)))
	squad.leader.put_at(corner, corner + Vector3(1.0, 1.2, 1.0))
	for mate: SquadMate in squad.mates:
		mate.carry_out([Step.new(corner, Operator.Stance.STAND, Vector3.BACK)] as Array[Step])
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place()), 25.0)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.is_in_place()), "they never get there: %s" % [squad.mates.map(func(mate: SquadMate) -> Vector3: return to_local(mate.operator.global_position))])


func _step(at: Vector3, stance: Operator.Stance = Operator.Stance.STAND, looks_at: Vector3 = Vector3.INF) -> Step:
	var step: Step = Step.new(to_global(at), stance, Vector3.FORWARD)
	if looks_at != Vector3.INF:
		step.looks_at = to_global(looks_at)
		step.is_aimed = true
	return step


## Whoever steps into somebody's boots knows what that one was about to do. After them, the computer only goes on when told.
func test_a_plan_outlives_its_person() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var vega: SquadMate = squad.mates[2]
	await wait(0.3)
	var steps: Array[Step] = [_step(Vector3(0.0, 0.0, 10.0)), _step(Vector3(0.0, 0.0, -10.0)), _step(Vector3(10.0, 0.0, -10.0))]
	vega.carry_out(steps)
	await until(func() -> bool: return vega.post == steps[1], 20.0)
	vega.is_resting = true
	expect(vega.post == null and vega.plan == steps.slice(1), "a person isn't told what's left: %d steps" % vega.plan.size())
	vega.is_resting = false
	await wait(1.0)
	expect(vega.post == null and vega.plan.size() == 2, "goes on without a word")
	squad.give(Squad.Order.GO)
	expect(vega.post == steps[1], "doesn't go on")


## Whoever sneaks can get closer than whoever runs, and the dark helps both. The way follows the ground, around walls.
func test_the_pace_decides_where_somebody_is_seen() -> void:
	add_ground(Vector2(200.0, 60.0), [AABB(Vector3(-60.0, 0.0, -30.0), Vector3(0.7, 3.0, 50.0))])
	var squad: Squad = add_squad(Vector3(-90.0, 0.0, 0.0))
	var guard: Operator = add_still_guard(Vector3(90.0, 0.0, 0.0))
	var climate: Climate = add_climate(12.0)
	await wait(0.3)
	var from: Array[float] = []
	for hour: float in [12.0, 23.0] as Array[float]:
		climate.hour = hour
		for speed: Step.Speed in [Step.Speed.SNEAK, Step.Speed.CAREFUL, Step.Speed.RUN] as Array[Step.Speed]:
			var step: Step = _step(Vector3(80.0, 0.0, 0.0))
			step.speed = speed
			var route: Route = Route.new(squad.mates[0], to_global(Vector3(-90.0, 0.0, 0.0)), step)
			while route.rounds == 0:
				route.look([guard.get_node("DetectionComponent")] as Array[DetectionComponent])
			from.append(90.0 - to_local(route.points[route.seen.find(1)]).x)
			var length: float = 0.0
			for i: int in route.points.size() - 1:
				length += route.points[i].distance_to(route.points[i + 1])
			expect(length > 174.0 and length < 190.0, "it's %.0f m long, right through the wall" % length)
	expect(absf(from[0] - 52.0) < 4.0 and absf(from[1] - 80.0) < 4.0 and absf(from[2] - 104.0) < 4.0, "by day they're seen from %s m" % [from])
	expect(from[3] < 30.0 and from[5] < 55.0, "and at night from %s m" % [from])


## So that a plan can be kept, and sent to friends. Places count from the stage, because a server has many of them.
func test_steps_can_be_packed() -> void:
	var here: Node3D = Node3D.new()
	add_child(here)
	here.position = Vector3(500.0, 0.0, 0.0)
	var there: Node3D = Node3D.new()
	add_child(there)
	var first: Step = Step.new(here.to_global(Vector3(3.0, 1.0, -2.0)), Operator.Stance.PRONE, Vector3.LEFT)
	first.speed = Step.Speed.RUN
	first.fire = Squad.Fire.OPEN
	first.waits = true
	var second: Step = Step.new(here.to_global(Vector3.ZERO), Operator.Stance.STAND, Vector3.LEFT)
	second.speed = Step.Speed.SNEAK
	second.fire = Squad.Fire.HOLD
	second.looks_at = here.to_global(Vector3(0.0, 1.5, -30.0))
	second.is_aimed = true
	second.lays = true
	var after: Array[Step] = Step.unpack(Step.pack([first, second] as Array[Step], here), there)
	expect(after.size() == 2, "makes %d of two" % after.size())
	expect(there.to_local(after[0].at).is_equal_approx(Vector3(3.0, 1.0, -2.0)) and there.to_local(after[1].looks_at).is_equal_approx(Vector3(0.0, 1.5, -30.0)), "moves them")
	expect(after[0].stance == first.stance and after[0].speed == first.speed and after[0].fire == first.fire and after[0].waits and not after[0].is_aimed and not after[0].lays, "changes the first")
	expect(after[1].stance == second.stance and after[1].speed == second.speed and after[1].fire == second.fire and not after[1].waits and after[1].is_aimed and after[1].lays, "changes the second")


func _press(player: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _is_at(mate: SquadMate, at: Vector3) -> bool:
	return to_local(mate.operator.global_position).distance_to(at) < SquadMate.AWAY_M
