class_name Charge
extends Node3D
## Explosives on a timer. The beeps come faster and faster, and everyone who can runs.

signal went_off

const SECONDS: float = 5.0
## One on the ground is a larger one, and nothing holds it together.
const GROUND_RADIUS_M: float = 7.0
const GROUND_DAMAGE: float = 250.0
## Better a little further than just far enough.
const MARGIN_M: float = 1.5
const WAYS_OUT: int = 12

var radius_m: float = 5.0
var damage: float = 170.0
## How far away nothing can happen to anyone, not even if what it's on blows up as well.
var clear_m: float = 5.0
var left: float = SECONDS
## Lies on the ground without a sound until somebody sets it off. Only the squad knows about it.
var waits: bool = false:
	set(value):
		waits = value
		radius_m = GROUND_RADIUS_M
		damage = GROUND_DAMAGE
		clear_m = GROUND_RADIUS_M
## Who laid it.
var by: Operator

var _until_beep: float = 0.0


## The charge that's too close to this place, or null: one that's about to go off, or one that waits.
static func threatening(at: Vector3, tree: SceneTree, that_waits: bool = false) -> Charge:
	for charge: Charge in tree.get_nodes_in_group("charges"):
		if charge.waits == that_waits and charge.global_position.distance_to(at) < charge.clear_m + MARGIN_M:
			return charge
	return null


func _ready() -> void:
	add_to_group("charges")
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = Prop.mesh_of("breaching_charge")
	add_child(view)


## Places all around it that are far enough away, those closest to `from` first.
func ways_out(from: Vector3) -> Array[Vector3]:
	var away: Vector3 = ((from - global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	if away.is_zero_approx():
		away = Vector3.FORWARD
	var places: Array[Vector3] = []
	for i: int in WAYS_OUT:
		# Straight on first, and then further and further to both sides.
		var turn: float = TAU / WAYS_OUT * ceili(i / 2.0) * (1.0 if i % 2 else -1.0)
		places.append(global_position + away.rotated(Vector3.UP, turn) * (clear_m + MARGIN_M * 2.0))
	return places


## Right now, if it waited for that.
func set_off() -> void:
	left = 0.0
	waits = false


func _physics_process(delta: float) -> void:
	if waits:
		return
	left -= delta
	_until_beep -= delta
	if left <= 0.0:
		Explosion.set_off(self, global_position, radius_m, damage)
		went_off.emit()
		queue_free()
	elif _until_beep <= 0.0:
		_until_beep = 0.12 + left * 0.17
		Sounds.play(self, &"beep_charge", global_position)
