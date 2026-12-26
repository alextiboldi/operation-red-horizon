extends TestCase
## Story 2.8: feet don't slide, the weapon stays in the hands, and the body goes where the operator says.

## From the foot bone, which is in the heel, to the ball of the foot. People push off, kneel and sprint on it.
const BALL: Vector3 = Vector3(0.0, 0.13, 0.0)
## At rest it's 2.3 cm up, inside the boot. Below this it carries weight.
const FOOT_DOWN_M: float = 0.04
## How far a foot may slip from where it landed to where it lifts off again.
const SLIP_M: float = 0.03


func test_feet_dont_slide() -> void:
	add_floor()
	var x: float = -21.0
	for direction: int in 8:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, direction * TAU / 8.0)
		for gait: String in ["jog", "aim", "crouch"] as Array[String]:
			x += 1.7
			_follow_feet(Vector3(x, 0.0, 0.0), "%s toward %d degrees" % [gait, direction * 45], func(operator: Operator) -> void:
				operator.aiming = gait == "aim"
				if gait == "crouch":
					operator.take_stance(Operator.Stance.CROUCH)
				await wait(0.5)
				operator.move = way
				await wait(1.5)
				operator.move = Vector3.ZERO)
	_follow_feet(Vector3(x + 2.0, 0.0, 0.0), "sprint", func(operator: Operator) -> void:
		operator.move = Vector3.FORWARD
		operator.sprint = true)
	_stay_put(Vector3(0.0, 0.0, 12.0))
	_follow_feet(Vector3(4.0, 0.0, 12.0), "looking around", func(operator: Operator) -> void:
		for look: int in 20:
			operator.aim_at = operator.global_position + Vector3(0.0, 1.5, -50.0).rotated(Vector3.UP, look * 2.4)
			await wait(0.1 + 0.02 * (look % 7)))
	_follow_feet(Vector3(x + 4.0, 0.0, 0.0), "turning on the spot", func(operator: Operator) -> void:
		operator.aiming = true
		for step: int in 180:
			operator.aim_at = operator.global_position + Vector3(0.0, 1.5, -50.0).rotated(Vector3.UP, step * TAU / 180.0)
			await wait(0.001))
	await wait(4.5)


## Posing takes longer than anything else an operator does.
func test_a_body_out_of_view_takes_fewer_poses() -> void:
	add_floor()
	var seen: Operator = add_operator()
	Body.rests_unseen = true
	var unseen: Operator = add_operator(Vector3(2.0, 0.0, 0.0))
	Body.rests_unseen = false
	var poses: Array[int] = [0, 0]
	var both: Array[Operator] = [seen, unseen]
	for i: int in 2:
		(both[i].body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).skeleton_updated.connect(func() -> void: poses[i] += 1)
		both[i].move = Vector3.FORWARD
	await wait(1.5)
	if unseen.body.is_in_view():
		return  # In a browser, another test's camera might look this way.
	expect(poses[0] > 60 and poses[1] < poses[0] * 0.4 and poses[1] > poses[0] * 0.2, "%d poses in view, %d out of view" % poses)
	var apart: Vector3 = unseen.body.middle() - seen.body.middle() - Vector3(2.0, 0.0, 0.0)
	expect(apart.length() < 0.1, "out of view, its hips are %.2f m from where they should be" % apart.length())
	var strides: Array[AnimationPlayer] = [seen.body.get_node("LegClips"), unseen.body.get_node("LegClips")]
	var half: float = strides[0].current_animation_length / 2.0
	var behind: float = wrapf(strides[0].current_animation_position - strides[1].current_animation_position, -half, half)
	expect(absf(behind) < 0.1, "out of view, its stride is %.2f s behind" % behind)


## Turns between -29 and 29 degrees up, as far as someone lying down can aim.
func test_the_weapon_stays_in_the_hands() -> void:
	add_floor()
	var x: float = -20.0
	for weapon: int in 2:
		for stance: Operator.Stance in Operator.Stance.values():
			for aiming: bool in [false, true]:
				for moving: bool in [false, true]:
					x += 0.8
					_watch_hands(Vector3(x, 0.0, 0.0), weapon, stance, aiming, moving)
				if stance != Operator.Stance.PRONE:
					for lean: float in [-1.0, 1.0] as Array[float]:
						x += 0.8
						_watch_hands(Vector3(x, 0.0, 0.0), weapon, stance, aiming, false, lean)
	await wait(4.0)


func test_the_head_is_behind_the_sights() -> void:
	add_floor()
	var x: float = -20.0
	for stance: Operator.Stance in Operator.Stance.values():
		for yaw: float in [0.0, 0.8, -0.8, 2.5] as Array[float]:
			for pitch: float in [0.0, 0.7, -0.7] as Array[float]:
				for lean: float in [-1.0, 0.0, 1.0] as Array[float]:
					if lean == 0.0 or (yaw == 0.0 and stance != Operator.Stance.PRONE):
						x += 0.8
						_measure_head(Vector3(x, 0.0, 0.0), stance, yaw, pitch, lean)
	await wait(2.0)


func test_going_down_and_getting_up_shows() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var head: Node3D = _bone(operator, "Head")
	var hand: Node3D = _bone(operator, "RightHand")
	await wait(0.5)
	expect(head.global_position.y > 1.4, "starts with its head at %.2f m" % head.global_position.y)
	while operator.health.state == HealthComponent.State.UP:
		operator.health.take_hit(operator.weapon.data, Hitbox.Zone.TORSO)
	await wait(3.0)
	expect(head.global_position.y < 0.35, "lies with its head at %.2f m" % head.global_position.y)
	var grip: Vector3 = _grip(operator, "RightHand").origin
	expect(hand.global_position.distance_to(grip) < 0.02, "drops the weapon %.2f m" % hand.global_position.distance_to(grip))
	operator.health.get_up()
	await wait(2.5)
	expect(head.global_position.y > 1.4, "stands with its head at %.2f m" % head.global_position.y)


func test_reloading_swaps_the_magazine() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var hand: Node3D = _bone(operator, "LeftHand")
	var magazine: Node3D = operator.weapon.find_child("Magazine", true, false)
	await wait(0.5)
	var home: Vector3 = magazine.position
	operator.weapon.rounds = 0
	operator.reload()
	var farthest: float = 0.0
	var apart: float = 0.0
	while operator.weapon.reload_left > 0.0:
		await wait(0.001)
		var out: float = magazine.position.distance_to(home)
		farthest = maxf(farthest, out)
		if out > 0.02:
			apart = maxf(apart, hand.global_position.distance_to(magazine.global_position))
	await wait(0.3)
	expect(farthest > 0.2, "the magazine moved only %.2f m" % farthest)
	expect(apart < 0.3, "the hand was %.2f m from the magazine" % apart)
	expect(magazine.position.distance_to(home) < 0.001, "the magazine isn't back in")


func _measure_head(at: Vector3, stance: Operator.Stance, yaw: float, pitch: float, lean: float) -> void:
	var operator: Operator = add_operator(at)
	operator.lean = lean
	var head: Node3D = _bone(operator, "Head")
	operator.take_stance(stance)
	operator.aiming = true
	operator.aim_at = operator.global_position + Vector3(0.0, 1.0, 0.0) + Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD * 50.0
	await wait(1.5)
	# Between the eyes, which are level with the middle of the head and at its front.
	var eyes: Vector3 = head.global_transform * Vector3(0.0, 0.09, 0.1)
	var off: float = eyes.distance_to(operator.sight().origin)
	expect(off < 0.06, "stance %d, yaw %.1f, pitch %.1f, lean %d: the eyes are %.2f m from the sights" % [stance, yaw, pitch, lean, off])


## Plays `orders` and follows both feet.
func _follow_feet(at: Vector3, what: String, orders: Callable) -> void:
	var operator: Operator = add_operator(at)
	var feet: Array[Node3D] = [_bone(operator, "LeftFoot"), _bone(operator, "RightFoot")]
	orders.call(operator)
	var landed: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var steps: int = 0
	var worst: float = 0.0
	for frame: int in 240:
		await wait(0.001)
		for i: int in 2:
			var foot: Vector3 = feet[i].global_transform * BALL
			if foot.y > FOOT_DOWN_M:
				landed[i] = Vector3.INF
			elif landed[i] == Vector3.INF:
				landed[i] = foot
				steps += 1
			else:
				worst = maxf(worst, Vector2(foot.x - landed[i].x, foot.z - landed[i].z).length())
	expect(worst < SLIP_M, "%s: a foot slid %.2f m" % [what, worst])
	expect(steps > 4, "%s: took only %d steps" % [what, steps])


## Leaning out shouldn't move either foot.
func _stay_put(at: Vector3) -> void:
	var operator: Operator = add_operator(at)
	var feet: Array[Node3D] = [_bone(operator, "LeftFoot"), _bone(operator, "RightFoot")]
	operator.aiming = true
	await wait(1.0)
	var stood: Array[Vector3] = [feet[0].global_transform * BALL, feet[1].global_transform * BALL]
	for lean: float in [-1.0, 1.0, 0.0] as Array[float]:
		operator.lean = lean
		await wait(0.8)
		for i: int in 2:
			var moved: float = stood[i].distance_to(feet[i].global_transform * BALL)
			expect(moved < SLIP_M, "leaning %d moved a foot %.2f m" % [lean, moved])


func _watch_hands(at: Vector3, weapon: int, stance: Operator.Stance, aiming: bool, moving: bool, lean: float = 0.0) -> void:
	var operator: Operator = add_operator(at)
	var what: String = "%s, stance %d, aiming %s, moving %s, lean %d" % [operator.weapons[weapon].data.title, stance, aiming, moving, lean]
	operator.lean = lean
	operator.equip(weapon)
	operator.take_stance(stance)
	operator.aiming = aiming
	if moving:
		operator.move = Vector3.FORWARD
	for side: String in ["LeftHand", "RightHand"] as Array[String]:
		_bone(operator, side)
	await wait(1.5)
	var worst: float = 0.0
	var turned: float = 0.0
	for frame: int in 120:
		operator.aim_at = operator.global_position + Vector3(0.0, 1.0 + 27.0 * sin(frame * 0.05), -50.0)
		await wait(0.001)
		for side: String in ["LeftHand", "RightHand"] as Array[String]:
			var hand: Transform3D = _bone(operator, side).global_transform
			var grip: Transform3D = _grip(operator, side)
			worst = maxf(worst, hand.origin.distance_to(grip.origin))
			turned = maxf(turned, hand.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion()))
	expect(worst < 0.02, "%s: a hand was %.2f m off its grip" % [what, worst])
	expect(turned < 0.1, "%s: a hand was turned %.1f radians on its grip" % [what, turned])


func _grip(operator: Operator, side: String) -> Transform3D:
	return (operator.weapon.find_child(side, true, false) as Node3D).global_transform


## A node that sits on a bone, after everything that bends the skeleton.
func _bone(operator: Operator, bone: String) -> Node3D:
	var skeleton: Skeleton3D = operator.find_children("*", "Skeleton3D", true, false)[0]
	var node_name: String = bone + "Probe"
	if not skeleton.has_node(node_name):
		var attachment: BoneAttachment3D = BoneAttachment3D.new()
		attachment.name = node_name
		skeleton.add_child(attachment)
		attachment.bone_name = bone
	return skeleton.get_node(node_name)
