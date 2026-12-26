extends TestCase
## Story 2.2: sprint, jog, crouch and prone, with a collider to match.


func test_every_pace_has_its_own_speed() -> void:
	add_floor()
	var sprinter: Operator = add_operator(Vector3(-10.0, 0.0, 0.0))
	sprinter.sprint = true
	var jogger: Operator = add_operator(Vector3(-5.0, 0.0, 0.0))
	var aimer: Operator = add_operator()
	aimer.aiming = true
	var croucher: Operator = add_operator(Vector3(5.0, 0.0, 0.0))
	croucher.take_stance(Operator.Stance.CROUCH)
	var crawler: Operator = add_operator(Vector3(10.0, 0.0, 0.0))
	crawler.take_stance(Operator.Stance.PRONE)
	var slowest_last: Array[Operator] = [sprinter, jogger, aimer, crawler]
	for operator: Operator in slowest_last + ([croucher] as Array[Operator]):
		operator.move = Vector3.FORWARD
	await wait(1.5)

	for i: int in slowest_last.size() - 1:
		expect(slowest_last[i].velocity.length() > slowest_last[i + 1].velocity.length() * 1.3,
				"pace %d is not clearly faster than the next: %.1f and %.1f m/s" % [
				i, slowest_last[i].velocity.length(), slowest_last[i + 1].velocity.length()])
	expect(croucher.velocity.length() < jogger.velocity.length(), "crouching is as fast as jogging")
	expect(croucher.velocity.length() > crawler.velocity.length(), "crawling is as fast as crouching")


func test_the_collider_follows_the_stance() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var tops: Array[float] = []
	for stance: Operator.Stance in [Operator.Stance.STAND, Operator.Stance.CROUCH, Operator.Stance.PRONE, Operator.Stance.STAND]:
		expect(operator.take_stance(stance) or stance == Operator.Stance.STAND, "refused stance %d in the open" % stance)
		await wait(1.0)
		tops.append(_top_of(operator))
	expect(absf(tops[0] - 1.8) < 0.05, "stands %.2f m tall" % tops[0])
	expect(tops[1] < tops[0] - 0.3, "crouches %.2f m tall" % tops[1])
	expect(tops[2] < 0.7, "lies %.2f m tall" % tops[2])
	expect(absf(tops[3] - tops[0]) < 0.01, "gets up only %.2f m tall" % tops[3])
	expect(operator.is_on_floor() and absf(operator.position.y) < 0.02, "changing stance moved it to %.2f m" % operator.position.y)


func test_no_standing_up_under_a_low_ceiling() -> void:
	add_floor()
	# Undersides at 0.8 m, too low to crouch, and then 1.5 m, too low to stand.
	add_box(Vector3(4.0, 0.2, 3.0), Vector3(0.0, 0.9, 0.0))
	add_box(Vector3(4.0, 0.2, 3.0), Vector3(0.0, 1.6, -3.0))
	var operator: Operator = add_operator(Vector3(0.0, 0.0, 2.5))
	operator.take_stance(Operator.Stance.PRONE)
	await wait(1.0)
	operator.move = Vector3.FORWARD
	while operator.position.z > 0.0:
		await wait(0.1)
	expect(not operator.take_stance(Operator.Stance.STAND), "stood up through a table")
	expect(not operator.take_stance(Operator.Stance.CROUCH), "crouched through a table")
	operator.sprint = true
	await wait(0.5)
	operator.sprint = false
	expect(operator.stance == Operator.Stance.PRONE, "sprinting got it up through a table")
	expect(_top_of(operator) < 0.7, "the collider grew into the table")

	while operator.position.z > -3.0:
		await wait(0.1)
	operator.move = Vector3.ZERO
	expect(operator.take_stance(Operator.Stance.CROUCH), "refused to crouch where there's room")
	expect(not operator.take_stance(Operator.Stance.STAND), "stood up through a shelf")
	await wait(0.5)
	expect(operator.stance == Operator.Stance.CROUCH, "didn't stay crouched")
	operator.move = Vector3.FORWARD
	while operator.position.z > -5.5:
		await wait(0.1)
	expect(operator.take_stance(Operator.Stance.STAND), "refused to stand in the open")


func test_crouching_into_a_low_opening_waits_for_the_head() -> void:
	add_floor()
	add_box(Vector3(4.0, 1.0, 4.0), Vector3(0.0, 2.0, -4.0))  # underside at 1.5 m
	var operator: Operator = add_operator()
	operator.move = Vector3.FORWARD
	while operator.position.z > -1.4:
		await wait(0.02)
	operator.take_stance(Operator.Stance.CROUCH)
	for tick: int in 60:
		await wait(0.01)
		var eye: Vector3 = to_local(operator.sight().origin)
		expect(eye.y < 1.45 or eye.z > -1.95, "the eye went into the ceiling at %s" % eye)
	expect(operator.position.z < -2.2, "never got in")


func test_sprinting_gets_a_crouched_operator_up() -> void:
	add_floor()
	var operator: Operator = add_operator()
	operator.take_stance(Operator.Stance.CROUCH)
	await wait(0.5)
	operator.sprint = true
	operator.move = Vector3.LEFT
	await wait(1.0)
	expect(operator.stance == Operator.Stance.STAND, "still crouched")
	expect(operator.velocity.length() > 5.0, "only %.1f m/s" % operator.velocity.length())


## How tall the collider is, found the way anything else in the world would: by touching it.
func _top_of(operator: Operator) -> float:
	var from: Vector3 = operator.global_position + Vector3.UP * 0.75
	if operator.stance != Operator.Stance.PRONE:
		from = operator.global_position + Vector3.UP * 1.99
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, operator.global_position, 2)
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	return (found["position"] as Vector3).y if found else 0.0


func test_climbs_stairs_and_kerbs_but_not_walls() -> void:
	add_floor()
	var walkers: Dictionary[float, Operator] = {}
	var x: float = -9.0
	for height: float in [0.1, 0.2, 0.25, 0.32] as Array[float]:
		for stance: Operator.Stance in Operator.Stance.values():
			x += 1.5
			add_box(Vector3(1.4, height, 20.0), Vector3(x, height / 2.0, -12.0))
			var walker: Operator = add_operator(Vector3(x, 0.0, -1.0))
			walker.take_stance(stance)
			walker.move = Vector3(0.0, 0.0, -1.0)
			walkers[height + stance * 0.001] = walker
	x += 4.0
	for step: int in 10:
		add_box(Vector3(2.0, 0.17, 6.0), Vector3(x, 0.17 * step + 0.085, -4.0 - 0.28 * step))
	var climber: Operator = add_operator(Vector3(x, 0.0, 0.0))
	climber.move = Vector3.FORWARD
	await wait(2.0)
	expect(climber.position.y > 1.65, "got %.2f m up a 1.7 m stairway" % climber.position.y)
	climber.move = Vector3.ZERO
	await wait(1.0)
	for key: float in walkers:
		var height: float = snappedf(key, 0.01)
		var climbed: bool = walkers[key].position.y > height - 0.03
		expect(climbed == (height < 0.3), "a %.2f m step %s stance %d" % [height, "lets through" if climbed else "stops", roundi((key - height) * 1000.0)])
