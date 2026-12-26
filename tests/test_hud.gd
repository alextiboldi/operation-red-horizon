extends TestCase
## Story 2.7: ammo, stance, health and a crosshair that doesn't lie.

const HUD: PackedScene = preload("res://ui/hud.tscn")

const HELP_SECONDS: float = 4.0

func test_the_hud_follows_the_operator() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var operator: Operator = player.operator
	var hud: Hud = _add_hud(player)
	await wait(0.1)
	_expect_text(hud, ["Rifle", "30", "120", "Standing", "100"])
	operator.take_stance(Operator.Stance.CROUCH)
	await wait(0.1)
	_expect_text(hud, ["Crouched"])
	operator.take_stance(Operator.Stance.PRONE)
	await wait(0.1)
	_expect_text(hud, ["Prone"])

	operator.weapon.rounds = 7
	await wait(0.1)
	_expect_text(hud, ["7"])
	operator.weapon.rounds = 0
	await wait(0.1)
	_expect_text(hud, ["0", "R to reload"])
	operator.reload()
	await wait(0.1)
	_expect_text(hud, ["Reloading"])
	operator.equip(1)
	await wait(0.1)
	_expect_text(hud, ["Pistol", "15", "45"])
	expect(not "Reloading" in _texts(hud), "still reloading after switching weapons")

	operator.health.take_hit(operator.weapon.data, Hitbox.Zone.TORSO)
	await wait(0.1)
	_expect_text(hud, ["74"])
	while operator.health.state == HealthComponent.State.UP:
		operator.health.take_hit(operator.weapon.data, Hitbox.Zone.TORSO)
	await wait(0.1)
	_expect_text(hud, ["Down", "0"])


func test_the_crosshair_warns_when_a_shot_would_hit_cover() -> void:
	add_floor()
	# The edge of a wall between the eye and the target, but not between the camera and the target.
	add_box(Vector3(2.0, 3.0, 0.2), Vector3(-0.8, 1.5, -1.6))
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var crosshair: Control = hud.get_node("%Crosshair")
	var blocked: Control = hud.get_node("%Blocked")
	await wait(0.2)
	expect(blocked.visible and not crosshair.visible, "doesn't warn that the wall is in the way")
	player.look(-0.6, 0.0)
	await wait(0.2)
	expect(crosshair.visible and not blocked.visible, "warns with nothing in the way")
	player.operator.aiming = true
	await wait(0.6)
	expect(not crosshair.visible and not blocked.visible, "covers the sights")
	player.operator.aiming = false
	await wait(0.6)
	player.look(0.4, 0.0)
	await wait(0.2)
	expect(crosshair.visible and not blocked.visible, "warns while looking at the wall itself")


func test_the_hud_offers_to_help() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var patient: Operator = add_operator(Vector3(1.0, 0.0, 0.0))
	await wait(0.1)
	expect(not "Hold F to help" in _texts(hud), "offers to help someone who is fine")
	while patient.health.state == HealthComponent.State.UP:
		patient.health.take_hit(player.operator.weapon.data, Hitbox.Zone.TORSO)
	await wait(0.1)
	_expect_text(hud, ["Hold F to help"])
	player.operator.use = true
	await wait(HELP_SECONDS / 2.0)
	_expect_text(hud, ["Hold F to help"])
	var bar: Range = hud.get_node("%HelpBar")
	expect(absf(bar.value / bar.max_value - 0.5) < 0.05, "the bar is at %.2f halfway" % (bar.value / bar.max_value))
	await wait(HELP_SECONDS / 2.0 + 0.1)
	expect(not "Hold F to help" in _texts(hud) and not "Hold F to help" in _texts(hud), "keeps offering")


func test_the_hud_fits_and_is_big_enough_to_read() -> void:
	add_floor()
	var player: PlayerController = add_player_for(add_squad(Vector3.ZERO))
	var hud: Hud = _add_hud(player)
	await wait(0.1)
	# With something of everything.
	var things: Array = Stock.THINGS.keys().filter(func(thing: StringName) -> bool: return not Stock.is_for_flying(thing)) + [&"drone_long", &"speaker"]
	player.operator.carry(Loadout.from_words((["rifle", "pistol"] as Array) + things.map(func(thing: StringName) -> String: return "%s 1" % thing)))
	player.operator.weapon.rounds = 0
	var patient: Operator = add_operator(Vector3(1.0, 0.0, 0.0))
	while patient.health.state == HealthComponent.State.UP:
		patient.health.take_hit(player.operator.weapon.data, Hitbox.Zone.TORSO)
	await wait(0.2)
	var screen: Rect2 = hud.get_viewport().get_visible_rect()
	var labels: Array[Label] = []
	labels.assign(hud.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()))
	expect(labels.size() >= 7, "only %d texts" % labels.size())
	for label: Label in labels:
		expect(label.get_theme_font_size("font_size") >= 16, "'%s' is %d px" % [label.text, label.get_theme_font_size("font_size")])
		expect(screen.encloses(label.get_global_rect()), "'%s' sticks out of the screen" % label.text)
		for other: Label in labels:
			expect(other == label or not other.get_global_rect().intersects(label.get_global_rect()), "'%s' covers '%s'" % [label.text, other.text])


## Four goals are the most there are, and a module on the drone makes its strip the longest.
func test_hints_and_the_drones_strip_cover_nothing() -> void:
	add_floor()
	var player: PlayerController = add_player_for(add_squad(Vector3.ZERO))
	player.operator.carry(Loadout.from_words(["rifle", "pistol", "drone 1", "speaker 1"]))
	player.mortar = Mortar.new()
	add_child(player.mortar)
	var hud: Hud = _add_hud(player)
	var goals: Control = hud.get_node("%GoalPanel")
	goals.custom_minimum_size = Vector2(365.0, 161.0)
	goals.show()
	var strip: Control = hud.get_node("%LensPanel")
	var lessons: Lessons = hud.get_node("Lessons")
	lessons.set_physics_process(false)
	for is_flying: bool in [false, true] as Array[bool]:
		if is_flying:
			player.fly()
		for lesson: StringName in Lessons.LESSONS:
			lessons._show(lesson)
			lessons.show()
			await wait(0.05)
			expect(strip.visible == is_flying and lessons.visible and lessons.size.x > 200.0, "nothing to see")
			expect(not lessons.get_global_rect().intersects(goals.get_global_rect()), "'%s' covers the goals" % lessons.words())
			expect(not is_flying or not lessons.get_global_rect().intersects(strip.get_global_rect()), "'%s' covers the drone's strip" % lessons.words())
	expect(not strip.get_global_rect().intersects(goals.get_global_rect()), "the drone's strip starts at %.0f, and the goals end at %.0f" % [strip.get_global_rect().position.x, goals.get_global_rect().end.x])
	expect(lessons.get_global_rect().end.y < 300.0, "hints are in the middle of the screen")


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


func _expect_text(hud: Hud, wanted: PackedStringArray) -> void:
	for text: String in wanted:
		expect(text in _texts(hud), "doesn't show '%s', only %s" % [text, _texts(hud)])


func test_the_hud_shows_who_is_noticing_you_and_how_visible_you_are() -> void:
	add_ground(Vector2(80.0, 80.0))
	var mud: HidingPlace = add_hiding_place(Vector3(4.0, 0.6, 4.0), Vector3(0.0, 0.3, 0.0), false)
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	player.look(0.0, 0.0)
	var guard: EnemyAI = add_guard(Vector3(-34.0, 0.0, 0.0), Vector3(-80.0, 0.0, 0.0))
	await wait(0.5)
	expect(hud.awareness.signs.is_empty(), "warns about a guard who looks away")
	var standing: float = hud.exposure_bar.value
	guard.look_toward(to_global(Vector3.ZERO))
	(guard.get_parent() as Operator).aim_at = to_global(Vector3(0.0, 1.5, 0.0))
	await wait(1.8)
	expect(hud.awareness.signs.size() == 1, "%d warnings about one guard" % hud.awareness.signs.size())
	if hud.awareness.signs.size() == 1:
		expect(absf(hud.awareness.signs[0].x + PI / 2.0) < 0.1, "a guard on the left shows at %.0f degrees" % rad_to_deg(hud.awareness.signs[0].x))
		expect(hud.awareness.signs[0].y > 0.05, "doesn't show how sure the guard is")
	guard.get_parent().queue_free()
	player.operator.take_stance(Operator.Stance.PRONE)
	await wait(2.5)
	expect(hud.exposure_bar.value < standing / 4.0, "lying in mud shows as %.2f, standing as %.2f" % [hud.exposure_bar.value, standing])
	_expect_text(hud, ["Hidden"])
	mud.queue_free()
