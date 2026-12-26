extends TestCase
## Stories 6.1 and 6.2: what the player owns, what they picked, and which places are open.


func test_a_new_player_can_get_from_the_first_mission_to_the_last() -> void:
	var progress: Node = add_progress("journey")
	var open: Array[StringName] = Region.open_places(progress.best)
	expect(open.size() == 1 and open[0] == &"forest", "starts with %s" % [open])
	var visited: Array[StringName] = []
	for step: int in Region.PLACES.size():
		var next: Array[StringName] = Region.open_places(progress.best).filter(func(level: StringName) -> bool: return level not in visited)
		expect(not next.is_empty(), "after %s nothing new opens" % [visited])
		if next.is_empty():
			break
		visited.append(next[0])
		progress.best[next[0]] = 100
	expect(visited.size() == Region.PLACES.size() and visited[-1] == Region.PLACES[-1].level, "went to %s" % [visited])


## For as long as the game is being tested. Nobody should read that something's new when they've had it all along.
func test_all_gear_is_there_from_the_start() -> void:
	expect(_owned({}).size() == _all().size(), "a new player only gets %s" % [_owned({})])
	var news: Array[String] = Region.news_from(&"forest", {})
	expect(news.any(func(line: String) -> bool: return "open now" in line) and not news.any(func(line: String) -> bool: return "gunsmith" in line), "after the first win they read %s" % [news])


## The locks, for when they come back. Ordinary weapons are there from the start all the same.
func test_missions_earn_gear() -> void:
	Region.is_gear_open = false
	var before: Array[StringName] = _owned({})
	for id: StringName in [&"rifle", &"smg", &"shotgun", &"sniper", &"heavy", &"pistol", &"suppressor", &"red_dot"] as Array[StringName]:
		expect(id in before, "starts without %s" % id)
	var best: Dictionary[StringName, int] = {}
	for place: Region.Place in Region.PLACES:
		best[place.level] = 1
		var after: Array[StringName] = _owned(best)
		expect(after.size() == before.size() + place.earns.size(), "%s earns %d things" % [place.level, after.size() - before.size()])
		for id: StringName in place.earns:
			expect(id in _all(), "%s earns %s, which doesn't exist" % [place.level, id])
			expect(id in after, "%s doesn't bring %s" % [place.level, id])
		before = after
	var never: Array[StringName] = _all().filter(func(id: StringName) -> bool: return id not in before and id not in Stock.PRICES)
	expect(never.is_empty(), "nobody can ever get %s" % [never])
	expect(Region.news_from(&"forest", {}).any(func(line: String) -> bool: return Region.title_of(&"grip") in line), "nobody reads what a win brought")
	expect(not Region.news_from(&"forest", {&"forest": 1}).any(func(line: String) -> bool: return "gunsmith" in line), "it's new again after the second win")
	Region.is_gear_open = true


func _all() -> Array[StringName]:
	var all: Array[StringName] = []
	all.append_array(Gunsmith.WEAPONS.keys())
	all.append_array(Gunsmith.PARTS.keys())
	return all


func _owned(best: Dictionary[StringName, int]) -> Array[StringName]:
	var progress: Node = add_progress("owner")
	progress.best = best
	return _all().filter(func(id: StringName) -> bool: return Stock.owned(id, progress) > 0)
