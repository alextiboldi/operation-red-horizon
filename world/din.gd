class_name Din
extends Node3D
## A machine so loud that footsteps and suppressed shots next to it go unheard. It stops when its power is cut.

## The share of its usual distance that a quiet sound still carries right next to the machine.
const LEFT: float = 0.2

## Past this it covers nothing. Up to half of it, it covers as much as it can.
var reach_m: float = 24.0
var is_on: bool = true:
	set(value):
		is_on = value
		if _loop and not is_on:
			_loop.stop()

var _loop: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("dins")
	_loop = Sounds.loop(self, &"machinery", reach_m * 1.6)


## How much of its usual distance a quiet sound carries to or from this point, from 0 to 1.
static func left_at(point: Vector3, tree: SceneTree) -> float:
	var least: float = 1.0
	for din: Din in tree.get_nodes_in_group("dins"):
		if din.is_on:
			least = minf(least, lerpf(LEFT, 1.0, smoothstep(din.reach_m * 0.5, din.reach_m, din.global_position.distance_to(point))))
	return least
