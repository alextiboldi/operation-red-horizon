class_name Sabotage
extends Objective
## A fuel tank or something else to blow up, with a charge, a mortar strike, or whatever else goes bang. It can have a
## deadline.

const PLACE_SECONDS: float = 2.0
const TOUGHNESS: float = 220.0
## Only an anti-materiel rifle gets through this. Fuel has nothing like it.
const PLATED: int = 10
const BLAST_M: float = 11.0
const BLAST_DAMAGE: float = 220.0

## By the clock in the level, or below 0 for no deadline.
@export var deadline_hour: float = -1.0
## How long after the squad's arrival that is, if it depends on it.
@export var leaves_after_hours: float = 0.0
@export var lost_text: String = "The tankers left with the fuel."
@export var won_text: String = "The fuel is gone."

var _hours_left: float = INF
var _kind: Taggable.Kind
var _thing: Thing

@onready var _climate: Climate = Climate.of(self)


class Thing:
	extends Device

	## How far from the corners the charge stays, because some things are round.
	const EDGE_M: float = 0.9

	var charge: Charge
	var _half: Vector3

	func _init(model: String, thing_kind: Taggable.Kind) -> void:
		var size: Vector3 = Prop.mesh_of(model).get_aabb().size
		if model in Prop.POSTS:
			size = Vector3(Prop.POSTS[model] * 2.0, size.y, Prop.POSTS[model] * 2.0)
		_half = Vector3(size.x, 0.0, size.z) / 2.0
		super(model, size, TOUGHNESS, "place a charge", PLACE_SECONDS, thing_kind)
		_switch.size = _half * 2.0
		health.armour = 0 if thing_kind == Taggable.Kind.FUEL else PLATED

	func _on_used(by: Operator) -> void:
		_switch.enabled = false
		charge = Charge.new()
		charge.clear_m = BLAST_M
		add_child(charge)
		# On the side they're standing at.
		var from: Vector3 = to_local(by.global_position)
		var past: Vector3 = from - from.clamp(-_half, _half)
		var out: Vector3 = Vector3(signf(past.x), 0.0, 0.0) if absf(past.x) > absf(past.z) else Vector3(0.0, 0.0, signf(past.z))
		var along: Vector3 = (_half - Vector3.ONE * EDGE_M).maxf(0.0) * (Vector3.ONE - out.abs())
		charge.position = out * (_half + Vector3.ONE * 0.04) + from.clamp(-along, along) + Vector3.UP * 1.1
		charge.basis = Basis(Quaternion(Vector3.UP, out))
		charge.went_off.connect(func() -> void: health.take_damage(INF))


## `model` is one of the props.
func _init(model: String = "water_tank", kind: Taggable.Kind = Taggable.Kind.FUEL) -> void:
	_kind = kind
	_thing = Thing.new(model, kind)


func _ready() -> void:
	if not title:
		title = "Blow up the fuel"
	add_child(_thing)
	_thing.stopped.connect(_blow_up)


func begin() -> void:
	if leaves_after_hours > 0.0:
		deadline_hour = fposmod(_climate.hour + leaves_after_hours, 24.0)


func note() -> String:
	return "Until %d:%02d" % [int(deadline_hour), roundi(fmod(deadline_hour, 1.0) * 60.0)] if state == State.OPEN and deadline_hour >= 0.0 else ""


func icon() -> Texture2D:
	return Markers.ICONS[_kind]


func _physics_process(_delta: float) -> void:
	if state != State.OPEN or deadline_hour < 0.0 or not _climate:
		return
	var left: float = fposmod(deadline_hour - _climate.hour, 24.0)
	# Once the clock passes the deadline, almost a whole day is left until the next one.
	if left > _hours_left + 12.0:
		lose(lost_text)
	_hours_left = left


func _blow_up() -> void:
	win(won_text)
	_thing.vanish()
	if is_instance_valid(_thing.charge):
		# Something else was faster.
		_thing.charge.queue_free()
	Explosion.set_off(self, global_position + Vector3.UP, BLAST_M, BLAST_DAMAGE)
