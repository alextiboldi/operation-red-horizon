class_name Drone
extends CharacterBody3D
## A small drone with a camera and eyes of its own. Somebody flies it, or it stays where they left it. Either way it marks
## everyone who comes close, until its battery only just lasts for the way back. Then it comes home by itself.
##
## It belongs to its operator, together with its batteries. Like an operator it follows orders, so anyone can fly it. There are
## three kinds, and each can carry one module.
## Everyone in the squad has one of these, but not everybody has packed it.

## It does something else now. See `state`.
signal changed
## It has found somebody nobody knew of.
signal marked(enemy: Operator)
## It was sent somewhere, and there's no battery left for that.
signal ran_out
## Its speaker or its pulse went off there.
signal used_module(at: Vector3)
## Somebody shot it down.
signal lost

## In its operator's pack, steered by somebody, left in the air, on its way home, on the ground at the nearest way in,
## because its operator is indoors, or shot down.
enum State { PACKED, FLOWN, HOVERS, RETURNS, WAITS, LOST }


## What sets one sort of drone apart from the others. The sums are in docs/research.md.
class Kind:
	extends RefCounted

	var battery_seconds: float
	var range_m: float
	var speed: float
	## It sees everyone within this distance, in clear daylight.
	var sees_m: float
	## Guards hear it from this close, and shoot at it.
	var carries_m: float
	## Sent somewhere, it watches from this high above that place. Nobody down there hears it.
	var watches_from_m: float
	## How much higher it buzzes than the usual one.
	var pitch: float
	## Where whatever it carries hangs, and how big that looks.
	var belly: Transform3D

	func _init(battery_seconds_: float, range_m_: float, speed_: float, sees_m_: float, carries_m_: float, watches_from_m_: float, pitch_: float, belly_: Vector3, size: float) -> void:
		battery_seconds = battery_seconds_
		range_m = range_m_
		speed = speed_
		sees_m = sees_m_
		carries_m = carries_m_
		watches_from_m = watches_from_m_
		pitch = pitch_
		belly = Transform3D(Basis.from_scale(Vector3.ONE * size), belly_)


## By their names in Stock.THINGS, which are those of their models, too.
static var KINDS: Dictionary[StringName, Kind] = {
	&"drone_micro": Kind.new(100.0, 120.0, 7.0, 35.0, 8.0, 15.0, 1.7, Vector3(0.0, 0.014, -0.02), 0.6),
	&"drone": Kind.new(150.0, 160.0, 9.0, 45.0, 25.0, 35.0, 1.0, Vector3(0.0, 0.05, 0.02), 1.0),
	&"drone_long": Kind.new(250.0, 250.0, 12.0, 60.0, 40.0, 45.0, 0.62, Vector3(0.0, 0.07, -0.05), 1.5),
}
## What can be on one of them, by their names in Stock.THINGS.
const MODULES: Array[StringName] = [&"night_camera", &"thermal_camera", &"speaker", &"pulse"]
## Those that do something once somebody asks for it: the share of a battery that takes, and how long until it works again.
const COSTS: Dictionary[StringName, float] = {&"speaker": 0.0, &"pulse": 0.25}
const RECHARGES_SECONDS: Dictionary[StringName, float] = {&"speaker": 8.0, &"pulse": Pulse.SECONDS}
## The speaker throws a voice up to this far away, and guards this close to that place hear it.
const CALLS_TO_M: float = 60.0
const VOICE_M: float = 30.0

const CLIMB_SPEED: float = 4.5
const ACCELERATION: float = 16.0
## Never higher than this above its operator.
const CEILING_M: float = 50.0
const LOWEST_BATTERY_TO_START: float = 0.15
## With this much left it goes home. What the way takes isn't part of `battery`.
const GOES_HOME_AT: float = 0.01
## What the display leaves out, on top of the time that the way home should take.
const RESERVE: float = 1.05
const RESERVE_SECONDS: float = 1.5
const CHANGE_SECONDS: float = 4.0
const START: Vector3 = Vector3(0.0, 1.2, 0.0)
const PITCH: Vector2 = Vector2(-1.45, 0.5)
## Where its camera sits.
const EYE: Vector3 = Vector3(0.0, -0.05, -0.2)
## What's left of its sight in the dark.
const SEES_AT_NIGHT: float = 0.5
const TREETOPS: int = 0b10000000
const WORLD: int = 1
const LOOKS_EVERY_TICKS: int = 24
const HUM_EVERY_SECONDS: float = 1.0
## Players hear it from so much further away than guards.
const HEARD_BEYOND_M: float = 28.0
const LANDS_LOUD_M: float = 8.0
## Somebody this close takes it out of the air, or off the ground.
const PICKS_UP_M: float = 2.5
const PLANS_EVERY_SECONDS: float = 0.5
const NOTES_EVERY_TICKS: int = 3
const THERE_M: float = 0.25
## Slower than this on its way home, it's stuck. After so long it comes down where it is.
const STUCK_M_PER_S: float = 0.3
const STUCK_SECONDS: float = 4.0
const TURN_SPEED: float = 4.0
const LANDS_LOWER_M: float = 0.2
## Five rounds from a rifle, and that's it. That rarely happens in one burst, so whoever flies it gets a warning. They have to
## come this close to its middle.
const TOUGHNESS: float = 200.0
const HIT_WITHIN_M: float = 0.34
const HITBOXES: int = 8
## How fast it tumbles on its way down, in radians per second.
const TUMBLES: float = 11.0
## The share of its range in which it can be sent somewhere, so that its operator can still take a few steps.
const KEEPS_WITHIN: float = 0.95

var state: State = State.PACKED:
	set(value):
		if state == value:
			return
		state = value
		visible = state != State.PACKED
		_stand_right()
		_buzz.playing = is_in_the_air()
		_let_them_hit(is_in_the_air())
		if state == State.LOST:
			_break()
		changed.emit()
var kind: Kind = KINDS[&"drone"]
## What's on it, or an empty name.
var module: StringName = &""
## The speaker or the pulse works again in so many seconds.
var ready_in: float = 0.0
## What's in the battery, from 0 to 1.
var charge: float = 1.0
var spares: int = 1
## Its operator has it with them. If not, there's nothing to fly.
var is_along: bool = true
## The point in the air it was sent to, or INF. With every new battery it goes back there, until somebody takes the controls
## or calls it home.
var watches: Vector3 = Vector3.INF
## A server decides what it does, unless the player here flies it. Then `charge` is what's left beyond the way home.
var is_told: bool = false:
	set(value):
		is_told = value
		health.is_told = value
## What's left beyond the way home, from 0 to 1.
var battery: float:
	get: return clampf(charge - (_way_home_seconds * RESERVE + RESERVE_SECONDS) / kind.battery_seconds, 0.0, 1.0) if is_in_the_air() and not is_told else charge
## Whoever is busy changing its battery is busy with this.
var hatch: Usable = Usable.new()
var health: HealthComponent = HealthComponent.new()

var _way: Vector3 = Vector3.ZERO
var _pitch: float = 0.0
var _was_at: Vector3
var _until_hum: float = 0.0
var _until_plan: float = 0.0
var _way_home_seconds: float = 0.0
## Where to fly on the way home, one point after the other.
var _route: PackedVector3Array = []
var _stuck_seconds: float = 0.0
var _is_on_the_ground: bool = false
var _has_fallen: bool = false
var _hitbox: Hitbox = Hitbox.new()
## The last door it looked for, and where its operator was then.
var _door: Vector3 = Vector3.INF
var _door_from: Vector3 = Vector3.INF
var _turn: int = Turns.take(&"drones")
var _pilot: Autopilot = Autopilot.new(self)
var _model: Node3D
var _rotors: Node3D

@onready var _operator: Operator = get_parent()
@onready var _sees_more: float = Specialist.named(_operator.call_sign).drones_see
@onready var _climate: Climate = Climate.of(self)
@onready var _buzz: AudioStreamPlayer3D = Sounds.loop(self, &"drone_buzz", HEARD_BEYOND_M, -12.0)


func _ready() -> void:
	hide()
	_buzz.autoplay = false
	_buzz.stop()
	_become(&"drone")
	hatch.action = "change the battery"
	hatch.seconds = CHANGE_SECONDS
	# Nobody comes across it by accident. Its operator asks for it.
	hatch.enabled = false
	hatch.used.connect(func(_by: Operator) -> void: change_battery())
	add_child(hatch)
	health.maximum = TOUGHNESS
	health.bleed_out_seconds = 0.0
	health.died.connect(func() -> void:
		state = State.LOST
		lost.emit())
	add_child(health)
	_hitbox.health = health
	_hitbox.monitoring = false
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	(shape.shape as SphereShape3D).radius = HIT_WITHIN_M
	_hitbox.add_child(shape)
	add_child(_hitbox)
	_let_them_hit(false)


## One of these, with that on it.
static func model_of(name_: StringName, module_: StringName) -> Node3D:
	var model: Node3D = (load(Prop.FOLDER % name_) as PackedScene).instantiate()
	if module_:
		var view: MeshInstance3D = MeshInstance3D.new()
		view.mesh = Prop.mesh_of(module_)
		view.transform = KINDS[name_].belly
		model.add_child(view)
	return model


## The one from this pack, with its module and its batteries. Without one, there's nothing to fly. Whatever happened to the
## last one, this one is in order.
func unpack(pack: Loadout) -> void:
	state = State.PACKED
	health.state = HealthComponent.State.UP
	health.health = health.maximum
	is_along = pack.drone() != &""
	spares = pack.number_of(&"battery")
	charge = 1.0
	module = pack.module()
	ready_in = 0.0
	_become(pack.drone() if is_along else &"drone")


func _become(name_: StringName) -> void:
	kind = KINDS[name_]
	if _model:
		_model.queue_free()
	_model = model_of(name_, module)
	_rotors = _model.find_child("Rotors", true, false)
	add_child(_model)
	_stand_right()
	_buzz.pitch_scale = kind.pitch
	_buzz.max_distance = HEARD_BEYOND_M + kind.carries_m
	_buzz.unit_size = _buzz.max_distance / 5.0


## Its body is rounder than it looks.
func _stand_right() -> void:
	_model.position.y = -LANDS_LOWER_M if state == State.WAITS else 0.0


func is_in_the_air() -> bool:
	return state in [State.FLOWN, State.HOVERS, State.RETURNS]


## Whether it's somewhere out there, and will come back.
func is_out() -> bool:
	return is_in_the_air() or state == State.WAITS


## Nobody can hit it in a pack, nor on the ground.
func _let_them_hit(can: bool) -> void:
	_hitbox.collision_layer = HITBOXES if can else 0
	if can:
		health.add_to_group("healths")
	else:
		health.remove_from_group("healths")


## Shot down. It drops, and stays where it lands. There's no other one until the next mission.
func _break() -> void:
	is_along = false
	watches = Vector3.INF
	_route.clear()
	_is_on_the_ground = false
	_has_fallen = false
	crash(self)


## What there is to hear and see when one breaks, whosever it is.
static func crash(one: Node3D) -> void:
	Sounds.play(one, &"drone_down", one.global_position)
	for i: int in 3:
		one.get_tree().call_group(&"sparks", &"add", one.global_position, Vector3.UP, 2.0)
	one.get_tree().call_group(&"puffs", &"add", one.global_position, Vector3.UP, 1.6)


func _fall(has_moved: bool, delta: float) -> void:
	if _is_on_the_ground:
		return
	if has_moved:
		_has_fallen = true
		_model.rotate_object_local(Vector3(1.0, 0.3, 0.6).normalized(), TUMBLES * delta)
	elif _has_fallen:
		_is_on_the_ground = true
		Sounds.play(self, &"grenade_clatter", global_position, 0.0, LANDS_LOUD_M)
	if not is_told:
		velocity += Vector3.DOWN * WeaponData.GRAVITY * delta
		var hit: KinematicCollision3D = move_and_collide(velocity * delta)
		if hit:
			# Along a wall it goes on falling.
			velocity = velocity.slide(hit.get_normal()) if hit.get_normal().y < 0.5 else Vector3.ZERO


## Sends it up, or takes over the controls. Returns whether that worked.
func fly() -> bool:
	if not _take_off():
		return false
	watches = Vector3.INF
	state = State.FLOWN
	return true


## Out of the hands, unless it's in the air already.
func _take_off() -> bool:
	if _operator.health.state != HealthComponent.State.UP or not is_along:
		return false
	if state == State.PACKED:
		if charge < LOWEST_BATTERY_TO_START or Jammer.covers(_operator.global_position):
			return false
		velocity = Vector3.ZERO
		_way_home_seconds = 0.0
		_stuck_seconds = 0.0
		global_position = _operator.global_position + Vector3.UP * 0.6
		# Up from the hands, or as far as there's room.
		move_and_collide(START)
		_was_at = global_position
		_pilot.start()
		look(_operator.facing(), -0.2)
	elif battery <= GOES_HOME_AT:
		return false
	_way = Vector3.ZERO
	_route.clear()
	return true


## Where it would watch this place from, or INF if it can't get there or not stay.
func spot_above(ground: Vector3) -> Vector3:
	var highest: float = _operator.global_position.y + CEILING_M
	var spot: Vector3 = Vector3(ground.x, minf(ground.y + kind.watches_from_m, highest), ground.z)
	return spot if ground.y < highest and _can_stay_at(spot) else Vector3.INF


func _can_stay_at(at: Vector3) -> bool:
	return at.distance_to(_operator.global_position) < kind.range_m * KEEPS_WITHIN and not Jammer.covers(at)


## From now on it watches from there. It finds its way by itself.
func watch(at: Vector3) -> void:
	if not is_along:
		return
	watches = at
	_route.clear()
	_until_plan = 0.0
	_stuck_seconds = 0.0
	if state == State.FLOWN or state == State.RETURNS and battery > GOES_HOME_AT:
		_way = Vector3.ZERO
		state = State.HOVERS


## As soon as it has what it takes.
func _set_out() -> void:
	if charge < LOWEST_BATTERY_TO_START and spares == 0:
		watches = Vector3.INF
		ran_out.emit()
	elif _can_stay_at(watches) and _take_off():
		_until_plan = 0.0
		state = State.HOVERS


## It stays where it is.
func let_go() -> void:
	if state == State.FLOWN:
		_way = Vector3.ZERO
		state = State.HOVERS


func come_home() -> void:
	watches = Vector3.INF
	_return()


func _return() -> void:
	if state == State.FLOWN or state == State.HOVERS:
		_until_plan = 0.0
		_stuck_seconds = 0.0
		state = State.RETURNS


func change_battery() -> void:
	if takes_battery():
		spares -= 1
		charge = 1.0


func takes_battery() -> bool:
	return is_along and state == State.PACKED and spares > 0 and charge < 1.0


## Whether whoever flies it on another computer can have got there from where it is.
func may_be_at(at: Vector3, leeway: float) -> bool:
	return (at.distance_to(_operator.global_position) < kind.range_m * leeway and at.y < _operator.global_position.y + CEILING_M * leeway
			and _operator.is_clear(global_position, at) and not Jammer.covers(at))


## Whether its speaker or its pulse would go off now. Only the speaker needs a place.
func may_use_module(at: Vector3) -> bool:
	return is_in_the_air() and ready_in == 0.0 and battery >= COSTS.get(module, INF) and (module != &"speaker" or global_position.distance_to(at) < CALLS_TO_M)


## A voice from over there, or nothing electric works around here for a while. Returns whether it did that.
func use_module(at: Vector3) -> bool:
	if not may_use_module(at):
		return false
	charge -= COSTS[module]
	show_module(at if module == &"speaker" else global_position)
	return true


## What comes of that, for everyone to see and hear, whoever decided about it.
func show_module(at: Vector3) -> void:
	ready_in = RECHARGES_SECONDS[module]
	if module == &"pulse":
		Pulse.set_off(_operator.get_parent(), at)
	else:
		Sounds.play(self, &"speaker", at, 0.0, VOICE_M / 3.0)
		SignalBus.sound_made.emit(at, VOICE_M, _operator)
	used_module.emit(at)


func has_thermal_camera() -> bool:
	return module == &"thermal_camera"


## Which way to fly, seen from where it looks: x to the right, y up, z back. Holds until it changes.
func steer(way: Vector3) -> void:
	_way = way


func look(yaw: float, pitch: float) -> void:
	_pitch = clampf(pitch, PITCH.x, PITCH.y)
	rotation.y = yaw


## Its eye and where that looks. For drawing, ask for the one `shown` on screen.
func sight(shown: bool = false) -> Transform3D:
	var at: Vector3 = _was_at.lerp(global_position, Engine.get_physics_interpolation_fraction()) if shown else global_position
	return Transform3D(Basis.from_euler(Vector3(_pitch, rotation.y, 0.0)), at + EYE.rotated(Vector3.UP, rotation.y))


func pitch() -> float:
	return _pitch


## How much of its range is used up, from 0 to 1.
func strain() -> float:
	return global_position.distance_to(_operator.global_position) / kind.range_m


## How far it sees by itself right now.
func sees_m() -> float:
	return _sees_more * (reach_m(kind, module, _climate.sight(), _climate.daylight()) if _climate else kind.sees_m)


## How far one of these sees with this module: `air` is what fog and rain leave of anybody's sight, and `light` goes from 0 at
## night to 1 at noon. Nothing of that is in the way of a thermal camera.
static func reach_m(kind_: Kind, module_: StringName, air: float, light: float) -> float:
	if module_ == &"thermal_camera":
		return kind_.sees_m
	return kind_.sees_m * air * (1.0 if module_ == &"night_camera" else lerpf(SEES_AT_NIGHT, 1.0, light))


## The same as a circle on the ground. The higher it is, the smaller that gets.
func sees_around_m(from: Vector3 = global_position) -> float:
	return sqrt(maxf(sees_m() ** 2 - height_m(from) ** 2, 0.0)) if is_in_the_air() or from != global_position else 0.0


func height_m(from: Vector3 = global_position) -> float:
	return from.y - _pilot.ground_below(from).y


## Whether a guard right below it would hear it.
func is_in_earshot() -> bool:
	return height_m() < kind.carries_m * (_climate.hearing() if _climate else 1.0)


## Whether no wall, roof or treetop is in between, nor any smoke, and no jammer hides what's there. From above, trees hide
## people, and from below they hide the drone. A thermal camera only minds jammers and what's solid.
func sees_past(from: Vector3, to: Vector3, by_warmth: bool = has_thermal_camera()) -> bool:
	return (not Jammer.covers(to) and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD if by_warmth else WORLD | TREETOPS)).is_empty()
			and (by_warmth or not SmokeCloud.hides(from, to)))


## The same from where it is, and a bush in between counts, too.
func can_see(point: Vector3) -> bool:
	var eye: Vector3 = sight().origin
	return sees_past(eye, point) and (has_thermal_camera() or DetectionComponent.through_foliage(get_world_3d().direct_space_state, eye, point) == 1.0)


func _physics_process(delta: float) -> void:
	if Turns.is_up(_turn, NOTES_EVERY_TICKS) and is_in_the_air() and not is_told and not global_position.is_equal_approx(_was_at):
		_pilot.remember(global_position)
	var has_moved: bool = not global_position.is_equal_approx(_was_at)
	_was_at = global_position
	ready_in = maxf(ready_in - delta, 0.0)
	if state == State.LOST:
		_fall(has_moved, delta)
		return
	if state == State.PACKED:
		if watches != Vector3.INF and not is_told:
			_set_out()
		return
	if is_told:
		if state == State.FLOWN:
			_fly(_way_ordered(), delta)
		_rotors.visible = is_in_the_air() and not _rotors.visible
		return
	if state != State.WAITS:
		charge = maxf(charge - delta / kind.battery_seconds, 0.0)
	_until_plan -= delta
	if _until_plan <= 0.0:
		_until_plan = PLANS_EVERY_SECONDS
		_plan()
	if state == State.WAITS and not _is_on_the_ground:
		_is_on_the_ground = move_and_collide(Vector3.DOWN * CLIMB_SPEED * delta) != null
	if not is_in_the_air():
		return
	_rotors.visible = not _rotors.visible
	_fly(_way_along(delta) if state == State.RETURNS or _route else _way_ordered(), delta)
	if Turns.is_up(_turn, LOOKS_EVERY_TICKS):
		_look_around()
	_until_hum -= delta
	if _until_hum <= 0.0:
		_until_hum = HUM_EVERY_SECONDS
		SignalBus.sound_made.emit(global_position, kind.carries_m, _operator)
		get_tree().call_group(&"guards", &"hear_drone", self)


func _fly(wanted: Vector3, delta: float) -> void:
	velocity = velocity.move_toward(wanted, ACCELERATION * delta)
	if velocity:
		move_and_slide()


## Where whoever steers it wants to go, as far as it may.
func _way_ordered() -> Vector3:
	var flat: Vector3 = Vector3(_way.x, 0.0, _way.z).limit_length().rotated(Vector3.UP, rotation.y) * kind.speed
	var wanted: Vector3 = flat + Vector3.UP * clampf(_way.y, -1.0, 1.0) * CLIMB_SPEED
	var home: Vector3 = global_position.direction_to(_operator.global_position)
	if strain() >= 1.0 and wanted.dot(home) < 0.0:
		# At the end of its range it only goes sideways or back.
		wanted = wanted.slide(home) + home
	wanted.y = minf(wanted.y, (_operator.global_position.y + CEILING_M - global_position.y) * 2.0)
	return Jammer.keep_off(global_position, wanted)


## Along its route, slowing down before each turn. At its end it comes down, or stays there to watch.
func _way_along(delta: float) -> Vector3:
	while _route and global_position.distance_to(_route[0]) < THERE_M:
		_route.remove_at(0)
	_stuck_seconds = _stuck_seconds + delta if _route and get_real_velocity().length() < STUCK_M_PER_S else 0.0
	if not _route or _stuck_seconds > STUCK_SECONDS:
		if state == State.RETURNS:
			_come_down()
		return Vector3.ZERO
	var to: Vector3 = _route[0] - global_position
	var flat: float = Vector2(to.x, to.z).length()
	if flat > 1.0:
		rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), TURN_SPEED * delta)
	var fast: Vector3 = to.normalized() * (sqrt(ACCELERATION * to.length()) + 0.3)
	return fast * minf(1.0, minf(kind.speed / maxf(Vector2(fast.x, fast.z).length(), 0.01), CLIMB_SPEED / maxf(absf(fast.y), 0.01)))


## Works out how long the way home takes, and whether it's time for it.
func _plan() -> void:
	var home: Operator = _home()
	if not home:
		return
	_pilot.ceiling = home.global_position.y + CEILING_M
	if home.global_position.distance_to(global_position) < PICKS_UP_M and state != State.FLOWN and state != State.HOVERS and home.is_clear(global_position, home.middle()):
		state = State.PACKED
		return
	var beside: Vector3 = _pilot.beside(home)
	match state:
		State.FLOWN, State.HOVERS:
			_way_home_seconds = _pilot.seconds_home(home.global_position, kind.speed, CLIMB_SPEED)
			if battery <= GOES_HOME_AT or state == State.HOVERS and strain() > 1.0:
				_return()
				# Or it wouldn't know where to go for a moment, and come down right there.
				_plan()
			elif state == State.HOVERS and watches != Vector3.INF and global_position.distance_to(watches) > THERE_M:
				_route = _pilot.way_to(watches)
		State.RETURNS:
			var hands: Vector3 = home.global_position + Vector3.UP * Autopilot.HANDS_M
			var place: Vector3 = beside if beside != Vector3.INF else hands
			if beside == Vector3.INF and not _pilot.is_clear(global_position, hands):
				place = _door_of(home)
			if Jammer.covers(place):
				place = _pilot.ground_below(Jammer.outside(place) + Vector3.UP * Autopilot.SKY_M) + Vector3.UP * Autopilot.HANDS_M / 2.0
			_route = _pilot.way_to(place)
			_way_home_seconds = _pilot.seconds_for(global_position, _route, kind.speed, CLIMB_SPEED)
		State.WAITS:
			# They've left by another door, or a jammer has stopped.
			if beside != Vector3.INF and battery > GOES_HOME_AT and not Jammer.covers(beside):
				_stuck_seconds = 0.0
				state = State.RETURNS
				_plan()


## Its operator, or whoever of the squad is closest once they're dead. Null if nobody's left.
func _home() -> Operator:
	if _operator.health.state != HealthComponent.State.DEAD:
		return _operator
	var nearest: Operator = null
	for one: Operator in get_tree().get_nodes_in_group(_operator.side):
		if not nearest or one.global_position.distance_to(global_position) < nearest.global_position.distance_to(global_position):
			nearest = one
	return nearest


## A little above the ground at the nearest way in to somebody. It only looks for another one once they've moved.
func _door_of(home: Operator) -> Vector3:
	if _door == Vector3.INF or _door_from.distance_to(home.global_position) > PICKS_UP_M:
		_door_from = home.global_position
		_door = _pilot.door_of(home)
	return (_door if _door != Vector3.INF else home.global_position) + Vector3.UP * Autopilot.HANDS_M / 2.0


func _come_down() -> void:
	velocity = Vector3.ZERO
	_route.clear()
	_is_on_the_ground = false
	_until_plan = 0.0
	state = State.WAITS


func _look_around() -> void:
	var reach: float = sees_m()
	for enemy: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		var tag: Taggable = enemy.get_node("Tag")
		if not tag.is_tagged and global_position.distance_to(enemy.middle()) < reach and can_see(enemy.middle()):
			tag.is_tagged = true
			marked.emit(enemy)
