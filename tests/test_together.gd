extends FlowCase
## Milestone 7, as the player sees it: finding each other, getting ready, playing, and what happens when something goes
## wrong. The screens are real, and so is the room, but no server is.


func test_a_friend_joins_with_a_code() -> void:
	await begin()
	await fill_a_room(1)
	press("Play together")
	await wait(0.1)
	expect(shown() == "Together", "leads to %s" % shown())
	expect(button("Join").disabled, "can join without a code")
	await enter("qqqqq")
	press("Join")
	await wait(0.4)
	expect(shown() == "Together" and says("no room with that code"), "doesn't say what's wrong with the code")
	await enter("tests")
	press("Join")
	await until(func() -> bool: return says("Lead picks"), 2.0)
	expect(says("Lead picks") and says("TESTS") and button("Leave room") != null, "doesn't say what comes next")
	var too_early: Array[bool] = []
	game.guest.stage_changed.connect(func() -> void: too_early.append(button("Ready").disabled))
	pages[0].guest.propose()
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	expect(shown() == "Briefing" and too_early == ([true] as Array[bool]), "nobody can be ready yet")
	await all_prepared()
	pages[0].guest.plan.moment = 3
	pages[0].guest.plan.sky = 1
	pages[0].guest.propose()
	await wait(0.5)
	expect(says("Night") and says("Rain") and game.stage.climate.hour > 22.0, "doesn't show what the host picked")
	expect(button("Night") == null and button("Back") == null, "someone else than the host can decide")
	press("Ready")
	await wait(0.4)
	expect(room.members[1].is_ready and game.has_it and shown() == "Briefing" and says("Everyone leaves in"), "doesn't wait for the host")
	await escape()
	expect(not room.members[1].is_ready and shown() == "Briefing", "can't change their mind")
	# Browsers take the first Esc for themselves, so many people press it twice.
	await tap(&"ui_cancel")
	await wait(0.3)
	expect(shown() == "Briefing" and room.members.size() == 2, "Esc throws them out of the room")
	press("Leave room")
	await wait(0.4)
	expect(shown() == "Together" and room.members.size() == 1 and not button("Join").disabled, "forgets the code of the room they were in")
	press("Join")
	await until(func() -> bool: return shown() == "Briefing", 3.0)
	await all_prepared()
	press("Ready")
	pages[0].guest.say_ready(true)
	await until(func() -> bool: return game.player != null, 4.0)
	expect(game.player != null and game.player.operator == game.guest.own and shown() == "the game", "nobody gets to play")
	expect(game.player.operator == game.stage.squad.minds[1].operator, "plays somebody else")


func test_the_host_decides_where_to_go() -> void:
	await begin()
	press("Play together")
	await wait(0.1)
	press("Start a room")
	await until(func() -> bool: return shown() == "RegionScreen", 2.0)
	expect(shown() == "RegionScreen" and says("TESTS"), "the host can't choose")
	expect(button("Firing range") == null, "offers the range, where nobody goes together")
	press("Plan the mission")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	var friend: Page = join()
	await until(func() -> bool: return friend.guest.stage != null, 2.0)
	await all_prepared()
	press("Night")
	press("Truck")
	await wait(0.5)
	expect(friend.guest.plan.moment == 3 and friend.guest.plan.way_in == Arrival.Kind.TRUCK, "the friend goes at %d by %d" % [friend.guest.plan.moment, friend.guest.plan.way_in])
	press("Back")
	await wait(0.1)
	expect(shown() == "RegionScreen", "can't pick another place")
	press("Plan the mission")
	await wait(0.4)
	expect(shown() == "Briefing" and friend.guest.stage.is_prepared, "the same place takes everyone a new start")
	press("Back")
	await wait(0.1)
	press("Leave room")
	await wait(0.4)
	expect(shown() == "Together" and game.guest == null and game.stage.get_parent() == game, "is still there")
	expect(friend.guest.is_host(), "nobody decides any more")


## They look at the map once more, and miss that the others have left.
func test_the_host_hears_when_the_others_set_out() -> void:
	await begin()
	press("Play together")
	await wait(0.1)
	press("Start a room")
	await until(func() -> bool: return shown() == "RegionScreen", 2.0)
	await tap(&"ui_cancel")
	await wait(0.1)
	expect(shown() == "RegionScreen", "Esc closes the room")
	press("Plan the mission")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	var friend: Page = join()
	await until(func() -> bool: return friend.guest.stage != null, 2.0)
	await all_prepared()
	press("Back")
	await wait(0.2)
	friend.guest.say_ready(true)
	await until(func() -> bool: return room.phase == Room.Phase.MISSION, 25.0)
	await wait(0.5)
	expect(shown() == "Briefing" and button("Join them") != null, "the host is left behind at %s" % shown())
	var run: int = room.run
	press("Back")
	await wait(0.2)
	expect(button("Plan the mission") == null and button("End the mission, plan this one") != null and says("ends it for everyone"), "doesn't say what another plan does to the others")
	press("Back")
	await wait(0.2)
	press("Join them")
	await until(func() -> bool: return game.player != null, 3.0)
	expect(game.player != null and room.run == run, "can't join them after a look at the map")
	# In the middle of it, the host may still want something else.
	await escape()
	press("Another mission")
	await wait(0.2)
	press("Back")
	await wait(0.2)
	expect(shown() == "Pause", "Back leads to %s" % shown())
	press("Another mission")
	await wait(0.2)
	press("End the mission, plan this one")
	await until(func() -> bool: return shown() == "Briefing", 3.0)
	expect(shown() == "Briefing" and room.run == run + 1 and room.phase == Room.Phase.BRIEFING, "the host can't start another mission")


## Somebody who has gone for coffee leaves the game in front.
func test_nobody_waits_forever_for_somebody_idle() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	game._idle_seconds = game.IDLE_SECONDS - 1.0
	await tap(&"crouch")
	await wait(1.5)
	expect(game.player != null and room.stage.squad.minds[1].is_resting, "takes the controls away from someone who's there")
	game._idle_seconds = game.IDLE_SECONDS - 0.2
	await wait(0.8)
	expect(shown() == "Pause" and not room.stage.squad.minds[1].is_resting, "the others wait for good")


func test_orders_reach_everyone() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	var guard: int = place_guard(1, 14.0)
	await wait(0.6)
	var player: PlayerController = game.player
	var there: Operator = game.guest.roster.people[guard]
	face(there.middle())
	await wait(0.3)
	await tap(&"mark")
	await wait(0.4)
	expect(room.stage.squad.sync.shots.size() == 1 and pages[0].guest.stage.squad.sync.shots.size() == 1, "nobody hears of the mark")
	player.is_spotting = true
	await wait(1.6)
	expect((room.roster.people[guard].get_node("Tag") as Taggable).is_tagged and (pages[0].guest.roster.people[guard].get_node("Tag") as Taggable).is_tagged, "nobody sees the tag")
	player.look(player.rig.rotation.y, -0.3)
	await wait(0.2)
	await tap(&"mortar")
	await wait(0.5)
	expect(room.stage.mortar.strikes == 1 and game.stage.mortar.strikes == 1 and pages[0].guest.stage.mortar.strikes == 1, "nobody fires the mortar")
	expect(not player.call_mortar(), "asks for a second strike before the first one is over")
	player.wheel.open()
	player.wheel.flick(Vector2.UP * 60.0)
	player.wheel.close()
	await wait(0.4)
	var mates: Array[SquadMate] = room.stage.squad.minds.filter(func(mind: SquadMate) -> bool: return not mind.is_resting)
	expect(mates.all(func(mate: SquadMate) -> bool: return mate.post != null and room.stage.to_local(mate.post.at).distance_to(game.stage.to_local(player.looks_at())) < 3.0), "doesn't send them where they should go")
	player.look(player.rig.rotation.y, 0.3)
	await wait(0.1)
	player.wheel.open()
	player.wheel.flick(Vector2.UP.rotated(TAU * CommandWheel.ORDERS.find(Squad.Order.REGROUP) / CommandWheel.ORDERS.size()) * 60.0)
	player.wheel.close()
	await wait(0.4)
	expect(mates.all(func(mate: SquadMate) -> bool: return mate.post == null) and room.members.size() == 2, "an order that needs no place gets lost, or counts as junk")


## Story 14.4: everybody can set off what the computer's mates have laid. The list also says what those were told.
func test_a_page_knows_whom_the_computer_plays() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	var kite: SquadMate = room.stage.squad.minds[2]
	room.stage.squad.add_charge(kite.operator.global_position + Vector3(0.0, 0.0, 25.0), kite.operator)
	room.stage.squad.minds[0].fire = Squad.Fire.HOLD
	kite.fire = Squad.Fire.HOLD
	await wait(0.6)
	expect(game.stage.squad.laid.size() == 1, "their page shows %d" % game.stage.squad.laid.size())
	expect((game.hud.get_node("Left/Squad/SquadList") as SquadList).fires().map(func(icon: Texture2D) -> bool: return icon != null) == [false, true, false], "it doesn't say that Kite holds fire, and only Kite")
	await tap(&"charge")
	await wait(0.6)
	expect(room.stage.squad.laid.is_empty(), "nobody can set off what Kite has laid")


## Story 14.8.
func test_a_click_picks_a_specialist() -> void:
	await meet()
	expect(button("Lead").disabled and button("Ash").button_pressed and not button("Kite").disabled and not button("Vega").disabled, "doesn't say who's still free")
	press("Vega")
	await wait(0.5)
	expect(game.guest.number == 3 and button("Vega").button_pressed and not button("Ash").button_pressed and says("Vega (you)"), "is number %d" % game.guest.number)
	pages[0].guest.pick(1)
	await wait(0.5)
	expect(button("Ash").disabled and not button("Lead").disabled and says("Ash decides"), "doesn't hear whom the host has picked")
	_expect_it_fits()
	press("Ready")
	pages[0].guest.say_ready(true)
	await until(func() -> bool: return game.player != null, 4.0)
	expect(game.player != null and game.player.operator.call_sign == "Vega", "plays somebody else")


## Story 13.6: everybody can plan for everybody, in the briefing and later. Time goes on in the meantime.
func test_friends_plan_for_each_other() -> void:
	await meet()
	press("Plan the routes")
	await wait(0.3)
	expect(shown() == "PlanScreen", "leads to %s" % shown())
	planner = (game._screen as PlanScreen).planner
	expect(planner.own == game.stage.squad.minds[1].operator, "the player plans as somebody else")
	expect(planner.people.map(func(one: Button) -> bool: return one.icon != null) == [true, false, false, false], "doesn't say who's a person")
	await tap(&"pick_3")
	await _click_there(Vector3(-20.0, 0.0, 62.0))
	# In the meantime the host wants the player somewhere.
	var host: Stage = pages[0].guest.stage
	var wish: Step = Step.new(host.squad.minds[1].path.nearest_to(host.to_global(Vector3(-50.0, 0.0, 30.0))), Operator.Stance.CROUCH, Vector3.FORWARD)
	host.squad.minds[1].carry_out([wish] as Array[Step])
	pages[0].guest.plan_for(host.squad.minds[1])
	await wait(0.6)
	for stage: Stage in stages() + ([game.stage] as Array[Stage]):
		expect(stage.squad.minds.map(func(mind: SquadMate) -> int: return mind.steps().size()) == [0, 1, 0, 1], "somebody has another plan: %s" % [stage.squad.minds.map(func(mind: SquadMate) -> int: return mind.steps().size())])
	expect(game.plan.routes.is_empty(), "the plan comes back when the player plays alone")
	press("Done")
	await wait(0.2)
	await set_out_with_the_player()
	if not problems.is_empty():
		return
	calm_down()
	var compass: Compass = game.hud.get_node("Compass")
	expect(compass.planned().distance_to(game.stage.to_global(host.to_local(wish.at))) < 0.1, "the compass doesn't say where the player should go")
	await tap(&"map")
	expect(game.player.is_reading_map and not get_tree().paused, "time stands still for everyone")
	planner = game.hud.planner
	await tap(&"pick_2")
	# Not where Vega's step is, or that one gets picked.
	await _point_at_in_the_world(game.stage.squad.minds[2].path.nearest_to(game.stage.to_global(Vector3(-38.0, 0.0, 58.0))))
	expect(not planner.is_blocked, "nobody can stand there, so this test needs another place")
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _point_at_in_the_world(game.stage.to_global(Vector3(0.0, 0.0, 0.0)))
	await _mouse(MOUSE_BUTTON_LEFT, false)
	await wait(0.6)
	for stage: Stage in stages():
		var steps: Array[Step] = stage.squad.minds[2].steps()
		expect(steps.size() == 1 and steps[0].is_aimed and stage.to_local(steps[0].looks_at).length() < 4.0, "Kite has %d steps, or watches something else: %s" % [steps.size(), steps.map(func(step: Step) -> Array: return [stage.to_local(step.at), step.is_aimed, stage.to_local(step.looks_at)])])
	expect(planner.number == 0 and room.stage.squad.minds[2].post != null, "nobody sets off")
	# Once it's done, nobody can change it any more, and the next one isn't taken for it.
	await _point_at_in_the_world(game.stage.squad.minds[2].path.nearest_to(game.stage.to_global(Vector3(-20.0, 0.0, 30.0))))
	await _click()
	expect(game.stage.squad.minds[2].steps().size() == 2 and planner.number == 1, "a click makes %d steps" % game.stage.squad.minds[2].steps().size())
	await wait(0.4)
	var kite: SquadMate = room.stage.squad.minds[2]
	kite.operator.global_position = kite.post.at
	await until(func() -> bool: return game.stage.squad.minds[2].steps().size() == 1, 5.0)
	expect(planner.number == 0 and planner._title.text == "Step 1 of 1", "the panel is about %s, number %d" % [planner._title.text, planner.number])


## The host changes the way in, or goes somewhere else, while a friend is still planning.
func test_nobody_plans_for_a_place_theyve_left() -> void:
	await meet()
	press("Plan the routes")
	await wait(0.3)
	pages[0].guest.plan.way_in = Arrival.Kind.HELICOPTER
	pages[0].guest.propose()
	await until(func() -> bool: return game.plan.way_in == Arrival.Kind.HELICOPTER, 3.0)
	expect(shown() == "PlanScreen" and (game._screen as PlanScreen).planner.map.way_in == Arrival.Kind.HELICOPTER, "routes begin at the old way in")
	pages[0].guest.plan.level = &"alpine"
	pages[0].guest.propose()
	await until(func() -> bool: return shown() == "Briefing", 3.0)
	expect(shown() == "Briefing" and game.stage.level_name == &"alpine", "is still at %s" % shown())
	await all_prepared()
	press("Plan the routes")
	await wait(0.3)
	expect(shown() == "PlanScreen" and game.stage.squad.minds.all(func(mind: SquadMate) -> bool: return mind.steps().is_empty()), "somebody has a plan for the other place")


func test_a_menu_stops_nobody_else() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	var before: float = room.stage.climate.hour
	await tap(&"night_vision")
	await escape()
	expect(button("Another mission") == null, "someone else than the host can end it")
	expect(shown() == "Pause" and not get_tree().paused and game.player == null, "Esc leads to %s" % shown())
	expect(button("Start over") == null and button("Leave room") != null and says("TESTS") and says("The computer plays"), "the page is about someone who plays alone")
	await wait(0.6)
	expect(not room.stage.squad.minds[1].is_resting and room.stage.climate.hour > before, "the computer doesn't take over")
	press("Settings")
	await wait(0.2)
	press("Done")
	await wait(0.1)
	press("Resume")
	await until(func() -> bool: return game.player != null and room.stage.squad.minds[1].is_resting, 2.0)
	expect(game.player != null and room.stage.squad.minds[1].is_resting and shown() == "the game", "can't get back")
	expect(game.player.night_vision and game.stage.climate.view.night_vision, "loses their goggles, or thinks so")
	# Whoever dies goes on as somebody else.
	var was: Operator = game.player.operator
	kill(1)
	await until(func() -> bool: return game.player and game.player.operator != was, 6.0)
	expect(game.player.operator != was and game.player.operator.health.state == HealthComponent.State.UP and game.hud.player == game.player, "stays dead")
	var doing: Array = game.hud.find_children("*", "SquadList", true, false)[0].get_children().filter(func(one: Node) -> bool: return one is Label).map(func(one: Label) -> String: return one.text)
	expect(doing[1] == "Lead" and "Player" in doing and game.player.operator.call_sign not in doing and was.call_sign in doing, "the list says %s" % [doing])


func test_one_mission_leads_to_the_next() -> void:
	await play_together()
	if not problems.is_empty():
		return
	room.stage.mission._end(Mission.State.WON, "")
	await wait(0.4)
	expect(Progress.best.get(&"forest", 0) > 0, "the win doesn't count")
	await until(func() -> bool: return shown() == "Debrief", 6.0)
	expect(shown() == "Debrief" and not game.has_it and button("Play again") == null and says("Lead picks"), "a guest can decide")
	pages[0].guest.plan.level = &"alpine"
	pages[0].guest.propose()
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	expect(shown() == "Briefing" and game.stage.level_name == &"alpine" and button("Day") == null, "doesn't follow")
	await all_prepared()
	pages[0].guest.leave()
	await wait(0.4)
	expect(button("Day") != null and button("Back") != null and not button("Ready").disabled, "doesn't get to decide after the host has left")
	press("Ready")
	await until(func() -> bool: return game.player != null, 4.0)
	room.stage.mission._end(Mission.State.LOST, "Nobody made it.")
	await until(func() -> bool: return shown() == "Debrief", 6.0)
	press("Try again")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	expect(shown() == "Briefing" and room.phase == Room.Phase.BRIEFING and room.run == 3, "can't try again")


## From the menu, where the computer plays for whoever calls.
func test_anybody_can_call_the_helicopter() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	expect(not game.stage.mission.extraction.is_open, "it's there already")
	await escape()
	press("Call the helicopter")
	await wait(0.6)
	expect(room.stage.mission.extraction.is_open and game.stage.mission.extraction.is_open and pages[0].guest.stage.mission.extraction.is_open, "not everybody knows")
	# Everyone gets on.
	room.stage.mission.extraction.is_done = true
	await until(func() -> bool: return shown() == "Debrief", 8.0)
	expect(shown() == "Debrief" and says("You got out") and pages[0].report.state == Mission.State.LEFT, "it ends with %s" % shown())


func test_a_broken_connection_can_be_mended() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	(game.guest._line as SlowLine).other.hang_up(1006)
	await wait(0.3)
	expect(shown() == "Together" and says("connection broke") and not game.has_it and game.player == null, "leads to %s without a word" % shown())
	press("Join")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	await all_prepared()
	await wait(0.4)
	expect(shown() == "Briefing" and says("already there"), "doesn't say that the others are there")
	press("Join them")
	await until(func() -> bool: return game.player != null, 3.0)
	expect(game.player != null and game.state == game.State.PLAYING, "can't get back in")
	room.members[1].line.hang_up(Line.OTHER_VERSION)
	await wait(0.3)
	expect(says("Reload the page"), "doesn't say what to do about another version")


## Wi-Fi without internet, or a router that forgot the connection: nobody says that it's over.
func test_a_connection_that_goes_silent_is_noticed() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	await escape()
	await wait(Guest.SILENT_FROM_SECONDS + 1.0)
	expect(not says("No word from the server"), "calls it silent while somebody is in a menu")
	press("Resume")
	await until(func() -> bool: return game.player != null, 2.0)
	var line: SlowLine = game.guest._line
	var nowhere: SlowLine = SlowLine.new()
	nowhere.other = SlowLine.new()
	nowhere.other.other = nowhere
	line.other = nowhere
	(room.members[1].line as SlowLine).other = nowhere
	await wait(Guest.SILENT_FROM_SECONDS + 1.0)
	expect(shown() == "the game" and says("No word from the server"), "nobody says why the world stands still")
	await wait(Guest.GIVES_UP_SECONDS - Guest.SILENT_FROM_SECONDS)
	expect(shown() == "Together" and says("connection broke") and not button("Join").disabled and not says("No word"), "waits for good, at %s" % shown())


## It's won while somebody who has played all along is only just coming back.
func test_a_win_counts_for_everyone_who_played() -> void:
	await play_together()
	if not problems.is_empty():
		return
	calm_down()
	(game.guest._line as SlowLine).other.hang_up(1006)
	await wait(0.3)
	press("Join")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	room.stage.mission._end(Mission.State.WON, "")
	await until(func() -> bool: return shown() == "Debrief", 8.0)
	expect(shown() == "Debrief" and Progress.best.has(&"forest"), "played it all, and doesn't get the win")
	# Whoever leaves and comes back has had their money. The host is one of them now, because everybody else leaves.
	Progress.start_over()
	press("Leave room")
	await wait(0.3)
	press("Join")
	await until(func() -> bool: return shown() == "Briefing", 2.0)
	await all_prepared()
	await wait(4.0)
	expect(shown() == "Briefing" and says("is over") and Progress.best.is_empty() and Progress.money == 0, "it counts again, for %d credits, at %s" % [Progress.money, shown()])
	pages[0].guest.leave()
	await wait(0.4)
	expect(shown() == "RegionScreen" and button("Plan the mission") != null, "the new host waits for themselves, at %s" % shown())


func test_whoever_isnt_ready_can_follow() -> void:
	await begin()
	await fill_a_room(1)
	press("Play together")
	await wait(0.1)
	await enter("TESTS")
	press("Join")
	pages[0].guest.propose()
	await until(func() -> bool: return shown() == "Briefing", 3.0)
	await all_prepared()
	pages[0].guest.say_ready(true)
	await wait(1.5)
	expect(says("leaves in 1"), "doesn't say when the others leave")
	press("Loadouts")
	await until(func() -> bool: return room.phase == Room.Phase.MISSION, 22.0)
	await wait(0.5)
	expect(shown() == "LoadoutScreen" and says("The others are on the mission"), "doesn't say that the others have left, at %s" % shown())
	press("Done")
	expect(shown() == "Briefing" and game.player == null and not room.stage.squad.minds[1].is_resting, "somebody without a mouse has to play")
	press("Join them")
	await until(func() -> bool: return game.player != null and room.stage.squad.minds[1].is_resting, 3.0)
	expect(game.player != null and room.stage.squad.minds[1].is_resting, "can't follow")


# What these tests share.

func enter(code: String) -> void:
	var field: LineEdit = game._screen.find_children("*", "LineEdit", true, false)[0]
	field.text = code
	field.text_changed.emit(code)
	await wait(0.05)


func escape() -> void:
	game.has_it = false
	await wait(0.4)


func all_prepared() -> void:
	await until(func() -> bool:
		return game.stage.is_prepared and room.stage.is_prepared and pages.all(func(page: Page) -> bool: return page.guest.stage and page.guest.stage.is_prepared), 30.0)
	await wait(0.4)


## With somebody else's room, by day, in the forest, and with both at the controls.
func play_together() -> void:
	await meet()
	await set_out_with_the_player()


## The same, but only up to the briefing.
func meet() -> void:
	await begin()
	await fill_a_room(1)
	press("Play together")
	await wait(0.1)
	await enter("TESTS")
	press("Join")
	await wait(0.5)
	pages[0].guest.plan.moment = 1
	pages[0].guest.propose()
	await until(func() -> bool: return shown() == "Briefing", 3.0)
	await all_prepared()


func set_out_with_the_player() -> void:
	press("Ready")
	pages[0].guest.say_ready(true)
	await until(func() -> bool: return game.player != null and pages[0].own != null, 5.0)
	expect(game.player != null and pages[0].own != null, "the mission doesn't begin")


func face(point: Vector3) -> void:
	var to: Vector3 = point - game.player.operator.sight().origin
	game.player.look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
