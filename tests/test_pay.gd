extends TestCase
## Stories 15.4 and 15.5: what a mission pays, however it ends, and getting out before it's done.

const Saved = preload("res://autoload/progress.gd")
const OUT: Vector3 = Vector3(0.0, 0.0, -25.0)


func test_a_perfect_win_pays_for_everything() -> void:
	var progress: Saved = add_progress("pay_perfect")
	var report: Mission.Report = _report(Mission.State.WON, ["goal", "extra", "captured", "unseen", "everyone"])
	expect(progress.earn(&"forest", report) == ([1000, 400, 200, 400, 200] as Array[int]) and progress.money == 2200, "pays %d" % progress.money)
	expect((add_progress("pay_perfect", false) as Saved).money == 2200, "forgets it")


func test_whats_done_pays_even_if_the_mission_is_lost() -> void:
	var progress: Saved = add_progress("pay_lost")
	expect(progress.earn(&"forest", _report(Mission.State.LOST, ["extra"])) == ([0, 200] as Array[int]), "a goal pays %d" % progress.money)
	# The other half comes once they bring it home, whether they win or not.
	expect(progress.earn(&"forest", _report(Mission.State.LEFT, ["extra"])) == ([0, 200] as Array[int]) and progress.money == 400, "then there are %d" % progress.money)
	# From then on it's a quarter, and half of that if it's lost.
	expect(progress.earn(&"forest", _report(Mission.State.LEFT, ["extra"])) == ([0, 100] as Array[int]), "then there are %d" % progress.money)
	expect(progress.earn(&"forest", _report(Mission.State.LOST, ["extra"])) == ([0, 50] as Array[int]), "then there are %d" % progress.money)
	# Another place starts from the beginning.
	expect(progress.earn(&"alpine", _report(Mission.State.WON, ["goal", "extra"])) == ([1000, 400] as Array[int]), "then there are %d" % progress.money)


func test_nobody_gets_rich_with_one_place() -> void:
	var progress: Saved = add_progress("pay_again")
	for i: int in 10:
		progress.earn(&"forest", _report(Mission.State.WON, ["goal", "extra", "captured", "unseen", "everyone"]))
	# What docs/research.md plans for one of everything. Milestone 16 fills the shop up to that.
	var shop: int = 16150
	expect(progress.money < shop, "ten perfect wins at one place pay %d, and the whole shop costs %d" % [progress.money, shop])


func test_nothing_is_sold_twice_or_for_nothing() -> void:
	var progress: Saved = add_progress("shop")
	progress.money = 1000
	expect(Stock.buy(&"battery", progress) and progress.money == 850 and progress.stock[&"battery"] == 1, "a battery costs %d" % (1000 - progress.money))
	expect(not Stock.buy(&"heavy", progress) and progress.money == 850 and not progress.stock.has(&"heavy"), "sells a machine gun on credit")
	var before: int = Stock.owned(&"battery", progress)
	Stock.buy(&"battery", progress)
	expect(Stock.owned(&"battery", progress) == before + 1, "the second one is gone")
	for id: StringName in Stock.PRICES:
		expect(Stock.PRICES[id] > 0 and (id in Gunsmith.WEAPONS or id in Gunsmith.PARTS or id in Stock.THINGS), "sells a %s, whatever that is" % id)


## The report of a real mission, with the last two lines only for a win.
func test_a_report_says_what_was_done_however_it_ended() -> void:
	add_ground(Vector2(80.0, 80.0))
	for ending: Mission.State in [Mission.State.WON, Mission.State.LEFT, Mission.State.LOST] as Array[Mission.State]:
		var mission: Mission = _add_mission()
		await wait(0.1)
		mission.objectives[1].win("Done.")
		mission.state = ending
		var lines: Dictionary[String, int] = {}
		for line: Array in mission.report().lines:
			lines[line[0]] = line[2]
		expect(lines.get("1", 0) == Mission.POINTS_OPTIONAL and lines.get("0", -1) == 0 and lines.has("everyone") == (ending == Mission.State.WON) and lines.has("unseen") == (ending == Mission.State.WON),
				"after %s, the report says %s" % [Mission.State.find_key(ending), lines])
		mission.squad.queue_free()
		mission.queue_free()
		await wait(0.1)


func test_without_the_goal_getting_out_is_all_thats_left() -> void:
	add_ground(Vector2(80.0, 80.0))
	var mission: Mission = _add_mission()
	var results: Array[bool] = []
	mission.ended.connect(func(is_won: bool) -> void: results.append(is_won))
	await wait(0.3)
	mission.objectives[0].lose("They wiped it.")
	await wait(0.3)
	expect(results.is_empty() and mission.extraction.is_open, "it's over, or nobody comes to pick them up")
	await _get_out(mission)
	expect(results == ([false] as Array[bool]) and mission.state == Mission.State.LEFT and mission.report().outcome == "They wiped it.",
			"it ended with %s, %s" % [results, Mission.State.find_key(mission.state)])


func test_the_helicopter_comes_whenever_its_called() -> void:
	add_ground(Vector2(80.0, 80.0))
	var mission: Mission = _add_mission()
	await wait(0.3)
	mission.extraction.open()
	await _get_out(mission)
	expect(mission.state == Mission.State.LEFT and mission.report().outcome == "", "called early, it ended with %s" % Mission.State.find_key(mission.state))
	# Whoever calls it and then gets it all done has won.
	var other: Mission = _add_mission()
	await wait(0.3)
	other.extraction.open()
	other.objectives[0].win("Done.")
	await _get_out(other)
	expect(other.state == Mission.State.WON, "a helicopter that was called early spoils a win: %s" % Mission.State.find_key(other.state))


## Everyone walks over to where they get picked up.
func _get_out(mission: Mission) -> void:
	for one: Operator in mission.squad.everyone():
		one.put_at(to_global(OUT), to_global(OUT + Vector3.FORWARD * 10.0))
	await until(func() -> bool: return mission.state != Mission.State.ACTIVE, Extraction.LAND_SECONDS + Extraction.BOARD_SECONDS + 3.0)


func _report(ending: Mission.State, done: Array[String]) -> Mission.Report:
	var report: Mission.Report = Mission.Report.new()
	report.state = ending
	report.add("goal", "The goal", Mission.POINTS if "goal" in done else 0)
	report.add("extra", "Something else", Mission.POINTS_OPTIONAL if "extra" in done else 0)
	for more: Array in [["captured", Mission.POINTS_CAPTURE], ["unseen", Mission.POINTS_UNSEEN], ["everyone", Mission.POINTS_EVERYONE]]:
		if more[0] in done:
			report.add(more[0], "More", more[1])
	return report


func _add_mission() -> Mission:
	var mission: Mission = Mission.new()
	mission.squad = add_squad(Vector3.ZERO)
	for i: int in 2:
		var goal: Objective = Objective.new()
		goal.title = "Goal %d" % i
		goal.is_optional = i == 1
		mission.objectives.append(goal)
		add_child(goal)
	mission.extraction = Extraction.new()
	mission.extraction.position = OUT
	add_child(mission.extraction)
	add_child(mission)
	return mission
