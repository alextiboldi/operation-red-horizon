extends TestCase
## Story 2.5: you can see where bullets land. The only test with effects in it, because bullets from every
## test would leave their marks there.

const EFFECTS: PackedScene = preload("res://world/effects.tscn")


func test_bullets_leave_holes_where_they_land() -> void:
	add_floor()
	add_box(Vector3(8.0, 4.0, 1.0), Vector3(0.0, 2.0, -20.5))
	var effects: Node3D = EFFECTS.instantiate()
	add_child(effects)
	# Whose ears hear the grenades of other tests.
	add_child(Camera3D.new())
	var holes: Marks = effects.get_node("Holes")
	var puffs: Marks = effects.get_node("Puffs")
	var flashes: Marks = effects.get_node("Flashes")
	var here: AABB = global_transform * AABB(Vector3(-20.0, -1.0, -30.0), Vector3(40.0, 10.0, 40.0))

	var operator: Operator = add_operator()
	operator.aim_at = to_global(Vector3(1.0, 2.0, -20.0))
	operator.aiming = true
	await wait(0.5)
	var hits: Array[Vector3] = []
	operator.weapon.hit.connect(func(_what: Object, at: Vector3) -> void: hits.append(at))
	operator.trigger = true
	await wait(0.02)
	operator.trigger = false
	await wait(0.1)
	expect(hits.size() == 1, "%d shots landed" % hits.size())
	var found: Array[Transform3D] = holes.places.filter(func(place: Transform3D) -> bool: return here.has_point(place.origin))
	expect(found.size() == 1, "%d holes after one shot" % found.size())
	if found and hits:
		expect(found[0].origin.distance_to(hits[0]) < 0.01, "the hole is %.2f m off" % found[0].origin.distance_to(hits[0]))
		expect(found[0].basis.z.normalized().dot(Vector3.BACK) > 0.999, "the hole doesn't lie flat on the wall")
	expect(puffs.places.any(func(place: Transform3D) -> bool: return here.has_point(place.origin)), "no dust")
	expect(flashes.places.any(func(place: Transform3D) -> bool: return here.has_point(place.origin)), "no muzzle flash")

	# A hole in a person would hang in the air when they move.
	var target: Operator = add_operator(Vector3(0.0, 0.0, -10.0))
	target.health.health = INF
	operator.aim_at = to_global(Vector3(0.0, 1.2, -10.0))
	await wait(0.3)
	holes.places.clear()
	operator.trigger = true
	await wait(0.02)
	operator.trigger = false
	await wait(0.1)
	expect(hits.size() == 2 and hits[1].distance_to(to_global(Vector3(0.0, 1.2, -10.0))) < 0.5, "missed the person")
	expect(not holes.places.any(func(place: Transform3D) -> bool: return here.has_point(place.origin)), "left a hole in a person")


## Seen from the side, smoke would end in a straight line where its pictures go into the ground.
func test_smoke_gets_thin_right_above_the_ground() -> void:
	add_floor()
	# A step, half a metre high.
	add_box(Vector3(20.0, 0.5, 20.0), Vector3(10.5, 0.25, 0.0))
	await wait(0.1)
	SmokeCloud.add(self, to_global(Vector3(0.0, 0.05, 0.0)))
	var cloud: SmokeCloud = get_child(-1)
	await wait(SmokeCloud.GROWS_SECONDS + 0.1)
	expect(cloud._grounds.size() == cloud._puffs.size() and cloud._puffs.size() > 10, "%d puffs, and ground below %d" % [cloud._puffs.size(), cloud._grounds.size()])
	for i: int in cloud._grounds.size():
		var at: Vector3 = to_local(cloud.to_global(cloud._puffs[i]))
		var ground: float = to_local(cloud.to_global(Vector3(0.0, cloud._grounds[i], 0.0))).y
		expect(absf(ground - (0.5 if at.x > 0.5 else 0.0)) < 0.05, "at %s, the ground is at %.2f" % [at, ground])


func test_old_marks_make_room_for_new_ones() -> void:
	var marks: Marks = _take("Holes")
	for i: int in marks.most + 5:
		marks.add(Vector3(i, 0.0, 0.0), Vector3.UP)
	expect(marks.places.size() == marks.most, "%d marks" % marks.places.size())
	var oldest: float = INF
	for place: Transform3D in marks.places:
		oldest = minf(oldest, place.origin.x)
	expect(oldest == 5.0, "the oldest mark left is number %d" % oldest)
	expect(marks.multimesh.visible_instance_count == marks.most, "draws %d marks" % marks.multimesh.visible_instance_count)


func test_in_a_big_fight_only_the_nearest_shots_sound() -> void:
	var shots: Sounds = _take("Sounds")
	var ears: Camera3D = Camera3D.new()
	add_child(ears)
	ears.make_current()
	for distance: float in [80.0, 2.0, 40.0, 10.0, 60.0] as Array[float]:
		shots.add(&"rifle", to_global(Vector3.FORWARD * distance), 0.0, Sounds.LOUD_M)
	shots._process(0.0)
	var heard: Array[int] = []
	for voice: AudioStreamPlayer3D in shots.get_children():
		if voice.playing:
			heard.append(roundi(voice.global_position.distance_to(global_position)))
	heard.sort()
	expect(heard == ([2, 10] as Array[int]), "heard the shots at %s m" % [heard])


## One of the effects by itself, out of its group, so that other tests don't reach it.
func _take(effect: String) -> Node3D:
	var effects: Node3D = EFFECTS.instantiate()
	var one: Node3D = effects.get_node(effect)
	effects.remove_child(one)
	effects.free()
	one.remove_from_group(effect.to_lower())
	add_child(one)
	return one
