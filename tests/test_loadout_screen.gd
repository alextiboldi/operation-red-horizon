extends FlowCase
## Story 15.3, with the mouse: who carries what, and what it weighs.

const LEAD: int = 0
const ASH: int = 1
const VEGA: int = 3

var page: LoadoutScreen


func test_taking_vegas_rifle_takes_two_clicks() -> void:
	await _open()
	expect(says("20.2 kg") and says("25.7 kg") and says("21.9 kg") and says("20.3 kg"), "doesn't say how heavy it is")
	await _pick(page.weapons[LEAD])
	expect(page.weapons[LEAD].button_pressed and _mains() == ["rifle", "heavy", "smg", "sniper"], "the first click changes something already")
	await _hover(page.weapons[VEGA])
	expect(says("20.2 → 21.9 kg") and says("20.3 → 18.6 kg") and _mains() == ["rifle", "heavy", "smg", "sniper"], "doesn't say what it would weigh")
	await _pick(page.weapons[VEGA])
	expect(_mains() == ["sniper", "heavy", "smg", "rifle"] and page.weapons[LEAD].text == "Sniper rifle" and page.weapons[VEGA].text == "Rifle", "after two clicks they have %s" % [_mains()])
	expect(says("21.9 kg") and says("18.6 kg") and not says("→") and not page.weapons[LEAD].button_pressed, "still shows how it was")
	# Then Vega gets something else, and it doesn't matter which of the two comes first.
	await _pick(page.rack[&"shotgun"])
	await _pick(page.weapons[VEGA])
	expect(_mains() == ["sniper", "heavy", "smg", "shotgun"] and page.rack[&"shotgun"].disabled and Gear.left(&"rifle", Gear.four()) == 2, "Vega has %s" % [_mains()])
	await _expect_it_fits()
	press("Done")
	await wait(0.2)
	expect(shown() == "Briefing" and says("Sniper rifle, suppressed") and says("Shotgun"), "the briefing doesn't know")
	press("Deploy")
	await wait(0.5)
	var carried: Array = game.stage.squad.everyone().map(func(one: Operator) -> String: return one.weapon.data.title)
	expect(carried == ["Sniper rifle, suppressed", "Machine gun", "SMG, suppressed", "Shotgun"], "they set out with %s" % [carried])


func test_one_click_brings_the_usual_back() -> void:
	await _open()
	await _pick(page.weapons[LEAD])
	await _pick(page.weapons[ASH])
	await _pick(page.more[VEGA][&"charge"])
	expect(_mains()[LEAD] == "heavy" and Gear.four()[VEGA].number_of(&"charge") == 1 and says("9% slower"), "nothing has changed")
	press("Standard loadouts")
	await wait(0.1)
	expect(Gear.four().map(func(one: Loadout) -> Array: return Array(one.words())) == Gear.usual().map(func(one: Loadout) -> Array: return Array(one.words())), "they keep some of it")
	expect(page.weapons[LEAD].text == "Rifle" and says("20.2 kg") and not says("% slower"), "the page still shows the others")


func test_nobody_can_pack_too_much() -> void:
	await _open()
	# While testing, there are four of everything.
	for thing: StringName in [&"charge", &"charge", &"charge", &"charge", &"battery", &"battery", &"battery"] as Array[StringName]:
		await _pick(page.more[ASH][thing])
	expect(Gear.four()[ASH].number_of(&"charge") == 2 and page.more[ASH][&"charge"].disabled, "Ash has %d charges, two of them Kite's" % Gear.four()[ASH].number_of(&"charge"))
	await _pick(page.less[2][&"charge"])
	await _pick(page.less[2][&"charge"])
	expect(page.less[2][&"charge"].disabled and not page.more[ASH][&"charge"].disabled, "Kite's charges aren't back")
	await _pick(page.more[ASH][&"charge"])
	await _pick(page.more[ASH][&"charge"])
	await _pick(page.more[ASH][&"smoke"])
	await _pick(page.more[ASH][&"flash"])
	await _hover(page.weapons[ASH])
	var ash: Loadout = Gear.four()[ASH]
	expect(snappedf(ash.weight_kg(), 0.1) == 31.3 and says("31.3 kg"), "Ash carries %.1f kg" % ash.weight_kg())
	Progress.stock[&"charge"] = 9
	page.rebuild()
	await wait(0.1)
	await _pick(page.more[ASH][&"charge"])
	expect(page.more[ASH][&"charge"].disabled and page.more[ASH][&"battery"].disabled, "can pack more than 33 kg")
	await _hover(page.more[ASH][&"charge"])
	expect(says("33.3 kg"), "doesn't say why not")


## Story 15.6, with only what a new player has.
func test_the_first_win_buys_a_third_drone() -> void:
	Region.is_gear_open = false
	await _open()
	expect(says("0 credits") and Gear.left(&"drone", Gear.four()) == 0 and page.prices[&"rifle"].disabled, "there's a third drone, or something for nothing")
	var win: Mission.Report = Mission.Report.new()
	win.state = Mission.State.WON
	for line: Array in [["0", Mission.POINTS], ["1", Mission.POINTS_OPTIONAL], ["everyone", Mission.POINTS_EVERYONE]]:
		win.add(line[0], "Done.", line[1])
	Progress.earn(&"forest", win)
	page.rebuild()
	await wait(0.1)
	expect(says("1,600 credits"), "a usual first win doesn't pay 1,600")
	press("Drones")
	await wait(0.1)
	await _hover(page.prices[&"drone"])
	expect(says("Another standard drone for 800 credits"), "doesn't say what it costs")
	await _pick(page.prices[&"drone"])
	expect(Progress.money == 800 and Stock.owned(&"drone") == 3 and says("800 credits"), "there are %d drones and %d credits" % [Stock.owned(&"drone"), Progress.money])
	press("Drone for Vega")
	await wait(0.2)
	await _pick(button("Standard"))
	expect(Gear.four()[VEGA].number_of(&"drone") == 1, "can't pack it")
	press("Done")
	await wait(0.2)
	press("Drone for Ash")
	await wait(0.2)
	await _hover(button("Standard"))
	expect(button("Standard").disabled and says("Nobody has another"), "Ash gets a fourth one")
	await _hover(button("Micro"))
	expect(button("Micro").disabled and says("1,000 credits"), "doesn't say what a micro drone costs")
	press("Done")
	await wait(0.2)
	page = game._screen as LoadoutScreen
	press("Weapons")
	await wait(0.1)
	expect(page.prices[&"heavy"].disabled and not page.prices[&"rifle"].disabled, "a machine gun costs 1,200")
	expect(&"cannon" not in page.prices and says("Skyhook ridge"), "an anti-materiel rifle is for sale")
	# Somebody who comes back tomorrow.
	Progress.money = 0
	Progress.stock.clear()
	Progress.loadouts.clear()
	Progress.restore()
	expect(Progress.money == 800 and Stock.owned(&"drone") == 3 and Gear.four()[VEGA].number_of(&"drone") == 1, "it's gone after a refresh")
	await _expect_it_fits()


## Story 16.3. One of a part is enough, because it goes on every weapon it fits.
func test_parts_are_for_sale() -> void:
	Region.is_gear_open = false
	await _open()
	Progress.money = 700
	page.rebuild()
	press("Parts")
	await wait(0.1)
	expect(str(page.prices.keys()) == str(Stock.PRICES.keys().filter(func(id: StringName) -> bool: return id in Gunsmith.PARTS)), "sells %s" % [page.prices.keys()])
	expect(page.prices[&"thermal"].disabled and not page.prices[&"scope_6x"].disabled, "a thermal sight costs 1,200, and a scope 600")
	await _hover(page.prices[&"scope_6x"])
	expect(says(Gunsmith.PARTS[&"scope_6x"].note), "doesn't say what it does")
	await _expect_it_fits()
	Progress.money = 1300
	page.rebuild()
	await wait(0.1)
	await _pick(page.prices[&"scope_6x"])
	expect(Progress.money == 700 and Stock.owned(&"scope_6x") == 1 and page.prices[&"scope_6x"].disabled, "has %d for %d credits, or can buy a second one" % [Stock.owned(&"scope_6x"), 1300 - Progress.money])
	press("Parts for Lead's main weapon")
	await wait(0.2)
	expect(shown() == "GunsmithScreen" and button("Thermal").disabled and not button("6×").disabled, "the gunsmith doesn't know")
	await _hover(button("Thermal"))
	expect(says("1,200 credits"), "doesn't say what a thermal sight costs")
	await _hover(button("Rangefinder"))
	expect(says("The Citadel"), "doesn't say where the rangefinder comes from")
	await _expect_it_fits()
	await _pick(button("6×"))
	expect(Gear.loadout().main.has("scope_6x"), "the rifle has %s" % [Gear.loadout().main])


## Story 16.3. There are eight places for parts by now.
func test_every_part_has_its_place_at_the_gunsmith() -> void:
	await _open()
	press("Parts for Lead's main weapon")
	await wait(0.2)
	var gunsmith: GunsmithScreen = game._screen
	gunsmith.whose = -1
	gunsmith.offers_range = false
	gunsmith.rebuild()
	for id: StringName in Gunsmith.WEAPONS:
		gunsmith._pick_weapon(id)
		await _expect_it_fits()
		var choices: Array[Node] = gunsmith.find_children("*", "Button", true, false).filter(func(one: Button) -> bool: return one.is_visible_in_tree() and not one.is_queued_for_deletion())
		expect(choices.size() >= Gunsmith.parts_for(id).size() + 9, "only %d buttons for a %s" % [choices.size(), id])
		for one: Button in choices:
			expect(one.get_global_rect().end.x < 1280.0 - Screen.MARGIN + 1.0, "%s: '%s' ends at %.0f" % [id, one.text, one.get_global_rect().end.x])


## Stories 16.4 and 16.5. Without a drone, nothing can hang below it.
func test_everybody_picks_a_drone_and_what_hangs_below_it() -> void:
	await _open()
	expect(says("Standard drone") and says("No drone") and not page.more[ASH].has(&"drone") and not page.more[ASH].has(&"speaker"), "drones are still in the list with batteries")
	press("Drone for Ash")
	await wait(0.2)
	expect(shown() == "GunsmithScreen" and button("None").button_pressed and button("Speaker").disabled and not says("Range"), "Ash has one already")
	await _hover(button("Speaker"))
	expect(says("below a drone"), "doesn't say why there's no speaker")
	await _expect_it_fits()
	await _pick(button("Micro"))
	expect(Gear.four()[ASH].drone() == &"drone_micro" and says("100 s") and says("-33%") and says("Micro drone"), "Ash has %s" % [Gear.four()[ASH].words()])
	expect(not button("Speaker").disabled and says("18 m") and says("0.3 kg"), "nothing fits below it, or it sees at night")
	await _pick(button("Thermal camera"))
	expect(Gear.four()[ASH].module() == &"thermal_camera" and not says("18 m") and says("0.6 kg") and says("behind leaves"), "a thermal camera changes nothing")
	await _expect_it_fits()
	await _pick(button("None"))
	expect(not Gear.four()[ASH].drone() and not Gear.four()[ASH].module() and button("Speaker").disabled and not button("Thermal camera").button_pressed, "Ash still has %s" % [Gear.four()[ASH].words()])
	await _pick(button("Long-endurance"))
	await _pick(button("Speaker"))
	press("Done")
	await wait(0.2)
	page = game._screen as LoadoutScreen
	expect(shown() == "LoadoutScreen" and says("Long-endurance"), "the page with the loadouts doesn't know")
	for line: Label in page._drones:
		var needs: float = line.get_theme_font(&"font").get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size(&"font_size")).x
		expect(needs <= line.size.x, "'%s' needs %.0f and has %.0f" % [line.text, needs, line.size.x])
	await _expect_it_fits()
	press("Done")
	await wait(0.2)
	press("Deploy")
	await wait(0.5)
	var drone: Drone = game.stage.squad.mates[0].operator.drone
	expect(drone.kind == Drone.KINDS[&"drone_long"] and drone.module == &"speaker" and drone.is_along, "Ash sets out without it")


func test_the_gunsmith_says_whats_too_heavy() -> void:
	await _open()
	var four: Array[Loadout] = Gear.usual()
	four[LEAD].pack[&"vest"] = 1
	four[LEAD].pack[&"charge"] = 2
	four[LEAD].pack[&"first_aid"] = 4
	four[LEAD].pack[&"battery"] = 2
	four[LEAD].pack[&"smoke"] = 2
	four[2].pack.erase(&"charge")
	expect(four[LEAD].weight_kg() > 32.5 and not four[LEAD].is_too_heavy(), "Lead carries %.1f kg" % four[LEAD].weight_kg())
	Gear.save(four)
	press("Parts for Lead's main weapon")
	await wait(0.2)
	await _pick(button("Thermal"))
	expect(says("33 kg") and button("Iron sights").button_pressed and not button("Thermal").button_pressed, "it's on, or nobody knows why not")
	expect(Array(Gear.four()[LEAD].words()) == Array(four[LEAD].words()), "Lead has %s" % [Gear.four()[LEAD].words()])


## With something of everything in everybody's pack.
func test_full_packs_fit_into_the_briefing() -> void:
	await _open()
	var all: Array[Loadout] = Gear.usual()
	for one: Loadout in all:
		for thing: StringName in [&"drone", &"speaker", &"battery", &"charge", &"first_aid", &"smoke", &"flash", &"magazine"] as Array[StringName]:
			one.pack[thing] = 1
	Gear.save(all)
	expect(Gear.four().all(func(one: Loadout) -> bool: return one.pack.size() == 8), "nobody can carry that")
	page.rebuild()
	await wait(0.1)
	await _expect_it_fits()
	press("Done")
	await wait(0.2)
	await _expect_it_fits()
	for card: Node in game._screen.find_children("*", "SpecialistCard", true, false):
		expect((card as Control).get_global_rect().end.x < 1260.0, "a card ends at %.0f" % (card as Control).get_global_rect().end.x)


func test_every_weapon_can_be_read() -> void:
	await _open()
	for one: Button in page.weapons + page.rack.values():
		var needs: float = one.get_theme_font(&"font").get_string_size(one.text, HORIZONTAL_ALIGNMENT_LEFT, -1, one.get_theme_font_size(&"font_size")).x + one.get_theme_stylebox(&"normal").get_minimum_size().x
		expect(needs <= one.size.x, "'%s' needs %.0f and has %.0f" % [one.text, needs, one.size.x])


func _pick(on: Control) -> void:
	click(on)
	await wait(0.1)


## Points at it, without a click.
func _hover(on: Control) -> void:
	get_viewport().notification(NOTIFICATION_VP_MOUSE_ENTER)
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = get_viewport().get_screen_transform() * on.get_global_rect().get_center()
	event.global_position = event.position
	Input.parse_input_event(event)
	await wait(0.1)


func _open() -> void:
	await begin()
	Progress.loadouts.clear()
	game._show_region()
	await wait(0.1)
	press("Plan the mission")
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	await wait(0.2)
	press("Loadouts")
	await wait(0.2)
	expect(shown() == "LoadoutScreen", "leads to %s" % shown())
	page = game._screen as LoadoutScreen


func _mains() -> Array:
	return Gear.four().map(func(one: Loadout) -> String: return one.main[0])
