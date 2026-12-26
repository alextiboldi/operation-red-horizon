extends TestCase
## Story 6.1: every part changes something that can be measured by shooting, and shows on the weapon.

const LANE_M: float = 3.0
const PLATE_M: float = 12.0


## Everything about each part is measured by using the weapon, not read from its data.
func test_every_part_does_what_it_promises() -> void:
	add_box(Vector3(480.0, 1.0, 60.0), Vector3(0.0, -0.5, 0.0))
	var lane: int = 0
	var meters: Dictionary[String, RangeMeter] = {}
	for weapon: StringName in Gunsmith.WEAPONS:
		meters[weapon] = _measure(Gunsmith.build(weapon, []), lane)
		lane += 1
		for part: StringName in Gunsmith.parts_for(weapon):
			meters["%s with %s" % [weapon, part]] = _measure(Gunsmith.build(weapon, [part] as Array[StringName]), lane)
			lane += 1
	await wait(2.0)
	for meter: RangeMeter in meters.values() as Array[RangeMeter]:
		meter.operator.aiming = true
	await wait(1.0)
	for meter: RangeMeter in meters.values() as Array[RangeMeter]:
		meter.operator.trigger = true
	await wait(0.05)
	for meter: RangeMeter in meters.values() as Array[RangeMeter]:
		meter.operator.trigger = false
	await wait(0.2)
	for weapon: StringName in Gunsmith.WEAPONS:
		var bare: RangeMeter = meters[weapon]
		expect(bare.is_complete(), "%s wasn't measured: %s" % [weapon, bare.describe()])
		for id: StringName in Gunsmith.parts_for(weapon):
			var part: WeaponPart = Gunsmith.PARTS[id]
			var what: String = "%s with %s" % [weapon, id]
			var with: RangeMeter = meters[what]
			_expect_share(what + " velocity", with.velocity / bare.velocity, minf(part.velocity, part.fastest / bare.velocity))
			_expect_share(what + " magazine", float(with.rounds) / bare.rounds, part.rounds)
			if with.operator.weapon.data.pellets == 1:
				_expect_share(what + " damage", with.damage / bare.damage, part.damage)
			var gets_through: int = Gunsmith.WEAPONS[weapon].penetration + part.pierces
			expect(with.is_through == (gets_through >= Plate.VEST), "%s, which gets through class %d, gets through a heavy vest: %s" % [what, gets_through, with.is_through])
			_expect_share(what + " kick", with.kick / bare.kick, part.recoil)
			_expect_share(what + " noise", with.heard_m / bare.heard_m, part.carries)
			_expect_order(what + " raising", with.raise_seconds, bare.raise_seconds, with.operator.weapon.data.raise_seconds() - bare.operator.weapon.data.raise_seconds())
			expect(not (part.does_nothing()), "%s does nothing" % id)


## Story 16.3. It halves the time, but only for whoever can see the beam. Guards can't.
func test_a_laser_only_helps_in_night_vision() -> void:
	add_box(Vector3(60.0, 1.0, 60.0), Vector3(0.0, -0.5, 0.0))
	var climate: Climate = _add_sky(23.0)
	var meters: Array[RangeMeter] = []
	for parts: Array[StringName] in [[] as Array[StringName], [&"laser"] as Array[StringName]] as Array[Array]:
		for sees_in_the_dark: bool in [false, true] as Array[bool]:
			meters.append(_measure(Gunsmith.build(&"rifle", parts), meters.size()))
			meters[-1].operator.night_vision = sees_in_the_dark
	var beams: Callable = func() -> int: return find_children("*", "LaserBeam", true, false).filter(func(beam: Node) -> bool: return (beam as Node3D).is_visible_in_tree()).size()
	await wait(0.3)
	for meter: RangeMeter in meters:
		meter.operator.aiming = true
	await wait(1.0)
	var seconds: Array = meters.map(func(meter: RangeMeter) -> float: return meter.raise_seconds)
	expect(absf(seconds[0] - seconds[1]) < 0.03 and absf(seconds[0] - seconds[2]) < 0.03 and seconds[3] < seconds[0] * 0.65, "up in %s s" % [seconds])
	expect(beams.call() == 0, "without goggles, there are %d beams to see" % beams.call())
	climate.view.night_vision = true
	await wait(0.1)
	expect(beams.call() == 2, "with goggles, there are %d beams to see" % beams.call())
	meters[2].operator.aiming = false
	await wait(Operator.LOWER_AFTER_SECONDS + 1.0)
	expect(beams.call() == 1, "it shines at the ground, too")


## Story 16.3. All of this is what the picture shows, and not what the parts promise.
func test_the_display_shows_what_sights_do() -> void:
	add_floor()
	var climate: Climate = _add_sky(12.0)
	var player: PlayerController = add_player(Vector3.ZERO)
	var display: RangePanel = RangePanel.new()
	display.player = player
	add_child(display)
	var shown: Dictionary[String, String] = {}
	for line: String in ["rifle", "rifle red_dot", "rifle scope", "rifle scope_4x", "rifle scope_6x", "rifle smart_scope", "rifle thermal", "marksman", "sniper scope_6x"] as Array[String]:
		player.operator.rearm([Loadout.build(line.split(" "))] as Array[WeaponData])
		player.operator.aiming = true
		await wait(1.6)
		shown[line] = display.shows("Magnifies")
		expect(player.sees_warmth() == ("thermal" in line) and display.shows("Behind leaves") == ("Sees people" if "thermal" in line else "Sees nothing"), "%s: behind leaves it %s" % [line, display.shows("Behind leaves")])
		expect(climate.view.shows_warmth == ("thermal" in line), "%s shows warmth: %s" % [line, climate.view.shows_warmth])
		player.operator.aiming = false
		await wait(0.8)
		expect(not player.sees_warmth(), "sees warmth with the weapon down")
	expect(str(shown.values()) == str(["1.0×", "1.0×", "3.0×", "4.0×", "6.0×", "4.0×", "3.0×", "2.5×", "6.0×"]), "shows %s" % [shown])
	display.queue_free()


## Story 16.3. Leaves, smoke and fog hide people from everybody who doesn't look through one.
func test_a_thermal_sight_finds_whoever_hides() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	var mate: SquadMate = squad.mates[0]
	for mind: SquadMate in squad.minds:
		mind.process_mode = Node.PROCESS_MODE_DISABLED
	var guard: Operator = add_still_guard(Vector3(0.0, 0.0, -10.0))
	mate.operator.put_at(to_global(Vector3(0.0, 0.0, 30.0)), guard.middle())
	var sees: Dictionary[String, Array] = {}
	for hidden_by: String in ["leaves", "fog", "smoke"] as Array[String]:
		var thing: Node
		match hidden_by:
			"leaves":
				thing = add_hiding_place(Vector3(4.0, 3.0, 4.0), Vector3(0.0, 1.0, -6.0))
			"fog":
				thing = add_climate(12.0)
				(thing as Climate).fog = 1.0
			"smoke":
				SmokeCloud.add(self, to_global(Vector3(0.0, 0.0, 5.0)))
				thing = find_children("*", "SmokeCloud", true, false)[0]
		await wait(SmokeCloud.GROWS_SECONDS + 0.2)
		mate._climate = Climate.of(mate)
		sees[hidden_by] = []
		for sight: String in ["scope", "thermal"] as Array[String]:
			mate.operator.rearm([Loadout.build(["rifle", sight])] as Array[WeaponData])
			mate.operator.aim_at = guard.middle()
			for is_up: bool in [false, true] as Array[bool]:
				mate.operator.aiming = is_up
				await wait(Operator.LOWER_AFTER_SECONDS + 1.0)
				sees[hidden_by].append(mate.sees(guard))
		remove_child(thing)
		thing.free()
	for hidden_by: String in sees:
		expect(sees[hidden_by] == [false, false, false, true], "in %s, it sees somebody without a thermal sight, or not with one: %s" % [hidden_by, sees[hidden_by]])


## Story 16.3. The same key as for binoculars, which nobody needs with a scope at the eye.
func test_a_scope_from_one_to_four() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	player.operator.rearm([Loadout.build(["rifle", "scope_4x"])] as Array[WeaponData])
	player.operator.aiming = true
	await wait(1.6)
	var fields: Array[float] = [player.rig.camera.fov]
	var model: Node3D = player.operator.weapon.model
	var optic: Node3D = model.get_node("Optic")
	for i: int in 2:
		_press(player, &"binoculars")
		await wait(0.4)
		fields.append(player.rig.camera.fov)
		expect(player.is_scoped() and not player.is_spotting, "it isn't a scope any more")
		# With both eyes open, there's a rifle in the hands, and the ring on the screen stands for the scope.
		expect(model.visible == (i == 0) and not optic.is_visible_in_tree(), "after %d switches, the rifle shows: %s, and its scope: %s" % [i + 1, model.visible, optic.is_visible_in_tree()])
	player.operator.aiming = false
	await wait(0.3)
	expect(optic.is_visible_in_tree(), "the scope is gone for good")
	expect(fields[1] > 39.0 and absf(fields[2] - fields[0]) < 0.1 and fields[0] < 11.0, "sees %s degrees" % [fields])
	player.operator.rearm([Loadout.build(["rifle", "scope"])] as Array[WeaponData])
	player.operator.aiming = true
	await wait(1.6)
	var before: float = player.rig.camera.fov
	_press(player, &"binoculars")
	await wait(0.4)
	expect(is_equal_approx(player.rig.camera.fov, before), "every scope can do that")


func test_a_heavy_weapon_slows_its_owner_down() -> void:
	add_box(Vector3(60.0, 1.0, 60.0), Vector3(0.0, -0.5, 0.0))
	var meters: Array[RangeMeter] = [_measure(Gunsmith.build(&"rifle", []), 0), _measure(Gunsmith.build(&"heavy", []), 1)]
	for meter: RangeMeter in meters:
		meter.operator.move = Vector3.BACK
	await wait(2.0)
	expect(meters[0].walk_speed > 3.75, "walks %.2f m/s with a rifle" % meters[0].walk_speed)
	expect(meters[1].walk_speed < meters[0].walk_speed * 0.95, "walks %.2f m/s with a machine gun" % meters[1].walk_speed)


func test_a_bipod_only_helps_lying_down() -> void:
	add_box(Vector3(60.0, 1.0, 60.0), Vector3(0.0, -0.5, 0.0))
	var kicks: Array[float] = []
	for stance: Operator.Stance in [Operator.Stance.CROUCH, Operator.Stance.PRONE] as Array[Operator.Stance]:
		for parts: Array[StringName] in [[] as Array[StringName], [&"bipod"] as Array[StringName]] as Array[Array]:
			var meter: RangeMeter = _measure(Gunsmith.build(&"rifle", parts), kicks.size())
			meter.operator.take_stance(stance)
			meter.operator.aiming = true
			await wait(1.5)
			meter.operator.trigger = true
			await wait(0.05)
			meter.operator.trigger = false
			kicks.append(meter.kick)
	expect(is_equal_approx(kicks[0], kicks[1]), "crouched it kicks %.2f with a bipod and %.2f without" % [kicks[1], kicks[0]])
	expect(kicks[3] < kicks[2] * 0.5, "lying down it kicks %.2f with a bipod and %.2f without" % [kicks[3], kicks[2]])


func test_the_suppressed_rifle_is_a_rifle_with_a_suppressor() -> void:
	var built: WeaponData = Gunsmith.build(&"rifle", [&"suppressor"] as Array[StringName])
	var issued: WeaponData = load("res://weapons/rifle_quiet.tres")
	expect(built.is_suppressed and issued.is_suppressed, "isn't suppressed")
	for name_: StringName in [&"audible_radius", &"weight_kg", &"muzzle_velocity", &"damage", &"fire_rate", &"title"] as Array[StringName]:
		expect(str(built.get(name_)) == str(issued.get(name_)), "%s is %s, but the squad's have %s" % [name_, built.get(name_), issued.get(name_)])


func test_parts_show_on_the_weapon() -> void:
	for weapon: StringName in Gunsmith.WEAPONS:
		var bare: Node3D = _assemble(weapon, [])
		for id: StringName in Gunsmith.parts_for(weapon):
			var part: WeaponPart = Gunsmith.PARTS[id]
			var with: Node3D = _assemble(weapon, [id])
			var what: String = "%s with %s" % [weapon, id]
			var reach: float = (bare.get_node("Muzzle") as Node3D).position.z - (with.get_node("Muzzle") as Node3D).position.z
			match part.slot:
				WeaponPart.Slot.BARREL:
					expect(signf(reach) == signf(part.longer_m) and absf(reach) > 0.03, "%s reaches %.2f m further" % [what, reach])
					expect(absf(_front(with) - _front(bare) + part.longer_m) < 0.002, "%s ends at %.3f instead of %.3f" % [what, _front(with), _front(bare) - part.longer_m])
				WeaponPart.Slot.MUZZLE:
					expect(reach > 0.03, "%s reaches %.2f m further" % [what, reach])
				WeaponPart.Slot.MAGAZINE:
					expect(_lowest(with) < _lowest(bare) - 0.03, "%s ends %.3f m further down" % [what, _lowest(bare) - _lowest(with)])
				WeaponPart.Slot.SIDE:
					expect(with.get_node_or_null("Side") != null, "%s has nowhere to put it" % weapon)
				WeaponPart.Slot.OPTIC:
					var up: float = (with.get_node("Sight") as Node3D).position.y - (with.get_node("Rail") as Node3D).position.y
					expect(up > 0.015 and up < 0.09, "%s has its sight %.3f m above the rail" % [what, up])
			if part.hides and bare.get_node_or_null("Model/" + part.hides):
				expect(not (with.get_node("Model/" + part.hides) as Node3D).visible, "%s still shows its %s" % [what, part.hides])


## The original must stay as it is, because guards use it too.
func test_building_a_weapon_leaves_the_original_alone() -> void:
	var before: float = Gunsmith.WEAPONS[&"rifle"].weight_kg
	var built: WeaponData = Gunsmith.build(&"rifle", [&"barrel_long", &"suppressor", &"grip"] as Array[StringName])
	expect(built.weight_kg > before and Gunsmith.WEAPONS[&"rifle"].weight_kg == before, "the rifle itself weighs %.2f now" % Gunsmith.WEAPONS[&"rifle"].weight_kg)
	expect(Gunsmith.WEAPONS[&"rifle"].parts.is_empty(), "the rifle itself has parts now")


func test_a_shotgun_fires_a_handful() -> void:
	add_floor()
	add_box(Vector3(20.0, 20.0, 1.0), Vector3(0.0, 0.0, -20.5))
	var operator: Operator = OPERATOR.instantiate()
	operator.loadout = [Gunsmith.build(&"shotgun", [])] as Array[WeaponData]
	add_child(operator)
	operator.aim_at = to_global(Vector3(0.0, 1.5, -100.0))
	var hits: PackedVector3Array = []
	operator.hit.connect(func(_what: Object, at: Vector3) -> void: hits.append(to_local(at)))
	operator.aiming = true
	await wait(1.0)
	operator.trigger = true
	await wait(0.3)
	expect(hits.size() == operator.weapon.data.pellets and hits.size() > 5, "%d pellets hit" % hits.size())
	expect(operator.weapon.rounds == operator.weapon.data.magazine_size - 1, "used %d shells" % (operator.weapon.data.magazine_size - operator.weapon.rounds))
	var widest: float = 0.0
	for at: Vector3 in hits:
		widest = maxf(widest, at.distance_to(hits[0]))
	expect(widest > 0.2 and widest < 2.0, "at 20 m they spread over %.2f m" % widest)


func test_a_scope_magnifies() -> void:
	add_floor()
	var fields: Array[float] = []
	for parts: Array[StringName] in [[] as Array[StringName], [&"scope"] as Array[StringName]] as Array[Array]:
		var player: PlayerController = add_player(Vector3(fields.size() * 4.0, 0.0, 0.0))
		player.operator.rearm([Gunsmith.build(&"rifle", parts)] as Array[WeaponData])
		player.operator.aiming = true
		await wait(1.5)
		fields.append(player.rig.camera.fov)
		expect(player.is_scoped() == (not parts.is_empty()), "%s looks through a scope: %s" % [parts, player.is_scoped()])
	expect(fields[1] < fields[0] / 2.5, "sees %.1f degrees with a scope and %.1f without" % [fields[1], fields[0]])


func test_someone_can_change_weapons_on_the_spot() -> void:
	add_floor()
	var player: PlayerController = add_player(Vector3.ZERO)
	var operator: Operator = player.operator
	var kicks: Array[int] = [0]
	operator.fired.connect(func(_kick: Vector2) -> void: kicks[0] += 1)
	operator.aiming = true
	await wait(1.0)
	operator.rearm([Gunsmith.build(&"smg", []), Gunsmith.build(&"pistol", [])] as Array[WeaponData])
	expect(operator.weapons.size() == 2 and operator.weapon.data.title == "SMG", "holds %s" % operator.weapon.data.title)
	await wait(1.0)
	operator.trigger = true
	await wait(0.3)
	operator.trigger = false
	expect(kicks[0] > 1, "the new weapon doesn't fire")
	expect(operator.find_children("*", "WeaponComponent", false, false).size() == 2, "kept the old weapons")


func _measure(data: WeaponData, lane: int) -> RangeMeter:
	var operator: Operator = OPERATOR.instantiate()
	operator.position = Vector3(lane * LANE_M - 220.0 if lane > 3 else lane * LANE_M, 0.0, 0.0)
	operator.loadout = [data] as Array[WeaponData]
	add_child(operator)
	var plate: Plate = Plate.new()
	plate.position = operator.position + Vector3.FORWARD * PLATE_M
	add_child(plate)
	operator.aim_at = plate.middle()
	var meter: RangeMeter = RangeMeter.new()
	meter.operator = operator
	operator.add_child(meter)
	return meter


func _assemble(weapon: StringName, parts: Array[StringName]) -> Node3D:
	var model: Node3D = Gunsmith.assemble(Gunsmith.build(weapon, parts))
	add_child(model)
	return model


## How far forward its own metal reaches.
func _front(model: Node3D) -> float:
	var front: float = 0.0
	for part: MeshInstance3D in model.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		front = minf(front, part.get_aabb().position.z)
	return front


func _add_sky(hour: float) -> Climate:
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	climate.hour = hour
	add_child(climate)
	return climate


## How far down its magazine reaches.
func _lowest(model: Node3D) -> float:
	var magazine: MeshInstance3D = model.get_node("Model/Magazine")
	return magazine.get_aabb().position.y


func _press(player: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


func _expect_share(what: String, measured: float, promised: float) -> void:
	expect(absf(measured - promised) < 0.02, "%s is %.2f times as much instead of %.2f" % [what, measured, promised])


func _expect_order(what: String, measured: float, bare: float, promised: float) -> void:
	# It's measured in whole ticks.
	expect(absf(measured - bare - promised) < 2.1 / Engine.physics_ticks_per_second, "%s takes %.3f s longer instead of %.3f" % [what, measured - bare, promised])
