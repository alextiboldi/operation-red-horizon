class_name EnemyAI
extends Node
## Decides what a guard does about what its eyes, its ears and its garrison tell it.
##
## PATROL: walks its route, or stays at its post and looks around.
## SUSPICIOUS: half saw or heard something. It stares, walks over, and gives up when nothing is there.
## SEARCHING: knows that someone is around. It runs to where they were, then combs the area until it calms down.
## COMBAT: sees someone, or did a moment ago.

signal changed_state(from: State)

enum State { PATROL, SUSPICIOUS, SEARCHING, COMBAT }
## What the garrison wants it to do in a fight.
enum Role { HOLD, FLANK, RADIO, ALARM, FLEE }

const EVERY_TICKS: int = 8
## Share of full speed.
const STROLL: float = 0.36
## How sure its eyes must be to go and look, and to open fire. On alert, half as sure will do.
const HALF_SURE: float = 0.35
const SURE: float = 1.0
const SURE_ON_ALERT: float = 0.5
## How alert someone is who has heard of trouble elsewhere.
const READY: float = 1.25
const ALERTNESS: Dictionary[State, float] = {State.PATROL: 1.0, State.SUSPICIOUS: 1.15, State.SEARCHING: 1.4, State.COMBAT: 1.5}

const REST_SECONDS: Vector2 = Vector2(2.0, 5.0)
const STARE_SECONDS: float = 1.2
const LOOK_AROUND_SECONDS: float = 4.0
## Nobody needs longer than this to cross a level. Whoever isn't there by then won't get there.
const LONGEST_WAY_SECONDS: float = 100.0
const SEARCH_RADIUS_M: float = 12.0
const BODY_M: float = 30.0
## It takes a moment to understand that someone fell.
const GRASPS_SECONDS: float = 0.7

## How fast it turns, in radians per second, calm and on alert.
const TURN_SPEED: float = 2.5
const TURN_SPEED_ALERT: float = 5.0
const REACT_SECONDS: float = 0.5
## It keeps shooting at where someone hid for this long.
const SUPPRESS_SECONDS: float = 4.0
## After the last round that came close, it keeps its head down for this long.
const DUCKS_SECONDS: float = 3.0

## It misses a drone by up to this share of the distance: at first, and once it has settled on that. For every metre per second
## that the drone moves, it gets worse.
const MISSES_DRONES_BY: Vector2 = Vector2(0.8, 0.2)
const SETTLES_ON_DRONES_SECONDS: float = 6.0
const MISSES_BY_SPEED: float = 0.03

const PULL_SECONDS: float = 1.5
## What the player hears of it changing its mind.
const SAYS: Dictionary[State, StringName] = {State.SUSPICIOUS: &"alert_suspicious", State.COMBAT: &"alert_spotted"}
const VOICE_LOUD_M: float = 9.0

## Where it walks, point by point and then from the start again. Without one it stays where it was put.
@export var route: Path3D
## Never leaves its post, such as a sniper in a tower.
@export var holds_post: bool = false
## The garrison can send it to look at something.
@export var runs_errands: bool = true
## How long it combs the area, once it's there.
@export var search_seconds: float = 30.0
## It takes this long without a trace of anyone before a fight turns into a search.
@export var lose_seconds: float = 12.0

var state: State = State.PATROL
var role: Role = Role.HOLD
## Where it last had a trace of someone.
var goal: Vector3

var _in_state: float = 0.0
var _home: Vector3 = Vector3.INF
var _home_yaw: float
var _is_ready: bool = false
var _turn: int = Turns.take(&"guards")
## What it has been told and what it has heard since its last thought, which it acts on at the next one. INF is nothing.
var _tip: Vector3 = Vector3.INF
var _noise: Vector3 = Vector3.INF
var _noise_is_loud: bool = false
var _stops: PackedVector3Array = []
var _next_stop: int = 0
var _rest_left: float = 0.0
var _looked_seconds: float = 0.0
var _has_set_off: bool = false
var _has_arrived: bool = false
## Where it looked when it started looking around.
var _looked_yaw: float = INF
var _unseen_seconds: float = 0.0
var _ducks_left: float = 0.0
## Where the last round came from that flew past its head.
var _shot_from: Vector3
var _alarm: Alarm
var _refuge: Vector3
## The drone it hears, and for how long it has had its sights on that.
var _drone: Drone
var _drone_seconds: float = 0.0

@onready var garrison: Garrison = Garrison.of(self)
@onready var senses: DetectionComponent = $"../DetectionComponent"
@onready var path: Pathfinder = $"../Pathfinder"
@onready var gunner: Gunner = $"../Gunner"
@onready var _operator: Operator = get_parent()


func _ready() -> void:
	add_to_group("guards")
	senses.heard.connect(_on_heard)
	($"../HealthComponent" as HealthComponent).hurt.connect(_on_hurt)
	if garrison:
		garrison.join(self)


func global_position() -> Vector3:
	return _operator.global_position


func is_standing() -> bool:
	return _operator.health.state == HealthComponent.State.UP


## Whether it fights someone, or at least wants to. Someone who runs away doesn't.
func is_fighting() -> bool:
	return state == State.COMBAT and role != Role.FLEE and is_standing()


## Its post faces this point from now on.
func look_toward(point: Vector3) -> void:
	var to: Vector3 = point - _operator.global_position
	_home_yaw = atan2(-to.x, -to.z)


## Another guard says someone is there.
func hear_of(at: Vector3) -> void:
	_tip = at


## A round just missed it. That tells it as much as a loud shot, even if nobody heard one.
func duck(from: Vector3) -> void:
	if not is_standing() or not can_process():
		return
	_on_heard(from, true)
	_ducks_left = DUCKS_SECONDS
	_shot_from = from


## Something odd happened there.
func look_into(at: Vector3) -> void:
	if state == State.PATROL:
		_suspect(at)


## There's a drone in the air. It may be too far away to hear.
func hear_drone(drone: Drone) -> void:
	if can_process() and senses.hears(drone.global_position, drone.kind.carries_m):
		_drone = drone


## The garrison sends it to raise the alarm.
func run_to(alarm: Alarm) -> void:
	role = Role.ALARM
	_alarm = alarm
	_rest_left = PULL_SECONDS
	if state != State.COMBAT:
		_change(State.COMBAT)


## Drops everything and runs there, for good.
func flee_to(refuge: Vector3) -> void:
	_refuge = refuge
	role = Role.FLEE
	if state != State.COMBAT:
		_change(State.COMBAT)


func _physics_process(delta: float) -> void:
	if not is_standing():
		_operator.talk = false
		set_physics_process(false)
		return
	if _home == Vector3.INF:
		_settle_in()
	_in_state += delta
	if Turns.is_up(_turn, EVERY_TICKS):
		_think(delta * EVERY_TICKS)


## Its first moment: where it is now becomes its post.
func _settle_in() -> void:
	_home = _operator.global_position
	_home_yaw = _operator.facing()
	if route:
		for i: int in route.curve.point_count:
			_stops.append(route.to_global(route.curve.get_point_position(i)))
			if _home.distance_to(_stops[i]) < _home.distance_to(_stops[_next_stop]):
				_next_stop = i


func _think(seconds: float) -> void:
	gunner.wants_fire = false
	gunner.strays_m = 0.0
	if _operator.is_blind():
		path.stop()
		gunner.target = null
		_operator.aiming = false
		_operator.talk = false
		return
	if _noise != Vector3.INF:
		# With its sights on a drone, it doesn't listen for that any more.
		if _noise_is_loud or _drone_seconds == 0.0:
			_react_to(_noise, _noise_is_loud)
		_noise = Vector3.INF
	if _tip != Vector3.INF:
		if state != State.COMBAT:
			_heed(_tip)
		_tip = Vector3.INF
	if state != State.COMBAT:
		_notice()
	if _ducks_left > 0.0:
		_ducks_left -= seconds
		if _stays_down():
			return
		if state != State.COMBAT:
			_operator.take_stance(Operator.Stance.STAND)
	if state == State.COMBAT:
		_drone = null
		_drone_seconds = 0.0
	elif _drone and _shoots_at_drone(seconds):
		return
	match state:
		State.PATROL:
			_patrol(seconds)
		State.SUSPICIOUS:
			_investigate(seconds)
		State.SEARCHING:
			_search(seconds)
		State.COMBAT:
			_fight(seconds)


func _change(to: State) -> void:
	var from: State = state
	state = to
	_in_state = 0.0
	_looked_seconds = 0.0
	_has_set_off = false
	_looked_yaw = INF
	senses.alertness = maxf(ALERTNESS[to], READY if _is_ready else 0.0)
	gunner.target = null
	gunner.turn_speed = TURN_SPEED if to == State.PATROL else TURN_SPEED_ALERT
	_operator.aiming = false
	if to != State.COMBAT:
		_operator.take_stance(Operator.Stance.STAND)
		_operator.talk = false
		role = Role.HOLD
	path.stop()
	_let_it_show(from)


func _let_it_show(from: State) -> void:
	if state in SAYS:
		Sounds.play(self, SAYS[state], _operator.global_position + Vector3.UP * 1.6, 0.0, VOICE_LOUD_M)
	changed_state.emit(from)


## What a server says it's up to.
func be_told(to: State) -> void:
	if to != state:
		var from: State = state
		state = to
		_let_it_show(from)


func _notice() -> void:
	var most: Operator = senses.most_noticed()
	var sure: float = senses.noticed[most] if most else 0.0
	if sure >= (SURE_ON_ALERT if state == State.SEARCHING else SURE):
		_engage(most)
	elif sure >= HALF_SURE and state != State.SEARCHING:
		_suspect(most.global_position)
	elif state != State.SEARCHING:
		_notice_bodies()


func _notice_bodies() -> void:
	for body: Operator in get_tree().get_nodes_in_group("dead"):
		if body.side != _operator.side or body.dead_seconds() < GRASPS_SECONDS or (garrison and body in garrison.found) or not senses.sees(body.middle(), BODY_M):
			continue
		_search_near(body.global_position)
		if garrison:
			garrison.found.append(body)
			garrison.shout(_operator.global_position, body.global_position)
		return


func _on_heard(at: Vector3, is_loud: bool) -> void:
	if _noise == Vector3.INF or is_loud or not _noise_is_loud:
		_noise = at
		_noise_is_loud = is_loud


func _react_to(at: Vector3, is_loud: bool) -> void:
	if state == State.COMBAT:
		if _unseen_seconds > 0.0:
			goal = at
	elif is_loud or state == State.SEARCHING:
		# Ears only tell roughly where it came from.
		var off: float = at.distance_to(_operator.global_position) * 0.12
		_heed(at + Vector3(randf_range(-off, off), 0.0, randf_range(-off, off)))
	else:
		_suspect(at)


## Shot without having seen anyone. It guesses where from.
func _on_hurt() -> void:
	if state == State.COMBAT or not is_standing() or not can_process():
		return
	var nearest: Vector3 = Vector3.INF
	for other: Operator in get_tree().get_nodes_in_group(Operator.SQUAD):
		if other.global_position.distance_to(_operator.global_position) < nearest.distance_to(_operator.global_position):
			nearest = other.global_position
	if nearest != Vector3.INF:
		_search_near(nearest)


func _suspect(at: Vector3) -> void:
	goal = at
	_looked_seconds = 0.0
	_has_set_off = false
	if state != State.SUSPICIOUS:
		_change(State.SUSPICIOUS)


## There's trouble over there. If others have to deal with that, it stays, faces that way, and misses less from now on.
func _heed(at: Vector3) -> void:
	if not garrison or garrison.is_needed(_home, at):
		_search_near(at)
		return
	_is_ready = true
	if state == State.PATROL:
		senses.alertness = READY
		look_toward(at)


func _search_near(at: Vector3) -> void:
	goal = at
	if state == State.SEARCHING:
		_in_state = 0.0
		_looked_seconds = 0.0
	else:
		_change(State.SEARCHING)
	_has_arrived = false
	if not holds_post:
		path.go(path.nearest_to(at))


func _engage(target: Operator) -> void:
	goal = target.global_position
	_unseen_seconds = 0.0
	gunner.new_fight(REACT_SECONDS)
	_change(State.COMBAT)
	gunner.target = target
	if garrison:
		garrison.saw(goal)
		garrison.shout(_operator.global_position, goal)


func _patrol(seconds: float) -> void:
	if not path.is_there():
		_looked_yaw = INF
		gunner.look_ahead(_in_state)
		return
	if _stops.is_empty() or holds_post:
		if _operator.global_position.distance_to(_home) > 1.5:
			path.go(_home, STROLL)
		else:
			gunner.look_around(_home_yaw, _in_state)
		return
	_rest_left -= seconds
	if _rest_left > 0.0:
		_look_around()
		return
	_next_stop = (_next_stop + 1) % _stops.size()
	_rest_left = randf_range(REST_SECONDS.x, REST_SECONDS.y)
	path.go(_stops[_next_stop], STROLL)


func _investigate(seconds: float) -> void:
	if _in_state < STARE_SECONDS or holds_post:
		_look_at_goal()
		if holds_post and _in_state > LOOK_AROUND_SECONDS * 2.0:
			_change(State.PATROL)
	elif _looked_seconds == 0.0 and _operator.global_position.distance_to(goal) > 1.5 and not (_has_set_off and path.is_there()):
		_has_set_off = true
		_look_at_goal()
		path.go(path.nearest_to(goal), STROLL)
	else:
		path.stop()
		_looked_seconds += seconds
		_look_around()
		if _looked_seconds > LOOK_AROUND_SECONDS:
			_change(State.PATROL)


func _search(seconds: float) -> void:
	_has_arrived = _has_arrived or path.is_there() or _in_state > LONGEST_WAY_SECONDS
	if _has_arrived:
		_looked_seconds += seconds
	if _looked_seconds > search_seconds:
		_change(State.PATROL)
		return
	if holds_post:
		_look_at_goal()
	elif path.is_there():
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(3.0, SEARCH_RADIUS_M)
		path.go(path.nearest_to(goal + way), 0.6)
	else:
		gunner.look_ahead(_in_state)


func _fight(seconds: float) -> void:
	if role == Role.FLEE:
		path.go(path.nearest_to(_refuge), 1.0, true)
		gunner.look_ahead(_in_state)
		return
	var seen: Operator = senses.clearest()
	if seen:
		gunner.target = seen
		goal = seen.global_position
		_unseen_seconds = 0.0
		if garrison:
			garrison.saw(goal)
	else:
		_unseen_seconds += seconds
		gunner.settled_seconds = 0.0
		if garrison and garrison.seen_ago < _unseen_seconds:
			goal = garrison.last_seen
	var lost_seconds: float = minf(_unseen_seconds, garrison.seen_ago) if garrison else _unseen_seconds
	if lost_seconds > lose_seconds and role != Role.ALARM:
		_search_near(goal)
		return

	_aim_at_goal(seen)
	_operator.talk = role == Role.RADIO
	_operator.aiming = path.is_there()
	match role:
		Role.HOLD, Role.RADIO:
			gunner.fight_from_cover(path, goal + Vector3.UP * 1.5, seconds, not holds_post)
		Role.FLANK:
			_go_around(seen)
		Role.ALARM:
			_raise_alarm(seconds)
	var suppresses: bool = role == Role.HOLD and _unseen_seconds < SUPPRESS_SECONDS
	gunner.wants_fire = (seen or suppresses) and role in [Role.HOLD, Role.FLANK] and path.is_there() and _in_state > REACT_SECONDS


## As long as it hears a drone and sees that up there, it stands still and fires. After that it looks around for whoever has
## sent it.
func _shoots_at_drone(seconds: float) -> bool:
	var at: Vector3 = _drone.global_position
	var is_near: bool = _drone.is_in_the_air() and senses.hears(at, _drone.kind.carries_m)
	if is_near and _drone.sees_past(senses.eye(), at, false):
		if _drone_seconds == 0.0:
			gunner.aim_again()
		_drone_seconds += seconds
		path.stop()
		_operator.aiming = true
		gunner.gaze = at
		gunner.strays_m = senses.eye().distance_to(at) * (_drone.velocity.length() * MISSES_BY_SPEED
				+ lerpf(MISSES_DRONES_BY.x, MISSES_DRONES_BY.y, minf(_drone_seconds / SETTLES_ON_DRONES_SECONDS, 1.0)))
		gunner.wants_fire = true
		return true
	if _drone_seconds > 0.0:
		_drone_seconds = 0.0
		_operator.aiming = false
		# An officer leaves that to the others. A search would make them drive away. Whoever sent it is on the ground.
		if runs_errands:
			_heed(Vector3(at.x, _operator.global_position.y, at.z))
	if not is_near:
		_drone = null
	return false


## Whether there's no better idea than to wait down there. In a fight, that takes something to hide behind.
func _stays_down() -> bool:
	var low: Vector3 = _operator.global_position + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH]
	if _ducks_left <= 0.0 or role in [Role.ALARM, Role.FLEE] or state == State.COMBAT and (not path.is_there() or _operator.is_clear(low, _shot_from)):
		return false
	path.stop()
	_operator.take_stance(Operator.Stance.CROUCH)
	_operator.aiming = false
	gunner.gaze = _shot_from
	return true


func _go_around(seen: Operator) -> void:
	_operator.take_stance(Operator.Stance.STAND)
	if seen and _operator.global_position.distance_to(goal) < 25.0:
		path.stop()
	elif path.is_there():
		var side: Vector3 = garrison.flank_of(self) if garrison else Vector3.INF
		if side == Vector3.INF or _operator.global_position.distance_to(side) < 2.0:
			path.go(path.nearest_to(goal), 0.6)
		else:
			path.go(side, 1.0, true)


func _raise_alarm(seconds: float) -> void:
	_operator.take_stance(Operator.Stance.STAND)
	if not is_instance_valid(_alarm):
		role = Role.HOLD
	elif _operator.global_position.distance_to(_alarm.global_position) > 2.0:
		path.go(path.nearest_to(_alarm.global_position), 1.0, true)
		gunner.look_ahead(_in_state)
	else:
		path.stop()
		gunner.gaze = _alarm.global_position
		_rest_left -= seconds
		# Without power, it keeps pulling until something happens.
		if _rest_left <= 0.0 and not Pulse.covers(_alarm.global_position):
			role = Role.HOLD
			garrison.pull(_alarm)


func _aim_at_goal(seen: Operator) -> void:
	gunner.gaze = goal + Vector3.UP * 1.1
	if seen:
		gunner.gaze = gunner.best_spot(seen)


func _look_at_goal() -> void:
	gunner.gaze = goal + Vector3.UP * 1.2


## Turns a little to either side of where it stands now.
func _look_around() -> void:
	if _looked_yaw == INF:
		_looked_yaw = gunner.yaw()
	gunner.look_around(_looked_yaw, _in_state)
