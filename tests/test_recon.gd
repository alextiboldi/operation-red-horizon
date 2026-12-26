extends TestCase
## Stories 4.1 and 4.2: tagging with binoculars and from the drone.

const HUD: PackedScene = preload("res://ui/hud.tscn")


func test_binoculars_tag_what_they_look_at() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -120.0))
	var other: Operator = add_still_guard(Vector3(30.0, 0.0, -120.0))
	var alarm: Alarm = Alarm.new()
	alarm.position = Vector3(-30.0, 1.4, -90.0)
	add_child(alarm)
	await wait(0.3)
	_look_at(player, guard.middle())
	await wait(0.8)
	expect(not _tag(guard).is_tagged, "tags without binoculars")
	player.is_spotting = true
	await wait(0.6)
	_look_at(player, guard.middle())
	await wait(0.8)
	expect(player.rig.camera.fov < 20.0, "binoculars don't zoom in")
	expect(_tag(guard).is_tagged, "looking at a guard doesn't tag it")
	expect(not _tag(other).is_tagged, "tags someone far from the middle of the view")
	_look_at(player, alarm.global_position)
	await wait(0.8)
	expect(_tag(alarm).is_tagged, "looking at an alarm doesn't tag it")
	player.is_spotting = false

	# Through a wall, and wherever the guard goes.
	add_box(Vector3(40.0, 8.0, 0.5), Vector3(0.0, 4.0, -30.0))
	_look_at(player, guard.middle())
	await wait(0.6)
	expect(_shown_at(hud, guard).distance_to(_on_screen(player, guard)) < 30.0, "the tag isn't over the guard")
	guard.position.x = 10.0
	await wait(0.1)
	expect(_shown_at(hud, guard).distance_to(_on_screen(player, guard)) < 30.0, "the tag doesn't follow the guard")
	guard.health.take_hit(_deadly(), Hitbox.Zone.HEAD)
	await wait(0.1)
	expect(not _tag(guard).is_tagged and _shown_at(hud, guard) == Vector2.INF, "the tag outlives the guard")


## Right beside the camera, someone would be millions of pixels away, where nothing can be drawn any more.
func test_only_marks_on_the_screen_are_drawn() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var hud: Hud = _add_hud(player)
	var guard: Operator = add_still_guard(Vector3(8.0, 0.0, 0.0))
	_tag(guard).is_tagged = true
	await wait(0.2)
	var tag: Taggable = _tag(guard)
	var camera: Camera3D = player.rig.camera
	for ahead_m: float in [0.0001, 0.01, 1.0] as Array[float]:
		tag.global_position = camera.global_position + camera.global_basis.x * 5.0 - camera.global_basis.z * ahead_m
		hud.markers._process(0.0)
		expect(_shown_at(hud, guard) == Vector2.INF, "%.4f m in front of the camera, and 5 m to the side, it's drawn at %s" % [ahead_m, _shown_at(hud, guard)])


func test_walls_keep_things_from_being_tagged() -> void:
	add_floor()
	add_box(Vector3(20.0, 8.0, 0.5), Vector3(0.0, 4.0, -30.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -60.0))
	await wait(0.2)
	player.is_spotting = true
	_look_at(player, guard.middle())
	await wait(1.2)
	expect(not _tag(guard).is_tagged, "tags through a wall")


func test_the_drone_tags_from_above_and_comes_back() -> void:
	add_floor()
	add_box(Vector3(30.0, 6.0, 0.5), Vector3(0.0, 3.0, -20.0))
	var player: PlayerController = add_player(Vector3.ZERO)
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -40.0))
	await wait(0.3)
	player.fly()
	# Right away, because all tests share one screen, and the next moment another one may want it.
	expect(player.remote.is_current(), "doesn't show what the drone sees")
	await wait(0.2)
	expect(player.is_flying(), "the drone doesn't start")
	var start: Vector3 = player.operator.position
	for step: int in 40:
		player.drone.steer(Vector3(0.0, 1.0, -0.6))
		await wait(0.1)
	player.drone.steer(Vector3.ZERO)
	expect(player.drone.global_position.y > 8.0, "climbed only to %.1f m" % player.drone.global_position.y)
	expect(player.operator.position.distance_to(start) < 0.1, "the operator walks along")
	var to: Vector3 = guard.middle() - player.drone.global_position
	player.drone.look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await wait(1.0)
	expect(_tag(guard).is_tagged, "doesn't tag from above")
	player.drone.charge = 0.03
	await wait(1.0)
	expect(not player.is_flying() and not player.remote.is_current(), "keeps flying on an empty battery")


func test_the_operator_can_be_shot_while_flying() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.2)
	player.fly()
	await wait(0.5)
	var hit: WeaponData = _deadly()
	hit.damage = 20.0
	player.operator.health.take_hit(hit, Hitbox.Zone.TORSO)
	await wait(0.1)
	expect(player.operator.health.health == 80.0, "can't be hurt while flying")
	expect(not player.is_flying(), "keeps flying while being shot")


func test_the_drone_stays_in_range() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	await wait(0.2)
	player.fly()
	player.drone.global_position = player.operator.global_position + Vector3(0.0, 10.0, -Drone.KINDS[&"drone"].range_m + 5.0)
	for step: int in 30:
		player.drone.steer(Vector3.FORWARD)
		await wait(0.1)
	expect(player.drone.global_position.distance_to(player.operator.global_position) < Drone.KINDS[&"drone"].range_m + 1.0, "flew out of range")


func _add_hud(player: PlayerController) -> Hud:
	var hud: Hud = HUD.instantiate()
	hud.player = player
	add_child(hud)
	return hud


func _look_at(player: PlayerController, point: Vector3) -> void:
	for i: int in 3:
		var to: Vector3 = point - player.rig.camera.global_position
		player.look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		player.rig.place(player.operator, 0.0)


func _tag(thing: Node) -> Taggable:
	return thing.find_children("*", "Taggable", true, false)[0]


func _on_screen(player: PlayerController, guard: Operator) -> Vector2:
	return player.rig.camera.unproject_position(_tag(guard).global_position)


## Where the HUD draws the tag of this thing, or INF if it doesn't.
func _shown_at(hud: Hud, thing: Node) -> Vector2:
	return hud.markers.places.get(_tag(thing), Vector2.INF)


func _deadly() -> WeaponData:
	var data: WeaponData = WeaponData.new()
	data.damage = 1000.0
	data.penetration = 9
	return data
