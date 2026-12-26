extends TestCase
## Stories 16.4 and 16.5: three kinds of drones, and what can go on them.

const HUD: PackedScene = preload("res://ui/hud.tscn")
const MICRO: StringName = &"drone_micro"
const STANDARD: StringName = &"drone"
const LONG: StringName = &"drone_long"
const NIGHT: float = 23.0
const NOON: float = 12.0
## Nobody hears or sees from one camp to the next.
const APART_M: float = 160.0


## A drone that hovers above a guard who listens, and more guards around.
class Camp:
	var drone: Drone
	var guards: Array[Operator] = []
	var is_heard: bool = false

	func marks() -> int:
		return guards.filter(func(guard: Operator) -> bool: return (guard.get_node("Tag") as Taggable).is_tagged).size()


## Story 16.4. Above the houses, nobody hears the small one. From 30 m up, the usual one sees the most of a camp without being
## heard. And only the big one can keep an eye on a place 200 m away, for more than three minutes.
func test_each_kind_does_one_thing_best() -> void:
	add_box(Vector3(500.0, 1.0, 700.0), Vector3(0.0, -0.5, 0.0))
	var low: Array[Camp] = []
	var high: Array[Camp] = []
	var far: Array[Drone] = []
	var spots: Array[Vector3] = []
	for kind: StringName in [MICRO, STANDARD, LONG] as Array[StringName]:
		var x: float = (low.size() - 1) * APART_M
		low.append(_camp(["%s 1" % kind], Vector3(x, 0.0, -250.0), 9.6))
		high.append(_camp(["%s 1" % kind], Vector3(x, 0.0, -80.0), 30.0, [12.0, 25.0, 32.0]))
		var one: Operator = add_operator(Vector3(x, 0.0, 300.0))
		one.carry(Loadout.from_words(["rifle", "pistol", "%s 1" % kind]))
		far.append(one.drone)
		spots.append(to_global(Vector3(x, 0.0, 100.0)))
	await wait(1.6)
	expect(low.map(func(camp: Camp) -> bool: return camp.is_heard) == [false, true, true], "from 10 m above, they hear %s" % [low.map(func(camp: Camp) -> bool: return camp.is_heard)])
	expect(high.map(func(camp: Camp) -> bool: return camp.is_heard) == [false, false, true], "from 30 m above, they hear %s" % [high.map(func(camp: Camp) -> bool: return camp.is_heard)])
	expect(high.map(func(camp: Camp) -> int: return camp.marks()) == [1, 3, 3], "from 30 m above, they mark %s" % [high.map(func(camp: Camp) -> int: return camp.marks())])
	var reaches: Array = range(3).map(func(i: int) -> bool: return far[i].spot_above(spots[i]) != Vector3.INF)
	expect(reaches == [false, false, true], "200 m away, they'd watch %s" % [reaches])
	var big: Drone = far[2]
	big.watch(big.spot_above(spots[2]))
	await until(func() -> bool: return big.global_position.distance_to(big.watches) < 1.0, 40.0)
	await wait(1.0)
	var left: float = big.battery * big.kind.battery_seconds
	expect(big.state == Drone.State.HOVERS and left > 180.0, "200 m away, it's %d and lasts %.0f more seconds" % [big.state, left])


func test_the_drone_in_the_pack_is_the_one_that_flies() -> void:
	add_floor()
	var one: Operator = add_operator()
	var sizes: Array[float] = []
	for kind: StringName in [MICRO, STANDARD, LONG] as Array[StringName]:
		one.carry(Loadout.from_words(["rifle", "pistol", "%s 1" % kind, "battery 2", "speaker 1"]))
		expect(one.drone.is_along and one.drone.kind == Drone.KINDS[kind] and one.drone.module == &"speaker" and one.drone.spares == 2, "%s doesn't come along" % kind)
		sizes.append((one.drone._model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_aabb().size.x)
	expect(sizes[0] < sizes[1] * 0.7 and sizes[2] > sizes[1] * 1.4, "they're %s m wide" % [sizes])
	one.carry(Loadout.from_words(["rifle", "pistol"]))
	expect(not one.drone.is_along and one.drone.module == &"", "it's still there")
	# One each, with one thing on it at most.
	for pack: Array in [["drone 1", "drone_micro 1"], ["speaker 1"], ["drone 1", "speaker 1", "pulse 1"], ["drone_long 2"]]:
		expect(Loadout.from_words(PackedStringArray(["rifle", "pistol"] + pack)) == null, "somebody can carry %s" % [pack])


## Story 16.5.
func test_a_night_camera_sees_as_far_as_by_day() -> void:
	add_box(Vector3(500.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0))
	var climate: Climate = add_climate(NIGHT)
	var without: Camp = _camp(["drone 1"], Vector3(-APART_M / 2.0, 0.0, 0.0), 10.0, [35.0])
	var camp: Camp = _camp(["drone 1", "night_camera 1"], Vector3(APART_M / 2.0, 0.0, 0.0), 10.0, [35.0])
	await wait(1.0)
	expect(without.marks() == 0 and camp.marks() == 1, "at night they mark %d and %d" % [without.marks(), camp.marks()])
	climate.fog = 1.0
	expect(is_equal_approx(camp.drone.sees_m(), camp.drone.kind.sees_m * Climate.SIGHT_IN_FOG), "it sees through fog, %.0f m" % camp.drone.sees_m())


## Behind leaves, in fog, and in smoke. Walls still hide people.
func test_a_thermal_camera_sees_through_everything_but_walls() -> void:
	add_box(Vector3(500.0, 1.0, 100.0), Vector3(0.0, -0.5, 0.0))
	add_climate(NOON).fog = 1.0
	var camps: Array[Camp] = []
	for pack: Array in [["drone 1"], ["drone 1", "thermal_camera 1"]]:
		var at: Vector3 = Vector3((camps.size() - 0.5) * APART_M, 0.0, 0.0)
		add_hiding_place(Vector3(3.0, 3.0, 3.0), at + Vector3(0.0, 1.5, -12.0))
		add_box(Vector3(6.0, 0.2, 6.0), at + Vector3(12.0, 6.0, 0.0)).collision_layer = Drone.TREETOPS
		add_box(Vector3(6.0, 0.2, 6.0), at + Vector3(-12.0, 3.0, 0.0))
		SmokeCloud.add(self, to_global(at + Vector3(0.0, 0.2, 12.0)))
		var camp: Camp = _camp(pack, at, 10.0)
		for spot: Vector3 in [Vector3(0.0, 0.0, -12.0), Vector3(12.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0), Vector3(0.0, 0.0, -36.0), Vector3(-12.0, 0.0, 0.0)] as Array[Vector3]:
			camp.guards.append(add_still_guard(at + spot))
		camps.append(camp)
	# The smoke has to spread first.
	for camp: Camp in camps:
		camp.drone.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(2.0)
	for camp: Camp in camps:
		camp.drone.process_mode = Node.PROCESS_MODE_INHERIT
	await wait(1.0)
	var marked: Array = camps.map(func(camp: Camp) -> Array: return camp.guards.map(func(guard: Operator) -> bool: return (guard.get_node("Tag") as Taggable).is_tagged))
	expect(marked[0] == [false, false, false, false, false], "a camera sees %s" % [marked[0]])
	expect(marked[1] == [true, true, true, true, false], "a thermal camera sees %s" % [marked[1]])


func test_a_speaker_lures_guards_away() -> void:
	add_ground(Vector2(130.0, 130.0))
	var near: EnemyAI = add_guard(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, -60.0))
	var far: EnemyAI = add_guard(Vector3(-40.0, 0.0, 30.0), Vector3(-40.0, 0.0, -60.0))
	var one: Operator = add_operator(Vector3(-55.0, 0.0, 55.0))
	var drone: Drone = _send_up(one, ["drone 1", "speaker 1"], Vector3(0.0, 40.0, 0.0))
	await wait(0.5)
	expect(near.state == EnemyAI.State.PATROL and far.state == EnemyAI.State.PATROL, "they hear the drone from down there")
	var spot: Vector3 = to_global(Vector3(20.0, 0.0, -20.0))
	expect(not drone.use_module(to_global(Vector3(0.0, 0.0, -62.0))), "it's heard from as far away as you like")
	expect(drone.use_module(spot) and not drone.use_module(spot), "it doesn't say anything, or never stops")
	await until(func() -> bool: return near.global_position().distance_to(spot) < 2.5, 20.0)
	expect(near.global_position().distance_to(spot) < 2.5, "the guard is %.0f m away from there" % near.global_position().distance_to(spot))
	expect(far.state == EnemyAI.State.PATROL, "somebody 78 m away comes, too")
	expect(drone.use_module(spot), "it only works once")


## From a height where nobody on the ground could shoot at it.
func test_a_pulse_turns_off_lamps_and_alarms_for_a_while() -> void:
	add_ground(Vector2(110.0, 110.0))
	var garrison: Garrison = Garrison.new()
	garrison.reinforcements = 0
	add_child(garrison)
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(10.0, 1.2, 0.0)
	garrison.add_child(alarm)
	var guard: EnemyAI = add_guard(Vector3(4.0, 0.0, 0.0), Vector3(4.0, 0.0, -50.0), garrison)
	var near: Lamp = add_lamp(Vector3(0.0, 4.0, 5.0))
	var far: Lamp = add_lamp(Vector3(0.0, 4.0, -45.0))
	var cut: Lamp = add_lamp(Vector3(5.0, 4.0, 5.0))
	var generator: Generator = Generator.new()
	generator.position = Vector3(-10.0, 0.0, 5.0)
	generator.lamps = [cut]
	garrison.add_child(generator)
	var drone: Drone = _send_up(add_operator(Vector3(-50.0, 0.0, 50.0)), ["drone 1", "pulse 1"], Vector3(0.0, 35.0, 0.0))
	await wait(0.3)
	var lit: Callable = func() -> Array: return [near, far, cut].map(func(lamp: Lamp) -> bool: return lamp.light_at(lamp.global_position + Vector3.DOWN) > 0.0)
	expect(lit.call() == [true, true, true], "before, they shine: %s" % [lit.call()])
	var before: float = drone.battery
	expect(drone.use_module(Vector3.INF), "it doesn't go off")
	await wait(0.1)
	expect(lit.call() == [false, true, false], "with it, they shine: %s" % [lit.call()])
	expect(before - drone.battery > 0.2, "it takes only %.0f%% of the battery" % ((before - drone.battery) * 100.0))
	guard.run_to(alarm)
	generator.stop()
	await wait(8.0)
	expect(not alarm.is_ringing and guard.global_position().distance_to(alarm.global_position) < 2.5, "the guard is %.0f m away, and it rings: %s" % [guard.global_position().distance_to(alarm.global_position), alarm.is_ringing])
	await wait(Pulse.SECONDS - 8.0 + 0.2)
	expect(lit.call() == [true, true, false], "afterwards they shine: %s" % [lit.call()])
	await until(func() -> bool: return alarm.is_ringing, 3.0)
	expect(alarm.is_ringing, "the guard has given up")
	expect(drone.use_module(Vector3.INF), "it isn't ready again after 20 s")
	await wait(0.1)
	# In a browser, a sound that's paused still counts as playing.
	expect(alarm.is_ringing and alarm._siren.stream_paused, "one that rings already goes on")


## It works with whatever key fires, and the display says so.
func test_whoever_flies_it_uses_it_with_the_trigger() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "speaker 1"]))
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	await wait(0.2)
	var fired: Array[Vector2] = []
	player.operator.fired.connect(fired.append)
	player.fly()
	player.drone.steer(Vector3.UP)
	await wait(1.5)
	player.drone.look(player.drone.rotation.y, -0.6)
	await wait(0.2)
	expect(_says(hud, "%s for speaker" % Settings.key_name(&"fire")), "doesn't say how it works")
	_pull_the_trigger(player)
	await wait(0.2)
	expect(player.drone.ready_in > 0.0 and fired.is_empty(), "nothing happens, or the rifle goes off")
	expect(_says(hud, "Speaker in %d s" % ceili(player.drone.ready_in)), "doesn't say when it works again")
	player.let_go_of_drone()
	await wait(0.2)
	expect(not _says(hud, "Speaker in"), "still says so without the drone")
	# Nothing on it, nothing to use.
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1"]))
	player.fly()
	await wait(0.2)
	_pull_the_trigger(player)
	expect(player.is_flying() and player.drone.ready_in == 0.0 and not _says(hud, "for speaker"), "uses something that isn't there")


## Whoever sets off a pulse wants to know whether it's of any use there.
func test_the_display_counts_what_a_pulse_would_reach() -> void:
	add_ground(Vector2(110.0, 110.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "pulse 1"]))
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	for at: Vector3 in [Vector3(10.0, 4.0, 0.0), Vector3(-10.0, 4.0, 0.0), Vector3(0.0, 4.0, 40.0)] as Array[Vector3]:
		add_lamp(at)
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(5.0, 1.2, 5.0)
	add_child(alarm)
	await wait(0.2)
	_send_up(player.operator, ["drone 1", "pulse 1"], Vector3(0.0, 30.0, 0.0))
	player.fly()
	await wait(0.2)
	expect(_says(hud, "%s for pulse, 3 below" % Settings.key_name(&"fire")), "doesn't count two lamps and an alarm")
	alarm.stop()
	await wait(0.1)
	expect(_says(hud, "for pulse, 2 below"), "counts an alarm that's cut")
	_pull_the_trigger(player)
	await wait(0.1)
	expect(_says(hud, "Pulse in"), "doesn't go off")


func test_a_thermal_camera_shows_whos_warm() -> void:
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	climate.hour = NOON
	add_child(climate)
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "thermal_camera 1"]))
	await wait(0.2)
	player.fly()
	await wait(0.2)
	expect(player.sees_warmth() and climate.view.shows_warmth, "it looks like any other camera")
	player.let_go_of_drone()
	await wait(0.2)
	expect(not player.sees_warmth() and not climate.view.shows_warmth, "it looks like that without the drone, too")


func _pull_the_trigger(player: PlayerController) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"fire"
	event.pressed = true
	player._unhandled_input(event)


func _says(hud: Hud, words: String) -> bool:
	return hud.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.is_visible_in_tree() and words.to_lower() in label.text.to_lower())


## Whoever has packed this stands next to a guard who listens, with their drone that high above. The other guards stand so far
## away from there.
func _camp(pack: Array, at: Vector3, high_m: float, away_m: Array[float] = []) -> Camp:
	var camp: Camp = Camp.new()
	add_senses(at).heard.connect(func(_from: Vector3, _is_loud: bool) -> void: camp.is_heard = true)
	for metres: float in away_m:
		camp.guards.append(add_still_guard(at + Vector3(metres, 0.0, 0.0)))
	camp.drone = _send_up(add_operator(at + Vector3(0.0, 0.0, 2.0)), pack, at + Vector3.UP * high_m)
	return camp


func _send_up(one: Operator, pack: Array, at: Vector3) -> Drone:
	one.carry(Loadout.from_words(PackedStringArray(["rifle", "pistol"] + pack)))
	one.drone.fly()
	one.drone.let_go()
	one.drone.global_position = to_global(at)
	return one.drone
