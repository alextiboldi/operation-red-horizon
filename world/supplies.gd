class_name Supplies
extends Node3D
## Something left lying around that helps once: a first aid kit, or a box of ammunition.

enum Kind { FIRST_AID, AMMUNITION }

const SECONDS: float = 1.5
const MODELS: Dictionary[Kind, String] = {Kind.FIRST_AID: "first_aid", Kind.AMMUNITION: "crate_2"}
const ACTIONS: Dictionary[Kind, String] = {Kind.FIRST_AID: "treat your wounds", Kind.AMMUNITION: "take ammunition"}

@export var kind: Kind = Kind.FIRST_AID

var _spot: Usable = Usable.new()


func _ready() -> void:
	add_child(Prop.create(MODELS[kind]))
	_spot.action = ACTIONS[kind]
	_spot.seconds = SECONDS
	_spot.position.y = 0.4
	_spot.used.connect(_on_used)
	if kind == Kind.FIRST_AID:
		_spot.is_wanted_by = func(one: Operator) -> bool: return one.health.is_hurt()
	add_child(_spot)


func _on_used(by: Operator) -> void:
	_spot.enabled = false
	if kind == Kind.FIRST_AID:
		by.health.heal()
		hide()
	else:
		for weapon: WeaponComponent in by.weapons:
			weapon.fill_up()
	Sounds.play(self, &"reload_in", global_position)
