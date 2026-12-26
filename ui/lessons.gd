class_name Lessons
extends PanelContainer
## Teaches a new player what this game does differently: one thing at a time, when it's of use, with the keys they picked.
## Whoever has done something once never hears of it again.

signal learned(lesson: StringName)

## What each lesson says, and the actions whose keys go with it. The first one whose time has come is next, so whatever
## can't wait stands before what can.
const LESSONS: Dictionary[StringName, Array] = {
	&"fly": ["Up and down: once its height turns white, guards can't hear it", &"drone_up", &"drone_down"],
	&"hover": ["Leave it up there: it marks whoever comes close", &"drone"],
	&"battery": ["Hold to put a new battery into the drone", &"drone"],
	&"set_off": ["Tap to set off what lies there, once somebody walks past", &"charge"],
	&"their_light": ["Lie still in the red light, and their drone sees nobody", &"prone"],
	&"lean": ["Lean out from behind cover", &"lean_left", &"lean_right"],
	&"smoke": ["Throw smoke in between: nobody sees through it", &"smoke"],
	&"fire": ["Shoot, and your squad shoots with you", &"fire"],
	&"first_aid": ["Hold to use a first aid kit", &"first_aid"],
	&"night_vision": ["See in the dark", &"night_vision"],
	&"go": ["Whoever waits for it sets off", &"go"],
	&"walk": ["Walk, and look around with the mouse", &"move_forward", &"move_left", &"move_back", &"move_right"],
	&"crouch": ["Crouch: guards see and hear you less", &"crouch"],
	&"prone": ["Lie down: in tall grass you almost disappear", &"prone"],
	&"tag": ["Binoculars: hold them on a guard to tag them", &"binoculars"],
	&"mark": ["Mark the guard you look at for a sync shot", &"mark"],
	&"drone": ["Send up the drone: it tags what it looks at", &"drone"],
	&"call_home": ["Tap to fly the drone again, hold to call it home", &"drone"],
	&"orders": ["Orders: hold the key, flick the mouse, let go", &"command"],
	&"pick": ["One of them goes where you look: hold it, add a number, flick up", &"command", &"pick_1", &"pick_2", &"pick_3"],
	&"map": ["Map: pick somebody, click where to go, drag to what they watch", &"map"],
	&"helmet": ["Hold to look through a helmet camera, and pick whose", &"helmet", &"pick_1", &"pick_2", &"pick_3"],
	&"charge": ["Hold to lay a charge where you stand", &"charge"],
	&"flash": ["Throw a flash grenade through a door, and look away", &"flash"],
	&"zoom": ["Four times closer, or not at all", &"binoculars"],
	&"launcher": ["Press it again for the grenade launcher: it comes down in the ring", &"weapon_1"],
}
const PRAISE_SECONDS: float = 1.0
const BREAK_SECONDS: float = 2.0
## Whoever doesn't follow a lesson for this long gets the next one. It comes back after the others.
const PATIENCE_SECONDS: float = 20.0
## A lesson stays this long after its time has passed.
const LINGERS_SECONDS: float = 2.0
const WALKS_M: float = 5.0
## With somebody this close, it's worth looking for them through the binoculars.
const FINDS_WITHIN_M: float = 120.0
## Their drone gets here soon.
const LIGHT_WITHIN_M: float = 30.0
## A drone that hangs around has been left behind once this share of its range is in between, or runs out below this much
## of its battery.
const LEFT_BEHIND: float = 0.4
const RUNS_OUT: float = 0.5
const FADES_PER_SECOND: float = 5.0

var player: PlayerController
## What the player has done already, in this mission or an earlier one.
var known: Dictionary[StringName, bool] = {}
## The one on the screen, if any.
var current: StringName = &""

var _order: Array[StringName] = LESSONS.keys()
var _shown_seconds: float = 0.0
var _late_seconds: float = 0.0
var _praise_left: float = 0.0
var _break_left: float = 0.0
var _began: Vector3
var _climate: Climate
## How many charges lay there a moment ago.
var _laid: int = 0
## Guards whom a mate has had in the sights for a sync shot.
var _locked: Array[Operator] = []
var _is_fighting: bool = false


func _ready() -> void:
	hide()
	_began = player.operator.global_position
	_climate = Climate.of(player.operator)
	player.spotter.tagged.connect(func(_tag: Taggable) -> void: _learn(&"tag"))
	player.marked.connect(func(_guard: Operator) -> void: _learn(&"mark"))
	if player.squad:
		player.squad.ordered.connect(_on_ordered)
	player.drone.changed.connect(_on_drone_changed)
	player.map_turned.connect(_make_way)
	Settings.changed.connect(_write)


func words() -> String:
	return LESSONS[current][0] if current else ""


## What the player has to press for it, by the names of the keys.
func shown_keys() -> Array[String]:
	var names: Array[String] = []
	for action: StringName in LESSONS[current].slice(1) if current else []:
		names.append(Settings.key_name(action))
	return names


func _physics_process(delta: float) -> void:
	modulate.a = move_toward(modulate.a, 1.0, FADES_PER_SECOND * delta)
	# Only once for all of them, because it asks every guard.
	_is_fighting = player.squad.is_under_attack()
	_look()
	_go_on(delta)
	_make_way()


func _make_way() -> void:
	visible = current != &"" and not player.is_reading_map


func _go_on(delta: float) -> void:
	if _praise_left > 0.0:
		_praise_left -= delta
		if _praise_left <= 0.0:
			_show(&"")
		return
	var next: StringName = _next()
	if not current:
		_break_left -= delta
		if next and _break_left <= 0.0:
			_show(next)
		return
	_shown_seconds += delta
	_late_seconds = 0.0 if _is_time(current) else _late_seconds + delta
	if _shown_seconds > PATIENCE_SECONDS:
		_order.erase(current)
		_order.append(current)
		_show(&"")
	elif next and _order.find(next) < _order.find(current):
		_show(next)
	elif _late_seconds > LINGERS_SECONDS:
		_show(&"")


## Whether they've done something by now, told or not.
func _look() -> void:
	var own: Operator = player.operator
	for shot: SyncShotManager.Shot in player.squad.sync.shots:
		if shot.state == SyncShotManager.State.LOCKED and shot.target not in _locked:
			_locked.append(shot.target)
	var laid: int = player.squad.charges_of(own).size()
	var done: Dictionary[StringName, bool] = {
		&"charge": laid > _laid,
		&"set_off": laid < _laid,
		&"walk": own.global_position.distance_to(_began) > WALKS_M,
		&"crouch": own.stance == Operator.Stance.CROUCH,
		&"prone": own.stance == Operator.Stance.PRONE,
		&"lean": own.lean != 0.0,
		&"night_vision": player.night_vision,
		&"drone": player.is_flying(),
		&"fly": &"fly" not in known and player.is_flying() and not player.drone.is_in_earshot(),
		&"their_light": own.stance == Operator.Stance.PRONE and _is_time(&"their_light"),
		&"map": player.is_reading_map,
		&"helmet": player.watched != null,
		&"battery": player.operator.changes_battery,
		&"first_aid": player.operator.treats,
		&"smoke": player.operator.throwing == &"smoke",
		&"flash": player.operator.throwing == &"flash",
		&"launcher": player.operator.uses_launcher,
		&"zoom": player.operator.weapon.is_zoomed_out,
		&"fire": _locked.any(func(guard: Operator) -> bool: return guard.health.state != HealthComponent.State.UP),
		&"tag": &"tag" not in known and player.rig.zoom >= 1.0 and _is_tagged(player.guard_in_sight()),
	}
	_laid = laid
	for lesson: StringName in done:
		if done[lesson]:
			_learn(lesson)


func _on_drone_changed() -> void:
	match player.drone.state:
		Drone.State.HOVERS:
			_learn(&"hover")
		Drone.State.RETURNS:
			_learn(&"call_home")


func _on_ordered(order: Squad.Order, whom: SquadMate, by: Operator, _at: Vector3) -> void:
	if by != player.operator:
		return
	_learn(&"go" if order == Squad.Order.GO else &"orders")
	if whom and order != Squad.Order.GO:
		_learn(&"pick")


## A mate may have been quicker, but the player has found them, too.
func _is_tagged(guard: Operator) -> bool:
	return guard != null and (guard.get_node("Tag") as Taggable).is_tagged


func _learn(lesson: StringName) -> void:
	if lesson in known:
		return
	known[lesson] = true
	learned.emit(lesson)
	if lesson == current:
		_praise_left = PRAISE_SECONDS
		_write()


func _next() -> StringName:
	for lesson: StringName in _order:
		if lesson not in known and _is_time(lesson):
			return lesson
	return &""


func _is_time(lesson: StringName) -> bool:
	if player.operator.health.state != HealthComponent.State.UP:
		return false
	match lesson:
		&"lean":
			return _is_fighting
		&"smoke":
			return _is_fighting and not player.is_away() and player.operator.pack.get(&"smoke", 0) > 0
		&"flash":
			return not _is_fighting and player.operator.pack.get(&"flash", 0) > 0
		&"zoom":
			return player.is_scoped() and player.operator.weapon.data.zooms_out
		&"launcher":
			return not _is_fighting and player.operator.pack.get(Grenade.LAUNCHED, 0) > 0
		&"fly", &"hover":
			return player.is_flying()
		&"drone":
			return not _is_fighting and not player.is_away() and player.drone.is_along and player.drone.charge >= Drone.LOWEST_BATTERY_TO_START
		&"tag":
			return not _is_fighting and not player.is_away() and _is_any_within(Operator.ENEMY, FINDS_WITHIN_M)
		&"their_light":
			return not _is_fighting and not player.is_away() and _is_any_within(&"sentinels", LIGHT_WITHIN_M)
		&"battery":
			return not _is_fighting and player.drone.charge < Drone.LOWEST_BATTERY_TO_START and player.drone.takes_battery()
		&"charge":
			return not _is_fighting and player.operator.charges > 0
		&"set_off":
			return _laid > 0
		&"first_aid":
			return not _is_fighting and player.operator.pack.get(&"first_aid", 0) > 0 and player.operator.health.is_hurt()
		&"call_home":
			return not _is_fighting and player.drone.state == Drone.State.HOVERS and (player.drone.strain() > LEFT_BEHIND or player.drone.battery < RUNS_OUT)
		&"pick":
			return not _is_fighting and &"orders" in known
		&"go":
			return player.squad and player.squad.mates.any(func(mate: SquadMate) -> bool: return mate.waits_for_go())
		&"helmet":
			return not _is_fighting and player.squad.others_than(player.operator).any(func(mate: SquadMate) -> bool: return mate.post != null)
		&"fire":
			return player.squad.sync.is_ready()
		&"night_vision":
			return not _is_fighting and _climate != null and _climate.daylight() < Climate.DARK
		&"mark":
			var guard: Operator = null if _is_fighting else player.guard_in_sight()
			return guard != null and guard.global_position.distance_to(player.operator.global_position) < player.squad.mates[0].who.shoots_m
	return not _is_fighting and not player.is_away()


## Whether anybody or anything of this group is that close, along the ground.
func _is_any_within(group: StringName, distance_m: float) -> bool:
	return get_tree().get_nodes_in_group(group).any(func(one: Node3D) -> bool:
			return ((one.global_position - player.operator.global_position) * Vector3(1.0, 0.0, 1.0)).length() < distance_m)


func _show(lesson: StringName) -> void:
	if not lesson:
		_break_left = BREAK_SECONDS
	current = lesson
	_shown_seconds = 0.0
	_late_seconds = 0.0
	modulate.a = 0.0
	_write()


func _write() -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	if not current:
		return
	var line: HBoxContainer = Kit.row(8, [])
	if _praise_left > 0.0:
		line.add_child(Kit.icon("circle-check"))
	else:
		for key: String in shown_keys():
			line.add_child(Kit.text(key, &"Key"))
	line.add_child(Kit.text(words()))
	add_child(line)
