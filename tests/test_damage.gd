extends TestCase
## Story 2.6: hit zones, armour, going down and getting back up.

const RIFLE: int = 0
const PISTOL: int = 1
const NO_VEST: int = 0
const LIGHT_VEST: int = 2
const HEAVY_VEST: int = 4
const HELP_SECONDS: float = 4.0


func test_light_armour_stops_pistol_rounds_but_not_rifle_rounds() -> void:
	add_floor()
	var damage: Dictionary[String, float] = {}
	var lane: float = -12.0
	for vest: int in [NO_VEST, LIGHT_VEST, HEAVY_VEST] as Array[int]:
		for weapon: int in [RIFLE, PISTOL] as Array[int]:
			lane += 4.0
			_measure_shot(lane, vest, weapon, "UpperChest", damage, "%d/%d" % [vest, weapon])
	await wait(2.0)
	expect(damage.size() == 6, "only %d of 6 shots landed" % damage.size())
	expect(damage.get("0/1", 0.0) > 0.0, "a pistol can't hurt someone without a vest")
	expect(damage.get("2/1", 1.0) == 0.0, "light armour let a pistol round through")
	expect(damage.get("2/0", 0.0) == damage.get("0/0", 1.0), "light armour weakened a rifle round")
	expect(damage.get("4/0", 1.0) == 0.0, "heavy armour let a rifle round through")


func test_where_a_bullet_lands_decides_the_damage() -> void:
	add_floor()
	var damage: Dictionary[String, float] = {}
	var lane: float = -12.0
	# How far along each bone to shoot. The top of the thigh is still the pelvis.
	var bones: Dictionary[String, float] = {"Head": 0.1, "UpperChest": 0.0, "LeftLowerLeg": 0.2, "RightUpperLeg": 0.3}
	for bone: String in bones:
		lane += 5.0
		_measure_shot(lane, HEAVY_VEST if bone != "UpperChest" else NO_VEST, RIFLE, bone, damage, bone, bones[bone])
	await wait(2.0)
	expect(damage.get("Head", 0.0) >= 100.0, "a rifle round to the head took %.0f" % damage.get("Head", 0.0))
	expect(damage.get("UpperChest", 0.0) < 100.0, "one round to the chest is enough")
	expect(damage.get("LeftLowerLeg", 0.0) > 0.0, "the vest covers the legs")
	expect(damage.get("LeftLowerLeg", 0.0) < damage.get("UpperChest", 0.0), "a leg hurts as much as the chest")
	expect(damage.get("RightUpperLeg", 0.0) == damage.get("LeftLowerLeg", 1.0), "the legs disagree")


func test_the_squad_can_take_more_than_a_guard() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -50.0))
	await wait(0.2)
	var rifle: WeaponData = load("res://weapons/rifle.tres")
	var left: Array[float] = []
	for one: Operator in [guard.get_parent(), squad.leader, squad.mates[0].operator] as Array[Operator]:
		one.health.take_hit(rifle, Hitbox.Zone.TORSO)
		left.append(one.health.health)
	expect(left[1] > left[0] + 10.0 and left[2] > left[0] + 10.0, "health left after one round: %s" % [left])


func test_the_squad_catches_its_breath() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = add_squad(Vector3.ZERO)
	var guard: Operator = add_senses(Vector3(0.0, 0.0, -20.0)).get_parent()
	await wait(0.2)
	for one: Operator in [guard, squad.leader] as Array[Operator]:
		one.health.take_damage(90.0)
	await wait(HealthComponent.BREATH_SECONDS - 1.0)
	expect(squad.leader.health.health <= 10.0, "recovers while the bullets still fly")
	await wait(1.0 + 60.0 / HealthComponent.RECOVERS_PER_SECOND)
	expect(is_equal_approx(squad.leader.health.health, 50.0), "recovers to %.0f" % squad.leader.health.health)
	expect(guard.health.health <= 10.0, "guards recover too")


func test_down_until_a_teammate_helps() -> void:
	add_floor()
	var patient: Operator = add_operator()
	await wait(0.2)
	_hurt(patient, 1000.0)
	patient.move = Vector3.FORWARD
	patient.trigger = true
	patient.aiming = true
	await wait(1.0)
	expect(patient.health.state == HealthComponent.State.DOWN, "not down")
	expect(patient.velocity.length() < 0.1 and patient.position.z > -0.5, "walks while down")
	expect(patient.weapon.rounds == patient.weapon.data.magazine_size, "shoots while down")
	expect(not patient.take_stance(Operator.Stance.STAND), "gets up alone")
	patient.move = Vector3.ZERO
	patient.trigger = false
	patient.aiming = false

	var medic: Operator = add_operator(Vector3(0.0, 0.0, 5.0))
	medic.use = true
	await wait(HELP_SECONDS + 0.5)
	expect(patient.health.state == HealthComponent.State.DOWN, "was helped from 5 m away")
	medic.position.z = 1.0
	await wait(HELP_SECONDS * 0.7)
	expect(patient.health.state == HealthComponent.State.DOWN, "was up too soon")
	medic.use = false
	await wait(0.2)
	medic.use = true
	await wait(HELP_SECONDS * 0.7)
	expect(patient.health.state == HealthComponent.State.DOWN, "letting go didn't start over")
	await wait(HELP_SECONDS * 0.4)
	expect(patient.health.state == HealthComponent.State.UP, "still down after being helped")
	expect(patient.health.health > 0.0 and patient.health.health < patient.health.maximum, "%.0f health" % patient.health.health)
	await wait(2.0)
	patient.move = Vector3.BACK
	await wait(0.5)
	expect(patient.velocity.length() > 1.0, "can't walk after getting up")


func test_help_reaches_any_part_of_a_body() -> void:
	add_floor()
	var patient: Operator = add_operator()
	await wait(0.2)
	_hurt(patient, 1000.0)
	await wait(2.5)
	var skeleton: Skeleton3D = patient.find_children("*", "Skeleton3D", true, false)[0]
	for bone: String in ["Head", "Hips", "LeftFoot"] as Array[String]:
		var lies: Vector3 = to_local(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT] as Array[Vector3]:
			var medic: Operator = add_operator(Vector3(lies.x, 0.0, lies.z) + side * 1.2)
			expect(medic.usable() == patient.body.first_aid, "can't help from 1.2 m beside the %s, which lies at %s" % [bone, lies])
			medic.queue_free()


func test_nobody_helps_so_they_die() -> void:
	add_floor()
	var operator: Operator = add_operator()
	operator.health.bleed_out_seconds = 1.0
	var guard: Operator = add_operator(Vector3(5.0, 0.0, 0.0))
	guard.health.bleed_out_seconds = 0.0
	await wait(0.1)
	_hurt(operator, 1000.0)
	_hurt(guard, 1000.0)
	expect(guard.health.state == HealthComponent.State.DEAD, "someone without a second chance didn't die at once")
	await wait(0.8)
	expect(operator.health.state == HealthComponent.State.DOWN, "died too soon")
	await wait(0.4)
	expect(operator.health.state == HealthComponent.State.DEAD, "never died")


## One operator shoots another once from 10 m, aiming at a point along a bone.
func _measure_shot(x: float, vest: int, weapon: int, bone: String, damage: Dictionary[String, float], key: String, along: float = 0.0) -> void:
	var target: Operator = add_operator(Vector3(x, 0.0, -10.0))
	target.health.armour = vest
	var shooter: Operator = add_operator(Vector3(x, 0.0, 0.0))
	shooter.equip(weapon)
	shooter.aiming = true
	shooter.aim_at = to_global(Vector3(x, 1.3, -10.0))
	shooter.weapon.hit.connect(func(what: Object, _at: Vector3) -> void:
		if what is Hitbox and (what as Hitbox).health == target.health:
			damage[key] = target.health.maximum - target.health.health)
	await wait(1.0)
	var skeleton: Skeleton3D = target.find_children("*", "Skeleton3D", true, false)[0]
	var index: int = skeleton.find_bone(bone)
	shooter.aim_at = skeleton.global_transform * skeleton.get_bone_global_pose(index) * Vector3(0.0, along, 0.0)
	await wait(0.1)
	shooter.trigger = true
	await wait(0.02)
	shooter.trigger = false


func _hurt(operator: Operator, amount: float) -> void:
	var round_data: WeaponData = WeaponData.new()
	round_data.damage = amount
	round_data.penetration = 9
	operator.health.take_hit(round_data, Hitbox.Zone.TORSO)


func test_one_help_gets_the_nearest_one_up() -> void:
	add_floor()
	var medic: Operator = add_operator()
	var near: Operator = add_operator(Vector3(-0.9, 0.0, 0.0))
	var other: Operator = add_operator(Vector3(1.3, 0.0, 0.0))
	await wait(0.2)
	_hurt(other, 1000.0)
	_hurt(near, 1000.0)
	await wait(2.5)
	near.health.bleed_out_left = 1.0
	medic.use = true
	await wait(HELP_SECONDS + 0.3)
	expect(near.health.state == HealthComponent.State.UP, "the nearest one didn't get up, or bled out while being helped")
	expect(other.health.state == HealthComponent.State.DOWN, "one help got both up")


func test_nobody_helps_through_a_wall() -> void:
	add_floor()
	add_box(Vector3(4.0, 3.0, 0.2), Vector3(0.0, 1.5, -0.6))
	var patient: Operator = add_operator(Vector3(0.0, 0.0, -1.1))
	patient.aim_at = to_global(Vector3(0.0, 1.5, 100.0))
	var medic: Operator = add_operator(Vector3(0.0, 0.0, 0.0))
	await wait(0.4)
	_hurt(patient, 1000.0)
	await wait(2.5)
	expect(patient.health.state == HealthComponent.State.DOWN, "isn't down")
	expect(medic.global_position.distance_to(patient.body.middle()) < Operator.REACH_M, "the wall doesn't matter from %.1f m" % medic.global_position.distance_to(patient.body.middle()))
	for step: int in 12:
		medic.position.x = -1.5 + step * 0.25
		expect(medic.usable() == null, "helps through a wall")


func test_legs_behind_a_wall_cant_be_hit() -> void:
	add_floor()
	add_box(Vector3(6.0, 3.0, 0.2), Vector3(0.0, 1.5, 0.45))
	var cornered: Operator = add_operator()
	var free: Operator = add_operator(Vector3(10.0, 0.0, 0.0))
	for operator: Operator in [cornered, free] as Array[Operator]:
		operator.take_stance(Operator.Stance.PRONE)
	await wait(1.5)
	var poking_out: int = 0
	for hitbox: Hitbox in cornered.body.hitboxes():
		if to_local(hitbox.global_position).z > 0.55:
			poking_out += int(hitbox.collision_layer != 0)
	expect(poking_out == 0, "%d parts can be hit behind the wall" % poking_out)
	expect(free.body.hitboxes().all(func(hitbox: Hitbox) -> bool: return hitbox.collision_layer != 0), "lying in the open protects")
	cornered.take_stance(Operator.Stance.STAND)
	await wait(1.0)
	expect(cornered.body.hitboxes().all(func(hitbox: Hitbox) -> bool: return hitbox.collision_layer != 0), "standing up again keeps it protected")


func test_the_dead_cost_nothing() -> void:
	add_floor()
	var operator: Operator = add_operator()
	operator.health.bleed_out_seconds = 0.0
	await wait(0.2)
	_hurt(operator, 1000.0)
	await wait(1.0)
	expect(operator.can_process(), "freezes before it has fallen")
	await wait(Operator.REST_AFTER_SECONDS)
	expect(not operator.can_process() and not operator.body.can_process(), "still being worked on")
	expect(not operator.is_in_group(operator.side), "still counts as one of its side")
