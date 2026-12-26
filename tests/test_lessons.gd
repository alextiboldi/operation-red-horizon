extends TestCase
## Story 8.3: a new player learns by doing, one thing at a time.

const BETWEEN_SECONDS: float = Lessons.PRAISE_SECONDS + Lessons.BREAK_SECONDS + 0.2


func test_a_new_player_learns_one_thing_after_the_other() -> void:
	add_ground(Vector2(60.0, 160.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	var player: PlayerController = add_player_for(squad)
	var guard: Operator = add_guard(Vector3(0.0, 0.0, -45.0), Vector3(0.0, 0.0, -90.0)).get_parent()
	var lessons: Lessons = _add_lessons(player)
	await wait(0.3)
	_expect(lessons, "Walk", ["W", "A", "S", "D"])

	player.operator.move = Vector3.RIGHT
	await wait(2.5)
	player.operator.move = Vector3.ZERO
	expect(lessons.known.has(&"walk"), "never notices that the player walks")
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Crouch", ["C"])
	player.operator.take_stance(Operator.Stance.CROUCH)
	await wait(0.2)
	expect(lessons.visible and lessons.known.has(&"crouch"), "says nothing when it's done")
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Lie down", ["Z"])
	player.operator.take_stance(Operator.Stance.PRONE)
	await wait(BETWEEN_SECONDS)
	player.operator.take_stance(Operator.Stance.CROUCH)
	_expect(lessons, "Binoculars", ["B"])
	player.is_spotting = true
	await wait(0.6)
	_look_at(player, guard.middle())
	await wait(1.0)
	expect((guard.get_node("Tag") as Taggable).is_tagged and lessons.known.has(&"tag"), "never notices that a guard was tagged")
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Mark", ["T"])
	_press(player, &"mark")
	await wait(0.2)
	expect(squad.sync.shots.size() == 1 and lessons.known.has(&"mark"), "never notices that a guard was marked")
	for i: int in 80:
		await wait(0.1)
		if squad.sync.is_ready() and lessons.current == &"fire":
			break
	_expect(lessons, "Shoot", ["Left button"])
	squad.sync.order()
	await wait(1.0)
	expect(guard.health.state != HealthComponent.State.UP and lessons.known.has(&"fire"), "never notices that the squad fired together")

	player.is_spotting = false
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "drone", ["X"])
	player.fly()
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Up and down", ["Space", "C"])
	player.drone.global_position.y += 36.0
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Leave it up there", ["X"])
	player.let_go_of_drone()
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Orders", ["G"])
	player.wheel.chosen.emit(Squad.Order.REGROUP)
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "One of them goes where you look", ["G", "1", "2", "3"])
	player.look(0.0, -0.3)
	await wait(0.2)
	player.wheel.open()
	player.wheel.pick(2)
	player.wheel.chosen.emit(Squad.Order.MOVE)
	player.wheel.close()
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Map", ["M"])
	player.is_reading_map = true
	await wait(0.2)
	player.is_reading_map = false
	await wait(BETWEEN_SECONDS)
	# Somebody is on their own now.
	_expect(lessons, "helmet camera", ["Y", "1", "2", "3"])
	_press(player, &"helmet")
	await wait(0.2)
	player.stop_watching()
	await wait(BETWEEN_SECONDS)
	expect(not lessons.visible, "still teaches: %s" % lessons.words())


func test_lessons_come_when_they_are_of_use() -> void:
	add_ground(Vector2(60.0, 160.0))
	var climate: Climate = add_climate(12.0)
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 10.0))
	for one: Operator in squad.everyone():
		one.health.damage_share = 0.0
	var player: PlayerController = add_player_for(squad)
	var lessons: Lessons = _add_lessons(player, [&"walk"])
	await wait(0.3)
	_expect(lessons, "Crouch", ["C"])
	climate.hour = 0.0
	await wait(0.3)
	_expect(lessons, "dark", ["N"])
	player.toggle_night_vision()
	climate.hour = 12.0
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Crouch", ["C"])

	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, 10.0))
	(guard.get_parent() as Operator).health.damage_share = 0.0
	for i: int in 80:
		await wait(0.1)
		if guard.is_fighting():
			break
	await wait(0.2)
	_expect(lessons, "Lean", ["Q", "E"])
	player.operator.lean = 1.0
	await wait(BETWEEN_SECONDS)
	expect(not lessons.visible, "teaches in the middle of a fight: %s" % lessons.words())


## Story 14.4.
func test_whoever_has_a_charge_learns_what_to_do_with_it() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var lessons: Lessons = _add_lessons(add_player_for(squad), _all_but([&"charge", &"set_off"]))
	await wait(0.3)
	expect(not lessons.visible, "without one, it says %s" % lessons.words())
	squad.leader.charges = 1
	await wait(0.3)
	_expect(lessons, "lay a charge", ["4"])
	squad.leader.charges = 0
	squad.add_charge(global_position, squad.leader)
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Tap", ["4"])
	squad.leader.health.damage_share = 0.0
	squad.set_off(squad.leader)
	await wait(BETWEEN_SECONDS)
	expect(not lessons.visible and lessons.known.has(&"set_off"), "still teaches: %s" % lessons.words())


## Story 15.7.
func test_whoever_is_hurt_learns_what_the_kit_is_for() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var lessons: Lessons = _add_lessons(add_player_for(squad), _all_but([&"first_aid"]))
	squad.leader.pack[&"first_aid"] = 1
	await wait(0.3)
	expect(not lessons.visible, "somebody who's well hears: %s" % lessons.words())
	squad.leader.health.take_damage(60.0)
	await wait(0.3)
	_expect(lessons, "first aid kit", ["7"])
	squad.leader.treats = true
	await wait(0.2)
	expect(lessons.known.has(&"first_aid"), "never notices that they do it")


## Story 18.1. It's meant to stay up there, so nobody hears how to call it home while it's of use where it is.
func test_a_drone_may_stay_where_it_is() -> void:
	add_ground(Vector2(60.0, 200.0))
	var player: PlayerController = add_player_for(add_squad(Vector3.ZERO))
	var lessons: Lessons = _add_lessons(player, _all_but([&"call_home", &"drone"]))
	player.drone.is_along = false
	await wait(0.3)
	expect(not lessons.visible, "somebody without a drone hears: %s" % lessons.words())
	player.drone.is_along = true
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Send up the drone", ["X"])
	player.fly()
	player.drone.global_position.y += 30.0
	await wait(0.2)
	player.let_go_of_drone()
	await wait(BETWEEN_SECONDS)
	expect(player.drone.state == Drone.State.HOVERS and not lessons.visible, "tells them right away: %s" % lessons.words())
	player.operator.put_at(to_global(Vector3(0.0, 0.0, 75.0)), to_global(Vector3(0.0, 0.0, -200.0)))
	await wait(0.3)
	_expect(lessons, "hold to call it home", ["X"])
	player.operator.put_at(to_global(Vector3.ZERO), to_global(Vector3(0.0, 0.0, -200.0)))
	await wait(Lessons.LINGERS_SECONDS + BETWEEN_SECONDS)
	expect(not lessons.visible, "tells them next to it: %s" % lessons.words())
	player.drone.charge = 0.4
	await wait(0.3)
	_expect(lessons, "hold to call it home", ["X"])


## Story 18.1. Whoever looks at the sky sends nobody anywhere.
func test_an_order_that_nobody_can_carry_out_teaches_nothing() -> void:
	add_ground(Vector2(60.0, 200.0))
	var player: PlayerController = add_player_for(add_squad(Vector3.ZERO))
	var lessons: Lessons = _add_lessons(player, _all_but([&"pick"]))
	await wait(0.3)
	player.squad.give(Squad.Order.STAY, Vector3.INF, player.squad.mates[1], player.squad.mates[2].operator)
	await wait(0.2)
	expect(not lessons.known.has(&"pick"), "a friend's order teaches them something")
	for pitch: float in [1.0, -0.3] as Array[float]:
		_expect(lessons, "One of them goes where you look", ["G", "1", "2", "3"])
		player.look(0.0, pitch)
		await wait(0.2)
		player.wheel.open()
		player.wheel.pick(0)
		player.wheel.flick(Vector2.UP * 60.0)
		player.wheel.close()
		await wait(0.2)
		expect(lessons.known.has(&"pick") == (pitch < 0.0) and (player.squad.mates[0].post != null) == (pitch < 0.0), "looking %s, it's known: %s" % [pitch, lessons.known.has(&"pick")])


func test_nobody_has_to_follow_a_lesson() -> void:
	add_ground(Vector2(60.0, 60.0))
	var lessons: Lessons = _add_lessons(add_player_for(add_squad(Vector3.ZERO)))
	await wait(0.3)
	_expect(lessons, "Walk", ["W"])
	lessons._shown_seconds = Lessons.PATIENCE_SECONDS
	await wait(BETWEEN_SECONDS)
	_expect(lessons, "Crouch", ["C"])
	# Without anybody around, there's no use in looking for them.
	for lesson: StringName in [&"crouch", &"prone", &"drone", &"orders", &"map"] as Array[StringName]:
		lessons._shown_seconds = Lessons.PATIENCE_SECONDS
		expect(lessons.current == lesson, "%s instead of %s" % [lessons.current, lesson])
		await wait(BETWEEN_SECONDS)
	_expect(lessons, "Walk", ["W"])
	expect(lessons.known.is_empty(), "thinks that they know %s" % [lessons.known])


## Everything that somebody knows who has only these left to learn.
func _all_but(left: Array[StringName]) -> Array[StringName]:
	return Lessons.LESSONS.keys().filter(func(lesson: StringName) -> bool: return lesson not in left)


func _add_lessons(player: PlayerController, known: Array[StringName] = []) -> Lessons:
	var lessons: Lessons = Lessons.new()
	lessons.player = player
	for lesson: StringName in known:
		lessons.known[lesson] = true
	add_child(lessons)
	return lessons


func _expect(lessons: Lessons, words: String, keys: Array[String]) -> void:
	expect(lessons.visible and words in lessons.words(), "teaches \"%s\" instead of \"%s\"" % [lessons.words() if lessons.visible else "nothing", words])
	# In a browser, keys are called what this computer's keyboard calls them.
	for key: String in [] as Array[String] if OS.has_feature("web") else keys:
		expect(key in lessons.shown_keys(), "shows the keys %s instead of %s for \"%s\"" % [lessons.shown_keys(), keys, words])


func _look_at(player: PlayerController, at: Vector3) -> void:
	var to: Vector3 = at - player.rig.camera.global_position
	player.look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _press(player: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)
