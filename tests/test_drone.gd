extends TestCase
## Milestone 11: a drone that stays up.

const HUD: PackedScene = preload("res://ui/hud.tscn")


## Story 11.1.
func test_one_key_sends_it_up_lets_go_and_calls_it_home() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.2)
	await _tap(player)
	expect(player.is_flying() and player.camera() == player.remote, "the key doesn't send it up")
	player.drone.steer(Vector3.UP)
	await wait(1.0)
	await _tap(player)
	expect(not player.is_flying() and player.camera() == player.rig.camera, "the key doesn't let go of it")
	expect(player.drone.state == Drone.State.HOVERS, "doesn't hover")
	await _tap(player)
	expect(player.is_flying(), "the key doesn't take the controls back")
	_press(player, true)
	await wait(PlayerController.CALLS_HOME_SECONDS + 0.1)
	_press(player, false)
	expect(not player.is_flying() and player.drone.state == Drone.State.RETURNS, "holding the key doesn't call it home")
	await until(func() -> bool: return player.drone.state == Drone.State.PACKED, 6.0)
	expect(player.drone.state == Drone.State.PACKED and not player.drone.visible, "never gets home")


func test_it_waits_where_you_leave_it() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var operator: Operator = player.operator
	await wait(0.2)
	player.fly()
	player.drone.steer(Vector3(0.0, 1.0, -0.6))
	await wait(3.0)
	operator.health.take_damage(20.0)
	await wait(0.6)
	expect(not player.is_flying() and player.camera() == player.rig.camera, "someone who gets shot keeps looking through the drone")
	var at: Vector3 = player.drone.global_position
	var battery: float = player.drone.battery
	expect(at.y > 8.0, "climbed only to %.1f m" % at.y)
	# With friends, opening the menu takes the player away, and coming back makes a new one.
	player.queue_free()
	operator.move = Vector3.RIGHT
	await wait(3.0)
	operator.move = Vector3.ZERO
	var back: PlayerController = _add_player_of(operator)
	expect(back.drone.state == Drone.State.HOVERS and back.drone.global_position.distance_to(at) < 0.2, "it isn't where you left it")
	expect(back.drone.battery < battery - 0.01 and back.drone.battery > battery - 0.05, "its battery went from %.3f to %.3f in 3 s" % [battery, back.drone.battery])
	back.fly()
	expect(back.is_flying(), "nobody can take it over again")


## Story 11.2.
func test_it_marks_whoever_comes_close() -> void:
	add_floor()
	var drone: Drone = add_operator(Vector3(0.0, 0.0, 60.0)).drone
	var guards: Dictionary[String, Operator] = {}
	guards["someone 33 m away"] = add_still_guard(Vector3(0.0, 0.0, -30.0))
	guards["someone 52 m away"] = add_still_guard(Vector3(0.0, 0.0, -50.0))
	guards["someone under a roof"] = add_still_guard(Vector3(15.0, 0.0, 0.0))
	add_box(Vector3(11.0, 0.3, 11.0), Vector3(15.0, 4.0, 0.0))
	guards["someone under a tree"] = add_still_guard(Vector3(-15.0, 0.0, 0.0))
	add_box(Vector3(9.0, 3.0, 9.0), Vector3(-15.0, 5.0, 0.0)).collision_layer = Drone.TREETOPS
	guards["someone in a bush"] = add_still_guard(Vector3(0.0, 0.0, 20.0))
	add_hiding_place(Vector3(3.0, 2.2, 3.0), Vector3(0.0, 1.1, 20.0))
	await wait(0.2)
	_send(drone, Vector3(0.0, 15.0, 0.0))
	await wait(1.0)
	for who: String in guards:
		expect(_is_marked(guards[who]) == (who == "someone 33 m away"), "%s is %s" % [who, "marked" if _is_marked(guards[who]) else "not marked"])
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 15.0)
	expect(_is_marked(guards["someone 33 m away"]), "the mark goes when the drone does")


func test_night_and_fog_shorten_its_sight() -> void:
	add_floor()
	var climate: Climate = add_climate(12.0)
	var drone: Drone = add_operator().drone
	expect(is_equal_approx(drone.sees_m(), Drone.KINDS[&"drone"].sees_m), "sees %.0f m by day" % drone.sees_m())
	climate.hour = 0.0
	expect(is_equal_approx(drone.sees_m(), Drone.KINDS[&"drone"].sees_m / 2.0), "sees %.0f m at night" % drone.sees_m())
	climate.hour = 12.0
	climate.fog = 1.0
	expect(is_equal_approx(drone.sees_m(), Drone.KINDS[&"drone"].sees_m * Climate.SIGHT_IN_FOG), "sees %.0f m in fog" % drone.sees_m())


## Story 11.3.
func test_flying_away_costs_twice() -> void:
	add_floor()
	var drone: Drone = add_operator().drone
	await wait(0.2)
	drone.fly()
	drone.steer(Vector3.UP)
	await wait(2.0)
	drone.steer(Vector3.ZERO)
	await wait(1.0)
	var before: float = drone.battery
	await wait(8.0)
	var hovering: float = before - drone.battery
	expect(absf(hovering - 8.0 / Drone.KINDS[&"drone"].battery_seconds) < 0.01, "hovering for 8 s takes %.1f%%" % (hovering * 100.0))
	before = drone.battery
	drone.steer(Vector3.FORWARD)
	await wait(8.0)
	var away: float = before - drone.battery
	expect(absf(away - 2.0 * hovering) < 0.015, "flying away for 8 s takes %.1f%%, and hovering %.1f%%" % [away * 100.0, hovering * 100.0])


func test_one_percent_is_enough_to_get_home() -> void:
	add_floor()
	# Something to climb over, a mast that's easily overlooked, and as far away as it can be.
	add_box(Vector3(40.0, 18.0, 6.0), Vector3(0.0, 9.0, -60.0))
	add_box(Vector3(0.3, 30.0, 0.3), Vector3(0.0, 15.0, -100.0))
	var drone: Drone = add_operator().drone
	await wait(0.2)
	_send(drone, Vector3(0.0, 2.0, -157.0))
	await wait(0.6)
	drone.charge = drone.charge - drone.battery + 0.012
	var seconds: float = 0.0
	while drone.state != Drone.State.PACKED and seconds < 45.0:
		await wait(0.1)
		seconds += 0.1
	expect(drone.state == Drone.State.PACKED, "gets no further than %s in %.0f s" % [to_local(drone.global_position), seconds])
	expect(drone.charge > 0.0 and drone.charge < 0.1, "gets home with %.1f%% in its battery" % (drone.charge * 100.0))


## Story 11.4.
func test_it_never_flies_higher_than_50_m() -> void:
	add_floor()
	var drone: Drone = add_operator().drone
	await wait(0.2)
	drone.fly()
	drone.steer(Vector3.UP)
	await wait(14.0)
	expect(absf(to_local(drone.global_position).y - 50.0) < 1.0, "it's %.1f m high" % to_local(drone.global_position).y)


func test_it_leaves_a_building_the_way_it_came() -> void:
	add_floor()
	# A room of 10 by 10 m with a roof, a door in its far side, and a wall inside to go around.
	_add_room(Vector3.ZERO, -4.0)
	add_box(Vector3(7.0, 4.0, 0.3), Vector3(-1.5, 2.0, 0.0))
	var drone: Drone = add_operator(Vector3(0.0, 0.0, 25.0)).drone
	await wait(0.2)
	drone.fly()
	for stop: Vector3 in [Vector3(9.0, 6.0, 20.0), Vector3(9.0, 1.6, -9.0), Vector3(-4.0, 1.6, -8.0), Vector3(-4.0, 1.6, -2.5), Vector3(3.6, 1.6, -2.0), Vector3(3.6, 1.6, 2.5), Vector3(-3.0, 1.6, 2.5)] as Array[Vector3]:
		await steer_to(drone, to_global(stop))
	expect(to_local(drone.global_position).distance_to(Vector3(-3.0, 1.6, 2.5)) < 1.0, "the test doesn't get in: %s" % to_local(drone.global_position))
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 25.0)
	expect(drone.state == Drone.State.PACKED, "gets no further than %s" % to_local(drone.global_position))


func test_it_waits_at_the_door_for_someone_indoors() -> void:
	add_ground(Vector2(80.0, 80.0), _room_at(Vector3.ZERO, 0.0))
	# Not in view from the door, or it would come right in.
	var operator: Operator = add_operator(Vector3(3.5, 0.0, -3.5))
	var drone: Drone = operator.drone
	await wait(0.3)
	_send(drone, Vector3(0.0, 12.0, 30.0))
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.WAITS, 15.0)
	await wait(0.4)
	var place: Vector3 = to_local(drone.global_position)
	expect(drone.state == Drone.State.WAITS and place.distance_to(Vector3(0.0, 0.0, -6.0)) < 2.0, "waits at %s instead of at the door" % place)
	expect(place.y < 0.5, "hangs in the air, %.1f m high" % place.y)
	var charge: float = drone.charge
	await wait(2.0)
	expect(drone.charge == charge, "waiting on the ground takes battery")
	operator.put_at(to_global(Vector3(0.0, 0.0, -9.0)), to_global(Vector3(0.0, 1.5, -50.0)))
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 4.0)
	expect(drone.state == Drone.State.PACKED, "doesn't come to someone who has walked out")


func test_it_goes_to_the_nearest_of_you_when_its_operator_is_dead() -> void:
	add_ground(Vector2(80.0, 140.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	for mate: SquadMate in squad.mates:
		mate.process_mode = Node.PROCESS_MODE_DISABLED
	var near: Operator = squad.mates[2].operator
	near.put_at(to_global(Vector3(0.0, 0.0, -30.0)), to_global(Vector3(0.0, 1.5, -90.0)))
	var drone: Drone = squad.leader.drone
	await wait(0.2)
	_send(drone, Vector3(0.0, 10.0, -50.0))
	squad.leader.health.take_damage(INF)
	squad.leader.health.bleed_out_left = 0.01
	await wait(4.0)
	expect(drone.state == Drone.State.HOVERS, "doesn't stay up when its operator dies")
	drone.charge = drone.charge - drone.battery + 0.005
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 12.0)
	expect(drone.state == Drone.State.PACKED and drone.global_position.distance_to(near.global_position) < 3.0, "ends up at %s" % to_local(drone.global_position))


func test_it_comes_home_when_you_walk_out_of_its_range() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var drone: Drone = operator.drone
	await wait(0.2)
	_send(drone, Vector3(0.0, 10.0, -120.0))
	await wait(1.0)
	expect(drone.state == Drone.State.HOVERS, "comes home from within its range")
	operator.put_at(to_global(Vector3(0.0, 0.0, 60.0)), to_global(Vector3(0.0, 1.5, -90.0)))
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 30.0)
	expect(drone.state == Drone.State.PACKED, "stays out there")


## Story 11.5.
func test_two_batteries_make_two_flights() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var drone: Drone = player.drone
	await wait(0.2)
	drone.charge = 0.05
	await wait(0.6)
	expect(not drone.fly(), "starts with an empty battery")
	_press(player, true)
	await wait(1.0)
	expect(player.operator.stance == Operator.Stance.CROUCH and not player.is_flying(), "doesn't kneel down for it")
	await wait(Drone.CHANGE_SECONDS - 0.7)
	_press(player, false)
	expect(drone.battery == 1.0 and drone.spares == 0, "%.0f%% in the battery, and %d spare ones" % [drone.battery * 100.0, drone.spares])
	await _tap(player)
	expect(player.is_flying(), "a new battery doesn't make a second flight")
	drone.come_home()
	await until(func() -> bool: return drone.state == Drone.State.PACKED, 5.0)
	drone.charge = 0.05
	await wait(0.6)
	_press(player, true)
	await wait(0.2)
	# Right away, because a line on the radio doesn't stay for long.
	expect(_lines_of(hud).any(func(line: String) -> bool: return "no spare" in line), "doesn't say why nothing happens: %s" % [_lines_of(hud)])
	await wait(Drone.CHANGE_SECONDS + 0.3)
	_press(player, false)
	expect(not player.is_flying() and drone.battery < 0.1, "there's a third battery")


func test_a_hit_interrupts_a_change_of_battery() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.2)
	player.drone.charge = 0.05
	await wait(0.6)
	_press(player, true)
	await wait(Drone.CHANGE_SECONDS / 2.0)
	player.operator.health.take_damage(10.0)
	await wait(Drone.CHANGE_SECONDS)
	expect(player.drone.battery < 0.1, "goes on changing the battery while being shot")
	expect(player.operator.used_seconds == 0.0, "is still busy")
	_press(player, false)
	_press(player, true)
	await wait(Drone.CHANGE_SECONDS + 0.3)
	expect(player.drone.battery == 1.0, "can't try again")


func test_the_display_says_how_much_is_left() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var drone: Drone = player.drone
	await wait(0.2)
	expect("100%  150 s" in _texts(hud) and "+1" in _texts(hud), "shows %s" % [_texts(hud)])
	player.fly()
	drone.steer(Vector3.UP)
	await wait(1.0)
	player.let_go_of_drone()
	drone.charge = 0.5
	await wait(0.6)
	var wanted: String = "%d%%  %d s" % [ceili(drone.battery * 100.0), roundi(drone.battery * Drone.KINDS[&"drone"].battery_seconds)]
	expect(wanted in _texts(hud) and drone.battery < 0.5 and drone.battery > 0.46, "shows %s instead of %s" % [_texts(hud), wanted])
	drone.charge = 0.21
	await wait(1.0)
	expect(_lines_of(hud).any(func(line: String) -> bool: return "20%" in line), "doesn't warn: %s" % [_lines_of(hud)])


## Story 14.6: it only goes back to where it was sent if somebody gives it another battery.
func test_the_display_asks_for_a_new_battery() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	await wait(0.2)
	player.drone.watch(to_global(Vector3(0.0, 6.0, -5.0)))
	await wait(2.5)
	player.drone.charge = player.drone.charge - player.drone.battery + 0.01
	await until(func() -> bool: return player.drone.state == Drone.State.PACKED, 12.0)
	await wait(0.3)
	expect(_lines_of(hud).any(func(line: String) -> bool: return "Hold %s" % Settings.key_name(&"drone") in line), "doesn't say what it needs: %s" % [_lines_of(hud)])
	expect(not _lines_of(hud).any(func(line: String) -> bool: return "Landed" in line), "says that it landed somewhere else: %s" % [_lines_of(hud)])


## What a mate's drone finds is worth a beep, too, or nobody would notice.
func test_a_mates_drone_beeps_as_well() -> void:
	add_floor()
	var squad: Squad = add_squad(Vector3.ZERO)
	add_player_for(squad)
	var ear: Ear = Ear.new()
	add_child(ear)
	await wait(0.2)
	ear.heard.clear()
	squad.minds[2].operator.drone.marked.emit(null)
	expect(ear.heard == ([&"tag"] as Array[StringName]), "they hear %s" % [ear.heard])


## Hears every beep.
class Ear:
	extends Node

	var heard: Array[StringName] = []

	func _ready() -> void:
		add_to_group("beepers")

	func add(what: StringName, _decibels: float, _bus: StringName) -> void:
		heard.append(what)


## One that hovers there already.
func _send(drone: Drone, at: Vector3) -> void:
	drone.fly()
	drone.let_go()
	drone.global_position = to_global(at)


## Four walls and a roof, 10 by 10 m and 4 m high, with a door in the wall at -z.
func _room_at(at: Vector3, door_x: float) -> Array[AABB]:
	var parts: Array[AABB] = [
		AABB(at + Vector3(-5.0, 0.0, 4.7), Vector3(10.0, 4.0, 0.3)), AABB(at + Vector3(-5.0, 0.0, -5.0), Vector3(0.3, 4.0, 10.0)),
		AABB(at + Vector3(4.7, 0.0, -5.0), Vector3(0.3, 4.0, 10.0)), AABB(at + Vector3(-5.0, 4.0, -5.0), Vector3(10.0, 0.3, 10.0)),
		AABB(at + Vector3(-5.0, 0.0, -5.0), Vector3(door_x - 1.0 + 5.0, 4.0, 0.3)), AABB(at + Vector3(door_x + 1.0, 0.0, -5.0), Vector3(5.0 - door_x - 1.0, 4.0, 0.3))]
	return parts.filter(func(part: AABB) -> bool: return part.has_volume())


func _add_room(at: Vector3, door_x: float) -> void:
	for part: AABB in _room_at(at, door_x):
		add_box(part.size, part.get_center())


func _add_player_of(operator: Operator) -> PlayerController:
	var player: PlayerController = PLAYER.instantiate()
	player.operator = operator
	add_child(player)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	return player


func _press(player: PlayerController, is_down: bool) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"drone"
	event.pressed = is_down
	player._unhandled_input(event)


func _tap(player: PlayerController) -> void:
	_press(player, true)
	await wait(0.1)
	_press(player, false)
	await wait(0.1)


func _is_marked(guard: Operator) -> bool:
	return (guard.get_node("Tag") as Taggable).is_tagged


func _add_hud(player: PlayerController) -> Hud:
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	return hud


func _texts(hud: Hud) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label: Label in hud.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			texts.append(label.text)
	return texts


func _lines_of(hud: Hud) -> Array[String]:
	var lines: Array[String] = []
	for label: Label in hud.radio.get_children():
		if not label.is_queued_for_deletion():
			lines.append(label.text)
	return lines
