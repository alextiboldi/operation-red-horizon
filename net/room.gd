class_name Room
extends Node3D
## Where up to four people play one mission after the other. It runs on a server and is the only one that decides who gets
## hit, what guards do, and what's done. Every page tells it where its own operator is and what that one does. The room
## checks that, moves its own copy of them along, and tells everyone what's going on.
##
## The computer steers every operator without a person at the controls, just as when one person plays alone.

enum Phase { CHOOSING, BRIEFING, MISSION, OVER }
## How far someone is with getting ready.
enum Standing { NOBODY, LOADING, LOADED, READY }

const MOST: int = 4
const NEWS_EVERY_TICKS: int = 3
const STILL_HERE_EVERY_TICKS: int = 60
## Once somebody is ready, the others have this long.
const LEAVES_AFTER_SECONDS: float = 20.0
## A page has to introduce itself this soon, and leave just as soon when it's told to.
const KNOCKS_SECONDS: float = 5.0
## Without a word for this long, the computer takes over, and a little later nobody tells them anything any more.
const GONE_SECONDS: float = 1.0
const DEAF_SECONDS: float = 2.0
## Someone who died gets this long to see it before they carry on as somebody else.
const MOURNS_SECONDS: float = 2.5
## How far from where somebody looks a thing can be that they've just seen. It takes a moment until the room hears of it.
const SEES_ANGLE: float = deg_to_rad(25.0)
## A step can be so far off the walking map. Both sides have the same one.
const STRAYS_M: float = 0.3
## How long there's still news from the field after the end.
const LINGER_SECONDS: float = 6.0

var code: String = ""
var phase: Phase = Phase.CHOOSING
var plan: Plan = Plan.new()
## Goes up with every new stage, so that nobody mixes them up.
var run: int = 0
var stage: Stage
var roster: Roster
## Whoever came first is the host, who decides where to go.
var members: Array[Member] = []

## Those who haven't introduced themselves, and for how long.
var _knocking: Dictionary[Line, float] = {}
## Those who have to go, but still have to be told, and for how long.
var _leaving: Dictionary[Line, float] = {}
var _leaves_in: float = INF
var _over_seconds: float = 0.0
## How the last mission ended, for whoever comes later. Empty until it has.
var _end: Array = []
## What the roster counted before any reinforcements came.
var _sizes: PackedInt32Array = []
## What each of the squad set out with, in words.
var _gear: Dictionary[SquadMate, PackedStringArray] = {}


func _ready() -> void:
	# People have to be moved along before anything else happens.
	process_physics_priority = -1


func let_in(line: Line) -> void:
	_knocking[line] = 0.0


func _physics_process(delta: float) -> void:
	for line: Line in _leaving.keys():
		line.poll()
		_leaving[line] += delta
		if line.is_closed() or _leaving[line] > KNOCKS_SECONDS:
			# Without anybody who remembers it, the connection ends.
			_leaving.erase(line)
	for line: Line in _knocking.keys():
		_answer(line, delta)
	for member: Member in members.duplicate():
		_listen_to(member, delta)
	match phase:
		Phase.BRIEFING:
			_wait_for_everyone(delta)
		Phase.OVER:
			_over_seconds += delta
	if stage:
		# Nobody has to guard an empty room.
		stage.process_mode = Node.PROCESS_MODE_DISABLED if members.is_empty() or _over_seconds > LINGER_SECONDS else Node.PROCESS_MODE_INHERIT
	if stage and stage.mission and stage.can_process():
		_play()
	if roster and phase in [Phase.BRIEFING, Phase.MISSION] and Engine.get_physics_frames() % NEWS_EVERY_TICKS == 0:
		_tell_steps()
	if Engine.get_physics_frames() % STILL_HERE_EVERY_TICKS == 0:
		for member: Member in members:
			member.say([Wire.Tell.STILL_HERE])


# Coming and going.

func _answer(line: Line, delta: float) -> void:
	line.poll()
	_knocking[line] += delta
	if line.has_next():
		var message: Array = Wire.read_ask(line.next())
		_knocking.erase(line)
		if not message or message[0] != Wire.Ask.HELLO:
			_turn_away(line, Line.JUNK)
		elif message[1] != Wire.VERSION:
			_turn_away(line, Line.OTHER_VERSION)
		elif members.size() == MOST:
			_turn_away(line, Line.FULL)
		else:
			_welcome(line)
	elif line.is_closed() or _knocking[line] > KNOCKS_SECONDS:
		_knocking.erase(line)
		_turn_away(line, Line.JUNK)


func _turn_away(line: Line, because: int) -> void:
	line.hang_up(because)
	_leaving[line] = 0.0


func _welcome(line: Line) -> void:
	var number: int = 0
	while members.any(func(other: Member) -> bool: return other.number == number):
		number += 1
	var member: Member = Member.new(line, number)
	members.append(member)
	member.say([Wire.Tell.WELCOME, code, number])
	_tell_room()
	if _end:
		member.say(_end)


func _say_goodbye(member: Member) -> void:
	_leave_the_controls(member)
	members.erase(member)
	_tell_room()


# What pages say.

func _listen_to(member: Member, delta: float) -> void:
	member.line.poll()
	member.pass_time(delta)
	while member in members and member.line.has_next():
		var message: Array = Wire.read_ask(member.line.next())
		if not member.count(not message.is_empty() and _hear(member, message)):
			_turn_away(member.line, Line.JUNK)
			_say_goodbye(member)
			return
	if member in members and member.line.is_stuck():
		_turn_away(member.line, Line.JUNK)
		_say_goodbye(member)
	elif member in members and member.line.is_closed():
		_say_goodbye(member)


## Returns whether that made any sense. Something that only comes too late does.
func _hear(member: Member, message: Array) -> bool:
	match message[0]:
		Wire.Ask.PLAN:
			return _on_plan(member, message[1], message[2], message[3], message[4], message[5])
		Wire.Ask.LOADED:
			return _on_loaded(member, message[1], message[2])
		Wire.Ask.READY:
			return _on_ready(member, message[1], message[2])
		Wire.Ask.PICK:
			return _on_pick(member, message[1])
		Wire.Ask.HERE:
			return _on_here(member, message[1], message[2], message[3], message[4], message[5])
		Wire.Ask.HELICOPTER:
			# That button is in the menu, where the computer plays for them.
			if phase == Phase.MISSION and stage.mission and member.loaded_run == run:
				stage.mission.extraction.open()
			return true
		Wire.Ask.STEPS:
			return _on_steps(member, message[1], message[2], message[3], message.slice(4))
	# All the rest takes someone who's in the middle of it.
	var is_playing: bool = member.is_steering and stage.mission != null and phase == Phase.MISSION
	match message[0]:
		Wire.Ask.SHOT:
			return not is_playing or _on_shot(member, message[1], message[2])
		Wire.Ask.THROW:
			return not is_playing or _on_throw(member, message[1], message[2], message[3])
		Wire.Ask.HIT:
			return not is_playing or _on_hit(member, message[1], message[2], message[3], message[4])
		Wire.Ask.ORDER:
			return not is_playing or _on_order(member, message[1], message[2], message[3])
		Wire.Ask.MARK:
			return not is_playing or _on_mark(member, message[1])
		Wire.Ask.TAG:
			return not is_playing or _on_tag(member, message[1])
		Wire.Ask.MORTAR:
			return not is_playing or _on_mortar(message[1])
		Wire.Ask.CALL_HOME:
			if is_playing:
				member.mind.operator.drone.come_home()
			return true
		Wire.Ask.SET_OFF:
			if is_playing:
				stage.squad.set_off(member.mind.operator)
			return true
		Wire.Ask.WATCH:
			return not is_playing or _on_watch(member, message[1], message[2])
		Wire.Ask.MODULE:
			return not is_playing or _on_module(member, message[1])
	return false


func _on_plan(member: Member, level: String, way_in: int, moment: int, sky: int, is_blinded: bool) -> bool:
	var is_possible: bool = (Region.PLACES.any(func(place: Region.Place) -> bool: return place.level == level) and way_in in Arrival.Kind.values()
			and moment >= 0 and moment < Plan.MOMENTS.size() and sky >= 0 and sky < Plan.SKIES.size())
	if not is_possible or member != members[0]:
		return false
	plan.level = level
	plan.way_in = way_in as Arrival.Kind
	plan.moment = moment
	plan.sky = sky
	var brings_drones_back: bool = plan.is_blinded and not is_blinded
	plan.is_blinded = is_blinded
	if phase != Phase.BRIEFING or stage.level_name != level or brings_drones_back:
		_set_stage()
	elif stage.is_prepared:
		plan.apply_to(stage)
	_tell_room()
	return true


func _on_loaded(member: Member, which_run: int, sizes: PackedInt32Array) -> bool:
	if which_run != run:
		return true
	member.loaded_run = run
	member.sizes = sizes
	member.silent_seconds = 0.0
	if _fits_in(member):
		_tell_room()
	return true


## Someone may say they're the same version and still have built something else. They have to go. Whoever is quicker than
## the room gets checked later.
func _fits_in(member: Member) -> bool:
	if not roster or member.loaded_run != run or member.sizes == _sizes:
		return true
	_turn_away(member.line, Line.OTHER_VERSION)
	_say_goodbye(member)
	return false


func _on_ready(member: Member, is_ready: bool, gear: Array) -> bool:
	if gear.size() != MOST:
		return false
	member.is_ready = is_ready
	member.gear = range(MOST).map(func(i: int) -> PackedStringArray: return _possible(gear[i], Specialist.ALL[i]))
	_tell_room()
	return true


## What somebody says they carry, or the usual things if nobody could. An old page may not know better.
func _possible(words: Variant, who: Specialist) -> PackedStringArray:
	var made: Loadout = Loadout.from_words(words) if words is PackedStringArray else null
	return made.words() if made and not made.is_too_heavy() else who.usual


## Whoever is at the controls already comes too late, and so does whoever isn't the first to ask.
func _on_pick(member: Member, which: int) -> bool:
	if which < 0 or which >= MOST:
		return false
	var is_taken: bool = members.any(func(other: Member) -> bool: return other.number == which or other.mind and other.mind == stage.squad.minds[which])
	if member.is_steering or is_taken:
		return true
	if member.mind and phase == Phase.MISSION:
		if stage.squad.minds[which].operator.health.state != HealthComponent.State.UP:
			return true
		_hand_over(stage.squad.minds[which], member)
	member.number = which
	member.say([Wire.Tell.WELCOME, code, which])
	_tell_room()
	return true


func _on_here(member: Member, turn: int, tick: int, look: PackedByteArray, flight: int, drone: Vector3) -> bool:
	member.silent_seconds = 0.0
	if not member.mind or turn != member.turn:
		return true
	if tick == Wire.IN_A_MENU:
		_leave_the_controls(member)
		return true
	var claim: Wire.Look = Wire.Look.read(look, 0)
	if not claim or tick > Wire.MOST_TICKS or flight < 0:
		return false
	if member.is_steering and member.claim(tick, claim, stage.global_position):
		# Not earlier, because whoever comes later looks around in the briefing first. Until then, the computer goes on.
		member.mind.is_resting = true
	else:
		_hand_over(member.mind, member)
	member.fly(flight, stage.to_global(drone))
	return true


func _on_shot(member: Member, from: Vector3, way: Vector3) -> bool:
	if absf(way.length() - 1.0) > 0.01:
		return false
	var one: Operator = member.mind.operator
	if member.may_shoot(stage.to_global(from)):
		one.weapon.shoot(Wire.eye_at(stage.to_global(from), way), false)
		# Nobody counts a person's rounds here, but the computer has some left when it takes over.
		one.weapon.rounds = one.weapon.data.magazine_size
		_tell_shot(member.mind.operator, from, way)
	return true


func _on_throw(member: Member, kind: int, from: Vector3, velocity: Vector3) -> bool:
	if kind < 0 or kind >= Grenade.MODELS.size():
		return false
	if member.may_throw(Grenade.MODELS.keys()[kind], stage.to_global(from), velocity):
		member.mind.operator.let_go(Grenade.MODELS.keys()[kind], stage.to_global(from), velocity)
	return true


func _on_hit(member: Member, is_thing: bool, index: int, zone: int, at: Vector3) -> bool:
	if index < 0 or index >= (roster.devices.size() if is_thing else roster.people.size()) or zone not in Hitbox.Zone.values():
		return false
	var health: HealthComponent = roster.devices[index].health if is_thing else roster.people[index].health
	if health == member.mind.operator.health:
		return false
	var shot: WeaponData = member.shot_that_hit(health, stage.to_global(at))
	if shot:
		health.take_hit(shot, zone as Hitbox.Zone)
	return true


## An order for somebody who isn't alive any more only comes too late.
func _on_order(member: Member, order: int, whom: int, at: Vector3) -> bool:
	var needs_a_place: bool = order in Squad.ABOUT_A_PLACE or order == Squad.Order.OPEN_FIRE and at != Vector3.ZERO
	if order not in Squad.Order.values() or needs_a_place and not _is_here(at) or whom < -1 or whom >= stage.squad.minds.size():
		return false
	var mind: SquadMate = stage.squad.minds[whom] if whom >= 0 else null
	if not mind or mind.operator.health.state != HealthComponent.State.DEAD:
		stage.squad.give(order as Squad.Order, stage.to_global(at) if needs_a_place else Vector3.INF, mind, member.mind.operator)
	return true


## The computer's drones listen to everybody, and people's only to them.
func _on_watch(member: Member, whom: int, at: Vector3) -> bool:
	if whom < 0 or whom >= stage.squad.minds.size() or not _is_here(at):
		return false
	var mind: SquadMate = stage.squad.minds[whom]
	if members.any(func(other: Member) -> bool: return other != member and other.mind == mind):
		return true
	if at == Vector3.ZERO:
		mind.operator.drone.come_home()
	else:
		mind.operator.drone.watch(stage.to_global(at))
	return true


func _on_module(member: Member, at: Vector3) -> bool:
	if not _is_here(at):
		return false
	member.mind.operator.drone.use_module(stage.to_global(at))
	return true


## Everyone may plan for everyone. Steps where nobody can stand are left out, and so are those that are done by now.
func _on_steps(member: Member, which_run: int, planned: int, whom: int, packed: Array) -> bool:
	var count: int = (packed[1] as PackedByteArray).size()
	if whom < 0 or whom >= MOST or count > Step.MOST or packed[0].size() != count * 2 or packed[2].size() != count:
		return false
	# Even if it comes too late, because their page waits for this number before it shows a plan again.
	member.planned = planned
	if which_run != run or phase not in [Phase.BRIEFING, Phase.MISSION]:
		return true
	if not roster:
		# The page was quicker than the room.
		stage.prepared.connect(func() -> void: _on_steps(member, which_run, planned, whom, packed), CONNECT_ONE_SHOT)
		return true
	var mind: SquadMate = stage.squad.minds[whom]
	if mind.operator.health.state == HealthComponent.State.DEAD:
		return true
	var steps: Array[Step] = Step.unpack(packed, stage).filter(func(step: Step) -> bool:
			return (step.id not in mind.done and _is_here(stage.to_local(step.at)) and _is_here(stage.to_local(step.looks_at))
					and mind.path.nearest_to(step.at).distance_to(step.at) < STRAYS_M))
	if phase == Phase.BRIEFING and steps:
		steps[0].waits = true
	mind.carry_out(steps)
	if phase == Phase.BRIEFING:
		plan.keep_routes(stage)
	return true


func _on_mark(member: Member, index: int) -> bool:
	if index < stage.squad.minds.size() or index >= roster.people.size():
		return false
	if _can_see(member, roster.people[index].get_node("Tag")):
		stage.squad.sync.mark(roster.people[index])
	return true


func _on_tag(member: Member, index: int) -> bool:
	if index < 0 or index >= roster.tags.size():
		return false
	roster.tags[index].is_tagged = roster.tags[index].is_in_group("taggables") and _can_see(member, roster.tags[index])
	return true


## Whether somebody can have seen this a moment ago, with their own eyes or from their drone. What's marked already, everyone
## can see.
func _can_see(member: Member, tag: Taggable) -> bool:
	var one: Operator = member.mind.operator
	var eye: Transform3D = one.sight()
	return (tag.is_tagged or (-eye.basis.z).angle_to(tag.target() - eye.origin) < SEES_ANGLE and _is_in_the_open(eye.origin, tag, one.sees_past)
			or member.flight > 0 and _is_in_the_open(one.drone.sight().origin, tag, one.drone.sees_past))


func _is_in_the_open(from: Vector3, tag: Taggable, sees_past: Callable) -> bool:
	return from.distance_to(tag.target()) < Spotter.REACH_M and sees_past.call(from, tag.target().move_toward(from, Spotter.DEPTH_M))


func _on_mortar(at: Vector3) -> bool:
	if not _is_here(at):
		return false
	stage.mortar.call_on(stage.to_global(at))
	return true


## Whether this place is anywhere near the level.
func _is_here(at: Vector3) -> bool:
	return maxf(absf(at.x), absf(at.z)) < stage.level.size_m and absf(at.y) < stage.level.size_m


# From one mission to the next.

func _set_stage() -> void:
	run += 1
	phase = Phase.BRIEFING
	_leaves_in = INF
	_over_seconds = 0.0
	_end = []
	roster = null
	_gear.clear()
	for member: Member in members:
		_leave_the_controls(member)
		member.mind = null
		member.is_ready = false
		member.told = []
		member.told_steps = []
		member.events.clear()
	if stage:
		stage.queue_free()
	stage = Stage.new()
	stage.is_shared = true
	stage.prepared.connect(_on_prepared)
	stage.deployed.connect(_on_deployed)
	add_child(stage)
	stage.prepare(plan.level)


func _on_prepared() -> void:
	roster = Roster.new(stage)
	_sizes = roster.sizes()
	members.duplicate().map(_fits_in)
	plan.apply_to(stage)
	plan.hand_out_routes(stage)
	for one: Operator in roster.people:
		_watch(one)
	stage.level.garrison.reinforced.connect(func(newcomers: Array[Operator]) -> void: newcomers.map(_watch))
	for i: int in roster.usables.size():
		_watch_use_of(roster.usables[i])
	stage.level.garrison.reinforced.connect(func(newcomers: Array[Operator]) -> void:
		for one: Operator in newcomers:
			_watch_use_of(one.body.first_aid))
	stage.mortar.called.connect(func(points: PackedVector3Array) -> void:
		_tell_all([Wire.Event.STRIKE, _seen_from_here(points)]))
	stage.squad.said.connect(func(who: Operator, line: String) -> void: _tell_all([Wire.Event.SAID, roster.people.find(who), line]))
	stage.squad.called.connect(func(who: Operator, what: String, at: Vector3) -> void: _tell_all([Wire.Event.CALLED, roster.people.find(who), what, stage.to_local(at)]))
	stage.squad.ordered.connect(func(order: Squad.Order, whom: SquadMate, by: Operator, at: Vector3) -> void:
		_tell_all([Wire.Event.ORDERED, order, stage.squad.minds.find(whom), roster.people.find(by), stage.to_local(at) if at.is_finite() else Vector3.ZERO]))


## Everyone leaves together, but nobody waits forever for someone who went to get coffee.
func _wait_for_everyone(delta: float) -> void:
	var ready_: int = members.filter(func(member: Member) -> bool: return member.is_ready and member.loaded_run == run).size()
	if not stage.is_prepared or ready_ == 0:
		_leaves_in = INF
		return
	if _leaves_in == INF:
		_leaves_in = LEAVES_AFTER_SECONDS
		_tell_room()
	_leaves_in -= delta
	if ready_ == members.size() or _leaves_in <= 0.0:
		_leaves_in = INF
		phase = Phase.MISSION
		for member: Member in members:
			# There was nothing to say until now.
			member.silent_seconds = 0.0
		_hand_out_gear()
		# Before anyone is there, or pages would hear of people in a mission that hasn't begun for them.
		_tell_room()
		stage.deploy(plan.way_in if plan.way_in in stage.level.entries else stage.level.entries.keys()[0])


## From here on nothing changes in anybody's hands. People bring their own things, and the host packs for the computer's mates.
func _hand_out_gear() -> void:
	for i: int in stage.squad.minds.size():
		var owners: Array[Member] = members.filter(func(member: Member) -> bool: return member.number == i)
		var packed: Array = (owners[0] if owners else members[0]).gear
		var mind: SquadMate = stage.squad.minds[i]
		_gear[mind] = packed[i] if packed else Specialist.ALL[i].usual
		mind.operator.carry(Loadout.from_words(_gear[mind]))


func _on_deployed() -> void:
	stage.mission.ended.connect(_on_ended)
	for mind: SquadMate in stage.squad.minds:
		mind.is_resting = false


func _on_ended(_is_won: bool) -> void:
	phase = Phase.OVER
	var report: Mission.Report = stage.mission.report()
	_end = [Wire.Tell.END, run, report.state, report.outcome, report.seconds, report.points, report.lines]
	for member: Member in members:
		member.say(_end)
	_tell_room()


# Who steers whom.

## Someone alive whom no other person has. That's the one they've picked, if possible.
func _find_someone_for(member: Member) -> void:
	var minds: Array[SquadMate] = stage.squad.minds.duplicate()
	minds.push_front(minds[member.number])
	for state: HealthComponent.State in [HealthComponent.State.UP, HealthComponent.State.DOWN] as Array[HealthComponent.State]:
		for mind: SquadMate in minds:
			if mind.operator.health.state == state and not members.any(func(other: Member) -> bool: return other != member and other.mind == mind):
				if member.mind and member.mind != mind:
					_leave_the_controls(member)
				_hand_over(mind, member)
				return


## A person takes over from the computer, or gets put back to where the room last saw them.
func _hand_over(mind: SquadMate, member: Member) -> void:
	var at: Vector3 = mind.operator.global_position - stage.global_position
	member.take(mind, at)
	member.say([Wire.Tell.YOURS, member.turn, stage.squad.minds.find(mind), at, mind.operator.facing()])


## The computer takes over from a person.
func _leave_the_controls(member: Member) -> void:
	if member.is_steering:
		member.let_go()
		member.mind.is_resting = false


## Somebody leads, and nobody follows someone who has no person any more.
func _keep_a_leader() -> void:
	var fit: Array[Member] = members.filter(func(member: Member) -> bool: return member.is_steering and member.mind.operator.health.state != HealthComponent.State.DEAD)
	if not fit:
		return
	if not fit.any(func(member: Member) -> bool: return member.mind.operator == stage.squad.leader):
		stage.squad.lead(fit[0].mind.operator)
	for mind: SquadMate in stage.squad.minds:
		if not fit.any(func(member: Member) -> bool: return member.mind.operator == mind.follows):
			mind.follows = stage.squad.leader


# The mission.

func _play() -> void:
	for member: Member in members:
		# First they hear what everyone carries, or it would change right after they've got somebody.
		if phase == Phase.MISSION and member.told and (not member.mind or member.mind.operator.dead_seconds() > MOURNS_SECONDS):
			_find_someone_for(member)
		if not member.mind:
			continue
		if member.silent_seconds > GONE_SECONDS:
			_leave_the_controls(member)
		if member.is_steering:
			member.carry(stage.global_position)
	_keep_a_leader()
	if Engine.get_physics_frames() % NEWS_EVERY_TICKS == 0:
		_tell_news()


func _watch(one: Operator) -> void:
	one.fired.connect(func(_kick: Vector2) -> void:
		# What people shoot at is told where their page says so.
		if not members.any(func(member: Member) -> bool: return member.is_steering and member.mind.operator == one):
			_tell_shot(one, one.sight().origin - stage.global_position, -one.sight().basis.z))
	one.threw.connect(func(kind: StringName, from: Vector3, velocity: Vector3) -> void:
		_tell_all_but(one, [Wire.Event.THROWN, roster.people.find(one), Grenade.MODELS.keys().find(kind), stage.to_local(from), velocity]))
	if one.drone:
		one.drone.used_module.connect(func(at: Vector3) -> void: _tell_all([Wire.Event.MODULE, roster.people.find(one), stage.to_local(at)]))


func _watch_use_of(thing: Usable) -> void:
	thing.used.connect(func(by: Operator) -> void: _tell_all([Wire.Event.USED, roster.usables.find(thing), roster.people.find(by)]))


# What pages are told.

func _tell_room() -> void:
	var standings: PackedByteArray = [Standing.NOBODY, Standing.NOBODY, Standing.NOBODY, Standing.NOBODY]
	for member: Member in members:
		var has_loaded: bool = member.loaded_run == run and phase != Phase.CHOOSING
		standings[member.number] = Standing.LOADING if not has_loaded else (Standing.READY if member.is_ready else Standing.LOADED)
	for member: Member in members:
		member.say([Wire.Tell.ROOM, phase, run, members[0].number, String(plan.level), plan.way_in, plan.moment, plan.sky, plan.is_blinded, standings, minf(_leaves_in, LEAVES_AFTER_SECONDS + 1.0)])


func _tell_all(event: Array) -> void:
	for member: Member in members:
		member.tell(event)


## Whoever steers this one knows already.
func _tell_all_but(one: Operator, event: Array) -> void:
	for member: Member in members:
		if not member.is_steering or member.mind.operator != one:
			member.tell(event)


func _tell_shot(one: Operator, from: Vector3, way: Vector3) -> void:
	_tell_all_but(one, [Wire.Event.SHOT, roster.people.find(one), from, way])


func _tell_news() -> void:
	var looks: PackedByteArray = []
	for i: int in roster.people.size():
		var look: Wire.Look = Wire.Look.of(roster.people[i], stage.global_position)
		look.mind = roster.mind_of(i).state if roster.mind_of(i) else 0
		look.append_to(looks)
	var drones: PackedByteArray = []
	for mind: SquadMate in stage.squad.minds:
		Wire.Flight.append(mind.operator.drone, stage.global_position, drones)
	for sentinel: Sentinel in roster.sentinels:
		Wire.Flight.append_theirs(sentinel, roster.people.find(sentinel.follows), stage.global_position, drones)
	var state: Array = roster.state()
	state.append(stage.squad.minds.map(func(mind: SquadMate) -> Array:
			return [mind.doing(), _gear.get(mind, PackedStringArray()), mind.fire, mind.operator.pack,
					stage.to_local(mind.operator.drone.watches) if mind.operator.drone.watches != Vector3.INF else Vector3.ZERO, mind.is_resting]))
	var told: PackedByteArray = var_to_bytes(state)
	var way_out: Extraction = stage.level.extraction
	for member: Member in members:
		if member.loaded_run != run or member.silent_seconds > DEAF_SECONDS:
			member.told = []
			member.events.clear()
		elif not member.line.is_busy():
			member.say([Wire.Tell.NEWS, run, Engine.get_physics_frames(), stage.climate.hour, way_out.landing if way_out.is_open else -1.0, looks, _suspicions_of(member),
					state if told != member.told else [], member.events, drones, member.flight])
			member.told = told
			member.events.clear()


## Who goes where, for everyone who doesn't know yet.
func _tell_steps() -> void:
	var steps: Array = stage.squad.minds.map(func(mind: SquadMate) -> Array: return [mind.post != null] + Step.pack(mind.steps(), stage))
	for member: Member in members:
		var told: PackedByteArray = var_to_bytes([member.planned, steps])
		if member.loaded_run == run and told != member.told_steps and not member.line.is_busy():
			member.say([Wire.Tell.STEPS, run, member.planned, steps])
			member.told_steps = told


## How sure each guard and each of their drones is of them.
func _suspicions_of(member: Member) -> PackedByteArray:
	return PackedByteArray(roster.suspicions().map(func(sure: Dictionary) -> int:
			return roundi(sure.get(member.mind.operator, 0.0) * 255.0) if member.mind else 0))


func _seen_from_here(points: PackedVector3Array) -> PackedVector3Array:
	var seen: PackedVector3Array = []
	for point: Vector3 in points:
		seen.append(stage.to_local(point))
	return seen
