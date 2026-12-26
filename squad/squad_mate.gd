class_name SquadMate
extends Node
## Steers a squadmate: keeps up with whom it follows, holds its own place or advances from cover to cover, marks every guard
## it sees, fights when it may, helps whoever goes down, runs from a charge that's about to go off, and lines up its part of
## a sync shot.

const EVERY_TICKS: int = 8
## It stops when it's this close to its place, and sets off again when it's further away than the second.
const THERE_M: float = 0.8
## With a guard this close it keeps low and doesn't run, whatever the leader does. Unless everybody knows already, or it was
## told how to stand where it is.
const CAREFUL_M: float = 40.0
const AWAY_M: float = 1.8
## From here on it hurries, even if that means getting up from its belly.
const FAR_M: float = 9.0
## Someone this far behind who doesn't get any closer for so long turns up behind the leader, as soon as nobody would
## see that. The helicopter waits for everyone, so nobody may get stuck for good.
const LOST_M: float = 18.0
const LOST_SECONDS: float = 12.0
## In a fight it finds its own cover, but stays this close to its place.
const LEASH_M: float = 16.0
## From how far away it takes a sync shot with a pistol.
const PISTOL_M: float = 25.0
## Once it has a shotgun in its hands, somebody has to be so many times further away than that's good for, or it would keep
## changing weapons.
const STILL_CLOSE: float = 1.3
## People this close to each other are together. Whoever comes with an attacker gets marked as well, and an attack on
## someone next to it is one on itself.
const COMPANY_M: float = 15.0
## While the leader moves on, it only stops to fight this close to its place, and shoots on the way. So does somebody with a
## place of their own.
const SHORT_LEASH_M: float = 4.0
const LEADER_MOVES_M_PER_S: float = 0.8
const TURN_SPEED: float = 3.5
const TURN_SPEED_ALERT: float = 6.0
const HELPS_WITHIN_M: float = 1.2
## Nobody kneels down beside someone while a guard in sight could shoot them, too. Unless there's only so long left.
const LAST_CHANCE_SECONDS: float = 20.0
## The part each of them watches, in radians from where the squad is heading, and how far it looks to both sides of that.
## The last one looks over its shoulders on the way.
const SECTORS: Array[float] = [-1.1, 1.1, PI]
const SECTOR_WIDTHS: Array[float] = [0.5, 0.5, 1.0]
## The same where it was sent: with nothing special to look at, and with it.
const LOOKS_AROUND: float = 0.8
const LOOKS_AT: float = 0.12
## Where each of them goes when all are sent to one place: x to the right of the way there, z behind.
const AT_THE_POST: Array[Vector3] = [Vector3(2.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0), Vector3(0.0, 0.0, 2.0)]
## Finding a place takes long, so that's only done again when the leader has moved, and once in a while, because a door
## might have opened.
const NEW_PLACE_SECONDS: float = 1.0
## Someone who runs goes on for so long.
const STOPS_SECONDS: float = 0.25
## Behind cover it waits and listens before it advances, from this long to that long.
const RESTS_SECONDS: Vector2 = Vector2(1.5, 3.0)
## This close to the end of its arrow it has arrived.
const ARRIVES_M: float = 2.5
## The last step to what it's supposed to see to, at this share of its speed. If that doesn't get it there, it gives up.
const LAST_STEP: float = 0.5
const GIVES_UP_SECONDS: float = 4.0
## When it keeps shooting at a mark, its rounds go this high, past whoever ducks behind something low, and this far around.
const COVERS_AT_M: float = 1.45
const STRAYS_M: float = 0.4
## With less than this share of its health left, it uses a first aid kit once it's quiet.
const TREATS_BELOW: float = 0.7
const NO_CHARGE: String = "I have no charge left."
## It throws once it faces that way, give or take this much.
const THROWS_WITHIN: float = 0.3
## A launcher that isn't ready by then has something in front of it that the grenade would fly over.
const GETS_UP_SECONDS: float = 1.5
const WARNINGS: Dictionary[StringName, String] = {&"smoke": "Smoke out.", &"flash": "Flash out, look away!", Grenade.LAUNCHED: "Grenade out."}
## If friends are in the way, it waits and looks again, but only so many times.
const TRIES: int = 3
## Whoever has arrived looks on in the same direction, or turned like this if there's a friend.
const TURNS: Array[float] = [0.0, 1.2, -1.2, PI]
## Shooting at someone a mate already shoots at has to be worth this many metres.
const SHARED_TARGET_M: float = 15.0
## So does taking aim at somebody else, because nobody shoots well right after that.
const NEW_TARGET_M: float = 20.0

## A person steers this one, and it stays out of their way.
var is_resting: bool = false:
	set(value):
		if value == is_resting:
			return
		is_resting = value
		# To a person, what's left to do is only a suggestion. After them, the computer waits for a "Go".
		if post and not is_advancing and not is_in_place():
			plan.push_front(post)
		post = null
		is_advancing = false
		if plan:
			plan[0].waits = true
		for part: Node in [self, path, gunner]:
			part.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
		path.stop()
		gunner.target = null
		gunner.wants_fire = false
		gunner.wake_up()
		operator.exposure.follows = null
		operator.trigger = false
		operator.alert = false
		operator.aiming = false
		operator.use = false
		operator.break_off()
		covers = null
		_throws = &""
		_is_moving = false
		_is_helping = false

## What a server says it's busy with, if one does.
var told: String = ""
## Whether a person steers it. Where a server says how things are, all of them rest, so it says that, too.
var has_person: bool = false:
	get:
		return has_person if told else is_resting
## Where it was sent, and what it does there. Null while it follows.
var post: Step
## What it does after that, one step after the other.
var plan: Array[Step] = []
## Which steps it has behind it, because a plan that comes from far away may still have them.
var done: PackedInt32Array = []
## It goes from cover to cover, to the end of its arrow. Its place is always the next cover.
var is_advancing: bool = false
## Whom it follows otherwise. Itself, if it has nobody.
var follows: Operator
var fire: Squad.Fire = Squad.Fire.RETURN

## The mark it keeps shooting at, whether it sees anybody there or not.
var covers: Taggable
## What it's about to throw or launch, by the names in Grenade.MODELS, and where.
var _throws: StringName = &""
var _throws_at: Vector3
## Someone who attacks it, or somebody next to it.
var _attacker: Operator
var _is_moving: bool = false
var _seconds: float = 0.0
var _is_helping: bool = false
var _is_at_work: bool = false
var _in_vain_seconds: float = 0.0
## Whom it could see when it was told to advance. It stops for anybody else.
var _known: Array[Node] = []
var _rest_left: float = 0.0
var _tries: int = 0
var _turn: int = Turns.take(&"mates")
var _lost_seconds: float = 0.0
var _closest_m: float = INF
## Where it should be next to the one it follows, and where that one was then.
var _place: Vector3
var _place_for: Vector3 = Vector3.INF
var _place_left: float = 0.0

@onready var operator: Operator = get_parent()
@onready var who: Specialist = Specialist.named(operator.call_sign)
@onready var squad: Squad = operator.get_parent()
@onready var path: Pathfinder = $"../Pathfinder"
@onready var gunner: Gunner = $"../Gunner"
@onready var _climate: Climate = Climate.of(self)


func _ready() -> void:
	await operator.ready
	operator.bag.used.connect(func(_by: Operator) -> void:
		if post:
			post.lays = false)


## How far it can make out somebody right now. Darkness doesn't matter, because everyone in the squad wears night vision. In
## fog, good eyes hardly help.
func sees_m() -> float:
	var haze: float = 1.0 / _climate.sight() - 1.0 if _climate and not operator.sees_warmth() else 0.0
	return 1.0 / (1.0 / who.sees_m + haze / Specialist.SEES_M)


## What it takes a sync shot with, because a loud one would spoil that. Null if everything is loud.
func quiet_weapon() -> WeaponComponent:
	for weapon: WeaponComponent in operator.weapons:
		if weapon.data.is_suppressed:
			return weapon
	return null


## How close it has to be for one. With a pistol, that's a lot closer.
func shoots_m() -> float:
	var weapon: WeaponComponent = quiet_weapon()
	return 0.0 if not weapon else who.shoots_m if weapon == operator.weapons[0] else PISTOL_M


## Whether the computer can give it something to do.
func is_able() -> bool:
	return not is_resting and operator.health.state == HealthComponent.State.UP


## Does what it's told. `rank` is its number among all who are told the same, or -1 if it's only told to this one.
func obey(order: Squad.Order, at: Vector3, by: Operator, rank: int) -> void:
	match order:
		Squad.Order.MOVE:
			var way: Vector3 = (at - by.global_position) * Vector3(1.0, 0.0, 1.0)
			var step: Step = Step.new(path.nearest_to(_spread(at, by, rank)), by.stance, way.rotated(Vector3.UP, SECTORS[rank % 3]) if rank >= 0 else way)
			step.fire = fire
			carry_out([step] as Array[Step])
		Squad.Order.LOOK:
			if not post:
				_stay()
			post.looks_at = at
			post.is_aimed = true
		Squad.Order.ADVANCE:
			plan.clear()
			_stay()
			if not post.is_aimed and at.is_finite():
				post.looks_at = _spread(at, by, rank)
				post.is_aimed = true
			is_advancing = true
			covers = null
			_is_moving = false
			_rest_left = 0.0
			_tries = 0
			_known = get_tree().get_nodes_in_group(Operator.ENEMY).filter(_makes_out)
		Squad.Order.STAY:
			plan.clear()
			covers = null
			_stay()
		Squad.Order.GO when plan and plan[0].waits:
			if waits_for_go():
				plan[0].waits = false
				squad.sync.release(self)
				_go_on()
			else:
				squad.say(operator, "Not done yet." if is_in_place() else "Not in place yet.")
		Squad.Order.THROW_SMOKE, Squad.Order.THROW_FLASH, Squad.Order.LAUNCH:
			_throws = Squad.THROWS[order]
			_throws_at = at
			_in_vain_seconds = 0.0
		Squad.Order.REGROUP:
			carry_out([] as Array[Step])
			follows = by
			fire = Squad.Fire.RETURN
			_place_for = Vector3.INF
		Squad.Order.OPEN_FIRE, Squad.Order.HOLD_FIRE:
			fire = Squad.Fire.OPEN if order == Squad.Order.OPEN_FIRE else Squad.Fire.HOLD
			covers = squad.mark_at(at) if order == Squad.Order.OPEN_FIRE and at.is_finite() else null
			if covers and not post:
				_stay()
			if post:
				post.fire = fire


## Everything it has to do, from where it is or is going right now.
func steps() -> Array[Step]:
	return ([post] as Array[Step]) + plan if post else plan


## From here on it does this, one step after the other. With nothing to do, it follows.
func carry_out(steps_: Array[Step]) -> void:
	var before: Step = post
	plan = steps_.slice(0, Step.MOST)
	for step: Step in plan:
		step.find_task(get_tree())
	covers = null
	post = null
	is_advancing = false
	_go_on()
	if post and not (before and before.at.distance_to(post.at) < THERE_M):
		# Nobody can be somewhere else and also ready for a sync shot. Anything that comes later can wait.
		squad.sync.release(self)


## Sets off for its next step, unless that has to wait.
func _go_on() -> void:
	if plan and not plan[0].waits and not is_resting:
		if post:
			done.append(post.id)
		post = plan.pop_front()
		covers = null
		_is_moving = true


## The person who steers it has got to where they should go next.
func tick_off() -> void:
	done.append(plan.pop_front().id)


## Whether it has got where it was sent, if anywhere. With somebody to shoot at, that can be behind something close by.
func is_in_place() -> bool:
	return not post or not _is_moving and operator.global_position.distance_to(post.at) < (SHORT_LEASH_M if covers or gunner.target else AWAY_M)


## What it still has to see to where it was sent, or null.
func task() -> Usable:
	return post.task if post and post.task and post.task.enabled else null


func has_work() -> bool:
	return post != null and (post.lays or task() != null)


## Whether a "Go" would send it somewhere right now.
func waits_for_go() -> bool:
	return plan and plan[0].waits and is_in_place() and not has_work()


## Not everyone can go to the same place.
func _spread(at: Vector3, by: Operator, rank: int) -> Vector3:
	var way: Vector3 = (at - by.global_position) * Vector3(1.0, 0.0, 1.0)
	return at + AT_THE_POST[rank % 3].rotated(Vector3.UP, Vector3.FORWARD.signed_angle_to(way, Vector3.UP)) if rank >= 0 else at


## Right here, as low as it is.
func _stay() -> void:
	is_advancing = false
	var here: Vector3 = path.nearest_to(operator.global_position + operator.velocity * STOPS_SECONDS)
	if post:
		var way: Vector3 = post.looks_at - post.at
		post.at = here
		post.task = null
		post.lays = false
		post.fire = fire
		post.stance = maxi(post.stance, operator.stance) as Operator.Stance
		if not post.is_aimed:
			post.point(way)
	else:
		post = Step.new(here, operator.stance, Vector3.FORWARD.rotated(Vector3.UP, operator.facing()))
		post.fire = fire


func _advance(seconds: float) -> void:
	if fire != Squad.Fire.OPEN and get_tree().get_nodes_in_group(Operator.ENEMY).any(func(enemy: Operator) -> bool: return enemy not in _known and sees(enemy)):
		_stay()
		squad.say(operator, "Enemy ahead. Holding here.")
		return
	if _is_moving:
		return
	_rest_left -= seconds
	if _rest_left > 0.0:
		return
	var here: Vector3 = operator.global_position
	var goal: Vector3 = path.nearest_to(post.looks_at)
	var threat: Vector3 = gunner.target.sight().origin if gunner.target else goal + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.STAND]
	var next: Vector3 = Vector3.INF
	if here.distance_to(goal) > ARRIVES_M:
		# Nor does it cross anybody's line of fire on the way.
		next = path.next_cover_to(goal, threat, func(place_: Vector3) -> bool:
				return [0.35, 0.7, 1.0].all(func(share: float) -> bool: return squad.is_out_of_the_way(self, here.lerp(place_, share), post.looks_at)))
	if next != Vector3.INF:
		post.at = next
		_is_moving = true
		_tries = 0
		_rest_left = randf_range(RESTS_SECONDS.x, RESTS_SECONDS.y) if path.is_cover(threat, next) else 0.0
	elif here.distance_to(goal) > ARRIVES_M and _tries < TRIES:
		_tries += 1
		_rest_left = RESTS_SECONDS.x
	else:
		_arrive()


func _arrive() -> void:
	var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, operator.facing())
	_stay()
	post.is_aimed = false
	for turn: float in TURNS:
		post.point(way.rotated(Vector3.UP, turn))
		if squad.is_out_of_the_way(self, post.at, post.looks_at):
			return


## Where it should be right now.
func place() -> Vector3:
	if post:
		return post.at
	if follows.global_position != _place_for or _place_left <= 0.0:
		_place_for = follows.global_position
		_place_left = NEW_PLACE_SECONDS
		_place = squad.place_of(self)
		var charge: Charge = Charge.threatening(_place, get_tree(), true)
		if charge:
			_place = path.nearest_to(charge.ways_out(operator.global_position)[0])
	return _place


## What it's busy with, in a word or two.
func doing() -> String:
	if told:
		return told
	match operator.health.state:
		HealthComponent.State.DOWN:
			return "Down"
		HealthComponent.State.DEAD:
			return "Dead"
	var shot: SyncShotManager.Shot = squad.sync.shot_of(self)
	if _is_helping:
		return "Helping"
	if _throws or operator.throwing:
		return "Throwing"
	if shot:
		return shot.describe()
	if is_resting:
		return "Player"
	if gunner.target:
		return "Fighting"
	if gunner.strays_m > 0.0:
		return "Covering"
	if _is_at_work:
		return "At work"
	if not post:
		return "Following"
	if is_advancing:
		return "Advancing"
	if _is_moving:
		return "Moving"
	return "Waiting" if plan else "Holding"


func _physics_process(delta: float) -> void:
	_seconds += delta
	_place_left -= delta
	if Turns.is_up(_turn, EVERY_TICKS):
		_think(delta * EVERY_TICKS)


func _think(seconds: float) -> void:
	gunner.wants_fire = false
	gunner.strays_m = 0.0
	operator.use = false
	operator.break_off()
	operator.night_vision = _climate != null and _climate.daylight() < Climate.DARK
	operator.only = null
	_is_helping = false
	_is_at_work = false
	if not is_able() or operator.is_blind():
		path.stop()
		gunner.target = null
		if not is_able():
			# By the time they get back up, that place may be a bad one.
			_throws = &""
		return
	var flash: Grenade = Grenade.about_to_blind(operator)
	if flash:
		# Everybody was told to look away. Whoever is on their way goes on.
		gunner.target = null
		gunner.turn_speed = TURN_SPEED_ALERT
		gunner.gaze = operator.sight().origin + flash.global_position.direction_to(operator.global_position) * Vector3(10.0, 0.0, 10.0)
		return
	_look()
	_notice_attackers()
	for step: Step in steps():
		step.keep_up_with_task(path)
	# Nor does it follow the leader into the blast.
	var charge: Charge = Charge.threatening(operator.global_position, get_tree())
	if not charge:
		charge = Charge.threatening(place(), get_tree())
	if charge and not (path.get_clear_of(charge) and (squad.sync.shot_of(self) or _pick_target())):
		_is_moving = false
		gunner.target = null
		gunner.look_ahead(_seconds)
		return
	if _throws or operator.throwing:
		_throw(seconds)
		return
	# Only somebody who's busy there stays next to one that waits.
	charge = Charge.threatening(post.at, get_tree(), true) if post and not has_work() else null
	if charge:
		post.at = path.nearest_to(charge.ways_out(operator.global_position)[0])
	var patient: Operator = squad.patient_of(self)
	var shot: SyncShotManager.Shot = squad.sync.shot_of(self)
	if shot and not shot.spot:
		# It only says that nobody can, and goes on with what it does.
		shot = null
	if is_in_place() and not is_advancing:
		if post:
			fire = post.fire
		if not shot and not covers and not has_work():
			_go_on()
	if covers and not (is_instance_valid(covers) and covers.is_tagged and _is_worth_a_round(covers)):
		covers = null
	var enemy: Operator = _pick_target()
	if covers and not _attacker and enemy != covers.get_parent():
		# Nobody else takes its mind off that, unless they shoot at the squad.
		enemy = null
	var sentinel: Sentinel = _pick_sentinel() if not enemy and not covers else null
	_take_out_the_right_weapon(shot, enemy.global_position if enemy else covers.target() if covers else sentinel.global_position if sentinel else Vector3.INF)
	if patient and enemy and patient.health.bleed_out_left > LAST_CHANCE_SECONDS and operator.global_position.distance_to(enemy.global_position) < CAREFUL_M:
		patient = null
	# Until it shoots, it's never easier to see than the leader it follows. Whoever is sent somewhere takes a risk.
	operator.exposure.follows = null if enemy or post or follows == operator else follows.exposure
	gunner.turn_speed = TURN_SPEED_ALERT if enemy or shot or _attacker or sentinel else TURN_SPEED
	gunner.target = enemy if not patient and not shot else null
	if patient:
		_help(patient)
	elif shot:
		_line_up(shot)
	else:
		if is_advancing:
			_advance(seconds)
		if enemy and operator.global_position.distance_to(place()) < _leash():
			_fight(enemy, seconds)
		elif covers and is_in_place():
			_cover(seconds)
		elif _treats_its_wounds():
			pass
		elif has_work() and is_in_place():
			if post.lays:
				_lay()
			else:
				_see_to(task(), seconds)
		elif not _minds_the_drone(seconds):
			_keep_up()
			_dont_get_lost(seconds)
			if enemy:
				_shoot_at(enemy)
			elif sentinel:
				gunner.gaze = sentinel.global_position
				gunner.strays_m = STRAYS_M
				gunner.wants_fire = true


## Something quiet for a sync shot, the pistol for whatever is too far away for a shotgun, and otherwise the main weapon.
func _take_out_the_right_weapon(shot: SyncShotManager.Shot, at: Vector3) -> void:
	if gunner.owes_a_shot or operator.trigger and not operator.alert:
		# Or the round of a sync shot would come out of the other weapon. A burst can end at any time.
		return
	var best: WeaponComponent = operator.weapons[0]
	if shot and quiet_weapon():
		best = quiet_weapon()
	elif at.is_finite() and operator.global_position.distance_to(at) > best.data.reach_m() * (STILL_CLOSE if operator.weapon == best else 1.0):
		best = operator.weapons[-1]
	if operator.weapon != best:
		operator.trigger = false
		operator.equip(operator.weapons.find(best))


func _leash() -> float:
	return SHORT_LEASH_M if post or follows.velocity.length() > LEADER_MOVES_M_PER_S else LEASH_M


## Whom to shoot at, if it may shoot at all.
func _pick_target() -> Operator:
	if fire == Squad.Fire.HOLD or (fire == Squad.Fire.RETURN and not squad.is_under_attack()):
		return null
	var costs: Dictionary[Operator, float] = {}
	var reach: float = sees_m()
	for enemy: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		var cost: float = operator.global_position.distance_to(enemy.global_position)
		# To somebody the squad knows of, it turns round. Whoever is wanted alive only gets shot in self-defence.
		if cost > reach or not _tag_of(enemy).is_tagged or enemy != _attacker and squad.wants_alive(enemy):
			continue
		if squad.minds.any(func(mate: SquadMate) -> bool: return mate != self and mate.gunner.target == enemy):
			cost += SHARED_TARGET_M
		if enemy == gunner.target:
			cost -= NEW_TARGET_M
		costs[enemy] = cost
	# From the best one on, because looking at everybody takes long.
	while costs:
		var best: Operator = costs.find_key(costs.values().min())
		# Whoever ducks still knows whom they fight.
		if _makes_out(best) or best == gunner.target and gunner.is_hiding(path):
			return best
		costs.erase(best)
	return null


## One of their drones, if it may shoot that down: whenever it likes, or because the thing has seen somebody.
func _pick_sentinel() -> Sentinel:
	for one: Sentinel in get_tree().get_nodes_in_group(&"sentinels"):
		if one.is_known and _makes_out_there(one) and (fire == Squad.Fire.OPEN or fire == Squad.Fire.RETURN and one.follows):
			return one
	return null


## Whoever is marked already isn't news.
func _look() -> void:
	for enemy: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		if not _tag_of(enemy).is_tagged and sees(enemy):
			_mark(enemy)
	for one: Sentinel in get_tree().get_nodes_in_group(&"sentinels"):
		if not one.is_known and _makes_out_there(one):
			one.is_known = true
			squad.called.emit(operator, "one of their drones", one.global_position)


## They can hear where that comes from, so it doesn't matter which way they look.
func _makes_out_there(one: Sentinel) -> bool:
	var eye: Vector3 = operator.sight().origin
	return eye.distance_to(one.global_position) < Sentinel.BUZZ_M and operator.sees_past(eye, one.global_position)


func _mark(enemy: Operator) -> void:
	if not _tag_of(enemy).is_tagged:
		_tag_of(enemy).is_tagged = true
		squad.calls.report(operator, enemy)


## Shots tell where they come from, so it turns round. Whoever attacks it is known from then on, even behind a bush.
func _notice_attackers() -> void:
	_attacker = null
	for guard: EnemyAI in get_tree().get_nodes_in_group("guards"):
		var victim: Operator = guard.gunner.target if guard.is_fighting() else null
		if victim == operator:
			_attacker = guard.get_parent()
			squad.calls.report(operator, _attacker, true)
			for enemy: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
				if enemy.global_position.distance_to(_attacker.global_position) < COMPANY_M:
					_mark(enemy)
		elif victim and not _attacker and victim.global_position.distance_to(operator.global_position) < COMPANY_M:
			_attacker = guard.get_parent()


## Whether it sees this one right now, the way a guard would. Only the dark doesn't bother it.
func sees(enemy: Operator) -> bool:
	var eye: Transform3D = operator.sight()
	return (-eye.basis.z).angle_to(enemy.middle() - eye.origin) < DetectionComponent.CONE_ANGLE and _makes_out(enemy)


## The same, if it looked that way. A bush hides whoever nobody has marked, and from others it only takes half the distance.
func _makes_out(enemy: Operator) -> bool:
	var eye: Vector3 = operator.sight().origin
	var distance: float = eye.distance_to(enemy.middle())
	var reach: float = sees_m()
	if distance > reach or not (operator.sees_past(eye, enemy.middle()) or operator.sees_past(eye, enemy.sight().origin)):
		return false
	var left: float = 1.0 if operator.sees_warmth() else DetectionComponent.through_foliage(operator.get_world_3d().direct_space_state, eye, enemy.middle())
	return left == 1.0 or _tag_of(enemy).is_tagged and distance < reach * left


func _tag_of(enemy: Operator) -> Taggable:
	return enemy.get_node("Tag")


func _fight(enemy: Operator, seconds: float) -> void:
	_is_moving = false
	_take_cover_from(enemy.sight().origin, seconds)
	_shoot_at(enemy)


## Whoever was told to lie down stays down, and is harder to hit there.
func _take_cover_from(threat: Vector3, seconds: float) -> void:
	if post and post.stance == Operator.Stance.PRONE and operator.stance == Operator.Stance.PRONE:
		path.stop()
		operator.aiming = true
	else:
		gunner.fight_from_cover(path, threat, seconds, true, _leash())


## Turns that way first. For a launcher, it also points its weapon up as far as that takes, and gets up if it has to.
func _throw(seconds: float) -> void:
	path.stop()
	operator.aiming = false
	gunner.target = null
	gunner.turn_speed = TURN_SPEED_ALERT
	gunner.gaze = _throws_at + Vector3.UP
	var way: Vector3 = _throws_at - operator.global_position
	var is_launched: bool = _throws == Grenade.LAUNCHED
	if is_launched:
		operator.equip(0)
		operator.aiming = true
		var arc: Vector3 = operator.way_for(_throws, _throws_at)
		if arc.is_finite():
			gunner.gaze = operator.sight().origin + arc.rotated(arc.cross(Vector3.UP).normalized(), -Grenade.LAUNCHER_ANGLE)
		if _in_vain_seconds > GETS_UP_SECONDS:
			operator.take_stance(Operator.Stance.STAND)
	_in_vain_seconds += seconds if operator.weapon.reload_left <= 0.0 else 0.0
	var is_ready: bool = absf(angle_difference(operator.facing(), atan2(-way.x, -way.z))) < THROWS_WITHIN and (not is_launched or operator.raised >= 1.0)
	if _throws and (is_ready or _in_vain_seconds > GIVES_UP_SECONDS):
		var works: bool = is_ready and (operator.launch_at(_throws_at) if is_launched else operator.throw_at(_throws, _throws_at))
		squad.say(operator, WARNINGS[_throws] if works else "Something's in the way.")
		_throws = &""


## Even while it runs.
func _shoot_at(enemy: Operator) -> void:
	gunner.gaze = gunner.best_spot(enemy)
	gunner.wants_fire = sees(enemy)


func _is_worth_a_round(mark: Taggable) -> bool:
	return not mark.get_parent() is Operator or (mark.get_parent() as Operator).health.state == HealthComponent.State.UP


## Keeps heads down over there, from behind something if there is anything.
func _cover(seconds: float) -> void:
	var at: Vector3 = covers.target()
	if covers.get_parent() is Operator:
		at = (covers.get_parent() as Operator).global_position + Vector3.UP * COVERS_AT_M
	elif covers.get_parent() is Device:
		at = (covers.get_parent() as Device).global_position + Vector3.UP * (covers.get_parent() as Device).health.middle_m
	_take_cover_from(at, seconds)
	var eye: Vector3 = operator.sight().origin
	var gets_there: bool = operator.is_clear(eye, at.move_toward(eye, Bullet.NEAR_M - STRAYS_M))
	gunner.gaze = at
	gunner.strays_m = STRAYS_M
	gunner.wants_fire = path.is_there() and gets_there
	_in_vain_seconds = _in_vain_seconds + seconds if path.is_there() and not gets_there and operator.stance != Operator.Stance.CROUCH else 0.0
	if _in_vain_seconds > GIVES_UP_SECONDS:
		_in_vain_seconds = 0.0
		covers = null
		squad.say(operator, "No line of fire from here.")


func _help(patient: Operator) -> void:
	_is_moving = false
	_is_helping = true
	operator.aiming = false
	var there: Vector3 = patient.body.first_aid.global_position
	gunner.gaze = there
	if operator.global_position.distance_to(there) > HELPS_WITHIN_M:
		operator.take_stance(Operator.Stance.STAND)
		path.go(path.nearest_to(there), 1.0, operator.global_position.distance_to(there) > 4.0)
	else:
		path.stop()
		operator.take_stance(Operator.Stance.CROUCH)
		operator.use = true


## With a kit of its own, once nobody shoots at them any more.
func _treats_its_wounds() -> bool:
	if operator.pack.get(&"first_aid", 0) == 0 or operator.health.health >= operator.health.maximum * TREATS_BELOW or squad.is_under_attack():
		return false
	_is_moving = false
	_is_helping = true
	path.stop()
	operator.aiming = false
	operator.treats = true
	return true


## A drone that was sent somewhere needs a new battery now and then, and may be waiting for that at the door. If it's somewhere
## that nobody gets to, such as on a roof, it stays there.
func _minds_the_drone(seconds: float) -> bool:
	var drone: Drone = operator.drone
	var is_empty: bool = drone.state == Drone.State.PACKED and drone.charge < Drone.LOWEST_BATTERY_TO_START
	if drone.watches == Vector3.INF or not (is_empty or drone.state == Drone.State.WAITS) or squad.is_under_attack():
		return false
	_is_at_work = true
	_is_moving = false
	operator.aiming = false
	if is_empty:
		path.stop()
		operator.changes_battery = true
	else:
		_in_vain_seconds = _in_vain_seconds + seconds if path.is_there() else 0.0
		if _in_vain_seconds > GIVES_UP_SECONDS:
			_in_vain_seconds = 0.0
			drone.watches = Vector3.INF
			squad.say(operator, "I can't get to my drone.")
			return false
		operator.take_stance(Operator.Stance.STAND)
		path.go(path.nearest_to(drone.global_position))
		gunner.look_ahead(_seconds)
	return true


func _lay() -> void:
	path.stop()
	operator.aiming = false
	operator.take_stance(Operator.Stance.CROUCH)
	gunner.look_at(post.looks_at, _seconds, 0.0)
	_is_at_work = operator.charges > 0
	operator.lays = _is_at_work
	if not _is_at_work:
		post.lays = false
		squad.say(operator, NO_CHARGE)


## Kneels down in front of it and gets it done.
func _see_to(thing: Usable, seconds: float) -> void:
	if not thing.is_for(operator):
		post.task = null
		squad.say(operator, NO_CHARGE)
		return
	path.stop()
	operator.aiming = false
	operator.take_stance(Operator.Stance.CROUCH)
	operator.only = thing
	gunner.gaze = thing.nearest_to(operator.middle())
	_is_at_work = operator.usable() == thing
	operator.use = _is_at_work
	_in_vain_seconds = 0.0 if _is_at_work else _in_vain_seconds + seconds
	if _in_vain_seconds > GIVES_UP_SECONDS:
		_in_vain_seconds = 0.0
		post.task = null
		squad.say(operator, "I can't get to it.")
	elif not _is_at_work:
		operator.move = ((gunner.gaze - operator.global_position) * Vector3(1.0, 0.0, 1.0)).normalized() * LAST_STEP


func _line_up(shot: SyncShotManager.Shot) -> void:
	_is_moving = false
	var away: float = operator.global_position.distance_to(shot.spot.at)
	operator.take_stance(Operator.Stance.CROUCH if shot.spot.stance == Operator.Stance.PRONE and away > SHORT_LEASH_M else shot.spot.stance)
	if shot.state == SyncShotManager.State.MOVING and away > THERE_M:
		path.go(shot.spot.at)
	else:
		path.stop()
	operator.aiming = path.is_there()
	gunner.aim_true(shot.target)


func _is_guard_near() -> bool:
	for guard: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		if guard.global_position.distance_to(operator.global_position) < CAREFUL_M:
			return true
	return false


func _dont_get_lost(seconds: float) -> void:
	var away: float = operator.global_position.distance_to(place())
	if away < LOST_M or away < _closest_m - 1.0 or post:
		_lost_seconds = 0.0
		_closest_m = away
		return
	_lost_seconds += seconds
	if _lost_seconds > LOST_SECONDS and not _is_in_view(operator.global_position) and not _is_in_view(place()):
		operator.global_position = path.nearest_to(place())


## Whether any person is looking there.
func _is_in_view(at: Vector3) -> bool:
	var chest: Vector3 = at + Vector3.UP * 1.2
	return squad.people().any(func(one: SquadMate) -> bool:
			var sight: Transform3D = one.operator.sight()
			return sight.origin.direction_to(chest).dot(-sight.basis.z) > 0.4 and one.operator.is_clear(sight.origin, chest))


func _keep_up() -> void:
	operator.aiming = false
	var away: float = operator.global_position.distance_to(place())
	_is_moving = away > (THERE_M if _is_moving else AWAY_M)
	var speed: Step.Speed = post.speed if post and _is_moving else Step.Speed.CAREFUL
	var is_loud: bool = fire == Squad.Fire.OPEN or squad.is_under_attack()
	var stance: Operator.Stance = post.stance if post else follows.stance
	if not post and follows.health.state != HealthComponent.State.UP:
		stance = Operator.Stance.STAND if is_loud and _is_moving else Operator.Stance.CROUCH
	# In its own place it does as it was told, and on the way there it takes care.
	var takes_care: bool = _is_moving or not post
	if stance == Operator.Stance.PRONE and away > FAR_M or stance == Operator.Stance.STAND and takes_care and not is_loud and _is_guard_near():
		stance = Operator.Stance.CROUCH
	if is_advancing and (stance == Operator.Stance.PRONE or not _is_moving):
		stance = Operator.Stance.CROUCH
	if speed == Step.Speed.SNEAK:
		stance = maxi(stance, Operator.Stance.CROUCH) as Operator.Stance
	elif speed == Step.Speed.RUN:
		stance = Operator.Stance.STAND
	operator.take_stance(stance)
	if _is_moving:
		var hurries: bool = not post and follows.is_sprinting or speed == Step.Speed.RUN or away > (LEASH_M if gunner.target else FAR_M)
		path.go(place(), 1.0 if away > AWAY_M else 0.6, hurries and stance == Operator.Stance.STAND and not is_advancing)
	else:
		path.stop()
	var rank: int = squad.rank_of(self)
	if _attacker:
		gunner.gaze = _attacker.middle()
	elif _is_moving and not is_advancing and (operator.sprint or post or rank < 0):
		gunner.look_ahead(_seconds)
	elif post:
		gunner.look_at(post.looks_at, _seconds, LOOKS_AT if post.is_aimed and not is_advancing else LOOKS_AROUND)
	else:
		gunner.look_around(squad.heading_of(follows) + (SECTORS[rank] if rank >= 0 else 0.0), _seconds, SECTOR_WIDTHS[rank])
