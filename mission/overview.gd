class_name Overview
extends Camera3D
## Looks at a level from a distance before anyone goes in, and never quite keeps still. With somebody standing in front of
## it, it moves less and looks up more.

const SWAY_M: float = 5.0
const SWAY_SECONDS: float = 46.0
const SWAY_BEHIND_M: float = 0.45
const TILT_BEHIND: float = deg_to_rad(8.5)

## Until the level says where to look from, it looks at nothing in particular.
var from: Vector3 = Vector3(0.0, 40.0, 80.0)
var toward: Vector3

## What's there only for this camera.
var foreground: Node3D

var _seconds: float = 0.0


func _process(delta: float) -> void:
	_seconds += delta
	var aside: Vector3 = (toward - from).cross(Vector3.UP).normalized()
	position = from + aside * sin(_seconds * TAU / SWAY_SECONDS) * (SWAY_BEHIND_M if foreground else SWAY_M)
	look_at(get_parent_node_3d().to_global(toward))
	if foreground:
		rotate_object_local(Vector3.RIGHT, TILT_BEHIND)
		foreground.visible = current


## Puts the squad in front of it.
func stand_behind(squad: Squad) -> void:
	var lookout: Lookout = Lookout.new()
	lookout.hide()
	get_parent().add_child(lookout)
	lookout.position = from
	lookout.rotation.y = atan2(from.x - toward.x, from.z - toward.z)
	lookout.translate_object_local(Lookout.AT)
	await lookout.build(squad)
	foreground = lookout
	# From here on it starts where ui/cover.webp was taken, so that picture can dissolve into this one.
	_seconds = 0.0
