class_name Spotter
extends RefCounted
## Tags what someone looks at through binoculars or a drone's camera for long enough.

signal tagged(tag: Taggable)
## Somebody else decides whether that counts. See `asks`.
signal asked(tag: Taggable)

const SECONDS: float = 0.35
const REACH_M: float = 450.0
## Something this close to its own surface still counts as in view, such as a box on a wall.
const DEPTH_M: float = 0.6

## Whoever plays with friends asks the room, and asks again for as long as nothing comes of it.
var asks: bool = false

var _looked: Dictionary[Taggable, float] = {}
var _asked: Array[Taggable] = []


## `angle` is how far from the middle of the picture something may be, in radians, and `is_clear` says whether nothing is
## in between from one point to another.
func look(camera: Camera3D, angle: float, is_clear: Callable, delta: float) -> void:
	var eye: Vector3 = camera.global_position
	var still_looking: Dictionary[Taggable, float] = {}
	for tag: Taggable in camera.get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and tag in _asked:
			_asked.erase(tag)
			tagged.emit(tag)
		var to: Vector3 = tag.target() - eye
		if tag.is_tagged or to.length() > REACH_M or (-camera.global_basis.z).angle_to(to) > angle:
			continue
		if not is_clear.call(eye, tag.target().move_toward(eye, DEPTH_M)):
			continue
		still_looking[tag] = _looked.get(tag, 0.0) + delta
		if still_looking[tag] < SECONDS:
			continue
		if asks:
			still_looking[tag] = 0.0
			if tag not in _asked:
				_asked.append(tag)
			asked.emit(tag)
		else:
			tag.is_tagged = true
			tagged.emit(tag)
	_looked = still_looking
