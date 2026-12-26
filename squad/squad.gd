class_name Squad
extends Node3D
## Four operators: one who leads, and three mates who do what they're told, each for themselves. All of them have a mind of
## their own, which rests while a person steers.

## Somebody gave an order to this one, or to everyone if it's null, about that place.
signal ordered(order: Order, whom: SquadMate, by: Operator, at: Vector3)
## Something one of them says over the radio.
signal said(who: Operator, line: String)
## The same about something that's over there. Everyone who hears it is somewhere else, so each has to work out the way
## there for themselves.
signal called(who: Operator, what: String, at: Vector3)

enum Order { MOVE, OPEN_FIRE, SYNC_SHOT, REGROUP, HOLD_FIRE, LOOK, ADVANCE, STAY, GO, THROW_SMOKE, THROW_FLASH, LAUNCH }
## HOLD never shoots. RETURN shoots once a fight breaks out. OPEN shoots at every guard in sight.
enum Fire { HOLD, RETURN, OPEN }

## In the order of squad.tscn. People who play together get one of these each.
const CALL_SIGNS: Array[String] = ["Lead", "Ash", "Kite", "Vega"]
## The rest are only about whoever they're for.
const ABOUT_A_PLACE: Array[Order] = [Order.MOVE, Order.LOOK, Order.ADVANCE, Order.THROW_SMOKE, Order.THROW_FLASH, Order.LAUNCH]
## What somebody needs one of for that, by the names in Grenade.MODELS.
const THROWS: Dictionary[Order, StringName] = {Order.THROW_SMOKE: &"smoke", Order.THROW_FLASH: &"flash", Order.LAUNCH: Grenade.LAUNCHED}
## So close to a place there can only be the mark that somebody means.
const MARK_WITHIN_M: float = 2.0
## Places in the formation, seen from the leader: x to the right, z behind.
const FORMATION: Array[Vector3] = [Vector3(2.4, 0.0, 1.8), Vector3(-2.4, 0.0, 2.2), Vector3(0.5, 0.0, 4.4)]
## The formation turns with the way the leader walks, not with every look over the shoulder.
const TURNS_ABOVE_M_PER_S: float = 0.6
const TURN_SPEED: float = 3.0
## Where there's no room beside the leader, they walk in its footsteps, this far apart.
const FOOTSTEP_M: float = 1.6
const FOOTSTEPS: int = 8
## A guard who fights this close by means the squad.
const FIGHT_M: float = 160.0
## A person this close to their next step has done it.
const THERE_M: float = 4.0
## Where a charge goes that somebody lays, and how thick it is. Two of them are never in the same place.
const LAYS_AHEAD_M: float = 0.45
const LIES_M: float = 0.04
const SAME_M: float = 0.05
## Further than any level is wide.
const FAR_M: float = 1000.0
## Nobody goes closer to a friend than this, or to the line along which one shoots.
const APART_M: float = 2.0
const LINE_M: float = 1.5


## How somebody walks whom others follow.
class Walk:
	extends RefCounted

	## Which way they're going, or went last, as an angle around the vertical.
	var heading: float
	var footsteps: PackedVector3Array = []


## What mates say about the enemies they find.
var calls: RadioCalls = RadioCalls.new()
## Charges on the ground that wait for somebody to set them off.
var laid: Array[Charge] = []

var _walks: Dictionary[Operator, Walk] = {}

@onready var leader: Operator = $Leader
@onready var sync: SyncShotManager = $SyncShotManager
@onready var minds: Array[SquadMate] = [$Leader/SquadMate, $Mate1/SquadMate, $Mate2/SquadMate, $Mate3/SquadMate]
## Everyone but the leader.
@onready var mates: Array[SquadMate] = minds.slice(1)


func _ready() -> void:
	add_child(calls)
	minds[0].is_resting = true
	for mind: SquadMate in minds:
		mind.operator.carry(Loadout.from_words(mind.who.usual))
		mind.follows = leader
		_walks[mind.operator] = Walk.new()
		_walks[mind.operator].heading = global_rotation.y
		mind.operator.bag.used.connect(_on_laid)
		mind.operator.drone.ran_out.connect(say.bind(mind.operator, "That was the last battery."))
		mind.operator.drone.lost.connect(say.bind(mind.operator, "They shot my drone down."))
		mind.operator.health.died.connect(_on_died.bind(mind.operator))
		mind.operator.health.went_down.connect(func() -> void:
			if not mind.operator.health.is_told:
				say(mind.operator, "I'm hit! I need help."))


func everyone() -> Array[Operator]:
	var all: Array[Operator] = [leader]
	for mate: SquadMate in mates:
		all.append(mate.operator)
	return all


## In the order of the list on the screen, and of the numbers that pick somebody.
func others_than(own: Operator) -> Array[SquadMate]:
	return minds.filter(func(mind: SquadMate) -> bool: return mind.operator != own)


func mind_of(one: Operator) -> SquadMate:
	return minds.filter(func(mind: SquadMate) -> bool: return mind.operator == one)[0]


## Everyone whom a person steers.
func people() -> Array[SquadMate]:
	return minds.filter(func(mind: SquadMate) -> bool: return mind.is_resting)


## From now on this one leads, and whoever followed the last leader follows them.
func lead(whom: Operator) -> void:
	for mind: SquadMate in minds:
		if mind.follows == leader:
			mind.follows = whom
	leader = whom
	mates = minds.filter(func(mind: SquadMate) -> bool: return mind.operator != whom)
	_begin_a_walk(whom)


## Whoever followed someone who died goes with somebody else.
func _on_died(whom: Operator) -> void:
	var left: Array[SquadMate] = people().filter(func(one: SquadMate) -> bool: return one.operator.health.state != HealthComponent.State.DEAD)
	if not left:
		return
	if leader == whom:
		lead(left[0].operator)
	for mind: SquadMate in minds:
		if mind.follows == whom:
			mind.follows = left[0].operator


## An order to this one, or to everyone without a person. `at` is where to go, or what to look at.
func give(order: Order, at: Vector3 = Vector3.INF, whom: SquadMate = null, by: Operator = leader) -> void:
	var told: Array[SquadMate] = minds.filter(func(mind: SquadMate) -> bool: return not mind.is_resting and (not whom or mind == whom))
	if order in THROWS:
		told = _who_throws(THROWS[order], at, told)
	# If there's something to do, the closest of them who can goes right there, and the others come along.
	var task: Usable = Usable.task_at(told[0].path.nearest_to(at), get_tree()) if order == Order.MOVE and told else null
	if task:
		var rank: Callable = func(mate: SquadMate) -> float:
			return mate.operator.global_position.distance_to(at) + (0.0 if task.is_for(mate.operator) else FAR_M) + (0.0 if mate.is_able() else 2.0 * FAR_M)
		told.sort_custom(func(a: SquadMate, b: SquadMate) -> bool: return rank.call(a) < rank.call(b))
	for i: int in told.size():
		told[i].obey(order, at, by, -1 if whom or task and i == 0 else i)
	match order:
		Order.SYNC_SHOT:
			sync.order(whom)
		Order.HOLD_FIRE:
			sync.clear(whom)
		Order.MOVE, Order.REGROUP when not whom:
			sync.clear()
		Order.MOVE, Order.REGROUP, Order.ADVANCE, Order.STAY:
			told.map(sync.release)
	ordered.emit(order, whom, by, at)


## The closest of them who can get one of these there, and nobody else. If none of them can, they say why.
func _who_throws(kind: StringName, at: Vector3, told: Array[SquadMate]) -> Array[SquadMate]:
	var able: Array[SquadMate] = told.filter(func(mate: SquadMate) -> bool: return mate.is_able())
	var have: Array[SquadMate] = able.filter(func(mate: SquadMate) -> bool: return mate.operator.pack.get(kind, 0) > 0)
	have.sort_custom(func(a: SquadMate, b: SquadMate) -> bool:
			return a.operator.global_position.distance_to(at) < b.operator.global_position.distance_to(at))
	var reach: float = Grenade.LAUNCHER_REACH_M if kind == Grenade.LAUNCHED else Grenade.REACH_M
	var close: Array[SquadMate] = have.filter(func(mate: SquadMate) -> bool: return mate.operator.global_position.distance_to(at) < reach)
	if kind == Grenade.LAUNCHED and close and everyone().any(func(one: Operator) -> bool: return one.global_position.distance_to(at) < Grenade.BLAST_M):
		say(close[0].operator, "Too close to us.")
		return []
	for mate: SquadMate in close:
		if mate.operator.way_for(kind, at).is_finite():
			return [mate]
	if able:
		say((have if have else able)[0].operator, "Something's in the way." if close else "That's too far for me." if have else "I have none with me.")
	return []


## Whether an order comes with a place that matters. "Open fire" can do without one.
static func is_about(order: Order, at: Vector3) -> bool:
	return order in ABOUT_A_PLACE or order == Order.OPEN_FIRE and at.is_finite()


## The mark at this place, or null.
func mark_at(at: Vector3) -> Taggable:
	var best: Taggable = null
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and tag.target().distance_to(at) < (best.target().distance_to(at) if best else MARK_WITHIN_M):
			best = tag
	return best


## From the pack onto the ground, right in front of them.
func _on_laid(by: Operator) -> void:
	if not by.health.is_told:
		by.charges -= 1
		add_charge(by.global_position + Vector3.FORWARD.rotated(Vector3.UP, by.facing()) * LAYS_AHEAD_M, by)


func add_charge(at: Vector3, by: Operator) -> void:
	var charge: Charge = Charge.new()
	charge.waits = true
	charge.by = by
	charge.went_off.connect(func() -> void: laid.erase(charge))
	add_child(charge)
	charge.global_position = at + Vector3.UP * LIES_M
	laid.append(charge)


## Those that this person can set off: their own, and what the computer has laid.
func charges_of(by: Operator) -> Array[Charge]:
	return laid.filter(func(charge: Charge) -> bool: return charge.by == by or not mind_of(charge.by).has_person)


func set_off(by: Operator) -> void:
	for charge: Charge in charges_of(by):
		charge.set_off()


## What a server says about them: where each of them is, and who laid it. Whatever isn't there any more has gone off.
func be_told_of_charges(places: PackedVector3Array, by: Array[Operator]) -> void:
	for charge: Charge in laid:
		if not Array(places).any(func(at: Vector3) -> bool: return at.distance_to(charge.global_position) < SAME_M):
			charge.set_off()
	for i: int in places.size():
		if not laid.any(func(charge: Charge) -> bool: return charge.global_position.distance_to(places[i]) < SAME_M):
			add_charge(places[i] + Vector3.DOWN * LIES_M, by[i])


## Whether somebody has been sent to capture this one.
func wants_alive(enemy: Operator) -> bool:
	return minds.any(func(mind: SquadMate) -> bool: return mind.task() != null and mind.task().get_parent() == enemy)


## Out of the world: nobody sees, hears or meets them.
func stand_by() -> void:
	hide()
	process_mode = Node.PROCESS_MODE_DISABLED
	for one: Operator in everyone():
		one.exposure.value = 0.0


func come_in() -> void:
	show()
	process_mode = Node.PROCESS_MODE_INHERIT


## Whoever steered one of them goes on as another. The computer keeps the first one right there, with their eyes on what
## they looked at.
func step_over(from: SquadMate, to: SquadMate) -> void:
	to.is_resting = true
	from.is_resting = false
	from.obey(Order.LOOK, from.operator.aim_at, from.operator, -1)


## After everyone was put somewhere else.
func start_over() -> void:
	_begin_a_walk(leader)


func say(who: Operator, line: String) -> void:
	if who.health.state != HealthComponent.State.DEAD:
		said.emit(who, line)


## Whether any guard is fighting them, wherever each of them is.
func is_under_attack() -> bool:
	for guard: EnemyAI in get_tree().get_nodes_in_group("guards"):
		if guard.is_fighting() and minds.any(func(mind: SquadMate) -> bool: return guard.global_position().distance_to(mind.operator.global_position) < FIGHT_M):
			return true
	return false


## Which way somebody is going, or went last, as an angle around the vertical.
func heading_of(whom: Operator) -> float:
	return _walks[whom].heading


## Which of up to three this one is, among those who could follow the same leader. -1 for somebody who follows nobody.
func rank_of(mate: SquadMate) -> int:
	if mate.follows == mate.operator:
		return -1
	return minds.filter(func(mind: SquadMate) -> bool: return mind.operator != mate.follows).find(mate)


## Where this mate should be right now, next to the one it follows.
func place_of(mate: SquadMate) -> Vector3:
	var whom: Operator = mate.follows
	var rank: int = rank_of(mate)
	if rank < 0:
		# A leader whose person is away.
		return whom.global_position
	var wanted: Vector3 = whom.global_position + FORMATION[rank].rotated(Vector3.UP, heading_of(whom))
	var place: Vector3 = mate.path.nearest_to(wanted)
	if place.distance_to(wanted) < 1.0 and whom.is_clear(whom.middle(), place + Vector3.UP * 0.6):
		return place
	var footsteps: PackedVector3Array = _walks[whom].footsteps
	return mate.path.nearest_to(footsteps[maxi(footsteps.size() - 1 - (rank + 1), 0)] if footsteps else whom.global_position)


## Whether this mate could be there and look at this point with no friend in front of it, and in front of no friend.
func is_out_of_the_way(mate: SquadMate, place: Vector3, looks_at: Vector3) -> bool:
	for other: SquadMate in minds:
		if other == mate or other.operator.health.state == HealthComponent.State.DEAD:
			continue
		var there: Vector3 = other.post.at if other.post else other.operator.global_position
		var is_aiming: bool = other.post != null or other.operator.aiming
		if there.distance_to(place) < APART_M:
			return false
		if (_is_in_line(there, place, looks_at) or is_aiming and _is_in_line(place, there, other.post.looks_at if other.post else other.operator.aim_at)) and mate.operator.is_clear(place + Vector3.UP, there + Vector3.UP):
			return false
	return true


## Whether this mate would shoot at a friend from there, or at a place where one of them will be.
func is_friend_in_front(mate: SquadMate, from: Vector3, looks_at: Vector3) -> bool:
	for other: SquadMate in minds:
		if other == mate or other.operator.health.state == HealthComponent.State.DEAD:
			continue
		var places: Array[Vector3] = [other.operator.global_position]
		if other.steps():
			places.assign(other.steps().map(func(step: Step) -> Vector3: return step.at))
		if places.any(func(place: Vector3) -> bool: return _is_in_line(place, from, looks_at) and mate.operator.is_clear(from + Vector3.UP, place + Vector3.UP)):
			return true
	return false


## Whether this place is in the way of somebody who shoots from there at that, or right behind it.
func _is_in_line(place: Vector3, from: Vector3, at: Vector3) -> bool:
	var way: Vector3 = ((at - from) * Vector3(1.0, 0.0, 1.0)).normalized()
	var to: Vector3 = (place - from) * Vector3(1.0, 0.0, 1.0)
	return to.dot(way) > 0.0 and to.cross(way).length() < LINE_M


## Who this mate should help up, or null. The nearest one goes, so the others can cover them.
func patient_of(mate: SquadMate) -> Operator:
	var free: Array[SquadMate] = minds.filter(func(one: SquadMate) -> bool: return one.is_able())
	for patient: Operator in everyone():
		if patient.health.state != HealthComponent.State.DOWN or free.is_empty():
			continue
		var nearest: SquadMate = free[0]
		for one: SquadMate in free:
			if one.operator.global_position.distance_to(patient.global_position) < nearest.operator.global_position.distance_to(patient.global_position):
				nearest = one
		if nearest == mate:
			return patient
		free.erase(nearest)
	return null


func _begin_a_walk(whom: Operator) -> void:
	_walks[whom].heading = whom.facing()
	_walks[whom].footsteps.clear()


func _physics_process(delta: float) -> void:
	for whom: Operator in _walks:
		var walk: Walk = _walks[whom]
		var way: Vector3 = whom.velocity * Vector3(1.0, 0.0, 1.0)
		if way.length() > TURNS_ABOVE_M_PER_S:
			walk.heading = rotate_toward(walk.heading, atan2(-way.x, -way.z), TURN_SPEED * delta)
		if walk.footsteps.is_empty() or walk.footsteps[-1].distance_to(whom.global_position) > FOOTSTEP_M:
			walk.footsteps.append(whom.global_position)
			if walk.footsteps.size() > FOOTSTEPS:
				walk.footsteps.remove_at(0)
	for one: SquadMate in people():
		if one.plan and not one.operator.health.is_told and one.operator.global_position.distance_to(one.plan[0].at) < THERE_M:
			one.tick_off()
