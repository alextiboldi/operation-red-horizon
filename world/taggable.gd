class_name Taggable
extends Node3D
## Something worth marking on the screen: a guard, an alarm, a generator. The mark sits where this node is, and
## goes away when its guard dies or its device breaks.

enum Kind { GUARD, SNIPER, HEAVY, OFFICER, ALARM, GENERATOR, INTEL, FUEL, WEAK_SPOT, RADAR, CARGO, HELICOPTER, JAMMER, SENTINEL }

@export var kind: Kind = Kind.GUARD

var is_tagged: bool = false


func _ready() -> void:
	add_to_group("taggables")
	if get_parent() is Operator:
		(get_node("../HealthComponent") as HealthComponent).died.connect(clear)


func clear() -> void:
	is_tagged = false
	remove_from_group("taggables")


## The part of it that has to be in view.
func target() -> Vector3:
	return (get_parent() as Operator).middle() if get_parent() is Operator else global_position
