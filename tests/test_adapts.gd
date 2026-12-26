extends TestCase
## Milestone 17: what Red Horizon does about drones.

const HUD: PackedScene = preload("res://ui/hud.tscn")


## Story 17.1. Whoever has sent these is out of sight.
func test_a_drone_is_safe_35_m_up_but_not_15() -> void:
	add_floor()
	var low: Array[Drone] = []
	for z: float in [-300.0, -200.0, -100.0] as Array[float]:
		low.append(_above_a_patrol(Vector3(0.0, 0.0, z), 15.0))
	var high: Drone = _above_a_patrol(Vector3(0.0, 0.0, 100.0), 35.0)
	var fell_after: Array[float] = []
	for drone: Drone in low:
		drone.lost.connect(func() -> void: fell_after.append(Engine.get_physics_frames() / 60.0))
	var began: float = Engine.get_physics_frames() / 60.0
	await wait(60.0)
	expect(low.all(func(drone: Drone) -> bool: return drone.state == Drone.State.LOST and not drone.is_along), "after a minute at 15 m, only %d of 3 are gone" % fell_after.size())
	expect(fell_after.size() == 3 and fell_after[1] - began > 2.0, "they're gone after %s s, before anybody can do something about it" % [fell_after.map(func(at: float) -> float: return snappedf(at - began, 0.1))])
	expect(high.state == Drone.State.HOVERS and high.health.health == high.health.maximum, "it doesn't last a minute at 35 m")
	expect(_minds_near(high).all(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.PATROL), "they notice it 35 m up")


## They know that somebody is around, but not where, and nobody has been seen.
func test_guards_look_for_whoever_sent_the_drone() -> void:
	add_ground(Vector2(120.0, 120.0), [AABB(Vector3(-15.0, 0.0, 50.0), Vector3(30.0, 4.0, 1.0))])
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -50.0))
	var was: Array[EnemyAI.State] = []
	guard.changed_state.connect(func(_from: EnemyAI.State) -> void: was.append(guard.state))
	var shots: Array[Vector2] = []
	(guard.get_parent() as Operator).fired.connect(shots.append)
	var drone: Drone = _send_up(add_operator(Vector3(0.0, 0.0, 55.0)), Vector3(6.0, 12.0, 0.0))
	drone.health.damage_share = 0.0
	await until(func() -> bool: return shots.size() > 0, 6.0)
	expect(shots.size() > 0 and guard.state != EnemyAI.State.SEARCHING, "doesn't shoot, but is %d" % guard.state)
	drone.global_position.y += 40.0
	await wait(1.0)
	var before: int = shots.size()
	await wait(3.0)
	expect(shots.size() == before, "still shoots at the sky")
	expect(guard.state == EnemyAI.State.SEARCHING and EnemyAI.State.COMBAT not in was, "after that, the guard has been %s" % [was])


## Whoever may not leave their post looks for them as well, but down where people walk.
func test_a_guard_on_a_post_looks_for_them_on_the_ground() -> void:
	add_floor()
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -50.0))
	guard.holds_post = true
	var drone: Drone = _send_up(add_operator(Vector3(0.0, 0.0, 95.0)), Vector3(6.0, 12.0, -8.0))
	drone.health.damage_share = 0.0
	await until(func() -> bool: return guard._drone_seconds > 0.0, 6.0)
	drone.global_position.y += 40.0
	await until(func() -> bool: return guard.state == EnemyAI.State.SEARCHING, 3.0)
	await wait(2.0)
	var pitch: float = asin(-(guard.get_parent() as Operator).sight().basis.z.y)
	expect(guard.state == EnemyAI.State.SEARCHING and absf(pitch) < 0.35, "in state %d, it looks %.0f degrees up" % [guard.state, rad_to_deg(pitch)])


## They shoot at it, too, but that alone is no reason to drive away.
func test_an_officer_doesnt_run_from_a_drone() -> void:
	add_floor()
	var target: Target = Target.new()
	target.officer = (load("res://enemy/officer.tscn") as PackedScene).instantiate()
	add_child(target.officer)
	target.officer.aim_at = to_global(Vector3(0.0, 1.5, -50.0))
	target.car = to_global(Vector3(0.0, 0.0, 40.0))
	add_child(target)
	var shots: Array[Vector2] = []
	target.officer.fired.connect(shots.append)
	var one: Operator = add_operator(Vector3(0.0, 0.0, -90.0))
	one.remove_from_group(Operator.SQUAD)
	var drone: Drone = _send_up(one, Vector3(6.0, 12.0, 0.0))
	drone.health.damage_share = 0.0
	await until(func() -> bool: return shots.size() > 0, 8.0)
	drone.global_position.y += 40.0
	await wait(3.0)
	expect(shots.size() > 0 and target.note() == "" and target.state == Objective.State.OPEN, "after %d rounds, it says '%s'" % [shots.size(), target.note()])


## Whoever stands below a roof hears it, but can't see it.
func test_nobody_shoots_through_a_roof() -> void:
	add_floor()
	add_box(Vector3(12.0, 0.3, 12.0), Vector3(0.0, 3.4, 0.0))
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -50.0))
	guard.holds_post = true
	var shots: Array[Vector2] = []
	(guard.get_parent() as Operator).fired.connect(shots.append)
	_send_up(add_operator(Vector3(0.0, 0.0, 90.0)), Vector3(0.0, 14.0, 0.0))
	await wait(4.0)
	expect(shots.is_empty() and guard.state == EnemyAI.State.SUSPICIOUS, "fires %d rounds at the ceiling, or hears nothing" % shots.size())


func test_a_drone_thats_shot_down_is_gone_for_this_mission() -> void:
	add_floor()
	var squad: Squad = add_squad(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	var lines: Array[String] = []
	squad.said.connect(func(_who: Operator, line: String) -> void: lines.append(line))
	var refused: Array[String] = []
	player.refused.connect(func(_who: String, line: String) -> void: refused.append(line))
	await wait(0.2)
	player.fly()
	player.drone.steer(Vector3.UP)
	await wait(2.0)
	player.drone.health.take_damage(INF)
	await wait(0.1)
	expect(player.drone.state == Drone.State.LOST and not player.is_flying() and lines.size() == 1, "still flies, or they say %s" % [lines])
	await wait(3.0)
	expect(player.drone.visible and to_local(player.drone.global_position).y < 0.6, "it's still %.1f m up" % to_local(player.drone.global_position).y)
	player._press_drone_key()
	expect(refused.size() == 1 and not player.is_flying() and not player.drone.takes_battery(), "there's another one: %s" % [refused])
	# In the next mission they pack the same again.
	player.operator.carry(Loadout.from_words(squad.minds[0].who.usual))
	expect(player.drone.is_along and player.drone.state == Drone.State.PACKED and not player.drone.visible, "gone for good")
	player.fly()
	expect(player.is_flying() and player.drone.health.state == HealthComponent.State.UP, "it's broken for good")


## A drone in somebody's pack, or on the ground of another room, can't be hit.
func test_nothing_happens_to_a_drone_in_a_pack() -> void:
	add_floor()
	var one: Operator = add_operator(Vector3.ZERO)
	one.carry(Loadout.from_words(["rifle", "pistol", "drone 1"]))
	one.drone.global_position = to_global(Vector3(0.0, 2.0, 5.0))
	await wait(0.1)
	Explosion.set_off(one, to_global(Vector3(0.0, 2.0, 5.0)), 3.0, 1000.0)
	await wait(0.1)
	expect(one.drone.state == Drone.State.PACKED and one.drone.fly(), "it broke in the pack")


## From the map, every kind goes up to where nobody on the ground can hear it.
func test_a_drone_from_the_map_keeps_out_of_earshot() -> void:
	add_floor()
	var one: Operator = add_operator(Vector3.ZERO)
	for kind: StringName in Drone.KINDS:
		one.carry(Loadout.from_words(["rifle", "pistol", "%s 1" % kind]))
		var spot: Vector3 = to_local(one.drone.spot_above(to_global(Vector3(20.0, 0.0, 0.0))))
		expect(spot.y - 2.0 > one.drone.kind.carries_m, "%s goes %.0f m up, and is heard from %.0f m" % [kind, spot.y, one.drone.kind.carries_m])
		one.drone.fly()
		var around: float = one.drone.sees_around_m(to_global(spot))
		one.drone.come_home()
		await until(func() -> bool: return one.drone.state == Drone.State.PACKED, 3.0)
		expect(around > 25.0, "from there, %s only sees %.0f m around" % [kind, around])


## Whoever flies one sees how high it is, and whether that's too low.
func test_the_display_says_how_high_it_is() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	await wait(0.2)
	player.fly()
	var height: Label = hud.get_node("%Height")
	for metres: int in [15, 35] as Array[int]:
		player.drone.global_position = to_global(Vector3(0.0, metres, 0.0))
		await wait(0.1)
		expect(height.is_visible_in_tree() and height.text == "%d m up" % metres, "at %d m it says '%s'" % [metres, height.text])
		expect((height.modulate == Hud.WARNING) == (metres == 15), "at %d m it's %s" % [metres, height.modulate])


## Story 17.2. However somebody steers it, and however fast it is.
func test_a_drone_turns_back_at_the_edge_of_a_jammer() -> void:
	add_floor()
	var drones: Array[Drone] = []
	var jammers: Array[Jammer] = []
	var closest: Array[float] = [INF, INF, INF]
	for i: int in 3:
		jammers.append(_add_jammer(Vector3(0.0, 0.0, -300.0 + i * 200.0)))
		var one: Operator = add_operator(Vector3(0.0, 0.0, -220.0 + i * 200.0))
		one.carry(Loadout.from_words(["rifle", "pistol", "%s 1" % Drone.KINDS.keys()[i]]))
		drones.append(one.drone)
		one.drone.fly()
		one.drone.look(0.0, 0.0)
		one.drone.global_position.y += 12.0
		one.drone.steer(Vector3.FORWARD)
	for tick: int in 80:
		await wait(0.1)
		for i: int in 3:
			closest[i] = minf(closest[i], _flat_m(drones[i], jammers[i]))
			if tick == 50:
				drones[i].steer(Vector3(1.0, 0.0, -1.0))
	for i: int in 3:
		expect(closest[i] > Jammer.REACH_M and closest[i] < Jammer.REACH_M + 8.0, "%s gets to %.1f m from it" % [Drone.KINDS.keys()[i], closest[i]])
		expect(to_local(drones[i].global_position).x > 6.0 and drones[i].state == Drone.State.FLOWN, "nobody can fly %s along the edge" % Drone.KINDS.keys()[i])


## Not in its own eyes, and not for whoever looks through its camera.
func test_nothing_near_a_jammer_shows_up_for_a_drone() -> void:
	add_floor()
	var jammer: Jammer = _add_jammer(Vector3(0.0, 0.0, -60.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -60.0 + Jammer.REACH_M - 4.0))
	var player: PlayerController = add_player(Vector3(0.0, 0.0, 20.0))
	await wait(0.1)
	expect(jammer._tag.is_tagged, "nobody knows where it is")
	player.fly()
	player.drone.global_position = to_global(Vector3(0.0, 12.0, 0.0))
	player.drone.look(0.0, -0.75)
	await wait(1.5)
	var tag: Taggable = guard.get_node("Tag")
	expect(not player.drone.can_see(guard.middle()) and not tag.is_tagged, "the drone sees somebody there")
	expect(player.drone.spot_above(guard.global_position) == Vector3.INF, "it can be sent there")
	jammer.stop()
	expect(not jammer._tag.is_tagged and player.drone.spot_above(guard.global_position) != Vector3.INF, "it's off, and still keeps drones out")
	await wait(1.0)
	expect(player.drone.can_see(guard.middle()) and tag.is_tagged, "it's off, and nobody sees anything there")


## Sent to the other side and called home again, it flies around.
func test_a_drone_finds_its_way_around_a_jammer() -> void:
	add_floor()
	var jammer: Jammer = _add_jammer(Vector3(2.0, 0.0, -60.0))
	var one: Operator = add_operator(Vector3.ZERO)
	var closest: Array[float] = [INF]
	await wait(0.1)
	var spot: Vector3 = one.drone.spot_above(to_global(Vector3(0.0, 0.0, -115.0)))
	one.drone.watch(spot)
	var keeps_track: Callable = func() -> void: closest[0] = minf(closest[0], _flat_m(one.drone, jammer))
	await until(func() -> bool:
		keeps_track.call()
		return one.drone.global_position.distance_to(spot) < 0.5, 40.0)
	expect(one.drone.global_position.distance_to(spot) < 0.5, "it only gets to %s" % to_local(one.drone.global_position))
	one.drone.come_home()
	await until(func() -> bool:
		if one.drone.state != Drone.State.PACKED:
			keeps_track.call()
		return one.drone.state == Drone.State.PACKED, 40.0)
	expect(one.drone.state == Drone.State.PACKED, "it only gets home to %s" % to_local(one.drone.global_position))
	expect(closest[0] > Jammer.REACH_M, "it was only %.1f m away from it" % closest[0])


## Its operator is in there. It lands as close to them as it gets, and comes once somebody has cut the jammer.
func test_a_drone_waits_at_the_edge_for_whoever_went_in() -> void:
	add_floor()
	var jammer: Jammer = _add_jammer(Vector3(0.0, 0.0, -60.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	var refused: Array[String] = []
	player.refused.connect(func(_who: String, line: String) -> void: refused.append(line))
	await wait(0.1)
	var drone: Drone = player.drone
	drone.fly()
	drone.let_go()
	drone.global_position = to_global(Vector3(10.0, 12.0, 10.0))
	player.operator.global_position = to_global(Vector3(0.0, 0.0, -45.0))
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.WAITS, 15.0)
	await wait(2.0)
	var landed: Vector3 = drone.global_position
	expect(to_local(landed).y < 0.6 and absf(_flat_m(drone, jammer) - Jammer.REACH_M) < 4.0 and absf(to_local(landed).x) < 3.0, "it waits at %s" % to_local(landed))
	await wait(4.0)
	expect(drone.state == Drone.State.WAITS and drone.global_position.is_equal_approx(landed), "it doesn't stay there")
	jammer.stop()
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 12.0)
	expect(drone.state == Drone.State.PACKED, "it doesn't come when the jammer is off")
	# In there, nobody can send one up.
	var other: Jammer = _add_jammer(Vector3(0.0, 0.0, -60.0))
	player.fly()
	expect(not player.is_flying() and refused == (["Their jammer keeps it on the ground."] as Array[String]), "it flies, or somebody says %s" % [refused])
	other.stop()
	player.fly()
	expect(player.is_flying(), "it doesn't fly with the jammer off")


func test_somebody_can_be_sent_to_a_jammer() -> void:
	add_ground(Vector2(60.0, 60.0))
	var jammer: Jammer = _add_jammer(Vector3(0.0, 0.0, -8.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 14.0))
	await wait(0.3)
	squad.give(Squad.Order.MOVE, to_global(Vector3(0.0, 0.0, -6.8)), squad.minds[2])
	await until(func() -> bool: return not jammer.works, 20.0)
	expect(not jammer.works and squad.minds[1].doing() == "Following", "Kite is %s" % squad.minds[2].doing())


## Close to one, the picture breaks up, and the display says why.
func test_the_display_says_that_a_drone_is_jammed() -> void:
	add_floor()
	var jammer: Jammer = _add_jammer(Vector3(0.0, 0.0, -60.0))
	var player: PlayerController = add_player(Vector3(0.0, 0.0, 30.0))
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	await wait(0.2)
	player.fly()
	var text: Label = hud.get_node("%LensText")
	var picture: ShaderMaterial = (hud.get_node("%Lens") as Control).material
	var noise: Array[float] = []
	for away: float in [Jammer.FADES_M + 5.0, Jammer.FADES_M / 2.0, 1.0] as Array[float]:
		player.drone.global_position = to_global(Vector3(0.0, 12.0, -60.0 + Jammer.REACH_M + away))
		await wait(0.1)
		noise.append(picture.get_shader_parameter("noise"))
		expect((text.text == "Jammed") == (away < Jammer.FADES_M), "%.0f m from the edge it says %s" % [away, text.text])
	expect(noise[0] == 0.0 and noise[1] > 0.3 and noise[2] > 0.9, "the noise in the picture is %s" % [noise])
	jammer.stop()
	await wait(0.1)
	expect(picture.get_shader_parameter("noise") == 0.0, "and it stays")


## Story 17.3. It takes a moment, and then those around there come. After that it goes where they go.
func test_their_drone_calls_the_guards() -> void:
	add_ground(Vector2(60.0, 260.0))
	var garrison: Garrison = _add_garrison()
	var near: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -100.0), garrison)
	var far: EnemyAI = add_guard(Vector3(0.0, 0.0, -90.0), Vector3(0.0, 0.0, -200.0), garrison)
	var one: Operator = add_operator(Vector3(0.0, 0.0, 6.0))
	var sentinel: Sentinel = _add_sentinel(garrison, [Vector3(-24.0, 15.0, 6.0), Vector3(24.0, 15.0, 6.0)])
	var seen: Array[Operator] = []
	sentinel.saw.connect(seen.append)
	await wait(1.0)
	expect(sentinel.noticed.get(one, 1.0) == 0.0, "it sees somebody out of its light")
	await until(func() -> bool: return not seen.is_empty(), 12.0)
	await wait(0.3)
	expect(seen == ([one] as Array[Operator]) and sentinel.follows == one, "it has seen %s" % [seen])
	expect(near.state == EnemyAI.State.SEARCHING and near.goal.distance_to(one.global_position) < 1.0 and far.state == EnemyAI.State.PATROL, "the guards are %d and %d" % [near.state, far.state])
	near.process_mode = Node.PROCESS_MODE_DISABLED
	for step: int in 40:
		one.global_position += Vector3(0.0, 0.0, 1.0)
		await wait(0.2)
	expect(sentinel.follows == one and _flat(sentinel.global_position - one.global_position) < 12.0, "it lets somebody walk away, and is at %s" % to_local(sentinel.global_position))
	# Under a roof it loses them, and goes back to its round.
	add_box(Vector3(16.0, 0.3, 16.0), to_local(one.global_position) + Vector3.UP * 3.0)
	await until(func() -> bool: return sentinel.follows == null, 10.0)
	expect(sentinel.follows == null, "it sees through a roof")
	await until(func() -> bool: return to_local(sentinel.global_position).z < 10.0, 15.0)
	expect(to_local(sentinel.global_position).z < 10.0, "it doesn't go back, and is at %s" % to_local(sentinel.global_position))


## A roof, a bush, smoke and lying still all help. It hovers right above each of them.
func test_whoever_hides_from_their_drone_isnt_seen() -> void:
	add_floor()
	var garrison: Garrison = _add_garrison()
	var seen: Array[String] = []
	var ways: Array[String] = ["in the open", "under a roof", "lying still", "in smoke"]
	for i: int in ways.size():
		var at: Vector3 = Vector3(0.0, 0.0, -300.0 + i * 200.0)
		var one: Operator = add_operator(at)
		match ways[i]:
			"under a roof":
				add_box(Vector3(6.0, 0.3, 6.0), at + Vector3.UP * 3.0)
			"lying still":
				one.take_stance(Operator.Stance.PRONE)
			"in smoke":
				SmokeCloud.add(self, to_global(at))
		_add_sentinel(garrison, [at + Vector3.UP * 15.0]).saw.connect(func(_who: Operator) -> void: seen.append(ways[i]))
	await wait(12.0)
	expect("in the open" in seen and seen.all(func(way: String) -> bool: return way == "in the open"), "it sees somebody %s" % [seen])


## Story 18.1: whoever gets close to that light for the first time hears what helps, and only then.
func test_a_newcomer_learns_to_lie_still_in_their_light() -> void:
	add_ground(Vector2(60.0, 300.0))
	var player: PlayerController = add_player_for(add_squad(Vector3(0.0, 0.0, 120.0)))
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(0.0, 15.0, 0.0)])
	var lessons: Lessons = Lessons.new()
	lessons.player = player
	for lesson: StringName in Lessons.LESSONS:
		lessons.known[lesson] = lesson != &"their_light"
	lessons.known.erase(&"their_light")
	add_child(lessons)
	await wait(0.3)
	expect(not lessons.visible, "from far away, it says: %s" % lessons.words())
	player.operator.put_at(to_global(Vector3(0.0, 0.0, 28.0)), to_global(Vector3(0.0, 0.0, -200.0)))
	await wait(0.3)
	expect(lessons.visible and "lie still" in lessons.words().to_lower() and sentinel.follows == null, "next to it, it says \"%s\"" % lessons.words())
	player.operator.take_stance(Operator.Stance.PRONE)
	await wait(0.3)
	expect(lessons.known.has(&"their_light"), "never notices that they lie down")


## It falls, and one of them goes to look. Then nobody calls them any more.
func test_their_drone_can_be_shot() -> void:
	add_ground(Vector2(60.0, 200.0))
	var garrison: Garrison = _add_garrison()
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -70.0), Vector3(0.0, 0.0, -200.0), garrison)
	var one: Operator = add_operator(Vector3(0.0, 0.0, 40.0))
	one.carry(Loadout.from_words(["rifle suppressor", "pistol"]))
	var sentinel: Sentinel = _add_sentinel(garrison, [Vector3(0.0, 15.0, 0.0)])
	var rounds: Array[Vector2] = []
	one.fired.connect(rounds.append)
	one.aiming = true
	one.aim_at = sentinel.global_position
	await wait(1.0)
	while sentinel.works and rounds.size() < 10:
		one.trigger = true
		await wait(0.05)
		one.trigger = false
		await wait(0.3)
	expect(not sentinel.works and rounds.size() in [2, 3], "it takes %d rounds" % rounds.size())
	await wait(4.0)
	expect(guard.state == EnemyAI.State.SUSPICIOUS and guard.goal.distance_to(sentinel.global_position) < 3.0, "nobody goes to look: %d" % guard.state)
	expect(to_local(sentinel.global_position).y < 0.6 and sentinel.visible, "it's still %.1f m up" % to_local(sentinel.global_position).y)
	guard.process_mode = Node.PROCESS_MODE_DISABLED
	var seen: Array[Operator] = []
	sentinel.saw.connect(seen.append)
	one.global_position = to_global(Vector3(0.0, 0.0, 2.0))
	await wait(5.0)
	expect(seen.is_empty(), "it still sees people")


## For as long as a pulse lasts, it's blind and sits on the ground.
func test_a_pulse_brings_their_drone_down_for_a_while() -> void:
	add_floor()
	var one: Operator = add_operator(Vector3.ZERO)
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(0.0, 15.0, 0.0)])
	var seen: Array[Operator] = []
	sentinel.saw.connect(seen.append)
	await wait(0.3)
	Pulse.set_off(self, to_global(Vector3(10.0, 20.0, 0.0)))
	await wait(6.0)
	expect(to_local(sentinel.global_position).y < 1.0 and seen.is_empty(), "it's %.1f m up, and has seen %s" % [to_local(sentinel.global_position).y, seen])
	await wait(Pulse.SECONDS + 3.0)
	expect(sentinel.works and to_local(sentinel.global_position).y > 14.0 and one in seen, "with power it's %.1f m up, and has seen %s" % [to_local(sentinel.global_position).y, seen])


## Without an order they leave it alone until it follows somebody. When they may shoot, they don't wait for that.
func test_mates_shoot_at_their_drone() -> void:
	add_ground(Vector2(60.0, 60.0))
	var garrison: Garrison = _add_garrison()
	var squad: Squad = add_squad(Vector3.ZERO)
	var calls: Array[String] = []
	squad.called.connect(func(_who: Operator, what: String, _at: Vector3) -> void: calls.append(what))
	var sentinel: Sentinel = _add_sentinel(garrison, [Vector3(0.0, 15.0, -40.0)])
	await wait(4.0)
	expect(calls == (["one of their drones"] as Array[String]), "they call out %s" % [calls])
	expect(sentinel.health.health == sentinel.health.maximum, "they shoot without a reason")
	squad.give(Squad.Order.OPEN_FIRE)
	await until(func() -> bool: return not sentinel.works, 12.0)
	expect(not sentinel.works, "nobody hits it, it has %d left" % sentinel.health.health)
	squad.give(Squad.Order.REGROUP)
	# Until the last rounds have come down.
	await wait(1.0)
	var other: Sentinel = _add_sentinel(garrison, [Vector3(0.0, 15.0, -40.0)])
	await wait(3.0)
	expect(other.health.health == other.health.maximum, "they still shoot, although they follow again")
	other.follows = squad.leader
	await until(func() -> bool: return not other.works, 12.0)
	expect(not other.works, "it follows the leader, and they let it")


## Whoever it looks at sees that coming, and once it's sure, they've been seen.
func test_their_drone_shows_up_on_the_display() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	var mission: Mission = Mission.new()
	mission.squad = player.squad
	mission.extraction = Extraction.new()
	var garrison: Garrison = _add_garrison()
	var sentinel: Sentinel = _add_sentinel(garrison, [Vector3(0.0, 15.0, -3.0)])
	var awareness: Awareness = hud.find_children("*", "Awareness", true, false)[0]
	await until(func() -> bool: return not awareness.signs.is_empty(), 5.0)
	expect(awareness.signs.size() == 1 and awareness.signs[0].y < 1.0 and awareness.signs[0].z == 0.0, "the display shows %s" % [awareness.signs])
	await until(func() -> bool: return sentinel.follows != null, 6.0)
	await wait(0.1)
	expect(awareness.signs.size() == 1 and awareness.signs[0].z == 1.0, "once it follows them, the display shows %s" % [awareness.signs])
	sentinel.health.take_damage(INF)
	await wait(0.1)
	expect(awareness.signs.is_empty(), "it's gone, and still shows up")
	mission.extraction.free()
	mission.free()


## Whatever Region says about who steers them.
func test_no_drone_of_theirs_flies_without_the_uplink() -> void:
	add_floor()
	var one: Operator = add_operator(Vector3.ZERO)
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(0.0, 15.0, 0.0)])
	var seen: Array[Operator] = []
	sentinel.saw.connect(seen.append)
	sentinel.stay_down()
	sentinel.stay_down()
	await wait(4.0)
	expect(seen.is_empty() and not sentinel.is_visible_in_tree() and not sentinel.works and not sentinel._tag.is_in_group("taggables"), "it's there, and has seen %s" % [seen])
	var shots: Array[Object] = []
	one.hit.connect(func(what: Object, _at: Vector3) -> void: shots.append(what))
	one.aiming = true
	one.aim_at = to_global(Vector3(0.0, 15.0, 0.0))
	await wait(0.8)
	one.trigger = true
	await wait(0.3)
	one.trigger = false
	expect(shots.is_empty(), "rounds hit it")


## By night it has to light people up to see them, and guards see whoever stands in that light, too. Next to it, it's dark.
func test_their_drone_only_lights_up_what_it_looks_at() -> void:
	add_floor()
	add_climate(23.0)
	var below: Operator = add_operator(Vector3.ZERO)
	var beside: Operator = add_operator(Vector3(14.0, 0.0, 0.0))
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(0.0, 15.0, 0.0)])
	var seen: Array[Operator] = []
	sentinel.saw.connect(seen.append)
	await wait(1.0)
	expect(below.exposure.light > beside.exposure.light + 0.4, "there's %.2f light on whoever it looks at, and %.2f next to them" % [below.exposure.light, beside.exposure.light])
	await until(func() -> bool: return not seen.is_empty(), 6.0)
	expect(seen == ([below] as Array[Operator]), "it sees %s" % [seen])


func _add_garrison() -> Garrison:
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = 0
	add_child(garrison)
	return garrison


func _add_sentinel(garrison: Garrison, route: PackedVector3Array) -> Sentinel:
	var sentinel: Sentinel = Sentinel.new()
	sentinel.route = route
	garrison.add_child(sentinel)
	return sentinel


func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


func _add_jammer(at: Vector3) -> Jammer:
	var jammer: Jammer = Jammer.new()
	jammer.position = at
	add_child(jammer)
	return jammer


func _flat_m(drone: Drone, jammer: Jammer) -> float:
	return ((drone.global_position - jammer.global_position) * Vector3(1.0, 0.0, 1.0)).length()


func _above_a_patrol(at: Vector3, high_m: float) -> Drone:
	for i: int in 3:
		var guard: EnemyAI = add_guard(at + Vector3(i * 4.0 - 4.0, 0.0, 0.0), at + Vector3(i * 4.0 - 4.0, 0.0, -50.0))
		guard.gunner.luck.seed = 100 + i + roundi(at.z)
	var one: Operator = add_operator(at + Vector3(0.0, 0.0, 30.0))
	one.remove_from_group(Operator.SQUAD)
	return _send_up(one, at + Vector3.UP * high_m)


func _minds_near(drone: Drone) -> Array[EnemyAI]:
	var minds: Array[EnemyAI] = []
	for mind: Node in find_children("*", "EnemyAI", true, false):
		if (mind as EnemyAI).global_position().distance_to(drone.global_position) < 60.0:
			minds.append(mind)
	return minds


func _send_up(one: Operator, at: Vector3) -> Drone:
	one.carry(Loadout.from_words(["rifle", "pistol", "drone 1"]))
	one.drone.fly()
	one.drone.let_go()
	one.drone.global_position = to_global(at)
	return one.drone


## Whoever it follows can lead it behind a chimney, and from there the way back to its round isn't free.
func test_a_sentinel_gets_past_what_stands_in_its_way() -> void:
	add_ground(Vector2(80.0, 40.0))
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(-15.0, 15.0, 0.0), Vector3(15.0, 15.0, 0.0)])
	# Twelve metres higher than it flies, and exactly in the middle.
	add_box(Vector3(6.0, 27.0, 6.0), Vector3(0.0, 13.5, 0.0))
	var is_there: Callable = func() -> bool: return sentinel.position.distance_to(sentinel.route[1]) < 1.0
	await until(is_there, 40.0)
	expect(is_there.call(), "it still hangs at %s" % sentinel.position)


## After a pulse it takes off from wherever it came down, and that can be right next to a roof.
func test_a_sentinel_doesnt_get_stuck_below_a_roof() -> void:
	add_ground(Vector2(80.0, 40.0))
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(-12.0, 15.0, 0.0), Vector3(12.0, 15.0, 0.0)])
	add_box(Vector3(10.0, 0.3, 10.0), Vector3(0.0, 5.0, 0.0))
	sentinel.position = Vector3(-7.0, 0.5, 0.0)
	sentinel._next = 1
	var is_there: Callable = func() -> bool: return sentinel.position.distance_to(sentinel.route[1]) < 1.0
	await until(is_there, 30.0)
	expect(is_there.call(), "it hangs at %s" % sentinel.position)


## After pointing the same way for long, what was left to turn once got too small to have an axis, and every frame said so.
func test_their_light_can_stay_on_one_place_for_long() -> void:
	var sentinel: Sentinel = _add_sentinel(_add_garrison(), [Vector3(0.0, 15.0, 0.0)])
	sentinel.set_physics_process(false)
	sentinel._way = Vector3(0.2, -1.0, 0.0).normalized()
	for tick: int in 3000:
		sentinel._turn_light(1.0 / 60.0)
	expect(sentinel._way.is_equal_approx(Vector3.DOWN), "it points to %s" % sentinel._way)
