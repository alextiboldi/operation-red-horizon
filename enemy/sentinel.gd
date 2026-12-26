class_name Sentinel
extends Device
## One of Red Horizon's drones. It flies its round, and looks at whoever gets into its light. After a moment it's sure. Then it
## follows them and tells the guards around there where they are, until it has lost them.
##
## It only takes a few rounds. A pulse brings it down for a while, and without the uplink on the ridge none of them fly.

## It's sure that this is somebody of the squad, and calls the guards. As long as it sees them, it does that again and again.
signal saw(someone: Operator)

const SIZE: Vector3 = Vector3(0.9, 0.5, 0.9)
const TOUGHNESS: float = 80.0
const SPEED: float = 4.0
const FOLLOWS_SPEED: float = 7.0
const ACCELERATION: float = 6.0
## Closer than this to where it's going, it slows down, and this close it's there.
const SLOWS_M: float = 4.0
const THERE_M: float = 0.5
## It sees somebody who walks upright by day from this far away, but only within this angle around where its light points.
## From its usual height, whoever lies still is too hard to make out.
const SEES_M: float = 40.0
const CONE: float = deg_to_rad(34.0)
const LOOKS_EVERY_TICKS: int = 8
## On its way it looks ahead by this many seconds.
const AHEAD_SECONDS: float = 1.2
const TURNS_PER_SECOND: float = 2.5
## Above somebody it stays this far to one side of them.
const BESIDE_M: float = 7.0
## Where it has lost somebody, it stays for so long.
const WAITS_SECONDS: float = 6.0
const CALLS_EVERY_SECONDS: float = 3.0
## Everyone this close to them comes. No machine drowns that out, because it goes over the radio.
const CALLS_M: float = 40.0
const LIGHT_M: float = 24.0
const BEAM_M: float = 15.0
const COLOR: Color = Color(1.0, 0.2, 0.08)
const BUZZ_M: float = 60.0
const CALL_LOUD_M: float = 30.0
const WORLD: int = 1

## Where it flies, one point after the other and then from the start again, as seen from its garrison.
var route: PackedVector3Array = []
## How sure it is of each of the squad, from 0 to 1.
var noticed: Dictionary[Operator, float] = {}
## Whom it has seen, for as long as it stays with them. Null most of the time.
var follows: Operator:
	set(value):
		if value and not follows and is_inside_tree():
			Sounds.play(self, &"sentinel_call", global_position, 0.0, CALL_LOUD_M)
		follows = value
		if follows:
			_seen_at = follows.global_position
## A server decides where it flies and what it sees.
var is_told: bool = false
## Whether the squad knows of it.
var is_known: bool:
	get: return _tag.is_tagged
	set(value): _tag.is_tagged = value

var _next: int = 0
var _velocity: Vector3 = Vector3.ZERO
var _was_at: Vector3
## Where it last saw whoever it follows, and how long ago.
var _seen_at: Vector3
var _unseen_seconds: float = 0.0
var _until_call: float = 0.0
## Where its light points.
var _way: Vector3 = Vector3.DOWN
var _has_power: bool = true
var _is_on_the_ground: bool = false
var _turn: int = Turns.take(&"eyes")
var _lamp: Lamp = Lamp.new(CONE)
var _rotors: MeshInstance3D = MeshInstance3D.new()
var _buzz: AudioStreamPlayer3D

@onready var _garrison: Garrison = Garrison.of(self)
@onready var _climate: Climate = Climate.of(self)


func _init() -> void:
	super("sentinel", SIZE, TOUGHNESS, "", INF, Taggable.Kind.SENTINEL, true)
	# Nobody can reach it, and nothing bumps into it. Rounds look for its hitbox.
	_switch.enabled = false
	collision_layer = 0
	var model: Node = (load(Prop.FOLDER % "sentinel") as PackedScene).instantiate()
	_rotors.mesh = (model.find_child("Rotors", true, false) as MeshInstance3D).mesh
	_rotors.position = (model.find_child("Rotors", true, false) as Node3D).position + Vector3.DOWN * SIZE.y / 2.0
	model.free()
	add_child(_rotors)
	_lamp.reach_m = LIGHT_M
	_lamp.color = COLOR
	add_child(_lamp)
	_lamp.shine(Vector3.FORWARD * SIZE.y / 2.0, Vector3.FORWARD * BEAM_M, BEAM_M * tan(CONE))


func _ready() -> void:
	add_to_group(&"sentinels")
	position = route[0]
	_was_at = global_position
	_turn_light(1.0)
	_next = 1 % route.size()
	_buzz = Sounds.loop(self, &"sentinel_buzz", BUZZ_M)


## Those that fly somewhere below this node.
static func all_of(root: Node) -> Array[Sentinel]:
	var all: Array[Sentinel] = []
	all.assign(root.get_tree().get_nodes_in_group(&"sentinels").filter(root.is_ancestor_of))
	return all


## Nobody steers it, so it never took off.
func stay_down() -> void:
	if works:
		works = false
		vanish()
		_tag.clear()
		_go_dark()
		_is_on_the_ground = true


func stop() -> void:
	if not works:
		return
	super()
	_go_dark()
	Drone.crash(self)


func _go_dark() -> void:
	_lamp.is_on = false
	_buzz.stop()
	_rotors.show()
	follows = null
	noticed.clear()
	remove_from_group(&"sentinels")


## It might fly to where a pulse went off a while ago.
func _feel_power() -> void:
	_has_power = not Pulse.covers(global_position)
	_lamp.feel_power()
	_buzz.stream_paused = not _has_power
	if not _has_power:
		follows = null
		noticed.clear()


func _physics_process(delta: float) -> void:
	if not works:
		_fall(delta)
		return
	_rotors.visible = not _has_power or not _rotors.visible
	if Turns.is_up(_turn, LOOKS_EVERY_TICKS):
		_feel_power()
		if _has_power and not is_told:
			_look(LOOKS_EVERY_TICKS * delta)
	if is_told:
		_velocity = (global_position - _was_at) / delta
		if follows:
			_seen_at = follows.global_position
	else:
		_fly(delta)
	_was_at = global_position
	_turn_light(delta)


## Without power it sinks, and stays where it lands.
func _fly(delta: float) -> void:
	var to: Vector3 = _goal() - global_position if _has_power else Vector3.DOWN * SLOWS_M
	if _has_power and not follows and to.length() < THERE_M:
		_next = (_next + 1) % route.size()
	if _has_power and to.y > SLOWS_M:
		# From where it landed it goes straight up, or it would end up below a roof.
		to = Vector3.UP * SLOWS_M
	_velocity = _velocity.move_toward(to.limit_length(SLOWS_M) / SLOWS_M * (FOLLOWS_SPEED if follows else SPEED), ACCELERATION * delta)
	# Over whatever is in the way. Without power, that's the ground.
	if move_and_collide(_velocity * delta):
		_velocity = Vector3.UP * SPEED if _has_power else Vector3.ZERO


## The next point of its round, or a place above whoever it follows.
func _goal() -> Vector3:
	var next: Vector3 = _garrison.to_global(route[_next]) if _garrison else route[_next]
	if not follows:
		return next
	var aside: Vector3 = (global_position - _seen_at) * Vector3(1.0, 0.0, 1.0)
	return Vector3(_seen_at.x, next.y, _seen_at.z) + aside.limit_length(BESIDE_M)


func _turn_light(delta: float) -> void:
	var wanted: Vector3 = _seen_at + Vector3.UP - global_position if follows else Vector3.DOWN * BEAM_M + _velocity * Vector3(1.0, 0.0, 1.0) * AHEAD_SECONDS
	_way = _way.lerp(wanted.normalized(), minf(TURNS_PER_SECOND * delta, 1.0)).normalized()
	_lamp.global_basis = Basis(Quaternion(Vector3.FORWARD, _way))


func _look(seconds: float) -> void:
	var now: Dictionary[Operator, float] = {}
	var closest: Operator = null
	for one: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		var clarity: float = _clarity_of(one)
		now[one] = DetectionComponent.surer(noticed.get(one, 0.0), clarity, seconds)
		if clarity > 0.0 and now[one] >= 1.0 and (not closest or _is_closer(one, closest)):
			closest = one
	noticed = now
	_until_call -= seconds
	_unseen_seconds = 0.0 if closest else _unseen_seconds + seconds
	if closest:
		follows = closest
		if _until_call <= 0.0:
			_call()
	elif _unseen_seconds > WAITS_SECONDS:
		follows = null


func _is_closer(one: Operator, other: Operator) -> bool:
	return global_position.distance_to(one.global_position) < global_position.distance_to(other.global_position)


## How clearly it sees this one right now, from 0 to 1.
func _clarity_of(one: Operator) -> float:
	var point: Vector3 = one.middle()
	var distance: float = global_position.distance_to(point)
	var reach: float = SEES_M * one.exposure.value * (_climate.sight() if _climate else 1.0)
	if one.health.state != HealthComponent.State.UP or distance > reach or _way.angle_to(point - global_position) > CONE or SmokeCloud.hides(global_position, point):
		return 0.0
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, point, WORLD | Drone.TREETOPS)).is_empty():
		return 0.0
	reach *= DetectionComponent.through_foliage(space, global_position, point)
	return maxf(1.0 - distance / reach, 0.0) if reach > 0.0 else 0.0


func _call() -> void:
	_until_call = CALLS_EVERY_SECONDS
	if _garrison:
		_garrison.saw(_seen_at)
		_garrison.tell(_seen_at, _seen_at, CALLS_M)
	saw.emit(follows)


func _fall(delta: float) -> void:
	if _is_on_the_ground:
		return
	_velocity += Vector3.DOWN * WeaponData.GRAVITY * delta
	rotate_object_local(Vector3(1.0, 0.3, 0.6).normalized(), Drone.TUMBLES * delta)
	var hit: KinematicCollision3D = move_and_collide(_velocity * delta)
	if hit and hit.get_normal().y > 0.5:
		_is_on_the_ground = true
		Sounds.play(self, &"grenade_clatter", global_position, 0.0, Drone.LANDS_LOUD_M)
		if _garrison:
			_garrison.send_one_to(global_position)
	elif hit:
		_velocity = _velocity.slide(hit.get_normal())
