extends TestCase
## Story 5.9: what there is to hear, and that it sounds like what it is.


## Writes down the names of all sounds in this lane.
class Ears:
	extends Node3D
	var names: Array[StringName] = []

	func _ready() -> void:
		add_to_group("sounds")

	func add(name_: StringName, at: Vector3, _decibels: float, _loud_m: float) -> void:
		if at.distance_to(global_position) < 200.0:
			names.append(name_)


func test_steps_sound_like_what_they_are_on() -> void:
	var ears: Ears = _listen()
	add_box(Vector3(6.0, 1.0, 6.0), Vector3(0.0, -0.5, 0.0)).set_meta(&"surface", &"wood")
	add_box(Vector3(6.0, 1.0, 6.0), Vector3(0.0, -0.5, -6.0)).set_meta(&"surface", &"metal")
	add_box(Vector3(6.0, 1.0, 30.0), Vector3(0.0, -0.5, -24.0))
	add_hiding_place(Vector3(6.0, 1.7, 6.0), Vector3(0.0, 0.8, -20.0))
	var walker: Operator = add_operator(Vector3(0.0, 0.0, 2.0))
	await wait(0.2)
	expect(ears.names.is_empty(), "makes a noise while it stands still: %s" % [ears.names])
	for part: Array in [[&"step_wood", 1.2], [&"step_metal", 1.5], [&"step_concrete", 2.0], [&"foliage", 1.2]]:
		ears.names.clear()
		walker.move = Vector3.FORWARD
		await wait(part[1])
		expect(ears.names.has(part[0]), "no %s, but %s" % [part[0], ears.names])
	walker.take_stance(Operator.Stance.PRONE)
	ears.names.clear()
	await wait(4.0)
	expect(ears.names.has(&"crawl"), "crawls without a sound: %s" % [ears.names])


func test_a_weapon_can_be_heard_at_work() -> void:
	add_floor()
	var ears: Ears = _listen()
	var shooter: Operator = add_operator()
	await wait(0.2)
	shooter.weapon.rounds = 1
	shooter.reload()
	await wait(shooter.weapon.data.reload_seconds + 0.2)
	expect(ears.names == ([&"reload_out", &"reload_in", &"reload_bolt"] as Array[StringName]), "reloading sounds like %s" % [ears.names])
	shooter.weapon.rounds = 0
	ears.names.clear()
	shooter.trigger = true
	await wait(1.5)
	expect(ears.names == ([&"dry_fire"] as Array[StringName]), "an empty magazine sounds like %s" % [ears.names])


func test_a_round_that_a_vest_stops_sounds_like_it() -> void:
	add_floor()
	var ears: Ears = _listen()
	var victim: Operator = add_operator(Vector3(0.0, 0.0, -10.0))
	await wait(0.3)
	for vest: Array in [[0, &"impact_body"], [4, &"impact_metal"]]:
		victim.health.armour = vest[0]
		ears.names.clear()
		_shoot(self, load("res://weapons/rifle.tres"), to_global(Vector3(0.0, 1.35, 0.0)), to_global(Vector3(0.0, 1.35, -10.0)))
		await wait(0.3)
		expect(ears.names.has(vest[1]), "with a vest of class %d it sounds like %s" % [vest[0], ears.names])


func test_bullets_sound_like_what_they_hit_or_miss() -> void:
	add_floor()
	var ears: Ears = _listen()
	# In a view of its own, because other tests point their cameras elsewhere at the same time.
	var view: SubViewport = SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var watcher: Camera3D = Camera3D.new()
	view.add_child(watcher)
	watcher.global_position = to_global(Vector3(0.0, 1.7, 0.0))
	watcher.make_current()
	add_box(Vector3(4.0, 4.0, 1.0), Vector3(0.0, 2.0, 12.0)).set_meta(&"surface", &"metal")
	var victim: Operator = add_operator(Vector3(10.0, 0.0, 0.0))
	await wait(0.3)
	var rifle: WeaponData = load("res://weapons/rifle.tres")
	_shoot(view, rifle, watcher.global_position + Vector3(1.0, 0.0, -30.0), watcher.global_position + Vector3(1.0, 0.0, 5.0))
	await wait(0.3)
	expect(ears.names.has(&"whizz"), "a near miss sounds like %s" % [ears.names])
	expect(ears.names.has(&"impact_metal"), "a round in metal sounds like %s" % [ears.names])
	ears.names.clear()
	_shoot(view, rifle, victim.middle() + Vector3(0.0, 0.0, -6.0), victim.middle())
	await wait(0.2)
	expect(ears.names.has(&"impact_body") and ears.names.has(&"hurt"), "a hit sounds like %s" % [ears.names])
	expect(not ears.names.has(&"whizz"), "that one was too far away to hear")
	victim.health.take_damage(500.0)
	await wait(1.0)
	expect(ears.names.has(&"bodyfall"), "falling sounds like %s" % [ears.names])


func test_guards_can_be_heard_getting_nervous() -> void:
	add_ground(Vector2(80.0, 80.0))
	var ears: Ears = _listen()
	var guard: EnemyAI = add_guard(Vector3(0.0, 0.0, -30.0), Vector3(0.0, 0.0, -80.0))
	var target: Operator = add_operator(Vector3(0.0, 0.0, 30.0))
	await wait(0.3)
	guard.look_into(to_global(Vector3(0.0, 0.0, -10.0)))
	await wait(0.2)
	expect(ears.names.has(&"alert_suspicious"), "curious guards sound like %s" % [ears.names])
	target.global_position = to_global(Vector3(0.0, 0.0, -20.0))
	await wait(2.5)
	expect(guard.state == EnemyAI.State.COMBAT and ears.names.has(&"alert_spotted"), "guards who found someone sound like %s" % [ears.names])


func test_the_weather_and_the_hour_can_be_heard() -> void:
	# Its own camera, because another test's may be indoors.
	var view: SubViewport = SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var camera: Camera3D = Camera3D.new()
	view.add_child(camera)
	camera.global_position = global_position + Vector3.UP * 2.0
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	view.add_child(climate)
	climate.hour = 12.0
	await wait(6.0)
	expect(_loudest(climate) == &"birds", "noon sounds like %s" % _loudest(climate))
	climate.hour = 0.0
	await wait(6.0)
	expect(_loudest(climate) == &"night", "midnight sounds like %s" % _loudest(climate))
	climate.rain = 1.0
	await wait(6.0)
	expect(_loudest(climate) == &"rain", "rain sounds like %s" % _loudest(climate))
	expect(not climate.view.ambience.voices[&"birds"].playing, "birds sing in the rain at midnight")


func test_snow_falls_without_a_sound() -> void:
	var view: SubViewport = SubViewport.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	var camera: Camera3D = Camera3D.new()
	view.add_child(camera)
	camera.global_position = global_position + Vector3.UP * 2.0
	var climate: Climate = (load("res://world/climate.tscn") as PackedScene).instantiate()
	view.add_child(climate)
	climate.hour = 0.0
	climate.rain = 1.0
	climate.snows = true
	climate.wind = 0.8
	await wait(6.0)
	expect(_loudest(climate) == &"wind_strong", "a snowstorm sounds like %s" % _loudest(climate))
	expect(not climate.view.ambience.voices[&"rain"].playing, "snow sounds like rain")


## The music knows what the guards know, and calms down later than they do.
func test_the_music_follows_the_guards() -> void:
	var score: Score = Score.new()
	add_child(score)
	await wait(0.2)
	expect(score.voices[&"music_theme"].playing and not score.voices[&"music_calm"].playing, "the menus don't have the theme")
	add_ground(Vector2(60.0, 60.0))
	var garrison: Garrison = Garrison.new()
	add_child(garrison)
	var guard: EnemyAI = add_guard(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), garrison)
	guard.set_physics_process(false)
	score.garrison = garrison
	await wait(3.0)
	expect(score.mood == Score.Mood.CALM and score.voices[&"music_calm"].volume_db > -10.0, "a quiet mission sounds like %d" % score.mood)
	expect(score.voices[&"music_fight"].playing and score.voices[&"music_fight"].volume_db <= Score.SILENT_DB, "the layers don't start together")
	guard.state = EnemyAI.State.COMBAT
	await wait(1.5)
	expect(score.voices[&"music_fight"].volume_db > -10.0, "nobody hears that there's a fight")
	guard.state = EnemyAI.State.PATROL
	await wait(1.0)
	expect(score.mood == Score.Mood.FIGHT, "the music calms down at once")
	await wait(Score.LINGERS_SECONDS)
	expect(score.mood == Score.Mood.CALM, "the music never calms down")
	score.garrison = null
	await wait(4.0)
	expect(score.voices[&"music_theme"].playing and not score.voices[&"music_calm"].playing, "the mission's music goes on in the menus")


## A browser unpacks every recording it hasn't seen before and keeps it forever. One that's loaded again counts as new.
func test_no_recording_is_loaded_twice() -> void:
	var before: Array = Sounds.all().map(func(stream: AudioStream) -> int: return stream.get_instance_id())
	await wait(0.1)
	var after: Array = Sounds.all().map(func(stream: AudioStream) -> int: return stream.get_instance_id())
	expect(before == after and before.size() > 50, "%d of %d recordings were loaded again" % [after.filter(func(id: int) -> bool: return id not in before).size(), after.size()])
	expect(Sounds.stream_of(&"rifle_near").get_instance_id() in after, "plays another copy")


func _listen() -> Ears:
	var ears: Ears = Ears.new()
	add_child(ears)
	return ears


func _shoot(parent: Node, weapon: WeaponData, from: Vector3, to: Vector3) -> void:
	var bullet: Bullet = WeaponComponent.BULLET.instantiate()
	parent.add_child(bullet)
	bullet.launch(weapon, from, from.direction_to(to))


func _loudest(climate: Climate) -> StringName:
	var loudest: StringName = &"nothing"
	var decibels: float = Ambience.SILENT_DB
	for name_: StringName in climate.view.ambience.voices:
		var voice: AudioStreamPlayer = climate.view.ambience.voices[name_]
		if voice.playing and voice.volume_db > decibels:
			loudest = name_
			decibels = voice.volume_db
	return loudest
