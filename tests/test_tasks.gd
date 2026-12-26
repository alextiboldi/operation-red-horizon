extends TestCase
## Story 14.3: "Move" to something that can be seen to, and they see to it.

## A wall right across, so an alarm has something to hang on, and a weak spot something to be in.
const WALL: AABB = AABB(Vector3(-30.0, 0.0, -0.25), Vector3(60.0, 3.0, 0.5))
const WALL_LEFT: AABB = AABB(Vector3(-30.0, 0.0, -0.1), Vector3(28.9, 3.0, 0.2))
const WALL_RIGHT: AABB = AABB(Vector3(1.1, 0.0, -0.1), Vector3(28.9, 3.0, 0.2))


func test_a_mate_cuts_the_alarm_it_was_sent_to() -> void:
	add_ground(Vector2(60.0, 60.0), [WALL] as Array[AABB])
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(6.0, 1.5, 0.35)
	add_child(alarm)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	await wait(0.3)
	var kite: SquadMate = squad.minds[2]
	squad.give(Squad.Order.MOVE, to_global(Vector3(6.4, 0.0, 0.8)), kite)
	var was_busy: Array[bool] = [false]
	await until(func() -> bool:
		was_busy[0] = was_busy[0] or kite.doing() == "At work"
		return not alarm.works, 20.0)
	expect(not alarm.works and was_busy[0], "Kite is %s, %.1f m from the alarm" % [kite.doing(), kite.operator.global_position.distance_to(alarm.global_position)])
	await wait(0.5)
	expect(kite.doing() == "Holding" and squad.minds[1].doing() == "Following", "afterwards, Kite is %s, and Ash %s" % [kite.doing(), squad.minds[1].doing()])


## The closest one may be dead, or need help.
func test_the_dead_dont_get_jobs() -> void:
	add_ground(Vector2(60.0, 60.0), [WALL] as Array[AABB])
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(6.0, 1.5, 0.35)
	add_child(alarm)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	await wait(0.3)
	squad.minds[1].operator.put_at(to_global(Vector3(6.0, 0.0, 6.0)), global_position)
	squad.minds[1].operator.health.take_damage(INF)
	squad.minds[1].operator.health.bleed_out_left = 0.01
	var said: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: said.append("%s: %s" % [who.call_sign, line]))
	await wait(0.2)
	squad.give(Squad.Order.MOVE, to_global(Vector3(6.4, 0.0, 0.8)))
	await until(func() -> bool: return not alarm.works, 20.0)
	expect(not alarm.works, "nobody cuts it, and they are %s" % [squad.minds.map(func(mind: SquadMate) -> String: return mind.doing())])
	# Nor do they answer.
	squad.minds[1].operator.drone.lost.emit()
	squad.say(squad.minds[1].operator, "Not in place yet.")
	expect(said.is_empty(), "somebody dead talks: %s" % [said])


## The one who's closest goes for it, and the others come along.
func test_only_one_of_everyone_sees_to_it() -> void:
	add_ground(Vector2(60.0, 60.0))
	var generator: Generator = Generator.new()
	generator.position = Vector3(0.0, 0.0, -6.0)
	add_child(generator)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 22.0))
	var vega: SquadMate = squad.minds[3]
	vega.operator.put_at(to_global(Vector3(5.0, 0.0, 10.0)), to_global(Vector3.ZERO))
	await wait(0.1)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, -4.9)))
	await until(func() -> bool: return generator.get_children().any(func(part: Node) -> bool: return part is Usable and (part as Usable).user != null), 20.0)
	expect(vega.operator.using != null, "Vega is closest, but %s" % [squad.mates.map(func(mate: SquadMate) -> String: return mate.doing())])
	await until(func() -> bool: return not generator.works, 5.0)
	expect(not generator.works, "it still runs")


## She lays the charge when she hears "Go", gets away from it, and goes in through the hole.
func test_a_weak_wall_falls_on_go() -> void:
	add_ground(Vector2(60.0, 70.0), [WALL_LEFT, WALL_RIGHT] as Array[AABB])
	var weak: Breachable = Breachable.new()
	add_child(weak)
	var squad: Squad = add_squad(Vector3(20.0, 0.0, 25.0))
	await wait(0.3)
	var kite: SquadMate = squad.minds[2]
	var steps: Array[Step] = [_step(Vector3(3.0, 0.0, 9.0)), _step(Vector3(0.3, 0.0, 0.9)), _step(Vector3(0.0, 0.0, -12.0))]
	steps[1].waits = true
	kite.carry_out(steps)
	expect(steps.map(func(step: Step) -> bool: return step.task != null) == [false, true, false], "the wrong step is about the wall")
	await until(kite.waits_for_go, 20.0)
	await wait(1.0)
	expect(kite.waits_for_go() and not weak.is_open and get_tree().get_nodes_in_group("charges").filter(is_ancestor_of).is_empty(), "she doesn't wait for a word")
	squad.give(Squad.Order.GO)
	await until(func() -> bool: return weak.is_open, 20.0)
	expect(weak.is_open, "it still stands, and Kite is %s" % kite.doing())
	expect(kite.operator.health.health == kite.operator.health.maximum, "and Kite was too close to it")
	await until(func() -> bool: return kite.operator.global_position.distance_to(to_global(Vector3(0.0, 0.0, -12.0))) < 2.0, 20.0)
	expect(kite.operator.global_position.distance_to(to_global(Vector3(0.0, 0.0, -12.0))) < 2.0, "she doesn't go in, but is %s at %s" % [kite.doing(), to_local(kite.operator.global_position)])


## Somebody on patrol doesn't wait for whoever comes for them.
func test_an_officer_is_captured_on_their_round() -> void:
	add_ground(Vector2(60.0, 90.0))
	var mind: EnemyAI = add_guard(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -100.0))
	var goal: Target = Target.new()
	goal.officer = mind.get_parent()
	add_child(goal)
	(goal.officer.get_node("Tag") as Taggable).is_tagged = true
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	await wait(0.3)
	var kite: SquadMate = squad.minds[2]
	squad.give(Squad.Order.OPEN_FIRE, Vector3.INF, kite)
	kite.operator.put_at(to_global(Vector3(0.0, 0.0, 14.0)), to_global(Vector3.ZERO))
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, 0.6)), kite)
	expect(kite.post.task != null, "nobody told Kite that it's about the officer")
	# They walk on, away from where they were pointed out.
	mind.process_mode = Node.PROCESS_MODE_DISABLED
	goal.officer.move = Vector3.FORWARD * 0.25
	await wait(6.0)
	goal.officer.move = Vector3.ZERO
	await until(func() -> bool: return goal.state != Objective.State.OPEN, 30.0)
	expect(goal.is_captured, "%s; Kite is %s, %.0f m away" % [goal.outcome, kite.doing(), kite.operator.global_position.distance_to(goal.officer.global_position)])


## Whatever is on the other side of a wall isn't what they're sent for.
func test_walls_are_in_the_way() -> void:
	add_ground(Vector2(60.0, 60.0), [WALL] as Array[AABB])
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(6.0, 1.5, -0.35)
	add_child(alarm)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	await wait(0.3)
	var kite: SquadMate = squad.minds[2]
	squad.give(Squad.Order.MOVE, to_global(Vector3(6.0, 0.0, 0.8)), kite)
	expect(kite.post.task == null, "Kite is supposed to cut it through the wall")


## Something may stand where they'd have to. They say so, and don't wait there forever.
func test_nobody_works_on_what_they_cant_reach() -> void:
	add_ground(Vector2(60.0, 60.0))
	var generator: Generator = Generator.new()
	add_child(generator)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 14.0))
	await wait(0.3)
	var kite: SquadMate = squad.minds[2]
	var said: Array[String] = []
	squad.said.connect(func(_who: Operator, line: String) -> void: said.append(line))
	kite.carry_out([_step(Vector3(0.0, 0.0, 1.4)), _step(Vector3(10.0, 0.0, 10.0))] as Array[Step])
	add_box(Vector3(6.0, 2.0, 0.1), Vector3(0.0, 1.0, 0.75))
	await until(func() -> bool: return kite.plan.is_empty() and kite.is_in_place(), 40.0)
	expect("I can't get to it." in said and generator.works and kite.plan.is_empty(), "Kite says %s and is %s" % [said, kite.doing()])


func test_the_wheel_says_what_they_would_do() -> void:
	add_ground(Vector2(60.0, 60.0))
	var generator: Generator = Generator.new()
	generator.position = Vector3(0.0, 0.0, -8.0)
	add_child(generator)
	var player: PlayerController = add_player_for(add_squad(Vector3(0.0, 0.0, 6.0)))
	await wait(0.3)
	for look: Array in [[Vector3(0.0, 0.8, -7.5), "Cut the power"], [Vector3(8.0, 0.0, -8.0), "Move"]]:
		var way: Vector3 = to_global(look[0]) - player.rig.camera.global_position
		player.look(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()))
		await wait(0.2)
		var titles: Array = CommandWheel.ORDERS.map(func(order: Squad.Order) -> String: return WheelView.title_of(order, player.task_there()))
		expect(titles[0] == look[1] and titles[1] == "Look there", "looking at %s, the wheel offers %s" % [look[0], titles])


func _step(at: Vector3) -> Step:
	return Step.new(to_global(at), Operator.Stance.CROUCH, Vector3.FORWARD)
