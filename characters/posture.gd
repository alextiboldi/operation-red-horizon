class_name Posture
extends SkeletonModifier3D
## Bends the clips to what the operator does with them. The chest and head turn to the target, the weapon
## comes up to the eye or hangs in the right hand, and each foot stays where it landed.
##
## It only decides where hands and feet go. The nodes after it reach for those places. All of it happens in
## the skeleton's own space, where forward is +z.

const SPINE: Array[StringName] = [&"Spine", &"Chest", &"UpperChest"]
## How much each of those bones does of a turn, on its feet and lying down, where the belly stays flat.
const SHARES: Vector3 = Vector3(0.34, 0.33, 0.33)
const SHARES_PRONE: Vector3 = Vector3(0.0, 0.35, 0.65)
## Leaning out of cover bends mostly the top, so the belly stays behind it.
const SHARES_LEANING: Vector3 = Vector3(0.2, 0.25, 0.55)
## How far a full lean tilts the chest, the neck on top of that, and the head altogether.
const LEAN_CHEST: float = deg_to_rad(55.0)
const LEAN_NECK: float = deg_to_rad(25.0)
const LEAN_HEAD: float = deg_to_rad(30.0)
## How far the chest leans forward into the weapon, in a crouch, and propped up on its elbows.
const LEAN_IN: float = deg_to_rad(8.0)
const CROUCH_LEAN: float = deg_to_rad(20.0)
const PRONE_LEAN: float = deg_to_rad(45.0)
## How much of looking up and down happens below the neck. Arms reach down more easily than up.
const CHEST_UP: float = 0.75
const CHEST_DOWN: float = 0.2
## Between the eyes, seen from the head bone.
const EYES: Vector3 = Vector3(0.0, 0.09, 0.1)
## With the weapon down, the head turns this far to look at something, and no further.
const LOOK_YAW: float = deg_to_rad(70.0)
const LOOK_PITCH: float = deg_to_rad(35.0)
const LOOK_SPEED: float = 10.0
const EASE_SPEED: float = 4.0

## From the foot bone, which is in the heel, to the ball of the foot.
const BALL: Vector3 = Vector3(0.0, 0.13, 0.0)
## How far the ball is above the ground when the boot is flat on it.
const SOLE_M: float = 0.023
## Kneeling, the feet come in by this much, or a shin sticks out of cover that hides the rest.
const KNEEL_WIDTH: float = 0.85
## With its ball lower than this, a foot carries weight, and so it stays where it is.
const FOOT_DOWN_M: float = 0.045
## With both feet down, one takes a step when it's further than this from where the clip has it.
const STEP_AT_M: float = 0.15
const STEP_AT_MOVING_M: float = 0.35
const STEP_AT_ANGLE: float = deg_to_rad(35.0)
const STEP_SECONDS: float = 0.2
const STEP_HEIGHT_M: float = 0.07
## This far into a step it settles on where to land. Following the legs down would drag it over the ground
## while they still turn.
const STEP_AIMED: float = 0.7
## How fast a lifted foot gets back to its place in the clip.
const CATCH_UP_SPEED: float = 12.0
## Somebody whom a flash has blinded bends over this far, and turns their face to the ground.
const DAZED_BEND: float = deg_to_rad(34.0)
const DAZED_NOD: float = deg_to_rad(28.0)
## Where the weapon hangs in front of the chest while both hands are busy: muzzle down to the left.
static var SLUNG: Transform3D = Transform3D(Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.88, 0.47, 0.0), Vector3(-0.47, 0.88, 0.0)), Vector3(-0.1, -0.12, 0.2))


class Foot:
	var bone: int
	var target: Node3D
	## Where its ball is, in the world, and which way the legs faced when it got there.
	var at: Vector3
	var yaw: float
	## A step it takes by itself, from 0 to 1.
	var step: float = 1.0
	var step_from: Vector3
	var step_from_yaw: float
	var step_to: Vector3
	var step_to_yaw: float

var _feet: Array[Foot] = []
var _spine: Array[int] = []
var _crouched: float = 0.0
var _prone: float = 0.0
var _look: Vector2 = Vector2.ZERO
## From 0 to 1: how much it's throwing something.
var _throws: float = 0.0
## The same for not seeing anything.
var _dazed: float = 0.0

@onready var _body: Body = owner
@onready var _operator: Operator = _body.get_parent()
@onready var _skeleton: Skeleton3D = get_skeleton()
@onready var _hips: int = _skeleton.find_bone(&"Hips")
@onready var _neck: int = _skeleton.find_bone(&"Neck")
@onready var _head: int = _skeleton.find_bone(&"Head")
@onready var _right_hand: int = _skeleton.find_bone(&"RightHand")
@onready var _arms: TwoBoneIK3D = $"../Arms"
@onready var _hands: CopyTransformModifier3D = $"../Hands"
@onready var _legs: TwoBoneIK3D = $"../Legs"
@onready var _soles: CopyTransformModifier3D = $"../Soles"
@onready var _elbows: Array[Node3D] = [$"../RightElbow", $"../LeftElbow"]


func _ready() -> void:
	for bone: StringName in SPINE:
		_spine.append(_skeleton.find_bone(bone))
	for side: String in ["Left", "Right"] as Array[String]:
		var foot: Foot = Foot.new()
		foot.bone = _skeleton.find_bone(side + "Foot")
		foot.target = _skeleton.get_node(side + "Sole")
		foot.at = _skeleton.global_transform * _skeleton.get_bone_global_rest(foot.bone) * BALL
		_feet.append(foot)


## Puts the hands on this weapon. Until there is one, the clips play as they are.
func hold(weapon: WeaponComponent) -> void:
	active = true
	for i: int in 2:
		var grip: NodePath = _arms.get_path_to(weapon.grips[i])
		_arms.set_target_node(i, grip)
		_hands.set_reference_node(i, grip)


func _process_modification_with_delta(delta: float) -> void:
	var weapon: WeaponComponent = _operator.weapon
	var to_world: Transform3D = _skeleton.global_transform
	var sight: Transform3D = to_world.affine_inverse() * _operator.sight(true)
	var forward: Vector3 = -sight.basis.z
	var aim: Vector2 = Vector2(atan2(forward.x, forward.z), asin(clampf(forward.y, -1.0, 1.0)))

	# Clips that move the whole body, such as falling, get left alone.
	var whole: bool = _operator.uses_whole_body()
	var stance: Operator.Stance = _operator.stance
	_crouched = move_toward(_crouched, float(stance == Operator.Stance.CROUCH and not whole), EASE_SPEED * delta)
	_prone = move_toward(_prone, float(stance == Operator.Stance.PRONE and not whole), EASE_SPEED * delta)
	_throws = move_toward(_throws, float(_operator.throwing != &""), EASE_SPEED * delta)
	_dazed = move_toward(_dazed, float(_operator.is_blind() and not whole), EASE_SPEED * delta)
	_fade(_arms, _hands, not whole and not _operator.throwing, delta)
	_fade(_legs, _soles, not whole and stance != Operator.Stance.PRONE, delta)

	for foot: Foot in _feet:
		_plant(foot, to_world, delta)

	# Lying down, there is nowhere lower to carry it.
	var up: float = maxf(smoothstep(0.0, 1.0, _operator.raised), _prone)
	_bend_spine(aim, up)
	if _throws > 0.0:
		# The clip throws straight ahead.
		var hips: Quaternion = _skeleton.get_bone_global_pose(_hips).basis.get_rotation_quaternion()
		_skeleton.set_bone_pose_rotation(_spine[0], hips.inverse() * Quaternion(Vector3.UP, aim.x * _throws) * hips * _skeleton.get_bone_pose_rotation(_spine[0]))
	_turn_head(aim, up, whole, delta)
	if _dazed > 0.0:
		_skeleton.set_bone_pose_rotation(_spine[0], _skeleton.get_bone_pose_rotation(_spine[0]) * Quaternion(Vector3.RIGHT, DAZED_BEND * _dazed))
		_skeleton.set_bone_pose_rotation(_head, _skeleton.get_bone_pose_rotation(_head) * Quaternion(Vector3.RIGHT, DAZED_NOD * _dazed))
	var leaned: float = _operator.leaned
	var exact: float = maxf(up, absf(leaned))
	if exact > 0.0 or _crouched > 0.0:
		# Bullets leave from the eye, and cover hides what's below it, so the head has to be there.
		var shift: Vector3 = sight.origin - _skeleton.get_bone_global_pose(_head) * EYES
		shift *= Vector3(exact, maxf(exact, _crouched), exact)
		_skeleton.set_bone_pose_position(_hips, _skeleton.get_bone_pose_position(_hips) + shift)

	var held: Transform3D = sight * weapon.from_sight
	if up < 1.0:
		held = (_skeleton.get_bone_global_pose(_right_hand) * weapon.from_right_hand).interpolate_with(held, up)
	if _throws > 0.0:
		held = held.interpolate_with(_skeleton.get_bone_global_pose(_spine[-1]) * SLUNG, smoothstep(0.0, 1.0, _throws))
	weapon.global_transform = to_world * held
	var chest: Transform3D = _skeleton.get_bone_global_pose(_spine[-1])
	# Leaning tucks in the elbow on that side.
	_elbows[0].position = chest * Vector3(-0.5 * (1.0 - maxf(leaned, 0.0)), -0.9, 0.0)
	_elbows[1].position = chest * Vector3(0.4 * (1.0 + minf(leaned, 0.0)), -0.9, 0.3)


## Turns the chest to the target, with every bone of the spine doing its share.
func _bend_spine(aim: Vector2, up: float) -> void:
	var leaned: float = _operator.leaned
	var weight: float = maxf(maxf(up, _crouched), absf(leaned))
	if weight == 0.0:
		return
	var pitch: float = lerpf(CROUCH_LEAN * _crouched, lerpf(LEAN_IN, PRONE_LEAN, _prone) - aim.y * (CHEST_UP if aim.y > 0.0 else CHEST_DOWN), up)
	var line: Vector3 = Vector3(sin(aim.x), 0.0, cos(aim.x))
	var wanted: Quaternion = Quaternion(line, LEAN_CHEST * leaned) * Quaternion.from_euler(
			Vector3(pitch, (aim.x + _operator.weapon.side_on) * up, 0.0))
	var shares: Vector3 = SHARES.lerp(SHARES_PRONE, _prone).lerp(SHARES_LEANING, absf(leaned))
	var turn: Quaternion = wanted * _skeleton.get_bone_global_pose(_spine[-1]).basis.get_rotation_quaternion().inverse()
	var parent: Quaternion = _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_spine[0])).basis.get_rotation_quaternion()
	for i: int in _spine.size():
		var pose: Quaternion = _skeleton.get_bone_pose_rotation(_spine[i])
		var share: Quaternion = Quaternion.IDENTITY.slerp(turn, weight * shares[i])
		_skeleton.set_bone_pose_rotation(_spine[i], parent.inverse() * share * parent * pose)
		parent *= pose
	if leaned != 0.0:
		parent = _skeleton.get_bone_global_pose(_spine[-1]).basis.get_rotation_quaternion()
		var tilt: Quaternion = Quaternion(line, LEAN_NECK * leaned)
		_skeleton.set_bone_pose_rotation(_neck, parent.inverse() * tilt * parent * _skeleton.get_bone_pose_rotation(_neck))


func _turn_head(aim: Vector2, up: float, whole: bool, delta: float) -> void:
	if whole:
		return
	# Something behind it isn't worth a stiff neck.
	var look: Vector2 = Vector2.ZERO if absf(aim.x) > PI * 0.75 else Vector2(
			clampf(aim.x, -LOOK_YAW, LOOK_YAW), clampf(aim.y, -LOOK_PITCH, LOOK_PITCH))
	_look = _look.lerp(look, 1.0 - exp(-LOOK_SPEED * delta))
	look = _look.lerp(aim, up)
	var neck: Quaternion = _skeleton.get_bone_global_pose(_neck).basis.get_rotation_quaternion()
	var tilt: Quaternion = Quaternion(Vector3(sin(aim.x), 0.0, cos(aim.x)), LEAN_HEAD * _operator.leaned)
	_skeleton.set_bone_pose_rotation(_head, neck.inverse() * tilt * Quaternion.from_euler(Vector3(-look.y, look.x, 0.0)))


## Decides where a foot goes: where it landed, or through the air to where the clip has it.
func _plant(foot: Foot, to_world: Transform3D, delta: float) -> void:
	var clip: Transform3D = _skeleton.get_bone_global_pose(foot.bone)
	var ball: Vector3 = clip * BALL
	ball.x *= lerpf(1.0, KNEEL_WIDTH, _crouched)
	var wanted: Vector3 = to_world * ball
	# Halfway between two clips, feet can dip into the ground.
	wanted.y = maxf(wanted.y, _body.global_position.y + SOLE_M)
	var legs_yaw: float = _body.global_rotation.y
	if foot.step < 1.0:
		foot.step = minf(foot.step + delta / STEP_SECONDS, 1.0)
		if foot.step < STEP_AIMED:
			foot.step_to = wanted
			foot.step_to_yaw = legs_yaw
		var along: float = smoothstep(0.0, 1.0, foot.step)
		foot.at = foot.step_from.lerp(foot.step_to, along) + Vector3.UP * sin(PI * foot.step) * STEP_HEIGHT_M
		foot.yaw = lerp_angle(foot.step_from_yaw, foot.step_to_yaw, along)
	elif ball.y > FOOT_DOWN_M or not _operator.is_standing_on_something():
		var left: float = exp(-CATCH_UP_SPEED * delta)
		foot.at = wanted + (foot.at - wanted) * left
		foot.at.y = wanted.y
		foot.yaw = lerp_angle(legs_yaw, foot.yaw, left)
	else:
		foot.at.y = wanted.y
		var loose: float = STEP_AT_M if _operator.velocity.is_zero_approx() else STEP_AT_MOVING_M
		var is_far: bool = foot.at.distance_to(wanted) > loose or absf(angle_difference(foot.yaw, legs_yaw)) > STEP_AT_ANGLE
		var other: Foot = _feet[1] if foot == _feet[0] else _feet[0]
		if is_far and other.step == 1.0:
			foot.step = 0.0
			foot.step_from = foot.at
			foot.step_from_yaw = foot.yaw
	var turned: Basis = Basis(Vector3.UP, foot.yaw - legs_yaw) * clip.basis
	foot.target.transform = Transform3D(turned, to_world.affine_inverse() * foot.at - turned * BALL)


func _fade(reach: SkeletonModifier3D, turn: SkeletonModifier3D, on: bool, delta: float) -> void:
	reach.influence = move_toward(reach.influence, float(on), EASE_SPEED * delta)
	turn.influence = reach.influence
	reach.active = reach.influence > 0.0
	turn.active = reach.active
