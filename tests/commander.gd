class_name Commander
extends Node
## What the bot in play.gd decides about its squad, the way a good player would. While drones look at the place from above,
## the squad takes out whom nobody would miss. By night, each of them then goes around the place to a side of their own, from
## where they see much of it and which suits their weapon. By day that's too much of a risk. So they stay close by, where the
## place doesn't see them but they see the way that guards come, and draw them out with a pistol shot. Everyone starts at once,
## with a volley at up to four of them, and whoever has a machine gun keeps their heads down. Whoever sees nobody from their
## place comes back to the leader, if that isn't far. Once it's calm, whoever sees furthest covers the others, who go in and
## share the goals.
##
## It only gives orders that a player can give, too.

enum Phase { LOOK, SURROUND, BEGIN, TAKE, LEAVE }

## Where it looks for places: this far from the middle, in this many directions.
const POSTS_M: Array[float] = [45.0, 55.0, 65.0, 75.0, 85.0, 95.0]
const DIRECTIONS: int = 24
## Two people on different sides are this far apart, seen from the middle. They still are if they're not quite there yet.
const SIDES_APART: float = deg_to_rad(70.0)
const STILL_APART: float = deg_to_rad(55.0)
## Loudly, places are this far apart, and so many of them to each side of the leader.
const CLOSE_BY_M: float = 8.0
const CLOSE_BY: int = 4
## Each metre on the way there has to be worth it, in points that it could see: quietly, and loudly.
const METRE_COSTS: Array[float] = [0.02, 0.1]
## A point counts for more if somebody who ducks can't be seen from there.
const COVER: float = 0.6
const FLAT: Vector3 = Vector3(1.0, 0.0, 1.0)
## They go around the place this far from its middle, and never closer than the second.
const RINGS_M: Array[float] = [85.0, 98.0, 72.0]
const KEEPS_OFF_M: float = 55.0
## Nobody waits where a guard could see them from this many times as far away as now, because guards walk around.
const ROOM: float = 1.6
## On the way they lie down if that's from this many times as far, for so long at least and at most.
const PASSES_BY: float = 1.3
const LIES_SECONDS: Vector2 = Vector2(2.0, 25.0)
## If that one never goes away, such as a sniper in a tower, they sneak on for so long before they lie down again. Closer than
## this there's no getting past, and they stay where they are.
const SNEAKS_ON_SECONDS: float = 30.0
const NO_WAY_PAST_M: float = 30.0
## What anybody could see of the place: so many points in each direction, this far apart.
const LOOKS_AT: int = 7
const LOOKS_EVERY_M: float = 11.0
## By day it's the other way round: everybody they see over there could shoot at them, which counts for this much. What they
## want to see is the way that guards come, at so many metres from the leader.
const SHOWS_COSTS: float = 0.5
const THEY_COME_M: Array[float] = [10.0, 16.0, 22.0, 28.0, 34.0, 40.0, 46.0]
## Rounds that are this slow are only good for close range.
const SLOW_M_PER_S: float = 500.0
const SLOW_REACH: float = 0.6
## So long everybody only looks around, and up to the second if somebody's looking for them.
const LOOKS_SECONDS: Vector2 = Vector2(6.0, 45.0)
## They start without whoever isn't there after so long.
const WAITS_SECONDS: float = 200.0
## They look at every so many metres of a way whether somebody could see them there. Each of those is as bad as so many metres
## more to walk.
const EXPOSED_EVERY_M: float = 6.0
const EXPOSED_COSTS_M: float = 25.0
## After a fight they stay where they are for so long at least, and up to the second as long as guards are looking for them.
const CALM_SECONDS: Vector2 = Vector2(6.0, 40.0)
## A sync shot has to be lined up by then, or it tries it with others, and with the same ones only after the second.
const LINES_UP_SECONDS: float = 12.0
## Whoever nobody can hit by then is left out.
const GIVES_UP_SECONDS: float = 5.0
const TRIES_AGAIN_SECONDS: float = 45.0
## If nobody has been found for so long whom they could take out quietly, that's it.
const NOBODY_SECONDS: float = 8.0
## How far the leader shoots for that, and goes to wait for the others.
const LEADER_SHOOTS_M: float = 80.0
const LEADER_GOES_M: float = 45.0
## They have to be on their way when a data core that they need is wiped in so many seconds.
const HURRIES_SECONDS: float = 70.0
## By day they don't wait until somebody who's looking for them gets closer than this.
const STRIKES_FIRST_M: float = 60.0
## How often they try to draw guards out by day, and how long it takes until somebody comes.
const MOST_LURES: int = 3
const LURED_SECONDS: float = 12.0
## Once they're found, whoever isn't in place comes back from this far away, and stays where they are from further away.
const COMES_BACK_M: float = 45.0
## So does whoever has had nobody to shoot at for so long, while the others fight.
const NO_USE_SECONDS: float = 5.0
## Nobody goes further away from the leader for a goal.
const SHARES_WITHIN_M: float = 35.0
## Quietly, it leaves someone alone whom another guard this close could see falling.
const WITNESS_M: float = 30.0


class Post:
	extends RefCounted

	var at: Vector3
	var angle: float
	## What each point is worth that can be seen from there, and how far away that is.
	var sees: PackedVector2Array = []


var stage: Stage
var is_loud: bool
var path: Pathfinder
var phase: Phase = Phase.LOOK
## Whom the leader has in a sync shot, or null.
var takes: Operator
## Whether the leader should fire a loud round, so that guards come and look.
var makes_noise: bool = false
## Where the leader waits for the others, or INF.
var place: Vector3 = Vector3.INF
var middle: Vector3
## Who began on which side of the place, on how many different ones the leader's mates were, and why that was the moment, for
## the report.
var sides: PackedStringArray = []
var mates_on_sides: int = 0
var began: String = ""
## How many fell to sync shots.
var dropped: int = 0

var _seconds: float = 0.0
var _calm_seconds: float = 0.0
var _posts: Array[Post] = []
var _targets: PackedVector3Array = []
## What they still have to do who lie down until a guard has passed, and for how long they have done that.
var _rest: Dictionary[SquadMate, Array] = {}
var _lies_seconds: Dictionary[SquadMate, float] = {}
## How long each of them has had nobody to shoot at from their place during a fight.
var _idle_seconds: Dictionary[SquadMate, float] = {}
## Who covers the others when they go in, and which goals somebody sees to besides the leader.
var _guardian: SquadMate
var _shared: Array[Objective] = []
## When it last tried to take this one out.
var _tried: Dictionary[Operator, float] = {}
## Those it's trying right now.
var _group: Array[Operator] = []
## Whether it doesn't matter any more who sees them fall.
var _is_volley: bool = false
var _quiet_seconds: float = 0.0
var _lures: int = 0
var _shot_seconds: float = 0.0
var _nobody_seconds: float = 0.0


func _init(stage_: Stage, is_loud_: bool, path_: Pathfinder) -> void:
	stage = stage_
	is_loud = is_loud_
	path = path_


## Looks at the map, then sends everyone off.
func begin() -> void:
	middle = _middle_of_it()
	_send_drones()


## Whether the leader still keeps out of sight, or waits until everybody has lined up their shot.
func holds_back() -> bool:
	return not stage.squad.is_under_attack() and (phase <= Phase.BEGIN or takes != null or not stage.squad.sync.shots.is_empty())


## Whether the leader stays where they are, whatever happens.
func waits() -> bool:
	return phase <= Phase.BEGIN or holds_back()


## Whether everybody else has theirs.
func may_fire() -> bool:
	return stage.squad.sync.shots.is_empty() or stage.squad.sync.is_ready()


func think(seconds: float) -> void:
	_seconds += seconds
	var is_fighting: bool = stage.squad.is_under_attack()
	_calm_seconds = 0.0 if is_fighting else _calm_seconds + seconds
	if is_fighting:
		takes = null
	if phase < Phase.TAKE and is_in_a_hurry(stage):
		_take()
	match phase:
		Phase.LOOK:
			if is_fighting:
				_go("found")
			elif is_loud and _is_about_to_be_found():
				_go("first shot")
			elif _seconds > LOOKS_SECONDS.x and not _takes_out(seconds) and (_seconds > LOOKS_SECONDS.y or is_loud or _is_calm()):
				phase = Phase.SURROUND
				_seconds = 0.0
				_surround()
		Phase.SURROUND:
			if is_fighting or _seconds > WAITS_SECONDS or stage.squad.mates.all(_is_ready):
				_go("found" if is_fighting else "ready" if stage.squad.mates.all(_is_ready) else "late")
			elif is_loud and _is_about_to_be_found():
				_go("first shot")
			else:
				_takes_out(seconds)
				for mate: SquadMate in stage.squad.mates:
					_watch_over(mate, seconds)
		Phase.BEGIN:
			if is_fighting:
				_let_them_fight(seconds)
			elif not _takes_out(seconds):
				if _is_volley and _calm_seconds > CALM_SECONDS.x and (_is_calm() or _calm_seconds > CALM_SECONDS.y):
					if is_loud and _lures < MOST_LURES:
						_lures += 1
						makes_noise = true
						_calm_seconds = -LURED_SECONDS
					else:
						_take()
				elif not _is_volley:
					_is_volley = true
					_nobody_seconds = 0.0
					_tried.clear()
		Phase.TAKE, Phase.LEAVE:
			if phase == Phase.TAKE and stage.level.objectives.all(func(one: Objective) -> bool: return one.is_optional or one.state != Objective.State.OPEN):
				phase = Phase.LEAVE
				stage.squad.give(Squad.Order.REGROUP)
			elif is_fighting:
				_let_them_fight(seconds)
			elif not _takes_out(seconds) or not stage.squad.sync.shots:
				_call_back()
				if phase == Phase.TAKE and _is_calm():
					_share_goals()


func describe() -> String:
	return "%s, %s%s, mates on %d sides" % [Phase.find_key(phase).to_lower(), began, ", ".join(sides), mates_on_sides]


## Whom it tries to take out right now.
func describe_shots() -> String:
	return "tries %d: %s, takes %s" % [_group.size(), stage.squad.sync.describe(), stage.to_local(takes.global_position).round() if takes else "nobody"] if _group else "tries nobody"


# Finding places.

## Of what's on the map: goals, alarms and power.
func _middle_of_it() -> Vector3:
	var places: Array[Vector3] = []
	for objective: Objective in stage.level.objectives:
		places.append(objective.global_position)
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.kind in [Taggable.Kind.ALARM, Taggable.Kind.GENERATOR] and stage.is_ancestor_of(tag):
			places.append(tag.global_position)
	return _on_ground(places.reduce(func(sum: Vector3, one: Vector3) -> Vector3: return sum + one, Vector3.ZERO) / places.size())


func _on_ground(at: Vector3, above: float = 0.0) -> Vector3:
	return stage.level.on_ground(at.x, at.z, above)


func _find_posts() -> void:
	var leader: Operator = stage.squad.leader
	var eye: Vector3 = Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH]
	for x: int in LOOKS_AT:
		for z: int in LOOKS_AT:
			var at: Vector3 = _on_ground(middle + Vector3(x - LOOKS_AT / 2, 0.0, z - LOOKS_AT / 2) * LOOKS_EVERY_M, 1.4)
			# Nobody sees through roofs.
			if leader.is_clear(at + Vector3.UP * 25.0, at):
				_targets.append(at)
	var places: Array[Vector3] = []
	var way: Array[Vector3] = []
	if is_loud:
		way = _way_they_come()
		for x: int in range(-CLOSE_BY, CLOSE_BY + 1):
			for z: int in range(-CLOSE_BY, CLOSE_BY + 1):
				places.append(leader.global_position + Vector3(x, 0.0, z) * CLOSE_BY_M)
	else:
		for i: int in DIRECTIONS:
			for far: float in POSTS_M:
				places.append(middle + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS) * far)
	for place_: Vector3 in places:
		var wanted: Vector3 = _on_ground(place_)
		var post: Post = Post.new()
		post.at = path.nearest_to(wanted)
		post.angle = _angle_of(post.at)
		if post.at.distance_to(wanted) > 2.0 or _is_seen(post.at, Operator.Stance.CROUCH, ROOM):
			continue
		for target: Vector3 in _targets:
			if leader.is_clear(post.at + eye, target):
				var worth: float = 1.0 if leader.is_clear(post.at + eye * COVER, target) else 1.0 + COVER
				post.sees.append(Vector2(-SHOWS_COSTS if is_loud else worth, post.at.distance_to(target)))
		for target: Vector3 in way:
			if leader.is_clear(post.at + eye, target):
				post.sees.append(Vector2(1.0 if leader.is_clear(post.at + eye * COVER, target) else 1.0 + COVER, post.at.distance_to(target)))
		_posts.append(post)


func _way_they_come() -> Array[Vector3]:
	var way: Array[Vector3] = []
	var corners: PackedVector3Array = path.way_to(middle, stage.squad.leader.global_position)
	var walked: float = 0.0
	for i: int in corners.size() - 1:
		var far: float = corners[i].distance_to(corners[i + 1])
		for wanted: float in THEY_COME_M:
			if wanted >= walked and wanted < walked + far:
				way.append(corners[i].move_toward(corners[i + 1], wanted - walked) + Vector3.UP * 1.2)
		walked += far
	return way


## Seen from the middle.
func _angle_of(at: Vector3) -> float:
	return Vector3.FORWARD.signed_angle_to((at - middle) * FLAT, Vector3.UP)


## The leader stays on the side where they are. Of the others, whoever sees furthest picks first.
func _surround() -> void:
	_find_posts()
	var leader: Operator = stage.squad.leader
	var taken: Array[Post] = []
	var near: Array[Post] = _posts.filter(func(post: Post) -> bool: return leader.global_position.distance_to(post.at) < LEADER_GOES_M)
	var own: Dictionary[Post, float] = _worth_of(near, leader.global_position, LEADER_SHOOTS_M, taken)
	if own:
		var best: Post = own.find_key(own.values().max())
		place = best.at
		taken.append(best)
	var mates: Array[SquadMate] = stage.squad.mates.duplicate()
	mates.sort_custom(func(a: SquadMate, b: SquadMate) -> bool: return _reach_of(a) > _reach_of(b))
	for mate: SquadMate in mates:
		var worth: Dictionary[Post, float] = _worth_of(_posts, mate.operator.global_position, _reach_of(mate), taken)
		while worth:
			var best: Post = worth.find_key(worth.values().max())
			var way: PackedVector3Array = [best.at] if is_loud else _way_round(mate.operator.global_position, best.at)
			if way:
				taken.append(best)
				_send(mate, way)
				break
			worth.erase(best)


## Of every one that's far enough from those that are taken, for somebody who comes from there and shoots that far.
func _worth_of(posts: Array[Post], from: Vector3, reach: float, taken: Array[Post]) -> Dictionary[Post, float]:
	var worth: Dictionary[Post, float] = {}
	for post: Post in posts:
		if taken.any(func(other: Post) -> bool: return other.at.distance_to(post.at) < CLOSE_BY_M / 2.0 if is_loud else absf(angle_difference(other.angle, post.angle)) < SIDES_APART):
			continue
		worth[post] = -(from.distance_to(post.at) if is_loud else absf(angle_difference(_angle_of(from), post.angle)) * RINGS_M[0]) * METRE_COSTS[int(is_loud)]
		for point: Vector2 in post.sees:
			if point.y < reach:
				worth[post] += point.x * lerpf(0.6, 1.2, minf(_flat(post.at - middle) / reach, 1.0))
	return worth


## How far away they're any good.
func _reach_of(mate: SquadMate) -> float:
	var data: WeaponData = mate.operator.weapons[0].data
	return minf(data.reach_m(), mate.who.shoots_m * (SLOW_REACH if data.muzzle_velocity < SLOW_M_PER_S else 1.0))


func _send(mate: SquadMate, way: PackedVector3Array) -> void:
	var steps: Array[Step] = []
	var from: Vector3 = mate.operator.global_position
	for at: Vector3 in way:
		var step: Step = Step.new(at, Operator.Stance.CROUCH, middle - at)
		step.speed = Step.Speed.SNEAK if _count_exposed(from, at, Operator.Stance.STAND) else Step.Speed.CAREFUL
		step.fire = Squad.Fire.RETURN
		steps.append(step)
		from = at
	steps[-1].looks_at = middle + Vector3.UP * Step.EYE_M
	steps[-1].is_aimed = true
	mate.carry_out(steps)


## Around the place to the left or to the right, closer to it or further away: whichever is best, or nothing if none of them
## gets there without coming close.
func _way_round(from: Vector3, to: Vector3) -> PackedVector3Array:
	var turn: float = angle_difference(_angle_of(from), _angle_of(to))
	var best: PackedVector3Array = []
	var least: float = INF
	for by: float in [turn, turn - signf(turn) * TAU] as Array[float]:
		var pieces: int = ceili(absf(by) / (PI / 4.0))
		for ring: float in RINGS_M if pieces > 1 else RINGS_M.slice(0, 1):
			var way: PackedVector3Array = []
			for i: int in range(1, mini(pieces, Step.MOST)):
				way.append(path.nearest_to(_on_ground(middle + Vector3.FORWARD.rotated(Vector3.UP, _angle_of(from) + by * i / pieces) * ring)))
			way.append(to)
			var costs: float = _costs_of(from, way) if pieces <= Step.MOST else INF
			if costs < least:
				best = way
				least = costs
	return best


## In metres.
func _costs_of(from: Vector3, way: PackedVector3Array) -> float:
	var costs: float = 0.0
	for to: Vector3 in way:
		var corners: PackedVector3Array = path.way_to(to, from)
		if not corners or corners[-1].distance_to(to) > 1.5:
			return INF
		var near: float = minf(KEEPS_OFF_M, minf(_flat(from - middle), _flat(to - middle)) - 1.0)
		for i: int in corners.size() - 1:
			costs += corners[i].distance_to(corners[i + 1])
			if Geometry3D.get_closest_point_to_segment(middle * FLAT, corners[i] * FLAT, corners[i + 1] * FLAT).distance_to(middle * FLAT) < near:
				return INF
		costs += _count_exposed(from, to, Operator.Stance.CROUCH) * EXPOSED_COSTS_M
		from = to
	return costs


## At how many places on the way there somebody could see them.
func _count_exposed(from: Vector3, to: Vector3, stance: Operator.Stance) -> int:
	var count: int = 0
	var corners: PackedVector3Array = PackedVector3Array([from]) + path.way_to(to, from)
	for i: int in corners.size() - 1:
		for piece: int in ceili(corners[i].distance_to(corners[i + 1]) / EXPOSED_EVERY_M):
			count += int(_is_seen(corners[i].move_toward(corners[i + 1], piece * EXPOSED_EVERY_M), stance))
	return count


## Whether a guard they know of would see somebody there, if it looked that way, and isn't further away than that.
func _is_seen(at: Vector3, stance: Operator.Stance, room: float = 1.0, within_m: float = INF) -> bool:
	var eye: Vector3 = at + Vector3.UP * Operator.EYE_HEIGHT[stance]
	var exposure: float = ExposureComponent.STANCES[stance] * lerpf(ExposureComponent.IN_THE_DARK, 1.0, stage.climate.light_at(eye)) * room
	return stage.level.garrison.standing().any(func(guard: EnemyAI) -> bool:
			return _is_marked(guard.get_parent() as Operator) and guard.global_position().distance_to(at) < within_m and guard.senses.could_see(eye, at + Vector3.UP * 0.6, exposure))


func _is_marked(one: Operator) -> bool:
	return (one.get_node("Tag") as Taggable).is_tagged


func _flat(way: Vector3) -> float:
	return Vector2(way.x, way.z).length()


# What they do.

## Each drone looks at something else, if it sees anything from up there.
func _send_drones() -> void:
	var places: Array[Vector3] = [middle]
	for objective: Objective in stage.level.objectives:
		if not objective.is_optional:
			places.push_front(objective.global_position)
	var minds: Array[SquadMate] = stage.squad.minds.duplicate()
	minds.sort_custom(func(a: SquadMate, b: SquadMate) -> bool: return a.who.drones_see > b.who.drones_see)
	for mind: SquadMate in minds:
		var drone: Drone = mind.operator.drone
		for place: Vector3 in places:
			var spot: Vector3 = drone.spot_above(place) if drone.is_along else Vector3.INF
			if spot != Vector3.INF and drone.sees_m() > drone.kind.watches_from_m:
				drone.watch(spot)
				places.erase(place)
				break


func _is_ready(mate: SquadMate) -> bool:
	return mate.operator.health.state != HealthComponent.State.UP or mate not in _rest and mate.plan.is_empty() and mate.is_in_place()


## With a guard close by, they lie down until that one is gone.
func _watch_over(mate: SquadMate, seconds: float) -> void:
	var here: Vector3 = mate.operator.global_position
	var is_near: bool = _is_seen(here, Operator.Stance.CROUCH, PASSES_BY)
	_lies_seconds[mate] = _lies_seconds.get(mate, 0.0) + seconds
	if mate not in _rest and is_near and not mate.is_in_place() and _lies_seconds[mate] > 0.0:
		_rest[mate] = mate.steps().duplicate()
		var step: Step = Step.new(path.nearest_to(here), Operator.Stance.PRONE, middle - here)
		step.speed = Step.Speed.SNEAK
		mate.carry_out([step] as Array[Step])
		_lies_seconds[mate] = 0.0
	elif mate in _rest and (_lies_seconds[mate] > LIES_SECONDS.y or not is_near and _lies_seconds[mate] > LIES_SECONDS.x):
		if not _is_seen(here, Operator.Stance.CROUCH, PASSES_BY, NO_WAY_PAST_M):
			mate.carry_out(_rest[mate])
			_lies_seconds[mate] = -SNEAKS_ON_SECONDS if is_near else 0.0
		_rest.erase(mate)


func _go(why: String) -> void:
	phase = Phase.BEGIN
	_calm_seconds = 0.0
	_is_volley = is_loud
	began = "%s at %s: " % [why, Objective.clock(stage.mission.seconds)]
	for one: Operator in stage.squad.everyone():
		sides.append("%s %s" % [one.call_sign, side_of(one.global_position)])
	mates_on_sides = _count_sides()
	for mate: SquadMate in stage.squad.mates:
		if not _is_ready(mate):
			var is_close: bool = mate.operator.global_position.distance_to(stage.squad.leader.global_position) < COMES_BACK_M
			stage.squad.give(Squad.Order.REGROUP if is_close else Squad.Order.STAY, Vector3.INF, mate)
	_rest.clear()
	if why == "first shot":
		_let_them_fight(0.0)


## Seen from the middle.
func side_of(at: Vector3) -> String:
	return ["north", "north-west", "west", "south-west", "south", "south-east", "east", "north-east"][posmod(roundi(_angle_of(at) / (PI / 4.0)), 8)]


func _count_sides() -> int:
	var angles: Array[float] = []
	for mate: SquadMate in stage.squad.mates:
		var angle: float = _angle_of(mate.operator.global_position)
		if angles.all(func(other: float) -> bool: return absf(angle_difference(other, angle)) > STILL_APART):
			angles.append(angle)
	return angles.size()


## Whether a guard who's looking for them would see one of them any moment.
func _is_about_to_be_found() -> bool:
	return stage.level.garrison.standing().any(func(guard: EnemyAI) -> bool:
			return guard.state != EnemyAI.State.PATROL and _is_marked(guard.get_parent() as Operator) and stage.squad.everyone().any(func(one: Operator) -> bool:
					return guard.global_position().distance_to(one.global_position) < STRIKES_FIRST_M and one.is_clear(one.sight().origin, (guard.get_parent() as Operator).middle())))


## Whether something is lost that they came for if they wait any longer.
static func is_in_a_hurry(stage_: Stage) -> bool:
	return stage_.level.objectives.any(func(one: Objective) -> bool:
			return one is Intel and not one.is_optional and one.state == Objective.State.OPEN and (one as Intel)._burn_left < HURRIES_SECONDS)


## Whether nobody they know of is looking for them.
func _is_calm() -> bool:
	return stage.level.garrison.standing().all(func(guard: EnemyAI) -> bool: return guard.state == EnemyAI.State.PATROL or not _is_marked(guard.get_parent() as Operator))


func _let_them_fight(seconds: float) -> void:
	for mate: SquadMate in stage.squad.mates:
		_idle_seconds[mate] = _idle_seconds.get(mate, 0.0) + seconds if mate.post and mate.is_in_place() and not _whom_to_pin_down(mate) else 0.0
		if _idle_seconds[mate] > NO_USE_SECONDS and mate.operator.global_position.distance_to(stage.squad.leader.global_position) < COMES_BACK_M:
			stage.squad.give(Squad.Order.REGROUP, Vector3.INF, mate)
		if mate.fire != Squad.Fire.OPEN:
			stage.squad.give(Squad.Order.OPEN_FIRE, Vector3.INF, mate)
		if mate.operator.weapons[0].data.magazine_size >= Gunner.MANY_ROUNDS and not mate.covers and not mate.gunner.target:
			var mark: Taggable = _whom_to_pin_down(mate)
			if mark:
				stage.squad.give(Squad.Order.OPEN_FIRE, mark.target(), mate)


## The closest guard who's fighting them, and whom this one can shoot at from where they are.
func _whom_to_pin_down(mate: SquadMate) -> Taggable:
	var best: Taggable = null
	var closest: float = mate.who.shoots_m
	for guard: EnemyAI in stage.level.garrison.standing():
		var one: Operator = guard.get_parent()
		var distance: float = mate.operator.global_position.distance_to(one.global_position)
		if guard.is_fighting() and _is_marked(one) and distance < closest and _sees_from(mate.operator.global_position, one):
			best = one.get_node("Tag")
			closest = distance
	return best


## Whoever is done where they are comes back to the leader. The one who covers them stays until they leave.
func _call_back() -> void:
	for mate: SquadMate in stage.squad.mates:
		if mate.post and mate.is_in_place() and not mate.has_work() and (mate != _guardian or phase == Phase.LEAVE):
			stage.squad.give(Squad.Order.REGROUP, Vector3.INF, mate)


## While the leader sees to the first goal, each of the others gets one close by.
func _share_goals() -> void:
	for mate: SquadMate in stage.squad.mates:
		if mate == _guardian or not mate.is_able() or mate.post:
			continue
		for thing: Usable in get_tree().get_nodes_in_group("usables"):
			var goal: Objective = _goal_of(thing)
			if (goal and goal not in _shared and thing.enabled and thing.tag and thing.tag.kind not in Markers.PEOPLE
					and thing.global_position.distance_to(stage.squad.leader.global_position) < SHARES_WITHIN_M):
				var at: Vector3 = thing.place_for(mate.operator.global_position, mate.path)
				if at != Vector3.INF:
					_shared.append(goal)
					stage.squad.give(Squad.Order.MOVE, at, mate)
					break


## The open goal that this belongs to, unless it's the leader's.
func _goal_of(thing: Usable) -> Objective:
	var open: Array[Objective] = stage.level.objectives.filter(func(one: Objective) -> bool: return one.state == Objective.State.OPEN)
	var main: Array[Objective] = open.filter(func(one: Objective) -> bool: return not one.is_optional)
	for goal: Objective in open:
		if goal.is_ancestor_of(thing) and not (main and goal == main[0]):
			return goal
	return null


## Whoever sees furthest stays where they are and covers the others, who come along.
func _take() -> void:
	phase = Phase.TAKE
	stage.squad.sync.clear()
	_guardian = stage.squad.mates.reduce(func(a: SquadMate, b: SquadMate) -> SquadMate: return a if _reach_of(a) > _reach_of(b) else b)
	for mate: SquadMate in stage.squad.mates:
		if mate != _guardian:
			stage.squad.give(Squad.Order.REGROUP, Vector3.INF, mate)


## Marks up to three whom nobody else would miss, or four if the leader can see one of them, waits until everyone has theirs,
## and gives the order. False once there's nobody left for that.
func _takes_out(seconds: float) -> bool:
	var sync: SyncShotManager = stage.squad.sync
	_shot_seconds += seconds
	_quiet_seconds += seconds
	if takes and takes.health.state != HealthComponent.State.UP:
		takes = null
	for one: Operator in _group.duplicate():
		if one.health.state != HealthComponent.State.UP:
			_group.erase(one)
			dropped += 1
	if takes or sync.shots:
		for shot: SyncShotManager.Shot in sync.shots.duplicate():
			if shot.state == SyncShotManager.State.BLOCKED and _shot_seconds > GIVES_UP_SECONDS and sync.shots.size() > 1:
				sync.mark(shot.target)
		if _shot_seconds > LINES_UP_SECONDS:
			sync.clear()
			takes = null
		elif not takes and sync.is_ready():
			sync.order()
		return true
	_group = _group_to_drop()
	_nobody_seconds = 0.0 if _group else _nobody_seconds + seconds
	_shot_seconds = 0.0
	for one: Operator in _group:
		_tried[one] = _quiet_seconds
		if one != takes:
			sync.mark(one)
	return _nobody_seconds < NOBODY_SECONDS


## Marked guards of whom nobody but each other could see them fall, and whom enough of the squad can reach.
func _group_to_drop() -> Array[Operator]:
	var able: Array[SquadMate] = stage.squad.mates.filter(func(mate: SquadMate) -> bool: return mate.is_able())
	for guard: EnemyAI in stage.level.garrison.standing():
		var group: Array[Operator] = []
		if not _add_with_witnesses(guard.get_parent() as Operator, group):
			continue
		var own: Array[Operator] = group.filter(_leader_could_take)
		takes = own[0] if own else null
		var rest: Array[Operator] = group.filter(func(one: Operator) -> bool: return one != takes)
		if _can_be_dealt(rest, able):
			return group
		takes = null
	return []


## Whether each of these can get somebody of their own.
func _can_be_dealt(left: Array[Operator], able: Array[SquadMate]) -> bool:
	return left.is_empty() or able.any(func(mate: SquadMate) -> bool:
			return _could_take(mate, left[0]) and _can_be_dealt(left.slice(1), able.filter(func(other: SquadMate) -> bool: return other != mate)))


func _could_take(mate: SquadMate, victim: Operator) -> bool:
	var feet: Vector3 = mate.operator.global_position
	return feet.distance_to(victim.global_position) < minf(mate.shoots_m(), mate.sees_m()) and _sees_from(feet, victim)


func _leader_could_take(victim: Operator) -> bool:
	var leader: Operator = stage.squad.leader
	return leader.weapon.data.is_suppressed and leader.global_position.distance_to(victim.global_position) < LEADER_SHOOTS_M and _sees_from(leader.global_position, victim)


func _sees_from(feet: Vector3, victim: Operator) -> bool:
	return victim.is_clear(feet + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH], victim.body.head())


## False if that gets too many, or if it was tried just now.
func _add_with_witnesses(victim: Operator, group: Array[Operator]) -> bool:
	if victim in group:
		return true
	if group.size() > SyncShotManager.MOST:
		return _is_volley
	if not _is_marked(victim) or victim.health.state != HealthComponent.State.UP or _quiet_seconds - _tried.get(victim, -INF) < TRIES_AGAIN_SECONDS:
		return _is_volley and not group.is_empty()
	group.append(victim)
	for other: EnemyAI in stage.level.garrison.standing():
		var one: Operator = other.get_parent()
		if (one != victim and one.global_position.distance_to(victim.global_position) < WITNESS_M
				and victim.is_clear(one.global_position + Vector3.UP * 1.6, victim.global_position + Vector3.UP * 1.2) and not _add_with_witnesses(one, group)):
			return false
	return true
