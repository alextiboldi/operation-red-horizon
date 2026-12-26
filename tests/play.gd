extends Node3D
## A bot that plays a whole mission like a player could: it only gives orders, and only shoots at guards it can see.
## `uv run tools/web.py play` runs it for every level and way in, quietly by night and loudly by day.
##
## This is the leader, who walks, aims and uses things. Commander decides what the squad does. It shows that a level can be
## finished, and roughly how hard that is.

const EVERY_TICKS: int = 8
const PATIENCE_MINUTES: float = 12.0
## How far it shoots, quietly and loudly.
const SHOOTS_M: Array[float] = [55.0, 100.0]
## While something is burning, it only stops for whoever is this close.
const HURRIES_M: float = 35.0
## Quietly, it leaves someone alone whom another guard this close could see falling.
const WITNESS_M: float = 30.0
const TOO_CLOSE_M: float = 20.0
## After a fight it waits this long for more, and until nobody needs help and it has caught its breath.
const CALM_SECONDS: float = 3.0
const PATIENCE_SECONDS: float = 45.0
## When it has aimed at someone for this long without a clear shot, it moves on for a while.
const AIMS_SECONDS: float = 7.0
const MOVES_ON_SECONDS: float = 2.0
const TRACE_SECONDS: float = 5.0
## What people are likely to take along instead of the usual: a loadout for each of the four, in its own words.
const PACKS: Dictionary[String, Array] = {
	# So that nobody hears them.
	"silent": [["rifle suppressor red_dot", "pistol suppressor", "drone 1", "night_camera 1", "battery 1"], ["marksman suppressor scope_4x", "pistol suppressor", "smoke 2"],
			["smg suppressor red_dot", "pistol suppressor", "drone_micro 1", "battery 2", "charge 1"], ["sniper suppressor", "pistol suppressor"]],
	# As much fire and armour as they can carry.
	"loud": [["rifle compensator red_dot magazine_long", "pistol", "vest 1", "first_aid 2", "flash 1"], ["heavy bipod red_dot", "pistol", "first_aid 2"],
			["shotgun red_dot", "pistol", "vest 1", "first_aid 2", "flash 2"], ["marksman compensator scope_4x", "pistol", "vest 1", "first_aid 1"]],
	# Small, quick and cheap.
	"light": [["smg suppressor red_dot", "pistol suppressor", "drone_micro 1"], ["smg suppressor red_dot", "pistol suppressor"],
			["smg suppressor red_dot", "pistol suppressor", "drone_micro 1", "battery 1"], ["smg suppressor red_dot", "pistol suppressor"]],
	# Nobody goes closer than they have to.
	"far": [["marksman suppressor", "pistol suppressor", "drone 1", "battery 1"], ["marksman suppressor", "pistol suppressor"],
			["sniper suppressor", "pistol suppressor", "drone_long 1"], ["sniper suppressor scope_6x", "pistol suppressor"]],
	# The one that everybody knows.
	"rifles": [["rifle suppressor red_dot", "pistol", "drone 1", "battery 1"], ["rifle suppressor scope", "pistol"],
			["rifle suppressor red_dot", "pistol", "drone 1", "battery 1", "charge 1"], ["rifle suppressor scope_4x", "pistol"]],
	# What the places bring in.
	"special": [["carbine smart_scope", "pistol suppressor", "drone 1", "thermal_camera 1"], ["heavy bipod", "pistol suppressor"],
			["rifle launcher red_dot", "pistol suppressor", "drone_long 1", "battery 1"], ["cannon", "pistol suppressor"]],
	# The usual, for somebody who never thinks of the drones.
	"blind": [["rifle suppressor", "pistol"], ["heavy", "pistol suppressor"], ["smg suppressor", "pistol", "charge 2"], ["sniper suppressor", "pistol"]],
}

var _is_loud: bool
## Decides about the squad. Null for a bot that just walks ahead.
var _commander: Commander
var _stage: Stage = Stage.new()
var _path: Pathfinder = Pathfinder.new()
var _gunner: Gunner = Gunner.new()
var _since_enemy: float = INF
## For how long somebody has needed help, or its own breath hasn't come back.
var _unfit_seconds: float = 0.0
var _aimed: float = 0.0
var _alarm_at: float = INF
var _spotted_at: float = INF
var _spotted_by: String = ""
var _is_over: bool = false
## Rounds fired and rounds that hit someone, for both sides.
var _rounds: Dictionary[StringName, Vector2i] = {Operator.SQUAD: Vector2i.ZERO, Operator.ENEMY: Vector2i.ZERO}

@onready var _leader: Operator


func _ready() -> void:
	# Which level, which way in, "quiet" or "loud", and a seed. After that, the name of a pack, "blinded" to keep their drones
	# on the ground, "follows" to leave the squad behind the leader, and "trace" to tell what's going on.
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	var way_in: Arrival.Kind = Arrival.Kind[wanted[1]]
	_is_loud = wanted[2] == "loud"
	seed(int(wanted[3]))
	add_child(_stage)
	_stage.prepare(wanted[0])
	await _stage.prepared
	if "blinded" in wanted:
		for one: Sentinel in Sentinel.all_of(_stage):
			one.stay_down()
	_stage.set_moment(12.0 if _is_loud else 23.0, 0.0, 0.0)
	_stage.deploy(way_in)
	if not _stage.mission:
		await _stage.deployed
	_leader = _stage.squad.leader
	# "loud" is a way to play, too, so only what comes after the seed counts.
	for pack: String in PACKS:
		if pack in wanted.slice(4):
			_carry(PACKS[pack])
	_gunner.first_error = 1.2
	_gunner.settled_error = 0.3
	_gunner.startled_within_m = 0.0
	# If there's one round for every pull of the trigger, nobody waits a second between two.
	_gunner.is_trained = not _leader.weapons[0].data.automatic
	_leader.fired.connect(func(_kick: Vector2) -> void:
			if _commander and _commander.makes_noise:
				_commander.makes_noise = false
				_leader.equip.call_deferred(0))
	_leader.add_child(_path)
	_leader.add_child(_gunner)
	for guard: EnemyAI in _stage.level.garrison.standing():
		guard.changed_state.connect(func(_from: EnemyAI.State) -> void:
			if guard.state == EnemyAI.State.COMBAT:
				_on_spotted(guard.global_position(), guard.goal))
	for sentinel: Sentinel in Sentinel.all_of(_stage):
		sentinel.saw.connect(func(someone: Operator) -> void: _on_spotted(sentinel.global_position, someone.global_position))
	for one: Node in get_tree().get_nodes_in_group(Operator.SQUAD) + get_tree().get_nodes_in_group(Operator.ENEMY):
		_count(one as Operator)
	_stage.level.garrison.child_entered_tree.connect(func(one: Node) -> void:
		if one is Operator:
			_count.call_deferred(one as Operator))
	if "follows" not in wanted:
		_commander = Commander.new(_stage, _is_loud, _path)
		add_child(_commander)
		_commander.begin()
	elif _is_loud:
		_stage.squad.give(Squad.Order.OPEN_FIRE)
	_stage.mission.ended.connect(func(_is_won: bool) -> void: _is_over = true)
	while not _is_over and _stage.mission.seconds < PATIENCE_MINUTES * 60.0:
		for tick: int in EVERY_TICKS:
			await get_tree().physics_frame
		if _alarm_at == INF and _stage.level.garrison.is_alarm_ringing():
			_alarm_at = _stage.mission.seconds
		if _commander:
			_commander.think(float(EVERY_TICKS) / Engine.physics_ticks_per_second)
		_think(float(EVERY_TICKS) / Engine.physics_ticks_per_second)
		if "trace" in wanted and fmod(_stage.mission.seconds, TRACE_SECONDS) < float(EVERY_TICKS) / Engine.physics_ticks_per_second:
			_trace()
	_report(" ".join(wanted).strip_edges())
	_stage.queue_free()
	for i: int in 5:
		await get_tree().process_frame
		OS.delay_msec(30)
	get_tree().quit()


## Whoever can't shoot without waking everybody doesn't sneak, either.
func _carry(loadouts: Array) -> void:
	for i: int in loadouts.size():
		var one: Loadout = Loadout.from_words(PackedStringArray(loadouts[i]))
		if not one or one.is_too_heavy():
			push_error("%s can't carry %s" % [_stage.squad.minds[i].operator.call_sign, loadouts[i]])
			return
		_stage.squad.minds[i].operator.carry(one)
	if _stage.squad.minds.any(func(mind: SquadMate) -> bool: return mind.quiet_weapon() == null):
		_is_loud = true


func _on_spotted(from: Vector3, at: Vector3) -> void:
	if _spotted_at == INF:
		_spotted_by = " from %s at %s" % [_stage.to_local(from).round(), _stage.to_local(at).round()]
		_spotted_at = _stage.mission.seconds


func _count(one: Operator) -> void:
	for weapon: WeaponComponent in one.weapons:
		weapon.fired.connect(func(_kick: Vector2) -> void: _rounds[one.side].x += 1)
		weapon.hit.connect(func(what: Object, _at: Vector3) -> void: _rounds[one.side].y += int(what is Hitbox))


## Where it is and what it's up to, for finding out why it doesn't get on.
func _trace() -> void:
	var guard: Operator = _whom_to_shoot()
	var states: PackedStringArray = []
	for one: EnemyAI in _stage.level.garrison.standing():
		if one.state != EnemyAI.State.PATROL:
			states.append("%s %s" % [EnemyAI.State.find_key(one.state), _stage.to_local(one.global_position()).round()])
	print("%s %s  at %s to %s, %s, health %d, shoots at %s, squad %s, guards %d: %s" % [Objective.clock(_stage.mission.seconds), _commander.describe() + ", " + _commander.describe_shots() if _commander else "", _stage.to_local(_leader.global_position).round(),
			_stage.to_local(_goal()).round(), Operator.Stance.find_key(_leader.stance), ceili(_leader.health.health), _stage.to_local(guard.global_position).round() if guard else "nobody",
			_stage.squad.mates.map(func(mate: SquadMate) -> String: return "%s %s" % [mate.doing(), _stage.to_local(mate.operator.global_position).round()]), _stage.level.garrison.standing().size(), ", ".join(states)])


func _report(what: String) -> void:
	var report: Mission.Report = _stage.mission.report()
	var guards: Array[Node] = get_tree().get_nodes_in_group("guards")
	var left: int = _stage.level.garrison.standing().size()
	var alive: int = _stage.squad.everyone().filter(func(one: Operator) -> bool: return one.health.state != HealthComponent.State.DEAD).size()
	if not _is_over:
		_trace()
		print("everyone: ", _stage.squad.everyone().map(func(one: Operator) -> String: return "%s %s %s %s" % [one.call_sign, HealthComponent.State.find_key(one.health.state), Operator.Stance.find_key(one.stance), _stage.to_local(one.global_position).round()]))
	print("%s  %s: %s at %s after %s, %d points, %sseen %s, alarm %s, %d of %d guards left, %d of us alive, rounds and hits %s, theirs %s. %s" % [
			"won " if report.state == Mission.State.WON else "lost", what, Mission.State.find_key(report.state).to_lower() if _is_over else "stuck", _stage.to_local(_leader.global_position).round(), Objective.clock(report.seconds), report.points, "%s, %d in sync shots, " % [_commander.describe(), _commander.dropped] if _commander else "",
			"never" if _spotted_at == INF else "at " + Objective.clock(_spotted_at) + _spotted_by, "never" if _alarm_at == INF else "at " + Objective.clock(_alarm_at),
			left, guards.size(), alive, _rounds[Operator.SQUAD], _rounds[Operator.ENEMY], report.outcome])


func _think(seconds: float) -> void:
	_leader.use = false
	_gunner.wants_fire = false
	if _leader.health.state != HealthComponent.State.UP:
		_path.stop()
		return
	var charge: Charge = Charge.threatening(_leader.global_position, get_tree())
	if not charge:
		charge = Charge.threatening(_goal(), get_tree())
	if charge:
		_gunner.target = null
		_gunner.look_ahead(_stage.mission.seconds)
		_path.get_clear_of(charge)
		return
	_since_enemy += seconds
	_unfit_seconds = 0.0 if _is_fit() else _unfit_seconds + seconds
	var guard: Operator = _whom_to_shoot()
	if _aimed < 0.0:
		_aimed = minf(_aimed + seconds, 0.0)
	else:
		_aimed = _aimed + seconds if (guard or _since_enemy < CALM_SECONDS) and _leader.velocity.length() < 0.5 else 0.0
	if _aimed > AIMS_SECONDS:
		_aimed = -MOVES_ON_SECONDS
	if _commander and _commander.makes_noise:
		# With the pistol, which has no suppressor.
		_leader.equip(1)
		_leader.aiming = true
		_gunner.target = null
		_gunner.gaze = _leader.sight().origin + Vector3(0.0, 1.0, -1.0) * 20.0
		if _leader.raised >= 1.0:
			_gunner.shoot_once()
		return
	if _aimed < 0.0 and not _is_startled():
		guard = null
		_since_enemy = INF
	if _commander and _commander.holds_back():
		guard = _commander.takes
	if guard:
		_since_enemy = 0.0
	if guard and (_is_loud or _is_startled()):
		if not _gunner.target:
			_path.stop()
		_gunner.turn_speed = 5.0
		_gunner.target = guard
		_gunner.gaze = _gunner.best_spot(guard)
		_gunner.fight_from_cover(_path, guard.sight().origin, seconds)
		return
	_gunner.target = null
	if guard:
		_path.stop()
		_leader.aiming = true
		_gunner.aim_true(guard)
		if _gunner.is_on_target() and _gunner.is_line_free() and (not _commander or _commander.may_fire()):
			_gunner.shoot_once()
			_aimed = 0.0
		return
	if _commander and _commander.waits() and _commander.place != Vector3.INF and _leader.global_position.distance_to(_commander.place) > 1.0:
		_leader.aiming = false
		_leader.take_stance(Operator.Stance.CROUCH)
		_path.go(_commander.place)
		_gunner.look_ahead(_stage.mission.seconds)
		return
	var is_patient: bool = _unfit_seconds > 0.0 and _unfit_seconds < PATIENCE_SECONDS and not Commander.is_in_a_hurry(_stage)
	if _since_enemy < CALM_SECONDS or is_patient or _commander and _commander.waits():
		_path.stop()
		_leader.take_stance(Operator.Stance.CROUCH)
		_gunner.look_around(_gunner.yaw(), _stage.mission.seconds, 0.3)
		return
	_leader.aiming = false
	_walk()


func _is_fit() -> bool:
	return (_leader.health.health >= _leader.health.maximum * _leader.health.recovers_to
			and _stage.squad.everyone().all(func(one: Operator) -> bool: return one.health.state != HealthComponent.State.DOWN))


func _walk() -> void:
	# There's nothing left to sneak for once the alarm has rung.
	_leader.take_stance(Operator.Stance.STAND if _is_loud or _is_startled() or _alarm_at < INF else Operator.Stance.CROUCH)
	var goal: Vector3 = _goal()
	var usable: Usable = _leader.usable()
	if usable and _stage.level.objectives.any(func(one: Objective) -> bool: return one.is_ancestor_of(usable)):
		_path.stop()
		_leader.use = true
	elif _leader.global_position.distance_to(goal) > 1.0:
		_path.go(_path.nearest_to(goal))
		_gunner.look_ahead(_stage.mission.seconds)
	elif _stage.mission.is_goal_reached():
		_path.stop()


func _goal() -> Vector3:
	for objective: Objective in _stage.level.objectives:
		if not objective.is_optional and objective.state == Objective.State.OPEN:
			return objective.place()
	return _stage.level.extraction.global_position


func _is_startled() -> bool:
	return _stage.squad.is_under_attack()


func _whom_to_shoot() -> Operator:
	var eye: Vector3 = _leader.sight().origin
	var best: Operator = null
	var closest: float = HURRIES_M if Commander.is_in_a_hurry(_stage) else SHOOTS_M[int(_is_loud)]
	for guard: EnemyAI in _stage.level.garrison.standing():
		var one: Operator = guard.get_parent()
		var distance: float = eye.distance_to(one.body.head()) - (SquadMate.NEW_TARGET_M if one == _gunner.target else 0.0)
		if distance < closest and _leader.is_clear(eye, one.body.head()) and (_is_loud or _is_startled() or distance < TOO_CLOSE_M or not _has_witness(guard)):
			best = one
			closest = distance
	return best


func _has_witness(victim: EnemyAI) -> bool:
	return _stage.level.garrison.standing().any(func(other: EnemyAI) -> bool:
			return (other != victim and other.global_position().distance_to(victim.global_position()) < WITNESS_M
					and _leader.is_clear(other.global_position() + Vector3.UP * 1.6, victim.global_position() + Vector3.UP * 1.2)))
