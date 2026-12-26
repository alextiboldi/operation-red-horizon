extends TestCase
## Story 2.1: the operator does what it's ordered to, whoever gives the orders.


func test_operator_walks_aims_and_fires_on_orders() -> void:
	add_floor()
	var target: StaticBody3D = add_box(Vector3(1.0, 2.0, 0.2), Vector3(20.0, 1.0, -4.0))
	var operator: Operator = add_operator()
	var hits: Array[Object] = []
	operator.weapon.hit.connect(func(what: Object, _at: Vector3) -> void: hits.append(what))

	operator.move = Vector3.FORWARD
	await wait(1.0)
	operator.move = Vector3.ZERO
	await wait(0.5)
	expect(operator.position.z < -2.5, "walked only %.1f m" % -operator.position.z)
	expect(absf(operator.position.x) < 0.01, "drifted %.2f m sideways" % operator.position.x)
	expect(operator.is_on_floor(), "left the floor")

	operator.aim_at = target.global_position
	operator.aiming = true
	await wait(0.5)
	expect(operator.weapon.rounds == operator.weapon.data.magazine_size, "fired without being told to")
	operator.trigger = true
	await wait(0.5)
	operator.trigger = false
	expect(hits.size() > 1, "hit %d times" % hits.size())
	expect(hits.all(func(what: Object) -> bool: return what == target), "hit something else")


func test_faces_the_way_it_was_placed() -> void:
	add_floor()
	for degrees: float in [0.0, 90.0, 180.0] as Array[float]:
		var operator: Operator = OPERATOR.instantiate()
		operator.position = Vector3(degrees / 15.0, 0.0, 0.0)
		operator.rotation.y = deg_to_rad(degrees)
		add_child(operator)
		var wanted: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(degrees))
		await wait(1.0)
		expect((-operator.sight().basis.z).angle_to(wanted) < 0.1, "placed at %.0f degrees, it looks %s" % [degrees, -operator.sight().basis.z])
		expect((-operator.body.global_basis.z).angle_to(wanted) < 0.1, "placed at %.0f degrees, its legs face %s" % [degrees, -operator.body.global_basis.z])
		var ahead: float = (operator.sight().origin - operator.global_position).dot(wanted)
		expect(ahead > 0.05, "placed at %.0f degrees, its eye is %.2f m in front of it" % [degrees, ahead])


func test_falls_when_the_ground_goes() -> void:
	add_floor()
	var crate: StaticBody3D = add_box(Vector3(3.0, 1.0, 3.0), Vector3(0.0, 1.5, 0.0))
	var operator: Operator = add_operator(Vector3(0.0, 2.0, 0.0))
	await wait(1.0)
	crate.free()
	await wait(1.5)
	expect(operator.position.y < 0.05, "still %.1f m up" % operator.position.y)


func test_height_in_an_order_to_move_is_ignored() -> void:
	add_floor()
	var operator: Operator = add_operator()
	await wait(0.2)
	operator.move = Vector3(0.0, 0.2, -1.0)
	await wait(1.0)
	expect(operator.position.y < 0.05, "flies %.1f m high" % operator.position.y)
	expect(operator.position.z < -2.0, "walked only %.1f m" % -operator.position.z)
