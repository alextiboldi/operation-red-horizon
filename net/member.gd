class_name Member
extends RefCounted
## One person in a room, as their server knows them: the line to their page, whom they steer, and what they may do right
## now. A page can be hacked, so whatever it says about them has to be possible.

## With more junk than this, or more messages within a second, somebody is up to something.
const MOST_JUNK: int = 20
const MOST_PER_SECOND: int = 150
## People are shown this many ticks behind what their page says, because messages don't arrive evenly.
const LATE_TICKS: float = 4.0
## Faster than anyone runs. A slow connection can make up for this many metres at once.
const FASTEST_M_PER_S: float = 7.5
const MOST_LEEWAY_M: float = 8.0
const FIRST_LEEWAY_M: float = 2.0
## Someone who's down doesn't get any further than this.
const LYING_LEEWAY_M: float = 1.0
## Shots that got held up on the way arrive all at once, up to this many.
const MOST_SHOTS_AT_ONCE: float = 5.0
const EYE_M: float = 2.5
## How far off the server's own idea of someone's place can be from where they got hit on the shooter's screen.
const NEAR_MISS_M: float = 3.5
const NEAR_MISS_THING_M: float = 7.0
## A drone may seem to be so many times as fast as it can be.
const DRONE_LEEWAY: float = 1.15
## How much further away than it may be a drone can seem to be.
const RANGE_LEEWAY: float = 1.05
## News that nobody could read in time get lost, oldest first.
const MOST_EVENTS: int = 200


## A shot whose rounds are still on their way, on its shooter's page.
class Flight:
	extends RefCounted

	var data: WeaponData
	var from: Vector3
	var rounds: int
	var seconds_left: float = 2.5


var line: Line
## Which one of the four they've picked, from 0 to 3. Nobody else in the room has the same.
var number: int
## The last stage their page has built.
var loaded_run: int = -1
## What it counted there. See Roster.
var sizes: PackedInt32Array = []
var is_ready: bool = false
## What each of the four carries if it's up to them, in words. See Loadout. Empty until they've said so.
var gear: Array = []
## Whom they steer, or null.
var mind: SquadMate
## Whether they're at the controls. If not, the computer is.
var is_steering: bool = false
## Counts how often they were handed someone, or put back.
var turn: int = 0
## For how long they haven't said where they are.
var silent_seconds: float = 0.0
## How many times they've taken the controls of their drone, or minus that once they've let go or lost them.
var flight: int = 0
## What happened since the last news.
var events: Array[Array] = []
## What they last heard about the state of things, and about who goes where.
var told: PackedByteArray = []
var told_steps: PackedByteArray = []
## How many times they've changed a plan, as far as the room knows.
var planned: int = 0

var _clock: NetClock
var _puppet: Puppet
var _claimed: Vector3
var _last_tick: int
var _leeway_m: float
var _drone_leeway_m: float
var _shots: float = 0.0
var _flights: Array[Flight] = []
var _junk: int = 0
var _said: float = 0.0


func _init(line_: Line, number_: int) -> void:
	line = line_
	number = number_


func say(message: Array) -> void:
	line.send(Wire.write(message))


func tell(event: Array) -> void:
	events.append(event)
	if events.size() > MOST_EVENTS:
		events.remove_at(0)


## Counts a message. Returns whether they may go on like this.
func count(is_fine: bool) -> bool:
	_said += 1.0
	_junk += int(not is_fine)
	return _said <= MOST_PER_SECOND and _junk <= MOST_JUNK


## From here on they steer this one, who's at this place in the stage.
func take(whom: SquadMate, at: Vector3) -> void:
	mind = whom
	is_steering = true
	turn += 1
	silent_seconds = 0.0
	_clock = NetClock.new(LATE_TICKS)
	_puppet = Puppet.new(whom.operator)
	_claimed = at
	_last_tick = -1
	_leeway_m = FIRST_LEEWAY_M


func let_go() -> void:
	is_steering = false
	_stop_flying()
	_puppet.let_go()


func pass_time(delta: float) -> void:
	_said = maxf(_said - MOST_PER_SECOND * delta, 0.0)
	silent_seconds += delta
	for flight: Flight in _flights:
		flight.seconds_left -= delta
	_flights = _flights.filter(func(flight: Flight) -> bool: return flight.seconds_left > 0.0 and flight.rounds > 0)
	if not is_steering:
		return
	_drone_leeway_m = minf(_drone_leeway_m + Vector2(mind.operator.drone.kind.speed, Drone.CLIMB_SPEED).length() * DRONE_LEEWAY * delta, MOST_LEEWAY_M)
	_shots = minf(_shots + mind.operator.weapon.data.fire_rate / 60.0 * delta, MOST_SHOTS_AT_ONCE)
	if mind.operator.health.state == HealthComponent.State.UP:
		_leeway_m = minf(_leeway_m + FASTEST_M_PER_S * delta, MOST_LEEWAY_M)
	else:
		_leeway_m = minf(_leeway_m, LYING_LEEWAY_M)


## Moves their operator on. `origin` is where the stage is.
func carry(origin: Vector3) -> void:
	_clock.advance()
	_puppet.show_at(_clock.now, origin)


## Their page says how they are. Returns whether anyone could have got there, by themselves and around walls.
func claim(tick: int, look: Wire.Look, origin: Vector3) -> bool:
	if tick <= _last_tick:
		return true
	var way: Vector3 = look.at - _claimed
	# Falling is free.
	_leeway_m -= Vector2(way.x, way.z).length() + maxf(way.y, 0.0)
	var chest: Vector3 = origin + Vector3.UP * Operator.HEIGHT[look.stance] / 2.0
	if _leeway_m < 0.0 or not mind.operator.is_clear(chest + _claimed, chest + look.at):
		return false
	_claimed = look.at
	_last_tick = tick
	_clock.hear(tick)
	_puppet.hear(tick, look)
	return true


## Their page says that they fly their drone for the so many-th time, and where it is by now. 0 is not at all.
func fly(number_: int, at: Vector3) -> void:
	var drone: Drone = mind.operator.drone
	if number_ > absi(flight):
		flight = number_ if drone.fly() else -number_
		_drone_leeway_m = minf(_drone_leeway_m, FIRST_LEEWAY_M)
	if flight <= 0:
		return
	_drone_leeway_m -= at.distance_to(drone.global_position)
	if number_ != flight or drone.state != Drone.State.FLOWN or _drone_leeway_m < 0.0 or not drone.may_be_at(at, RANGE_LEEWAY):
		_stop_flying()
	else:
		drone.global_position = at


## It stays where it was last.
func _stop_flying() -> void:
	if flight > 0:
		flight = -flight
		mind.operator.drone.let_go()


## Whether they could have fired from there just now. If so, that's one shot less.
func may_shoot(from: Vector3) -> bool:
	var one: Operator = mind.operator
	if one.health.state != HealthComponent.State.UP or _shots < 1.0 or from.distance_to(one.sight().origin) > EYE_M:
		return false
	_shots -= 1.0
	var flight: Flight = Flight.new()
	flight.data = one.weapon.data
	flight.from = from
	flight.rounds = flight.data.pellets
	_flights.append(flight)
	return true


## Whether one of these can have left their hand there, this fast.
func may_throw(kind: StringName, from: Vector3, velocity: Vector3) -> bool:
	var one: Operator = mind.operator
	return (one.health.state == HealthComponent.State.UP and one.pack.get(kind, 0) > 0 and from.distance_to(one.sight().origin) < EYE_M
			and velocity.length() < (Grenade.LAUNCHED_M_PER_S + 0.5 if kind == Grenade.LAUNCHED else Grenade.FASTEST_M_PER_S))


## The shot that hit someone, or something, there. Null if none could have.
func shot_that_hit(health: HealthComponent, at: Vector3) -> WeaponData:
	var is_person: bool = health.get_parent() is Operator
	if at.distance_to(health.middle()) > (NEAR_MISS_M if is_person else NEAR_MISS_THING_M):
		return null
	for flight: Flight in _flights:
		if flight.rounds > 0 and flight.from.distance_to(at) < Bullet.RANGE_M and mind.operator.is_clear(flight.from, at.move_toward(flight.from, 0.5)):
			flight.rounds -= 1
			return flight.data
	return null
