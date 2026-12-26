extends Node3D
## Ten minutes of sneaking through a zone with patrols, played as fast as the computer can. The leader keeps away
## from guards and is invisible here, so whenever a guard notices something, it's because of a squadmate. That's a
## problem unless the leader lay in plain view too. Whatever follows from it isn't another one: guards hear shots, and find
## who was hit.
## `uv run tools/web.py soak` runs it.

const MINUTES: float = 10.0
const GUARDS: int = 6
const ZONE_M: float = 200.0
## Further from the leader than this, for this long, counts as stuck.
const LOST_M: float = 22.0
const LOST_SECONDS: float = 12.0
## What a careful player does about a guard this close: get low, turn around, lie down.
const CROUCHES_WITHIN_M: float = 45.0
const TURNS_WITHIN_M: float = 30.0
const LIES_WITHIN_M: float = 18.0
## Once every guard has been back on patrol for this long, the next one who notices something is news again.
const CALM_SECONDS: float = 5.0

var _random: RandomNumberGenerator = RandomNumberGenerator.new()
var _lost_seconds: Dictionary[SquadMate, float] = {}
var _guards: Array[EnemyAI] = []
var _problems: int = 0
var _calm_seconds: float = CALM_SECONDS
var _furthest: float = 0.0
var _walked: float = 0.0
var _legs: int = 0

@onready var _zone: Greybox = $Greybox
@onready var _squad: Squad = $Squad
var _path: Pathfinder = Pathfinder.new()


func _ready() -> void:
	_random.seed = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args() else 1
	_zone.navigation_mesh = (load("res://world/walkable.tres") as NavigationMesh).duplicate()
	_zone.bake_navigation_mesh(false)
	# The map gets ready in the background, however fast this runs. Without it, every patrol would start in the same spot.
	var map: RID = _zone.get_navigation_map()
	while NavigationServer3D.map_get_iteration_id(map) == 0 or not NavigationServer3D.map_get_closest_point_owner(map, Vector3.ZERO).is_valid():
		await get_tree().physics_frame
	_squad.leader.remove_from_group(Operator.SQUAD)
	_squad.leader.add_child(_path)
	for i: int in GUARDS:
		_add_patrol(Vector2.from_angle(TAU * i / GUARDS) * ZONE_M * 0.34)
	var last: Vector3 = _squad.leader.global_position
	for second: int in int(MINUTES * 60.0):
		for tick: int in 60:
			await get_tree().physics_frame
		_lead()
		_walked += last.distance_to(_squad.leader.global_position)
		last = _squad.leader.global_position
		_check(second)
	print("%s  %d problems in %.0f minutes, %d legs, %.0f m walked, a mate was at most %.0f m away" % [
			"FAIL" if _problems else "ok  ", _problems, MINUTES, _legs, _walked, _furthest])
	get_tree().quit(1 if _problems else 0)


func _add_patrol(around: Vector2) -> void:
	var route: Path3D = Path3D.new()
	route.curve = Curve3D.new()
	for i: int in 3:
		var corner: Vector2 = around + Vector2.from_angle(TAU * i / 3.0 + around.angle()) * 18.0
		route.curve.add_point(_path.nearest_to(Vector3(corner.x, 0.0, corner.y)))
	add_child(route)
	var guard: Operator = TestCase.GUARD.instantiate()
	add_child(guard)
	guard.global_position = route.curve.get_point_position(0)
	var mind: EnemyAI = guard.get_node("EnemyAI")
	mind.route = route
	mind.changed_state.connect(_on_guard_changed.bind(mind))
	_guards.append(mind)


## Walks from place to place, and keeps away from guards.
func _lead() -> void:
	var leader: Operator = _squad.leader
	var here: Vector3 = leader.global_position
	var closest: EnemyAI = _guards[0]
	for guard: EnemyAI in _guards:
		if guard.global_position().distance_to(here) < closest.global_position().distance_to(here):
			closest = guard
	var away: float = closest.global_position().distance_to(here)
	leader.take_stance(Operator.Stance.PRONE if away < LIES_WITHIN_M else Operator.Stance.CROUCH if away < CROUCHES_WITHIN_M else Operator.Stance.STAND)
	var walks_into_them: bool = away < TURNS_WITHIN_M and here.direction_to(_path.target_position).dot(here.direction_to(closest.global_position())) > 0.0
	if _path.is_there() or walks_into_them:
		for attempt: int in 20:
			var half: float = ZONE_M / 2.0 - 8.0
			var to: Vector3 = _path.nearest_to(Vector3(_random.randf_range(-half, half), 0.0, _random.randf_range(-half, half)))
			if to.distance_to(here) > 30.0 and _is_quiet(here, to):
				_path.go(to)
				_legs += 1
				break
	leader.aim_at = leader.sight().origin + (leader.velocity * Vector3(1.0, 0.0, 1.0) if leader.velocity.length() > 0.3 else Vector3.FORWARD) * 10.0


## Whether the way there stays clear of every guard, as they stand now.
func _is_quiet(from: Vector3, to: Vector3) -> bool:
	for guard: EnemyAI in _guards:
		var at: Vector3 = guard.global_position()
		var nearest: Vector3 = Geometry3D.get_closest_point_to_segment(at, from + from.direction_to(to) * 3.0, to)
		if nearest.distance_to(at) < minf(TURNS_WITHIN_M, from.distance_to(at)):
			return false
	return true


func _check(second: int) -> void:
	var is_calm: bool = _guards.all(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.PATROL or not guard.is_standing())
	_calm_seconds = _calm_seconds + 1.0 if is_calm else 0.0
	for mate: SquadMate in _squad.mates:
		var away: float = mate.operator.global_position.distance_to(_squad.leader.global_position)
		_furthest = maxf(_furthest, away)
		_lost_seconds[mate] = _lost_seconds.get(mate, 0.0) + 1.0 if away > LOST_M and mate.is_able() else 0.0
		if _lost_seconds[mate] == LOST_SECONDS:
			_problems += 1
			print("%4d s  %s got stuck at %s, %.0f m from the leader" % [second, mate.operator.call_sign, mate.operator.global_position, away])


func _on_guard_changed(from: EnemyAI.State, guard: EnemyAI) -> void:
	if from != EnemyAI.State.PATROL:
		return
	var who: Operator = guard.senses.most_noticed()
	var may_be_a_body: bool = not who and not _guards.all(func(other: EnemyAI) -> bool: return other.is_standing())
	var is_news: bool = _calm_seconds >= CALM_SECONDS and not may_be_a_body
	_calm_seconds = 0.0
	if not is_news:
		return
	var gives_away: bool = guard.senses.clarity_of(_squad.leader) == 0.0
	_problems += int(gives_away)
	print("%s became %s because of %s, %.0f m away, with the leader %s" % [guard.get_parent().name, EnemyAI.State.find_key(guard.state),
			who.call_sign + " (%s)" % Operator.Stance.find_key(who.stance) if who else "a sound", guard.global_position().distance_to(who.global_position if who else guard.goal),
			"out of view" if gives_away else "in plain view"])
