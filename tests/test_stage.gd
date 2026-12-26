extends TestCase
## Stories 5.2 and 5.3: a whole mission gets ready, is played, and can be played again.


func test_a_mission_can_be_played_again_and_again() -> void:
	for round_: int in 2:
		var stage: Stage = Stage.new()
		add_child(stage)
		stage.prepare(&"forest")
		if not stage.is_prepared:
			await stage.prepared
		expect(is_equal_approx(stage.readiness, 1.0), "ready, but the bar is at %.2f" % stage.readiness)
		expect(_guards_here().size() >= 10, "only %d guards in round %d" % [_guards_here().size(), round_])
		await wait(1.0)
		expect(not stage.squad.leader.is_visible_in_tree() and _guards_here().all(_is_calm), "the squad is there already")
		stage.set_moment(23.0, 0.5, 0.0)
		var is_there: Array[bool] = [false]
		stage.deployed.connect(func() -> void: is_there[0] = true)
		stage.deploy(Arrival.Kind.FOOT)
		await wait(0.3)
		expect(is_there[0] and stage.squad.leader.is_visible_in_tree(), "nobody arrives")
		var entry: Vector3 = stage.to_global(stage.level.entries[Arrival.Kind.FOOT][-1])
		expect(stage.squad.leader.global_position.distance_to(entry) < 8.0, "%.1f m from the way in" % stage.squad.leader.global_position.distance_to(entry))
		for objective: Objective in stage.level.objectives:
			if objective is Sabotage:
				expect(absf((objective as Sabotage).deadline_hour - 3.0) < 0.1, "the tankers leave at %.1f" % (objective as Sabotage).deadline_hour)
		await wait(6.0)
		expect(stage.climate.hour > 23.01, "the clock stands still")
		stage.squad.leader.health.take_damage(1000.0)
		stage.squad.leader.health.bleed_out_left = 0.01
		await wait(0.3)
		expect(stage.mission.state == Mission.State.LOST, "goes on without its leader")
		stage.queue_free()
		await wait(0.1)
		expect(_guards_here().is_empty(), "leaves guards behind")


## Without a browser it takes a moment until people can find their way, and only the first level of a process waited for it.
func test_people_can_find_their_way_as_soon_as_its_ready() -> void:
	for round_: int in 3:
		var stage: Stage = Stage.new()
		add_child(stage)
		stage.prepare(&"range")
		if not stage.is_prepared:
			await stage.prepared
		var entry: Vector3 = stage.to_global(stage.level.entries[Arrival.Kind.FOOT][-1])
		var nearest: Vector3 = stage.squad.mates[0].path.nearest_to(entry)
		expect(nearest.distance_to(entry) < 2.0, "in round %d, the nearest place is %.0f m away" % [round_, nearest.distance_to(entry)])
		stage.queue_free()
		await wait(0.1)


func test_a_level_that_doesnt_arrive_is_reported() -> void:
	var stage: Stage = Stage.new()
	add_child(stage)
	var failed: Array[bool] = [false]
	stage.failed.connect(func() -> void: failed[0] = true)
	stage.prepare(&"nowhere")
	stage.set_moment(12.0, 0.0, 0.0)
	await wait(0.5)
	expect(failed[0] and stage.has_failed and not stage.is_prepared, "nobody hears about it")
	stage.queue_free()


func test_the_warm_up_finds_everything_there_is_to_draw() -> void:
	var root: Node3D = Node3D.new()
	add_child(root)
	var paints: Array[StandardMaterial3D] = [StandardMaterial3D.new(), StandardMaterial3D.new(), StandardMaterial3D.new()]
	var box: MeshInstance3D = MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	(box.mesh as BoxMesh).material = paints[0]
	box.hide()
	root.add_child(box)
	root.add_child(box.duplicate())
	var other: MeshInstance3D = box.duplicate()
	other.material_override = paints[1]
	root.add_child(other)
	var many: MultiMeshInstance3D = MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.use_colors = true
	many.multimesh.mesh = box.mesh.duplicate()
	(many.multimesh.mesh as BoxMesh).material = paints[2]
	root.add_child(many)
	var warm_up: WarmUp = WarmUp.new()
	add_child(warm_up)
	expect(warm_up.collect(root) == 3, "finds %d of 3" % warm_up.collect(root))
	var before: int = warm_up.get_child_count()
	await warm_up.run()
	await wait(0.1)
	expect(warm_up.get_child_count() <= before, "leaves its samples behind")


func _guards_here() -> Array[Node]:
	return get_tree().get_nodes_in_group("guards").filter(func(guard: EnemyAI) -> bool: return is_ancestor_of(guard) and not guard.is_queued_for_deletion())


func _is_calm(guard: EnemyAI) -> bool:
	return guard.state == EnemyAI.State.PATROL
