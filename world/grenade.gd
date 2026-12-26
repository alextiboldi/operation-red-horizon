class_name Grenade
extends Node3D
## Something that somebody has thrown. It flies right to where they wanted it, comes to rest, and goes off. What comes out of
## a launcher goes off wherever it hits first.

## What there is to throw, by the names in Stock.THINGS, and what each of them looks like. The last one is for a launcher.
const MODELS: Dictionary[StringName, String] = {&"smoke": "smoke_grenade", &"flash": "flash_grenade", LAUNCHED: "launcher_grenade"}
const LAUNCHED: StringName = &"grenade"
## Nobody throws any further.
const REACH_M: float = 30.0
const FASTEST_M_PER_S: float = 26.0
## Slower than a real one, so it comes down behind things. It reaches 125 m like that. The launcher points this much
## higher than its sights, and somebody who looks straight ahead hits the ground about 60 m away.
const LAUNCHED_M_PER_S: float = 35.0
const LAUNCHER_ANGLE: float = 0.24
const LAUNCHER_REACH_M: float = 120.0
## As far as others hear it best.
const LAUNCHER_LOUD_M: float = 15.0
## Nobody survives it within 5 m.
const BLAST_M: float = 9.0
const BLAST_DAMAGE: float = 230.0
const DEADLY_M: float = 5.0
## How long the way through the air takes, and how much of that is for every metre.
const LEAST_SECONDS: float = 0.5
const SECONDS_PER_M: float = 0.042
const GRAVITY: float = 9.8
## It goes off this long after it first hits something, or this long after the throw if it never does.
const RESTS_SECONDS: float = 0.6
const LONGEST_SECONDS: float = 5.0
const LONGEST_LAUNCHED_SECONDS: float = 8.0
## What a wall or the ground leaves of its speed: along it, and away from it.
const SLIDES: float = 0.15
const BOUNCES: float = 0.3
const RADIUS_M: float = 0.05
const TUMBLES: Vector3 = Vector3(11.0, 3.0, 5.0)
## Somebody who hears it hit the ground within this many metres comes to look.
const CLATTERS_M: float = 10.0
## If something is in the way this close to where it should go, that's fine.
const NEAR_M: float = 1.5
const STEPS: int = 14
const WORLD: int = 1
## A flash blinds everybody this close, and whoever looks that way from this far. It shines from this high above the ground.
const BLINDS_ALL_M: float = 8.0
const BLINDS_M: float = 30.0
const SHINES_AT_M: float = 0.3
## How far guards hear that.
const BANGS_M: float = 90.0

var kind: StringName
var velocity: Vector3
## Who threw it.
var by: Operator

var _seconds: float = 0.0
## How long it still lies there. INF while it flies.
var _left: float = INF


## Lets go of one, right there and this fast.
static func fly(kind_: StringName, from: Vector3, velocity_: Vector3, by_: Operator) -> void:
	var grenade: Grenade = Grenade.new()
	grenade.kind = kind_
	grenade.velocity = velocity_
	grenade.by = by_
	by_.get_parent().add_child(grenade)
	grenade.global_position = from
	if kind_ == LAUNCHED:
		Sounds.play(by_, &"grenade_launcher", from, 0.0, LAUNCHER_LOUD_M)


## How fast it has to leave the hand to come down there.
static func way_to(from: Vector3, to: Vector3) -> Vector3:
	var seconds: float = _seconds_to(from, to)
	return (to - from) / seconds + Vector3.UP * GRAVITY * seconds / 2.0


## The same for a launcher that looks along these sights.
static func launched_along(eye: Transform3D) -> Vector3:
	return (-eye.basis.z).rotated(eye.basis.x, LAUNCHER_ANGLE) * LAUNCHED_M_PER_S


## How fast it has to leave a launcher there to come down here: flat if that works, or else from high above. INF if neither
## does.
static func launched_to(from: Vector3, to: Vector3, ignoring: Array[RID], space: PhysicsDirectSpaceState3D) -> Vector3:
	var flat: Vector3 = (to - from) * Vector3(1.0, 0.0, 1.0)
	var far: float = maxf(flat.length(), 0.1)
	var square: float = LAUNCHED_M_PER_S * LAUNCHED_M_PER_S
	var root: float = square * square - GRAVITY * (GRAVITY * far * far + 2.0 * (to.y - from.y) * square)
	for side: float in [-1.0, 1.0] as Array[float]:
		var angle: float = atan2(square + side * sqrt(maxf(root, 0.0)), GRAVITY * far)
		var way: Vector3 = (flat / far * cos(angle) + Vector3.UP * sin(angle)) * LAUNCHED_M_PER_S
		if root >= 0.0 and Bullet.end_of(from, way, ignoring, space).distance_to(to) < NEAR_M:
			return way
	return Vector3.INF


## Whether nothing is in the way from one place to the other.
static func gets_there(from: Vector3, to: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var velocity_: Vector3 = way_to(from, to)
	var at: Vector3 = from
	for i: int in STEPS:
		var seconds: float = _seconds_to(from, to) * (i + 1.0) / STEPS
		var next: Vector3 = from + velocity_ * seconds + Vector3.DOWN * GRAVITY * seconds * seconds / 2.0
		var found: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at, next, WORLD))
		if found:
			return (found["position"] as Vector3).distance_to(to) < NEAR_M
		at = next
	return true


## The one that's about to blind somebody if they don't look away, or null.
static func about_to_blind(one: Operator) -> Grenade:
	for grenade: Grenade in one.get_tree().get_nodes_in_group("grenades"):
		if grenade.kind == &"flash" and grenade.global_position.distance_to(one.global_position) < BLINDS_M:
			return grenade
	return null


static func _seconds_to(from: Vector3, to: Vector3) -> float:
	return LEAST_SECONDS + from.distance_to(to) * SECONDS_PER_M


func _ready() -> void:
	if kind != LAUNCHED:
		add_to_group("grenades")
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = Prop.mesh_of(MODELS[kind])
	add_child(view)


func _physics_process(delta: float) -> void:
	_seconds += delta
	_left -= delta
	if _left <= 0.0 or _seconds > (LONGEST_LAUNCHED_SECONDS if kind == LAUNCHED else LONGEST_SECONDS):
		_go_off()
		return
	var to: Vector3 = global_position + velocity * delta + Vector3.DOWN * GRAVITY * delta * delta / 2.0
	velocity += Vector3.DOWN * GRAVITY * delta
	var way: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, to, WORLD)
	if kind == LAUNCHED:
		way.collision_mask = Bullet.STOPPED_BY
		way.collide_with_areas = true
		way.exclude = by.weapon.own
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(way)
	if not found:
		global_position = to
		if kind == LAUNCHED:
			look_at(to + velocity)
		elif _left == INF:
			rotation += TUMBLES * delta
		return
	var normal: Vector3 = found["normal"]
	global_position = found["position"] + normal * RADIUS_M
	if kind == LAUNCHED:
		_go_off()
		return
	var into: Vector3 = velocity.project(normal)
	velocity = (velocity - into) * SLIDES - into * BOUNCES
	if _left == INF:
		_left = RESTS_SECONDS
		rotation = Vector3(0.0, rotation.y, PI / 2.0)
		Sounds.play(self, &"grenade_clatter", global_position, 0.0, 4.0)
		SignalBus.sound_made.emit(global_position, CLATTERS_M, by)


func _go_off() -> void:
	match kind:
		&"smoke":
			SmokeCloud.add(get_parent(), global_position)
		&"flash":
			_blind_everyone()
		LAUNCHED:
			Explosion.set_off(self, global_position, BLAST_M, BLAST_DAMAGE)
	queue_free()


func _blind_everyone() -> void:
	var at: Vector3 = global_position + Vector3.UP * SHINES_AT_M
	for one: Operator in get_tree().get_nodes_in_group(Operator.SQUAD) + get_tree().get_nodes_in_group(Operator.ENEMY):
		var eye: Transform3D = one.sight()
		var away: float = eye.origin.distance_to(at)
		var looks: bool = away < BLINDS_M and (-eye.basis.z).angle_to(at - eye.origin) < DetectionComponent.CONE_ANGLE
		if (away < BLINDS_ALL_M or looks) and one.is_lit_from(eye.origin, at):
			one.blind_left = Operator.BLIND_SECONDS
	get_tree().call_group(&"blasts", &"dazzle", at)
	SignalBus.sound_made.emit(at, BANGS_M, by)
