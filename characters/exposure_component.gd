class_name ExposureComponent
extends Node
## How easy its operator is to see, whoever is looking: by its stance, how it moves, the light on it, and
## whether it lies still in mud or foliage. Only the squad has to hide, so guards don't work theirs out.

const EVERY_TICKS: int = 6
const STANCES: Dictionary[Operator.Stance, float] = {
	Operator.Stance.STAND: 1.0, Operator.Stance.CROUCH: 0.65, Operator.Stance.PRONE: 0.4}
## What's left in the dark, and lying still in mud or foliage.
const IN_THE_DARK: float = 0.25
const HIDDEN: float = 0.12
const STANDING_STILL: float = 0.85
const SPRINTING: float = 1.3
const HIDES_AFTER_SECONDS: float = 1.0
const STILL_M_PER_S: float = 0.1
const FOLLOWING: float = 0.15

## From 0 to 1.
var light: float = 1.0
var is_hidden: bool = false
## Set for squadmates whom the computer steers. They're never easier to see than this one, and much harder on
## top, so nobody gets caught because of someone they can't control. Right next to a guard, they still are.
var follows: ExposureComponent
## 1 is someone walking upright in broad daylight.
var value: float = 1.0

var _still_seconds: float = 0.0
var _turn: int = Turns.take(&"exposure")
var _climate: Climate
var _point: PhysicsPointQueryParameters3D = PhysicsPointQueryParameters3D.new()

@onready var _operator: Operator = get_parent()


func _ready() -> void:
	set_physics_process(_operator.side == Operator.SQUAD)
	_climate = Climate.of(self)
	_point.collision_mask = HidingPlace.CAMOUFLAGE
	_point.collide_with_areas = true
	_point.collide_with_bodies = false


func _physics_process(delta: float) -> void:
	_still_seconds = _still_seconds + delta if _operator.velocity.length() < STILL_M_PER_S else 0.0
	# Not all on the same tick.
	if Turns.is_up(_turn, EVERY_TICKS):
		_measure()


func _measure() -> void:
	var middle: Vector3 = _operator.middle()
	light = _climate.light_at(middle) if _climate else 1.0
	_point.position = middle
	is_hidden = (_operator.stance == Operator.Stance.PRONE and _still_seconds > HIDES_AFTER_SECONDS
			and not _operator.get_world_3d().direct_space_state.intersect_point(_point, 1).is_empty())
	value = STANCES[_operator.stance] * lerpf(IN_THE_DARK, 1.0, light)
	if is_hidden:
		value *= HIDDEN
	elif _operator.is_sprinting:
		value *= SPRINTING
	elif _still_seconds > 0.0:
		value *= STANDING_STILL
	if follows:
		value = minf(value, follows.value) * FOLLOWING
