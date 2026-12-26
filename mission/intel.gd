class_name Intel
extends Objective
## A core full of data to take. When the alarm goes off, the guards start to wipe it.

const TAKE_SECONDS: float = 2.0
const LISTENS_EVERY_TICKS: int = 20

@export var burn_seconds: float = 120.0

var _burn_left: float = INF
var _spot: Usable = Usable.new()
var _tag: Taggable = Taggable.new()
var _case: Node3D

@onready var _garrison: Garrison = Garrison.of(self)


func _ready() -> void:
	if not title:
		title = "Take the data core"
	_case = Prop.create("intel_case")
	add_child(_case)
	_spot.action = "take the data"
	_spot.seconds = TAKE_SECONDS
	_spot.tag = _tag
	_spot.used.connect(func(_by: Operator) -> void: win("The data is ours."))
	add_child(_spot)
	_tag.kind = Taggable.Kind.INTEL
	_tag.position.y = 0.5
	add_child(_tag)
	settled.connect(_on_settled)


func note() -> String:
	return "Wiped in " + clock(_burn_left) if state == State.OPEN and _burn_left < INF else ""


func icon() -> Texture2D:
	return preload("res://ui/icons/cpu.svg")


func _physics_process(delta: float) -> void:
	if state != State.OPEN:
		return
	_burn_left -= delta
	if _burn_left <= 0.0:
		lose("The guards wiped the data.")
	elif _burn_left == INF and Engine.get_physics_frames() % LISTENS_EVERY_TICKS == 0 and _garrison and _garrison.is_alarm_ringing():
		_burn_left = burn_seconds


func _on_settled() -> void:
	_spot.enabled = false
	_tag.clear()
	_case.hide()
	if state == State.LOST:
		SignalBus.exploded.emit(global_position, 0.6)
