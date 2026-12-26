extends FlowCase
## The way through the game: from one screen to the next, into a mission and out of it.


func test_the_settings_can_be_reset_from_anywhere() -> void:
	await begin()
	press("Settings")
	await wait(0.1)
	Settings.look_speed = 2.0
	press("Reset everything")
	await wait(0.1)
	expect(shown() == "SettingsScreen" and is_equal_approx(Settings.look_speed, 1.0), "resetting leads to %s, with a speed of %s" % [shown(), Settings.look_speed])
	press("Done")
	await wait(0.1)
	expect(shown() == "Title", "Done leads from the settings to %s" % shown())
	await play()
	await press_escape()
	press("Settings")
	await wait(0.1)
	press("Reset everything")
	await wait(0.1)
	await tap(&"ui_cancel")
	expect(shown() == "Pause", "Esc leads from the settings to %s" % shown())
	press("Resume")
	await wait(0.2)
	expect(game.state == game.State.PLAYING and not get_tree().paused, "the mission doesn't go on")


## Someone who left the graphics to the game can look up what it picked.
func test_the_settings_tell_what_the_graphics_are_like() -> void:
	await begin()
	Settings.quality = Settings.Quality.LOW
	press("Settings")
	await wait(0.1)
	expect(button("Automatic (low)") != null and button("Automatic (low)").button_pressed, "doesn't tell")
	press("Medium")
	await wait(0.1)
	expect(button("Automatic") != null and not Settings.is_quality_automatic, "still says what the game would have picked")
	press("Automatic")
	await wait(0.1)
	expect(button("Automatic (high)") != null, "doesn't tell that it starts with the best")
	# The last visit ended on low, and this one tries whether the computer can do better by now.
	Settings.quality = Settings.Quality.LOW
	press("Done")
	await wait(0.1)
	expect(Settings.quality == Settings.Quality.LOW, "changes the graphics in the menus")
	await play()
	expect(Settings.quality == Settings.Quality.MEDIUM, "never tries whether it could look better")
	await press_escape()
	press("Resume")
	await wait(0.2)
	expect(Settings.quality == Settings.Quality.MEDIUM, "every pause makes it slower")


func test_a_mouse_that_comes_late_starts_nothing() -> void:
	await begin()
	for button: String in ["Leave mission", "Start over"] as Array[String]:
		await play()
		await press_escape()
		game.is_refused = true
		press("Resume")
		await wait(0.3)
		press(button)
		game.is_refused = false
		var before: String = shown()
		await until(func() -> bool: return game.stage.is_prepared, 20.0)
		await wait(1.0)
		expect(shown() == before and before in ["RegionScreen", "Briefing"], "after \"%s\", %s turns into %s by itself" % [button, before, shown()])
		# Some requests are already on their way.
		game.has_it = true
		await wait(0.2)
		expect(shown() == before and not game.has_it, "after \"%s\", a late mouse starts a mission" % button)


func test_what_counts_is_how_it_was_at_the_end() -> void:
	await begin()
	await play()
	var stage: Stage = game.stage
	game._end_early(KEY_F9)
	await wait(0.1)
	game._end_early(KEY_F9)
	await until(func() -> bool: return stage.mission.state != Mission.State.ACTIVE, 2.0)
	var points: int = stage.mission.report().points
	expect(Progress.best.get(&"forest", 0) == points, "someone who closes the page now loses the win")
	stage.squad.mates[0].operator.health.take_damage(1000.0)
	stage.squad.mates[0].operator.health.bleed_out_left = 0.0
	await until(func() -> bool: return shown() == "Debrief", 6.0)
	var debrief: Debrief = game._screen as Debrief
	expect(says("1,") and Progress.money >= 1000, "the first win pays %d" % Progress.money)
	expect(debrief.report.points == points and debrief.best == 0 and not debrief.news.is_empty(), "%d points at the end turned into %d, best %d, news %s" % [
			points, debrief.report.points, debrief.best, debrief.news])
	press("Play again")
	await wait(0.1)
	expect(shown() == "Briefing", "leads to %s" % shown())


## Story 15.5: the core is wiped, the officer is caught, and they still get out and get paid.
func test_getting_out_of_blackwood_pays_for_the_officer() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	var stage: Stage = game.stage
	for guard: Node in get_tree().get_nodes_in_group("guards"):
		guard.process_mode = Node.PROCESS_MODE_DISABLED
	for goal: Objective in stage.mission.objectives:
		if goal is Target:
			(goal as Target)._capture()
		elif goal is Intel:
			(goal as Intel)._burn_left = 0.05
	await wait(0.4)
	expect(stage.mission.state == Mission.State.ACTIVE and says("The guards wiped the data.") and says("Get to the helicopter"), "it's over with the core, or nobody says what's left to do")
	for one: Operator in stage.squad.everyone():
		one.put_at(stage.level.extraction.global_position, stage.level.extraction.global_position + Vector3.FORWARD * 10.0)
	await until(func() -> bool: return shown() == "Debrief", 25.0)
	expect(shown() == "Debrief" and says("You got out") and says("600 credits") and not says("points") and button("Try again") != null, "the end is %s" % shown())
	expect(Progress.money == 600 and Progress.best.is_empty(), "%d credits, and won: %s" % [Progress.money, Progress.best])
	await _expect_it_fits()


func test_a_call_in_the_menu_brings_the_helicopter() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	await press_escape()
	await _expect_it_fits()
	press("Call the helicopter")
	await wait(0.4)
	expect(game.state == game.State.PLAYING and game.stage.mission.extraction.is_open and says("The helicopter is coming."), "nobody comes")
	await press_escape()
	expect(button("Call the helicopter") == null, "calls it twice")


func test_a_pause_interrupts_what_a_held_key_does() -> void:
	await begin()
	await play()
	await tap(&"command", true)
	expect(game.player.wheel.is_open, "the wheel doesn't open")
	await press_escape()
	await tap(&"command", false)
	press("Resume")
	await wait(0.2)
	expect(game.state == game.State.PLAYING and not game.player.wheel.is_open, "the wheel stays open without a key")


## Story 12.6: Vega's shot from Vega's rock, and back.
func test_a_player_steps_into_other_boots_and_back() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	var squad: Squad = game.stage.squad
	var lead: SquadMate = squad.minds[0]
	var vega: SquadMate = squad.minds[3]
	for guard: Node in get_tree().get_nodes_in_group("guards"):
		guard.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.5)
	squad.give(Squad.Order.MOVE, lead.operator.global_position + (squad.mates[0].operator.global_position - lead.operator.global_position) * 3.0, vega)
	await until(func() -> bool: return vega.doing() == "Holding", 15.0)
	await tap(&"helmet", true)
	await tap(&"pick_3")
	expect(says("Vega's boots"), "doesn't say how")
	var looked_at: Vector3 = lead.operator.aim_at
	await tap(&"use")
	await tap(&"helmet", false)
	expect(game.player.operator == vega.operator and vega.is_resting and not lead.is_resting, "doesn't become Vega")
	expect(game.player.rig.camera.is_current() and game.hud.player == game.player, "doesn't see with her eyes")
	var left_at: Vector3 = lead.operator.global_position
	var rounds: int = vega.operator.weapon.rounds
	await tap(&"fire")
	await wait(0.3)
	expect(vega.operator.weapon.rounds < rounds, "Vega doesn't fire")
	await wait(2.0)
	expect(lead.doing() == "Holding" and lead.operator.global_position.distance_to(left_at) < 1.0, "the one they left is %s" % lead.doing())
	expect((lead.post.looks_at - left_at).angle_to(looked_at - left_at) < 0.1, "and watches something else")
	# Back again. 1 is whoever comes first in the list.
	await tap(&"helmet", true)
	await tap(&"pick_1")
	await tap(&"use")
	await tap(&"helmet", false)
	expect(game.player.operator == lead.operator and vega.doing() == "Holding", "doesn't get back")
	# Only the one they steer has to live.
	vega.operator.health.take_damage(INF)
	vega.operator.health.bleed_out_left = 0.01
	await wait(0.2)
	expect(game.stage.mission.state == Mission.State.ACTIVE, "it's over without Vega")
	lead.operator.health.take_damage(INF)
	lead.operator.health.bleed_out_left = 0.01
	await wait(0.2)
	expect(game.stage.mission.state == Mission.State.LOST, "goes on without the player")


## A browser leaves a mouse that it hands over right where it was, on "Deploy". Whatever the display shows there mustn't
## catch its movements, or the player can't look around.
func test_nothing_on_the_display_catches_the_mouse() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await until(func() -> bool: return game.player != null, 5.0)
	await wait(0.3)
	var probe: MouseProbe = MouseProbe.new()
	add_child(probe)
	# Without a real window it thinks that the mouse is somewhere else.
	get_viewport().notification(NOTIFICATION_VP_MOUSE_ENTER)
	var caught: PackedVector2Array = []
	for x: int in range(10, roundi(get_viewport().get_visible_rect().size.x), 40):
		for y: int in range(4, roundi(get_viewport().get_visible_rect().size.y), 6):
			var event: InputEventMouseMotion = InputEventMouseMotion.new()
			event.position = get_viewport().get_screen_transform() * Vector2(x, y)
			event.relative = Vector2.RIGHT
			probe.has_moved = false
			get_viewport().push_input(event)
			if not probe.has_moved:
				caught.append(Vector2(x, y))
	expect(caught.is_empty(), "catches the mouse at %d places: %s" % [caught.size(), caught.slice(0, 6)])


class MouseProbe:
	extends Node

	var has_moved: bool = false

	func _unhandled_input(event: InputEvent) -> void:
		has_moved = has_moved or event is InputEventMouseMotion


func test_a_ride_can_be_skipped_after_a_pause_too() -> void:
	await begin()
	game.plan.way_in = Arrival.Kind.TRUCK
	await play()
	expect(game._hint.text != "", "doesn't say how to skip the ride")
	await press_escape()
	press("Resume")
	await wait(0.2)
	expect(game._hint.text != "", "after a pause, it doesn't say how to skip the ride")
	await tap(&"ui_accept")
	await wait(0.2)
	expect(game.player != null and game._hint.text == "", "can't skip")


func test_a_title_says_where_it_begins() -> void:
	await begin()
	await play()
	await wait(1.0)
	var titles: Array[Node] = game.stage.find_children("*", "PlaceTitle", true, false)
	expect(titles.size() == 1, "%d titles" % titles.size())
	var title: CanvasLayer = titles[0]
	var lines: Array[Node] = title.find_children("*", "Label", true, false)
	expect(lines.any(func(line: Label) -> bool: return line.text == "Blackwood relay") and lines.any(func(line: Label) -> bool: return line.text == "Dusk, clear"), "says %s" % [lines.map(func(line: Label) -> String: return line.text)])
	for line: Label in lines:
		for other: Label in game.hud.find_children("*", "Label", true, false):
			expect(not other.is_visible_in_tree() or not other.get_global_rect().intersects(line.get_global_rect()), "'%s' covers '%s'" % [line.text, other.text])
	await press_escape()
	expect(not title.visible, "the title is still there during a pause")
	press("Resume")
	await wait(0.2)
	expect(title.visible, "the title doesn't come back")
	await wait(PlaceTitle.STAYS_SECONDS + PlaceTitle.LEAVES_SECONDS + 0.5)
	expect(not is_instance_valid(title), "the title never leaves")


## Story 14.1: the briefing says who goes, what they bring and what they're good at. Then they turn up.
func test_three_specialists_turn_up_at_blackwood() -> void:
	await begin()
	var four: Array[Loadout] = Gear.four()
	Gear.give(four, 0, &"shotgun")
	Gear.save(four)
	game._show_region()
	await wait(0.1)
	press("Plan the mission")
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	await wait(0.2)
	for words: String in ["Shotgun", "Vega", "Sniper rifle, suppressed", "Kite", "Drone specialist", "Ash", "Machine gun"] + Specialist.ALL.map(func(who: Specialist) -> String: return who.good_at):
		expect(says(words), "the briefing doesn't mention \"%s\"" % words)
	press("Deploy")
	await wait(0.5)
	var carried: Array = game.stage.squad.everyone().map(func(one: Operator) -> String: return one.weapon.data.title)
	expect(game.plan.level == &"forest" and carried == ["Shotgun", "Machine gun", "SMG, suppressed", "Sniper rifle, suppressed"], "at %s they carry %s" % [game.plan.level, carried])
	expect(game.player.drone.is_along and game.player.drone.spares == 1, "you have no drone, or %d batteries" % game.player.drone.spares)


## What the range measures is where the title would be.
func test_the_firing_range_has_no_title() -> void:
	await begin()
	game._go_to(Region.RANGE.level)
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	await wait(0.2)
	press("Deploy")
	await wait(0.5)
	expect(game.player != null and game.stage.find_children("*", "PlaceTitle", true, false).is_empty(), "there's a title on the range, or nobody plays")


func test_the_title_makes_way_for_the_map() -> void:
	await begin()
	await play()
	await wait(1.0)
	expect(not game.stage.find_children("*", "PlaceTitle", true, false).is_empty(), "there's no title")
	await tap(&"map", true)
	await wait(PlaceTitle.MAKES_WAY_SECONDS + 0.2)
	expect(game.player.is_reading_map and game.stage.find_children("*", "PlaceTitle", true, false).is_empty(), "the title covers the map")


## Story 13.1: alone, the world waits until the plan is made.
func test_time_stands_still_while_the_player_plans() -> void:
	await begin()
	await play()
	game.stage.arrival.skip()
	await wait(0.5)
	var ash: SquadMate = game.stage.squad.mates[0]
	var there: Vector3 = ash.path.nearest_to(ash.operator.global_position + Vector3(12.0, 0.0, 0.0))
	await tap(&"map")
	expect(game.player.is_reading_map and get_tree().paused, "the world goes on")
	ash.carry_out([Step.new(there, Operator.Stance.CROUCH, Vector3.FORWARD)] as Array[Step])
	var from: Vector3 = ash.operator.global_position
	await wait(0.5)
	expect(ash.operator.global_position == from, "somebody sets off")
	await press_escape()
	press("Resume")
	await wait(0.2)
	expect(game.hud.planner.is_visible_in_tree() and get_tree().paused, "after a pause, the map is closed, or the world goes on behind it")
	await tap(&"map")
	expect(not game.hud.planner.visible and not get_tree().paused, "the world doesn't go on after that")
	await wait(1.0)
	expect(ash.operator.global_position.distance_to(from) > 0.5, "Ash doesn't set off")


## Whoever waits for a key sometimes just wants to click something else.
func test_a_click_elsewhere_isnt_a_new_key() -> void:
	await begin()
	press("Settings")
	await wait(0.2)
	var settings: SettingsScreen = game._screen as SettingsScreen
	settings._ask_for_key(&"crouch")
	click(button("On"))
	await wait(0.1)
	expect(Settings.code_of(&"crouch") == KEY_C and Settings.code_of(&"fire") == -MOUSE_BUTTON_LEFT, "a click on something else puts crouching on the left button")
	expect(settings._keys[&"crouch"].text == "C", "still waits for a key: %s" % settings._keys[&"crouch"].text)
	settings._ask_for_key(&"crouch")
	type(KEY_CTRL)
	await wait(0.1)
	expect(Settings.code_of(&"crouch") == KEY_C, "takes Ctrl, and Ctrl+W closes the page")
	type(KEY_K)
	await wait(0.1)
	expect(Settings.code_of(&"crouch") == KEY_K, "doesn't take the next key instead")
	settings._ask_for_key(&"crouch")
	click(settings._keys[&"crouch"])
	await wait(0.1)
	expect(Settings.code_of(&"crouch") == -MOUSE_BUTTON_LEFT and Settings.code_of(&"fire") == KEY_K, "a click on the key itself doesn't count")


## Buttons have to react while a level is being built behind them, so it's built in many small pieces.
func test_the_page_stays_alive_while_a_level_is_built() -> void:
	for level: StringName in [&"forest", &"alpine", &"valley", &"stronghold"] as Array[StringName]:
		var first: Stage = Stage.new()
		add_child(first)
		first.prepare(level)
		await first.prepared
		# This time all its files are in memory already, as they are in a browser.
		var second: Stage = Stage.new()
		add_child(second)
		var began: int = Time.get_ticks_usec()
		var before: int = began
		var longest: int = 0
		second.prepare(level)
		while not second.is_prepared:
			await get_tree().process_frame
			longest = maxi(longest, Time.get_ticks_usec() - before)
			before = Time.get_ticks_usec()
		var share: float = float(longest) / (Time.get_ticks_usec() - began)
		expect(share < 0.25, "%s: one piece of work takes %d%% of the time, or %d ms" % [level, share * 100.0, longest / 1000])
		first.queue_free()
		second.queue_free()
		await get_tree().process_frame


func test_missions_teach_whatever_a_player_hasnt_done_yet() -> void:
	await begin()
	Settings.bind(&"move_forward", KEY_I)
	await play()
	await wait(0.3)
	var lessons: Lessons = game.hud.get_node("Lessons")
	expect(says("Walk, and look around") and lessons.shown_keys() == (["I", "A", "S", "D"] as Array[String]), "teaches \"%s\" with %s" % [lessons.words(), lessons.shown_keys()])
	game.player.operator.take_stance(Operator.Stance.CROUCH)
	await wait(0.2)
	await press_escape()
	press("Leave mission")
	await wait(0.1)
	await play()
	await wait(0.3)
	lessons = game.hud.get_node("Lessons")
	expect(says("Walk, and look around") and lessons.known.keys() == [&"crouch"], "in the second mission, teaches \"%s\" to someone who knows %s" % [lessons.words(), lessons.known.keys()])


## Story 18.1: somebody who never played before, and does nothing but what the hints say, leaves the drone up and sends one of
## the squad somewhere in their first mission.
func test_a_newcomer_only_needs_the_hints() -> void:
	await begin()
	await play()
	var player: PlayerController = game.player
	var lessons: Lessons = game.hud.get_node("Lessons")
	var followed: Array[StringName] = []
	var began: float = game.stage.mission.seconds
	while game.stage.mission.seconds - began < 75.0 and not lessons.known.has(&"map"):
		await wait(0.5)
		if not lessons.visible or lessons.known.has(lessons.current):
			continue
		followed.append(lessons.current)
		await _do_as_told(lessons.current, player)
	var sent: Array[SquadMate] = player.squad.mates.filter(func(mate: SquadMate) -> bool: return mate.post != null)
	expect(player.drone.state == Drone.State.HOVERS and not player.drone.is_in_earshot(), "after %s, the drone is %s, %d m up" % [followed, Drone.State.find_key(player.drone.state), player.drone.height_m()])
	expect(sent.size() == 1 and sent[0].post.at.distance_to(player.operator.global_position) > 5.0, "after %s, %d of them are somewhere" % [followed, sent.size()])
	expect(lessons.known.has(&"map"), "after %s, they never opened the map" % [followed])


## With the keys that the hint shows, and nothing that it doesn't say.
func _do_as_told(lesson: StringName, player: PlayerController) -> void:
	match lesson:
		&"walk":
			await tap(&"move_forward", true)
			await wait(2.0)
			await tap(&"move_forward", false)
		&"crouch", &"prone", &"drone", &"hover", &"map":
			await tap({&"hover": &"drone"}.get(lesson, lesson))
		&"tag":
			# There's nobody to hold them on yet.
			await tap(&"binoculars")
			await wait(2.0)
			await tap(&"binoculars")
		&"fly":
			await tap(&"drone_up", true)
			await wait(10.0)
			await tap(&"drone_up", false)
		&"orders", &"pick":
			await tap(&"command", true)
			if lesson == &"pick":
				await tap(&"pick_1")
			# Without a browser, nothing holds the mouse.
			player.wheel.flick(CommandWheel.direction_of(Squad.Order.MOVE if lesson == &"pick" else Squad.Order.REGROUP) * 60.0)
			await tap(&"command", false)


func test_the_credits_name_everyone_and_quote_the_licences() -> void:
	await begin()
	press("Credits")
	await wait(1.0)
	expect(shown() == "Credits", "leads to %s" % shown())
	for words: String in ["Quaternius", "Mesh2Motion", "Still North Media", "National Park Service", "ISC License", "Cole Bemis", "SIL OPEN FONT LICENSE",
			"The Barlow Project Authors", "Godot Engine contributors", "Jorrit Rouwe", "Mozilla Public License"] as Array[String]:
		expect(says(words), "the credits don't mention %s" % words)
	await tap(&"ui_cancel")
	expect(shown() == "Title", "Esc leads from the credits to %s" % shown())


## Story 17.3. What steers their drones is on the ridge, so it matters where the player goes first.
func test_without_the_ridge_their_drones_are_blind() -> void:
	await begin()
	Progress.best = {&"forest": 1}
	for is_won: bool in [false, true] as Array[bool]:
		if is_won:
			Progress.best[&"alpine"] = 1
		game._show_region()
		await wait(0.1)
		game._go_to(&"valley")
		await until(func() -> bool: return game.stage.level_name == &"valley" and game.stage.is_prepared, 30.0)
		await wait(0.2)
		expect(says("Its drones look for you") != is_won and says("its drones are blind") == is_won, "with the ridge %s, the briefing says %s" % ["won" if is_won else "standing", game.plan.story()])
		expect(Sentinel.all_of(game.stage).size() == (0 if is_won else 2), "with the ridge %s, %d of them fly" % ["won" if is_won else "standing", Sentinel.all_of(game.stage).size()])


func test_every_briefing_fits() -> void:
	await begin()
	for place: Region.Place in Region.PLACES:
		Progress.best[place.level] = 1
	for place: Region.Place in Region.PLACES:
		game._go_to(place.level)
		await until(func() -> bool: return game.stage.level_name == place.level and game.stage.is_prepared, 30.0)
		for is_blinded: bool in [false, true] as Array[bool]:
			game.plan.is_blinded = is_blinded
			game._show_briefing()
			# Until its texts have found their width.
			await wait(0.1)
			var needs: Vector2 = (game._screen.get_child(0) as Control).get_combined_minimum_size()
			expect(needs.x <= 1280.0 and needs.y <= 720.0, "%s, with the uplink %s, needs %s" % [place.title, "gone" if is_blinded else "working", needs])
