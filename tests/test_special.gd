extends TestCase
## Story 16.2: one special weapon per place, and what each of them can do that nothing else can.

const TRUCK_M: float = 150.0
const FAR_M: float = 250.0


## Blackwood relay. Even a pistol with a suppressor gets heard from there.
func test_nobody_notices_a_silent_carbine() -> void:
	add_floor()
	var shooter: Operator = add_operator(Vector3.ZERO)
	shooter.aim_at = to_global(Vector3(60.0, 0.5, 0.0))
	shooter.aiming = true
	var ears: DetectionComponent = add_senses(Vector3(0.0, 0.0, 16.0))
	var heard: Array[bool] = [false]
	ears.heard.connect(func(_at: Vector3, _is_loud: bool) -> void: heard[0] = true)
	var unnoticed: Array[StringName] = []
	for id: StringName in Gunsmith.WEAPONS:
		shooter.rearm([Gunsmith.build(id, [&"suppressor", &"rounds_subsonic"] as Array[StringName])] as Array[WeaponData])
		var fired: Array[int] = [0]
		shooter.weapon.fired.connect(func(_kick: Vector2) -> void: fired[0] += 1)
		heard[0] = false
		shooter.trigger = true
		await until(func() -> bool: return fired[0] > 0, 3.0)
		await wait(0.2)
		shooter.trigger = false
		expect(fired[0] > 0, "the %s never fires" % id)
		if not heard[0]:
			unnoticed.append(id)
	expect(unnoticed == ([&"carbine"] as Array[StringName]), "at 16 m, nobody hears %s" % [unnoticed])


## Skyhook ridge.
func test_one_rifle_stops_a_truck_from_afar() -> void:
	add_box(Vector3(40.0, 1.0, 400.0), Vector3(0.0, -0.5, -100.0))
	var shooter: Operator = add_operator(Vector3(0.0, 0.0, 10.0))
	var truck: Sabotage = Sabotage.new("truck", Taggable.Kind.CARGO)
	truck.position = Vector3(0.0, 0.0, 10.0 - TRUCK_M)
	add_child(truck)
	shooter.aiming = true
	var stops_it: Array[StringName] = []
	for id: StringName in Gunsmith.WEAPONS:
		var data: WeaponData = Gunsmith.build(id, [])
		shooter.rearm([data] as Array[WeaponData])
		shooter.aim_at = to_global(truck.position + Vector3.UP * (1.2 - data.height_at(TRUCK_M)))
		for round_: int in 3:
			shooter.trigger = true
			await wait(0.05)
			shooter.trigger = false
			await wait(60.0 / data.fire_rate + 0.35)
		if truck.state == Objective.State.DONE:
			stops_it.append(id)
			break
	expect(stops_it == ([&"cannon"] as Array[StringName]), "%s stops a truck" % [stops_it])
	expect(Gunsmith.WEAPONS[&"cannon"].weight_kg == 14.0, "it isn't as heavy as it should be")


## Foundry 9. Rounds don't get to whoever ducks behind a wall, but a grenade comes down behind it.
func test_a_grenade_gets_behind_cover() -> void:
	add_box(Vector3(60.0, 1.0, 200.0), Vector3(0.0, -0.5, -50.0))
	add_box(Vector3(8.0, 1.3, 0.4), Vector3(0.0, 0.65, -60.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -61.0))
	guard.take_stance(Operator.Stance.CROUCH)
	var player: PlayerController = add_player(Vector3.ZERO)
	var shooter: Operator = player.operator
	shooter.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	shooter.aiming = true
	player.look(0.0, atan2(0.7 - 1.6, 61.0))
	await wait(0.6)
	shooter.trigger = true
	await wait(0.05)
	shooter.trigger = false
	await wait(0.5)
	expect(shooter.weapon.rounds < 30 and guard.health.health == guard.health.maximum, "a rifle gets behind the wall")
	expect(player.lands_at() == Vector3.INF, "marks where a round lands without anything that measures")
	player.look(0.0, -0.03)
	_press(player, &"weapon_1")
	expect(shooter.uses_launcher, "the same key again doesn't get the launcher ready")
	await _raise_until(player, func(at: Vector3) -> bool: return to_local(at).z < -61.5)
	expect(player.lands_at().distance_to(guard.global_position) < 6.0, "it would land %s from there" % (player.lands_at() - guard.global_position))
	var before: int = shooter.pack[&"grenade"]
	var pitch: float = player.rig.rotation.x
	shooter.trigger = true
	await wait(0.1)
	shooter.trigger = false
	expect(player.rig.rotation.x > pitch + 0.02, "it doesn't kick")
	await until(func() -> bool: return guard.health.state != HealthComponent.State.UP, 5.0)
	expect(guard.health.state != HealthComponent.State.UP and shooter.pack[&"grenade"] == before - 1, "the guard has %.0f left, after %d grenades" % [guard.health.health, before - shooter.pack[&"grenade"]])
	_press(player, &"weapon_1")
	expect(not shooter.uses_launcher, "never gets back to the rifle")


## A mate has a launcher, too, and does the sums themselves.
func test_a_mate_launches_a_grenade_when_told() -> void:
	add_ground(Vector2(60.0, 200.0), [AABB(Vector3(-6.0, 0.0, -60.0), Vector3(12.0, 1.3, 0.4))] as Array[AABB])
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -62.0))
	guard.take_stance(Operator.Stance.CROUCH)
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	expect(Squad.Order.LAUNCH not in player.wheel.orders(), "there's an order for it, but nobody has one")
	squad.minds[1].operator.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	expect(Squad.Order.LAUNCH in player.wheel.orders(), "there's no order for it")
	var said: Array[String] = []
	squad.said.connect(func(_who: Operator, line: String) -> void: said.append(line))
	await wait(0.5)
	squad.give(Squad.Order.LAUNCH, to_global(Vector3(3.0, 0.0, -3.0)))
	squad.give(Squad.Order.LAUNCH, to_global(Vector3(0.0, 0.0, -190.0)))
	expect(said == (["Too close to us.", "That's too far for me."] as Array[String]), "says %s" % [said])
	await wait(1.0)
	expect(squad.minds[1].operator.pack[&"grenade"] == 4, "fires anyway")
	squad.give(Squad.Order.LAUNCH, guard.global_position)
	expect(squad.minds[1].doing() == "Throwing", "%s is %s" % [squad.minds[1].operator.call_sign, squad.minds[1].doing()])
	await until(func() -> bool: return guard.health.state != HealthComponent.State.UP, 12.0)
	expect(guard.health.state != HealthComponent.State.UP and squad.minds[1].operator.pack[&"grenade"] == 3,
			"the guard has %.0f left, after %d grenades" % [guard.health.health, 4 - squad.minds[1].operator.pack[&"grenade"]])
	expect(squad.everyone().all(func(one: Operator) -> bool: return one.health.health == one.health.maximum), "it hits a friend")


## Behind cover, the grenade would fly over it, but the weapon points right at it. Waiting for that to change took forever.
func test_a_mate_behind_cover_gets_up_to_launch() -> void:
	var ash: SquadMate = _add_somebody_behind_cover([])
	await wait(0.5)
	ash.squad.give(Squad.Order.LAUNCH, to_global(Vector3(0.0, 0.0, -70.0)), ash)
	expect(ash.doing() == "Throwing", "Ash is %s" % ash.doing())
	await until(func() -> bool: return ash.operator.pack[&"grenade"] == 3, 12.0)
	expect(ash.operator.pack[&"grenade"] == 3, "Ash waits for good, and is %s" % ash.doing())
	await wait(1.5)
	expect(ash.operator.stance == Operator.Stance.CROUCH, "stays up afterwards")


## With a roof right above there's no way to get up. Then they say so, and go on with what they're told next.
func test_a_mate_who_cant_launch_gives_up() -> void:
	var ash: SquadMate = _add_somebody_behind_cover([AABB(Vector3(-3.0, 1.45, -1.0), Vector3(6.0, 0.3, 2.5))])
	var said: Array[String] = []
	ash.squad.said.connect(func(_who: Operator, line: String) -> void: said.append(line))
	await wait(0.5)
	ash.squad.give(Squad.Order.LAUNCH, to_global(Vector3(0.0, 0.0, -70.0)), ash)
	expect(ash.doing() == "Throwing", "Ash is %s, and says %s" % [ash.doing(), said])
	await until(func() -> bool: return ash.doing() != "Throwing", 12.0)
	expect(ash.doing() != "Throwing" and said == (["Something's in the way."] as Array[String]), "Ash is %s, and says %s" % [ash.doing(), said])


## Nor does anybody launch at a place that was a good one before they went down.
func test_whoever_gets_back_up_has_other_things_to_do() -> void:
	var ash: SquadMate = _add_somebody_behind_cover([])
	await wait(0.5)
	ash.squad.give(Squad.Order.LAUNCH, to_global(Vector3(0.0, 0.0, -70.0)), ash)
	ash.operator.health.take_damage(INF)
	await wait(0.5)
	ash.operator.health.get_up()
	await wait(4.0)
	expect(ash.operator.pack[&"grenade"] == 4, "launches it now")


## Ash with a launcher, who crouches right behind something as high as that.
func _add_somebody_behind_cover(more: Array[AABB]) -> SquadMate:
	add_ground(Vector2(60.0, 200.0), ([AABB(Vector3(-6.0, 0.0, -1.3), Vector3(12.0, 1.2, 0.5))] as Array[AABB]) + more)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 12.0))
	var ash: SquadMate = squad.minds[1]
	ash.operator.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	ash.operator.put_at(to_global(Vector3(0.0, 0.0, -0.35)), to_global(Vector3(0.0, 1.0, -50.0)))
	ash.operator.take_stance(Operator.Stance.CROUCH)
	ash.obey(Squad.Order.STAY, Vector3.INF, squad.leader, -1)
	return ash


## Whoever is ready for a sync shot takes a grenade for the sign, too.
func test_a_launched_grenade_sets_off_a_sync_shot() -> void:
	add_ground(Vector2(80.0, 120.0))
	var guard: Operator = add_still_guard(Vector3(-15.0, 0.0, -35.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	squad.leader.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	squad.leader.aiming = true
	squad.sync.mark(guard)
	await until(func() -> bool: return squad.sync.shots[0].state == SyncShotManager.State.LOCKED, 15.0)
	expect(squad.sync.shots[0].state == SyncShotManager.State.LOCKED, "nobody gets ready")
	squad.leader.launch_at(to_global(Vector3(25.0, 0.0, -45.0)))
	await wait(0.6)
	expect(guard.health.state != HealthComponent.State.UP, "nobody else fires")


## The Citadel. With slow rounds and at this distance, everybody else has to guess.
func test_the_first_round_hits_from_afar() -> void:
	add_box(Vector3(60.0, 1.0, 400.0), Vector3(0.0, -0.5, -140.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -FAR_M))
	var hits: Dictionary[String, bool] = {}
	for optic: String in ["scope", "smart_scope"] as Array[String]:
		var player: PlayerController = add_player(Vector3(0.0, 0.0, 0.0))
		var shooter: Operator = player.operator
		shooter.rearm([Gunsmith.build(&"carbine", [StringName(optic)] as Array[StringName])] as Array[WeaponData])
		shooter.aiming = true
		player.look(0.0, atan2(guard.middle().y + 0.3 - 1.6 - global_position.y, FAR_M))
		await wait(1.0)
		if optic == "smart_scope":
			await _raise_until(player, func(at: Vector3) -> bool: return at.distance_to(guard.middle()) < 0.7 and at.y > guard.middle().y + 0.2)
			expect(absf(player.lands_at().distance_to(player.rig.camera.global_position) - FAR_M) < 2.0, "it's %.0f m away" % player.lands_at().distance_to(player.rig.camera.global_position))
		else:
			expect(player.lands_at() == Vector3.INF, "any scope can do that")
		var hit: Array[bool] = [false]
		shooter.hit.connect(func(what: Object, _at: Vector3) -> void: hit[0] = hit[0] or what is Hitbox)
		shooter.trigger = true
		await wait(0.05)
		shooter.trigger = false
		await wait(1.5)
		hits[optic] = hit[0]
		player.queue_free()
		shooter.queue_free()
		await wait(0.1)
	expect(hits["smart_scope"] and not hits["scope"], "the first round: %s" % hits)


## Slowly up from where it looks, until what it says suits them.
func _raise_until(player: PlayerController, suits: Callable) -> void:
	await wait(0.1)
	for step: int in 900:
		if player.lands_at().is_finite() and suits.call(player.lands_at()):
			return
		player.look(player.rig.rotation.y, player.rig.rotation.x + 0.0004)
		await get_tree().physics_frame
	expect(false, "never found the right angle: it would land at %s" % to_local(player.lands_at()))


func _press(player: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)
