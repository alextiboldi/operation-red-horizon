extends TestCase
## The keyboard and mouse reach the operator. The only test that may press keys, because they are shared.
##
## In a browser, web.py presses the real ones: the test asks for them in the log.


func test_every_key_gives_its_order() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO, true)
	var operator: Operator = player.operator
	await wait(0.2)
	player.look(PI / 2.0, 0.0)  # facing left, so forward is -x

	await take_the_keyboard()
	await _hold("move_forward")
	await wait(0.5)
	expect(operator.position.x < -1.0 and absf(operator.position.z) < 0.05, "forward went to %s" % operator.position)
	await _hold("sprint")
	await wait(0.5)
	expect(operator.is_sprinting, "doesn't sprint")
	await _hold("sprint", false)
	await _hold("move_forward", false)
	await wait(0.3)
	for side: Array in [["move_right", Vector3.FORWARD], ["move_left", Vector3.BACK], ["move_back", Vector3.RIGHT]]:
		await _hold(side[0])
		await wait(0.3)
		expect(operator.velocity.normalized().dot(side[1]) > 0.99, "%s goes toward %s" % [side[0], operator.velocity])
		await _hold(side[0], false)
		await wait(0.3)

	await _hold("move_forward")
	await _hold("sprint")
	await wait(0.3)
	await _tap("crouch")
	expect(operator.stance == Operator.Stance.CROUCH and not operator.is_sprinting, "doesn't crouch out of a sprint")
	await _hold("sprint", false)
	await _hold("move_forward", false)
	await wait(0.3)
	await _tap("crouch")
	expect(operator.stance == Operator.Stance.STAND, "doesn't stand back up")
	await _tap("crouch")
	expect(operator.stance == Operator.Stance.CROUCH, "doesn't crouch")
	await _tap("prone")
	expect(operator.stance == Operator.Stance.PRONE, "doesn't lie down")
	await _tap("prone")
	expect(operator.stance == Operator.Stance.STAND, "doesn't get back up")

	await _hold("aim")
	await wait(0.5)
	expect(operator.aiming and operator.raised == 1.0, "doesn't aim")
	await _hold("fire")
	await wait(0.3)
	await _hold("fire", false)
	await _hold("aim", false)
	var fired: int = operator.weapon.data.magazine_size - operator.weapon.rounds
	expect(fired >= 3, "fired %d rounds" % fired)
	expect(player.rig.global_rotation.x > 0.01, "recoil doesn't lift the view")
	await _tap("reload")
	expect(operator.weapon.reload_left > 0.0, "doesn't reload")
	await _tap("weapon_2")
	expect(operator.weapon.data.title == "Pistol", "doesn't draw the pistol")
	await _tap("weapon_1")
	expect(operator.weapon.data.title == "Rifle", "doesn't go back to the rifle")
	var shoulder: float = player.rig.shoulder
	await _tap("swap_shoulder")
	expect(player.rig.shoulder == -shoulder, "doesn't swap shoulders")
	await _hold("lean_left")
	await wait(0.4)
	expect(operator.leaned == -1.0, "doesn't lean left")
	await _hold("lean_left", false)
	await _hold("lean_right")
	await wait(0.6)
	expect(operator.leaned == 1.0, "doesn't lean right")
	await _hold("lean_right", false)
	await _hold("use")
	await wait(0.1)
	expect(operator.use, "doesn't use anything")
	await _hold("use", false)

	# The window can be larger than the picture the game thinks in. The hand on the mouse is what counts.
	player.look(0.0, 0.0)
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.relative = Vector2(50.0, 0.0)
	motion.screen_relative = Vector2(100.0, 0.0)
	expect(is_equal_approx(player.turn_for(motion).x, 100.0 * PlayerController.LOOK_SPEED / DisplayServer.screen_get_scale()),
			"turns by %.3f for 100 pixels of mouse" % player.turn_for(motion).x)

	if OS.has_feature("web"):
		# A browser hands over the mouse only right after a click.
		player.look(0.0, 0.0)
		await _hold("fire")
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		await _hold("fire", false)
		await wait(0.5)
		player.look(0.0, 0.0)
		print("please move 100 50")
		await wait(0.5)
		var turned: Vector3 = player.rig.rotation
		expect(turned.y < -0.05 and turned.x < -0.02, "moving the mouse right and down turned the view by %s" % turned)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _tap(action: StringName) -> void:
	await _hold(action)
	await _hold(action, false)
	await wait(0.1)


## Presses the key or button of an action, or lets go of it.
func _hold(action: StringName, pressed: bool = true) -> void:
	if OS.has_feature("web"):
		var input: InputEvent = InputMap.action_get_events(action)[0]
		var what: String = "button left" if action == "fire" else "button right"
		if input is InputEventKey:
			what = "key " + OS.get_keycode_string((input as InputEventKey).physical_keycode)
		print("please %s %s" % ["down" if pressed else "up", what])
		while Input.is_action_pressed(action) != pressed:
			await wait(0.001)
	else:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
	await wait(0.001)
