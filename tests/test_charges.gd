extends TestCase
## Story 14.4: charges in the pack open weak walls, or wait on the ground until somebody sets them off.

const WALL_LEFT: AABB = AABB(Vector3(-30.0, 0.0, -0.1), Vector3(28.9, 3.0, 0.2))
const WALL_RIGHT: AABB = AABB(Vector3(1.1, 0.0, -0.1), Vector3(28.9, 3.0, 0.2))


## As it says there: two are two.
func test_kites_two_charges_are_two() -> void:
	add_ground(Vector2(60.0, 60.0), [WALL_LEFT, WALL_RIGHT] as Array[AABB])
	var weak: Breachable = Breachable.new()
	add_child(weak)
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 14.0))
	var kite: Operator = squad.minds[2].operator
	await wait(0.3)
	squad.leader.put_at(to_global(Vector3(0.0, 0.0, 1.2)), weak.global_position)
	await wait(0.2)
	expect(squad.leader.usable() == null, "somebody without a charge can use the weak wall")
	squad.leader.put_at(to_global(Vector3(-12.0, 0.0, 20.0)), global_position)
	kite.put_at(to_global(Vector3(15.0, 0.0, 12.0)), global_position)
	await _lay(kite)
	expect(squad.laid.size() == 1 and kite.charges == 1, "lays %d and has %d left" % [squad.laid.size(), kite.charges])
	kite.put_at(to_global(Vector3(0.0, 0.0, 1.2)), weak.global_position)
	await wait(0.2)
	kite.use = true
	await wait(Breachable.PLACE_SECONDS + 0.3)
	kite.use = false
	expect(kite.charges == 0, "after the wall there are %d left" % kite.charges)
	kite.put_at(to_global(Vector3(20.0, 0.0, 20.0)), global_position)
	await _lay(kite)
	expect(squad.laid.size() == 1, "lays a third")
	await wait(Charge.SECONDS)
	expect(weak.is_open and squad.laid.size() == 1, "the one on the ground went off with the one at the wall")


## With friends, the room counts them. A page only shows what happens, and must not count that once more.
func test_only_the_room_counts_charges() -> void:
	var weak: Breachable = Breachable.new()
	add_child(weak)
	var one: Operator = add_operator(Vector3(0.0, 0.0, 1.2))
	one.charges = 2
	one.health.is_told = true
	(weak.find_children("*", "Usable", true, false)[0] as Usable).used.emit(one)
	expect(one.charges == 2, "their page thinks that %d are left" % one.charges)


## The other half of it: one of them stops a patrol at a corner. Kite does it all on her own, except for the last word.
func test_a_charge_stops_a_patrol_at_a_corner() -> void:
	add_ground(Vector2(90.0, 90.0), [AABB(Vector3(-5.0, 0.0, -10.0), Vector3(20.0, 3.0, 20.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(-32.0, 0.0, 30.0))
	var kite: SquadMate = squad.minds[2]
	await wait(0.3)
	var corner: Vector3 = Vector3(-7.0, 0.0, 12.0)
	var lays: Step = _step(corner)
	lays.lays = true
	kite.carry_out([lays, _step(Vector3(-32.0, 0.0, 24.0))] as Array[Step])
	await until(func() -> bool: return not squad.laid.is_empty(), 40.0)
	expect(squad.laid.size() == 1 and to_local(squad.laid[0].global_position).distance_to(corner) < 1.5, "Kite is %s and lays %d" % [kite.doing(), squad.laid.size()])
	await until(func() -> bool: return kite.plan.is_empty() and kite.is_in_place(), 40.0)
	expect(to_local(kite.operator.global_position).distance_to(Vector3(-32.0, 0.0, 24.0)) < 2.0, "she doesn't go on, but is %s at %s" % [kite.doing(), to_local(kite.operator.global_position)])
	var patrol: Array[Operator] = [add_still_guard(Vector3(-7.0, 0.0, -20.0)), add_still_guard(Vector3(-7.5, 0.0, -22.5))]
	for guard: Operator in patrol:
		guard.move = Vector3.BACK * 0.35
	await until(func() -> bool: return to_local(patrol[0].global_position).z > corner.z + 0.5, 40.0)
	expect(squad.laid.size() == 1 and patrol.all(func(guard: Operator) -> bool: return guard.health.health == 100.0), "it goes off by itself")
	squad.set_off(squad.leader)
	await wait(0.3)
	expect(patrol.all(func(guard: Operator) -> bool: return guard.health.state != HealthComponent.State.UP), "the patrol has %s health left" % [patrol.map(func(guard: Operator) -> float: return guard.health.health)])
	expect(squad.laid.is_empty() and squad.everyone().all(func(one: Operator) -> bool: return one.health.health == 100.0), "somebody of the squad gets hurt, or it's still there")


## Goals come with one, so nobody can lose a mission while packing.
func test_a_goal_brings_its_own() -> void:
	add_ground(Vector2(60.0, 60.0))
	var fuel: Sabotage = Sabotage.new()
	add_child(fuel)
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 14.0))
	await wait(0.3)
	for i: int in 2:
		var one: Operator = [squad.leader, squad.minds[2].operator][i]
		one.put_at(fuel.global_position + Vector3(0.0, 0.0, 1.5 - i * 3.0), fuel.global_position)
	await wait(0.2)
	expect(squad.leader.charges == 0 and squad.leader.usable() != null, "the leader can't do it without a charge")
	squad.minds[2].operator.use = true
	await wait(Sabotage.PLACE_SECONDS + 0.3)
	expect(squad.minds[2].operator.charges == 2 and not get_tree().get_nodes_in_group("charges").filter(is_ancestor_of).is_empty(), "takes one from the pack")


## Nobody but the player knows when it goes off.
func test_mates_keep_clear_of_a_charge_that_waits() -> void:
	add_ground(Vector2(60.0, 120.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 40.0))
	squad.leader.charges = 1
	await wait(1.0)
	await _lay(squad.leader)
	await wait(4.0)
	var closest: Callable = func() -> float: return squad.mates.map(func(mate: SquadMate) -> float: return mate.operator.global_position.distance_to(squad.laid[0].global_position)).min()
	expect(squad.laid.size() == 1 and closest.call() > squad.laid[0].clear_m, "somebody stands %.1f m from it" % closest.call())
	# It doesn't keep them from following.
	squad.leader.move = Vector3.FORWARD
	await wait(9.0)
	squad.leader.move = Vector3.ZERO
	await until(func() -> bool: return squad.mates.all(func(mate: SquadMate) -> bool: return mate.operator.global_position.distance_to(squad.leader.global_position) < 7.0), 20.0)
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.operator.global_position.distance_to(squad.leader.global_position) < 7.0), "they stay behind, at %s" % [squad.mates.map(func(mate: SquadMate) -> Vector3: return to_local(mate.operator.global_position))])


func test_hold_the_key_to_lay_one_and_tap_it_to_set_them_off() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = _add_puppets(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	player.set_physics_process(true)
	var refusals: Array[String] = []
	player.refused.connect(func(_who: String, why: String) -> void: refusals.append(why))
	squad.leader.charges = 1
	await wait(0.3)
	await _tap(player)
	expect(squad.laid.is_empty() and refusals.size() == 1, "with none on the ground, a tap says %s" % [refusals])
	_press(player, true)
	await wait(PlayerController.TAP_SECONDS + Operator.LAYS_SECONDS + 0.3)
	_press(player, false)
	expect(squad.laid.size() == 1 and squad.leader.charges == 0 and not squad.leader.lays, "holding it lays %d" % squad.laid.size())
	# Even from far away, through the eyes of somebody else.
	squad.leader.put_at(to_global(Vector3(0.0, 0.0, 25.0)), global_position)
	player.watch(squad.minds[1])
	await _tap(player)
	await wait(0.2)
	expect(squad.laid.is_empty() and refusals.size() == 1, "a tap doesn't set it off")
	player.stop_watching()
	_press(player, true)
	await wait(1.0)
	_press(player, false)
	expect(refusals.size() == 2, "with none left, it says %s" % [refusals])


func test_the_display_says_how_many_there_are_and_what_they_are_for() -> void:
	add_ground(Vector2(60.0, 60.0), [WALL_LEFT, WALL_RIGHT] as Array[AABB])
	var weak: Breachable = Breachable.new()
	add_child(weak)
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, 14.0))
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = add_player_for(squad)
	add_child(hud)
	var row: Control = hud.get_node("%ChargeRow")
	var help: Label = hud.get_node("%Help")
	var key: String = Settings.key_name(&"charge")
	await wait(0.2)
	expect(not row.visible, "shows charges to somebody who has none")
	squad.leader.put_at(to_global(Vector3(0.0, 0.0, 1.2)), weak.global_position)
	await wait(0.2)
	expect(help.is_visible_in_tree() and "charge" in help.text and "Hold" not in help.text, "at the weak wall it says %s" % help.text)
	squad.leader.charges = 1
	await wait(0.2)
	expect(row.visible and (hud.get_node("%ChargeText") as Label).text == "1" and help.text == "Hold %s to place a charge" % Settings.key_name(&"use"), "with one it says %s" % help.text)
	squad.leader.put_at(to_global(Vector3(0.0, 0.0, 14.0)), global_position)
	squad.leader.lays = true
	await wait(0.5)
	expect(help.is_visible_in_tree() and help.text == "Hold %s to lay a charge" % key, "while laying one it says %s" % help.text)
	await wait(Operator.LAYS_SECONDS)
	squad.leader.lays = false
	await wait(0.2)
	expect(row.visible and (hud.get_node("%ChargeText") as Label).text == "0" and (hud.get_node("%Laid") as Label).text == "%s to set off 1" % key, "then it says %s" % (hud.get_node("%Laid") as Label).text)
	expect(help.is_visible_in_tree() and "Too close" in help.text, "next to it, it says %s" % help.text)
	squad.leader.put_at(to_global(Vector3(20.0, 0.0, 25.0)), global_position)
	await wait(0.2)
	expect(not help.is_visible_in_tree(), "from far away it says %s" % help.text)
	squad.set_off(squad.leader)
	await wait(0.3)
	expect(not row.visible, "says something about charges when there are none left")


## Four who only do what the test says.
func _add_puppets(at: Vector3) -> Squad:
	var squad: Squad = add_squad(at)
	for mind: SquadMate in squad.minds:
		mind.is_resting = true
	return squad


func _lay(one: Operator) -> void:
	one.lays = true
	await wait(Operator.LAYS_SECONDS + 0.3)
	one.lays = false


func _tap(player: PlayerController) -> void:
	_press(player, true)
	await wait(0.1)
	_press(player, false)


func _press(player: PlayerController, is_down: bool) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"charge"
	event.pressed = is_down
	player._unhandled_input(event)


func _step(at: Vector3) -> Step:
	return Step.new(to_global(at), Operator.Stance.CROUCH, Vector3.FORWARD)
