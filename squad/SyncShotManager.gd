class_name SyncShotManager
extends Node
## Up to three guards who fall in the same moment. The mates look for places with a clear line to the marked guards, then it
## deals these out so that as many as possible are taken, and lets everyone fire together: on order, or with a person's
## first shot.
##
## With more than one person in the squad, whoever holds their sights on a marked guard takes it over. Then somebody counts
## down after the order, because people have to pull the trigger themselves.

enum State { MOVING, LOCKED, BLOCKED }

const MOST: int = 3
const EVERY_SECONDS: float = 0.2
## When nobody has a clear line, they all look again this often.
const RETRY_SECONDS: float = 1.5
## Where a mate looks for a clear line: this far from where it is now, in this many directions. If it was sent to a place, it
## only goes a few steps from there.
const SPOTS_M: Array[float] = [3.0, 6.0, 10.0, 15.0, 21.0]
const STEPS_M: Array[float] = [1.5, 3.0]
## Whoever has to get close for it goes further.
const SNEAKS_M: Array[float] = [28.0, 35.0]
const DIRECTIONS: int = 12
const CLOSEST_M: float = 6.0
## Somebody who's marked can be made out from a little further away.
const SEES_FURTHER: float = 1.1
const STANCES: Array[Operator.Stance] = [Operator.Stance.CROUCH, Operator.Stance.STAND]
## What a deal costs in metres if nobody takes a guard, and what it saves if somebody keeps theirs. Swapping has to be worth
## it: only for one more guard.
const NOBODY_M: float = 1000.0
const KEEPS_M: float = 300.0
## And what it costs to get closer first.
const SNEAKING_M: float = 100.0
## No guard should see the mate there, if it can be helped.
const WATCHED_WITHIN_M: float = 40.0
## A person aims at someone when their line of fire passes this close to them, anywhere from head to toe.
const AIMS_WITHIN_M: float = 0.8
## A person who looks away keeps the mark for this long.
const KEEPS_SECONDS: float = 1.5
const COUNT: Array[String] = ["Fire on zero. Three.", "Two.", "One.", "Zero!"]
const BEAT_SECONDS: float = 0.7


## A place to shoot from, and how.
class Spot:
	var at: Vector3
	var stance: Operator.Stance


class Shot:
	var target: Operator
	## Who has it, or who says that nobody can.
	var mate: SquadMate
	var state: State = State.MOVING
	var number: int
	## Null as long as nobody has found one.
	var spot: Spot
	## What each of them found who has looked for one. Null if there was none.
	var spots: Dictionary[SquadMate, Spot] = {}
	var retry_left: float = 0.0
	## How long a friend has been in the way of a mate who's in place.
	var blocked_seconds: float = 0.0
	## How long ago the person who has it looked away.
	var away_seconds: float = 0.0

	func describe() -> String:
		return ["Moving, %d", "Locked, %d", "No shot, %d"][state] % number


var shots: Array[Shot] = []

var _until_next: float = 0.0
## How far the countdown has got, or -1.
var _beat: int = -1
var _until_beat: float = 0.0

@onready var _squad: Squad = get_parent()


func _ready() -> void:
	await _squad.ready
	for mind: SquadMate in _squad.minds:
		mind.operator.fired.connect(func(_kick: Vector2) -> void: _on_shot_by(mind))
		mind.operator.threw.connect(func(kind: StringName, _from: Vector3, _velocity: Vector3) -> void:
			if kind == Grenade.LAUNCHED:
				_on_shot_by(mind))


## A person's shot is the sign for everybody else.
func _on_shot_by(mind: SquadMate) -> void:
	if mind.is_resting and can_process():
		fire()


## Marks this guard, or takes the mark back.
func mark(target: Operator) -> void:
	for shot: Shot in shots:
		if shot.target == target:
			shots.erase(shot)
			_number()
			return
	if shots.size() < MOST and target.health.state == HealthComponent.State.UP:
		var shot: Shot = Shot.new()
		shot.target = target
		shots.append(shot)
		(target.get_node("Tag") as Taggable).is_tagged = true
		_number()
		_until_next = 0.0


## Forgets every mark, or only the one that this mate has.
func clear(whom: SquadMate = null) -> void:
	if whom:
		shots = shots.filter(func(shot: Shot) -> bool: return shot.mate != whom)
		_number()
		return
	shots.clear()
	_beat = -1


## This one has something else to do. The mark stays, for whoever has a shot at it.
func release(mate: SquadMate) -> void:
	for shot: Shot in shots:
		shot.spots.erase(mate)
		if shot.mate == mate:
			_forget_place(shot)


## Everyone fires, after a countdown if people are among them. Or only this one.
func order(whom: SquadMate = null) -> void:
	if whom:
		var shot: Shot = shot_of(whom)
		if whom.is_resting:
			return
		if shot and shot.state == State.LOCKED:
			whom.gunner.shoot_once()
			clear(whom)
		else:
			_squad.say(whom.operator, "I have no shot.")
	elif not shots.any(func(shot: Shot) -> bool: return shot.mate and shot.mate.is_resting):
		fire()
	elif _beat < 0:
		_beat = 0
		_until_beat = 0.0


## Every mate who has a clear line fires now.
func fire() -> void:
	for shot: Shot in shots:
		if shot.state == State.LOCKED and not shot.mate.is_resting:
			shot.mate.gunner.shoot_once()
	if is_any_locked():
		clear()


## What a server says about the marks: for each its target, who has it, and its state.
func be_told(news: Array) -> void:
	shots.clear()
	for one: Array in news:
		var shot: Shot = Shot.new()
		shot.target = one[0]
		shot.mate = one[1]
		shot.state = one[2]
		shots.append(shot)
	_number()


func shot_of(mate: SquadMate) -> Shot:
	for shot: Shot in shots:
		if shot.mate == mate:
			return shot
	return null


func is_any_locked() -> bool:
	return shots.any(func(shot: Shot) -> bool: return shot.state == State.LOCKED)


## Whether every marked guard has someone's sights on them.
func is_ready() -> bool:
	return not shots.is_empty() and shots.all(func(shot: Shot) -> bool: return shot.state == State.LOCKED)


func describe() -> String:
	return ", ".join(shots.map(func(shot: Shot) -> String: return shot.describe()))


func _physics_process(delta: float) -> void:
	if _beat >= 0:
		_count_down(delta)
	_until_next -= delta
	if shots.is_empty() or _until_next > 0.0:
		return
	_until_next = EVERY_SECONDS
	if _squad.is_under_attack() and _squad.minds.any(func(mind: SquadMate) -> bool: return not mind.is_resting and mind.fire != Squad.Fire.HOLD):
		# Too late for that. Whoever is ready shoots, and everyone defends themselves.
		fire()
		clear()
		return
	for shot: Shot in shots.duplicate():
		if not is_instance_valid(shot.target) or shot.target.health.state != HealthComponent.State.UP:
			shots.erase(shot)
			_number()
		elif not _is_with_a_person(shot):
			_line_up(shot)
	_ask_somebody()


func _count_down(delta: float) -> void:
	_until_beat -= delta
	if _until_beat > 0.0:
		return
	_until_beat = BEAT_SECONDS
	_squad.say(_squad.leader, COUNT[_beat])
	_beat += 1
	if _beat == COUNT.size():
		_beat = -1
		fire()


func _number() -> void:
	for i: int in shots.size():
		shots[i].number = i + 1


## Whether a person has this one, or takes it just now.
func _is_with_a_person(shot: Shot) -> bool:
	if _squad.people().size() < 2:
		return false
	var person: SquadMate = _who_aims_at(shot.target)
	if person and person != shot.mate and not shot_of(person):
		_forget_place(shot)
		shot.mate = person
		shot.state = State.MOVING
		_become(shot, State.LOCKED)
	if not shot.mate or not shot.mate.is_resting:
		return false
	shot.state = State.LOCKED if person == shot.mate else State.MOVING
	shot.away_seconds = 0.0 if person == shot.mate else shot.away_seconds + EVERY_SECONDS
	return shot.away_seconds < KEEPS_SECONDS


## The person who has their sights on this guard, or null.
func _who_aims_at(target: Operator) -> SquadMate:
	for person: SquadMate in _squad.people():
		var one: Operator = person.operator
		if one.health.state != HealthComponent.State.UP or not one.is_at_the_sights():
			continue
		var sight: Transform3D = one.sight()
		var head: Vector3 = target.body.head()
		var closest: PackedVector3Array = Geometry3D.get_closest_points_between_segments(sight.origin, sight.origin - sight.basis.z * Bullet.RANGE_M, target.global_position, head)
		if closest[0].distance_to(closest[1]) < AIMS_WITHIN_M and one.sees_past(sight.origin, head):
			return person
	return null


## Goes on with whoever has this one, as long as they can.
func _line_up(shot: Shot) -> void:
	shot.retry_left -= EVERY_SECONDS
	if shot.mate and not shot.mate.is_able():
		_forget_place(shot)
	if not shot.spot:
		return
	var mate: Operator = shot.mate.operator
	var is_there: bool = mate.global_position.distance_to(shot.spot.at) < SquadMate.THERE_M and shot.mate.path.is_there()
	var is_free: bool = shot.mate.gunner.is_line_free()
	# Someone who walks through the line of fire is soon gone, but the leader may kneel there for a long time.
	shot.blocked_seconds = shot.blocked_seconds + EVERY_SECONDS if is_there and not is_free else 0.0
	if shot.blocked_seconds < RETRY_SECONDS and _is_clear(shot, shot.mate, shot.spot.at, shot.spot.stance):
		if is_there and mate.stance == shot.spot.stance and shot.mate.gunner.is_on_target() and is_free:
			_become(shot, State.LOCKED)
		elif not is_there:
			shot.state = State.MOVING
	elif shot.retry_left <= 0.0:
		_forget_place(shot)


func _become(shot: Shot, state: State) -> void:
	if shot.state == state:
		return
	shot.state = state
	if shot.mate:
		_squad.say(shot.mate.operator, ("Locked on %d." if state == State.LOCKED else "No clear shot on %d.") % shot.number)


func _forget_place(shot: Shot) -> void:
	if shot.state == State.LOCKED:
		shot.state = State.MOVING
	shot.mate = null
	shot.spot = null
	shot.spots.clear()


func _cost(mate: SquadMate, target: Operator) -> float:
	var distance: float = mate.operator.global_position.distance_to(target.global_position)
	return distance + (SNEAKING_M if distance > mate.shoots_m() else 0.0)


## If there's a guard whom nobody has, somebody looks for a place. Only one at a time, because that takes long: first the
## nearest of those with nothing to do, then the others, in case somebody can swap.
func _ask_somebody() -> void:
	var ours: Array[Shot] = shots.filter(func(shot: Shot) -> bool: return not shot.mate or not shot.mate.is_resting)
	var open: Array[Shot] = ours.filter(func(shot: Shot) -> bool: return not shot.spot and shot.retry_left <= 0.0)
	if open.is_empty():
		return
	var able: Array[SquadMate] = _squad.minds.filter(func(mind: SquadMate) -> bool: return mind.is_able())
	var busy: Array = ours.filter(func(shot: Shot) -> bool: return shot.spot != null).map(func(shot: Shot) -> SquadMate: return shot.mate)
	var next: Shot
	var who: SquadMate
	var least: float = INF
	for shot: Shot in ours:
		for mate: SquadMate in able:
			var cost: float = _cost(mate, shot.target) + (NOBODY_M if mate in busy else 0.0) + (0.0 if shot in open else NOBODY_M * 2.0)
			if mate not in shot.spots and cost < least:
				next = shot
				who = mate
				least = cost
	if next:
		next.spots[who] = _find_spot(next, who)
		if next.spots[who]:
			_deal(ours, able)
		return
	for shot: Shot in ours:
		shot.spots.clear()
		if shot in open:
			shot.retry_left = RETRY_SECONDS
			var free: Array[SquadMate] = able.filter(func(mate: SquadMate) -> bool: return not shot_of(mate) or shot_of(mate) == shot)
			free.sort_custom(func(a: SquadMate, b: SquadMate) -> bool: return _cost(a, shot.target) < _cost(b, shot.target))
			shot.mate = free[0] if free else null
			_become(shot, State.BLOCKED)


func _deal(ours: Array[Shot], able: Array[SquadMate]) -> void:
	var takers: Array = _best_deal(ours, able)[1]
	for i: int in ours.size():
		var shot: Shot = ours[i]
		if takers[i] and (takers[i] != shot.mate or not shot.spot):
			# Whoever only said that they can't has something to do now.
			for other: Shot in ours:
				if other.mate == takers[i] and not other.spot:
					other.mate = null
			shot.mate = takers[i]
			shot.spot = shot.spots[shot.mate]
			shot.state = State.MOVING
			shot.blocked_seconds = 0.0
			shot.retry_left = RETRY_SECONDS


## Who takes each of these, everyone at most one: what that costs, and the mates in the same order. Null is nobody.
func _best_deal(left: Array[Shot], able: Array[SquadMate]) -> Array:
	if left.is_empty():
		return [0.0, []]
	var best: Array = [INF, []]
	for mate: SquadMate in able + ([null] as Array[SquadMate]):
		var cost: float = NOBODY_M
		if mate:
			if not (left[0].spots.get(mate) or mate == left[0].mate and left[0].spot):
				continue
			cost = _cost(mate, left[0].target) - (KEEPS_M if mate == left[0].mate and left[0].spot else 0.0)
		var rest: Array = _best_deal(left.slice(1), able.filter(func(one: SquadMate) -> bool: return one != mate))
		if cost + rest[0] < best[0]:
			best = [cost + rest[0], [mate] + rest[1]]
	return best


## The nearest place where this mate has a clear line, and one that no guard looks at if there is any. Whoever lies down
## stays down if they can, and whoever was sent somewhere stays as they were told.
func _find_spot(shot: Shot, mate: SquadMate) -> Spot:
	var here: Vector3 = mate.post.at if mate.post else mate.operator.global_position
	var places: Array[Vector3] = [here]
	for distance: float in STEPS_M if mate.post else SPOTS_M + (SNEAKS_M if mate.shoots_m() == SquadMate.PISTOL_M else [] as Array[float]):
		for i: int in DIRECTIONS:
			places.append(here + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS) * distance)
	var stances: Array[Operator.Stance] = STANCES.duplicate()
	if mate.post or mate.operator.stance == Operator.Stance.PRONE:
		stances.push_front(mate.post.stance if mate.post else Operator.Stance.PRONE)
	var best: Spot
	for place: Vector3 in places:
		var ground: Vector3 = mate.path.ground_at(place)
		if ground == Vector3.INF or shots.any(func(other: Shot) -> bool: return other != shot and other.spot and other.mate != mate and other.spot.at.distance_to(ground) < 1.0):
			continue
		for stance: Operator.Stance in stances:
			if not _is_clear(shot, mate, ground, stance) or not mate.gunner.is_free_of_friends(ground + Vector3.UP * Operator.EYE_HEIGHT[stance], shot.target.body.head()):
				continue
			var is_watched: bool = _is_watched(shot, ground)
			if best and is_watched:
				break
			var at: Vector3 = mate.path.stand_at(ground)
			if at == Vector3.INF or not _is_clear(shot, mate, at, stance):
				break
			best = Spot.new()
			best.at = at
			best.stance = stance
			if not is_watched:
				return best
			break
	return best


## Whether this mate could take that shot from there: with something quiet, in one round, and without being blind.
func _is_clear(shot: Shot, mate: SquadMate, spot: Vector3, stance: Operator.Stance) -> bool:
	var eye: Vector3 = spot + Vector3.UP * Operator.EYE_HEIGHT[stance]
	var head: Vector3 = shot.target.body.head()
	var distance: float = eye.distance_to(head)
	return (distance > CLOSEST_M and distance < minf(mate.shoots_m(), mate.sees_m() * SEES_FURTHER) and shot.target.health.falls_to(mate.quiet_weapon().data)
			and mate.operator.sees_past(eye, head))


func _is_watched(shot: Shot, spot: Vector3) -> bool:
	for guard: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		var eye: Transform3D = guard.sight()
		var to: Vector3 = spot + Vector3.UP - eye.origin
		if to.length() < WATCHED_WITHIN_M and (-eye.basis.z).angle_to(to) < DetectionComponent.CONE_ANGLE and guard.sees_past(eye.origin, spot + Vector3.UP):
			return true
	return false
