extends TestCase
## Story 14.6: a drone that somebody sends to watch a place, and that goes back there with every new battery.


## As it says there: three batteries on one spot, while the player does something else.
func test_kite_keeps_an_eye_on_one_spot_for_three_batteries() -> void:
	add_ground(Vector2(90.0, 90.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var kite: SquadMate = squad.minds[2]
	# The small one doesn't go up as high, so this takes less time.
	kite.operator.carry(Loadout.from_words(["smg suppressor", "pistol", "drone_micro 1", "battery 2"]))
	var drone: Drone = kite.operator.drone
	var lines: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: lines.append("%s: %s" % [who.call_sign, line]))
	await wait(0.3)
	var spot: Vector3 = drone.spot_above(to_global(Vector3(6.0, 0.0, 4.0)))
	expect(to_local(spot).is_equal_approx(Vector3(6.0, drone.kind.watches_from_m, 4.0)), "it would watch from %s" % to_local(spot))
	drone.watch(spot)
	var stays: Array[bool] = []
	for battery: int in 3:
		await until(func() -> bool: return drone.is_in_the_air() and drone.global_position.distance_to(spot) < 0.6, 20.0)
		await wait(1.0)
		stays.append(drone.state == Drone.State.HOVERS and drone.global_position.distance_to(spot) < 0.6)
		drone.charge = drone.charge - drone.battery + 0.02
		# Somewhere else, meanwhile.
		squad.leader.move = Vector3.RIGHT * (0.5 if battery % 2 == 0 else -0.5)
		await until(func() -> bool: return drone.state == Drone.State.PACKED, 20.0)
	expect(stays == ([true, true, true] as Array[bool]), "it stays there %s" % [stays])
	await wait(1.0)
	expect(drone.spares == 0 and drone.state == Drone.State.PACKED and drone.watches == Vector3.INF, "with %d left it goes on" % drone.spares)
	expect(lines == (["Kite: That was the last battery."] as Array[String]), "they say %s" % [lines])
	squad.leader.move = Vector3.ZERO
	await until(func() -> bool: return kite.operator.global_position.distance_to(squad.leader.global_position) < 6.0, 15.0)
	expect(kite.operator.global_position.distance_to(squad.leader.global_position) < 6.0 and kite.doing() == "Following", "Kite is %s, %.0f m away" % [kite.doing(), kite.operator.global_position.distance_to(squad.leader.global_position)])


## Something was in its way for a while. That's no reason to ignore every order from then on.
func test_a_drone_that_got_stuck_can_be_sent_elsewhere() -> void:
	add_ground(Vector2(90.0, 90.0))
	var one: Operator = add_operator(Vector3(0.0, 0.0, 20.0))
	one.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "battery 1"]))
	var drone: Drone = one.drone
	await wait(0.3)
	drone.watch(to_global(Vector3(0.0, 12.0, 20.0)))
	await until(func() -> bool: return drone.global_position.distance_to(drone.watches) < 1.0, 15.0)
	var hold: Callable = func(is_held: bool) -> void:
		for axis: String in ["x", "y", "z"]:
			drone.set("axis_lock_linear_" + axis, is_held)
	hold.call(true)
	drone.watch(to_global(Vector3(25.0, 12.0, 0.0)))
	await wait(Drone.STUCK_SECONDS + 1.0)
	hold.call(false)
	drone.watch(to_global(Vector3(-20.0, 12.0, 0.0)))
	await until(func() -> bool: return drone.global_position.distance_to(drone.watches) < 1.0, 15.0)
	expect(drone.global_position.distance_to(drone.watches) < 1.0, "it's still at %s" % to_local(drone.global_position))


func test_kites_drone_sees_a_quarter_further() -> void:
	add_floor()
	var sees: Array[float] = []
	for one: Operator in add_squad(Vector3.ZERO).everyone():
		sees.append(one.drone.sees_m())
	expect(sees == ([Drone.KINDS[&"drone"].sees_m, Drone.KINDS[&"drone"].sees_m, Drone.KINDS[&"drone"].sees_m * 1.25, Drone.KINDS[&"drone"].sees_m] as Array[float]), "they see %s" % [sees])


## The player's own one. Their hands are their own, so the battery is up to them.
func test_your_own_drone_goes_there_too() -> void:
	add_ground(Vector2(90.0, 90.0), [AABB(Vector3(-20.0, 0.0, 5.0), Vector3(40.0, 9.0, 1.0))] as Array[AABB])
	var player: PlayerController = add_player(Vector3(0.0, 0.0, 14.0))
	var drone: Drone = player.drone
	await wait(0.3)
	# Behind a wall it has to go over.
	var spot: Vector3 = to_global(Vector3(0.0, 4.0, -4.0))
	drone.watch(spot)
	await until(func() -> bool: return drone.global_position.distance_to(spot) < 0.6, 20.0)
	expect(drone.state == Drone.State.HOVERS and drone.global_position.distance_to(spot) < 0.6 and not player.is_flying(), "it gets to %s" % to_local(drone.global_position))
	drone.charge = drone.charge - drone.battery + 0.02
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 20.0)
	await wait(1.0)
	expect(drone.state == Drone.State.PACKED and drone.watches == spot and drone.spares == 1, "it doesn't wait for a battery")
	player.operator.changes_battery = true
	await wait(Drone.CHANGE_SECONDS + 0.3)
	player.operator.changes_battery = false
	await until(func() -> bool: return drone.global_position.distance_to(spot) < 0.6, 20.0)
	expect(drone.global_position.distance_to(spot) < 0.6, "with a new battery, it only gets to %s" % to_local(drone.global_position))
	player.fly()
	expect(player.is_flying() and drone.watches == Vector3.INF, "it still has a mind of its own")
	player.let_go_of_drone()
	drone.watch(spot)
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 20.0)
	await wait(0.5)
	expect(drone.state == Drone.State.PACKED and drone.watches == Vector3.INF, "it sets off again after it was called home")


## Out of its range it can't stay, and it can't get higher than it may.
func test_it_only_goes_where_it_can_stay() -> void:
	add_ground(Vector2(60.0, 60.0))
	var drone: Drone = add_operator().drone
	await wait(0.2)
	expect(drone.spot_above(to_global(Vector3(0.0, 0.0, -Drone.KINDS[&"drone"].range_m))) == Vector3.INF, "goes out of its range")
	expect(is_equal_approx(to_local(drone.spot_above(to_global(Vector3(10.0, 40.0, 0.0)))).y, Drone.CEILING_M), "goes higher than it may")
	expect(drone.spot_above(to_global(Vector3(10.0, 60.0, 0.0))) == Vector3.INF, "watches a place from below")
	var far: Vector3 = drone.spot_above(to_global(Vector3(0.0, 0.0, -140.0)))
	drone.watch(far)
	drone._operator.put_at(to_global(Vector3(0.0, 0.0, 29.0)), global_position)
	await wait(1.0)
	expect(drone.state == Drone.State.PACKED and drone.watches == far, "sets off although it's too far away by now")


## Whoever sent it may be indoors by the time it's back. It waits at the door, and Kite gets it from there.
func test_kite_fetches_it_from_the_door() -> void:
	var walls: Array[AABB] = [AABB(Vector3(-6.0, 0.0, -6.0), Vector3(12.0, 3.0, 0.3)), AABB(Vector3(-6.0, 0.0, 5.7), Vector3(4.8, 3.0, 0.3)), AABB(Vector3(0.2, 0.0, 5.7), Vector3(5.8, 3.0, 0.3)),
			AABB(Vector3(-6.0, 0.0, -6.0), Vector3(0.3, 3.0, 12.0)), AABB(Vector3(5.7, 0.0, -6.0), Vector3(0.3, 3.0, 12.0)), AABB(Vector3(-6.0, 3.0, -6.0), Vector3(12.0, 0.3, 12.0))]
	add_ground(Vector2(70.0, 70.0), walls)
	var squad: Squad = add_squad(Vector3(20.0, 0.0, 25.0))
	var kite: SquadMate = squad.minds[2]
	var drone: Drone = kite.operator.drone
	await wait(0.3)
	kite.operator.put_at(to_global(Vector3(3.0, 0.1, -3.0)), global_position)
	kite.carry_out([Step.new(to_global(Vector3(3.0, 0.0, -3.0)), Operator.Stance.CROUCH, Vector3.FORWARD)] as Array[Step])
	drone.watch(to_global(Vector3(0.0, 12.0, 20.0)))
	drone.state = Drone.State.HOVERS
	drone.global_position = drone.watches
	drone.charge = 0.04
	await until(func() -> bool: return drone.state == Drone.State.WAITS, 20.0)
	expect(drone.state == Drone.State.WAITS, "it doesn't wait outside, but is %d" % drone.state)
	await until(func() -> bool: return drone.spares == 1 and drone.is_in_the_air(), 30.0)
	expect(drone.spares == 1 and drone.is_in_the_air(), "Kite is %s at %s, and the drone is %d" % [kite.doing(), to_local(kite.operator.global_position), drone.state])
	await until(func() -> bool: return kite.is_in_place() and to_local(kite.operator.global_position).distance_to(Vector3(3.0, 0.0, -3.0)) < 2.0, 20.0)
	expect(to_local(kite.operator.global_position).distance_to(Vector3(3.0, 0.0, -3.0)) < 2.0, "she doesn't go back to her place")


## Nobody gets onto that block. Kite says so and comes along with everyone else, instead of standing below it for good.
func test_kite_gives_up_on_a_drone_thats_out_of_reach() -> void:
	add_ground(Vector2(70.0, 70.0), [AABB(Vector3(-2.0, 0.0, -14.0), Vector3(4.0, 5.0, 4.0))] as Array[AABB])
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 5.0))
	var kite: SquadMate = squad.minds[2]
	var drone: Drone = kite.operator.drone
	var lines: Array[String] = []
	squad.said.connect(func(who: Operator, line: String) -> void: lines.append("%s: %s" % [who.call_sign, line]))
	await wait(0.3)
	drone.watch(to_global(Vector3(0.0, 14.0, -12.0)))
	drone.global_position = to_global(Vector3(0.0, 5.3, -12.0))
	drone.charge = 0.0
	drone.state = Drone.State.WAITS
	await until(func() -> bool: return kite.operator.global_position.distance_to(drone.global_position) < 7.0, 15.0)
	expect(kite.doing() == "At work", "Kite doesn't even try to get it, but is %s" % kite.doing())
	await until(func() -> bool: return kite.doing() == "Following", 15.0)
	expect(kite.doing() == "Following" and lines == (["Kite: I can't get to my drone."] as Array[String]), "Kite is %s, and they say %s" % [kite.doing(), lines])
	await until(func() -> bool: return kite.operator.global_position.distance_to(squad.leader.global_position) < 6.0, 10.0)
	expect(kite.operator.global_position.distance_to(squad.leader.global_position) < 6.0, "Kite doesn't come along")
