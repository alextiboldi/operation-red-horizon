extends FlowCase
## Milestone 13: the map that the player plans on. There's only one mouse, so each of these tests has a process of its own.

const HUD: PackedScene = preload("res://ui/hud.tscn")
const WIDE_M: float = 120.0
const HOME: Vector3 = Vector3(0.0, 0.0, 34.0)
const ROCK: Vector3 = Vector3(18.0, 0.0, -8.0)
const GATE: Vector3 = Vector3(-14.0, 0.0, -34.0)
## Too thin to stand on.
const WALL: AABB = AABB(Vector3(-20.0, 0.0, 8.0), Vector3(30.0, 3.0, 0.7))

var stage: Stage
var player: PlayerController
var hud: Hud
var ash: SquadMate
var vega: SquadMate


## Story 13.1, as it says there: with nothing but the map.
func test_vega_goes_to_the_rock_lies_down_and_watches_the_gate() -> void:
	await _open_the_map()
	await tap(&"pick_3")
	expect(planner.whom == vega, "3 isn't Vega")
	await _point_at(ROCK)
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at(GATE)
	await _mouse(MOUSE_BUTTON_LEFT, false)
	await _click_on(planner.stances[Operator.Stance.PRONE])
	await tap(&"map")
	expect(not player.is_reading_map and not planner.visible, "the map stays open")
	expect(ash.steps().is_empty() and vega.steps().size() == 1, "sends the wrong one, or not at all")
	await until(func() -> bool: return vega.post != null and vega.is_in_place(), 40.0)
	await wait(2.0)
	expect(to_local(vega.operator.global_position).distance_to(ROCK) < 2.5, "she's at %s" % to_local(vega.operator.global_position))
	expect(vega.operator.stance == Operator.Stance.PRONE, "she doesn't lie down")
	var worst: float = 0.0
	for i: int in 30:
		await wait(0.1)
		var sight: Transform3D = vega.operator.sight()
		worst = maxf(worst, (-sight.basis.z).angle_to(to_global(GATE) + Vector3.UP - sight.origin))
	expect(worst < deg_to_rad(15.0), "looks up to %.0f° past the gate" % rad_to_deg(worst))


func test_the_cursor_turns_red_where_nobody_can_walk() -> void:
	await _open_the_map([WALL] as Array[AABB])
	await tap(&"pick_3")
	for place: Array in [[ROCK, false], [WALL.get_center(), true], [GATE, false], [Vector3(0.0, 0.0, 59.0), true]]:
		await _point_at(place[0])
		expect(planner.is_blocked == place[1], "at %s, it's %s" % [place[0], "red" if planner.is_blocked else "as usual"])
		var before: int = vega.steps().size()
		await _click()
		expect(vega.steps().size() == before + int(not place[1]), "a click at %s makes %d steps" % [place[0], vega.steps().size() - before])


func test_a_step_can_be_moved_and_aimed_and_removed() -> void:
	await _open_the_map()
	await tap(&"pick_3")
	for place: Vector3 in [Vector3(10.0, 0.0, 20.0), ROCK] as Array[Vector3]:
		await _point_at(place)
		await _click()
	var steps: Array[Step] = vega.steps()
	expect(steps.size() == 2 and planner.number == 1, "two clicks make %d steps" % steps.size())
	expect(not steps[1].is_aimed and (steps[1].looks_at - steps[1].at).normalized().dot(steps[0].at.direction_to(steps[1].at)) > 0.95, "an arrow that nobody aims doesn't point ahead")
	# Its dot, then the end of its arrow.
	await _drag(steps[1].at, to_global(GATE))
	steps = vega.steps()
	expect(steps.size() == 2 and to_local(steps[1].at).distance_to(GATE) < 1.0, "it doesn't move: %s" % to_local(steps[1].at))
	await _drag(steps[1].looks_at, to_global(ROCK))
	steps = vega.steps()
	expect(steps.size() == 2 and steps[1].is_aimed and to_local(steps[1].looks_at).distance_to(ROCK) < 2.0, "its arrow points at %s" % to_local(steps[1].looks_at))
	expect(to_local(steps[1].at).distance_to(GATE) < 1.0, "aiming moves the step")
	# Whoever only clicks a dot doesn't move it.
	await _point_at(to_local(steps[0].at) + Vector3(0.6, 0.0, 0.0))
	await _click()
	expect(planner.number == 0 and vega.steps()[0].at == steps[0].at, "a click on the first doesn't just pick it")
	await _mouse(MOUSE_BUTTON_RIGHT, true)
	await _mouse(MOUSE_BUTTON_RIGHT, false)
	expect(vega.steps().size() == 1 and to_local(vega.steps()[0].at).distance_to(GATE) < 1.0, "the right button doesn't remove it")
	await _click_on(planner.remove)
	expect(vega.steps().size() == 1, "with nothing picked, the button removes something")
	await _point_at(GATE)
	await _click()
	await _click_on(planner.remove)
	expect(vega.steps().is_empty(), "the button doesn't remove it")


## Close to the edge, an arrow would end where the cursor can't take hold of it.
func test_every_arrow_ends_on_the_map() -> void:
	await _open_the_map()
	await tap(&"pick_3")
	await _point_at(Vector3(-48.0, 0.0, -20.0))
	await _click()
	var step: Step = vega.steps()[0]
	var end: Vector2 = planner.map.end_of(step)
	expect(planner.map.to_map(step.looks_at).x < 0.0 and Rect2(Vector2.ZERO, planner.map.size).has_point(end), "it ends at %s" % end)
	expect(absf((end - planner.map.to_map(step.at)).angle_to(planner.map.to_map(step.looks_at) - planner.map.to_map(step.at))) < 0.01, "and points somewhere else")
	await _move_to(planner.map.global_position + end)
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at(ROCK)
	await _mouse(MOUSE_BUTTON_LEFT, false)
	expect(vega.steps().size() == 1 and to_local(vega.steps()[0].looks_at).distance_to(ROCK) < 2.0, "nobody can turn it")


func test_the_panel_is_about_this_step_and_the_next() -> void:
	await _open_the_map()
	await tap(&"pick_3")
	await _point_at(ROCK)
	await _click()
	await _click_on(planner.speeds[Step.Speed.SNEAK])
	await _click_on(planner.fires[Squad.Fire.HOLD])
	await _click_on(planner.waits)
	var first: Step = vega.steps()[0]
	expect(first.speed == Step.Speed.SNEAK and first.fire == Squad.Fire.HOLD and first.waits and first.stance == Operator.Stance.STAND, "the buttons don't change it")
	await _point_at(GATE)
	await _click()
	var second: Step = vega.steps()[1]
	expect(second.speed == Step.Speed.SNEAK and second.fire == Squad.Fire.HOLD and not second.waits, "the next doesn't begin the same way")
	await _click_on(planner.speeds[Step.Speed.RUN])
	expect(vega.steps()[0].speed == Step.Speed.SNEAK and vega.steps()[1].speed == Step.Speed.RUN, "changes the wrong one")
	expect(planner.speeds[Step.Speed.RUN].button_pressed and not planner.waits.button_pressed, "the panel doesn't show the second")
	await _point_at(ROCK)
	await _click()
	expect(planner.speeds[Step.Speed.SNEAK].button_pressed and planner.waits.button_pressed, "the panel doesn't show the first again")
	for i: int in 9:
		await _point_at(Vector3(-30.0 + i * 5.0, 0.0, 24.0))
		await _click()
	expect(vega.steps().size() == Step.MOST, "makes %d steps" % vega.steps().size())


func test_go_works_from_the_map() -> void:
	await _open_the_map()
	for i: int in 3:
		await tap(PlayerController.PICKS[i])
		await _point_at(Vector3(i * 12.0 - 12.0, 0.0, 10.0))
		await _click()
		await _click_on(planner.waits)
	var gone: Callable = func() -> Array: return stage.squad.mates.map(func(mate: SquadMate) -> bool: return mate.post != null)
	expect(gone.call() == [false, false, false], "somebody doesn't wait: %s" % [gone.call()])
	await tap(&"go")
	expect(gone.call() == [false, false, true], "with Vega picked, \"Go\" is for %s" % [gone.call()])
	await tap(&"pick_3")
	await tap(&"go")
	expect(gone.call() == [true, true, true], "with nobody picked, \"Go\" is for %s" % [gone.call()])


## Story 13.3, as it says there, in the real headquarters.
func test_one_goes_to_the_data_core_and_another_right_below_it() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	stage = game.stage
	for guard: Node in get_tree().get_nodes_in_group("guards"):
		guard.process_mode = Node.PROCESS_MODE_DISABLED
	var kite: SquadMate = stage.squad.mates[1]
	vega = stage.squad.mates[2]
	for mate: SquadMate in [kite, vega] as Array[SquadMate]:
		var near: Vector3 = mate.path.nearest_to(stage.to_global(Vector3(-16.0 + stage.squad.rank_of(mate) * 2.0, 0.0, -4.0)))
		mate.operator.put_at(near, near + Vector3.FORWARD)
	planner = game.hud.planner
	await tap(&"map")
	await tap(&"pick_3")
	var core: Vector3 = stage.level.objectives[0].place()
	await _point_at_in_the_world(core + Vector3.LEFT * 5.0)
	expect(planner.is_blocked and planner.map.floor_ == null, "from above, somebody can stand on the roof")
	await _point_at_in_the_world(core)
	expect(not planner.is_blocked and planner.map.offer == "Take the data", "and nobody can be sent for the data")
	await _mouse(MOUSE_BUTTON_WHEEL_DOWN, true)
	expect(planner.map.floor_ != null and planner.map.floor_.title == "Upstairs", "the wheel leads to %s" % (planner.map.floor_.title if planner.map.floor_ else "nothing"))
	await _point_at_in_the_world(core)
	await _click()
	await tap(&"pick_2")
	await wait(0.3)
	await _mouse(MOUSE_BUTTON_WHEEL_DOWN, true)
	expect(planner.map.floor_.title == "Ground floor", "and then to %s" % planner.map.floor_.title)
	await _point_at_in_the_world(core)
	await _click()
	expect(vega.steps().size() == 1 and kite.steps().size() == 1, "Vega has %d steps, and Kite has %d" % [vega.steps().size(), kite.steps().size()])
	var above: Vector3 = vega.steps()[0].at
	var below: Vector3 = kite.steps()[0].at
	expect(absf(above.y - below.y - Level.STOREY) < 0.3 and Vector2(above.x - below.x, above.z - below.z).length() < 1.0, "they go to %s and %s" % [stage.to_local(above), stage.to_local(below)])
	# Up again and out, where both are in sight.
	for i: int in 2:
		await wait(0.3)
		await _mouse(MOUSE_BUTTON_WHEEL_UP, true)
	expect(planner.map.floor_ == null, "the wheel doesn't lead out again")
	await tap(&"map")
	await until(func() -> bool: return vega.is_in_place() and kite.is_in_place(), 45.0)
	expect(vega.operator.global_position.distance_to(above) < 2.0 and kite.operator.global_position.distance_to(below) < 2.0, "they're at %s and %s" % [stage.to_local(vega.operator.global_position), stage.to_local(kite.operator.global_position)])


## Story 13.5, as it says there: red in front of the wall, and white once it's behind it.
func test_a_red_stretch_turns_white_behind_the_wall() -> void:
	await _open_the_map([WALL] as Array[AABB])
	var guard: Operator = add_guard(Vector3(-5.0, 0.0, -20.0), Vector3(-5.0, 0.0, -70.0), stage.level.garrison).get_parent()
	guard.get_node("EnemyAI").process_mode = Node.PROCESS_MODE_DISABLED
	await tap(&"pick_3")
	await _point_at(ROCK)
	await _click()
	await wait(0.4)
	var route: Route = planner.map.route_to(vega.steps()[0])
	expect(route.rounds > 0 and not route.is_seen_anywhere(), "it's red although nobody has found the guard")
	(guard.get_node("Tag") as Taggable).is_tagged = true
	await wait(0.4)
	expect(route.is_seen_there and route.seen[-1] == 1 and route.seen[0] == 0, "in front of the guard, it's %s" % [route.seen])
	expect(planner.map.trouble_with(vega.steps()[0]) == "In sight of a guard", "it says '%s'" % planner.map.trouble_with(vega.steps()[0]))
	await _drag(vega.steps()[0].at, to_global(Vector3(-5.0, 0.0, 20.0)))
	await wait(0.4)
	route = planner.map.route_to(vega.steps()[0])
	expect(route.rounds > 0 and not route.is_seen_anywhere(), "behind the wall, it's still red: %s" % [route.seen])
	expect(planner.map.trouble_with(vega.steps()[0]) == "", "and says '%s'" % planner.map.trouble_with(vega.steps()[0]))


## Nor may anybody shoot past a friend.
func test_an_arrow_at_a_friend_is_red() -> void:
	await _open_the_map()
	await tap(&"pick_1")
	await _point_at(Vector3(-14.0, 0.0, -10.0))
	await _click()
	await tap(&"pick_3")
	await _point_at(ROCK)
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at(Vector3(-5.0, 0.0, -9.5))
	await _mouse(MOUSE_BUTTON_LEFT, false)
	await wait(0.4)
	expect(planner.map.route_to(vega.steps()[0]).is_friend_in_front, "nobody notices Ash")
	expect(planner.map.trouble_with(vega.steps()[0]) == "A friend is in the line of fire", "it says '%s'" % planner.map.trouble_with(vega.steps()[0]))
	await _drag(vega.steps()[0].looks_at, to_global(GATE))
	await wait(0.4)
	expect(not planner.map.route_to(vega.steps()[0]).is_friend_in_front, "Ash isn't there")


## Story 13.4, as it says there: planned before anyone is there, and all it takes then is one "Go".
func test_a_plan_from_the_briefing_leads_to_three_sides() -> void:
	await begin()
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	game._show_briefing()
	await wait(0.2)
	press("Plan the routes")
	await wait(0.2)
	expect(shown() == "PlanScreen", "leads to %s" % shown())
	planner = game._screen.planner
	stage = game.stage
	var sides: Array[Vector3] = [Vector3(-45.0, 0.0, -2.0), Vector3(-6.0, 0.0, 38.0), Vector3(-24.0, 0.0, -37.0)]
	for i: int in 3:
		await tap(PlayerController.PICKS[i])
		click(planner.speeds[Step.Speed.RUN])
		await wait(0.1)
		await _click_there(sides[i])
	await _click_there(sides[2] + Vector3(6.0, 0.0, 0.0))
	expect(stage.squad.mates.map(func(mate: SquadMate) -> int: return mate.steps().size()) == [1, 1, 2], "it's a plan with %s steps" % [stage.squad.mates.map(func(mate: SquadMate) -> int: return mate.steps().size())])
	expect(planner.waits.disabled == false, "the second step can't wait")
	var way_in: PackedVector3Array = stage.level.entries[game.plan.way_in]
	expect(planner.map.start_of(stage.squad.mates[0]).distance_to(stage.to_global(way_in[-1])) < 0.1, "it doesn't start at the way in")
	press("Done")
	await wait(0.2)
	expect(shown() == "Briefing", "\"Done\" leads to %s" % shown())
	# Still there with a new attempt, and with another way in.
	game._start_over()
	await until(func() -> bool: return game.stage != stage and game.stage.is_prepared, 20.0)
	await wait(0.2)
	stage = game.stage
	press("Deploy")
	await wait(0.2)
	stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	for guard: Node in get_tree().get_nodes_in_group("guards"):
		guard.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(1.0)
	expect(stage.squad.mates.all(func(mate: SquadMate) -> bool: return mate.post == null and mate.doing() == "Following"), "somebody doesn't wait for \"Go\"")
	await tap(&"go")
	await until(func() -> bool: return stage.squad.mates.all(func(mate: SquadMate) -> bool: return mate.post != null and mate.plan.is_empty() and mate.is_in_place()), 60.0)
	sides[2].x += 6.0
	for i: int in 3:
		var at: Vector3 = stage.to_local(stage.squad.mates[i].operator.global_position)
		expect(Vector2(at.x - sides[i].x, at.z - sides[i].z).length() < 3.0, "%s is at %s, not at %s" % [stage.squad.mates[i].operator.call_sign, at, sides[i]])


## A plan belongs to its place.
func test_another_mission_needs_another_plan() -> void:
	var plan: Plan = Plan.new()
	plan.routes[1] = [PackedVector3Array(), PackedByteArray()]
	plan.level = &"forest"
	expect(plan.routes.size() == 1, "it's gone, although it's the same place")
	plan.level = &"valley"
	expect(plan.routes.is_empty(), "it's for another place")


## With friends, time goes on behind it.
func test_the_mouse_belongs_to_the_map_while_its_open() -> void:
	await _open_the_map()
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "pulse 1"]))
	player.fly()
	var used: Array[Vector3] = []
	player.drone.used_module.connect(used.append)
	await wait(0.5)
	expect(player.is_flying() and player.is_reading_map and player.drone.may_use_module(Vector3.INF), "the pulse isn't ready")
	await _move_to(Vector2(3.0, 3.0))
	await _click()
	expect(used.is_empty(), "a click next to the map sets off the pulse")


## Most of the time people only want to see where they are.
func test_a_click_sends_nobody_until_somebody_is_picked() -> void:
	await _open_the_map()
	await _point_at(ROCK)
	await _click()
	expect(stage.squad.minds.all(func(mind: SquadMate) -> bool: return mind.steps().is_empty()), "sends somebody")
	await _point_at(to_local(ash.operator.global_position))
	await _click()
	expect(planner.whom == ash, "a click on Ash doesn't pick them")
	expect(ash.steps().is_empty(), "the click that picks Ash also sends them off")
	await _click_on(planner.people[2])
	expect(planner.whom == vega, "nor does her button pick Vega")
	await tap(&"pick_3")
	expect(planner.whom == null, "the same number again doesn't let go of her")


## Story 18.1: the hint about the map is gone once it's open, so it says itself how to send somebody.
func test_the_map_says_what_to_do_next() -> void:
	await _open_the_map()
	expect(says_here("Pick somebody") and not says_here("Click where"), "nobody is picked, and it says \"%s\"" % planner.job.text)
	planner._pick(vega)
	await wait(0.1)
	expect(says_here("Click where to go"), "with Vega picked, it says \"%s\"" % planner.job.text)
	await _point_at(ROCK)
	await _click()
	expect(vega.steps().size() == 1 and says_here("Drag the arrow to what to watch"), "with the first step, it says \"%s\"" % planner.job.text)
	await _move_to(planner.map.global_position + planner.map.end_of(vega.steps()[0]))
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at(GATE)
	await _mouse(MOUSE_BUTTON_LEFT, false)
	expect(vega.steps()[0].is_aimed and not says_here("Drag the arrow") and not says_here("Click where"), "once that's done, it still says \"%s\"" % planner.job.text)


## Story 14.3: whatever is marked can be clicked on, even where nobody could stand, and they see to it.
## With friends, the panel is a little higher, and the map used to grow along with it, right under the cursor.
func test_the_map_stays_as_large_as_it_is() -> void:
	await _open_the_map()
	var before: Rect2 = planner.map.get_global_rect()
	planner.job.add_sibling(Kit.space(60.0))
	await tap(&"pick_3")
	await _point_at(ROCK)
	await _click()
	await wait(0.1)
	expect(says_here("Drag the arrow") and planner.map.get_global_rect() == before, "it was at %s, and is at %s" % [before, planner.map.get_global_rect()])


func test_a_click_on_an_alarm_sends_somebody_to_cut_it() -> void:
	await _open_the_map([WALL] as Array[AABB])
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(2.0, 1.5, 8.8)
	stage.add_child(alarm)
	await tap(&"pick_3")
	await _point_at(Vector3(2.0, 0.0, 8.4))
	expect(planner.is_blocked, "gives away an alarm that nobody has found")
	(alarm.find_children("*", "Taggable", true, false)[0] as Taggable).is_tagged = true
	await _point_at(Vector3(2.3, 0.0, 8.4))
	expect(not planner.is_blocked and planner.map.offer == "Cut the alarm", "over its mark, the map says \"%s\"" % planner.map.offer)
	await _click()
	expect(vega.steps().size() == 1 and vega.steps()[0].task != null and planner.job.text == "Cut the alarm", "the step is about \"%s\"" % planner.job.text)
	await _point_at(ROCK)
	expect(planner.map.offer == "", "elsewhere, it says \"%s\"" % planner.map.offer)
	await tap(&"map")
	await until(func() -> bool: return not alarm.works, 30.0)
	expect(not alarm.works, "Vega is %s at %s" % [vega.doing(), to_local(vega.operator.global_position)])


## Story 14.4: Kite has two charges with her, and Vega has none.
func test_a_step_can_lay_a_charge() -> void:
	await _open_the_map()
	await tap(&"pick_3")
	await _point_at(ROCK)
	await _click()
	expect(planner.lays.disabled, "Vega can lay a charge")
	await tap(&"pick_2")
	var kite: SquadMate = stage.squad.mates[1]
	for i: int in 3:
		await _point_at(Vector3(-30.0 + i * 12.0, 0.0, 10.0))
		await _click()
		if i < 2:
			await _click_on(planner.lays)
	expect(kite.steps().map(func(step: Step) -> bool: return step.lays) == [true, true, false] and planner.lays.disabled, "she'd lay %s" % [kite.steps().map(func(step: Step) -> bool: return step.lays)])
	await _point_at(Vector3(-18.0, 0.0, 10.0))
	await _click()
	expect(not planner.lays.disabled and planner.lays.button_pressed, "nobody can take that back")
	await _click_on(planner.lays)
	expect(not kite.steps()[1].lays, "a second click doesn't take it back")


## Story 14.6: two clicks, and the drone is on its way. It's the same for somebody else's and for the player's own.
func test_two_clicks_send_a_drone_somewhere() -> void:
	await _open_the_map()
	await tap(&"pick_1")
	expect(planner.sends.disabled and planner.calls_home.disabled, "Ash has a drone")
	for one: SquadMate in [stage.squad.mates[1], stage.squad.minds[0]] as Array[SquadMate]:
		planner._pick(one)
		expect(not planner.sends.disabled and planner.calls_home.disabled, "nobody can send %s's" % one.operator.call_sign)
		await _click_on(planner.sends)
		await _point_at(ROCK)
		expect(planner.map.offer == "Watch this from above" and not planner.is_blocked, "it says %s" % planner.map.offer)
		await _click()
		var drone: Drone = one.operator.drone
		expect(one.steps().is_empty() and stage.to_local(drone.watches).distance_to(ROCK) < drone.kind.watches_from_m + 4.0, "it would watch from %s" % stage.to_local(drone.watches))
		expect(not planner.sends.button_pressed and not planner.calls_home.disabled, "the next click is about the drone, too")
		await _click_on(planner.calls_home)
		expect(drone.watches == Vector3.INF, "nobody can call it off")


## Story 17.2. The map says why that doesn't work.
func test_no_drone_can_be_sent_to_a_jammer() -> void:
	await _open_the_map()
	var jammer: Jammer = Jammer.new()
	jammer.position = ROCK
	stage.level.add_child(jammer)
	var kite: SquadMate = stage.squad.minds[2]
	planner._pick(kite)
	await _click_on(planner.sends)
	await _point_at(GATE)
	expect(planner.is_blocked and planner.map.offer == "Jammed", "it says %s" % planner.map.offer)
	await _click()
	expect(kite.operator.drone.watches == Vector3.INF, "it flies there all the same")
	jammer.stop()
	await _point_at(GATE + Vector3.RIGHT)
	expect(not planner.is_blocked and planner.map.offer == "Watch this from above", "with the jammer off, it says %s" % planner.map.offer)


## The same story, as it says there: Kite opens it on "Go", while the player waits somewhere else.
func test_kite_opens_the_weak_wall_at_foundry_9() -> void:
	await begin()
	game._go_to(&"valley")
	await until(func() -> bool: return game.stage.level_name == &"valley" and game.stage.is_prepared, 20.0)
	stage = game.stage
	await wait(0.2)
	press("Plan the routes")
	await wait(0.2)
	planner = game._screen.planner
	var weak: Breachable = stage.level.find_children("*", "Breachable", true, false)[0]
	await tap(&"pick_2")
	click(planner.speeds[Step.Speed.RUN])
	await wait(0.1)
	await _click_there(weak.position + Vector3.LEFT * 1.2)
	var kite: SquadMate = stage.squad.minds[2]
	expect(planner.whom == kite and kite.steps().size() == 1 and kite.steps()[0].task != null, "the plan for %s has nothing to do with the wall" % planner.whom.operator.call_sign)
	press("Done")
	await wait(0.2)
	press("Deploy")
	await wait(0.2)
	stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	for guard: Node in get_tree().get_nodes_in_group("guards"):
		guard.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(3.0)
	expect(kite.post == null, "Kite doesn't wait for \"Go\"")
	await tap(&"go")
	await until(func() -> bool: return weak.is_open, 60.0)
	expect(weak.is_open, "it still stands, and Kite is %s, %.0f m from it" % [kite.doing(), kite.operator.global_position.distance_to(weak.global_position)])
	expect(kite.operator.health.health == kite.operator.health.maximum, "Kite got hurt")


## The mouse belongs to the map as long as it's open, and only then.
func test_nobody_turns_or_fires_while_the_map_is_open() -> void:
	await _open_the_map()
	player.set_physics_process(true)
	var yaw: float = player.rig.rotation.y
	await _point_at(ROCK)
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _mouse(MOUSE_BUTTON_RIGHT, true)
	await wait(0.2)
	expect(player.rig.rotation.y == yaw, "turns")
	expect(not player.operator.trigger and not player.operator.aiming and player.operator.weapon.rounds == player.operator.weapon.data.magazine_size, "fires, or takes aim")
	await _mouse(MOUSE_BUTTON_LEFT, false)
	await _mouse(MOUSE_BUTTON_RIGHT, false)
	await tap(&"pick_2")
	expect(player.operator.weapon == player.operator.weapons[0], "a number also takes out a weapon")
	expect(planner.pointer.visible, "nobody sees where the cursor is")


## Whether the panel next to the map has these words on it.
func says_here(words: String) -> bool:
	return planner.find_children("*", "Label", true, false).any(func(one: Label) -> bool: return words in one.text and one.is_visible_in_tree())


func _open_the_map(walls: Array[AABB] = []) -> void:
	add_ground(Vector2(100.0, 100.0), walls)
	stage = Stage.new()
	add_child(stage)
	stage.climate = add_climate(12.0)
	stage.level = Level.new()
	stage.level.photo_m = WIDE_M
	stage.level.garrison = Garrison.new()
	stage.level.extraction = Extraction.new()
	stage.level.extraction.position = Vector3(40.0, 0.0, -40.0)
	stage.mortar = Mortar.new()
	stage.squad = add_squad(HOME)
	stage.mission = Mission.new()
	stage.mission.squad = stage.squad
	stage.mission.extraction = stage.level.extraction
	stage.arrival = Arrival.new()
	stage.arrival.process_mode = Node.PROCESS_MODE_DISABLED
	for one: Node in [stage.level, stage.level.garrison, stage.level.extraction, stage.mortar, stage.mission, stage.arrival] as Array[Node]:
		stage.add_child(one)
	stage.is_prepared = true
	ash = stage.squad.mates[0]
	vega = stage.squad.mates[2]
	player = add_player_for(stage.squad)
	player.set_process_unhandled_input(true)
	hud = HUD.instantiate()
	hud.player = player
	hud.stage = stage
	add_child(hud)
	planner = hud.planner
	await wait(0.3)
	await tap(&"map")
	expect(player.is_reading_map and planner.visible, "the map doesn't open")
	expect(planner.cursor.distance_to(planner.map.get_global_rect().get_center()) < 2.0, "the cursor starts at %s" % planner.cursor)


func _point_at(at: Vector3) -> void:
	await _point_at_in_the_world(to_global(at))


func _click_on(what: Control) -> void:
	await _move_to(what.get_global_rect().get_center())
	await _click()


func _drag(from: Vector3, to: Vector3) -> void:
	await _point_at(to_local(from))
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at(to_local(to))
	await _mouse(MOUSE_BUTTON_LEFT, false)
