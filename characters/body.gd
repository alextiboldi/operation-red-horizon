class_name Body
extends Node3D
## What an operator looks like. Its legs and its torso each play their own clip, so it can crouch-walk with
## the rifle up, and Posture then bends the result to where the weapon points.

const CLIPS: Dictionary[StringName, AnimationLibrary] = {
	&"idle": preload("res://characters/clips/rifle_idle.glb"),
	&"walk": preload("res://characters/clips/rifle_walk.glb"),
	&"run": preload("res://characters/clips/rifle_run.glb"),
	&"sprint": preload("res://characters/clips/sprint.glb"),
	&"crouch": preload("res://characters/clips/crouch_idle.glb"),
	&"prone": preload("res://characters/clips/pistol_prone.glb"),
	&"crawl": preload("res://characters/clips/crawl.glb"),
	&"fall": preload("res://characters/clips/death_d.glb"),
	&"get_up": preload("res://characters/clips/laytoidle.glb"),
	&"help": preload("res://characters/clips/fixing_kneeling.glb"),
	&"talk": preload("res://characters/clips/idle_talkingphone.glb"),
	&"throw": preload("res://characters/clips/grenade_throw.glb"),
}
const PLAYED_ONCE: Array[StringName] = [&"fall", &"get_up", &"throw"]
## The clip takes its time before the arm goes back. Like this, it opens its hand when the operator lets go.
const THROW_FROM_SECONDS: float = 0.33
const THROW_SPEED: float = 1.25
const IN_THE_PALM: Vector3 = Vector3(0.0, 0.1, 0.03)
## The ground each clip covers by itself, in metres per second. Playing it faster or slower to match the
## real speed keeps the feet from sliding.
const PACE: Dictionary[StringName, float] = {
	&"walk": 1.18, &"run": 3.46, &"sprint": 7.2, &"crawl": 0.45}
## Clips made for longer legs hang in the air on this body, by this many metres.
const HOVER: Dictionary[StringName, float] = {&"crouch": 0.08}
const LEGS: Array[StringName] = [
	&"Hips", &"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]
## Fingers aren't here: they keep one grip, which saves half the work of playing a clip.
const TORSO: Array[StringName] = [
	&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head", &"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm",
	&"LeftHand", &"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand"]

const HEAVY_VEST: String = "res://characters/looks/vest.glb"

const HITBOXES: int = 8  ## Layer 4.
const BLEND_SECONDS: float = 0.2
const MOVING: float = 0.2
const RUNNING: float = 2.3
const SPRINTING: float = 4.8
## How fast the legs turn to face another way, in radians per second.
const TURN_SPEED: float = 12.0
## Standing still, the legs stay put until the operator looks further than this to either side.
const TWIST: float = deg_to_rad(45.0)

## Out of view, it takes a new pose only at every so many frames. In a big fight that saves a quarter of all the work.
const UNSEEN_EVERY: int = 4
## This much around it counts as in view too, because its shadow could be there.
const VIEW: AABB = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 4.0, 6.0))

## Whether bodies made from now on do that.
static var rests_unseen: bool = true

static var _leg_clips: AnimationLibrary
static var _torso_clips: AnimationLibrary
## The mesh and skin of each look.
static var _wardrobe: Dictionary[PackedScene, Array] = {}

var _arms_spared: bool = false
var _legs_spared: bool = false
## Whether the legs walk backwards.
var _backwards: bool = false
var _turning: bool = false
var _view: VisibleOnScreenNotifier3D
var _pose_turn: int = Turns.take(&"poses")
## Since its last pose.
var _seconds: float = 0.0
var _heavy_vest: MeshInstance3D
var _in_hand: BoneAttachment3D

## On its hips, for whoever helps it up.
@onready var first_aid: Usable = $Model/RootNode/CharacterArmature/GeneralSkeleton/Hips/FirstAid
@onready var _operator: Operator = get_parent()
@onready var _skeleton: Skeleton3D = $Model/RootNode/CharacterArmature/GeneralSkeleton
@onready var _posture: Posture = $Model/RootNode/CharacterArmature/GeneralSkeleton/Posture
@onready var _hips: Node3D = $Model/RootNode/CharacterArmature/GeneralSkeleton/Hips
@onready var _head: Node3D = hitboxes().filter(func(hitbox: Hitbox) -> bool: return hitbox.zone == Hitbox.Zone.HEAD)[0].get_child(0)
@onready var _legs: AnimationPlayer = $LegClips
@onready var _torso: AnimationPlayer = $TorsoClips


func _ready() -> void:
	if not _leg_clips:
		_leg_clips = _only(LEGS)
		_torso_clips = _only(TORSO)
	_legs.add_animation_library(&"", _leg_clips)
	_torso.add_animation_library(&"", _torso_clips)
	_grip()
	_legs.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_torso.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	if rests_unseen:
		_view = VisibleOnScreenNotifier3D.new()
		_view.aabb = VIEW
		add_child(_view)


## Puts the hands on this weapon.
func hold(weapon: WeaponComponent) -> void:
	_posture.hold(weapon)


## Makes it look like someone else. All looks share one skeleton, so only the mesh changes.
func wear(look: PackedScene) -> void:
	_dress(_figures()[0], look)


## Wears this on top.
func put_on(gear: PackedScene) -> MeshInstance3D:
	var on_top: MeshInstance3D = _figures()[0].duplicate()
	_dress(on_top, gear)
	_skeleton.add_child(on_top)
	return on_top


func wear_heavy_vest(is_on: bool) -> void:
	if is_on and not _heavy_vest:
		_heavy_vest = put_on(load(HEAVY_VEST))
	elif _heavy_vest and not is_on:
		_heavy_vest.queue_free()
		_heavy_vest = null


## Shows this in its right hand, by the names in Grenade.MODELS, or nothing any more.
func take_in_hand(kind: StringName) -> void:
	if _in_hand:
		_in_hand.queue_free()
		_in_hand = null
	if kind:
		var view: MeshInstance3D = MeshInstance3D.new()
		view.mesh = Prop.mesh_of(Grenade.MODELS[kind])
		view.position = IN_THE_PALM
		_in_hand = BoneAttachment3D.new()
		_in_hand.bone_name = &"RightHand"
		_in_hand.add_child(view)
		_skeleton.add_child(_in_hand)


static func _dress(figure: MeshInstance3D, look: PackedScene) -> void:
	if look not in _wardrobe:
		var model: Node = look.instantiate()
		var made: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
		_wardrobe[look] = [made.mesh, made.skin]
		model.free()
	figure.mesh = _wardrobe[look][0]
	figure.skin = _wardrobe[look][1]


## Dissolves whatever is right in front of the camera, which goes through the helmet to get to the eye.
func clear_the_view() -> void:
	for figure: MeshInstance3D in _figures():
		figure.material_override = preload("res://look/gear_fading.tres")


## Its body, and what it wears on top.
func _figures() -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	found.assign(_skeleton.find_children("*", "MeshInstance3D", false, false))
	return found


## Where its hips are, also when it lies on the ground.
func middle() -> Vector3:
	return _hips.global_position


## The middle of its head.
func head() -> Vector3:
	return _head.global_position


## Whether bullets pass by its arms.
func spare_arms(spared: bool) -> void:
	if spared == _arms_spared:
		return
	_arms_spared = spared
	_spare("Arm", spared)


## Whether bullets pass by everything below its belt.
func spare_legs(spared: bool) -> void:
	if spared == _legs_spared:
		return
	_legs_spared = spared
	_spare("Leg", spared)
	_spare("Hips", spared)


func _spare(parts: String, spared: bool) -> void:
	for hitbox: Hitbox in hitboxes():
		if hitbox.get_parent().name.ends_with(parts):
			hitbox.collision_layer = 0 if spared else HITBOXES


## Everything a bullet can hit on this body.
func hitboxes() -> Array[Hitbox]:
	var found: Array[Hitbox] = []
	found.assign(find_children("*", "Hitbox", true, false))
	return found


func is_in_view() -> bool:
	return not _view or _view.is_on_screen()


func _process(delta: float) -> void:
	_seconds += delta
	if not is_in_view() and (Engine.get_process_frames() + _pose_turn) % UNSEEN_EVERY:
		return
	_take_pose(_seconds)
	_seconds = 0.0


func _take_pose(seconds: float) -> void:
	position = _operator.shown_at() - _operator.global_position
	var velocity: Vector2 = Vector2(_operator.velocity.x, _operator.velocity.z)
	_turn(velocity, seconds)
	var clips: Array[StringName] = _clips(velocity.length())
	if _operator.throwing:
		clips[1] = &"throw"
	_play(clips, velocity.length())
	_legs.advance(seconds)
	_torso.advance(seconds)
	_skeleton.advance(seconds)


## Takes the pose that it would have after a while, for a picture.
func settle() -> void:
	rotation.y = _operator.facing()
	for i: int in 4:
		_take_pose(0.5)


## A copy that never moves again, and needs neither bones nor an operator. The bones have to have been drawn once.
func statue() -> Node3D:
	var whole: Node3D = Node3D.new()
	for figure: MeshInstance3D in _figures():
		var copy: MeshInstance3D = MeshInstance3D.new()
		copy.mesh = figure.bake_mesh_from_current_skeleton_pose()
		for i: int in copy.mesh.get_surface_count():
			copy.mesh.surface_set_material(i, figure.mesh.surface_get_material(i))
		whole.add_child(copy)
	whole.transform = _figures()[0].global_transform
	return whole


## Turns the legs the way they walk. The torso twists back to the target, so with the weapon up the legs may
## also walk backwards, whichever twists it less.
func _turn(velocity: Vector2, delta: float) -> void:
	var facing: float = _operator.facing()
	var wanted: float = rotation.y
	if _operator.stance == Operator.Stance.PRONE:
		_backwards = velocity.dot(Vector2(-sin(facing), -cos(facing))) < -0.1
		wanted = facing
	elif velocity.length() > MOVING:
		var travel: float = atan2(-velocity.x, -velocity.y)
		var twist: float = absf(angle_difference(facing + _operator.weapon.side_on, travel))
		# The margin keeps it from changing its mind at every little turn.
		_backwards = _operator.raised > 0.0 and twist > PI / 2.0 + (-0.15 if _backwards else 0.15)
		wanted = travel + (PI if _backwards else 0.0)
	else:
		_turning = absf(angle_difference(rotation.y, facing)) > (0.05 if _turning else TWIST)
		if _turning:
			wanted = facing
	rotation.y = rotate_toward(rotation.y, wanted, TURN_SPEED * delta)


## The clips that fit what the operator is doing: one for the legs, one for the torso.
func _clips(speed: float) -> Array[StringName]:
	if _operator.health.state != HealthComponent.State.UP:
		return [&"fall", &"fall"]
	if _operator.is_getting_up():
		return [&"get_up", &"get_up"]
	if _operator.used_seconds > 0.0:
		return [&"help", &"help"]
	if _operator.talk and speed < MOVING:
		return [&"idle", &"talk"]
	if speed < MOVING:
		match _operator.stance:
			Operator.Stance.PRONE:
				return [&"prone", &"prone"]
			Operator.Stance.CROUCH:
				return [&"crouch", &"idle"]
		return [&"idle", &"idle"]
	if _operator.stance == Operator.Stance.PRONE:
		return [&"crawl", &"crawl"]
	# Crouched, it's the same walk: Posture brings the hips down and the knees bend.
	if speed < RUNNING:
		return [&"walk", &"walk"]
	return [&"run" if speed < SPRINTING else &"sprint", &"run"]


func _play(clips: Array[StringName], speed: float) -> void:
	for i: int in 2:
		var player: AnimationPlayer = [_legs, _torso][i]
		var clip: StringName = clips[i]
		if player.current_animation != clip and player.assigned_animation != clip:
			# Every walking clip starts on the same foot, so carry on from the same point of the stride.
			var phase: float = 0.0
			if player.is_playing() and player.assigned_animation in PACE and clip in PACE:
				phase = player.current_animation_position / player.current_animation_length
			player.play(clip, BLEND_SECONDS)
			player.seek(THROW_FROM_SECONDS if clip == &"throw" else phase * player.current_animation_length)
		player.speed_scale = THROW_SPEED if clip == &"throw" else speed / PACE[clips[0]] if clips[0] in PACE else 1.0
		if _backwards and clips[0] in PACE and clip != &"throw":
			player.speed_scale *= -1.0


## Copies of the clips that move only these bones.
static func _only(bones: Array[StringName]) -> AnimationLibrary:
	var library: AnimationLibrary = AnimationLibrary.new()
	for clip: StringName in CLIPS:
		var animation: Animation = CLIPS[clip].get_animation(CLIPS[clip].get_animation_list()[0]).duplicate()
		for track: int in range(animation.get_track_count() - 1, -1, -1):
			if animation.track_get_path(track).get_concatenated_subnames() not in bones:
				animation.remove_track(track)
			elif animation.track_get_type(track) == Animation.TYPE_POSITION_3D:
				for key: int in animation.track_get_key_count(track):
					var at: Vector3 = animation.track_get_key_value(track, key)
					animation.track_set_key_value(track, key, at + Vector3.DOWN * HOVER.get(clip, 0.0))
		animation.loop_mode = Animation.LOOP_NONE if clip in PLAYED_ONCE else Animation.LOOP_LINEAR
		library.add_animation(clip, animation)
	return library


## Closes the fingers the way the idle clip holds its rifle.
func _grip() -> void:
	var idle: Animation = CLIPS[&"idle"].get_animation(CLIPS[&"idle"].get_animation_list()[0])
	for track: int in idle.get_track_count():
		var bone: StringName = idle.track_get_path(track).get_concatenated_subnames()
		var index: int = _skeleton.find_bone(bone)
		if index >= 0 and bone not in LEGS and bone not in TORSO and idle.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			_skeleton.set_bone_pose_rotation(index, idle.rotation_track_interpolate(track, 0.0))
