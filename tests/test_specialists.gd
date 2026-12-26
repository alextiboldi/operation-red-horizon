extends TestCase
## Milestone 14: Vega, Kite and Ash, what they carry, and what each of them is better at.

## One pixel of a full HD screen covers this much of somebody 30 m away.
const PIXEL_M: float = 0.029
## What the squad's lamps are painted with, in tools/blender/people.py.
const LAMP: Color = Color(0.5, 0.95, 1.0)


func test_everyone_brings_their_own_things() -> void:
	add_floor()
	var weapons: Dictionary[String, Array] = {}
	var packs: Dictionary[String, Array] = {}
	for one: Operator in add_squad(Vector3.ZERO).everyone():
		weapons[one.call_sign] = one.weapons.map(func(weapon: WeaponComponent) -> String: return weapon.data.title)
		packs[one.call_sign] = [one.drone.is_along, one.drone.spares, one.charges]
	expect(weapons == ({"Lead": ["Rifle, suppressed", "Pistol"], "Ash": ["Machine gun", "Pistol, suppressed"], "Kite": ["SMG, suppressed", "Pistol"],
			"Vega": ["Sniper rifle, suppressed", "Pistol"]} as Dictionary[String, Array]), "they carry %s" % weapons)
	expect(packs == ({"Lead": [true, 1, 0], "Ash": [false, 0, 0], "Kite": [true, 2, 2], "Vega": [false, 0, 0]} as Dictionary[String, Array]),
			"their drones, batteries and charges are %s" % packs)


func test_vega_sees_twice_as_far_as_the_others() -> void:
	add_floor()
	var squad: Squad = add_squad(Vector3.ZERO)
	squad.process_mode = Node.PROCESS_MODE_DISABLED
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -70.0))
	var furthest: Dictionary[String, int] = {}
	for distance: int in range(75, 240, 10):
		guard.global_position = to_global(Vector3(0.0, 0.0, -distance))
		await wait(0.05)
		for mind: SquadMate in squad.minds:
			mind.operator.aim_at = guard.middle()
			if mind.sees(guard):
				furthest[mind.operator.call_sign] = distance
	expect(furthest == ({"Lead": 95, "Ash": 95, "Kite": 95, "Vega": 195} as Dictionary[String, int]), "they see up to %s m" % furthest)


## Everyone else is closer and has nothing to do, but for them it's too far.
func test_vega_takes_the_shot_that_nobody_else_can() -> void:
	add_ground(Vector2(24.0, 420.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 90.0))
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -80.0))
	await wait(0.3)
	squad.sync.mark(guard)
	await until(squad.sync.is_ready, 12.0)
	expect(squad.sync.is_ready() and squad.sync.shots[0].mate.operator.call_sign == "Vega", "nobody takes a guard 170 m away: %s" % squad.sync.describe())
	squad.give(Squad.Order.SYNC_SHOT)
	await wait(1.0)
	expect(guard.health.state != HealthComponent.State.UP, "Vega misses from there")


func test_nobody_flies_a_drone_they_dont_have() -> void:
	add_floor()
	var squad: Squad = add_squad(Vector3.ZERO)
	var vega: Operator = squad.minds[3].operator
	expect(not vega.drone.fly() and vega.drone.state == Drone.State.PACKED and not vega.drone.takes_battery(), "Vega flies a drone")


func test_what_somebody_carries_survives_as_words() -> void:
	for who: Specialist in Specialist.ALL:
		var again: Loadout = Loadout.from_words(who.usual)
		expect(again != null and again.words() == who.usual, "%s's things are %s, and come back as %s" % [who.call_sign, who.usual, again.words() if again else PackedStringArray()])
	for nonsense: Array in [[], ["rifle"], ["pistol", "pistol"], ["rifle", "rifle"], ["bazooka", "pistol"], ["", ""], ["rifle", "pistol", "drone"], ["rifle", "pistol", "drone 2"],
			["rifle", "pistol", "elephant 1"], ["rifle", "pistol", "charge -1"], ["rifle", "pistol", "charge 0"], ["rifle", "pistol", "charge x"], ["rifle", "pistol", "charge 1", "charge 1"]]:
		expect(Loadout.from_words(PackedStringArray(nonsense)) == null, "%s makes sense" % [nonsense])


## Story 14.2: whatever someone carries, they use it for what it's good at.
func test_a_shotgun_is_only_for_up_close() -> void:
	add_ground(Vector2(40.0, 180.0))
	var vega: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 3, ["shotgun", "pistol"])
	var fired: Dictionary[String, int] = _count_rounds(vega.operator)
	var far: Operator = add_still_guard(Vector3(0.0, 0.0, 0.0))
	far.health.maximum = 100000.0
	far.health.health = 100000.0
	vega.squad.give(Squad.Order.OPEN_FIRE)
	await wait(6.0)
	expect(fired["Shotgun"] == 0 and fired["Pistol"] > 3, "at 60 m, Vega fires %s" % fired)
	var close: Operator = add_still_guard(vega.operator.position + Vector3(4.0, 0.0, 49.0))
	await until(func() -> bool: return close.health.state != HealthComponent.State.UP, 8.0)
	expect(close.health.state != HealthComponent.State.UP and fired["Shotgun"] in range(1, 7), "at 11 m, Vega fires %s, and the guard has %.0f left" % [fired, close.health.health])


## A quick finger is down in every second tick, and somebody who thinks in just those would never get to change weapons.
func test_a_burst_doesnt_keep_the_wrong_weapon_in_their_hands() -> void:
	add_ground(Vector2(40.0, 180.0))
	var vega: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 3, ["shotgun", "pistol"])
	var far: Operator = add_still_guard(Vector3(0.0, 0.0, 0.0))
	far.health.damage_share = 0.0
	vega.squad.give(Squad.Order.OPEN_FIRE)
	await until(func() -> bool: return vega.operator.trigger, 8.0)
	vega.gunner._burst_left = 4.0
	vega._turn = posmod(-Engine.get_physics_frames() - 1, SquadMate.EVERY_TICKS)
	var close: Operator = add_still_guard(vega.operator.position + Vector3(4.0, 0.0, 49.0))
	close.health.damage_share = 0.0
	await until(func() -> bool: return vega.operator.weapon == vega.operator.weapons[0], 2.0)
	expect(vega.operator.weapon == vega.operator.weapons[0], "2 s after somebody turned up at 11 m, Vega still holds the %s, target %s" % [vega.operator.weapon.data.title, "close" if vega.gunner.target == close else "far"])
	var rounds: int = vega.operator.weapon.rounds
	close.health.take_damage(INF)
	far.health.take_damage(INF)
	await wait(1.0)
	expect(vega.operator.weapon.rounds >= rounds - 1, "nobody is left, and Vega fires on")


func test_a_scope_is_for_single_shots_from_far_away() -> void:
	add_ground(Vector2(40.0, 200.0))
	var ash: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 1, ["sniper suppressor", "pistol"])
	var fired: Dictionary[String, int] = _count_rounds(ash.operator)
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -30.0))
	ash.squad.give(Squad.Order.OPEN_FIRE)
	await until(func() -> bool: return guard.health.state != HealthComponent.State.UP, 15.0)
	expect(guard.health.state != HealthComponent.State.UP and fired.values().max() <= 5, "at 90 m, Ash fires %s, and the guard has %.0f left" % [fired, guard.health.health])


## Whoever is trained pulls the trigger again as soon as the next round is ready. With a pause after every second one, this
## rifle was slower than an ordinary one at any distance.
func test_a_marksman_rifle_fires_round_after_round() -> void:
	add_ground(Vector2(40.0, 200.0))
	var vega: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 3, ["marksman suppressor", "pistol"])
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -30.0))
	guard.health.damage_share = 0.0
	var ticks: Array[int] = []
	vega.operator.weapon.fired.connect(func(_kick: Vector2) -> void: ticks.append(Engine.get_physics_frames()))
	vega.squad.give(Squad.Order.OPEN_FIRE)
	await wait(9.0)
	var series: int = 1
	var longest: int = 1
	for i: int in range(1, ticks.size()):
		series = series + 1 if ticks[i] - ticks[i - 1] <= 18 else 1
		longest = maxi(longest, series)
	expect(longest >= 5, "%d in a row at most, at ticks %s" % [longest, ticks])


func test_a_machine_gun_fires_longer_bursts() -> void:
	add_ground(Vector2(40.0, 160.0))
	var ash: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 40.0)), 1, ["heavy", "pistol"])
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, 0.0))
	guard.health.maximum = 1000000.0
	guard.health.health = 1000000.0
	ash.squad.give(Squad.Order.OPEN_FIRE)
	var longest: Dictionary[String, int] = {}
	for weapon: String in ["rifle", "heavy"] as Array[String]:
		ash.operator.carry(Loadout.from_words([weapon, "pistol"]))
		var burst: Array[int] = [0, 0]
		ash.operator.weapon.fired.connect(func(_kick: Vector2) -> void:
			burst[0] = burst[0] + 1 if Engine.get_physics_frames() - burst[1] < 12 else 1
			burst[1] = Engine.get_physics_frames()
			longest[weapon] = maxi(longest.get(weapon, 0), burst[0]))
		await wait(9.0)
	expect(longest.get("heavy", 0) > 14 and longest.get("rifle", 99) < 10, "the longest bursts have %s rounds" % longest)


## Otherwise Ash's gun would be loud and heavy, and worse than a rifle.
func test_a_long_burst_stays_on_its_target() -> void:
	add_ground(Vector2(40.0, 180.0))
	var ash: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 1, ["heavy", "pistol"])
	# Only the recoil can make them miss.
	ash.gunner.first_error = 0.0
	ash.gunner.settled_error = 0.0
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -20.0))
	guard.health.damage_share = 0.0
	var rounds: Array[int] = [0, 0]
	ash.operator.weapon.fired.connect(func(_kick: Vector2) -> void: rounds[0] += 1)
	ash.operator.weapon.hit.connect(func(what: Object, _at: Vector3) -> void: rounds[1] += int(what is Hitbox))
	ash.squad.give(Squad.Order.OPEN_FIRE)
	await wait(8.0)
	expect(rounds[0] > 40 and rounds[1] > rounds[0] * 0.9, "at 80 m, %d of %d rounds hit" % [rounds[1], rounds[0]])


## Slow, but nobody has to be hit twice. It never goes further astray than a sniper puts up with, either.
func test_through_a_scope_every_round_is_for_the_head() -> void:
	add_ground(Vector2(40.0, 180.0))
	var vega: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 3, ["sniper suppressor", "pistol"])
	vega.gunner.first_error = 5.0
	vega.gunner.settled_error = 0.0
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -20.0))
	guard.health.damage_share = 0.0
	var astray: Array[float] = []
	vega.operator.weapon.fired.connect(func(_kick: Vector2) -> void:
		var eye: Vector3 = vega.operator.sight().origin
		var head: Vector3 = guard.body.head()
		astray.append(snappedf((vega.operator.aim_at - eye).angle_to(head - eye) * eye.distance_to(head), 0.01))
		# Whoever comes next is somebody new.
		vega.gunner.settled_seconds = 0.0)
	vega.squad.give(Squad.Order.OPEN_FIRE)
	await wait(40.0)
	expect(astray.size() > 5 and astray.max() < Gunner.SURE_M + 0.03, "at 80 m, the rounds pass the head by %s m" % [astray])


func test_a_loud_weapon_stays_out_of_a_sync_shot() -> void:
	add_ground(Vector2(60.0, 140.0))
	var ash: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 30.0)), 1, ["heavy", "pistol suppressor"])
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, -90.0))
	var witness: EnemyAI = add_guard(Vector3(6.0, 0.0, -44.0), Vector3(6.0, 0.0, -120.0))
	await wait(0.5)
	var sync: SyncShotManager = ash.squad.sync
	sync.mark(guard.get_parent())
	await until(sync.is_ready, 40.0)
	var away: float = ash.operator.global_position.distance_to(guard.global_position())
	expect(sync.is_ready() and ash.operator.weapon.data.is_suppressed and away < 26.0, "%s, with a %s, %.0f m away" % [sync.describe(), ash.operator.weapon.data.title, away])
	ash.squad.give(Squad.Order.SYNC_SHOT)
	await wait(2.0)
	expect(not guard.is_standing() and witness.state == EnemyAI.State.PATROL, "the guard still stands, or the other one is %s" % EnemyAI.State.find_key(witness.state))
	expect(ash.operator.weapon.data.title == "Machine gun", "Ash still holds the %s" % ash.operator.weapon.data.title)


## Vega can be 200 m away from everyone else.
func test_somebody_far_from_the_leader_shoots_back() -> void:
	add_ground(Vector2(60.0, 340.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 150.0))
	var vega: SquadMate = _alone(squad, 3, ["sniper suppressor", "pistol"])
	vega.operator.put_at(to_global(Vector3(0.0, 0.0, -40.0)), to_global(Vector3(0.0, 0.0, -100.0)))
	await wait(0.2)
	squad.give(Squad.Order.STAY, Vector3.INF, vega)
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -100.0), Vector3(0.0, 0.0, -40.0))
	# Who's the better shot doesn't matter here.
	vega.operator.health.damage_share = 0.0
	await until(func() -> bool: return not guard.is_standing(), 30.0)
	expect(not guard.is_standing(), "Vega is %s while a guard shoots at them, 190 m from the leader" % vega.doing())


func test_nobody_promises_a_shot_they_dont_have() -> void:
	add_ground(Vector2(60.0, 180.0))
	var ash: SquadMate = _alone(add_squad(Vector3(0.0, 0.0, 60.0)), 1, ["heavy", "pistol suppressor"])
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -30.0))
	await wait(0.3)
	await _expect_no_shot(ash, guard, "90 m away with a pistol")
	guard.position.z = 45.0
	guard.health.health = 150.0
	await _expect_no_shot(ash, guard, "at someone who survives it")
	guard.health.health = 100.0
	ash.operator.carry(Loadout.from_words(["heavy", "pistol"]))
	await _expect_no_shot(ash, guard, "with nothing quiet")


func _expect_no_shot(mate: SquadMate, guard: Operator, how: String) -> void:
	mate.squad.sync.mark(guard)
	await wait(2.5)
	expect(mate.squad.sync.describe() == "No shot, 1", "%s, it's \"%s\"" % [how, mate.squad.sync.describe()])
	mate.squad.sync.clear()


## Story 14.7: by their outline during the day, and by their lamps at night. From behind and from the side, because from the
## front it's the same as from behind.
func test_nobody_looks_like_somebody_else() -> void:
	add_floor()
	var everyone: Array[Operator] = add_squad(Vector3.ZERO).everyone()
	for from: String in ["behind", "the side"] as Array[String]:
		var turn: float = 0.0 if from == "behind" else PI / 2.0
		for i: int in everyone.size():
			for k: int in i:
				var both: String = "%s and %s from %s" % [everyone[k].call_sign, everyone[i].call_sign, from]
				var outline: int = _differences(_pixels(everyone[k], turn), _pixels(everyone[i], turn))
				expect(outline > 60, "%s: the outline differs in %d pixels" % [both, outline])
				var lamps: int = _differences(_pixels(everyone[k], turn, true), _pixels(everyone[i], turn, true))
				expect(lamps > 10, "%s: their lamps differ in %d pixels" % [both, lamps])


## The pixels that somebody covers with their arms out, or only their lamps.
func _pixels(one: Operator, turn: float, only_lamps: bool = false) -> Dictionary[Vector2i, bool]:
	var found: Dictionary[Vector2i, bool] = {}
	var skeleton: Skeleton3D = one.body.find_children("*", "Skeleton3D", true, false)[0]
	var upright: Transform3D = Transform3D(Basis(Vector3.UP, turn)) * one.body.global_transform.affine_inverse() * skeleton.global_transform
	for figure: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", false, false):
		var bone: int = skeleton.find_bone(figure.skin.get_bind_name(0))
		var parts: Array = figure.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = upright * skeleton.get_bone_global_rest(bone) * figure.skin.get_bind_pose(0) * (parts[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var colours: PackedColorArray = parts[Mesh.ARRAY_COLOR]
		var corners: PackedInt32Array = parts[Mesh.ARRAY_INDEX]
		for i: int in range(0, corners.size(), 3):
			var paint: Color = colours[corners[i]]
			if only_lamps and absf(paint.r - LAMP.r) + absf(paint.g - LAMP.g) + absf(paint.b - LAMP.b) > 0.02:
				continue
			var flat: Array[Vector2] = []
			for k: int in 3:
				flat.append(Vector2(points[corners[i + k]].x, points[corners[i + k]].y) / PIXEL_M)
				# Whatever is thinner than a pixel has no middle of one inside.
				found[Vector2i(flat[k].floor())] = true
			var from: Vector2i = flat[0].min(flat[1]).min(flat[2]).floor()
			var to: Vector2i = flat[0].max(flat[1]).max(flat[2]).floor()
			for x: int in range(from.x, to.x + 1):
				for y: int in range(from.y, to.y + 1):
					if Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), flat[0], flat[1], flat[2]):
						found[Vector2i(x, y)] = true
	return found


func _differences(some: Dictionary[Vector2i, bool], others: Dictionary[Vector2i, bool]) -> int:
	return some.keys().filter(func(at: Vector2i) -> bool: return at not in others).size() + others.keys().filter(func(at: Vector2i) -> bool: return at not in some).size()


## Only this one of the squad does anything, and carries that.
func _alone(squad: Squad, index: int, words: Array) -> SquadMate:
	for other: SquadMate in squad.mates:
		if other != squad.minds[index]:
			other.is_resting = true
			other.operator.position.x = 15.0
	squad.leader.position.x = -15.0
	squad.minds[index].gunner.luck.seed = 1
	squad.minds[index].operator.carry(Loadout.from_words(PackedStringArray(words)))
	return squad.minds[index]


## How many rounds each of their weapons has fired by now.
func _count_rounds(one: Operator) -> Dictionary[String, int]:
	var fired: Dictionary[String, int] = {}
	for weapon: WeaponComponent in one.weapons:
		fired[weapon.data.title] = 0
		weapon.fired.connect(func(_kick: Vector2) -> void: fired[weapon.data.title] += 1)
	return fired
