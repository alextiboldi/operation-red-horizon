extends TestCase
## Story 2.5: bullets travel and drop, and weapons fire the way their data says.

const RIFLE: WeaponData = preload("res://weapons/rifle.tres")
const PISTOL: WeaponData = preload("res://weapons/pistol.tres")
const BULLET: PackedScene = preload("res://weapons/bullet.tscn")


func test_bullets_drop_as_physics_says_at_300_m() -> void:
	add_box(Vector3(4.0, 40.0, 1.0), Vector3(0.0, 20.0, -300.5))
	for data: WeaponData in [RIFLE, PISTOL] as Array[WeaponData]:
		var bullet: Bullet = _shoot(data, Vector3(0.0, 30.0, 0.0), Vector3.FORWARD)
		var at: Vector3 = to_local((await bullet.hit)[1])
		var expected: float = 9.8 * 300.0 * 300.0 / (2.0 * data.muzzle_velocity * data.muzzle_velocity)
		expect(absf(at.z + 300.0) < 0.01, "%s hit at %.2f m" % [data.title, -at.z])
		expect(absf(30.0 - at.y - expected) < 0.01, "%s dropped %.3f m instead of %.3f m" % [data.title, 30.0 - at.y, expected])


## Walls 1 cm thick at every distance that could trip up a bullet that jumps 15 m a tick: just before,
## exactly at and just after the end of a jump.
func test_no_bullet_skips_a_thin_wall() -> void:
	var step: float = RIFLE.muzzle_velocity / Engine.physics_ticks_per_second
	var walls: Array[StaticBody3D] = []
	var stopped_by: Dictionary[int, Object] = {}
	for jump: int in 4:
		for offset: float in [-0.02, -0.01, -0.005, -0.0001, 0.0, 0.0001, 0.005, 0.01, step / 2.0] as Array[float]:
			var index: int = walls.size()
			var x: float = index * 0.5 - 9.0
			var distance: float = step * (jump + 1) + offset
			walls.append(add_box(Vector3(0.4, 4.0, 0.01), Vector3(x, 5.0, -distance - 0.005)))
			var bullet: Bullet = _shoot(RIFLE, Vector3(x, 5.0, 0.0), Vector3.FORWARD)
			bullet.hit.connect(func(what: Object, _at: Vector3) -> void: stopped_by[index] = what)
	add_box(Vector3(40.0, 40.0, 1.0), Vector3(0.0, 5.0, -100.0))
	await wait(0.3)
	expect(stopped_by.size() == walls.size(), "only %d of %d bullets hit anything" % [stopped_by.size(), walls.size()])
	for i: int in walls.size():
		expect(stopped_by.get(i) == walls[i], "a bullet skipped the wall at %.4f m" % -walls[i].position.z)


func test_automatic_fire_keeps_the_rate_until_the_magazine_is_empty() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var shots: Array[int] = [0]
	operator.weapon.fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	operator.aiming = true
	await wait(0.5)
	operator.trigger = true
	await wait(2.0)
	expect(absf(shots[0] - RIFLE.fire_rate / 30.0) <= 1.0, "fired %d rounds in 2 s" % shots[0])
	await wait(1.5)
	expect(shots[0] == RIFLE.magazine_size, "fired %d rounds from a %d-round magazine" % [shots[0], RIFLE.magazine_size])

	var spare: int = operator.weapon.spare_rounds
	operator.reload()
	await wait(RIFLE.reload_seconds * 0.8)
	expect(shots[0] == RIFLE.magazine_size, "fired during the reload")
	expect(operator.weapon.rounds == 0, "reloaded too early")
	operator.trigger = false
	await wait(RIFLE.reload_seconds * 0.4)
	expect(operator.weapon.rounds == RIFLE.magazine_size, "has %d rounds after reloading" % operator.weapon.rounds)
	expect(operator.weapon.spare_rounds == spare - RIFLE.magazine_size, "has %d spare rounds" % operator.weapon.spare_rounds)


func test_the_pistol_fires_once_per_pull() -> void:
	add_floor()
	var operator: Operator = add_operator()
	operator.equip(1)
	var shots: Array[int] = [0]
	operator.weapon.fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	operator.aiming = true
	await wait(1.0)
	for pull: int in 3:
		operator.trigger = true
		await wait(0.4)
		operator.trigger = false
		await wait(0.1)
	expect(shots[0] == 3, "3 pulls fired %d rounds" % shots[0])
	expect(operator.weapon.rounds == PISTOL.magazine_size - 3, "%d rounds left" % operator.weapon.rounds)
	operator.equip(0)
	expect(operator.weapon.rounds == RIFLE.magazine_size, "the pistol used up the rifle's rounds")


func test_recoil_follows_the_curve_of_the_burst() -> void:
	add_floor()
	var operator: Operator = add_operator()
	var kicks: Array[float] = []
	operator.weapon.fired.connect(func(kick: Vector2) -> void: kicks.append(kick.y))
	operator.aiming = true
	await wait(0.5)
	operator.trigger = true
	await wait(1.0)
	operator.trigger = false
	await wait(1.0)
	operator.trigger = true
	await wait(0.05)
	operator.trigger = false
	expect(kicks.size() > 8 and kicks[0] > 0.0, "no recoil: %s" % [kicks])
	for i: int in kicks.size() - 1:
		expect(absf(kicks[i] - RIFLE.recoil_curve.sample(i)) < 0.001, "shot %d kicked %.2f" % [i, kicks[i]])
	expect(is_equal_approx(kicks[-1], kicks[0]), "the burst never ended: %.2f after a pause" % kicks[-1])


func test_a_heavier_weapon_takes_longer_to_raise() -> void:
	add_floor()
	var ticks: Array[int] = []
	for index: int in 2:
		var operator: Operator = add_operator(Vector3(index * 3.0, 0.0, 0.0))
		operator.equip(index)
		await wait(0.1)
		operator.trigger = true
		var full: int = operator.weapon.rounds
		var waited: int = 0
		while operator.weapon.rounds == full and waited < 120:
			await wait(0.001)
			waited += 1
		operator.trigger = false
		ticks.append(waited)
	expect(RIFLE.weight_kg > PISTOL.weight_kg, "the rifle isn't the heavier one")
	expect(ticks[0] > ticks[1] and ticks[0] < 30, "the rifle took %d ticks and the pistol %d" % ticks)


func test_the_weapon_stays_down_with_no_room_for_the_barrel() -> void:
	add_floor()
	add_box(Vector3(4.0, 3.0, 0.1), Vector3(0.0, 1.5, -0.4))
	var operator: Operator = add_operator()
	operator.aiming = true
	operator.trigger = true
	await wait(1.0)
	expect(operator.weapon.rounds == RIFLE.magazine_size, "fired through a wall")
	expect(operator.raised == 0.0 and not operator.is_at_the_sights(), "holds the weapon up through a wall")
	operator.move = Vector3.BACK
	await wait(1.0)
	expect(operator.weapon.rounds < RIFLE.magazine_size, "doesn't raise it again further back")


func _shoot(data: WeaponData, from: Vector3, direction: Vector3) -> Bullet:
	var bullet: Bullet = BULLET.instantiate()
	add_child(bullet)
	bullet.launch(data, to_global(from), direction)
	return bullet


func test_shots_hit_someone_at_arms_length() -> void:
	add_floor()
	var lane: float = -10.0
	for weapon: int in 2:
		for distance: float in [0.6, 0.8, 1.0, 1.5] as Array[float]:
			lane += 2.5
			var target: Operator = add_operator(Vector3(lane, 0.0, -distance))
			var shooter: Operator = add_operator(Vector3(lane, 0.0, 0.0))
			shooter.equip(weapon)
			shooter.aiming = true
			shooter.aim_at = to_global(Vector3(lane, 1.35, -distance))
			_shoot_up_close(shooter, target, distance)
	await wait(1.5)


func _shoot_up_close(shooter: Operator, target: Operator, distance: float) -> void:
	await wait(0.6)
	shooter.trigger = true
	await wait(0.1)
	shooter.trigger = false
	await wait(0.3)
	expect(target.health.health < 100.0, "%s misses someone %.1f m away" % [shooter.weapon.data.title, distance])


func test_a_quick_click_fires_once_the_weapon_is_up() -> void:
	add_floor()
	var operator: Operator = add_operator()
	await wait(0.3)
	expect(operator.raised == 0.0, "starts with the weapon up")
	operator.trigger = true
	await wait(0.05)
	operator.trigger = false
	await wait(1.0)
	expect(operator.weapon.rounds == 29, "a quick click fired %d rounds" % (30 - operator.weapon.rounds))


func test_a_pistol_fires_once_per_pull_even_around_a_reload() -> void:
	add_floor()
	var operator: Operator = add_operator()
	operator.equip(1)
	operator.aiming = true
	await wait(0.5)
	operator.trigger = true
	await wait(0.2)
	operator.reload()
	await wait(operator.weapon.data.reload_seconds + 0.5)
	expect(operator.weapon.rounds == 15, "fired again after the reload, on the same pull")


func test_hands_that_get_busy_drop_the_reload() -> void:
	add_floor()
	var medic: Operator = add_operator()
	var patient: Operator = add_operator(Vector3(1.0, 0.0, 0.0))
	await wait(0.2)
	medic.weapon.rounds = 0
	medic.reload()
	patient.weapon.rounds = 0
	patient.reload()
	patient.health.take_hit(_heavy_round(), Hitbox.Zone.TORSO)
	medic.use = true
	medic.lean = 1.0
	await wait(3.0)
	expect(medic.used_seconds > 2.0, "isn't helping")
	expect(medic.weapon.rounds == 0, "reloads while helping")
	expect(medic.leaned == 0.0, "leans while helping")
	expect(patient.weapon.rounds == 0, "reloads while down")
	patient.equip(1)
	expect(patient.weapon.data.title == "Rifle", "switches weapons while down")


func _heavy_round() -> WeaponData:
	var data: WeaponData = WeaponData.new()
	data.damage = 1000.0
	data.penetration = 9
	return data
