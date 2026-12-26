extends Node3D
## Two legs that lie along the barrel, and fold out when whoever holds the weapon lies down.

const FOLDS_PER_SECOND: float = 6.0

## Null in the gunsmith's window, where nobody holds it.
@onready var _weapon: WeaponComponent = get_parent().get_parent() as WeaponComponent
@onready var _legs: Node3D = $Legs


func _process(delta: float) -> void:
	var is_out: bool = _weapon != null and (_weapon.get_parent() as Operator).stance == Operator.Stance.PRONE
	_legs.rotation.x = move_toward(_legs.rotation.x, 0.0 if is_out else PI / 2.0, FOLDS_PER_SECOND * delta)
