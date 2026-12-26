class_name Operator
extends CharacterBody3D
## One soldier. It never reads the keyboard: a player, the AI or the network steers it by setting its
## orders, and it does what a body can do with them.

## Whatever is in its hands did this. See WeaponComponent.
signal fired(kick: Vector2)
signal hit(what: Object, at: Vector3)
## One of these has left its hand, from there and this fast.
signal threw(kind: StringName, from: Vector3, velocity: Vector3)

enum Stance { STAND, CROUCH, PRONE }

## The two sides. Each is also the name of the group that everyone on it is in.
const SQUAD: StringName = &"squad"
const ENEMY: StringName = &"enemy"
const LAYERS: Dictionary[StringName, int] = {SQUAD: 0b10, ENEMY: 0b100}
## Loaded late, because the drone's script needs this one first.
const DRONE: String = "res://player/drone.tscn"

const RADIUS: float = 0.3
const HEIGHT: Dictionary[Stance, float] = {Stance.STAND: 1.8, Stance.CROUCH: 1.4, Stance.PRONE: 0.62}
const EYE_HEIGHT: Dictionary[Stance, float] = {Stance.STAND: 1.63, Stance.CROUCH: 1.2, Stance.PRONE: 0.45}
## How far the eye sits to the right and in front of the middle of the body. With its nose against a wall,
## that leaves just enough room for the camera.
const EYE_RIGHT: float = 0.06
const EYE_FORWARD: float = 0.13
## Room the collider keeps above the eye.
const ABOVE_EYE: float = 0.17
## Bowing the head to look straight down lowers the eye by this much.
const NOD_M: float = 0.15
## Lying down, looking up takes the elbows and looking down puts the chin on the ground. The eye moves by this
## much per unit of slope, for slopes up to this one.
const PROP_UP_M: float = 0.17
const PROP_UP_SLOPE: float = 0.5
## Where the eye is in a full lean, sideways and forward from the middle of the body, and how much lower.
const LEAN_M: float = 0.36
const LEAN_FORWARD: float = 0.11
const LEAN_DROP_M: float = 0.15
## How far that tilts the view.
const LEAN_ROLL: float = deg_to_rad(10.0)
## In full leans per second.
const LEAN_SPEED: float = 4.0
## The room its head needs to lean into.
const HEAD_RADIUS: float = 0.17
## In metres per second, for the eye. It sets how long changing stance takes.
const STANCE_SPEED: float = 2.0

const SPEED: Dictionary[Stance, float] = {Stance.STAND: 3.8, Stance.CROUCH: 1.6, Stance.PRONE: 0.7}
const SPRINT_SPEED: float = 6.0
const AIMING_SPEED: float = 1.8
const ACCELERATION: float = 20.0

## The weapon stays up this long after the last shot or the last look down the sights.
const LOWER_AFTER_SECONDS: float = 1.5
const REACH_M: float = 1.8
const LAYS_SECONDS: float = 2.0
const TREATS_SECONDS: float = 3.0
const GET_UP_SECONDS: float = 1.5
## A throw takes so long, and this far into it, it leaves the hand. Where that is, seen from the eye.
const THROW_SECONDS: float = 1.0
const LETS_GO_SECONDS: float = 0.5
const HAND: Vector3 = Vector3(0.25, 0.1, -0.3)
## The next grenade is in the launcher after so long, and guards hear one leave it from this far.
const LAUNCHER_LOADS_SECONDS: float = 2.0
const LAUNCHER_CARRIES_M: float = 60.0
## In degrees.
const LAUNCHER_KICK: float = 2.5
## Whoever a flash has blinded sees nothing for so long, and can't shoot.
const BLIND_SECONDS: float = 4.0
## Someone far away may see their bar fill up a moment before this computer would, and let go of the key.
const LET_GO_EARLY_SECONDS: float = 0.2
## The dead are left alone after this long, once they've stopped falling.
const REST_AFTER_SECONDS: float = 3.0
const WORLD: int = 1
## How far its steps carry, in metres, and how long they are. Crouched or lying down it makes no sound.
const SPRINT_CARRIES_M: float = 18.0
const JOG_CARRIES_M: float = 7.0
const STRIDE_M: float = 1.4
const CRAWL_STRIDE_M: float = 0.6
## What a player hears of it: how loud, and from how close it's loudest.
const STEP_DECIBELS: Dictionary[Stance, float] = {Stance.STAND: -7.0, Stance.CROUCH: -19.0, Stance.PRONE: -15.0}
const SPRINT_DECIBELS: float = -2.0
const STEPS_LOUD_M: float = 2.5
const VOICE_LOUD_M: float = 7.0
## The highest step it climbs without jumping: stairs, kerbs, rubble. A little more than navigation plans for.
const STEP_M: float = 0.27
## From the middle of someone lying down to their feet.
const LEGS_M: float = 1.2
## Standing still, it only feels for the ground once in so many ticks.
const STANDS_FOR_TICKS: int = 4

@export var side: StringName = SQUAD
## What the others call it over the radio.
@export var call_sign: String = ""
## What it looks like. Neighbours with the same list look different from each other. Without one it's the squad's
## own figure.
@export var looks: Array[PackedScene] = []
## What it carries at first. The first one is in its hands.
@export var loadout: Array[WeaponData] = []

# Orders. Each holds until someone changes it.
var move: Vector3 = Vector3.ZERO  ## Which way to go, in the world. Length 1 is full speed.
var aim_at: Vector3 = Vector3.FORWARD * 100.0  ## The point in the world to look at and shoot at.
var sprint: bool = false
var aiming: bool = false
var alert: bool = false  ## Keep the weapon up. Unlike aiming, that doesn't slow anyone down.
var trigger: bool = false
var talk: bool = false:  ## Speak into the radio, which takes a hand.
	set(value):
		if value and not talk:
			Sounds.play(self, &"guard_radio", global_position + Vector3.UP * 1.6, 0.0, EnemyAI.VOICE_LOUD_M)
		talk = value
var use: bool = false  ## Do what can be done right here, such as helping a teammate up.
var only: Usable  ## If there is one, this is what it uses, whatever else is closer.
var changes_battery: bool = false  ## Kneel down and put a spare battery into the drone. A hit ends that.
var lays: bool = false  ## Kneel down and lay a charge from the pack on the ground. A hit ends that, too.
var treats: bool = false  ## Kneel down and use a first aid kit from the pack. The same goes for that.
## What it's throwing right now, if anything. `throw_at` sets that, and here it only shows.
var throwing: StringName = &"":
	set(value):
		if value == throwing:
			return
		throwing = value
		_throw_seconds = 0.0
		body.take_in_hand(value)
		if value:
			Sounds.play(self, &"grenade_pin", global_position, 0.0, STEPS_LOUD_M)
## Wears goggles that see in the dark, and with them the beam of a laser.
var night_vision: bool = false
## Has its finger on the trigger of the launcher under its weapon.
var uses_launcher: bool = false
var lean: float = 0.0  ## From -1, all the way left, to 1, all the way right.
## Where it is, for someone who takes their steps on another computer. INF for everybody else.
var carried_to: Vector3 = Vector3.INF

var stance: Stance = Stance.STAND
var is_sprinting: bool = false
## How far it leans by now, from -1 to 1. Walls can keep it from going all the way.
var leaned: float = 0.0
## 0 with the weapon carried low, 1 with it at the eye and ready to fire.
var raised: float = 0.0
## How much longer it sees nothing.
var blind_left: float = 0.0
## What it's busy with, and for how long.
var using: Usable
var used_seconds: float = 0.0
var weapon: WeaponComponent
var weapons: Array[WeaponComponent] = []
## Nobody but the squad has one.
var drone: Drone
## What there is to use up in the pack, by the names in Stock.THINGS. The drone has its batteries.
var pack: Dictionary[StringName, int] = {}
var charges: int:
	get:
		return pack.get(&"charge", 0)
	set(value):
		pack[&"charge"] = value
## How long until the next grenade is in the launcher.
var launcher_loads_left: float = 0.0
## What it's busy with while it lays a charge, or treats its wounds.
var bag: Usable
var kit: Usable

## The share of the usual speed that's left with everything they carry. 0 is for those where only the weapon in hand counts.
var _pace: float = 0.0
var _eye_height: float = EYE_HEIGHT[Stance.STAND]
## Where it and its eye were one physics tick ago.
var _was_at: Vector3
var _eye_was_at: Vector3
var _keep_up_left: float = 0.0
var _barrel_has_room: bool = true
var _busy_left: float = 0.0
var _rest_left: float = REST_AFTER_SECONDS
var _strode_m: float = 0.0
var _throw_seconds: float = 0.0
## Where to. INF for somebody who throws on another computer.
var _throws_at: Vector3 = Vector3.INF
## Pulled the trigger while the weapon was still coming up.
var _shot_owed: bool = false
var _turn: int = Turns.take(&"standing")

@onready var health: HealthComponent = $HealthComponent
@onready var exposure: ExposureComponent = $ExposureComponent
@onready var body: Body = $Body
@onready var _eye: Marker3D = $Eye
@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _capsule: CapsuleShape3D = _collision.shape


func _ready() -> void:
	add_to_group(side)
	collision_layer = LAYERS[side]
	# From here on only the eye and the legs turn, so a placed operator hands its direction over to them.
	aim_at = global_position - global_basis.z * 100.0
	global_rotation = Vector3.ZERO
	_was_at = global_position
	_eye_was_at = _eye.global_position
	health.hurt.connect(_on_hurt)
	health.went_down.connect(_on_went_down)
	health.got_up.connect(_on_got_up)
	health.died.connect(_on_died)
	if looks:
		body.wear(looks[get_index() % looks.size()])
	body.first_aid.side = side
	body.first_aid.used.connect(func(_by: Operator) -> void: health.get_up())
	for hitbox: Hitbox in body.hitboxes():
		hitbox.health = health
	if loadout:
		rearm(loadout)
	if side == SQUAD:
		var wears: String = Specialist.named(call_sign).wears
		if wears:
			body.put_on(load(wears))
		drone = (load(DRONE) as PackedScene).instantiate()
		add_child(drone)
		bag = _add_own("lay a charge", LAYS_SECONDS)
		kit = _add_own("treat your wounds", TREATS_SECONDS)
		kit.used.connect(func(_by: Operator) -> void:
			Sounds.play(self, &"reload_in", global_position)
			if not health.is_told:
				pack[&"first_aid"] -= 1
				health.heal())


## Something that nobody else comes across.
func _add_own(action: String, seconds: float) -> Usable:
	var thing: Usable = Usable.new()
	thing.action = action
	thing.seconds = seconds
	thing.enabled = false
	add_child(thing)
	return thing


## Appears somewhere else, looking at a point.
func put_at(at: Vector3, look_at_point: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	aim_at = look_at_point
	_place_eye()
	_was_at = at
	_eye_was_at = _eye.global_position


## The same, but with the stance and the weapon already the way they would be after a while.
func settle(wanted: Stance, at: Vector3, look_at_point: Vector3, up: float) -> void:
	stance = wanted
	_eye_height = EYE_HEIGHT[wanted]
	raised = up
	put_at(at, look_at_point)
	body.settle()


## Packs all of this, and leaves what it had.
func carry(what: Loadout) -> void:
	rearm(what.weapons())
	_pace = what.pace(Specialist.named(call_sign))
	pack = what.pack.duplicate()
	if weapon.data.grenades > 0:
		pack[Grenade.LAUNCHED] = weapon.data.grenades
	health.has_heavy_vest = what.number_of(&"vest") > 0
	body.wear_heavy_vest(health.has_heavy_vest)
	drone.unpack(what)


## Swaps its weapons for these.
func rearm(with: Array[WeaponData]) -> void:
	loadout = with
	_pace = 0.0
	var old: Array[WeaponComponent] = weapons.duplicate()
	weapons.clear()
	weapon = null
	for data: WeaponData in loadout:
		var one: WeaponComponent = WeaponComponent.new()
		one.data = data
		one.own.assign(body.hitboxes().map(func(hitbox: Hitbox) -> RID: return hitbox.get_rid()))
		one.fired.connect(fired.emit)
		one.hit.connect(hit.emit)
		add_child(one)
		weapons.append(one)
	weapon = weapons[0]
	_take_in_hand()
	for one: WeaponComponent in old:
		remove_child(one)
		one.queue_free()


## Changes stance, unless there's no room for it. Returns whether it did.
func take_stance(wanted: Stance) -> bool:
	if not _can_act() or (HEIGHT[wanted] > HEIGHT[stance] and not _has_room(HEIGHT[wanted])):
		return false
	stance = wanted
	return true


func reload() -> void:
	if _can_act() and not throwing:
		weapon.reload()


func equip(index: int) -> void:
	if weapon == weapons[index] or not _can_act() or throwing:
		return
	weapon.cancel_reload()
	Sounds.play(self, &"weapon_swap", global_position, -8.0, STEPS_LOUD_M)
	weapon = weapons[index]
	_take_in_hand()


## Changes between its weapon and the launcher under it, if there is one.
func switch_launcher() -> void:
	if not _can_act() or throwing or weapon.data.grenades == 0:
		return
	weapon.cancel_reload()
	uses_launcher = not uses_launcher
	Sounds.play(self, &"weapon_swap", global_position, -12.0, STEPS_LOUD_M)


func _take_in_hand() -> void:
	uses_launcher = false
	for one: WeaponComponent in weapons:
		one.visible = one == weapon
	raised = 0.0
	body.hold(weapon)


## Throws one of these from the pack, and it comes down right there. Returns whether that's possible.
func throw_at(kind: StringName, at: Vector3) -> bool:
	if throwing or uses_whole_body() or pack.get(kind, 0) == 0 or global_position.distance_to(at) > Grenade.REACH_M:
		return false
	throwing = kind
	_throws_at = at
	return true


## Fires the launcher under its first weapon, so that it comes down right there. Returns whether that's possible.
func launch_at(at: Vector3) -> bool:
	var way: Vector3 = way_for(Grenade.LAUNCHED, at)
	if weapon != weapons[0] or not _can_shoot() or launcher_loads_left > 0.0 or pack.get(Grenade.LAUNCHED, 0) == 0 or not way.is_finite():
		return false
	_launch(way)
	return true


func _launch(velocity_: Vector3) -> void:
	launcher_loads_left = LAUNCHER_LOADS_SECONDS
	let_go(Grenade.LAUNCHED, weapon.muzzle_at(sight()), velocity_)


## How fast one of these has to leave the hand or the launcher to come down there, or INF if something's in the way.
func way_for(kind: StringName, at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if kind == Grenade.LAUNCHED:
		return Grenade.launched_to(weapon.muzzle_at(sight()), at, weapon.own, space)
	return Grenade.way_to(hand(), at) if Grenade.gets_there(hand(), at, space) else Vector3.INF


## Where it lets go of what it throws.
func hand() -> Vector3:
	var eye: Transform3D = sight()
	var there: Vector3 = eye * HAND
	return there if is_clear(eye.origin, there) else eye.origin


## It has left the hand or the launcher, and everybody hears of that.
func let_go(kind: StringName, from: Vector3, velocity_: Vector3) -> void:
	if not health.is_told:
		pack[kind] -= 1
	if kind == Grenade.LAUNCHED:
		SignalBus.sound_made.emit(from, LAUNCHER_CARRIES_M, self)
	Grenade.fly(kind, from, velocity_, self)
	threw.emit(kind, from, velocity_)


## The eye, looking along the sights at the point ordered. For drawing, ask for the one `shown` on screen.
func sight(shown: bool = false) -> Transform3D:
	var eye: Vector3 = _eye.global_position
	if shown:
		eye = _eye_was_at.lerp(eye, Engine.get_physics_interpolation_fraction())
	return Transform3D(Basis.looking_at(aim_at - eye) * Basis(Vector3.BACK, -LEAN_ROLL * leaned), eye)


## Where it's shown on screen: on its way between the last two physics ticks, so it moves smoothly however
## many frames there are.
##
## Godot can do this for every node, but it hands the arm IK positions from the frame before, and hands
## would trail behind a moving weapon.
func shown_at() -> Vector3:
	return _was_at.lerp(global_position, Engine.get_physics_interpolation_fraction())


## The middle of its collider. Unlike its arms and legs, that never ends up inside a wall.
func middle() -> Vector3:
	return _collision.global_position


## Whether it's looking down the sights, rather than wanting to.
func is_at_the_sights() -> bool:
	return aiming and _can_shoot()


func is_blind() -> bool:
	return blind_left > 0.0


## How long it has been dead. That stops at REST_AFTER_SECONDS.
func dead_seconds() -> float:
	return REST_AFTER_SECONDS - _rest_left


func is_getting_up() -> bool:
	return _busy_left > 0.0


## Whether there's ground under its feet.
func is_standing_on_something() -> bool:
	return is_on_floor() or carried_to != Vector3.INF


## Whether it's falling, getting up or busy with something, which takes more than its arms.
func uses_whole_body() -> bool:
	return not _can_act() or used_seconds > 0.0 or talk


## Which way it looks, as an angle around the vertical.
func facing() -> float:
	return _eye.rotation.y


## The nearest thing it could use from where it is, or null.
func usable() -> Usable:
	var thing: Usable = in_reach()
	return thing if thing and thing.is_for(self) else null


## The same, but if there's nothing else, it can be something that takes what it doesn't have.
func in_reach() -> Usable:
	var nearest: Usable = null
	var closest: float = INF
	for thing: Usable in get_tree().get_nodes_in_group("usables"):
		var distance: float = global_position.distance_to(thing.nearest_to(global_position))
		if not thing.enabled or thing.side != side or distance >= REACH_M or only and thing != only:
			continue
		if not thing.is_for(self):
			distance += REACH_M if thing.takes else INF
		if distance < closest and thing.is_free_from(middle()):
			nearest = thing
			closest = distance
	return nearest


func _physics_process(delta: float) -> void:
	if health.state == HealthComponent.State.DEAD:
		_rest_left -= delta
		if _rest_left <= 0.0:
			process_mode = Node.PROCESS_MODE_DISABLED
			if drone:
				# That one still has to find its way to somebody else.
				drone.process_mode = Node.PROCESS_MODE_PAUSABLE
			return
	_was_at = global_position
	_eye_was_at = _eye.global_position
	_busy_left -= delta
	blind_left -= delta
	health.is_treated = body.first_aid.user != null
	_change_height(delta)
	_lean(delta)
	_place_eye()
	_tuck_in_legs()
	_use(delta)
	_throw(delta)
	_walk(delta)
	_use_weapon(delta)


func _can_act() -> bool:
	return health.state == HealthComponent.State.UP and _busy_left <= 0.0


func _can_shoot() -> bool:
	return _can_act() and not is_blind() and not is_sprinting and used_seconds == 0.0 and not talk and not throwing and weapon.reload_left <= 0.0 and _barrel_has_room


func _change_height(delta: float) -> void:
	var lowest: Stance = stance if health.state == HealthComponent.State.UP else Stance.PRONE
	_eye_height = move_toward(_eye_height, EYE_HEIGHT[lowest], STANCE_SPEED * delta)
	# On the way down the collider waits for the head, or the head would go into a low ceiling.
	_capsule.height = maxf(HEIGHT[lowest], _eye_height + ABOVE_EYE)
	_collision.position.y = _capsule.height / 2.0


func _lean(delta: float) -> void:
	var may: bool = not uses_whole_body() and stance != Stance.PRONE and not is_sprinting
	leaned = move_toward(leaned, lean if may else 0.0, LEAN_SPEED * delta)
	if leaned != 0.0:
		leaned = signf(leaned) * minf(absf(leaned), _room_to_lean(signf(leaned)))
	# Hands that hold a weapon around a corner count as part of it, and so do hands that end up inside a wall.
	body.spare_arms(absf(leaned) > 0.5 or not _barrel_has_room)


## How far its head gets toward a full lean to that side before it touches a wall, from 0 to 1.
func _room_to_lean(side: float) -> float:
	var head: SphereShape3D = SphereShape3D.new()
	head.radius = HEAD_RADIUS
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = head
	query.transform.origin = global_position + Vector3.UP * _eye_height
	query.motion = _eye.basis * Vector3(LEAN_M * side, -LEAN_DROP_M, -LEAN_FORWARD)
	query.collision_mask = WORLD
	return get_world_3d().direct_space_state.cast_motion(query)[0]


func _place_eye() -> void:
	if _can_act():
		var to_aim: Vector3 = aim_at - global_position
		_eye.rotation.y = atan2(-to_aim.x, -to_aim.z)
	var lying: float = clampf(inverse_lerp(EYE_HEIGHT[Stance.CROUCH], EYE_HEIGHT[Stance.PRONE], _eye_height), 0.0, 1.0)
	var slope: float = _eye.global_position.direction_to(aim_at).y
	var rise: float = lerpf(minf(slope, 0.0) * NOD_M, clampf(slope, -PROP_UP_SLOPE, PROP_UP_SLOPE) * PROP_UP_M, lying)
	var out: float = absf(leaned)
	_eye.position = _eye.basis * Vector3(
			EYE_RIGHT * (1.0 - out) + LEAN_M * leaned, _eye_height + rise - LEAN_DROP_M * out,
			-lerpf(EYE_FORWARD, LEAN_FORWARD, out))


## Lying down, its legs can end up inside a wall or behind it. Nobody gets to shoot them there.
func _tuck_in_legs() -> void:
	var lies: bool = _eye_height < EYE_HEIGHT[Stance.CROUCH]
	body.spare_legs(lies and not is_clear(middle(), middle() + body.global_basis.z * LEGS_M))


## Whether no wall is in between.
func is_clear(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD)).is_empty()


## Whether it can look from there to there. Smoke stops nothing but light.
func sees_past(from: Vector3, to: Vector3) -> bool:
	return not is_blind() and (is_clear(from, to) if sees_warmth() else is_lit_from(from, to))


## Whether it has a thermal sight at its eye. Neither leaves nor haze nor smoke hide anybody from that.
func sees_warmth() -> bool:
	return raised >= 1.0 and weapon.data.is_thermal


## Whether nothing that light can't get through is in between.
func is_lit_from(from: Vector3, to: Vector3) -> bool:
	return is_clear(from, to) and not SmokeCloud.hides(from, to)


func _has_room(height: float) -> bool:
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = RADIUS - 0.02
	shape.height = height - 0.04
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = global_position + Vector3.UP * height / 2.0
	query.collision_mask = WORLD
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Ends whatever it has knelt down for by itself.
func break_off() -> void:
	changes_battery = false
	lays = false
	treats = false


func _use(delta: float) -> void:
	var thing: Usable = usable() if use and _can_act() else null
	if changes_battery and _can_act() and drone.takes_battery():
		thing = drone.hatch
	elif lays and _can_act() and charges > 0 and is_standing_on_something():
		thing = bag
	elif treats and _can_act() and pack.get(&"first_aid", 0) > 0 and health.is_hurt():
		thing = kit
	if thing and not thing.enabled and stance == Stance.STAND:
		take_stance(Stance.CROUCH)
	used_seconds = used_seconds + delta if thing and thing == using else 0.0
	if using and using.user == self:
		using.user = null
	using = thing
	if thing:
		thing.user = self
		if health.is_told:
			# Whether it worked is up to the server.
			used_seconds = minf(used_seconds, thing.seconds)
		elif used_seconds >= thing.seconds - (LET_GO_EARLY_SECONDS if carried_to != Vector3.INF else 0.0):
			used_seconds = 0.0
			thing.used.emit(self)


func _throw(delta: float) -> void:
	if not throwing:
		return
	if health.state != HealthComponent.State.UP:
		throwing = &""
		return
	var had_it: bool = _throw_seconds < LETS_GO_SECONDS
	_throw_seconds += delta
	if had_it and _throw_seconds >= LETS_GO_SECONDS:
		body.take_in_hand(&"")
		if _throws_at != Vector3.INF:
			let_go(throwing, hand(), Grenade.way_to(hand(), _throws_at))
	if _throw_seconds >= THROW_SECONDS and _throws_at != Vector3.INF:
		_throws_at = Vector3.INF
		throwing = &""


func _walk(delta: float) -> void:
	if carried_to != Vector3.INF:
		_be_carried(delta)
		return
	var able: bool = _can_act() and used_seconds == 0.0
	var wanted: Vector3 = Vector3(move.x, 0.0, move.z).limit_length() if able else Vector3.ZERO
	var hurry: bool = sprint and wanted and not aiming and not trigger and not throwing and weapon.reload_left <= 0.0
	is_sprinting = hurry and take_stance(Stance.STAND)
	var pace: float = (SPRINT_SPEED if is_sprinting else SPEED[stance]) * (_pace if _pace else weapon.data.pace())
	if aiming or leaned != 0.0:
		pace = minf(pace, AIMING_SPEED)
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z).move_toward(wanted * pace, ACCELERATION * delta)
	if flat or not is_on_floor() or Turns.is_up(_turn, STANDS_FOR_TICKS):
		velocity = flat + Vector3.UP * (velocity.y + get_gravity().y * delta)
		if wanted and is_on_floor() and is_on_wall():
			_step_up(wanted.normalized())
		move_and_slide()
	else:
		velocity = Vector3.ZERO
	_make_noise(flat.length(), delta)


func _be_carried(delta: float) -> void:
	velocity = (carried_to - global_position) / delta if carried_to.distance_to(global_position) < Puppet.JUMP_M else Vector3.ZERO
	global_position = carried_to
	is_sprinting = sprint
	_make_noise(Vector2(velocity.x, velocity.z).length(), delta)


func _make_noise(speed: float, delta: float) -> void:
	_strode_m += speed * delta
	if _strode_m < (CRAWL_STRIDE_M if stance == Stance.PRONE else STRIDE_M) or not is_standing_on_something():
		return
	_strode_m = 0.0
	Sounds.play(self, _step(), global_position, SPRINT_DECIBELS if is_sprinting else STEP_DECIBELS[stance], STEPS_LOUD_M)
	if stance == Stance.STAND:
		var carries: float = SPRINT_CARRIES_M if is_sprinting else JOG_CARRIES_M * speed / SPEED[Stance.STAND]
		SignalBus.sound_made.emit(global_position, carries, self)


## What moving sounds like right here.
func _step() -> StringName:
	if stance == Stance.PRONE:
		return &"crawl"
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var leaves: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()
	leaves.position = middle()
	leaves.collision_mask = HidingPlace.FOLIAGE
	leaves.collide_with_areas = true
	if space.intersect_point(leaves, 1):
		return &"foliage"
	var floor_: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * STEP_M, global_position + Vector3.DOWN * STEP_M, WORLD))
	return StringName("step_" + (Sounds.surface_of(floor_["collider"]) if floor_ else &"concrete"))


## Onto a stair or kerb right in front of it. The eye starts out where it was and catches up.
func _step_up(way: Vector3) -> void:
	var toes: Vector3 = global_position + way * (RADIUS + 0.05)
	var top: Dictionary = get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(toes + Vector3.UP * STEP_M, toes, WORLD))
	if not top or (top["normal"] as Vector3).y < 0.7:
		return
	var lift: Vector3 = Vector3.UP * ((top["position"] as Vector3).y - global_position.y + 0.01)
	if not test_move(global_transform, lift) and not test_move(global_transform.translated(lift), way * 0.05):
		global_position += lift
		_eye_height -= lift.y
		_eye.position.y -= lift.y


func _use_weapon(delta: float) -> void:
	_keep_up_left = LOWER_AFTER_SECONDS if aiming or trigger or alert else _keep_up_left - delta
	_barrel_has_room = weapon.has_room(sight())
	if (uses_whole_body() or throwing) and weapon.reload_left > 0.0:
		weapon.cancel_reload()
	var able: bool = _can_shoot()
	raised = move_toward(raised, 1.0 if able and _keep_up_left > 0.0 else 0.0, delta / weapon.data.raise_seconds(night_vision))
	var ready: bool = able and raised >= 1.0
	var pulls: bool = trigger or _shot_owed
	weapon.work(pulls and not uses_launcher, ready, sight(), delta)
	launcher_loads_left -= delta
	if uses_launcher and pulls and ready and launcher_loads_left <= 0.0 and pack.get(Grenade.LAUNCHED, 0) > 0:
		_launch(Grenade.launched_along(sight()))
	_shot_owed = able and not ready and pulls


func _on_hurt() -> void:
	break_off()
	Sounds.play(self, &"hurt", middle(), 0.0, VOICE_LOUD_M)


func _on_went_down() -> void:
	body.first_aid.enabled = true
	if side == ENEMY:
		# Nobody helps guards up, so nobody has to be afraid of this one any more.
		remove_from_group(side)
	Sounds.play(self, &"bodyfall", global_position, 0.0, STEPS_LOUD_M)


func _on_died() -> void:
	body.first_aid.enabled = false
	remove_from_group(side)
	add_to_group("dead")


func _on_got_up() -> void:
	body.first_aid.enabled = false
	_busy_left = GET_UP_SECONDS
	stance = Stance.PRONE
	for higher: Stance in [Stance.CROUCH, Stance.STAND] as Array[Stance]:
		if _has_room(HEIGHT[higher]):
			stance = higher
