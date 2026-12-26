extends RoomCase
## Milestone 7: what a room and its pages do together. `uv run tools/web.py check` does the same with real browsers and a
## real server.


func test_four_people_move_together() -> void:
	await begin_a_mission(4)
	if not problems.is_empty():
		return
	var seats: Array[int] = []
	for page: Page in pages:
		seats.append(page.guest.stage.squad.minds.find(page.guest.stage.squad.mind_of(page.own)))
	expect(range(4).all(func(seat: int) -> bool: return seat in seats), "the seats are %s" % [seats])
	# Everyone walks their own way, and everyone else's page draws it.
	var been: Array[PackedVector3Array] = [[], [], [], []]
	var shown: Array[PackedVector3Array] = [[], [], [], []]
	for tick: int in 480:
		for i: int in 4:
			pages[i].own.move = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 4.0 + sin(tick * 0.03)) if tick < 420 else Vector3.ZERO
			pages[i].own.sprint = tick % 160 > 80
		await get_tree().physics_frame
		for i: int in 4:
			been[i].append(place_of(pages[i].guest.stage, seats[i]))
			# As the next page sees them.
			shown[i].append(place_of(pages[(i + 1) % 4].guest.stage, seats[i]))
	for i: int in 4:
		expect(been[i][-1].distance_to(been[i][0]) > 5.0, "person %d hardly moved" % i)
		var furthest: float = 0.0
		# Walkers bump into trees, and that has to look the way it was.
		var roughest: float = 0.0
		var bumps: float = 1.5
		for tick: int in range(60, 480):
			var nearest: float = INF
			for ago: int in range(8, 40):
				nearest = minf(nearest, shown[i][tick].distance_to(been[i][tick - ago]))
			furthest = maxf(furthest, nearest)
			roughest = maxf(roughest, jump_at(shown[i], tick))
			bumps = maxf(bumps, jump_at(been[i], tick))
		expect(furthest < 0.15, "person %d strays %.2f m from where they walked" % [i, furthest])
		expect(roughest < bumps + 0.5, "person %d's speed jumps by %.1f m/s from one tick to the next, and by %.1f in truth" % [i, roughest, bumps])
		expect(shown[i][-1].distance_to(been[i][-1]) < 0.05, "person %d stops %.2f m from where they are" % [i, shown[i][-1].distance_to(been[i][-1])])


func test_everyone_agrees_on_who_fell_and_what_is_done() -> void:
	await begin_a_mission(3)
	if not problems.is_empty():
		return
	calm_down()
	var guard: int = place_guard(0, 12.0)
	await wait(0.6)
	for page: Page in pages:
		expect(gap(page, guard) < 0.1, "page %d shows the guard %.1f m off" % [page.guest.number, gap(page, guard)])
	await shoot(pages[0], guard)
	await wait(0.5)
	expect(state_of(room.roster, guard) == HealthComponent.State.DEAD, "the room doesn't count it")
	room.roster.goals[0].win("Done.")
	(room.stage.get_tree().get_nodes_in_group("alarms").filter(func(one: Alarm) -> bool: return room.is_ancestor_of(one))[0] as Alarm).ring()
	room.stage.squad.minds[1].operator.health.take_damage(30.0)
	room.stage.squad.minds[3].operator.health.take_damage(INF)
	room.stage.level.garrison.reinforce()
	calm_down()
	await wait(0.8)
	for page: Page in pages:
		var there: Roster = page.guest.roster
		expect(there.people.size() == room.roster.people.size(), "page %d has %d people" % [page.guest.number, there.people.size()])
		for i: int in mini(there.people.size(), room.roster.people.size()):
			expect(state_of(there, i) == state_of(room.roster, i), "page %d and the room disagree on person %d" % [page.guest.number, i])
			expect(absf(there.people[i].health.health / there.people[i].health.maximum - room.roster.people[i].health.health / room.roster.people[i].health.maximum) < 0.01, "page %d and the room disagree on how person %d is" % [page.guest.number, i])
			expect(gap(page, i) < 0.3, "page %d shows person %d %.1f m off" % [page.guest.number, i, gap(page, i)])
		var news: Array = there.state()
		var truth: Array = room.roster.state()
		for part: int in [1, 2, 3, 4, 6, 7]:
			expect(news[part] == truth[part], "page %d says %s, the room %s" % [page.guest.number, news[part], truth[part]])
		expect(there.goals[0].state == Objective.State.DONE and there.goals[0].outcome == "Done.", "page %d doesn't know that it's done" % page.guest.number)
		expect(page.lines.has("I'm hit! I need help."), "page %d hears nothing" % page.guest.number)
		expect(page.lines.count("I'm hit! I need help.") == 1, "page %d hears it more than once" % page.guest.number)


## Story 10.5.
func test_what_the_computers_mates_see_is_marked_for_everyone() -> void:
	await begin_a_mission(3)
	if not problems.is_empty():
		return
	calm_down()
	var guard: int = place_guard(3, 25.0)
	var is_marked: Callable = func(roster: Roster) -> bool: return (roster.people[guard].get_node("Tag") as Taggable).is_tagged
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return is_marked.call(page.guest.roster)), 12.0)
	for page: Page in pages:
		expect(is_marked.call(page.guest.roster), "page %d doesn't show whom a mate has seen" % page.guest.number)
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return not page.calls.is_empty()), 4.0)
	for page: Page in pages:
		expect(page.calls == (["Vega: a sniper"] as Array[String]), "page %d hears %s" % [page.guest.number, page.calls])
		expect(page.called_at.distance_to(page.guest.roster.people[guard].global_position) < 1.0, "and looks for them in the wrong place")
	var late: Page = join()
	await until(func() -> bool: return late.own != null, 30.0)
	await wait(0.5)
	expect(late.own != null and is_marked.call(late.guest.roster), "whoever comes later doesn't get the marks")


func test_the_room_decides_whether_something_worked() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	# A wall to blow up, right in front of the first person, in every stage.
	var at: Vector3 = place_of(room.stage, 0) + Vector3.FORWARD * 1.2
	var kits: Array[Supplies] = []
	for stage: Stage in stages():
		kits.append(stage.level.find_children("*", "Supplies", true, false)[0])
		kits[-1].position = kits[-1].get_parent().to_local(stage.to_global(at))
	var own: Operator = pages[0].own
	room.roster.people[0].health.take_damage(50.0)
	await wait(0.5)
	var before: float = own.health.health
	own.use = true
	await wait(Supplies.SECONDS * 0.5)
	expect(own.used_seconds > 0.3, "nothing happens on the page")
	await wait(Supplies.SECONDS * 0.5 + 0.5)
	own.use = false
	expect(own.health.health == own.health.maximum and before < own.health.maximum, "it has %.0f, and had %.0f" % [own.health.health, before])
	expect(kits.all(func(kit: Supplies) -> bool: return not kit.visible), "not everybody sees that it's used up")
	# Whoever dies doesn't get it done.
	expect(not own.usable(), "it can be used again")


func test_somebody_new_takes_over_a_mate_and_the_computer_takes_back() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	var mates: Array[SquadMate] = room.stage.squad.minds
	await wait(0.3)
	expect(mates.map(func(mind: SquadMate) -> bool: return mind.is_resting) == [true, false, false, false], "somebody steers who isn't there")
	room.roster.goals[0].win("Done.")
	mates[3].operator.health.take_damage(INF)
	# In the middle of a fight.
	var guard: int = place_guard(1, 10.0)
	room.roster.mind_of(guard).process_mode = Node.PROCESS_MODE_INHERIT
	var page: Page = join()
	await until(func() -> bool: return page.own != null and mates[1].is_resting, 30.0)
	expect(page.own != null and mates[1].is_resting, "the newcomer doesn't get to play")
	if not page.own:
		return
	expect(page.own == page.guest.stage.squad.minds[1].operator, "the newcomer gets somebody else")
	expect(page.own.global_position.distance_to(page.guest.stage.to_global(place_of(room.stage, 1))) < 1.0, "the newcomer appears somewhere else")
	await wait(0.5)
	expect(page.guest.roster.goals[0].state == Objective.State.DONE and state_of(page.guest.roster, 3) == state_of(room.roster, 3), "the newcomer doesn't know what happened before")
	var from: Vector3 = place_of(room.stage, 1)
	page.own.move = Vector3.LEFT
	await wait(1.5)
	page.own.move = Vector3.ZERO
	await wait(0.5)
	expect(place_of(room.stage, 1).distance_to(from) > 2.0 or page.own.health.state != HealthComponent.State.UP, "nobody sees the newcomer walk")
	# Now their cat walks over the keyboard, or whatever else ends a connection.
	page.guest.leave()
	await wait(0.3)
	expect(not mates[1].is_resting and room.members.size() == 1, "the computer doesn't take back")
	expect(mates[1].operator.carried_to == Vector3.INF, "nobody moves the one they left behind")
	# If the host goes too, the room waits for them.
	pages[0].guest.leave()
	await wait(0.3)
	expect(room.members.is_empty() and not room.stage.can_process(), "the mission goes on without anybody")


func test_the_computer_plays_while_someone_is_in_a_menu() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var mind: SquadMate = room.stage.squad.minds[1]
	pages[1].guest.is_in_menu = true
	await wait(0.3)
	expect(not mind.is_resting, "nobody steers someone whose player is in a menu")
	# They follow the first person, and their own page shows that.
	var start: Vector3 = place_of(room.stage, 1)
	pages[0].own.move = Vector3.FORWARD
	await wait(4.0)
	pages[0].own.move = Vector3.ZERO
	await wait(2.0)
	expect(place_of(room.stage, 1).distance_to(start) > 3.0, "the computer doesn't follow")
	expect(gap(pages[1], 1) < 0.3, "their own page shows them %.1f m off" % gap(pages[1], 1))
	var times: int = pages[1].took_over
	pages[1].guest.is_in_menu = false
	await wait(0.6)
	expect(mind.is_resting and pages[1].took_over == times + 1, "doesn't get the controls back")
	expect(gap(pages[1], 1) < 0.3, "is somewhere else afterwards")
	# A page that says nothing more counts as gone, too.
	pages[1].process_mode = Node.PROCESS_MODE_DISABLED
	await wait(1.5)
	expect(not mind.is_resting, "waits for someone who's gone")
	pages[1].process_mode = Node.PROCESS_MODE_INHERIT
	await wait(1.0)
	expect(mind.is_resting and gap(pages[1], 1) < 0.3, "doesn't get the controls back after a pause")


## Story 14.8. Whoever asks first gets them.
func test_nobody_picks_the_same_specialist() -> void:
	await meet_in_the_briefing(3)
	pages[1].guest.pick(3)
	await wait(0.2)
	pages[2].guest.pick(3)
	await wait(0.5)
	_expect_numbers([0, 3, 2], "who came second")
	pages[0].guest.pick(1)
	await wait(0.5)
	_expect_numbers([1, 3, 2], "the host changes their mind")
	expect(pages.all(func(page: Page) -> bool: return page.guest.host_name() == "Ash" and page.guest.standings[0] == Room.Standing.NOBODY), "not everybody knows whom the host has")
	await set_out()
	expect(pages.map(func(page: Page) -> String: return page.own.call_sign) == ["Ash", "Vega", "Kite"], "somebody else sets out")
	pages[0].guest.pick(0)
	await wait(0.5)
	_expect_numbers([1, 3, 2], "somebody changes their mind on the way")
	expect(room.members.size() == 3, "that counts as junk")


## Whoever was sent somewhere stays there while somebody new looks around in the briefing, whomever they pick.
func test_nobody_leaves_their_place_because_somebody_joins() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	var minds: Array[SquadMate] = room.stage.squad.minds
	room.stage.squad.give(Squad.Order.STAY, Vector3.INF)
	await wait(0.5)
	expect(minds.slice(1).all(func(mind: SquadMate) -> bool: return mind.post != null), "they don't stay in the first place")
	var late: Page = join()
	late.guest.is_in_menu = true
	await until(func() -> bool: return late.own != null, 30.0)
	await wait(0.4)
	expect(minds[1].post != null, "Ash leaves")
	late.guest.pick(2)
	await wait(0.6)
	expect(late.own.call_sign == "Kite" and minds[1].post != null and minds[2].post != null, "%s is picked, and stays are %s" % [late.own.call_sign, minds.map(func(mind: SquadMate) -> bool: return mind.post != null)])
	late.guest.is_in_menu = false
	await wait(0.6)
	expect(minds.map(func(mind: SquadMate) -> bool: return mind.is_resting) == [true, false, true, false], "the newcomer doesn't get to play")


## Those who come later look around in the briefing first, while the computer plays for them.
func test_whoever_comes_later_picks_one_too() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	kill(3)
	await wait(0.5)
	var late: Page = join()
	late.guest.is_in_menu = true
	await until(func() -> bool: return late.own != null, 30.0)
	await wait(0.4)
	expect(range(4).map(late.guest.is_free) == [false, false, true, false], "can pick %s" % [range(4).map(late.guest.is_free)])
	late.guest.pick(3)
	late.guest.pick(0)
	await wait(0.5)
	expect(late.guest.number == 1 and late.own.call_sign == "Ash", "gets somebody who's dead or taken")
	late.guest.pick(2)
	await wait(0.6)
	var rests: Callable = func(mind: SquadMate) -> bool: return mind.is_resting
	expect(late.guest.number == 2 and late.own.call_sign == "Kite" and room.stage.squad.minds.map(rests) == [true, false, false, false], "gets %s, and the computer rests for %s" % [late.own.call_sign, room.stage.squad.minds.map(rests)])
	late.guest.is_in_menu = false
	await wait(0.6)
	late.guest.pick(1)
	await wait(0.5)
	expect(late.guest.number == 2 and late.own.call_sign == "Kite" and room.stage.squad.minds.map(rests) == [true, false, true, false] and room.members.size() == 2, "changes their mind in the middle of it")


func _expect_numbers(numbers: Array, when: String) -> void:
	expect(pages.map(func(page: Page) -> int: return page.guest.number) == numbers and room.members.map(func(member: Member) -> int: return member.number) == numbers,
			"%s: the room says %s, and the pages say %s" % [when, room.members.map(func(member: Member) -> int: return member.number), pages.map(func(page: Page) -> int: return page.guest.number)])


## From when they leave, each of the four keeps what they have, whoever comes, goes or dies. People bring what they picked,
## and the host picks for the computer's mates. There's only one SMG, so when the host takes that, Kite gets a rifle.
func test_no_weapon_changes_in_anybodys_hands() -> void:
	Progress.best = {&"forest": 1, &"alpine": 1, &"valley": 1}
	Progress.gear = {&"weapon": &"smg"}
	await meet_in_the_briefing(3)
	pages[1].guest.pick(3)
	await wait(0.4)
	var first: Array[String] = []
	pages[1].guest.took_over.connect(func(one: Operator, _yaw: float) -> void: first.append(one.weapon.data.title))
	await set_out()
	if not problems.is_empty():
		return
	calm_down()
	expect(first == (["Sniper rifle, suppressed"] as Array[String]), "Vega starts out with %s" % [first])
	await wait(0.4)
	var hands: Array[Array] = _hands()
	for stage: Stage in stages():
		var got: Array = stage.squad.minds.map(func(mind: SquadMate) -> String: return mind.operator.weapons[0].data.title)
		expect(got == ["SMG", "Machine gun", "Rifle, suppressed", "Sniper rifle, suppressed"], "they carry %s" % [got])
	# Nobody cares what somebody finds nicer by now.
	Progress.gear = {&"weapon": &"shotgun"}
	pages[0].guest.say_ready(true)
	var late: Page = join()
	await until(func() -> bool: return late.own != null, 30.0)
	expect(late.own.call_sign == "Ash" and late.own.weapon.data.title == "Machine gun", "who comes later gets %s with %s" % [late.own.call_sign, late.own.weapon.data.title])
	_expect_the_same(hands, "somebody came")
	pages[2].guest.leave()
	await wait(0.5)
	_expect_the_same(hands, "somebody left")
	kill(3)
	await until(func() -> bool: return pages[1].own.call_sign != "Vega", 8.0)
	expect(pages[1].own.call_sign == "Kite" and pages[1].own.weapon.data.title == "Rifle, suppressed", "who died goes on as %s with %s" % [pages[1].own.call_sign, pages[1].own.weapon.data.title])
	await wait(0.5)
	_expect_the_same(hands, "somebody died")


## Story 15.10: everyone packs from their own stock, and whatever nobody could carry means the usual things.
func test_a_page_that_claims_too_much_gets_the_usual_loadout() -> void:
	await meet_in_the_briefing(2)
	var good: PackedStringArray = ["smg suppressor", "pistol", "drone 1", "battery 1", "smoke 2"]
	var heavy: PackedStringArray = ["heavy", "pistol", "magazine 9", "vest 1", "charge 4"]
	expect(Loadout.from_words(heavy) != null and Loadout.from_words(heavy).weight_kg() >= 50.0, "that's only %.1f kg" % Loadout.from_words(heavy).weight_kg())
	pages[0].guest._say([Wire.Ask.READY, true, [PackedStringArray(["laser", "pistol"]), good, good, 7]])
	pages[1].guest._say([Wire.Ask.READY, true, [good, heavy, heavy, heavy]])
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.own != null), 5.0)
	await wait(0.4)
	for i: int in 4:
		var wanted: Loadout = Loadout.from_words(good if i == 2 else Specialist.ALL[i].usual)
		for stage: Stage in stages():
			var one: Operator = stage.squad.minds[i].operator
			expect(one.weapons.map(func(weapon: WeaponComponent) -> String: return weapon.data.title) == wanted.weapons().map(func(data: WeaponData) -> String: return data.title) and one.pack == wanted.pack,
					"%s has %s and %s" % [one.call_sign, one.weapons.map(func(weapon: WeaponComponent) -> String: return weapon.data.title), one.pack])
	expect(room.members.map(func(member: Member) -> int: return member._junk) == [0, 0], "that counts as junk")


## Nobody has to share.
func test_everyone_gets_the_full_pay() -> void:
	await begin_a_mission(3)
	if not problems.is_empty():
		return
	calm_down()
	room.stage.mission.objectives[0].win("")
	room.stage.mission._end(Mission.State.WON, "")
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.report != null), 4.0)
	var alone: Node = add_progress("room")
	alone.earn(&"forest", room.stage.mission.report())
	expect(alone.money > 0, "nobody gets anything")
	for page: Page in pages:
		var own: Node = add_progress("page_%d" % page.guest.number)
		own.earn(&"forest", page.report)
		expect(own.money == alone.money, "page %d gets %d, and somebody alone %d" % [page.guest.number, own.money, alone.money])


## Everybody's weapons themselves, not only what they're called, in the room and on the first three pages.
func _hands() -> Array[Array]:
	var all: Array[Array] = []
	for stage: Stage in stages().slice(0, 4):
		all.append(stage.squad.minds.map(func(mind: SquadMate) -> Array: return mind.operator.weapons.duplicate()))
	return all


func _expect_the_same(before: Array[Array], when: String) -> void:
	var now: Array[Array] = _hands()
	for i: int in now.size():
		expect(now[i] == before[i], "%s, and %s have other weapons in stage %d" % [when, range(4).filter(func(k: int) -> bool: return now[i][k] != before[i][k]), i])


func test_whoever_comes_after_the_end_follows_into_the_next_mission() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	room.stage.mission._end(Mission.State.WON, "Done.")
	await wait(0.2)
	var late: Page = join()
	await until(func() -> bool: return late.guest.stage and late.guest.stage.is_prepared, 30.0)
	await wait(1.0)
	expect(late.own == null and late.report.outcome == "Done.", "nobody tells them how it ended")
	pages[0].guest.plan.level = &"alpine"
	pages[0].guest.propose()
	await until(func() -> bool: return late.guest.stage.level_name == &"alpine" and late.guest.stage.is_prepared, 20.0)
	expect(late.guest.stage.level_name == &"alpine" and late.report != null, "never hears of the next mission")


func test_whoever_only_watches_gets_the_next_free_mate() -> void:
	await begin_a_mission(3)
	if not problems.is_empty():
		return
	calm_down()
	kill(3)
	await wait(0.5)
	var late: Page = join()
	await until(func() -> bool: return late.guest.stage and late.guest.stage.is_prepared, 30.0)
	await wait(1.0)
	expect(late.own == null and late.guest.has_nobody(), "steers somebody who's dead or taken")
	pages[2].guest.leave()
	await wait(1.0)
	expect(late.own == late.guest.roster.people[2] and not late.guest.has_nobody(), "still only watches, though somebody is free")


func test_whoever_dies_carries_on_as_a_mate_whom_the_computer_steered() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	kill(0)
	await wait(1.5)
	expect(pages[0].own.health.state == HealthComponent.State.DEAD, "still thinks it's alive")
	expect(room.stage.squad.leader == room.roster.people[1], "the dead lead")
	await wait(2.0)
	var next: int = room.stage.squad.minds.find(room.members[0].mind)
	expect(next in [2, 3] and pages[0].own == pages[0].guest.roster.people[next], "steers %d" % next)
	expect(room.stage.mission.state == Mission.State.ACTIVE, "it's over")
	# When nobody is left to steer, they watch. When nobody is left at all, it's over.
	kill(5 - next)
	kill(next)
	await wait(4.0)
	expect(room.members[0].mind.operator.health.state == HealthComponent.State.DEAD, "takes over somebody who has a person")
	expect(pages[0].guest.has_nobody() and not pages[1].guest.has_nobody(), "doesn't know that nobody is left to steer")
	expect(pages[0].report == null, "it's over")
	kill(1)
	await wait(0.5)
	for page: Page in pages:
		expect(page.report != null and page.report.state != Mission.State.WON and page.guest.phase == Room.Phase.OVER, "page %d doesn't know that it's over" % page.guest.number)


func test_a_mixed_team_fires_together() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var guards: Array[int] = [place_guard(0, 14.0), place_guard(1, 14.0), place_guard(2, 14.0)]
	await wait(0.6)
	for guard: int in guards:
		pages[1].guest.mark(pages[1].guest.roster.people[guard])
	for i: int in 2:
		pages[i].own.aiming = true
	var is_ready: Callable = func(stage: Stage) -> bool:
		for i: int in 2:
			pages[i].own.aim_at = pages[i].guest.roster.people[guards[i]].body.head()
		return stage.squad.sync.shots.size() == 3 and stage.squad.sync.is_ready()
	await until(is_ready.bind(room.stage), 12.0)
	expect(is_ready.call(room.stage), "nobody is ready: " + room.stage.squad.sync.describe())
	await until(is_ready.bind(pages[0].guest.stage), 1.0)
	expect(is_ready.call(pages[0].guest.stage), "the others don't see how far it is")
	pages[0].guest.order(Squad.Order.SYNC_SHOT, Vector3.ZERO)
	# Each of them hears it when they do.
	var fell_after: Array[int] = [0, 0, 0]
	for i: int in 2:
		_fire_on_zero(pages[i], guards[i])
	for tick: int in 300:
		await get_tree().physics_frame
		for i: int in 3:
			if fell_after[i] == 0 and state_of(room.roster, guards[i]) == HealthComponent.State.DEAD:
				fell_after[i] = tick
	expect(fell_after.min() > 60, "somebody couldn't wait: %s" % [fell_after])
	expect(fell_after.max() - fell_after.min() < 25, "they fell after %s ticks" % [fell_after])


func _fire_on_zero(page: Page, guard: int) -> void:
	while is_instance_valid(page) and not page.lines.has("Zero!"):
		page.own.aim_at = page.guest.roster.people[guard].body.head()
		await get_tree().physics_frame
	page.own.trigger = true
	await wait(0.1)
	page.own.trigger = false


## Story 12.7: everyone may order the computer's mates about, one by one.
func test_an_order_for_one_moves_only_that_one_on_every_screen() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var kite: SquadMate = room.stage.squad.minds[2]
	var vega: SquadMate = room.stage.squad.minds[3]
	var heard: Array[Array] = []
	for page: Page in pages:
		page.guest.stage.squad.ordered.connect(func(order: Squad.Order, whom: SquadMate, by: Operator, _at: Vector3) -> void:
			heard.append([page.guest.number, order, page.guest.stage.squad.minds.find(whom), page.guest.roster.people.find(by)]))
	var there: Vector3 = room.stage.to_local(vega.path.nearest_to(vega.operator.global_position + (vega.operator.global_position - room.stage.squad.leader.global_position).normalized() * 8.0))
	var from: Stage = pages[1].guest.stage
	pages[1].guest.order(Squad.Order.MOVE, from.to_global(there), from.squad.minds[3])
	pages[1].guest.order(Squad.Order.HOLD_FIRE, Vector3.INF, from.squad.minds[3])
	await wait(1.0)
	expect(heard.has([0, Squad.Order.MOVE, 3, 1]) and heard.has([1, Squad.Order.MOVE, 3, 1]), "not everyone hears of it: %s" % [heard])
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.stage.squad.minds[3].doing() == "Holding"), 20.0)
	await wait(0.5)
	for page: Page in pages:
		var shown: Array[SquadMate] = page.guest.stage.squad.minds
		expect(shown[3].doing() == "Holding" and shown[3].post != null and page.guest.stage.to_local(shown[3].post.at).distance_to(there) < 1.0, "page %d doesn't know where Vega is" % page.guest.number)
		expect(shown[3].fire == Squad.Fire.HOLD and shown[2].fire == Squad.Fire.RETURN and shown[2].post == null, "page %d mixes them up" % page.guest.number)
		expect(place_of(page.guest.stage, 3).distance_to(there) < 1.5, "page %d shows Vega at %s" % [page.guest.number, place_of(page.guest.stage, 3)])
	expect(kite.post == null and kite.doing() == "Following", "Kite is %s, too" % kite.doing())
	# To a person it's only a wish.
	pages[1].guest.order(Squad.Order.MOVE, from.to_global(there), from.squad.minds[0])
	await wait(0.5)
	expect(heard.has([0, Squad.Order.MOVE, 0, 1]) and room.stage.squad.minds[0].post == null, "an order to a person doesn't get there: %s" % [heard])
	# Nobody hears of an order for someone who isn't there.
	kill(3)
	await wait(0.3)
	var before: int = heard.size()
	pages[1].guest.order(Squad.Order.MOVE, from.to_global(there), from.squad.minds[3])
	pages[1].guest._say([Wire.Ask.ORDER, Squad.Order.MOVE, 9, there])
	pages[1].guest._say([Wire.Ask.ORDER, Squad.Order.MOVE, -7, there])
	await wait(0.5)
	expect(heard.size() == before and room.members.size() == 2, "passes on orders for nobody")


## Story 13.6, as it says there: four screens with one plan. To a person it's only a suggestion.
func test_four_screens_show_one_plan() -> void:
	await meet_in_the_briefing(4)
	var from: Stage = pages[2].guest.stage
	var vega: SquadMate = from.squad.minds[3]
	vega.carry_out(_steps_from_the_way_in(from, [10.0, 22.0, 30.0]))
	pages[2].guest.plan_for(vega)
	# Somebody else changes their mind about Ash before the room has answered.
	var ash: SquadMate = pages[1].guest.stage.squad.minds[1]
	ash.carry_out(_steps_from_the_way_in(pages[1].guest.stage, [16.0]))
	pages[1].guest.plan_for(ash)
	var fewest: int = 9
	for i: int in 40:
		await get_tree().physics_frame
		fewest = mini(fewest, vega.steps().size())
	expect(fewest == 3, "the page that planned it forgets it again for a moment")
	_expect_the_same_plan(3, 3)
	_expect_the_same_plan(1, 1)
	expect(room.stage.squad.minds[3].steps()[0].waits, "she doesn't wait for a word before anybody is there")
	await set_out()
	if not problems.is_empty():
		return
	calm_down()
	await wait(1.0)
	_expect_the_same_plan(3, 3)
	expect(room.stage.squad.minds.all(func(mind: SquadMate) -> bool: return mind.post == null), "the computer sends a person somewhere")
	# She goes there by herself, and that's one less for everyone.
	var own: Operator = pages[3].own
	var there: Vector3 = pages[3].guest.stage.squad.minds[3].steps()[0].at
	for i: int in 400:
		if own.global_position.distance_to(there) < 2.0:
			break
		own.move = (there - own.global_position) * Vector3(1.0, 0.0, 1.0)
		own.move = own.move.normalized()
		await get_tree().physics_frame
	own.move = Vector3.ZERO
	await wait(0.8)
	_expect_the_same_plan(3, 2)
	# Without her, the computer goes on once somebody says so.
	pages[3].guest.leave()
	pages.remove_at(3)
	await wait(1.0)
	_expect_the_same_plan(3, 2)
	expect(room.stage.squad.minds[3].post == null, "sets off without a word")
	pages[0].guest.order(Squad.Order.GO, Vector3.INF, pages[0].guest.stage.squad.minds[3])
	await wait(0.6)
	for page: Page in pages:
		expect(page.guest.stage.squad.minds[3].post != null and page.guest.stage.squad.minds[3].plan.size() == 1, "page %d doesn't see her go" % page.guest.number)
	# The next attempt begins with what they had planned.
	pages[0].guest.propose()
	room._on_ended(false)
	# One of them is quicker than the room: that one hears of a plan while it still builds the level.
	var early: Guest = pages[1].guest
	var for_kite: Array = Step.pack(_steps_from_the_way_in(early.stage, [12.0]), early.stage)
	# And one still planned something for the last attempt. That comes too late, but they have to hear of the next plan.
	var late: Guest = pages[2].guest
	late._planned += 1
	late._say([Wire.Ask.STEPS, late.run, late._planned, 2] + for_kite)
	pages[0].guest.propose()
	await until(func() -> bool: return early.run == 2, 5.0)
	expect(room.roster == null, "the room has the level at once")
	early._planned += 1
	early._say([Wire.Ask.STEPS, early.run, early._planned, 2] + for_kite)
	await until(func() -> bool: return room.roster != null and pages.all(func(page: Page) -> bool: return page.guest.stage.is_prepared), 30.0)
	await wait(0.6)
	_expect_the_same_plan(3, 3)
	_expect_the_same_plan(2, 1)


## Story 14.3 with friends: anyone can send a mate to see to something, and everyone knows about it.
func test_a_mate_sees_to_it_for_everyone() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var from: Stage = pages[1].guest.stage
	var there: Array[Generator] = []
	for one: Stage in [room.stage, from, pages[0].guest.stage] as Array[Stage]:
		there.append(one.level.find_children("*", "Generator", true, false)[0])
	var kite: SquadMate = room.stage.squad.minds[2]
	var place: Vector3 = (from.level.find_children("*", "Usable", true, false).filter(func(thing: Usable) -> bool: return there[1].is_ancestor_of(thing))[0] as Usable).place_for(from.to_global(Vector3.ZERO), kite.path)
	expect(place != Vector3.INF, "there's no room next to it")
	kite.operator.put_at(room.stage.to_global(from.to_local(place)) + Vector3(0.5, 0.2, 0.0), there[0].global_position)
	from.squad.minds[2].carry_out([Step.new(place, Operator.Stance.CROUCH, Vector3.FORWARD)] as Array[Step])
	pages[1].guest.plan_for(from.squad.minds[2])
	await wait(0.6)
	for page: Page in pages:
		var step: Step = page.guest.stage.squad.minds[2].steps()[0]
		expect(step.task != null and step.task.action == "cut the power", "page %d doesn't know what Kite is up to" % page.guest.number)
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.stage.squad.minds[2].doing() == "At work"), 8.0)
	expect(pages[0].guest.stage.squad.minds[2].doing() == "At work", "the host sees that Kite is %s" % pages[0].guest.stage.squad.minds[2].doing())
	await until(func() -> bool: return there.all(func(one: Generator) -> bool: return not one.works), 8.0)
	expect(there.all(func(one: Generator) -> bool: return not one.works), "it's off for %s" % [there.map(func(one: Generator) -> bool: return not one.works)])


## Story 15.7 with friends.
func test_a_kit_is_used_up_for_everyone() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var real: Operator = room.stage.squad.minds[1].operator
	real.health.recovers_to = 0.0
	real.pack[&"first_aid"] = 2
	real.health.take_damage(60.0)
	await wait(0.4)
	var own: Operator = pages[1].own
	expect(own.pack.get(&"first_aid", 0) == 2 and own.health.health < 50.0, "their page thinks they have %s" % own.pack)
	own.treats = true
	await wait(Operator.TREATS_SECONDS + 0.8)
	own.treats = false
	await wait(0.4)
	expect(real.health.health == 100.0 and own.health.health == 100.0, "%.0f health, and %.0f on their page" % [real.health.health, own.health.health])
	expect(real.pack[&"first_aid"] == 1 and pages.all(func(page: Page) -> bool: return page.guest.stage.squad.minds[1].operator.pack[&"first_aid"] == 1), "%d kits are left" % real.pack[&"first_aid"])


## Story 15.8 with friends: the room decides whether there was one to throw.
func test_everyone_sees_the_same_smoke() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var real: Operator = room.stage.squad.minds[1].operator
	real.pack[&"smoke"] = 1
	await wait(0.4)
	var own: Operator = pages[1].own
	var there: Vector3 = place_of(room.stage, 1) + Vector3.FORWARD.rotated(Vector3.UP, own.facing()) * 9.0
	expect(own.throw_at(&"smoke", pages[1].guest.stage.to_global(there)), "their page doesn't let them throw it")
	var swings: Callable = func() -> bool: return real.throwing == &"smoke" and pages[0].guest.stage.squad.minds[1].operator.throwing == &"smoke"
	await until(swings, Operator.THROW_SECONDS)
	expect(swings.call(), "nobody sees them swing back")
	await wait(5.0)
	var clouds: Array[Vector3] = []
	for stage: Stage in stages():
		for cloud: Node in get_tree().get_nodes_in_group("smoke"):
			if stage.is_ancestor_of(cloud):
				clouds.append(stage.to_local((cloud as Node3D).global_position))
	expect(clouds.size() == 3 and clouds.all(func(at: Vector3) -> bool: return at.distance_to(clouds[0]) < 0.3), "they see it at %s" % [clouds])
	expect(real.pack[&"smoke"] == 0 and own.pack[&"smoke"] == 0, "%d are left" % real.pack[&"smoke"])
	# Somebody's page that throws what they don't have.
	own.pack[&"smoke"] = 1
	own.throw_at(&"smoke", pages[1].guest.stage.to_global(there))
	await wait(4.0)
	expect(get_tree().get_nodes_in_group("smoke").filter(func(cloud: Node) -> bool: return room.stage.is_ancestor_of(cloud)).size() == 1, "the room believes in a second one")


## Whoever looks at it is blind, on their own page and for the room, and so are the guards.
func test_everyone_sees_the_same_flash() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var real: Operator = room.stage.squad.minds[1].operator
	real.pack[&"flash"] = 1
	var guard: Operator = room.roster.people[place_guard(1, 20.0)]
	guard.aim_at = real.sight().origin
	var ahead: Vector3 = real.global_position.direction_to(guard.global_position)
	await wait(0.4)
	# The first one looks the other way, and the second one doesn't.
	pages[0].own.aim_at = pages[0].own.global_position - ahead * 50.0
	pages[1].own.aim_at = pages[1].own.global_position + ahead * 50.0
	expect(pages[1].own.throw_at(&"flash", pages[1].guest.stage.to_global(place_of(room.stage, 1) + ahead * 12.0)), "their page doesn't let them throw it")
	await until(func() -> bool: return pages[1].own.is_blind(), 5.0)
	await wait(0.3)
	expect(pages[1].own.is_blind() and not pages[0].own.is_blind(), "blind are %s" % [[pages[0].own.is_blind(), pages[1].own.is_blind()]])
	expect(real.is_blind() and guard.is_blind(), "in the room, blind are %s" % [[real.is_blind(), guard.is_blind()]])


## Story 16.2 with friends: it flies on every page, but only the room says whom it hurts.
func test_everyone_sees_a_grenade_from_a_launcher() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var real: Operator = room.stage.squad.minds[1].operator
	real.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	var own: Operator = pages[1].own
	own.carry(Loadout.from_words(["rifle launcher", "pistol"]))
	var index: int = place_guard(1, 40.0)
	var guard: Operator = room.roster.people[index]
	await wait(0.5)
	expect(own.pack[Grenade.LAUNCHED] == 4, "their page thinks they have %d" % own.pack[Grenade.LAUNCHED])
	own.aim_at = pages[1].guest.roster.people[index].middle()
	own.aiming = true
	await until(func() -> bool: return own.raised >= 1.0, 3.0)
	var shots: Array[int] = [0]
	for stage: Stage in stages():
		stage.squad.minds[1].operator.fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	expect(own.launch_at(pages[1].guest.roster.people[index].global_position), "their page doesn't let them fire it")
	var flies: Callable = func() -> bool: return stages().all(func(stage: Stage) -> bool: return not stage.find_children("*", "Grenade", true, false).is_empty())
	await until(flies, 1.0)
	expect(flies.call(), "not everybody sees it fly")
	await until(func() -> bool: return guard.health.state != HealthComponent.State.UP, 8.0)
	await wait(0.4)
	expect(guard.health.state != HealthComponent.State.UP and pages.all(func(page: Page) -> bool: return page.guest.roster.people[index].health.state != HealthComponent.State.UP),
			"the guard has %.0f left" % guard.health.health)
	expect(real.pack[Grenade.LAUNCHED] == 3 and own.pack[Grenade.LAUNCHED] == 3, "%d and %d are left" % [real.pack[Grenade.LAUNCHED], own.pack[Grenade.LAUNCHED]])
	expect(shots[0] == 0, "their rifle goes off along with it, %d times" % shots[0])


## Story 14.4 with friends: one lays it, everyone sees it, and whoever laid it sets it off.
func test_everyone_sees_a_charge_that_waits() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var sapper: Operator = room.stage.squad.minds[1].operator
	expect(room.members[1].mind.operator == sapper, "the second person isn't Ash")
	sapper.charges = 1
	await wait(0.4)
	expect(pages[1].own.charges == 1, "their page thinks they have %d" % pages[1].own.charges)
	pages[1].own.lays = true
	await wait(Operator.LAYS_SECONDS + 0.8)
	pages[1].own.lays = false
	await wait(0.4)
	expect(room.stage.squad.laid.size() == 1 and sapper.charges == 0, "the room knows of %d" % room.stage.squad.laid.size())
	if room.stage.squad.laid.is_empty():
		return
	var at: Vector3 = room.stage.to_local(room.stage.squad.laid[0].global_position)
	for page: Page in pages:
		var there: Array[Charge] = page.guest.stage.squad.laid
		expect(there.size() == 1 and page.guest.stage.to_local(there[0].global_position).distance_to(at) < 0.1, "page %d shows %d" % [page.guest.number, there.size()])
		page.own.put_at(page.guest.stage.to_global(at + Vector3(12.0 + page.guest.number, 0.3, 0.0)), page.guest.stage.to_global(at))
	pages[0].guest.set_off()
	await wait(0.5)
	expect(room.stage.squad.laid.size() == 1, "somebody sets off what another person laid")
	var blasts: Array[Vector3] = []
	SignalBus.exploded.connect(func(where: Vector3, _radius: float) -> void: blasts.append(where))
	pages[1].guest.set_off()
	await wait(0.6)
	expect(room.stage.squad.laid.is_empty() and pages.all(func(page: Page) -> bool: return page.guest.stage.squad.laid.is_empty()), "it's still there")
	expect(blasts.size() == 3, "%d of the room and both pages see it go off" % blasts.size())


## Story 14.5 with friends: whoever gives the order, and whoever shoots.
func test_covering_fire_works_for_everyone() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var guard: Operator = room.roster.people[place_guard(1, 24.0)]
	var ai: EnemyAI = guard.get_node("EnemyAI")
	var mark: Taggable = guard.get_node("Tag")
	mark.is_tagged = true
	await wait(0.4)
	var kite: SquadMate = room.stage.squad.minds[2]
	pages[1].guest.order(Squad.Order.OPEN_FIRE, pages[1].guest.stage.to_global(room.stage.to_local(mark.target())), pages[1].guest.stage.squad.minds[2])
	await wait(0.4)
	expect(kite.covers == mark, "the room doesn't know which mark it's about")
	pages[1].guest.order(Squad.Order.HOLD_FIRE, Vector3.INF, pages[1].guest.stage.squad.minds[2])
	await wait(0.4)
	expect(kite.covers == null, "doesn't stop")
	# Only the person's page knows where their rounds go.
	guard.health.health = guard.health.maximum
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	var own: Operator = pages[1].own
	var eye: Vector3 = room.stage.squad.minds[1].operator.sight().origin
	var beside: Vector3 = guard.body.head() + eye.direction_to(guard.body.head()).cross(Vector3.UP).normalized()
	own.aim_at = pages[1].guest.stage.to_global(room.stage.to_local(beside))
	own.aiming = true
	await wait(1.0)
	own.trigger = true
	await wait(0.1)
	own.trigger = false
	await wait(0.6)
	expect(guard.stance == Operator.Stance.CROUCH and guard.health.health == 100.0, "it doesn't duck from a person's rounds, and has %.0f health left" % guard.health.health)
	pages[1].guest.order(Squad.Order.OPEN_FIRE, Vector3.INF, pages[1].guest.stage.squad.minds[2])
	await wait(0.4)
	expect(kite.covers == null and kite.fire == Squad.Fire.OPEN, "without a mark it's about one all the same")


## Story 14.6 with friends: the computer's drones listen to everybody, and people's only to them.
func test_everyone_can_send_kites_drone() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var kite: Operator = room.stage.squad.minds[2].operator
	var spot: Vector3 = room.stage.to_local(kite.global_position) + Vector3(6.0, 14.0, 0.0)
	pages[1].guest.watch(pages[1].guest.stage.squad.minds[2], pages[1].guest.stage.to_global(spot))
	pages[1].guest.watch(pages[1].guest.stage.squad.minds[0], pages[1].guest.stage.to_global(spot))
	await until(func() -> bool: return room.stage.to_local(kite.drone.global_position).distance_to(spot) < 0.6, 15.0)
	await wait(0.4)
	expect(room.stage.squad.minds[0].operator.drone.watches == Vector3.INF, "somebody sent another person's drone")
	for page: Page in pages:
		var copy: Drone = page.guest.stage.squad.minds[2].operator.drone
		expect(copy.is_in_the_air() and page.guest.stage.to_local(copy.global_position).distance_to(spot) < 0.8 and page.guest.stage.to_local(copy.watches).distance_to(spot) < 0.1,
				"on page %d it's at %s" % [page.guest.number, page.guest.stage.to_local(copy.global_position)])
	pages[0].guest.watch(pages[0].guest.stage.squad.minds[2], Vector3.INF)
	await wait(0.5)
	expect(kite.drone.watches == Vector3.INF and kite.drone.state == Drone.State.RETURNS, "nobody else can call it home")
	expect(pages[1].guest.stage.squad.minds[2].operator.drone.watches == Vector3.INF, "the other page doesn't know")


## Story 13.6: whatever a page says, nobody ends up in a wall.
func test_the_room_checks_every_step() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var from: Stage = pages[1].guest.stage
	var good: Array[Step] = _steps_from_the_way_in(from, [14.0, 20.0])
	var wall: CollisionShape3D = from.level.find_children("*", "CollisionShape3D", true, false).filter(func(part: CollisionShape3D) -> bool:
			var box: BoxShape3D = part.shape as BoxShape3D
			return part.get_parent() is Solid and box and box.size.y > 2.0 and minf(box.size.x, box.size.z) < 0.5 and maxf(box.size.x, box.size.z) > 3.0)[0]
	var in_a_wall: Step = _steps_from_the_way_in(from, [14.0])[0]
	in_a_wall.at = wall.global_position + Vector3.DOWN * (wall.shape as BoxShape3D).size.y / 2.0
	var outside: Step = _steps_from_the_way_in(from, [14.0])[0]
	outside.at += Vector3.RIGHT * 4000.0
	var up_in_the_air: Step = _steps_from_the_way_in(from, [14.0])[0]
	up_in_the_air.at += Vector3.UP * 6.0
	var vega: SquadMate = from.squad.minds[3]
	vega.carry_out([good[0], in_a_wall, outside, up_in_the_air, good[1]] as Array[Step])
	pages[1].guest.plan_for(vega)
	await wait(0.6)
	_expect_the_same_plan(3, 2)
	expect(vega.steps().map(func(step: Step) -> int: return step.id) == [good[0].id, good[1].id], "keeps the wrong ones")
	# None of this makes any sense.
	var junk: Array[Array] = []
	var packed: Array = Step.pack(good, from)
	var nowhere: PackedVector3Array = packed[0].duplicate()
	nowhere[0].x = NAN
	junk.append([1, 9, 3, nowhere, packed[1], packed[2]])
	junk.append([1, 9, 3, packed[0].slice(1), packed[1], packed[2]])
	junk.append([1, 9, 3, packed[0], packed[1], packed[2].slice(1)])
	junk.append([1, 9, 4, packed[0], packed[1], packed[2]])
	junk.append([1, 9, -1, packed[0], packed[1], packed[2]])
	var many: Array = Step.pack(_steps_from_the_way_in(from, [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0, 18.0]), from)
	junk.append([1, 9, 3, many[0], many[1], many[2]])
	for message: Array in junk:
		pages[1].guest._say([Wire.Ask.STEPS] + message)
	# This one only comes too late, from a place that isn't there any more.
	pages[1].guest._say([Wire.Ask.STEPS, 0, 9, 3, PackedVector3Array(), PackedByteArray(), PackedInt32Array()])
	await wait(0.6)
	expect(room.members[1]._junk == junk.size(), "%d of %d are junk" % [room.members[1]._junk, junk.size()])
	_expect_the_same_plan(3, 2)


## Time goes on while friends plan, so a plan can be about something that's done already.
func test_a_plan_that_comes_late_sends_nobody_back() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	var stage: Stage = pages[0].guest.stage
	var vega: SquadMate = stage.squad.minds[3]
	vega.carry_out(_steps_from_the_way_in(stage, [6.0, 26.0]))
	pages[0].guest.plan_for(vega)
	var real: SquadMate = room.stage.squad.minds[3]
	await until(func() -> bool: return real.steps().size() == 2 and real.post == real.steps()[0], 2.0)
	var late: Array = Step.pack(vega.steps() + _steps_from_the_way_in(stage, [32.0]), stage)
	await until(func() -> bool: return real.steps().size() == 1, 20.0)
	expect(real.steps().size() == 1, "she never gets to the first one")
	pages[0].guest._planned += 1
	pages[0].guest._say([Wire.Ask.STEPS, pages[0].guest.run, pages[0].guest._planned, 3] + late)
	await wait(0.6)
	expect(real.steps().map(func(step: Step) -> int: return step.id) == Array(late[2]).slice(1) and real.post == real.steps()[0], "she goes back to where she was: %d steps" % real.steps().size())
	_expect_the_same_plan(3, 2)


## So many metres from where people get in, toward the middle.
func _steps_from_the_way_in(stage: Stage, away: Array) -> Array[Step]:
	var start: Vector3 = stage.to_global(stage.level.entries[Arrival.Kind.FOOT][-1])
	var steps: Array[Step] = []
	for metres: float in away:
		var step: Step = Step.new(stage.squad.minds[0].path.nearest_to(start.move_toward(Vector3(stage.global_position.x, start.y, stage.global_position.z), metres)), Operator.Stance.CROUCH, Vector3.FORWARD)
		step.speed = Step.Speed.RUN
		steps.append(step)
	return steps


## The room and every page have the same steps for this one, and so many.
func _expect_the_same_plan(index: int, count: int) -> void:
	var real: Array = Step.pack(room.stage.squad.minds[index].steps(), room.stage)
	expect(real[1].size() == count, "the room has %d steps for number %d" % [real[1].size(), index])
	for page: Page in pages:
		var shown: Array = Step.pack(page.guest.stage.squad.minds[index].steps(), page.guest.stage)
		var is_same: bool = shown[1] == real[1] and shown[2] == real[2]
		for i: int in real[0].size():
			is_same = is_same and shown[0][i].distance_to(real[0][i]) < 0.05
		expect(is_same, "page %d shows other steps for number %d: %s instead of %s" % [page.guest.number, index, shown, real])


func test_nobody_gets_away_with_cheating() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	# Nor does the computer, which has marked whoever it could see from here.
	for mind: SquadMate in room.stage.squad.minds.slice(2):
		mind.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.3)
	for roster: Roster in [room.roster, pages[0].guest.roster, pages[1].guest.roster] as Array[Roster]:
		for tag: Taggable in roster.tags:
			tag.is_tagged = false
	var cheat: Guest = pages[1].guest
	var truth: Operator = room.roster.people[1]
	# Further than anyone could walk.
	var before: Vector3 = truth.global_position
	pages[1].own.global_position += Vector3(30.0, 0.0, 0.0)
	await wait(1.0)
	expect(truth.global_position.distance_to(before) < 9.0, "believes that someone jumped %.0f m" % truth.global_position.distance_to(before))
	expect(gap(pages[1], 1) < 0.5, "doesn't put them back")
	# Through a wall that only the room knows about.
	var wall: StaticBody3D = add_box(Vector3(12.0, 4.0, 0.2), Vector3.ZERO)
	wall.global_position = truth.global_position + Vector3(0.0, 1.0, -1.5)
	pages[1].own.move = Vector3.FORWARD
	await wait(1.5)
	pages[1].own.move = Vector3.ZERO
	await wait(0.5)
	expect(truth.global_position.z > wall.global_position.z, "walks through a wall")
	wall.queue_free()
	# Hits without a shot, from somewhere else, on someone who isn't there, and faster than any weapon fires.
	var guard: int = place_guard(1, 12.0)
	var far: int = guard + 1
	await wait(0.6)
	var at: Vector3 = cheat.stage.to_local(cheat.roster.people[guard].middle())
	cheat._say([Wire.Ask.HIT, false, guard, Hitbox.Zone.HEAD, at])
	await wait(0.3)
	expect(state_of(room.roster, guard) == HealthComponent.State.UP, "counts a hit without a shot")
	var eye: Vector3 = cheat.stage.to_local(pages[1].own.sight().origin)
	cheat._say([Wire.Ask.SHOT, eye + Vector3.UP * 20.0, Vector3.DOWN])
	cheat._say([Wire.Ask.HIT, false, guard, Hitbox.Zone.HEAD, at])
	await wait(0.3)
	expect(state_of(room.roster, guard) == HealthComponent.State.UP, "counts a shot from somewhere else")
	cheat._say([Wire.Ask.SHOT, eye, Vector3.FORWARD])
	cheat._say([Wire.Ask.HIT, false, far, Hitbox.Zone.HEAD, at])
	await wait(0.3)
	expect(state_of(room.roster, far) == HealthComponent.State.UP, "counts a hit on someone who isn't there")
	var shots: Array[int] = [0]
	truth.fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	for i: int in 60:
		cheat._say([Wire.Ask.SHOT, eye, Vector3.FORWARD])
	await wait(0.5)
	expect(shots[0] > 0 and shots[0] < 14, "fires %d times in half a second" % shots[0])
	expect(room.members.size() == 2, "throws out someone with a bad connection")
	# Somebody it can't see, and then the one right in front of it.
	var tag_of: Callable = func(roster: Roster, index: int) -> Taggable: return roster.people[index].get_node("Tag")
	cheat.tag(tag_of.call(cheat.roster, far))
	cheat.mark(cheat.roster.people[far])
	await wait(0.4)
	expect(not (tag_of.call(room.roster, far) as Taggable).is_tagged and room.stage.squad.sync.shots.is_empty(), "marks a guard whom nobody there can see")
	pages[1].own.aim_at = cheat.roster.people[guard].middle()
	await wait(0.4)
	cheat.tag(tag_of.call(cheat.roster, guard))
	expect(not (tag_of.call(cheat.roster, guard) as Taggable).is_tagged, "a page decides about marks by itself")
	await wait(0.4)
	expect((tag_of.call(cheat.roster, guard) as Taggable).is_tagged, "doesn't believe that somebody right there was seen")
	# A clock that has run for longer than the world, and numbers too large to tell apart.
	var look: PackedByteArray = []
	Wire.Look.of(pages[1].own, cheat.stage.global_position).append_to(look)
	cheat.process_mode = Node.PROCESS_MODE_DISABLED
	await wait(0.3)
	for i: int in 4:
		cheat._say([Wire.Ask.HERE, cheat._turn, (1 << 62) + i, look, 0, Vector3.ZERO])
	await wait(0.5)
	expect(truth.global_position.is_finite(), "somebody is nowhere")


## The page has a button for it only in the middle of a mission. Rooms can't rely on that.
func test_nobody_calls_the_helicopter_before_theres_a_place() -> void:
	await fill_a_room(1)
	expect(room.stage == null, "the room has a place already, so this test needs an earlier moment")
	pages[0].guest._say([Wire.Ask.HELICOPTER])
	await wait(0.3)
	expect(room.members.size() == 1 and room.members[0]._junk == 0, "that counts as junk")


## Every flight begins with some leeway. Whoever takes off again with every word still gets no further than anybody else.
func test_taking_off_again_makes_no_drone_faster() -> void:
	await begin_a_mission(1)
	if not problems.is_empty():
		return
	calm_down()
	await wait(0.5)
	var cheat: Guest = pages[0].guest
	cheat.process_mode = Node.PROCESS_MODE_DISABLED
	var look: PackedByteArray = []
	Wire.Look.of(pages[0].own, cheat.stage.global_position).append_to(look)
	var drone: Drone = room.roster.people[0].drone
	var from: Vector3 = room.stage.to_local(room.roster.people[0].global_position) + Vector3.UP
	var highest: float = 0.0
	for i: int in 16:
		cheat._say([Wire.Ask.HERE, cheat._turn, Engine.get_physics_frames(), look, i + 1, from + Vector3.UP * 1.9 * i])
		await get_tree().physics_frame
		highest = maxf(highest, room.stage.to_local(drone.global_position).y - from.y)
	expect(drone.is_in_the_air() and highest < 12.0, "after a quarter of a second, it's %.0f m up" % highest)


## Story 11.6.
## The room decides about that. Whoever flies it is back in their own boots, and can't send up another one.
func test_a_drone_thats_shot_down_is_gone_for_everyone() -> void:
	await begin_a_mission(4)
	calm_down()
	var kite: Page = pages[2]
	var one: int = kite.guest.roster.people.find(kite.own)
	var drone: Drone = kite.own.drone
	expect(drone.fly(), "can't start")
	drone.steer(Vector3(0.0, 1.0, 0.0))
	await wait(2.5)
	# What hits it on a page is only for show.
	drone.health.take_damage(INF)
	await wait(0.5)
	expect(drone.state == Drone.State.FLOWN, "a page decides about it")
	var falls_from: float = _spot(room.stage, one).y
	_drones(one)[0].health.take_damage(INF)
	await wait(0.7)
	expect(_drones(one).all(func(copy: Drone) -> bool: return copy.state == Drone.State.LOST and not copy.is_along), "not everyone knows: %s" % [_drones(one).map(func(copy: Drone) -> int: return copy.state)])
	expect(pages.all(func(page: Page) -> bool: return page.lines.count("They shot my drone down.") == 1), "not everyone hears it: %s" % [pages.map(func(page: Page) -> Array: return page.lines)])
	await wait(3.0)
	for stage: Stage in stages():
		expect(_spot(stage, one).y < falls_from - 5.0 and _spot(stage, one).distance_to(_spot(room.stage, one)) < 0.5, "it lies %.1f m from where it is" % _spot(stage, one).distance_to(_spot(room.stage, one)))
	expect(not drone.fly(), "there's another one")
	await wait(0.5)
	expect(_drones(one)[0].state == Drone.State.LOST, "the room lets it fly again")


## Story 17.3 with friends: the same ones in the same places, and whoever hits one hits it for everybody. How far the host has
## come decides whether they fly.
func test_their_drones_are_the_same_for_everyone() -> void:
	await fill_a_room(2)
	pages[0].guest.plan.level = &"valley"
	pages[0].guest.plan.moment = 1
	pages[0].guest.propose()
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.stage and page.guest.stage.is_prepared), 40.0)
	await set_out()
	calm_down()
	await wait(2.0)
	var copies: Array[Sentinel] = []
	for stage: Stage in stages():
		copies.append(Sentinel.all_of(stage)[0] if Sentinel.all_of(stage).size() == 2 else null)
	expect(null not in copies, "not everyone has two of them")
	if not problems.is_empty():
		return
	var there: Callable = func(i: int) -> Vector3: return stages()[i].to_local(copies[i].global_position)
	for i: int in 3:
		expect((there.call(i) as Vector3).distance_to(there.call(0)) < 1.5 and copies[i]._way.angle_to(copies[0]._way) < 0.2, "one is at %s and looks %s, in the room it's at %s and looks %s" % [there.call(i), copies[i]._way, there.call(0), copies[0]._way])
	# It finds the second one, from somewhere without a tree in between.
	var one: Operator = room.roster.people[1]
	for i: int in 16:
		copies[0].global_position = one.global_position + Vector3.UP * 14.0 + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0) * 6.0
		if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(copies[0].global_position, one.middle(), Sentinel.WORLD | Drone.TREETOPS)).is_empty():
			break
	copies[0].route = [room.stage.level.garrison.to_local(copies[0].global_position)]
	copies[0]._next = 0
	await until(func() -> bool: return copies[1].noticed.get(pages[0].own, 0.0) > 0.0 or copies[2].noticed.get(pages[1].own, 0.0) > 0.0, 5.0)
	expect(copies[2].noticed.get(pages[1].own, 0.0) > 0.0, "whoever it looks at doesn't hear of it")
	await until(func() -> bool: return copies.all(func(copy: Sentinel) -> bool: return copy.follows != null), 6.0)
	for i: int in 3:
		expect(copies[i].follows and copies[i].follows.call_sign == copies[0].follows.call_sign, "somebody sees that it follows %s" % copies[i].follows)
	# The first one shoots it down.
	var shooter: Operator = pages[0].own
	shooter.aiming = true
	for i: int in 200:
		shooter.aim_at = copies[1].global_position
		shooter.trigger = i > 60 and i % 40 < 5
		await get_tree().physics_frame
		if not copies[0].works:
			break
	shooter.trigger = false
	await wait(0.5)
	expect(copies.all(func(copy: Sentinel) -> bool: return not copy.works), "it still works for %s" % [copies.map(func(copy: Sentinel) -> bool: return copy.works)])
	# Next time, the uplink is gone.
	pages[0].guest.plan.is_blinded = true
	pages[0].guest.plan.level = &"forest"
	pages[0].guest.propose()
	pages[0].guest.plan.level = &"valley"
	pages[0].guest.propose()
	await until(func() -> bool: return stages().all(func(stage: Stage) -> bool: return stage.level_name == &"valley" and stage.is_prepared and not stage.mission), 40.0)
	await wait(0.3)
	expect(room.plan.is_blinded and pages[1].guest.plan.is_blinded and stages().all(func(stage: Stage) -> bool: return Sentinel.all_of(stage).is_empty()), "without the uplink, %s of them fly" % [stages().map(func(stage: Stage) -> int: return Sentinel.all_of(stage).size())])
	# The next host hasn't been to Skyhook ridge yet.
	pages[0].guest.plan.is_blinded = false
	pages[0].guest.propose()
	await until(func() -> bool: return stages().all(func(stage: Stage) -> bool: return stage.is_prepared and not Sentinel.all_of(stage).is_empty()), 40.0)
	expect(stages().all(func(stage: Stage) -> bool: return not Sentinel.all_of(stage).is_empty()), "with it, %s of them fly" % [stages().map(func(stage: Stage) -> int: return Sentinel.all_of(stage).size())])


## Story 17.2 with friends. Page and room agree about where a drone has to stop, so nobody loses the controls there.
func test_a_jammer_stops_a_drone_for_everyone() -> void:
	await begin_a_mission(1)
	calm_down()
	var at: Vector3 = place_of(room.stage, 0) + Vector3(0.0, 0.0, -Jammer.REACH_M - 12.0)
	var jammers: Array[Jammer] = []
	for stage: Stage in stages():
		var jammer: Jammer = Jammer.new()
		jammer.position = at
		stage.add_child(jammer)
		jammers.append(jammer)
	var drone: Drone = pages[0].own.drone
	expect(drone.fly(), "can't start")
	drone.look(0.0, 0.0)
	drone.steer(Vector3.UP)
	await wait(3.0)
	drone.steer(Vector3.FORWARD)
	var has_it: bool = true
	for i: int in 60:
		await wait(0.1)
		has_it = has_it and drone.state == Drone.State.FLOWN and _drones(0)[0].state == Drone.State.FLOWN
	var away: Array = stages().map(func(stage: Stage) -> float: return _flat_m(_spot(stage, 0) - at))
	expect(has_it, "the player loses the controls")
	expect(away.all(func(m: float) -> bool: return m > Jammer.REACH_M and m < Jammer.REACH_M + 5.0), "it stops %s m from the jammer" % [away])
	jammers.map(func(jammer: Jammer) -> void: jammer.stop())
	await wait(2.0)
	expect(_flat_m(_spot(room.stage, 0) - at) < Jammer.REACH_M - 3.0, "with the jammer off, it still stops %.1f m from it" % _flat_m(_spot(room.stage, 0) - at))


func test_everyone_sees_every_drone() -> void:
	await begin_a_mission(4)
	calm_down()
	var kite: Page = pages[2]
	var one: int = kite.guest.roster.people.find(kite.own)
	var guard: int = place_guard(one, 18.0)
	await wait(0.3)
	for page: Page in pages:
		page.guest.roster.tags[_tag_number(guard)].is_tagged = false
	room.roster.tags[_tag_number(guard)].is_tagged = false
	var drone: Drone = kite.own.drone
	expect(drone.fly(), "can't start")
	drone.steer(Vector3(0.0, 1.0, 0.0))
	await wait(2.0)
	expect(_drones(one).all(func(copy: Drone) -> bool: return copy.state == Drone.State.FLOWN), "not everyone knows that it flies: %s" % [_drones(one).map(func(copy: Drone) -> int: return copy.state)])
	var to: Vector3 = kite.guest.roster.people[guard].global_position - drone.global_position
	drone.look(atan2(-to.x, -to.z), -0.5)
	drone.steer(Vector3.FORWARD)
	await wait(1.0)
	var off_m: float = 0.0
	for tick: int in 30:
		await get_tree().physics_frame
		for page: Page in pages:
			off_m = maxf(off_m, _spot(page.guest.stage, one).distance_to(_spot(kite.guest.stage, one)))
	expect(off_m > 0.5 and off_m < 6.0, "on its way, the screens are up to %.1f m apart" % off_m)
	drone.let_go()
	await wait(1.5)
	for stage: Stage in stages():
		expect(_spot(stage, one).distance_to(_spot(room.stage, one)) < 0.3, "it hovers %.1f m from where it is" % _spot(stage, one).distance_to(_spot(room.stage, one)))
	expect(_drones(one).all(func(copy: Drone) -> bool: return copy.state == Drone.State.HOVERS), "not everyone knows that it hovers")
	expect(pages.all(func(page: Page) -> bool: return page.guest.roster.tags[_tag_number(guard)].is_tagged), "not everyone sees what it marks")

	# Somebody opens the menu, and somebody new comes along.
	kite.guest.is_in_menu = true
	pages[1].guest.leave()
	await wait(2.0)
	pages[1].queue_free()
	pages.remove_at(1)
	kite.guest.is_in_menu = false
	await wait(1.0)
	for copy: Drone in _drones(one):
		expect(copy.state == Drone.State.HOVERS and absf(copy.battery - _drones(one)[0].battery) < 0.01, "one screen shows %d%% and the room %d%%" % [copy.battery * 100.0, _drones(one)[0].battery * 100.0])
	kite.guest.call_home()
	await until(func() -> bool: return _drones(one).all(func(copy: Drone) -> bool: return copy.state == Drone.State.PACKED), 12.0)
	expect(_drones(one).all(func(copy: Drone) -> bool: return copy.state == Drone.State.PACKED), "not everyone sees it come home: %s" % [_drones(one).map(func(copy: Drone) -> int: return copy.state)])

	# A new battery is up to the room as well.
	_drones(one)[0].charge = 0.05
	await wait(0.5)
	expect(absf(drone.battery - 0.05) < 0.01, "the page doesn't know that the battery is empty")
	kite.own.changes_battery = true
	await wait(Drone.CHANGE_SECONDS + 0.6)
	expect(_drones(one).all(func(copy: Drone) -> bool: return copy.battery == 1.0 and copy.spares == 1), "not everyone has seen the new battery: %s" % [_drones(one).map(func(copy: Drone) -> float: return copy.battery)])


## Story 16.5 with friends: the room decides when a pulse goes off, and then it's dark on every screen.
func test_a_pulse_goes_off_for_everyone() -> void:
	await meet_in_the_briefing(3)
	var pack: PackedStringArray = ["rifle", "pistol", "drone 1", "pulse 1"]
	pages[0].guest._say([Wire.Ask.READY, true, [pack, 0, 0, 0]])
	for page: Page in pages.slice(1):
		page.guest.say_ready(true)
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.own != null), 30.0)
	calm_down()
	await wait(0.4)
	var lamps: Array[Lamp] = []
	for stage: Stage in stages():
		lamps.append(Lamp.new())
		stage.add_child(lamps[-1])
		lamps[-1].global_position = stage.squad.minds[0].operator.global_position + Vector3(4.0, 5.0, 0.0)
	var shine: Callable = func() -> Array: return lamps.map(func(lamp: Lamp) -> bool: return lamp.light_at(lamp.global_position + Vector3.DOWN) > 0.0)
	var own: Drone = pages[0].own.drone
	# Not on the ground, and nobody without one.
	for page: Page in pages.slice(0, 2):
		page.guest.use_module(page.own.global_position)
	await wait(0.6)
	expect(shine.call() == [true, true, true, true], "it goes off in the pack: %s" % [shine.call()])
	own.fly()
	own.steer(Vector3.UP)
	await wait(1.5)
	own.steer(Vector3.ZERO)
	for time: int in 3:
		pages[0].guest.use_module(own.global_position)
	await wait(0.8)
	expect(shine.call() == [false, false, false, false], "afterwards they shine %s" % [shine.call()])
	var charges: Array = _drones(0).map(func(drone: Drone) -> float: return snappedf(drone.charge, 0.01))
	expect(_drones(0).all(func(drone: Drone) -> bool: return drone.charge > 0.6 and drone.charge < 0.76 and drone.ready_in > 0.0), "it went off more than once, or not at all: %s" % [charges])
	await wait(Pulse.SECONDS)
	expect(shine.call() == [true, true, true, true], "20 s later they shine %s" % [shine.call()])
	expect(room.members.map(func(member: Member) -> int: return member._junk) == [0, 0, 0], "that counts as junk")


func test_the_room_stops_a_drone_that_cheats() -> void:
	await begin_a_mission(1)
	calm_down()
	var page: Page = pages[0]
	var one: int = page.guest.roster.people.find(page.own)
	var drone: Drone = page.own.drone
	var real: Drone = _drones(one)[0]
	drone.fly()
	drone.steer(Vector3.UP)
	await wait(2.5)
	drone.steer(Vector3.ZERO)
	await wait(0.6)
	var before: Vector3 = _spot(room.stage, one)
	expect(before.y > page.own.position.y + 8.0, "a fair flight only gets it %.1f m up" % (before.y - page.own.position.y))

	drone.global_position += Vector3(30.0, 0.0, 0.0)
	await wait(0.8)
	expect(_spot(room.stage, one).distance_to(before) < 1.0 and real.state == Drone.State.HOVERS, "flies too fast")
	expect(drone.state == Drone.State.HOVERS and _spot(page.guest.stage, one).distance_to(before) < 1.0, "the page still thinks it got away with that")

	# As far as it may go, and then on.
	var out: Vector3 = (-page.own.position * Vector3(1.0, 0.0, 1.0)).normalized()
	real.global_position = room.stage.squad.minds[one].operator.global_position + out * (Drone.KINDS[&"drone"].range_m - 4.0) + Vector3.UP * 30.0
	await wait(0.6)
	expect(drone.fly(), "can't take over again")
	for tick: int in 180:
		drone.steer(Vector3.ZERO)
		drone.global_position += out * 0.1
		await get_tree().physics_frame
	await wait(0.5)
	expect(real.strain() < 1.08 and real.state != Drone.State.FLOWN, "flies %.0f m away" % (real.strain() * Drone.KINDS[&"drone"].range_m))

	real.state = Drone.State.PACKED
	real.charge = 0.05
	await wait(0.5)
	drone.charge = 1.0
	expect(drone.fly(), "the page can't pretend to have a battery")
	await wait(0.6)
	expect(real.state == Drone.State.PACKED and drone.state == Drone.State.PACKED, "starts without a battery")


func test_junk_doesnt_disturb_anybody() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	calm_down()
	var line: Line = pages[1].guest._line
	var goes_wrong: Array[Array] = [
		[Wire.Ask.PLAN, "../../secrets", 0, 0, 0], [Wire.Ask.PLAN, "alpine", 0, 0, 0], [Wire.Ask.READY, true, [PackedStringArray(["laser", "pistol"])]],
		[Wire.Ask.READY, true, Specialist.ALL.map(func(_who: Specialist) -> PackedStringArray: return ["laser", "pistol"])], [Wire.Ask.READY, true, [1, 2, 3, 4]], [Wire.Ask.PICK, 4], [Wire.Ask.PICK, -1],
		[Wire.Ask.MARK, 9999], [Wire.Ask.TAG, -1], [Wire.Ask.MORTAR, Vector3.ONE * 1.0e9], [Wire.Ask.ORDER, 77, -1, Vector3.ZERO],
		[Wire.Ask.HIT, true, 100000, 0, Vector3.ZERO], [Wire.Ask.SHOT, Vector3.ZERO, Vector3.ZERO], [Wire.Ask.HELLO, Wire.VERSION]]
	for message: Array in goes_wrong:
		line.send(Wire.write(message))
	line.send(PackedByteArray([1, 2, 3]))
	line.send(PackedByteArray())
	await wait(0.4)
	expect(room.members.size() == 2, "throws someone out for a few mistakes")
	expect(room.plan.level == &"forest" and room.stage.mission.state == Mission.State.ACTIVE, "listens to it")
	for i: int in Member.MOST_JUNK:
		line.send("junk".to_utf8_buffer())
	await wait(0.4)
	expect(room.members.size() == 1 and not pages[1].guest._line, "puts up with anything")
	var before: Vector3 = place_of(room.stage, 0)
	pages[0].own.move = Vector3.BACK
	await wait(1.0)
	expect(place_of(room.stage, 0).distance_to(before) > 1.5, "the other one can't go on")
	# Someone who floods the room is out as well, and so is somebody who doesn't say hello.
	var flood: Page = join()
	await until(func() -> bool: return flood.guest.number >= 0, 3.0)
	for i: int in 1000:
		flood.guest._say([Wire.Ask.HERE, 0, 0, PackedByteArray(), false, Vector3.ZERO])
	await wait(0.4)
	expect(room.members.size() == 1, "puts up with a flood")
	var silent: SlowLine = SlowLine.new()
	silent.other = SlowLine.new()
	silent.other.other = silent
	room.let_in(silent)
	await wait(Room.KNOCKS_SECONDS + 0.5)
	expect(silent.is_cut, "leaves the door open")


## Programs that speak just enough WebSocket to make trouble. No browser does any of this.
func test_whoever_never_listens_has_to_go() -> void:
	var door: Door = Door.new()
	add_child(door)
	room = door.room
	# One that never answers again after saying hello. Its place has to be free before a real page gives up and comes back.
	var silent: StreamPeerTCP = await _call(door)
	var began: int = Time.get_ticks_msec()
	# One that doesn't leave when it's told to.
	var stubborn: StreamPeerTCP = await _call(door)
	for i: int in Member.MOST_JUNK + 1:
		stubborn.put_data(_frame(2, "junk".to_utf8_buffer()))
	# One that asks and asks, and doesn't read the answers.
	var deaf: StreamPeerTCP = await _call(door)
	expect(room.members.size() == 2, "%d are in the room" % room.members.size())
	var pings: PackedByteArray = []
	var content: PackedByteArray = []
	content.resize(125)
	for i: int in 4000:
		pings.append_array(_frame(9, content))
	var sent: int = 0
	var most: int = 0
	# Without a limit, it would soon be all the memory there is.
	while room.members.size() == 2 and most < 8_000_000 and Time.get_ticks_msec() < began + 5000:
		sent += deaf.put_partial_data(pings.slice(sent % pings.size()))[1]
		most = maxi(most, room.members[-1].line._socket.get_current_outbound_buffered_amount())
		await get_tree().physics_frame
	expect(room.members.size() == 1, "keeps %d kB of answers for someone who never reads them" % (most / 1000))
	await wait(Room.KNOCKS_SECONDS + 1.0)
	for stream: StreamPeerTCP in [stubborn, deaf] as Array[StreamPeerTCP]:
		for i: int in 100:
			if stream.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				# It only hears that it's over after everything else.
				stream.get_data(stream.get_available_bytes())
				stream.poll()
	expect(stubborn.get_status() != StreamPeerTCP.STATUS_CONNECTED, "waits forever for someone who doesn't leave")
	expect(deaf.get_status() != StreamPeerTCP.STATUS_CONNECTED, "waits forever for someone who never listens")
	while room.members and Time.get_ticks_msec() < began + 11000:
		# Its clock is a real one.
		OS.delay_msec(10)
		await get_tree().physics_frame
	expect(room.members.is_empty(), "keeps the place of someone who has been gone for %d s" % ((Time.get_ticks_msec() - began) / 1000))
	silent.disconnect_from_host()


## Somebody who's in the room.
func _call(door: Door) -> StreamPeerTCP:
	var stream: StreamPeerTCP = StreamPeerTCP.new()
	stream.connect_to_host("127.0.0.1", door.port())
	await until(func() -> bool:
		stream.poll()
		return stream.get_status() == StreamPeerTCP.STATUS_CONNECTED, 5.0)
	stream.put_data("GET / HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n".to_ascii_buffer())
	var before: int = room.members.size()
	stream.put_data(_frame(2, Wire.write([Wire.Ask.HELLO, Wire.VERSION])))
	await until(func() -> bool: return room.members.size() > before, 5.0)
	return stream


## A message, or a question whether the other end is still there, from a browser's side.
func _frame(kind: int, content: PackedByteArray) -> PackedByteArray:
	# The mask of zeros changes nothing.
	return PackedByteArray([128 | kind, 128 | content.size(), 0, 0, 0, 0]) + content


func test_the_door_only_opens_for_those_who_fit_in() -> void:
	await fill_a_room(4)
	var why: Array[int] = []
	for version: int in [Wire.VERSION + 1, Wire.VERSION] as Array[int]:
		var here: SlowLine = SlowLine.new()
		here.other = SlowLine.new()
		here.other.other = here
		room.let_in(here.other)
		here.send(Wire.write([Wire.Ask.HELLO, version]))
		await until(here.is_closed, 2.0)
		why.append(here.why)
	expect(why == ([Line.OTHER_VERSION, Line.FULL] as Array[int]), "turned away because of %s" % [why])
	# One page has something in its forest that the others don't, and all of them are quicker than the room.
	pages[0].guest.propose()
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.run == 1), 2.0)
	for page: Page in pages:
		page.guest.stage.prepared.disconnect(page.guest._on_prepared)
	await until(func() -> bool: return pages[0].guest.stage.is_prepared, 20.0)
	var counted: PackedInt32Array = Roster.new(pages[0].guest.stage).sizes()
	# As if it hadn't got that far.
	room.roster = null
	room._sizes = []
	for i: int in 4:
		pages[i].guest._say([Wire.Ask.LOADED, 1, counted if i < 3 else PackedInt32Array([1, 2, 3])])
	await wait(0.3)
	expect(room.members.size() == 4, "judges them before it knows")
	room._on_prepared()
	await until(func() -> bool: return room.members.size() == 3 and pages[3].guest._line == null, 2.0)
	expect(room.members.size() == 3 and pages[3].guest._line == null, "plays with someone who sees something else")
	var known: PackedByteArray = [Room.Standing.LOADED, Room.Standing.LOADED, Room.Standing.LOADED, Room.Standing.NOBODY]
	await until(func() -> bool: return pages[0].guest.standings == known, 1.0)
	expect(pages[0].guest.standings == known, "forgets who's done: %s" % pages[0].guest.standings)


func test_they_meet_over_a_real_connection() -> void:
	var door: Door = Door.new()
	door.room.code = "TESTS"
	add_child(door)
	room = door.room
	for i: int in 2:
		var page: Page = Page.new()
		page.position = PLACES[i]
		add_child(page)
		pages.append(page)
		page.guest.join(Line.to("ws://127.0.0.1:%d/join/TESTS" % door.port()))
		await until(func() -> bool: return page.guest.number >= 0, 5.0)
		expect(page.guest.number == i and page.guest.code == "TESTS", "nobody opens for page %d" % i)
	pages[0].guest.propose()
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.stage and page.guest.stage.is_prepared), 30.0)
	for page: Page in pages:
		page.guest.say_ready(true)
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.own != null), 5.0)
	expect(pages.all(func(page: Page) -> bool: return page.own != null), "not everybody got to play")
	pages[0].guest.leave()
	var because: Array[int] = []
	pages[1].guest.lost.connect(because.append)
	for i: int in Member.MOST_JUNK + 1:
		pages[1].guest._line.send("junk".to_utf8_buffer())
	await until(func() -> bool: return room.members.is_empty() and not because.is_empty(), 5.0)
	expect(room.members.is_empty(), "%d are still there" % room.members.size())
	expect(because == ([Line.JUNK] as Array[int]), "is told %s" % [because])
	# Far more than a room ever reads.
	var line: Line = Line.to("ws://127.0.0.1:%d/" % door.port())
	await until(func() -> bool:
		line.poll()
		return line.is_open(), 5.0)
	var junk: PackedByteArray = []
	junk.resize(Line.ROOM_BUFFER * 2)
	line.send(junk)
	await until(func() -> bool:
		line.poll()
		return line.is_closed(), 5.0)
	expect(line.is_closed(), "reads messages of any length")


func test_one_mission_follows_the_other() -> void:
	await begin_a_mission(2)
	if not problems.is_empty():
		return
	room.stage.mission._end(Mission.State.WON, "")
	await wait(0.5)
	for page: Page in pages:
		expect(page.report != null and page.report.state == Mission.State.WON and page.report.points > 0 and page.report.lines.size() > 2, "page %d doesn't know how it went" % page.guest.number)
		page.own = null
	# The host leaves, so the other one decides where to go.
	pages[0].guest.leave()
	await wait(0.3)
	expect(pages[1].guest.is_host(), "nobody decides")
	pages[1].guest.plan.level = &"alpine"
	pages[1].guest.propose()
	await until(func() -> bool: return pages[1].guest.stage.level_name == &"alpine" and pages[1].guest.stage.is_prepared and room.stage.is_prepared, 30.0)
	pages[1].guest.say_ready(true)
	await until(func() -> bool: return pages[1].own != null, 3.0)
	expect(pages[1].own != null and room.phase == Room.Phase.MISSION and room.stage.level_name == &"alpine", "doesn't get there")


## The same drone in the room and on every page, in that order.
func _drones(index: int) -> Array[Drone]:
	var all: Array[Drone] = []
	for stage: Stage in stages():
		all.append(stage.squad.minds[index].operator.drone)
	return all


## Where someone's drone is, seen from their own stage.
func _spot(stage: Stage, index: int) -> Vector3:
	return stage.to_local(stage.squad.minds[index].operator.drone.global_position)


func _flat_m(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


func _tag_number(guard: int) -> int:
	return room.roster.tags.find(room.roster.people[guard].get_node("Tag"))
