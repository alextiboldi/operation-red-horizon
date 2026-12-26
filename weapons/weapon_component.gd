class_name WeaponComponent
extends Node3D
## One weapon of an operator: its rounds, its rhythm, and the bullets it sends.

## Recoil in degrees: x is sideways, y is up.
signal fired(kick: Vector2)
signal hit(what: Object, at: Vector3)

const BULLET: PackedScene = preload("res://weapons/bullet.tscn")
## Sideways kick, as a share of the upward kick.
const SIDE_KICK: float = 0.3
const SIDE_ON_PER_M: float = 2.0
## A suppressed shot is as loud as it was recorded up to here.
const QUIET_M: float = 8.0
const HANDLING_LOUD_M: float = 2.5
## The new magazine goes in when this share of the time is left.
const MAGAZINE_IN: float = 0.4
const WORLD: int = 1
## What the rounds of either side look like in flight, and how much less there is to see of a suppressed one.
const OUR_TRACE: Color = Color(0.45, 0.95, 1.0)
const THEIR_TRACE: Color = Color(1.0, 0.26, 0.1)
const QUIET_TRACE: float = 0.3
const TRACE_M: float = 60.0

@export var data: WeaponData

var rounds: int = 0
var spare_rounds: int = 0
var reload_left: float = 0.0
## Its scope shows things as they are for now, if it can do that.
var is_zoomed_out: bool = false
var model: Node3D
## The shooter's own hitboxes, which its bullets pass through.
var own: Array[RID] = []

## Where the wrists go, right hand first.
var grips: Array[Node3D] = []
## The weapon as seen from its rear sight, and from the wrist of the hand on its grip.
var from_sight: Transform3D
var from_right_hand: Transform3D
## How far the chest turns to hold it up, in radians. A hand further forward brings its shoulder along.
var side_on: float

var _animations: AnimationPlayer
var _until_next: float = 0.0
var _burst: int = 0
var _was_released: bool = true
var _muzzle: Vector3


func _ready() -> void:
	rounds = data.magazine_size
	fill_up()
	model = Gunsmith.assemble(data)
	add_child(model)
	grips = [model.get_node("RightHand"), model.get_node("LeftHand")]
	from_right_hand = grips[0].transform.affine_inverse()
	side_on = (grips[1].position.z - grips[0].position.z) * SIDE_ON_PER_M
	from_sight = (model.get_node("Sight") as Node3D).transform.affine_inverse()
	_muzzle = (model.get_node("Muzzle") as Node3D).position
	_animations = model.get_node("AnimationPlayer")


## All the spare magazines it comes with.
func fill_up() -> void:
	spare_rounds = data.magazine_size * data.spare_magazines


func reload() -> void:
	if reload_left <= 0.0 and rounds < data.magazine_size and spare_rounds > 0:
		show_reload()


## Whether or not there's anything to reload with.
func show_reload() -> void:
	reload_left = data.reload_seconds
	_handle(&"reload_out")
	_animations.play(&"reload", -1.0, 1.0 / data.reload_seconds)


func cancel_reload() -> void:
	reload_left = 0.0
	_animations.play(&"RESET")


## Whether its barrel would stick out in front of this eye without going into a wall.
func has_room(eye: Transform3D) -> bool:
	var barrel: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye.origin, muzzle_at(eye), WORLD)
	return get_world_3d().direct_space_state.intersect_ray(barrel).is_empty()


## Runs the weapon for one physics tick. `eye` looks along the sights, and `is_ready` when they are up.
func work(trigger: bool, is_ready: bool, eye: Transform3D, delta: float) -> void:
	_until_next -= delta
	if reload_left > 0.0:
		var in_at: float = data.reload_seconds * MAGAZINE_IN
		if reload_left > in_at and reload_left - delta <= in_at:
			_handle(&"reload_in")
		reload_left -= delta
		if reload_left <= 0.0:
			_handle(&"reload_bolt")
			var taken: int = mini(data.magazine_size - rounds, spare_rounds)
			rounds += taken
			spare_rounds -= taken
	if not trigger:
		_was_released = true
		_burst = 0
	elif is_ready and _until_next <= 0.0 and rounds > 0 and reload_left <= 0.0 and (data.automatic or _was_released):
		shoot(eye)
		_was_released = false
		# Carrying over the part of a tick it was late keeps the rate exact.
		_until_next = maxf(_until_next, -delta) + 60.0 / data.fire_rate
	elif is_ready and rounds == 0 and reload_left <= 0.0 and _was_released:
		_handle(&"dry_fire")
		_was_released = false


## How much closer things look through its sights right now.
func magnifies() -> float:
	return 1.0 if is_zoomed_out else data.magnification


## For whoever has their eye at the scope: that fills the whole view, unless it's zoomed out. Then only the scope isn't there.
func show_from_behind(is_scoped: bool) -> void:
	model.visible = not is_scoped or is_zoomed_out
	var optic: Node3D = model.get_node_or_null("Optic") if data.zooms_out else null
	if optic:
		optic.visible = not is_scoped


func zoom() -> void:
	if data.zooms_out:
		is_zoomed_out = not is_zoomed_out
		_handle(&"dry_fire")


func _handle(sound: StringName) -> void:
	Sounds.play(self, sound, (get_parent() as Node3D).global_position, -6.0, HANDLING_LOUD_M)


## One shot along this eye. Without `flies`, somebody else works out what its rounds hit.
##
## Rounds start at the eye instead of the muzzle, or they'd pass through someone who is closer than the barrel is long.
func shoot(eye: Transform3D, flies: bool = true) -> void:
	var muzzle: Vector3 = muzzle_at(eye)
	var direction: Vector3 = -eye.basis.z
	var shooter: Operator = get_parent()
	var trace: Color = Color(OUR_TRACE if shooter.side == Operator.SQUAD else THEIR_TRACE, QUIET_TRACE if data.is_suppressed else 1.0)
	if not flies:
		var way: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + direction * TRACE_M, WORLD)
		var end: Vector3 = get_world_3d().direct_space_state.intersect_ray(way).get("position", way.to)
		get_tree().call_group(&"tracers", &"add", muzzle, end, trace)
		Bullet.pass_heads(shooter, eye.origin, end)
	for i: int in data.pellets if flies else 0:
		var astray: Vector2 = Vector2.from_angle(randf() * TAU) * sqrt(randf()) * deg_to_rad(data.spread_degrees / 2.0)
		var bullet: Bullet = BULLET.instantiate()
		bullet.hit.connect(hit.emit)
		bullet.by = shooter
		bullet.trace = trace
		bullet.trace_from = muzzle
		add_child(bullet)
		bullet.launch(data, eye.origin, direction.rotated(eye.basis.x, data.elevation() + astray.y).rotated(eye.basis.y, astray.x), own)

	SignalBus.sound_made.emit(muzzle, data.audible_radius, shooter)
	Sounds.play(self, StringName(data.sound + "_quiet") if data.is_suppressed else data.sound, muzzle, 0.0, QUIET_M if data.is_suppressed else Sounds.LOUD_M)
	if not data.is_suppressed:
		get_tree().call_group(&"flashes", &"add", muzzle, direction)

	rounds -= 1
	var kick: float = data.kick(_burst, shooter.stance == Operator.Stance.PRONE)
	_burst += 1
	fired.emit(Vector2(randf_range(-SIDE_KICK, SIDE_KICK) * kick, kick))


## Where the end of the barrel is with the weapon at this eye.
func muzzle_at(eye: Transform3D) -> Vector3:
	return eye * from_sight * _muzzle
