extends TestCase
## Story 6.1: a place to try weapons out, where every part's effect can be measured.


func test_a_plate_falls_when_its_hit_and_gets_up_again() -> void:
	add_floor()
	var plate: Plate = Plate.new()
	plate.position = Vector3(0.0, 0.0, -20.0)
	add_child(plate)
	var shooter: Operator = add_operator()
	await wait(0.2)
	shooter.aim_at = plate.middle()
	await _shoot(shooter)
	expect(plate.is_down, "a hit doesn't knock it over")
	await _shoot(shooter)
	await wait(Plate.LIES_SECONDS + 0.4)
	expect(not plate.is_down, "it stays down")


## Also what the mortar does there.
func test_a_blast_knocks_plates_over() -> void:
	add_floor()
	var plate: Plate = Plate.new()
	plate.position = Vector3(0.0, 0.0, -10.0)
	add_child(plate)
	var bystander: Operator = add_operator(Vector3(2.0, 0.0, -12.0))
	await wait(0.2)
	Explosion.set_off(self, to_global(Vector3(0.0, 0.3, -11.0)), Mortar.RADIUS_M, Mortar.DAMAGE)
	await wait(0.1)
	expect(plate.is_down and bystander.health.health < 100.0, "the blast stops at the plate")


func test_the_range_measures_a_weapon_and_never_runs_dry() -> void:
	var stage: Stage = Stage.new()
	add_child(stage)
	stage.prepare(&"range")
	if not stage.is_prepared:
		await stage.prepared
	stage.deploy(Arrival.Kind.FOOT)
	await wait(0.5)
	expect(stage.mission == null, "there's a mission")
	var leader: Operator = stage.squad.leader
	leader.health.take_damage(1000.0)
	expect(leader.health.state == HealthComponent.State.UP, "someone gets hurt where people only practise")
	var plates: Array[Node] = stage.level.find_children("*", "Plate", true, false)
	expect(plates.size() >= 5, "only %d plates" % plates.size())
	# In the headless test nothing gets drawn, but the display works all the same.
	var player: PlayerController = add_player_for(stage.squad)
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = player
	hud.stage = stage
	add_child(hud)
	player.set_process(false)
	var display: RangePanel = hud.find_children("*", "RangePanel", true, false)[0]
	for stance: Operator.Stance in [Operator.Stance.STAND, Operator.Stance.PRONE] as Array[Operator.Stance]:
		leader.take_stance(stance)
		await wait(1.0)
		for plate: Plate in plates as Array[Plate]:
			var away: float = plate.global_position.distance_to(leader.global_position)
			expect(absf(away - plate.distance_m) < 3.0, "the plate that says %d m is %.1f m away" % [plate.distance_m, away])
			leader.aim_at = plate.middle()
			await _shoot(leader)
			await wait(0.35)
			expect(plate.is_down, "%s, nobody can hit the plate at %d m" % [Operator.Stance.find_key(stance), plate.distance_m])
			expect(display.shows("Last hit").begins_with(str(roundi(away))), "a hit at %.0f m shows as %s" % [away, display.shows("Last hit")])
		await wait(Plate.LIES_SECONDS + 0.5)
	expect(leader.weapon.spare_rounds == leader.weapon.data.magazine_size * leader.weapon.data.spare_magazines, "%d rounds left" % leader.weapon.spare_rounds)
	expect(display.shows("Velocity") == "%d m/s" % roundi(leader.weapon.data.muzzle_velocity), "shows a velocity of %s" % display.shows("Velocity"))
	leader.rearm([Gunsmith.build(&"rifle", [&"barrel_short"] as Array[StringName])] as Array[WeaponData])
	await wait(1.0)
	expect(display.shows("Velocity") == RangePanel.UNKNOWN, "still shows the old weapon's velocity: %s" % display.shows("Velocity"))
	leader.aim_at = (plates[0] as Plate).middle()
	await _shoot(leader)
	expect(display.shows("Velocity") == "765 m/s" and display.change("Velocity") == "-15%", "a short barrel shows as %s, %s" % [display.shows("Velocity"), display.change("Velocity")])
	hud.queue_free()


## Story 16.1. Somebody fires whenever the sights are on the guard, and brings them back to the chest as fast as a hand can.
## How long it takes until a guard would be down depends on the weapon, and on how far away they are.
## Batteries, charges and grenades work as they do in a mission, and there are always more.
func test_everything_in_the_pack_can_be_tried_out() -> void:
	var stage: Stage = Stage.new()
	add_child(stage)
	stage.prepare(&"range")
	if not stage.is_prepared:
		await stage.prepared
	stage.deploy(Arrival.Kind.FOOT)
	await wait(0.5)
	var one: Operator = stage.squad.leader
	var pack: Loadout = Loadout.from_words(["rifle launcher", "pistol", "drone 1", "battery 1", "charge 1", "smoke 1"])
	one.carry(pack)
	one.drone.charge = 0.0
	one.changes_battery = true
	await wait(one.drone.hatch.seconds + 0.5)
	one.changes_battery = false
	expect(one.drone.charge == 1.0 and one.drone.spares == 1, "the battery is at %.2f, with %d more" % [one.drone.charge, one.drone.spares])
	one.lays = true
	await wait(Operator.LAYS_SECONDS + 0.5)
	one.lays = false
	expect(stage.squad.laid.size() == 1 and one.charges == 1, "%d charges on the ground, and %d in the pack" % [stage.squad.laid.size(), one.charges])
	stage.squad.set_off(one)
	await wait(0.5)
	expect(stage.squad.laid.is_empty() and one.health.health == one.health.maximum, "somebody gets hurt")
	for kind: StringName in [&"smoke", Grenade.LAUNCHED] as Array[StringName]:
		var before: int = one.pack[kind]
		one.let_go(kind, one.sight().origin, Vector3(0.0, 3.0, -8.0))
		expect(before > 0 and one.pack[kind] == before, "%d of %d are left of %s" % [one.pack[kind], before, kind])
	# Whoever picks another drone gets one that flies.
	one.drone.charge = 0.0
	one.carry(pack)
	expect(one.drone.charge == 1.0, "a new drone comes with an empty battery")


func test_the_marksman_rifle_is_the_best_choice_far_away() -> void:
	add_box(Vector3(400.0, 1.0, 420.0), Vector3(0.0, -0.5, 0.0))
	var weapons: Array[StringName] = Gunsmith.WEAPONS.keys().filter(func(id: StringName) -> bool: return id in Stock.PRICES)
	var seconds: Dictionary[String, float] = {}
	for i: int in weapons.size() * 2:
		var away: int = 25 if i < weapons.size() else 150
		_time_a_guard(weapons[i % weapons.size()], away, Vector3((i - weapons.size() + 0.5) * 16.0, 0.0, 90.0), seconds)
	await until(func() -> bool: return seconds.size() == weapons.size() * 2, 20.0)
	for id: StringName in weapons:
		print("      %-10s %.2f s at 25 m, %.2f s at 150 m" % [id, seconds.get("%s 25" % id, INF), seconds.get("%s 150" % id, INF)])
		if id != &"marksman":
			expect(seconds.get("marksman 150", INF) < seconds.get("%s 150" % id, INF), "at 150 m, the %s is faster" % id)
	expect(seconds.get("rifle 25", INF) < seconds.get("marksman 25", INF), "there's no reason left to take a rifle")


## In degrees per second, how long it takes to notice that the barrel has jumped, and how much of a guard there is around
## the middle of the chest: to the sides, below and above.
const HAND: float = 8.0
const NOTICES_SECONDS: float = 0.1
const BODY: Rect2 = Rect2(-0.18, -0.4, 0.36, 0.85)


## Puts how long it takes from the first shot into `seconds`.
func _time_a_guard(id: StringName, away: int, at: Vector3, seconds: Dictionary[String, float]) -> void:
	var player: PlayerController = add_player(at)
	var shooter: Operator = player.operator
	shooter.rearm([Gunsmith.build(id, [])] as Array[WeaponData])
	var guard: Operator = add_still_guard(at + Vector3.FORWARD * away)
	guard.health.damage_share = 0.0
	var data: WeaponData = shooter.weapon.data
	var left: Array[float] = [100.0]
	var began: Array[float] = [-1.0]
	var clock: Array[float] = [0.0, 0.0]
	shooter.fired.connect(func(_kick: Vector2) -> void:
		clock[1] = clock[0] + NOTICES_SECONDS
		if began[0] < 0.0:
			began[0] = clock[0])
	# A barrel that jumps up to the head is luck, so every hit counts as one to the chest.
	shooter.hit.connect(func(what: Object, _where: Vector3) -> void:
		if what is Hitbox:
			left[0] -= data.damage)
	shooter.aiming = true
	while left[0] > 0.0:
		await get_tree().physics_frame
		clock[0] += 1.0 / Engine.physics_ticks_per_second
		var to: Vector3 = guard.middle() + Vector3.UP * (0.25 - data.height_at(away)) - player.rig.camera.global_position
		var wanted: Vector2 = Vector2(atan2(to.y, Vector2(to.x, to.z).length()), atan2(-to.x, -to.z))
		var now: Vector2 = Vector2(player.rig.rotation.x, player.rig.rotation.y)
		if began[0] < 0.0:
			now = wanted
		elif clock[0] >= clock[1]:
			now = now.move_toward(wanted, deg_to_rad(HAND) / Engine.physics_ticks_per_second)
		player.look(now.y, now.x)
		var is_on_it: bool = BODY.has_point(Vector2(now.y - wanted.y, now.x - wanted.x) * away)
		shooter.trigger = clock[0] > 1.5 and is_on_it and (data.automatic or not shooter.trigger)
	seconds["%s %d" % [id, away]] = clock[0] - began[0]
	shooter.trigger = false


func _shoot(shooter: Operator) -> void:
	shooter.aiming = true
	await wait(0.6)
	shooter.trigger = true
	await wait(0.05)
	shooter.trigger = false
	await wait(0.1)
