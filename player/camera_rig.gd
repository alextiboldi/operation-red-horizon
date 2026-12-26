class_name CameraRig
extends Node3D
## The view of one operator: over the shoulder, sliding into the eye when it looks down the sights.
##
## A ball the size of the camera goes from the neck toward the eye, then sideways past the shoulder, then back,
## and the camera ends up as far along as the ball gets. It starts in the neck because there's always room
## there: a cast ignores any wall it starts in. A SpringArm3D would do the same, but it casts a rotated ball, and about
## once in 4,000 casts the physics engine lets one of those up to 13 cm into a wall.

const SIDE_M: float = 0.45
const UP_M: float = 0.05
const BACK_M: float = 2.0
const NECK_BELOW_EYE: float = 0.13
## Someone on the ground is seen from this far above the hips, or the camera would be inside them.
const ABOVE_BODY_M: float = 0.7
const RISES_PER_SECOND: float = 2.0
const SWAPS_PER_SECOND: float = 4.0
## Covers the corners of the picture right in front of the lens, with room for a cast that ends a little late.
const BALL_RADIUS: float = 0.16
## How fast it moves back out once there's room, in shares of the full distance per second.
const RETURN_SPEED: float = 3.0
const FOV: float = 55.0
const AIMING_FOV: float = 40.0
const BINOCULARS_FOV: float = 12.0
const FAR_M: float = 1000.0
## How far an explosion right here throws the picture off, in radians, and how fast that wears off.
const SHAKE: float = 0.03
const SHAKES_PER_SECOND: float = 9.0
const CALMS_PER_SECOND: float = 1.4
## Shots converge no closer to the eye than this, so a wall at arm's length can't twist the barrel.
const NEAREST_M: float = 1.0
const WORLD: int = 1

## 0 over the shoulder, 1 behind the sights.
var aim: float = 0.0
## 1 looking through binoculars.
var zoom: float = 0.0
## 1 for the right shoulder, -1 for the left.
var shoulder: float = 1.0
## What the crosshair is on.
var looks_at: Vector3
## From 0 to 1.
var shaken: float = 0.0

var _side: float = 1.0
## 1 when it looks at someone on the ground, and on its way there from 0.
var _risen: float = 0.0
## The share of the full distance there was room for, sideways and back.
var _side_room: float = 1.0
var _back_room: float = 1.0
var _balls: Array[PhysicsShapeQueryParameters3D] = []

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	for radius: float in [BALL_RADIUS, BALL_RADIUS - 0.02] as Array[float]:
		var shape: SphereShape3D = SphereShape3D.new()
		shape.radius = radius
		var ball: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		ball.shape = shape
		ball.collision_mask = WORLD
		_balls.append(ball)


## Puts the camera where it belongs this frame.
func place(operator: Operator, delta: float) -> void:
	var out: float = 1.0 - smoothstep(0.0, 1.0, aim)
	var eye: Vector3 = operator.sight(true).origin
	rotation.z = -Operator.LEAN_ROLL * operator.leaned * (1.0 - out)
	var neck: Vector3 = operator.shown_at()
	neck.y = eye.y - NECK_BELOW_EYE
	_risen = move_toward(_risen, float(operator.health.state != HealthComponent.State.UP), RISES_PER_SECOND * delta)
	var above_body: Vector3 = operator.body.middle() + Vector3.UP * ABOVE_BODY_M
	var from_neck: Vector3 = (eye - neck) * (1.0 - out) + (above_body - neck) * _risen
	global_position = neck + from_neck * _room(neck, from_neck)
	camera.fov = lerpf(lerpf(_fov_aiming(operator), FOV, out), BINOCULARS_FOV, zoom)

	_side = move_toward(_side, shoulder, SWAPS_PER_SECOND * 2.0 * delta)
	var sideways: Vector3 = (global_basis.x * (_side * SIDE_M + operator.leaned * Operator.LEAN_M) + Vector3.UP * UP_M) * out
	var backward: Vector3 = global_basis.z * BACK_M * out
	var returned: float = RETURN_SPEED * delta
	_side_room = minf(_room(global_position, sideways), _side_room + returned)
	_back_room = minf(_room(global_position + sideways * _side_room, backward), _back_room + returned)
	camera.global_position = global_position + sideways * _side_room + backward * _back_room
	# Only the picture shakes. The rig, and with it the aim, stays where it is.
	shaken = move_toward(shaken, 0.0, CALMS_PER_SECOND * delta)
	var time: float = Time.get_ticks_msec() / 1000.0 * SHAKES_PER_SECOND
	camera.rotation = Vector3(sin(time * 5.1), sin(time * 4.3 + 1.0), sin(time * 3.7 + 2.0)) * SHAKE * shaken * shaken


## Things look as many times bigger as the sights magnify.
func _fov_aiming(operator: Operator) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(AIMING_FOV) / 2.0) / operator.weapon.magnifies()))


## Where to shoot to hit what's under the crosshair.
func crosshair_point(operator: Operator) -> Vector3:
	var from: Vector3 = camera.global_position
	var forward: Vector3 = -global_basis.z
	# Start level with the eye, because nothing between the camera and the operator can be a target.
	var skipped: float = maxf((operator.sight(true).origin - from).dot(forward), 0.0)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from + forward * skipped, from + forward * FAR_M, Bullet.STOPPED_BY, operator.weapon.own)
	ray.collide_with_areas = true
	var found: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	var distance: float = from.distance_to(found["position"]) if found else FAR_M
	looks_at = from + forward * distance
	return from + forward * maxf(distance, skipped + NEAREST_M)


## How much of the way the ball gets before it touches the world, from 0 to 1. The physics engine sometimes overlooks
## what a ball touches already, so a slightly smaller one goes along, and the shorter way counts.
func _room(from: Vector3, motion: Vector3) -> float:
	var room: float = 1.0
	for ball: PhysicsShapeQueryParameters3D in _balls:
		ball.transform.origin = from
		ball.motion = motion
		room = minf(room, get_world_3d().direct_space_state.cast_motion(ball)[0])
	return room
