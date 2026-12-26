extends TestCase
## Stories 15.7 to 15.9: what else fits into a pack, and what it does.

const LEAD: int = 0


## A mate who was hit uses their kit, and it's gone.
func test_a_mate_treats_their_wounds_once_its_quiet() -> void:
	add_ground(Vector2(80.0, 80.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, 20.0))
	for one: Operator in squad.everyone() + ([guard.get_parent()] as Array[Operator]):
		one.health.damage_share = 0.0
	var ash: Operator = squad.minds[1].operator
	ash.pack[&"first_aid"] = 1
	await until(squad.is_under_attack, 20.0)
	ash.health.take_damage(60.0)
	await wait(4.0)
	expect(squad.is_under_attack() and ash.pack[&"first_aid"] == 1, "treats wounds in the middle of a fight")
	var shooter: Operator = guard.get_parent()
	shooter.health.damage_share = 1.0
	shooter.health.take_damage(INF)
	await until(func() -> bool: return ash.pack[&"first_aid"] == 0, 15.0)
	expect(ash.health.health == 100.0 and ash.pack[&"first_aid"] == 0, "Ash has %.0f health and %d kits" % [ash.health.health, ash.pack[&"first_aid"]])
	# A scratch isn't worth one.
	ash.pack[&"first_aid"] = 1
	ash.health.take_damage(15.0)
	await wait(5.0)
	expect(ash.pack[&"first_aid"] == 1, "uses a kit for a scratch")


func test_hold_the_key_to_treat_your_wounds() -> void:
	add_ground(Vector2(60.0, 60.0))
	var squad: Squad = _add_puppets(Vector3.ZERO)
	var player: PlayerController = add_player_for(squad)
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = player
	add_child(hud)
	var refusals: Array[String] = []
	player.refused.connect(func(_who: String, why: String) -> void: refusals.append(why))
	var one: Operator = squad.leader
	one.health.recovers_to = 0.0
	one.pack[&"first_aid"] = 1
	await wait(0.2)
	expect((hud.get_node("%Pack") as Control).is_visible_in_tree() and _shown(hud) == ["1"], "with one kit, the display shows %s" % [_shown(hud)])
	_press(player, &"first_aid")
	expect(refusals.size() == 1, "somebody who's well hears nothing")
	one.health.take_damage(60.0)
	one.treats = true
	await wait(Operator.TREATS_SECONDS * 0.6)
	var help: Label = hud.get_node("%Help")
	expect(help.is_visible_in_tree() and help.text == "Hold %s to treat your wounds" % Settings.key_name(&"first_aid"), "it says %s" % help.text)
	# Whoever gets hit starts over, and so does whoever lets go.
	one.health.take_damage(1.0)
	await wait(Operator.TREATS_SECONDS * 0.6)
	expect(one.health.health == 39.0 and not one.treats, "a hit doesn't end it")
	one.treats = true
	await wait(Operator.TREATS_SECONDS + 0.2)
	expect(one.health.health == 100.0 and one.pack[&"first_aid"] == 0, "%.0f health and %d kits" % [one.health.health, one.pack[&"first_aid"]])
	expect(not (hud.get_node("%Pack") as Control).visible, "an empty pack shows %s" % [_shown(hud)])
	one.health.take_damage(60.0)
	_press(player, &"first_aid")
	expect(refusals.size() == 2, "without a kit, it says %s" % [refusals])


## Their weight is that of the weapon's own.
func test_extra_magazines_go_with_the_weapon() -> void:
	add_floor()
	var usual: Loadout = Gear.usual()[LEAD]
	var more: Loadout = _with(usual, "magazine 3")
	var light: Loadout = Loadout.from_words(["smg", "pistol", "magazine 3"])
	expect("%.2f" % (more.weight_kg() - usual.weight_kg()) == "%.2f" % (3.0 * more.weapons()[0].magazine_kg), "three magazines weigh %.2f kg" % (more.weight_kg() - usual.weight_kg()))
	expect(more.weapons()[0].magazine_kg != light.weapons()[0].magazine_kg and more.weapons()[1].spare_magazines == usual.weapons()[1].spare_magazines, "all magazines weigh the same, or there are some for the pistol")
	var one: Operator = add_operator()
	await wait(0.1)
	one.carry(more)
	expect(one.weapon.spare_rounds == 30 * 7, "%d spare rounds" % one.weapon.spare_rounds)


## A guard needs two more hits, and whoever wears it is 8% slower.
func test_the_heavy_vest_takes_two_more_hits() -> void:
	add_floor()
	var squad: Squad = _add_puppets(Vector3.ZERO)
	var one: Operator = squad.leader
	var usual: Loadout = Gear.usual()[LEAD]
	var hits: Array[int] = []
	for zone: Hitbox.Zone in [Hitbox.Zone.TORSO, Hitbox.Zone.LIMB] as Array[Hitbox.Zone]:
		for what: Loadout in [usual, _with(usual, "vest 1")] as Array[Loadout]:
			one.carry(what)
			hits.append(0)
			while one.health.state == HealthComponent.State.UP:
				one.health.take_hit(Loadout.build(["rifle"]), zone)
				hits[-1] += 1
			one.health.get_up()
			one.health.heal()
	expect(hits[1] == hits[0] + 2 and hits[3] == hits[2], "a guard's rifle needs %s hits" % [hits])
	expect("%.2f" % _with(usual, "vest 1").pace(Specialist.ALL[LEAD]) == "0.92", "at %.3f of the usual speed" % _with(usual, "vest 1").pace(Specialist.ALL[LEAD]))
	# It's there to see.
	var figures: Callable = func() -> int: return one.body.find_children("*", "MeshInstance3D", true, false).size()
	one.carry(usual)
	await wait(0.1)
	var before: int = figures.call()
	one.carry(_with(usual, "vest 1"))
	await wait(0.1)
	expect(figures.call() == before + 1, "nobody can see the vest")
	one.carry(usual)
	await wait(0.1)
	expect(figures.call() == before, "it stays on for good")


## A patrol loses the squad behind it, and the mates stop shooting at that patrol.
func test_a_patrol_loses_them_behind_smoke() -> void:
	add_ground(Vector2(90.0, 120.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	var patrol: Array[EnemyAI] = [add_guard(Vector3(-1.0, 0.0, -10.0), Vector3(0.0, 0.0, 30.0)), add_guard(Vector3(1.5, 0.0, -11.0), Vector3(0.0, 0.0, 30.0))]
	var everyone: Array[Operator] = squad.everyone() + ([patrol[0].get_parent(), patrol[1].get_parent()] as Array[Operator])
	for one: Operator in everyone:
		one.health.damage_share = 0.0
	squad.give(Squad.Order.STAY)
	var fights: Callable = func() -> bool: return patrol.all(func(guard: EnemyAI) -> bool: return guard.is_fighting()) and squad.mates.all(func(mate: SquadMate) -> bool: return mate.gunner.target != null)
	await until(fights, 25.0)
	expect(fights.call(), "they don't even fight")
	squad.leader.pack[&"smoke"] = 2
	for x: float in [-3.0, 3.0]:
		squad.leader.throw_at(&"smoke", to_global(Vector3(x, 0.0, 8.0)))
		await wait(Operator.THROW_SECONDS + 0.1)
	await wait(4.0)
	expect(patrol.all(func(guard: EnemyAI) -> bool: return guard.senses.clearest() == null), "the patrol sees somebody")
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return mate.gunner.target == null and not mate.operator.trigger), "mates shoot at it: %s" % [squad.mates.map(func(mate: SquadMate) -> String: return mate.doing())])
	await until(func() -> bool: return patrol.all(func(guard: EnemyAI) -> bool: return not guard.is_fighting()), 15.0)
	expect(patrol.all(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.SEARCHING), "it still fights")


## From guards, mates, binoculars and drones, but not from rounds, and only where it can get to.
func test_smoke_hides_from_every_eye() -> void:
	add_ground(Vector2(60.0, 60.0), [AABB(Vector3(4.0, 0.0, -10.0), Vector3(0.3, 6.0, 20.0))] as Array[AABB])
	var squad: Squad = _add_puppets(Vector3(0.0, 0.0, -12.0))
	var eyes: DetectionComponent = add_senses(Vector3(0.0, 0.0, 12.0))
	var guard: Operator = eyes.get_parent()
	var one: Operator = squad.leader
	one.put_at(to_global(Vector3(0.0, 0.0, -12.0)), guard.middle())
	var drone: Drone = one.drone
	await wait(0.3)
	var sights: Callable = func() -> Array[bool]:
		drone.global_position = to_global(Vector3(0.0, 3.0, -10.0))
		return [eyes.clarity_of(one) > 0.0, squad.minds[0].sees(guard), one.sees_past(one.sight().origin, guard.middle()), drone.sees_past(drone.global_position, guard.middle())]
	expect(sights.call() == ([true, true, true, true] as Array[bool]), "without smoke, somebody can't see: %s" % [sights.call()])
	SmokeCloud.add(self, to_global(Vector3.ZERO))
	await wait(SmokeCloud.GROWS_SECONDS + 0.2)
	expect(sights.call() == ([false, false, false, false] as Array[bool]), "somebody sees through it: %s" % [sights.call()])
	expect(one.is_clear(one.sight().origin, guard.middle()), "it stops rounds")
	expect(one.sees_past(to_global(Vector3(-9.0, 1.5, 12.0)), to_global(Vector3(-9.0, 1.5, -12.0))), "it hides what's next to it")
	expect(SmokeCloud.thickness_at(to_global(Vector3(0.0, 1.5, 0.0))) == 1.0 and SmokeCloud.thickness_at(to_global(Vector3(-9.0, 1.5, 0.0))) == 0.0, "whoever stands in it doesn't notice")
	# It comes up against a wall.
	SmokeCloud.add(self, to_global(Vector3(3.0, 0.0, 0.0)))
	await wait(SmokeCloud.GROWS_SECONDS + 0.2)
	expect(one.sees_past(to_global(Vector3(5.0, 1.5, 12.0)), to_global(Vector3(5.0, 1.5, -12.0))), "it goes through a wall")
	await wait(SmokeCloud.SECONDS)
	expect(sights.call() == ([true, true, true, true] as Array[bool]), "it never goes away")


func test_a_throw_lands_where_they_look() -> void:
	add_ground(Vector2(100.0, 100.0), [AABB(Vector3(-10.0, 0.0, 20.0), Vector3(20.0, 1.2, 0.3))] as Array[AABB])
	var one: Operator = _add_puppets(Vector3(0.0, 0.0, 30.0)).leader
	one.pack[&"smoke"] = 4
	await wait(0.2)
	expect(not one.throw_at(&"smoke", to_global(Vector3(0.0, 0.0, -10.0))), "throws 40 m")
	expect(not one.throw_at(&"flash", to_global(Vector3(0.0, 0.0, 20.0))), "throws what isn't in the pack")
	var landed: PackedVector3Array = []
	for z: float in [24.0, 15.0, 3.0]:
		var before: int = get_tree().get_node_count_in_group("smoke")
		expect(one.throw_at(&"smoke", to_global(Vector3(2.0, 0.0, z))), "can't throw %.0f m" % (30.0 - z))
		expect(one.pack[&"smoke"] == 4 - landed.size(), "it's gone before it left the hand")
		await until(func() -> bool: return get_tree().get_node_count_in_group("smoke") > before, 6.0)
		var clouds: Array[Node] = get_tree().get_nodes_in_group("smoke").filter(is_ancestor_of)
		landed.append(to_local((clouds[-1] as Node3D).global_position) if clouds else Vector3.INF)
		expect(landed[-1].distance_to(Vector3(2.0, 0.0, z)) < 1.6, "thrown at %.0f, it lands at %s" % [z, landed[-1]])
		await until(func() -> bool: return not one.throwing, 2.0)
	expect(one.pack[&"smoke"] == 1, "%d are left" % one.pack[&"smoke"])
	# Whoever goes down while they swing back still has it.
	one.throw_at(&"smoke", to_global(Vector3(2.0, 0.0, 20.0)))
	await wait(0.2)
	one.health.take_damage(INF)
	await wait(3.0)
	expect(one.pack[&"smoke"] == 1 and not one.throwing and get_tree().get_nodes_in_group("smoke").filter(is_ancestor_of).size() == 3, "it flies without anybody to throw it")


## The ninth order, for whoever has one with them.
func test_mates_throw_where_they_are_told() -> void:
	add_ground(Vector2(100.0, 100.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 30.0))
	var player: PlayerController = add_player_for(squad)
	await wait(0.5)
	player.wheel.open()
	expect(player.wheel.orders() == CommandWheel.ORDERS, "offers %s to a squad without grenades" % [player.wheel.orders()])
	player.wheel.cancel()
	squad.minds[2].operator.pack[&"smoke"] = 1
	squad.minds[3].operator.pack[&"smoke"] = 1
	squad.minds[3].operator.put_at(to_global(Vector3(0.0, 0.0, 45.0)), global_position)
	squad.give(Squad.Order.STAY, Vector3.INF, squad.minds[3])
	player.wheel.open()
	expect(player.wheel.orders().size() == 9 and Squad.Order.THROW_SMOKE in player.wheel.orders(), "offers %s" % [player.wheel.orders()])
	player.wheel.pick(0)
	expect(player.wheel.orders().size() == 8, "Ash has none, but could throw one")
	player.wheel.pick(1)
	for order: Squad.Order in player.wheel.orders():
		player.wheel.cancel()
		player.wheel.open()
		player.wheel.flick(CommandWheel.direction_of(order) * 60.0)
		expect(player.wheel.orders()[player.wheel.picked()] == order, "a flick toward %s picks another one" % WheelView.TITLES[order])
	player.wheel.cancel()
	# For everyone means one of them: the closest who has one.
	squad.give(Squad.Order.THROW_SMOKE, to_global(Vector3(-3.0, 0.0, 12.0)))
	await until(func() -> bool: return not get_tree().get_nodes_in_group("smoke").filter(is_ancestor_of).is_empty(), 10.0)
	var clouds: Array[Node] = get_tree().get_nodes_in_group("smoke").filter(is_ancestor_of)
	expect(clouds.size() == 1 and to_local((clouds[0] as Node3D).global_position).distance_to(Vector3(-3.0, 0.0, 12.0)) < 1.6, "%d clouds" % clouds.size())
	expect(squad.minds[2].operator.pack[&"smoke"] == 0 and squad.minds[3].operator.pack[&"smoke"] == 1, "somebody else threw it")
	var words: Array[String] = []
	squad.said.connect(func(_who: Operator, line: String) -> void: words.append(line))
	squad.give(Squad.Order.THROW_SMOKE, to_global(Vector3(0.0, 0.0, 0.0)), squad.minds[3])
	await wait(1.0)
	expect(words.size() == 1 and "far" in words[0] and squad.minds[3].operator.pack[&"smoke"] == 1, "at 45 m, Vega says %s" % [words])


## Two guards shoot at the same person. The one who sees it go off can't for 4 s, and the one behind the wall never stops.
func test_a_flash_leaves_whoever_sees_it_helpless() -> void:
	add_ground(Vector2(80.0, 90.0), [AABB(Vector3(-0.2, 0.0, -9.0), Vector3(0.4, 4.0, 14.0))] as Array[AABB])
	var one: Operator = _add_puppets(Vector3(0.0, 0.0, -30.0)).leader
	one.health.damage_share = 0.0
	var shots: Dictionary[String, int] = {"in the open": 0, "behind the wall": 0}
	var guards: Array[EnemyAI] = []
	for where: String in shots:
		var guard: EnemyAI = add_guard(Vector3(6.0 if guards else -6.0, 0.0, 0.0), Vector3(0.0, 0.0, -30.0))
		guard.holds_post = true
		(guard.get_parent() as Operator).fired.connect(func(_kick: Vector2) -> void: shots[where] += 1)
		guards.append(guard)
	await until(func() -> bool: return guards.all(func(guard: EnemyAI) -> bool: return guard.gunner.target == one), 15.0)
	var open: Operator = guards[0].get_parent()
	var behind: Operator = guards[1].get_parent()
	_flash(Vector3(-6.0, 0.0, -9.0), one)
	expect(open.is_blind() and not behind.is_blind(), "blind are %s" % [[open.is_blind(), behind.is_blind()]])
	shots.assign({"in the open": 0, "behind the wall": 0})
	await wait(Operator.BLIND_SECONDS - 0.1)
	expect(shots["in the open"] == 0, "whoever saw it still fired %d rounds" % shots["in the open"])
	expect(shots["behind the wall"] > 0, "whoever is behind the wall doesn't fire, either")
	expect(open.is_blind() and guards[0].senses.clearest() == null, "it's over too soon")
	await wait(4.0)
	expect(not open.is_blind() and shots["in the open"] > 0, "it's never over")


## Close to it, nobody has time to look away. Further off, that helps.
func test_a_flash_doesnt_blind_whoever_looks_away() -> void:
	add_floor()
	var by: Operator = add_operator(Vector3(0.0, 0.0, 60.0))
	var blind: Callable = func(away_m: float, turned: bool, flash_height_m: float = 0.0) -> bool:
		var one: Operator = add_operator(Vector3(0.0, 0.0, away_m))
		one.put_at(one.global_position, one.global_position + Vector3(0.0, 1.5, 50.0 if turned else -50.0))
		await wait(0.1)
		_flash(Vector3(0.0, flash_height_m, 0.0), by)
		var is_blind: bool = one.is_blind()
		one.free()
		return is_blind
	expect(await blind.call(5.0, false) and await blind.call(5.0, true), "from 5 m, it doesn't blind everybody")
	expect(await blind.call(20.0, false) and not await blind.call(20.0, true), "from 20 m, looking away doesn't matter")
	expect(not await blind.call(40.0, false), "it blinds somebody 40 m away")
	SmokeCloud.add(self, to_global(Vector3(0.0, 0.0, 10.0)))
	await wait(SmokeCloud.GROWS_SECONDS + 0.2)
	expect(not await blind.call(20.0, false), "it shines through smoke")


## The player sees nothing, either, and can't shoot. Mates know what's coming.
func test_a_flash_blinds_the_player_too() -> void:
	add_ground(Vector2(80.0, 90.0))
	var squad: Squad = add_squad(Vector3(0.0, 0.0, 20.0))
	var player: PlayerController = add_player_for(squad)
	var hud: Hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.player = player
	add_child(hud)
	var beeps: Array[StringName] = []
	var beeper: Beeps = Beeps.new()
	beeper.heard = beeps
	add_child(beeper)
	var one: Operator = squad.leader
	one.pack[&"flash"] = 2
	var shots: Array[int] = [0]
	one.fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
	for mate: SquadMate in squad.mates:
		mate.operator.put_at(to_global(Vector3(squad.rank_of(mate) * 3.0 - 3.0, 0.0, 22.0)), global_position)
	squad.give(Squad.Order.STAY)
	squad.give(Squad.Order.LOOK, to_global(Vector3(0.0, 1.0, 0.0)))
	var white: Callable = func() -> float: return (hud.get_node("%Film") as CanvasItem).material.get_shader_parameter("white")
	await wait(1.5)
	expect(white.call() == 0.0, "it's white without a flash")
	expect(one.throw_at(&"flash", to_global(Vector3(0.0, 0.0, 5.0))), "can't throw it")
	await until(one.is_blind, 5.0)
	await wait(0.1)
	expect(one.is_blind() and white.call() == 1.0 and &"ringing" in beeps, "they see %.2f of white, and hear %s" % [white.call(), beeps])
	expect(squad.mates.all(func(mate: SquadMate) -> bool: return not mate.operator.is_blind()), "mates look at it: %s" % [squad.mates.map(func(mate: SquadMate) -> bool: return mate.operator.is_blind())])
	expect(hud.markers.modulate.a == 0.0, "the marks still show who's where")
	one.trigger = true
	await wait(Operator.BLIND_SECONDS - 0.3)
	expect(shots[0] == 0, "fires %d rounds without seeing anything" % shots[0])
	await wait(1.0)
	expect(shots[0] > 0 and white.call() == 0.0 and hud.markers.modulate.a == 1.0, "it's never over")
	one.trigger = false
	# Whoever turns around after the throw doesn't see it.
	one.throw_at(&"flash", to_global(Vector3(0.0, 0.0, 5.0)))
	await wait(Operator.THROW_SECONDS)
	player.look(PI, 0.0)
	await wait(2.5)
	expect(one.pack[&"flash"] == 0 and not one.is_blind(), "turning around doesn't help: %d left, blind for %.1f s" % [one.pack[&"flash"], one.blind_left])


## Story 15.9, as it says there: in the real one, with whoever guards it.
func test_a_flash_gets_two_mates_into_the_headquarters() -> void:
	for has_one: bool in [false, true]:
		var stage: Stage = Stage.new()
		add_child(stage)
		stage.prepare(&"forest")
		if not stage.is_prepared:
			await stage.prepared
		stage.set_moment(12.0, 0.0, 0.0)
		stage.deploy(Arrival.Kind.FOOT)
		await wait(0.2)
		# Its door is in the middle of the wall toward +z.
		var door: Vector3 = Vector3(-16.0, 0.0, -9.0)
		var shots: Array[int] = [0]
		for guard: EnemyAI in get_tree().get_nodes_in_group("guards"):
			if not stage.is_ancestor_of(guard):
				continue
			var at: Vector3 = stage.to_local(guard.global_position())
			if absf(at.x - door.x) < 7.0 and at.z < door.z and at.z > door.z - 10.0:
				# Without looking for cover first, which would give them time.
				guard.holds_post = true
				guard.look_toward(stage.to_global(door))
				(guard.get_parent() as Operator).aim_at = stage.to_global(door + Vector3.UP * 1.5)
				(guard.get_parent() as Operator).fired.connect(func(_kick: Vector2) -> void: shots[0] += 1)
			else:
				guard.get_parent().process_mode = Node.PROCESS_MODE_DISABLED
		var two: Array[SquadMate] = stage.squad.mates.slice(0, 2)
		for mate: SquadMate in stage.squad.mates:
			var beside: Vector3 = door + (Vector3(1.8 if mate == two[0] else -1.8, 0.0, 1.0) if mate in two else Vector3(0.0, 0.0, 60.0))
			mate.operator.put_at(mate.path.nearest_to(stage.to_global(beside)), stage.to_global(door + Vector3.UP * 1.5))
			mate.operator.health.damage_share = 0.0
			mate.fire = Squad.Fire.HOLD
			var step: Step = Step.new(mate.path.nearest_to(stage.to_global(door + Vector3(1.2 if mate == two[0] else -1.2, 0.0, -4.0))), Operator.Stance.STAND, Vector3.FORWARD)
			step.speed = Step.Speed.RUN
			step.fire = Squad.Fire.HOLD
			step.waits = true
			mate.carry_out([step] as Array[Step])
		var leader: Operator = stage.squad.leader
		leader.put_at(stage.to_global(door + Vector3(0.0, 0.2, 9.0)), stage.to_global(door + Vector3.UP))
		leader.health.damage_share = 0.0
		await wait(0.1)
		if has_one:
			leader.pack[&"flash"] = 1
			expect(leader.throw_at(&"flash", stage.to_global(door + Vector3(0.0, 0.1, -3.5))), "can't throw it through the door")
			await wait(Operator.LETS_GO_SECONDS + 0.2)
		leader.put_at(stage.to_global(door + Vector3(0.0, 0.2, 60.0)), stage.to_global(door + Vector3(0.0, 1.5, 100.0)))
		if has_one:
			await until(func() -> bool: return get_tree().get_nodes_in_group("guards").any(func(guard: EnemyAI) -> bool: return stage.is_ancestor_of(guard) and (guard.get_parent() as Operator).is_blind()), 4.0)
			expect(not two.any(func(mate: SquadMate) -> bool: return mate.operator.is_blind()), "it blinds them through the wall")
		for mate: SquadMate in two:
			stage.squad.give(Squad.Order.GO, Vector3.INF, mate)
		await wait(Operator.BLIND_SECONDS - 0.2)
		expect(two.all(func(mate: SquadMate) -> bool: return mate.is_in_place()), "they aren't inside by then")
		if has_one:
			expect(shots[0] == 0, "somebody fired %d rounds at them" % shots[0])
		else:
			expect(shots[0] > 0, "without a flash, nobody shoots at them, either")
		stage.queue_free()
		await wait(0.1)


## Everything that beeps while this is there.
class Beeps:
	extends Node

	var heard: Array[StringName]

	func _ready() -> void:
		add_to_group("beepers")

	func add(name_: StringName, _decibels: float, _bus: StringName) -> void:
		heard.append(name_)


## One goes off right there.
func _flash(at: Vector3, by: Operator) -> void:
	Grenade.fly(&"flash", to_global(at), Vector3.ZERO, by)
	var all: Array[Node] = find_children("*", "Grenade", true, false)
	(all[-1] as Grenade)._go_off()


func _with(what: Loadout, line: String) -> Loadout:
	return Loadout.from_words(what.words() + PackedStringArray([line]))


## Four who only do what the test says.
func _add_puppets(at: Vector3) -> Squad:
	var squad: Squad = add_squad(at)
	for mind: SquadMate in squad.minds:
		mind.is_resting = true
	return squad


func _press(player: PlayerController, action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	player._unhandled_input(event)


## The numbers that the display shows for the pack.
func _shown(hud: Hud) -> Array:
	return hud.get_node("%Pack").find_children("*", "Label", true, false).filter(func(one: Label) -> bool: return one.is_visible_in_tree()).map(func(one: Label) -> String: return one.text)
