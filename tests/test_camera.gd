extends TestCase
## Story 2.3: over the shoulder, through the sights, never through a wall, and bullets go where it looks.

## The corners of the picture are at most this far in front of the camera, even on an ultrawide screen.
const NEAR_CORNER_M: float = 0.11


func test_the_camera_never_goes_through_walls() -> void:
	position = Vector3(-100.0, 0.0, 0.0)  # No zone is so large that positions get less exact than here.
	await _sweep_a_room([0, 1, 2], [0.0])


func test_the_camera_never_goes_through_walls_when_leaning() -> void:
	position = Vector3(100.0, 0.0, 0.0)  # No zone is so large that positions get less exact than here.
	await _sweep_a_room([0, 1], [-1.0, 1.0])


## From where it already touches a pillar, the physics engine sometimes overlooks that pillar.
func test_the_camera_never_overlooks_what_it_touches() -> void:
	add_box(Vector3(0.1, 6.0, 0.1), Vector3(0.0, 3.0, 0.0))
	var rig: CameraRig = add_player(Vector3(0.0, 0.0, 3.0)).rig
	await wait(0.1)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 1
	var overlooked: int = 0
	for i: int in 40000:
		var from: Vector3 = Vector3(-0.05 - CameraRig.BALL_RADIUS - random.randf_range(0.0, 0.001), 3.0, random.randf_range(-0.05, 0.05))
		var motion: Vector3 = Vector3(random.randf_range(0.1, 1.0), random.randf_range(-1.0, 1.0), random.randf_range(-0.6, 0.6))
		var there: Vector3 = to_global(from + motion * rig._room(to_global(from), motion))
		overlooked += int(_touches_world(there) or _is_blocked(to_global(from), there))
	expect(overlooked == 0, "went through the pillar %d times" % overlooked)


func _sweep_a_room(stances: Array[int], leans: Array[float]) -> void:
	add_floor()
	# A room 3 m wide with a pillar, a low shelf and a ceiling, so every direction has something close.
	add_box(Vector3(0.2, 3.0, 6.0), Vector3(-1.6, 1.5, 0.0))
	add_box(Vector3(0.2, 3.0, 6.0), Vector3(1.6, 1.5, 0.0))
	add_box(Vector3(3.4, 3.0, 0.2), Vector3(0.0, 1.5, 3.1))
	add_box(Vector3(0.1, 3.0, 0.1), Vector3(0.5, 1.5, 0.7))
	add_box(Vector3(1.0, 0.1, 6.0), Vector3(-1.0, 1.95, 0.0))
	add_box(Vector3(3.4, 0.2, 6.4), Vector3(0.0, 2.5, 0.0))
	var spots: Array[Vector3] = [
		Vector3.ZERO, Vector3(-1.19, 0.0, 0.0), Vector3(1.19, 0.0, 0.0), Vector3(-1.19, 0.0, 2.69),
		Vector3(1.19, 0.0, 2.69), Vector3(0.14, 0.0, 0.7), Vector3(0.5, 0.0, 1.06)]
	var clipped: int = 0
	var outside: int = 0
	var room: AABB = AABB(Vector3(-1.5, 0.0, -9.0), Vector3(3.0, 2.4, 12.0))
	var nearest: float = 9.0
	var farthest: float = 0.0
	for spot: Vector3 in spots:
		var player: PlayerController = add_player(spot)
		for stance: Operator.Stance in stances:
			player.operator.take_stance(stance)
			for lean: float in leans:
				player.operator.lean = lean
				await wait(0.7)
				for turn: int in 48:
					for pitch: float in [-1.2, -0.6, 0.0, 0.6, 1.2] as Array[float]:
						for view: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 0.5), Vector2(1, 0.5), Vector2(1, 0.8), Vector2(1, 1)] as Array[Vector2]:
							player.look(turn * TAU / 48.0, pitch)
							player.rig.shoulder = view.x
							player.rig.aim = view.y
							player.rig.place(player.operator, 10.0)
							var camera: Vector3 = player.rig.camera.global_position
							var eye: Vector3 = player.operator.sight().origin
							clipped += int(_touches_world(camera))
							outside += int(not room.has_point(to_local(camera)))
							if view.y == 0.0:
								nearest = minf(nearest, eye.distance_to(camera))
								farthest = maxf(farthest, eye.distance_to(camera))
		player.operator.queue_free()
		player.queue_free()
		await wait(0.02)
	expect(clipped == 0, "the camera was inside a wall in %d views" % clipped)
	expect(outside == 0, "the camera was outside the room in %d views" % outside)
	expect(nearest < 0.6 and farthest > 1.8, "the arm hardly moved: %.2f to %.2f m" % [nearest, farthest])


func test_quick_turns_dont_clip_either() -> void:
	add_floor()
	add_box(Vector3(0.1, 3.0, 0.1), Vector3(1.0, 1.5, 0.9))
	add_box(Vector3(6.0, 3.0, 0.2), Vector3(0.0, 1.5, 1.5))
	var player: PlayerController = add_player(Vector3.ZERO)
	var clipped: int = 0
	for frame: int in 240:
		# Three full turns a second, with the shoulder swapping and the sights coming up on the way.
		player.look(frame * TAU / 20.0 * 0.97, sin(frame * 0.3))
		if frame % 17 == 0:
			player.rig.shoulder = -player.rig.shoulder
		player.operator.aiming = frame / 40 % 2 == 0
		player.operator.lean = frame / 30 % 3 - 1.0
		await get_tree().process_frame
		await get_tree().process_frame
		var camera: Vector3 = player.rig.camera.global_position
		clipped += int(_touches_world(camera) or _is_blocked(player.operator.sight().origin, camera))
	expect(clipped == 0, "the camera clipped in %d of 240 frames" % clipped)


func test_shots_land_on_the_crosshair() -> void:
	add_floor()
	add_box(Vector3(10.0, 60.0, 1.0), Vector3(-10.0, 0.0, -10.5))
	add_box(Vector3(10.0, 60.0, 1.0), Vector3(10.0, 0.0, -200.5))
	var shots: Array[int] = [0]
	var x: float = 0.0
	for distance: float in [10.0, 200.0] as Array[float]:
		x = -15.0 if distance == 10.0 else 5.0
		for shoulder: float in [-1.0, 1.0] as Array[float]:
			for aiming: bool in [false, true]:
				x += 2.0
				_measure_shot(Vector3(x, 0.0, 0.0), distance, shoulder, aiming, shots)
	await wait(2.5)
	expect(shots[0] == 8, "only %d of 8 shots landed" % shots[0])


func test_aiming_slides_into_the_eye_and_back() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.3)
	var eye: Vector3 = player.operator.sight().origin
	var wide: float = player.rig.camera.fov
	expect(player.rig.camera.global_position.distance_to(eye) > 1.5, "starts too close")
	player.operator.aiming = true
	var largest_step: float = 0.0
	var last: Vector3 = player.rig.camera.global_position
	for frame: int in 60:
		await get_tree().process_frame
		largest_step = maxf(largest_step, last.distance_to(player.rig.camera.global_position))
		last = player.rig.camera.global_position
	expect(last.distance_to(eye) < 0.01, "stopped %.2f m from the eye" % last.distance_to(eye))
	expect(largest_step < 0.5, "jumped %.2f m in one frame" % largest_step)
	expect(player.rig.camera.fov < wide, "the view doesn't narrow")
	player.operator.reload()
	player.operator.weapon.rounds = 0
	player.operator.reload()
	await wait(0.5)
	expect(player.rig.camera.global_position.distance_to(eye) > 1.5, "stays at the sights during a reload")


## On its way into the eye the camera passes through the helmet. In this dark world the body is all black.
func test_the_helmet_never_blacks_out_the_view() -> void:
	if DisplayServer.get_name() == "headless":
		return  # It takes a renderer. The browsers have one.
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	player.set_process(false)
	player.operator.aiming = true
	var picture: SubViewport = SubViewport.new()
	picture.size = Vector2i(64, 36)
	picture.world_3d = get_world_3d()
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(picture)
	# Everything behind the body is magenta, whatever the weather is like in other tests.
	var camera: Camera3D = Camera3D.new()
	camera.far = 60.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.MAGENTA
	picture.add_child(camera)
	await wait(1.0)
	for step: int in 41:
		player.rig.aim = step / 40.0
		player.rig.place(player.operator, 10.0)
		camera.global_transform = player.rig.camera.global_transform
		camera.fov = player.rig.camera.fov
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = picture.get_texture().get_image()
		var covered: int = 0
		for pixel: int in 64 * 36:
			var color: Color = image.get_pixel(pixel % 64, pixel / 64)
			covered += int(color.r < 0.7 or color.b < 0.7 or color.g > 0.3)
		var share: float = covered / (64.0 * 36.0)
		expect(share < 0.7, "%d%% into the eye, the body covers %d%% of the view" % [step * 2.5, share * 100.0])


func test_going_down_shows_the_body_from_outside() -> void:
	add_floor()
	for turn: int in 8:
		_look_at_the_fallen(Vector3(turn * 5.0 - 17.5, 0.0, 0.0), turn * TAU / 8.0)
	await wait(5.0)


func _look_at_the_fallen(at: Vector3, yaw: float) -> void:
	var player: PlayerController = add_player(at)
	await wait(0.2)
	player.operator.health.take_hit(player.operator.weapon.data, Hitbox.Zone.HEAD)
	player.look(yaw, 0.0)
	await wait(2.0)
	var camera: Camera3D = player.rig.camera
	expect(camera.is_position_in_frustum(player.operator.body.middle()), "looking %.1f, the body is out of view" % yaw)
	for pitch: float in [-1.2, -0.5, 0.2, 1.2] as Array[float]:
		player.look(yaw, pitch)
		await wait(0.6)
		expect(not _touches(camera.global_position, 0.2, Body.HITBOXES), "looking %.1f, %.1f up, the camera is in the body" % [yaw, pitch])


func _measure_shot(at: Vector3, distance: float, shoulder: float, aiming: bool, shots: Array[int]) -> void:
	var player: PlayerController = add_player(at)
	player.rig.shoulder = shoulder
	player.operator.aiming = aiming
	player.look(0.0, 0.03)
	await wait(0.7)
	# Nothing moves until the shot, and then recoil lifts the view.
	var camera: Vector3 = player.rig.camera.global_position
	var forward: Vector3 = -player.rig.camera.global_basis.z
	var crosshair: Vector3 = camera + forward * ((to_global(Vector3(0.0, 0.0, -distance)).z - camera.z) / forward.z)
	player.operator.weapon.hit.connect(func(_what: Object, hit: Vector3) -> void:
		var miss: float = hit.distance_to(crosshair)
		shots[0] += 1
		expect(miss < 0.02 if distance < 50.0 else miss < 0.05, "missed the crosshair by %.3f m at %d m (shoulder %d, aiming %s)" % [
			miss, distance, shoulder, aiming]))
	var loaded: int = player.operator.weapon.rounds
	player.operator.trigger = true
	while player.operator.weapon.rounds == loaded:
		await wait(0.001)
	player.operator.trigger = false


func _touches_world(at: Vector3) -> bool:
	return _touches(at, NEAR_CORNER_M, 1)


func _touches(at: Vector3, radius: float, layers: int) -> bool:
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = radius
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at
	query.collision_mask = layers
	query.collide_with_areas = true
	return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _is_blocked(from: Vector3, to: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()
