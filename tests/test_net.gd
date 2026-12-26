extends TestCase
## What pages and rooms say to each other, and how that turns into people who move smoothly.

## How far each step carried that someone made in this lane.
var _heard: Array[float] = []


func test_a_look_survives_the_trip() -> void:
	for i: int in 50:
		var sent: Wire.Look = Wire.Look.new()
		sent.at = Vector3(randf_range(-120.0, 120.0), randf_range(-5.0, 40.0), randf_range(-120.0, 120.0))
		sent.yaw = randf_range(-PI, PI)
		sent.pitch = randf_range(-1.5, 1.5)
		sent.lean = [-1.0, 0.0, 1.0][i % 3]
		sent.health = randf()
		sent.stance = i % 3 as Operator.Stance
		sent.state = i % 3 as HealthComponent.State
		sent.weapon = i % 2
		sent.mind = i % 4
		sent.does = i * 11
		var bytes: PackedByteArray = [1, 2, 3]
		sent.append_to(bytes)
		var got: Wire.Look = Wire.Look.read(bytes, 3)
		expect(bytes.size() == 3 + Wire.Look.BYTES, "it takes %d bytes" % (bytes.size() - 3))
		expect(got.at.is_equal_approx(sent.at) and absf(angle_difference(got.yaw, sent.yaw)) < 0.0002 and absf(got.pitch - sent.pitch) < 0.0002, "the place or the direction changed")
		expect(got.lean == sent.lean and absf(got.health - sent.health) < 0.005, "the lean or the health changed")
		expect([got.stance, got.state, got.weapon, got.mind, got.does] == [sent.stance, sent.state, sent.weapon, sent.mind, sent.does], "what it does changed")


func test_nobody_alive_arrives_without_health() -> void:
	var sent: Wire.Look = Wire.Look.new()
	sent.health = 0.001
	var bytes: PackedByteArray = []
	sent.append_to(bytes)
	expect(Wire.Look.read(bytes, 0).health > 0.0, "a scratch away from death became death")


func test_only_messages_of_the_right_shape_get_through() -> void:
	var good: Array = [Wire.Ask.SHOT, Vector3.ONE, Vector3.FORWARD]
	expect(Wire.read(Wire.write(good), Wire.ASKS) == good, "a good message doesn't arrive")
	var bad: Dictionary[String, PackedByteArray] = {
		"nothing": [],
		"too short": [28, 0, 0],
		"another kind of value": var_to_bytes("shot"),
		"an empty list": var_to_bytes([]),
		"something unknown": Wire.write([99, Vector3.ONE, Vector3.FORWARD]),
		"not even a number": Wire.write(["shot", Vector3.ONE, Vector3.FORWARD]),
		"too little": Wire.write([Wire.Ask.SHOT, Vector3.ONE]),
		"too much": Wire.write(good + [1]),
		"the wrong kind of value": Wire.write([Wire.Ask.SHOT, Vector3.ONE, "forward"]),
		"a place that isn't one": Wire.write([Wire.Ask.SHOT, Vector3(NAN, 0.0, 0.0), Vector3.FORWARD]),
		"a place without end": Wire.write([Wire.Ask.SHOT, Vector3.INF, Vector3.FORWARD]),
	}
	for what: String in bad:
		expect(Wire.read(bad[what], Wire.ASKS).is_empty(), what + " gets through")


## A server that writes a line about every bit of junk would soon do nothing else.
func test_junk_isnt_worth_a_line_in_the_log() -> void:
	var broken_text: PackedByteArray = Wire.write([Wire.Ask.PLAN, "x".repeat(400), 0, 0, 0])
	for i: int in range(24, 400):
		broken_text[i] = 255
	var deep: PackedByteArray = []
	for i: int in 120:
		deep.append_array([TYPE_ARRAY, 0, 0, 0, 1, 0, 0, 0])
	var cut_off: PackedByteArray = Wire.write([Wire.Ask.HERE, 1, 1, PackedByteArray([1, 2, 3, 4]), 0, Vector3.ZERO])
	var listener: Listener = Listener.new()
	OS.add_logger(listener)
	for junk: PackedByteArray in [broken_text, deep, cut_off.slice(0, 40)] as Array[PackedByteArray]:
		Wire.read_ask(junk)
	OS.remove_logger(listener)
	expect(listener.lines == 0, "%d lines for three messages" % listener.lines)
	# And reading a long one takes time.
	expect(Wire.read_ask(Wire.write([Wire.Ask.PLAN, "x".repeat(Wire.MOST_ASK_BYTES), 0, 0, 0])).is_empty(), "reads whatever comes, no matter how long it is")
	var most: PackedStringArray = []
	for weapon: StringName in [&"rifle", &"pistol"] as Array[StringName]:
		most.append(" ".join([weapon] + Gunsmith.PARTS.keys().slice(0, WeaponPart.Slot.size())))
	for thing: StringName in Stock.THINGS:
		if not Stock.is_for_flying(thing) or thing in [&"drone_long", &"thermal_camera"]:
			most.append("%s %d" % [thing, Stock.THINGS[thing].most])
	expect(Loadout.from_words(most) != null and Wire.read_ask(Wire.write([Wire.Ask.READY, true, [most, most, most, most]])).size() == 3, "the longest list of gear doesn't fit")


class Listener:
	extends Logger

	var lines: int = 0

	func _log_message(_message: String, _error: bool) -> void:
		lines += 1

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		lines += 1


## A page and a room only understand each other as long as both have the same messages. If this fails, raise Wire.VERSION
## and write down here what it says.
func test_the_version_goes_up_with_every_change() -> void:
	var known: Dictionary[int, int] = {1: 1722827900, 2: 1274007555}
	var now: int = str(Wire.ASKS, Wire.TELLS, Wire.Ask, Wire.Tell, Wire.Event).hash()
	expect(known.get(Wire.VERSION) == now, "version %d has other messages now: %d" % [Wire.VERSION, now])


## Someone walks, runs, crouches and looks around on one computer, and another one shows it from what arrives.
func test_someone_steered_elsewhere_moves_as_they_did_there() -> void:
	add_floor()
	var there: Operator = add_operator(Vector3(-5.0, 0.0, 0.0))
	var here: Operator = add_operator(Vector3(5.0, 0.0, 0.0))
	var puppet: Puppet = Puppet.new(here)
	var clock: NetClock = NetClock.new(6.0)
	var been: PackedVector3Array = []
	var on_the_way: Array[Array] = []
	var steps: Array[Vector3] = []
	var furthest: float = 0.0
	for tick: int in 420:
		there.move = Vector3.FORWARD.rotated(Vector3.UP, tick * 0.01) if tick < 330 else Vector3.ZERO
		there.sprint = tick > 100 and tick < 180
		there.aiming = tick > 330
		there.aim_at = there.global_position + Vector3(0.0, 1.0, -40.0).rotated(Vector3.UP, sin(mini(tick, 380) * 0.02))
		if tick == 200:
			there.take_stance(Operator.Stance.CROUCH)
		if tick % 3 == 0:
			var bytes: PackedByteArray = []
			Wire.Look.of(there, to_global(Vector3(-5.0, 0.0, 0.0))).append_to(bytes)
			on_the_way.append([tick + randi_range(4, 7), tick, bytes])
		while on_the_way and on_the_way[0][0] <= tick:
			var news: Array = on_the_way.pop_front()
			clock.hear(news[1])
			puppet.hear(news[1], Wire.Look.read(news[2], 0))
		clock.advance()
		puppet.show_at(clock.now, to_global(Vector3(5.0, 0.0, 0.0)))
		await get_tree().physics_frame
		been.append(there.position + Vector3(5.0, 0.0, 0.0))
		steps.append(here.position)
		if tick > 60:
			var shown: Vector3 = here.position - Vector3(5.0, 0.0, 0.0)
			var nearest: float = INF
			for ago: int in range(6, 20):
				nearest = minf(nearest, shown.distance_to(been[tick - ago]))
			furthest = maxf(furthest, nearest)
	expect(furthest < 0.06, "strays %.2f m from where they walked" % furthest)
	var roughest: float = 0.0
	for i: int in range(70, steps.size() - 2):
		roughest = maxf(roughest, ((steps[i + 2] - steps[i + 1]) - (steps[i + 1] - steps[i])).length() * 60.0)
	expect(roughest < 1.2, "its speed jumps by %.1f m/s from one tick to the next" % roughest)
	expect(here.stance == Operator.Stance.CROUCH and here.is_at_the_sights() and here.raised >= 1.0, "doesn't crouch and aim like they do")
	expect(absf(angle_difference(here.facing(), there.facing())) < 0.02, "looks %.2f past where they look" % angle_difference(here.facing(), there.facing()))
	expect(here.velocity.length() < 0.05, "never stops")


## Wi-Fi holds messages up now and then, and delivers them all at once.
func test_after_a_hiccup_people_catch_up_instead_of_jumping() -> void:
	add_floor()
	var here: Operator = add_operator()
	var puppet: Puppet = Puppet.new(here)
	var clock: NetClock = NetClock.new(6.0)
	var places: PackedVector3Array = []
	for tick: int in 240:
		# Nothing arrives for four tenths of a second.
		if tick % 3 == 0 and (tick < 100 or tick >= 125):
			for late: int in range(100, 125) if tick == 126 else [] as Array[int]:
				if late % 3 == 0:
					clock.hear(late)
					puppet.hear(late, _walks(late))
			clock.hear(tick)
			puppet.hear(tick, _walks(tick))
		clock.advance()
		puppet.show_at(clock.now, global_position)
		await get_tree().physics_frame
		places.append(here.position)
	var roughest: float = 0.0
	for tick: int in range(60, places.size()):
		roughest = maxf(roughest, (places[tick] - 2.0 * places[tick - 1] + places[tick - 2]).length() * 60.0)
	expect(roughest < 11.0, "its speed jumps by %.0f m/s from one tick to the next" % roughest)
	expect(places[-1].distance_to(_walks(clock.now).at) < 0.2, "never catches up, and stays %.1f m behind" % places[-1].distance_to(_walks(clock.now).at))


## Without news for a while, it goes on at the usual pace.
func test_the_clock_doesnt_overdo_it() -> void:
	var clock: NetClock = NetClock.new(6.0)
	clock.hear(100)
	clock.hear(110)
	for tick: int in 400:
		clock.advance()
	expect(absf(clock.now - 504.0) < 0.5, "it's %.0f ticks off after a while without news" % (clock.now - 504.0))


## Straight ahead at a jog.
func _walks(tick: float) -> Wire.Look:
	var look: Wire.Look = Wire.Look.new()
	look.at = Vector3(0.0, 0.0, -tick * 3.8 / 60.0)
	look.health = 1.0
	return look


func test_someone_steered_elsewhere_can_be_heard() -> void:
	add_floor()
	var here: Operator = add_operator()
	var puppet: Puppet = Puppet.new(here)
	SignalBus.sound_made.connect(_hear)
	for tick: int in 120:
		var look: Wire.Look = Wire.Look.new()
		look.at = Vector3.FORWARD * tick * 0.1
		look.does = Wire.Look.SPRINTS
		puppet.hear(tick, look)
		puppet.show_at(tick - 2.0, global_position)
		await get_tree().physics_frame
	SignalBus.sound_made.disconnect(_hear)
	expect(_heard.size() >= 6 and _heard.max() == Operator.SPRINT_CARRIES_M, "%d steps were heard" % _heard.size())


func _hear(_at: Vector3, radius: float, maker: Operator) -> void:
	if maker and is_ancestor_of(maker):
		_heard.append(radius)


func test_the_computer_can_take_over_where_a_person_left() -> void:
	add_floor()
	var here: Operator = add_operator()
	var puppet: Puppet = Puppet.new(here)
	for tick: int in 40:
		var look: Wire.Look = Wire.Look.new()
		look.at = Vector3.FORWARD * tick * 0.06
		look.does = Wire.Look.AIMS
		puppet.hear(tick, look)
		puppet.show_at(tick, global_position)
		await get_tree().physics_frame
	puppet.let_go()
	var left_at: Vector3 = here.position
	await wait(0.3)
	expect(here.position.distance_to(left_at) < 0.35 and not here.aiming, "keeps going by itself")
	here.move = Vector3.RIGHT
	await wait(1.0)
	expect(here.position.x > left_at.x + 2.0, "can't walk any more")


## Whatever hits them here doesn't count. The server says how they are.
func test_a_page_doesnt_decide_who_gets_hurt() -> void:
	add_floor()
	var one: Operator = add_operator()
	one.health.is_told = true
	var news: Array[String] = []
	one.health.hurt.connect(func() -> void: news.append("hurt"))
	one.health.went_down.connect(func() -> void: news.append("down"))
	one.health.got_up.connect(func() -> void: news.append("up"))
	one.health.died.connect(func() -> void: news.append("dead"))
	expect(one.health.take_hit(load("res://weapons/rifle.tres"), Hitbox.Zone.HEAD), "a round that gets through doesn't sound like it")
	one.health.take_damage(INF)
	one.health.heal()
	expect(news.is_empty() and one.health.state == HealthComponent.State.UP, "it gets hurt by itself")
	one.health.be_told(0.7, HealthComponent.State.UP)
	one.health.be_told(0.7, HealthComponent.State.UP)
	one.health.be_told(0.0, HealthComponent.State.DOWN)
	one.health.bleed_out_left = 0.01
	await wait(0.2)
	one.health.get_up()
	one.health.be_told(0.5, HealthComponent.State.UP)
	one.health.be_told(0.6, HealthComponent.State.UP)
	one.health.be_told(0.0, HealthComponent.State.DEAD)
	expect(news == (["hurt", "down", "up", "dead"] as Array[String]), "what happens is %s" % [news])


func test_the_clock_runs_evenly_behind_uneven_news() -> void:
	var clock: NetClock = NetClock.new(8.0)
	var arrives: Dictionary[int, Array] = {}
	var latest: int = 0
	for sent: int in range(1000, 1600, 3):
		# TCP keeps the order, so late news also holds up what was sent after it.
		latest = maxi(latest, sent - 1000 + randi_range(4, 9))
		arrives.get_or_add(latest, []).append(sent)
	var newest: int = 0
	for tick: int in 600:
		var before: float = clock.now
		for sent: int in arrives.get(tick, []):
			clock.hear(sent)
			newest = sent
		clock.advance()
		if tick > 60:
			expect(clock.now <= newest, "it's ahead of the news, by %.1f" % (clock.now - newest))
			expect(absf(clock.now - before - 1.0) < 0.12, "it jumped by %.2f" % (clock.now - before))
	expect(absf(clock.now - (1600.0 - 8.0 - 6.5)) < 4.0, "it ends at %.1f" % clock.now)


func test_the_clock_catches_up_after_a_long_break() -> void:
	var clock: NetClock = NetClock.new(8.0)
	clock.hear(100)
	clock.advance()
	clock.hear(4000)
	clock.advance()
	expect(absf(clock.now - 3993.0) < 1.0, "it's still at %.1f" % clock.now)
