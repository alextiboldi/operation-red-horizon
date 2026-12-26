class_name Mission
extends Node
## Keeps score: what's left to do, whether the squad can still do it, and how it ended.

signal ended(is_won: bool)

## LEFT is for those who got out without everything they came for.
enum State { ACTIVE, WON, LOST, LEFT }

## For what the mission is about, however many goals that takes.
const POINTS: int = 100
const POINTS_OPTIONAL: int = 40
const POINTS_CAPTURE: int = 20
const POINTS_UNSEEN: int = 40
const POINTS_EVERYONE: int = 20

## Several people play it, so it goes on without any one of them.
var is_shared: bool = false
## A server says how it ends.
var is_told: bool = false
var squad: Squad
var objectives: Array[Objective] = []
var extraction: Extraction
var state: State = State.ACTIVE
var seconds: float = 0.0
## Why it was lost, or couldn't be won any more.
var outcome: String = ""

var _was_seen: bool = false


## How it went, for the debriefing.
class Report:
	var state: State
	var outcome: String
	var seconds: float
	## They only count for the best result if it was won.
	var points: int = 0
	## Everything that earned points or cost them: a name that's the same every time, what it was, and how many.
	var lines: Array[Array] = []

	func add(line: String, what: String, how_many: int) -> void:
		lines.append([line, what, how_many])
		points += how_many


func _ready() -> void:
	for objective: Objective in objectives:
		objective.settled.connect(_on_settled.bind(objective))
		objective.begin()
	if not is_shared:
		for mind: SquadMate in squad.minds:
			mind.operator.health.died.connect(func() -> void:
				if mind.is_resting:
					_end(State.LOST, "You didn't make it."))
	for guard: EnemyAI in get_tree().get_nodes_in_group("guards").filter(get_parent().is_ancestor_of):
		guard.changed_state.connect(func(_from: EnemyAI.State) -> void: _was_seen = _was_seen or guard.is_fighting())
	for sentinel: Sentinel in Sentinel.all_of(get_parent()):
		sentinel.saw.connect(func(_who: Operator) -> void: _was_seen = true)


func is_goal_reached() -> bool:
	return objectives.all(func(one: Objective) -> bool: return one.is_optional or one.state == Objective.State.DONE)


func report() -> Report:
	var report_: Report = Report.new()
	report_.state = state
	report_.outcome = outcome
	report_.seconds = seconds
	var share: int = POINTS / maxi(objectives.filter(func(one: Objective) -> bool: return not one.is_optional).size(), 1)
	for i: int in objectives.size():
		var one: Objective = objectives[i]
		var is_done: bool = one.state == Objective.State.DONE
		report_.add(str(i), one.outcome if one.outcome else one.title + ": not done", (POINTS_OPTIONAL if one.is_optional else share) if is_done else 0)
		if is_done and one is Target and (one as Target).is_captured:
			report_.add("captured", "Alive, so they can talk", POINTS_CAPTURE)
	if state == State.WON:
		if not _was_seen:
			report_.add("unseen", "Nobody saw you", POINTS_UNSEEN)
		var dead: int = squad.everyone().filter(func(one: Operator) -> bool: return one.health.state == HealthComponent.State.DEAD).size()
		report_.add("everyone", "Everyone made it out" if dead == 0 else "%d of you didn't make it" % dead, POINTS_EVERYONE if dead == 0 else 0)
	return report_


## What the server says about how it ended.
func be_told(how: State, why: String) -> void:
	is_told = false
	_end(how, why)


func _physics_process(delta: float) -> void:
	if state != State.ACTIVE or is_told:
		return
	seconds += delta
	extraction.pick_up(squad, delta)
	if extraction.is_done:
		var lost: Array[Objective] = objectives.filter(_is_out_of_reach)
		_end(State.WON if is_goal_reached() else State.LEFT, lost[0].outcome if lost else "")
	elif not squad.everyone().any(func(one: Operator) -> bool: return one.health.state == HealthComponent.State.UP):
		_end(State.LOST, "Everyone is down, and nobody is left to help.")


## Without this one there's nothing left to win.
func _is_out_of_reach(objective: Objective) -> bool:
	return objective.state == Objective.State.LOST and not objective.is_optional


func _on_settled(objective: Objective) -> void:
	if is_goal_reached() or _is_out_of_reach(objective):
		extraction.open()


func _end(how: State, why: String) -> void:
	if state != State.ACTIVE or is_told:
		return
	state = how
	outcome = why
	ended.emit(how == State.WON)
