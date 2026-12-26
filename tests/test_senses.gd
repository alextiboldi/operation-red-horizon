extends TestCase
## Stories 3.1, 3.3, 3.4, 3.5 and 3.7: what guards see and hear.

const RIFLE: WeaponData = preload("res://weapons/rifle.tres")
const NIGHT: float = 1.0
const NOON: float = 12.0


func test_a_debug_view_draws_how_far_each_sound_carries() -> void:
	add_floor()
	var view: DebugView = DebugView.new()
	add_child(view)
	var runner: Operator = add_operator()
	var shooter: Operator = add_operator(Vector3(10.0, 0.0, 0.0))
	await wait(0.2)
	runner.move = Vector3.FORWARD
	await wait(1.0)
	var walking: float = _loudest(view, runner)
	runner.sprint = true
	await wait(1.0)
	expect(_loudest(view, runner) > walking, "sprinting is no louder than walking")
	runner.sprint = false
	runner.take_stance(Operator.Stance.CROUCH)
	await wait(2.0)
	expect(_loudest(view, runner) == 0.0, "crouching makes a sound that carries %.0f m" % _loudest(view, runner))
	shooter.trigger = true
	await wait(0.5)
	expect(is_equal_approx(_loudest(view, shooter), RIFLE.audible_radius), "a shot shows as %.0f m" % _loudest(view, shooter))
	expect(view.mesh != null and view.mesh.get_surface_count() > 0, "draws nothing")


func test_crouching_in_shadow_gets_twice_as_close() -> void:
	add_floor()
	add_climate(NOON)
	# A long roof keeps the sun off one side.
	add_box(Vector3(6.0, 0.5, 130.0), Vector3(-10.0, 6.0, -60.0))
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var open: float = await _seen_from(senses, add_operator(Vector3(8.0, 0.0, -90.0)))
	var sneaky: Operator = add_operator(Vector3(-10.0, 0.0, -90.0))
	sneaky.take_stance(Operator.Stance.CROUCH)
	await wait(0.5)
	var shadow: float = await _seen_from(senses, sneaky)
	expect(open > 40.0, "someone standing in the sun is only seen from %.0f m" % open)
	expect(shadow > 5.0, "crouched in shadow, invisible until %.0f m" % shadow)
	expect(shadow * 2.0 <= open, "crouched in shadow, seen from %.0f m, and standing in the open from %.0f m" % [shadow, open])


func test_walls_corners_and_backs_block_the_view() -> void:
	add_floor()
	add_box(Vector3(6.0, 4.0, 0.3), Vector3(0.0, 2.0, -10.0))
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var target: Operator = add_operator(Vector3(0.0, 0.0, -20.0))
	await wait(0.2)
	expect(senses.clarity_of(target) == 0.0, "sees through a wall")
	target.position = Vector3(8.0, 0.0, -20.0)
	await wait(0.2)
	expect(senses.clarity_of(target) > 0.0, "misses someone in plain sight")
	target.position = Vector3(0.0, 0.0, 10.0)
	await wait(0.2)
	expect(senses.clarity_of(target) == 0.0, "has eyes in the back of its head")
	target.position = Vector3(8.0, 0.0, -20.0)
	add_hiding_place(Vector3(3.0, 3.0, 1.0), Vector3(7.0, 1.5, -17.0))
	await wait(0.2)
	var through_a_bush: float = senses.clarity_of(target)
	target.position = Vector3(12.0, 0.0, -17.6)
	await wait(0.2)
	expect(through_a_bush < senses.clarity_of(target), "a bush hides nothing")


func test_noticing_takes_longer_from_far_away() -> void:
	add_floor()
	var near: DetectionComponent = add_senses(Vector3(-15.0, 0.0, 0.0))
	var far: DetectionComponent = add_senses(Vector3(15.0, 0.0, 60.0))
	var close: Operator = add_operator(Vector3(-15.0, 0.0, -6.0))
	var distant: Operator = add_operator(Vector3(15.0, 0.0, 0.0))
	await wait(1.0)
	expect(near.noticed.get(close, 0.0) >= 1.0, "didn't notice someone 6 m away within a second")
	var part: float = far.noticed.get(distant, 0.0)
	expect(part > 0.0 and part < 0.6, "noticed someone 60 m away to %.2f after a second" % part)
	distant.position.z = 200.0
	await wait(1.0)
	expect(far.noticed.get(distant, 1.0) < part, "never forgets")


func test_stepping_out_of_lamplight_hides_straight_away() -> void:
	add_floor()
	add_climate(NIGHT)
	add_lamp(Vector3(0.0, 4.0, -25.0))
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var target: Operator = add_operator(Vector3(0.0, 0.0, -25.0))
	await wait(0.3)
	var lit: float = senses.clarity_of(target)
	expect(target.exposure.light > 0.6, "only %.2f light right under a lamp" % target.exposure.light)
	target.position.x = 14.0
	await wait(0.2)
	expect(target.exposure.light < 0.3, "%.2f light in the dark" % target.exposure.light)
	expect(senses.clarity_of(target) < lit / 2.0, "as easy to see in the dark, %.2f after %.2f" % [senses.clarity_of(target), lit])
	target.position.x = 0.0
	add_box(Vector3(3.0, 0.2, 3.0), Vector3(0.0, 2.5, -25.0))
	await wait(0.2)
	expect(target.exposure.light < 0.3, "lamps shine through a roof")


func test_a_suppressed_shot_out_of_range_goes_unheard() -> void:
	add_floor()
	var senses: DetectionComponent = add_senses(Vector3(0.0, 0.0, 100.0))
	var heard: Array[bool] = []
	senses.heard.connect(func(_at: Vector3, is_loud: bool) -> void: heard.append(is_loud))
	var shooter: Operator = add_operator()
	var quiet: WeaponData = RIFLE.duplicate()
	quiet.is_suppressed = true
	quiet.audible_radius = 30.0
	await wait(0.2)
	shooter.weapon.data = quiet
	shooter.trigger = true
	await wait(0.6)
	expect(shooter.weapon.rounds < 30, "never fired")
	expect(heard.is_empty(), "heard a suppressed shot from 100 m")
	shooter.position.z = 80.0
	await wait(0.3)
	expect(heard.has(false), "missed a suppressed shot 20 m away")
	expect(not heard.has(true), "took a suppressed shot for a loud one")
	shooter.position.z = 0.0
	await wait(0.2)
	heard.clear()
	shooter.weapon.data = RIFLE
	await wait(0.3)
	expect(heard.has(true), "missed a loud shot 100 m away")


func test_lying_still_in_mud_lets_a_patrol_pass_at_5_m() -> void:
	add_floor()
	add_hiding_place(Vector3(4.0, 0.6, 4.0), Vector3(5.0, 0.3, -20.0), false)
	var hidden: Operator = add_operator(Vector3(5.0, 0.0, -20.0))
	var beside: Operator = add_operator(Vector3(-5.0, 0.0, -20.0))
	for operator: Operator in [hidden, beside] as Array[Operator]:
		operator.take_stance(Operator.Stance.PRONE)
	await wait(2.0)
	expect(hidden.exposure.is_hidden, "not hidden in mud")
	expect(not beside.exposure.is_hidden, "hidden on bare ground")
	var senses: DetectionComponent = add_senses(Vector3.ZERO)
	var guard: Operator = senses.get_parent()
	guard.move = Vector3.FORWARD * 0.6
	var most: Dictionary[Operator, float] = {hidden: 0.0, beside: 0.0}
	while guard.position.z > -30.0:
		await get_tree().physics_frame
		for operator: Operator in most:
			most[operator] = maxf(most[operator], senses.noticed.get(operator, 0.0))
	expect(most[hidden] == 0.0, "noticed to %.2f while lying in mud" % most[hidden])
	expect(most[beside] >= 1.0, "someone lying in the open went unnoticed (%.2f)" % most[beside])
	hidden.move = Vector3.RIGHT
	await wait(0.4)
	expect(not hidden.exposure.is_hidden, "still hidden while crawling")


## The radius of the loudest sound this operator made in the last second, as the debug view shows it.
func _loudest(view: DebugView, maker: Operator) -> float:
	var most: float = 0.0
	for ring: Vector4 in view.rings:
		if Vector3(ring.x, ring.y, ring.z).distance_to(maker.global_position) < 8.0:
			most = maxf(most, ring.w)
	return most


## From how far away a guard starts to see someone who comes closer.
func _seen_from(senses: DetectionComponent, target: Operator) -> float:
	while target.position.z < -1.0:
		target.position.z += 1.0
		for tick: int in ExposureComponent.EVERY_TICKS:
			await get_tree().physics_frame
		if senses.clarity_of(target) > 0.0:
			return target.position.length()
	return 0.0
