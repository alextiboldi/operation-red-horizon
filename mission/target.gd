class_name Target
extends Objective
## An officer to capture, or else to kill. At the first sign of trouble they run for their car. Without one, they stay
## where they are.

const CAPTURE_SECONDS: float = 1.5
const AT_THE_CAR_M: float = 3.0
## Out of everyone's way.
const GONE: Vector3 = Vector3(0.0, -400.0, 0.0)

var officer: Operator
## What everyone calls them.
var rank: String = "officer"
## Where their car is, in the world, and the car itself, which leaves with them.
var car: Vector3 = Vector3.INF
var car_model: Node3D
var is_captured: bool = false

var _is_running: bool = false
var _spot: Usable = Usable.new()

@onready var _mind: EnemyAI = officer.get_node("EnemyAI")


func _ready() -> void:
	if not title:
		title = "Capture or kill the %s" % rank
	_mind.holds_post = car == Vector3.INF
	_spot.action = "capture the %s" % rank
	_spot.seconds = CAPTURE_SECONDS
	_spot.position.y = 0.9
	_spot.tag = officer.get_node("Tag")
	_spot.used.connect(func(_by: Operator) -> void: _capture())
	officer.add_child(_spot)
	officer.health.died.connect(func() -> void: win("The %s is dead." % rank))
	settled.connect(_on_settled)


func note() -> String:
	return "Running for the car" if state == State.OPEN and _is_running and _mind.is_standing() else ""


## Someone with a car could be anywhere until they're tagged. Without one, they're where this node is.
func place() -> Vector3:
	if (officer.get_node("Tag") as Taggable).is_tagged and officer.global_position.y > GONE.y / 2.0:
		return officer.global_position
	return global_position if car == Vector3.INF else Vector3.INF


func is_about(tag: Taggable) -> bool:
	return officer.is_ancestor_of(tag)


func icon() -> Texture2D:
	return preload("res://ui/icons/star.svg")


func _physics_process(_delta: float) -> void:
	if state != State.OPEN or not _mind.is_standing() or car == Vector3.INF:
		return
	if _mind.state in [EnemyAI.State.SEARCHING, EnemyAI.State.COMBAT] and not _is_running:
		_is_running = true
		_mind.flee_to(car)
	if _is_running and officer.global_position.distance_to(car) < AT_THE_CAR_M:
		lose("The %s got away." % rank)


func _capture() -> void:
	is_captured = true
	win("The %s is captured." % rank)
	officer.health.restrain()


func _on_settled() -> void:
	_spot.enabled = false
	(officer.get_node("Tag") as Taggable).clear()
	if state == State.LOST:
		_drive_off()


func _drive_off() -> void:
	Sounds.play(self, &"truck_engine", car, 6.0)
	officer.remove_from_group(Operator.ENEMY)
	_mind.remove_from_group("guards")
	_mind.garrison.leave(_mind)
	officer.hide()
	officer.global_position += GONE
	officer.process_mode = Node.PROCESS_MODE_DISABLED
	if car_model:
		car_model.hide()
		car_model.position += GONE
