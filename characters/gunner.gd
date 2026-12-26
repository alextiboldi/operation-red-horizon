class_name Gunner
extends Node
## Head and trigger finger of everyone whom no player steers. It turns no faster than a person would, and shoots
## in short bursts, each a little off and closer the longer it has had to settle on its target.

const EVERY_TICKS: int = 8
const BURST_SECONDS: Vector2 = Vector2(0.2, 0.6)
## The same for someone who's trained, with so many rounds in it or with quick single shots.
const LONG_BURST_SECONDS: Vector2 = Vector2(1.2, 2.4)
const MANY_ROUNDS: int = 60
## Through a scope, someone who's trained waits until they're no further off than this, but never longer than they need
## to settle.
const SURE_M: float = 0.35
const SETTLE_SECONDS: float = 3.5
## Someone who sprints is harder to hit, and nobody shoots well while running.
const SPRINTER_ERROR: float = 1.8
const RUNNING_ERROR: float = 1.8
const RUNNING_M_PER_S: float = 2.0
const NEW_COVER_SECONDS: float = 6.0
## With someone this close, hiding is pointless.
const TOO_CLOSE_M: float = 8.0
## Behind cover it stands up to shoot for this long, then ducks for this long.
const PEEK_SECONDS: float = 2.6
const DUCK_SECONDS: float = 1.6
## A round that misses can still hit someone this far away.
const STRAY_M: float = 120.0
const ELBOW_ROOM_M: float = 0.5
## With a friend in the line of fire for so long, it steps aside, to the first of these places that will do. They're
## metres to the left, and to the right if negative.
const BLOCKED_SECONDS: float = 1.5
const STEPS_ASIDE_M: Array[float] = [2.0, -2.0, 4.0, -4.0]
const OVERHEAD_M: float = 2.1
## The share of the recoil it doesn't manage to hold, and how soon someone who's trained has pulled that back down. Without
## that, all but the first rounds of a long burst would go over everybody's head.
const CLIMB: float = 0.4
const PULLS_DOWN_SECONDS: float = 0.12
## With single shots through a scope, someone who's trained goes for the head from up to here, unless the next round is ready
## sooner than this. Then two to the body are faster.
const HEAD_WITHIN_M: float = 120.0
const SLOW_SECONDS: float = 0.5
## A shot it takes its time for may be off by this much, in radians.
const ON_TARGET: float = 0.004
## Nobody aims straight up.
const STEEPEST: float = 1.5

## How far off its first burst can go, and how far once it has settled, in degrees.
@export var first_error: float = 4.5
@export var settled_error: float = 1.3
## Someone who suddenly turns up closer than this startles it, so at first its rounds miss by as much as from this far.
@export var startled_within_m: float = 10.0
## Knows what each weapon is good for: long bursts with a machine gun, and single shots through a scope, which are better
## aimed.
@export var is_trained: bool = false
## Between bursts, from this long to that long.
@export var pause_seconds: Vector2 = Vector2(0.4, 1.1)

## The point it wants to look at.
var gaze: Vector3
## In radians per second.
var turn_speed: float = 2.5
## Fires bursts while this is on.
var wants_fire: bool = false
## Whom it shoots at. Without anyone, it only looks.
var target: Operator:
	set(value):
		if value != target:
			settled_seconds = 0.0
		target = value
var settled_seconds: float = 0.0
## Without a target, its rounds go this far around where it looks.
var strays_m: float = 0.0
## One more round, at the next tick.
var owes_a_shot: bool = false
## Its own dice, so that a test can know what they'll show.
var luck: RandomNumberGenerator = RandomNumberGenerator.new()

## The direction it looks in by now: yaw, then pitch.
var _look: Vector2
## How far off this burst is, and how far it has climbed since.
var _error: Vector2 = Vector2.ZERO
var _climb: Vector2 = Vector2.ZERO
var _is_bursting: bool = false
var _burst_left: float = 0.0
var _until_cover: float = 0.0
var _cover_seconds: float = 0.0
var _is_behind_cover: bool = false
var _blocked_seconds: float = 0.0
var _is_awake: bool = false

@onready var _operator: Operator = get_parent()


func yaw() -> float:
	return _look.x


## Starts from where its operator looks right now.
func wake_up() -> void:
	gaze = _operator.aim_at
	_look = _direction((gaze - _operator.global_position) * Vector3(1.0, 0.0, 1.0))


## Looks where it's going, a little to the left and right on the way.
func look_ahead(seconds: float) -> void:
	var way: Vector3 = _operator.velocity * Vector3(1.0, 0.0, 1.0)
	if way.length() > 0.2:
		gaze = _operator.sight().origin + way.normalized().rotated(Vector3.UP, sin(seconds * 0.9) * 0.4) * 10.0


## Looks that way, and to both sides of it.
func look_around(around: float, seconds: float, width: float = 0.8) -> void:
	look_at(_operator.sight().origin + Vector3.FORWARD.rotated(Vector3.UP, around) * 10.0, seconds, width)


## Looks at this point, and to both sides of it.
func look_at(point: Vector3, seconds: float, width: float) -> void:
	var eye: Vector3 = _operator.sight().origin
	gaze = eye + (point - eye).rotated(Vector3.UP, sin(seconds * 0.7) * width)


## Takes aim at someone's head without any error, for a single shot. Bullets take a moment to arrive.
func aim_true(at: Operator) -> void:
	target = null
	var head: Vector3 = at.body.head()
	var data: WeaponData = _operator.weapon.data
	var distance: float = _operator.sight().origin.distance_to(head)
	gaze = head + at.velocity * distance / data.muzzle_velocity + Vector3.DOWN * data.height_at(distance)


## Where to hit someone: in the middle, unless that's behind cover or a vest that stops its rounds, or it can do better.
func best_spot(enemy: Operator) -> Vector3:
	var eye: Vector3 = _operator.sight().origin
	var data: WeaponData = _operator.weapon.data
	if enemy.health.stops(data):
		return enemy.body.head()
	if is_trained and data.magnification > 1.0 and _is_slow(data) and eye.distance_to(enemy.body.head()) < HEAD_WITHIN_M and _operator.is_clear(eye, enemy.body.head()):
		return enemy.body.head()
	return enemy.middle() if _operator.is_clear(eye, enemy.middle()) else enemy.sight().origin


## Whether every round has to count.
func _is_slow(data: WeaponData) -> bool:
	return 60.0 / data.fire_rate > SLOW_SECONDS


func is_on_target() -> bool:
	var eye: Vector3 = _operator.sight().origin
	return _operator.raised >= 1.0 and (gaze - eye).angle_to(_operator.aim_at - eye) < ON_TARGET


## Finds something to hide behind that isn't further away than `within_m`, then takes turns shooting over it and ducking.
## `threat` is the eye it hides from.
func fight_from_cover(path: Pathfinder, threat: Vector3, seconds: float, may_move: bool = true, within_m: float = INF) -> void:
	_cover_seconds += seconds
	_until_cover -= seconds
	if _until_cover <= 0.0 and may_move:
		_until_cover = NEW_COVER_SECONDS * luck.randf_range(0.8, 1.4)
		var cover: Vector3 = path.cover_from(threat, within_m)
		_is_behind_cover = cover != Vector3.INF
		if _is_behind_cover and cover.distance_to(_operator.global_position) > 0.8:
			path.go(cover)
	_blocked_seconds = _blocked_seconds + seconds if may_move and path.is_there() and not is_line_free() else 0.0
	if _blocked_seconds > BLOCKED_SECONDS:
		_blocked_seconds = 0.0
		_step_aside(path, threat)
	var is_reloading: bool = _operator.weapon.reload_left > 0.0
	var is_close: bool = _operator.global_position.distance_to(threat) < TOO_CLOSE_M
	var ducks: bool = _is_behind_cover and path.is_there() and not is_close and (is_reloading or fmod(_cover_seconds, PEEK_SECONDS + DUCK_SECONDS) > PEEK_SECONDS)
	# With nothing to hide behind, it makes itself small.
	var kneels: bool = not _is_behind_cover and path.is_there() and not is_close and _operator.is_clear(_operator.global_position + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH], threat)
	_operator.take_stance(Operator.Stance.CROUCH if ducks or kneels else Operator.Stance.STAND)
	_operator.aiming = path.is_there()
	wants_fire = path.is_there()


## Whether it only sees nobody because it ducks, or goes where it can.
func is_hiding(path: Pathfinder) -> bool:
	return _is_behind_cover and (_operator.stance == Operator.Stance.CROUCH or not path.is_there())


func _step_aside(path: Pathfinder, threat: Vector3) -> void:
	var here: Vector3 = _operator.global_position
	var left: Vector3 = Vector3.UP.cross(here.direction_to(threat)).normalized()
	for away: float in STEPS_ASIDE_M:
		var ground: Vector3 = path.ground_at(here + left * away)
		var place: Vector3 = path.stand_at(ground) if ground != Vector3.INF else Vector3.INF
		var eye: Vector3 = place + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH]
		if place != Vector3.INF and _operator.is_clear(eye, threat) and is_free_of_friends(eye, threat):
			_is_behind_cover = false
			path.go(place)
			return


## Starts over with looking for cover, this soon.
func new_fight(seconds: float) -> void:
	_until_cover = seconds
	_is_behind_cover = false


## Takes a moment before the next burst, and aims anew for that.
func aim_again() -> void:
	_is_bursting = true
	_burst_left = 0.0


## One round, at the next tick.
func shoot_once() -> void:
	owes_a_shot = true


## Whether none of its own are close to the line of fire, in front of the target or behind it. That leaves room for
## someone who gets up from behind cover at the wrong moment. Bullets can't hurt those who are down.
func is_line_free() -> bool:
	return is_free_of_friends(_operator.sight().origin, _operator.aim_at)


## The same for a shot from another place.
func is_free_of_friends(eye: Vector3, at: Vector3) -> bool:
	var way: Vector3 = eye.direction_to(at)
	var spread: float = tan(deg_to_rad(_operator.weapon.data.spread_degrees / 2.0))
	for friend: Operator in get_tree().get_nodes_in_group(_operator.side):
		var to: Vector3 = friend.global_position - eye
		var along: float = to.dot(way)
		if friend == _operator or friend.health.state != HealthComponent.State.UP or along < 0.0 or along > STRAY_M:
			continue
		# From their feet to where the line passes them.
		var past: Vector3 = way * along - to
		if Vector2(past.x, past.z).length() < ELBOW_ROOM_M + spread * along and past.y > 0.0 and past.y < OVERHEAD_M and _operator.is_clear(eye, friend.middle()):
			return false
	return true


func _physics_process(delta: float) -> void:
	if _operator.health.state != HealthComponent.State.UP:
		_operator.trigger = false
		_operator.alert = false
		wants_fire = false
		return
	if not _is_awake:
		# Not in _ready(), because whoever puts it into a level only then says where it should look.
		_is_awake = true
		wake_up()
		_operator.fired.connect(func(kick: Vector2) -> void: _climb += Vector2(deg_to_rad(kick.x), deg_to_rad(kick.y)) * CLIMB)
	if is_trained:
		_climb *= exp(-delta / PULLS_DOWN_SECONDS)
	# In this order, because the operator fires before the next _turn(). The first round of a burst would still go where the
	# last one went.
	_shoot(delta)
	_turn(delta)


func _direction(to: Vector3) -> Vector2:
	return Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _turn(delta: float) -> void:
	var eye: Vector3 = _operator.sight().origin
	var to: Vector3 = gaze - eye
	var wanted: Vector2 = _direction(to) + (_error + _climb if target or strays_m > 0.0 else Vector2.ZERO)
	wanted.y = clampf(wanted.y, -STEEPEST, STEEPEST)
	_look = Vector2(rotate_toward(_look.x, wanted.x, turn_speed * delta), move_toward(_look.y, wanted.y, turn_speed * delta))
	_operator.aim_at = eye + Vector3.FORWARD.rotated(Vector3.RIGHT, _look.y).rotated(Vector3.UP, _look.x) * maxf(to.length(), 2.0)


func _shoot(delta: float) -> void:
	var weapon: WeaponComponent = _operator.weapon
	if weapon.rounds == 0:
		# Nobody wants to watch the computer look for ammunition.
		weapon.spare_rounds = weapon.data.magazine_size
		_operator.reload()
	settled_seconds += delta
	_burst_left -= delta
	if _burst_left <= 0.0:
		var settled: float = minf(settled_seconds / SETTLE_SECONDS, 1.0)
		var distance: float = _operator.sight().origin.distance_to(gaze)
		var scope: float = weapon.data.magnification if is_trained else 1.0
		var error: float = rad_to_deg(atan(strays_m / distance)) if strays_m > 0.0 else lerpf(first_error * maxf(startled_within_m / distance, 1.0), settled_error / scope, settled)
		_is_bursting = not _is_bursting and (scope == 1.0 or not _is_slow(weapon.data) or settled == 1.0 or deg_to_rad(error) * distance < SURE_M)
		var length: Vector2 = pause_seconds if not _is_bursting else LONG_BURST_SECONDS if is_trained and (weapon.data.magazine_size >= MANY_ROUNDS or not weapon.data.automatic and not _is_slow(weapon.data)) else BURST_SECONDS
		_burst_left = luck.randf_range(length.x, length.y)
		if is_instance_valid(target) and target.is_sprinting:
			error *= SPRINTER_ERROR
		if _operator.velocity.length() > RUNNING_M_PER_S:
			error *= RUNNING_ERROR
		_error = Vector2.from_angle(luck.randf() * TAU) * luck.randf() * deg_to_rad(error)
		_climb = Vector2.ZERO
	_operator.alert = wants_fire
	# Not before the weapon is up, or the operator would still fire that shot later, whoever stands there by then. A trained
	# finger lets go in between when each pull is only one round.
	var lets_go: bool = is_trained and not weapon.data.automatic and _operator.trigger
	_operator.trigger = _operator.raised >= 1.0 and (owes_a_shot or (wants_fire and _is_bursting and not lets_go and is_line_free()))
	owes_a_shot = false
