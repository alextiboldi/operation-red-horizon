extends TestCase
## Stories 5.3, 5.6, 5.7 and 5.10, as the player sees them: goals, map, night vision, mortar, and sounds in text.


func test_the_goals_say_whats_left_and_whats_urgent() -> void:
	add_ground(Vector2(60.0, 60.0))
	var stage: Stage = _add_stage()
	var goals: GoalList = GoalList.new()
	goals.stage = stage
	add_child(goals)
	await wait(0.2)
	_expect_text(goals, ["22:30", "Recover the papers", "Blow up the fuel"])
	(stage.level.objectives[1] as Sabotage).deadline_hour = 23.25
	stage.level.objectives[0].win("Done.")
	await wait(0.2)
	_expect_text(goals, ["Until 23:15", "Get to the helicopter"])
	stage.squad.leader.put_at(to_global(Vector3(0.0, 0.0, -20.0)), to_global(Vector3(0.0, 0.0, -50.0)))
	stage.squad.mates[0].operator.put_at(to_global(Vector3(20.0, 0.0, 20.0)), Vector3.ZERO)
	await wait(0.2)
	expect(Array(_texts(goals)).any(func(text: String) -> bool: return text.begins_with("Waiting for") and "Ash" in text), "doesn't say whom it waits for: %s" % [_texts(goals)])


func test_a_goal_has_one_mark_even_when_its_tagged() -> void:
	add_ground(Vector2(60.0, 60.0))
	var stage: Stage = _add_stage()
	var player: PlayerController = add_player_for(stage.squad)
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = player
	hud.stage = stage
	add_child(hud)
	await wait(0.2)
	var tag: Taggable = stage.level.objectives[1].find_children("*", "Taggable", true, false)[0]
	player.look(-PI / 2.0, 0.0)
	tag.is_tagged = true
	await wait(0.2)
	expect(not player.camera().is_position_behind(tag.global_position) and not hud.markers.places.has(tag), "the fuel has a mark for the goal and one for the tag")
	player.is_reading_map = true
	await wait(0.1)
	expect(not (hud.get_node("%Crosshair") as Control).visible, "the crosshair covers the map")


func test_the_compass_points_north() -> void:
	for way: Array in [[Vector3.FORWARD, 0.0], [Vector3.RIGHT, 90.0], [Vector3.BACK, 180.0], [Vector3.LEFT, 270.0]]:
		expect(is_equal_approx(Compass.bearing_of(way[0]), way[1]), "%s is at %.0f degrees" % [way[0], Compass.bearing_of(way[0])])
	# 355 and 5 are neighbours.
	expect(is_equal_approx(Compass.place_of(5.0, 355.0), -Compass.place_of(355.0, 5.0)) and absf(Compass.place_of(5.0, 355.0)) < 0.5, "north is missing for whoever looks north")
	expect(absf(Compass.place_of(180.0, 0.0)) > 1.0, "shows what's behind")


func test_the_weather_fits_the_place() -> void:
	expect(Plan.skies(&"forest")[1].title == "Rain" and Plan.skies(&"alpine")[1].title == "Snow", "in the forest there's %s, and in the mountains %s" % [Plan.skies(&"forest")[1].title, Plan.skies(&"alpine")[1].title])


func test_dawn_isnt_night() -> void:
	var light: Dictionary[String, float] = {}
	for moment: Plan.Option in Plan.MOMENTS:
		var climate: Climate = Climate.new()
		climate.hour = moment.values.x
		light[moment.title] = climate.daylight() + 0.1
		climate.free()
	expect(light["Dawn"] > light["Night"] * 3.0 and light["Dawn"] < light["Day"] * 0.8, "how light it is: %s" % light)


func test_the_player_is_told_to_get_clear_of_a_charge() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var charge: Charge = Charge.new()
	charge.position = Vector3(0.0, 1.0, -8.0)
	charge.clear_m = 11.0
	add_child(charge)
	await wait(1.2)
	_expect_text(hud, ["Get clear! 4"])
	player.operator.position = Vector3(0.0, 0.0, 8.0)
	await wait(0.1)
	expect(not "Get clear! 4" in _texts(hud), "still warns 16 m away")


func test_the_map_shows_places_where_they_are() -> void:
	add_ground(Vector2(60.0, 60.0))
	var stage: Stage = _add_stage()
	var map: MapView = MapView.new()
	map.stage = stage
	map.size = Vector2(700.0, 500.0)
	add_child(map)
	expect(map.to_map(stage.global_position).is_equal_approx(Vector2(350.0, 250.0)), "the middle is at %s" % map.to_map(stage.global_position))
	var corner: Vector3 = stage.to_global(Vector3(stage.level.photo_m / 2.0, 0.0, -stage.level.photo_m / 2.0))
	expect(map.to_map(corner).is_equal_approx(Vector2(600.0, 0.0)), "the north-east corner is at %s" % map.to_map(corner))


func test_night_vision_lights_up_the_dark() -> void:
	add_ground(Vector2(40.0, 40.0))
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	climate.hour = 1.0
	add_child(climate)
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	await wait(0.2)
	var before: Vector2 = Vector2(climate.view.brightness(), float(hud.night_vision.visible))
	player.toggle_night_vision()
	await wait(0.6)
	expect(climate.view.brightness() > before.x * 2.0, "from %.2f to %.2f" % [before.x, climate.view.brightness()])
	expect(before.y == 0.0 and hud.night_vision.visible, "it doesn't look any different")
	player.toggle_night_vision()
	await wait(0.6)
	expect(is_equal_approx(climate.view.brightness(), before.x) and not hud.night_vision.visible, "stays on")


func test_the_mortar_hits_what_the_player_looks_at() -> void:
	add_ground(Vector2(200.0, 200.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	player.mortar = Mortar.new()
	add_child(player.mortar)
	var at: Array[Vector3] = []
	player.mortar.called.connect(func(points: PackedVector3Array) -> void: at.append(points[0]))
	player.look(0.0, -0.04)
	await wait(0.3)
	expect(not player.call_mortar() and at.is_empty(), "fires without anyone looking through anything")
	player.is_spotting = true
	await wait(1.5)
	expect(player.call_mortar() and at.size() == 1, "doesn't fire")
	if at:
		expect(at[0].distance_to(player.looks_at()) < Mortar.SCATTER_M + 0.5 and to_local(at[0]).z < -20.0, "fires at %s" % to_local(at[0]))
	expect(not player.call_mortar(), "fires again at once")
	expect(player.mortar.strikes == 1, "%d strikes left" % player.mortar.strikes)


func test_an_explosion_nearby_shakes_the_view_but_not_the_aim() -> void:
	add_ground(Vector2(200.0, 200.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.3)
	var aim: Vector3 = player.operator.aim_at
	SignalBus.exploded.emit(to_global(Vector3(0.0, 0.0, 150.0)), 8.0)
	await wait(0.1)
	expect(_shaken(player) < 0.0001, "shakes from 150 m away")
	SignalBus.exploded.emit(to_global(Vector3(0.0, 0.0, 12.0)), 8.0)
	await wait(0.1)
	expect(_shaken(player) > 0.0005, "doesn't shake from 12 m away")
	expect(player.operator.aim_at.distance_to(aim) < 0.1, "the aim moved by %.2f m" % player.operator.aim_at.distance_to(aim))
	await wait(1.5)
	expect(_shaken(player) < 0.0001, "never stops")


func test_sounds_can_be_read() -> void:
	add_ground(Vector2(60.0, 60.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	player.look(0.0, 0.0)
	var captions: Captions = Captions.new()
	captions.player = player
	add_child(captions)
	await wait(0.2)
	captions.add(&"rifle", to_global(Vector3(60.0, 0.0, 0.0)), 0.0, 25.0)
	expect(_texts(captions).is_empty(), "nobody asked for them")
	captions.is_on = true
	captions.add(&"rifle", to_global(Vector3(60.0, 0.0, 0.0)), 0.0, 25.0)
	captions.add(&"rifle", to_global(Vector3(61.0, 0.0, 0.0)), 0.0, 25.0)
	captions.add(&"explosion", to_global(Vector3(0.0, 0.0, -100.0)), 0.0, 25.0)
	captions.add(&"step_grass", to_global(Vector3(0.0, 0.0, -100.0)), 0.0, 6.0)
	await wait(0.1)
	expect(_texts(captions) == PackedStringArray(["Gunfire, right, 60 m", "Explosion, ahead, 100 m"]), "says %s" % [_texts(captions)])
	await wait(Captions.SECONDS + 0.5)
	expect(_texts(captions).is_empty(), "never go away")
	var siren: Node3D = Node3D.new()
	siren.position = Vector3(-30.0, 0.0, 0.0)
	add_child(siren)
	var howls: AudioStreamPlayer3D = Sounds.loop(siren, &"siren", 90.0)
	await wait(Captions.SECONDS * 2.0)
	expect(_texts(captions) == PackedStringArray(["Siren, left, 30 m"]), "a siren that goes on and on reads %s" % [_texts(captions)])
	# A pulse takes its power away.
	howls.stream_paused = true
	await wait(Captions.SECONDS * 2.0)
	expect(_texts(captions).is_empty(), "nobody hears it, and it still reads %s" % [_texts(captions)])


func _shaken(player: PlayerController) -> float:
	return player.rig.camera.rotation.length()


## Only as much of a mission as something on screen needs.
func _add_stage() -> Stage:
	var stage: Stage = Stage.new()
	add_child(stage)
	stage.climate = add_climate(22.5)
	stage.level = Level.new()
	stage.squad = add_squad(Vector3.ZERO)
	var papers: Objective = Objective.new()
	papers.title = "Recover the papers"
	var fuel: Sabotage = Sabotage.new()
	fuel.position = Vector3(15.0, 0.0, 0.0)
	fuel.title = "Blow up the fuel"
	fuel.is_optional = true
	stage.level.objectives = [papers, fuel]
	stage.level.extraction = Extraction.new()
	stage.level.extraction.position = Vector3(0.0, 0.0, -20.0)
	stage.mortar = Mortar.new()
	stage.mission = Mission.new()
	stage.mission.squad = stage.squad
	stage.mission.objectives = stage.level.objectives
	stage.mission.extraction = stage.level.extraction
	for one: Node in [stage.level, papers, fuel, stage.level.extraction, stage.mortar, stage.mission] as Array[Node]:
		stage.add_child(one)
	stage.is_prepared = true
	return stage


func _add_hud(player: PlayerController) -> Hud:
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = player
	add_child(hud)
	return hud


func _texts(of: Node) -> PackedStringArray:
	var texts: PackedStringArray = []
	for label: Label in of.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text and not label.is_queued_for_deletion():
			texts.append(label.text)
	return texts


func _expect_text(of: Node, wanted: PackedStringArray) -> void:
	for text: String in wanted:
		expect(text in _texts(of), "doesn't show '%s', only %s" % [text, _texts(of)])


## A mark at the edge of the screen would be hard to read on top of the squad's names, and so would they.
func test_marks_stay_clear_of_panels() -> void:
	var middle: Vector2 = Vector2(640.0, 360.0)
	var names: Rect2 = Rect2(24.0, 445.0, 157.0, 91.0)
	var stance: Rect2 = Rect2(24.0, 580.0, 270.0, 116.0)
	for y: int in range(46, 675, 10):
		var at: Vector2 = Markers.clear_of([names, stance], Vector2(46.0, y), middle)
		expect(not names.grow(12.0).has_point(at) and not stance.grow(12.0).has_point(at), "a mark at (46, %d) ends up at %s" % [y, at])
	# From the right, it stops where the names begin.
	var before: Vector2 = Vector2(300.0, 500.0)
	for x: int in range(300, 46, -4):
		var at: Vector2 = Markers.clear_of([names, stance], Vector2(x, 500.0), middle)
		expect(at.distance_to(before) < 90.0, "a mark jumps from %s to %s" % [before, at])
		before = at
	expect(Markers.clear_of([names, stance], Vector2(700.0, 300.0), middle) == Vector2(700.0, 300.0), "moves a mark that's in nobody's way")


## Cut open below its surface, the ground is solid. The map once showed the sky through it.
func test_the_map_shows_no_sky_under_the_ground() -> void:
	if DisplayServer.get_name() == "headless":
		return  # It takes a renderer. The browsers have one.
	var stage: Stage = Stage.new()
	add_child(stage)
	stage.climate = Stage.CLIMATE.instantiate()
	stage.add_child(stage.climate)
	stage.set_moment(10.5, 0.0, 0.0)
	stage.climate.view.redraw()
	var image: Image = (await stage._seen_from_above(Vector3.DOWN * 20.0, 40.0, 32)).get_image()
	var brightest: float = 0.0
	for pixel: int in 32 * 32:
		brightest = maxf(brightest, image.get_pixel(pixel % 32, pixel / 32).v)
	expect(brightest < 0.1, "something shines through, as bright as %.2f" % brightest)
