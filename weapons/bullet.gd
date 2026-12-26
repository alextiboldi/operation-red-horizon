class_name Bullet
extends Node3D
## One round in flight. It travels and drops like a real one, and sweeps the whole way it covers in each
## tick, so nothing is thin enough to slip past.
##
## ponytail: no air drag, and one node per round. Batch them if the stress test ever says so.

signal hit(what: Object, at: Vector3)

const GRAVITY: Vector3 = Vector3.DOWN * WeaponData.GRAVITY
const STOPPED_BY: int = 0b101001  ## Layers 1, 4 and 6: world, hitboxes and devices.
## Further than anyone can see.
const RANGE_M: float = 400.0
const IMPACTS: Dictionary[StringName, StringName] = {&"metal": &"impact_metal", &"wood": &"impact_wood"}
const IMPACT_LOUD_M: float = 5.0
## Whoever watches hears it fly past from this close, unless it was fired right next to them.
const WHIZZ_M: float = 3.0
const WHIZZ_AFTER_M: float = 12.0
## Guards keep their heads down when a round comes this close to them.
const NEAR_M: float = 1.5
## Whoever wants to know where one lands looks along its way in steps like this. In between, it might as well fly straight.
const STEP_SECONDS: float = 0.1
const LANDS_WITHIN_SECONDS: float = 8.0

var data: WeaponData
## Who fired it, if anybody has to care.
var by: Operator
var velocity: Vector3 = Vector3.ZERO
## The line of light it draws, and where that begins. It comes out of the muzzle, although the round flies from the eye.
var trace: Color = Color.TRANSPARENT
var trace_from: Vector3 = Vector3.ZERO

var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _flown_m: float = 0.0
var _began: Vector3
var _has_passed: bool = false


## Passes through anything in `ignoring`, such as the shooter's own hitboxes.
func launch(weapon: WeaponData, from: Vector3, direction: Vector3, ignoring: Array[RID] = []) -> void:
	data = weapon
	velocity = direction * weapon.muzzle_velocity
	global_position = from
	_began = from
	_ray.collision_mask = STOPPED_BY
	_ray.collide_with_areas = true
	_ray.exclude = ignoring


func _physics_process(delta: float) -> void:
	_ray.from = global_position
	_ray.to = global_position + velocity * delta + GRAVITY * delta * delta / 2.0
	velocity += GRAVITY * delta
	_flown_m += _ray.from.distance_to(_ray.to)
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(_ray)
	var end: Vector3 = found.get("position", _ray.to)
	_pass_by(end)
	if trace.a > 0.0:
		get_tree().call_group(&"tracers", &"add", trace_from, end, trace)
		trace_from = end
	if found:
		var hitbox: Hitbox = found["collider"] as Hitbox
		var sound: StringName
		if hitbox:
			sound = &"impact_body" if hitbox.health.take_hit(data, hitbox.zone) and hitbox.health.get_parent() is Operator else &"impact_metal"
		else:
			get_tree().call_group(&"holes", &"add", found["position"], found["normal"])
			sound = IMPACTS.get(Sounds.surface_of(found["collider"]), &"impact_dirt")
		Sounds.play(self, sound, found["position"], 0.0, IMPACT_LOUD_M)
		if sound == &"impact_metal":
			get_tree().call_group(&"sparks", &"add", found["position"], found["normal"])
		get_tree().call_group(&"puffs", &"add", found["position"], found["normal"])
		hit.emit(found["collider"], found["position"])
	if found or _flown_m > RANGE_M:
		if by:
			pass_heads(by, _began, end)
		queue_free()
	global_position = _ray.to


## Where something that sets off like this hits anything on its way, or INF if it never does.
static func end_of(from: Vector3, velocity_: Vector3, ignoring: Array[RID], space: PhysicsDirectSpaceState3D) -> Vector3:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, from, STOPPED_BY, ignoring)
	ray.collide_with_areas = true
	var seconds: float = 0.0
	while seconds < LANDS_WITHIN_SECONDS and ray.to.distance_to(from) < RANGE_M:
		seconds += STEP_SECONDS
		ray.from = ray.to
		ray.to = from + velocity_ * seconds + GRAVITY * seconds * seconds / 2.0
		var found: Dictionary = space.intersect_ray(ray)
		if found:
			return found["position"]
	return Vector3.INF


## Tells every guard whose head a round came close to on its way. At this distance, it might as well fly straight.
static func pass_heads(shooter: Operator, from: Vector3, to: Vector3) -> void:
	for guard: EnemyAI in shooter.get_tree().get_nodes_in_group("guards"):
		var head: Vector3 = guard.global_position() + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.STAND]
		var low: Vector3 = guard.global_position() + Vector3.UP * Operator.EYE_HEIGHT[Operator.Stance.CROUCH]
		if shooter.side == Operator.SQUAD and Geometry3D.get_closest_points_between_segments(from, to, low, head)[0].distance_to(head) < NEAR_M:
			guard.duck(from)


## `end` is how far it got in this tick.
func _pass_by(end: Vector3) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if _has_passed or _flown_m < WHIZZ_AFTER_M or not camera:
		return
	var closest: Vector3 = Geometry3D.get_closest_point_to_segment(camera.global_position, _ray.from, end)
	# At the end, it's still coming closer.
	if closest != end and closest.distance_to(camera.global_position) < WHIZZ_M:
		_has_passed = true
		Sounds.play(self, &"whizz", closest, 0.0, IMPACT_LOUD_M)
