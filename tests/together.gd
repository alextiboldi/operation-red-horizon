extends "res://main.gd"
## The whole game, for `uv run tools/web.py check`, which plays it in four browsers at once. A few more keys let it look
## into each page: 6 takes part in a sync shot, 7 writes down how everyone moves, and 8 says what the page knows.

const WALKS_SECONDS: float = 3.0
const NOTES_EVERY_TICKS: int = 20
## Longer than tools/web.py waits for the last one of the mates.
const HOLDS_SECONDS: float = 60.0

## Where everyone in the squad was at each tick.
var _been: Array[PackedVector3Array] = []
## The same now and then by the room's clock, because keys don't arrive at every page at the same moment.
var _noted: Dictionary[int, Array] = {}
var _ticks_left: int = 0


## What a page and its room have to agree on.
static func describe(roster: Roster) -> Dictionary[String, Array]:
	return {
		"people": roster.people.map(func(one: Operator) -> int: return one.health.state),
		"health": roster.people.slice(0, 4).map(func(one: Operator) -> int: return roundi(one.health.health / one.health.maximum * 20.0)),
		"goals": roster.goals.map(func(goal: Objective) -> int: return goal.state),
		"tags": roster.tags.map(func(tag: Taggable) -> bool: return tag.is_tagged),
		"counts": [roster.waves, roster.sizes()[0]],
	}


func _input(event: InputEvent) -> void:
	super(event)
	var key: InputEventKey = event as InputEventKey
	if not key or not key.pressed or key.echo or not guest or not guest.roster:
		return
	match key.physical_keycode:
		KEY_6:
			_shoot_together()
		KEY_7:
			_been.assign(range(4).map(func(_i: int) -> PackedVector3Array: return PackedVector3Array()))
			_noted.clear()
			_ticks_left = roundi(WALKS_SECONDS * 60.0)
		KEY_8:
			print("seen ", JSON.stringify(describe(guest.roster)))


func _physics_process(_delta: float) -> void:
	if _ticks_left <= 0:
		return
	_ticks_left -= 1
	var room_tick: int = roundi(guest._clock.now / NOTES_EVERY_TICKS) * NOTES_EVERY_TICKS
	if room_tick not in _noted and guest._clock.now >= room_tick:
		_noted[room_tick] = guest.roster.people.slice(0, 4).map(func(one: Operator) -> Array: return [snappedf(one.global_position.x, 0.01), snappedf(one.global_position.z, 0.01)])
	for i: int in 4:
		_been[i].append(guest.roster.people[i].global_position)
	if _ticks_left == 0:
		var walks: Array[Array] = []
		for places: PackedVector3Array in _been:
			var changes: PackedFloat32Array = []
			for tick: int in range(2, places.size()):
				changes.append((places[tick] - 2.0 * places[tick - 1] + places[tick - 2]).length() * 60.0)
			changes.sort()
			# How rough it is nearly all of the time, and at worst.
			walks.append([snappedf(changes[int(changes.size() * 0.95)], 0.01), snappedf(changes[-1], 0.01)])
		print("walked ", JSON.stringify({"own": stage.squad.minds.find(stage.squad.mind_of(guest.own)), "walks": walks, "noted": _noted}))


## Holds the sights on the guard that comes closest to the crosshair, and fires when everyone does.
func _shoot_together() -> void:
	var shots: Array[SyncShotManager.Shot] = stage.squad.sync.shots
	var target: Operator = shots[guest.number % shots.size()].target
	var heard: Array[String] = []
	stage.squad.said.connect(func(_who: Operator, line: String) -> void: heard.append(line))
	player.set_physics_process(false)
	guest.own.aiming = true
	for tick: int in roundi(HOLDS_SECONDS * Engine.physics_ticks_per_second):
		var to: Vector3 = target.body.head() - guest.own.sight().origin
		player.look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		if heard.has("Zero!"):
			break
		await get_tree().physics_frame
	guest.own.trigger = true
	await get_tree().create_timer(0.1).timeout
	guest.own.trigger = false
	guest.own.aiming = false
	player.set_physics_process(true)
	print("fired together" if heard.has("Zero!") else "never heard zero: %s" % [heard])
