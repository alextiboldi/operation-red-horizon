class_name Roster
extends RefCounted
## Everyone and everything in a stage that a room and its pages talk about, by number. Both sides count the same way: the
## squad first, then in the order of the scene tree, and reinforcements at the end.

enum Works { NOT, YES, RINGS }

var people: Array[Operator] = []
var usables: Array[Usable] = []
var devices: Array[Device] = []
## Those of the devices that fly.
var sentinels: Array[Sentinel] = []
var walls: Array[Breachable] = []
var tags: Array[Taggable] = []
var goals: Array[Objective] = []
## How many times reinforcements have come.
var waves: int = 0

var _stage: Stage


func _init(stage: Stage) -> void:
	_stage = stage
	for mind: SquadMate in stage.squad.minds:
		people.append(mind.operator)
	for guard: EnemyAI in stage.level.find_children("*", "EnemyAI", true, false):
		people.append(guard.get_parent())
	usables.assign(stage.find_children("*", "Usable", true, false))
	devices.assign(stage.find_children("*", "Device", true, false))
	sentinels.assign(devices.filter(func(one: Device) -> bool: return one is Sentinel))
	walls.assign(stage.find_children("*", "Breachable", true, false))
	tags.assign(stage.find_children("*", "Taggable", true, false))
	goals = stage.level.objectives
	stage.level.garrison.reinforced.connect(_add)


func _add(newcomers: Array[Operator]) -> void:
	waves += 1
	for one: Operator in newcomers:
		people.append(one)
		usables.append(one.body.first_aid)
		tags.append(one.get_node("Tag"))


## Two stages with different ones can't belong together.
func sizes() -> PackedInt32Array:
	return [people.size(), usables.size(), devices.size(), walls.size(), tags.size(), goals.size()]


## What only changes now and then about all of them, for a page to be told.
func state() -> Array:
	var sync: SyncShotManager = _stage.squad.sync
	return [
		waves,
		PackedByteArray(usables.map(func(one: Usable) -> int: return int(one.enabled))),
		PackedByteArray(devices.map(func(one: Device) -> int: return Works.RINGS if one is Alarm and (one as Alarm).is_ringing else int(one.works))),
		PackedByteArray(walls.map(func(one: Breachable) -> int: return int(one.is_open))),
		PackedByteArray(tags.map(func(one: Taggable) -> int: return int(one.is_tagged))),
		goals.map(func(one: Objective) -> Array: return [one.state, one.outcome, one.note()]),
		sync.shots.map(func(shot: SyncShotManager.Shot) -> Array: return [people.find(shot.target), _stage.squad.minds.find(shot.mate), shot.state]),
		_stage.mortar.strikes,
		_stage.squad.laid.map(func(charge: Charge) -> Array: return [_stage.to_local(charge.global_position), people.find(charge.by)]),
	]


## The other half of state(). Nothing ever goes back to how it was, so it doesn't matter how old the last one is.
func be_told(news: Array) -> void:
	for i: int in news[0] - waves:
		_stage.level.garrison.reinforce()
	for i: int in usables.size():
		usables[i].enabled = news[1][i]
	for i: int in devices.size():
		if news[2][i] == Works.NOT:
			devices[i].stop()
		elif news[2][i] == Works.RINGS:
			(devices[i] as Alarm).ring()
	for i: int in walls.size():
		if news[3][i]:
			walls[i].open()
	for i: int in tags.size():
		if news[4][i] and tags[i].is_in_group("taggables"):
			tags[i].is_tagged = true
	for i: int in goals.size():
		goals[i].be_told(news[5][i][0], news[5][i][1], news[5][i][2])
	_stage.squad.sync.be_told(news[6].map(func(shot: Array) -> Array:
			return [people[shot[0]], _stage.squad.minds[shot[1]] if shot[1] >= 0 else null, shot[2]]))
	_stage.mortar.strikes = news[7]
	var places: PackedVector3Array = []
	var by: Array[Operator] = []
	for charge: Array in news[8]:
		places.append(_stage.to_global(charge[0]))
		by.append(people[charge[1]])
	_stage.squad.be_told_of_charges(places, by)


## How sure everybody who looks for the squad is of each of them: first the guards, then their drones.
func suspicions() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for i: int in range(_stage.squad.minds.size(), people.size()):
		all.append((people[i].get_node("DetectionComponent") as DetectionComponent).noticed)
	for one: Sentinel in sentinels:
		all.append(one.noticed)
	return all


## Which guard is this, by what decides for them? Null for the squad.
func mind_of(index: int) -> EnemyAI:
	return people[index].get_node_or_null("EnemyAI")


func person_with(health: HealthComponent) -> int:
	return people.find_custom(func(one: Operator) -> bool: return one.health == health)


func device_with(health: HealthComponent) -> int:
	return devices.find_custom(func(one: Device) -> bool: return one.health == health)
