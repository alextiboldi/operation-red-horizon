class_name Flashes
extends Marks
## Muzzle flashes, and the light of the latest one on whatever is around it.

const LIT_M: float = 7.0

var _light: OmniLight3D


func _ready() -> void:
	super()
	_light = OmniLight3D.new()
	_light.omni_range = LIT_M
	_light.light_color = Color(1.0, 0.72, 0.4)
	_light.light_energy = 2.6
	_light.hide()
	add_child(_light)


func add(at: Vector3, normal: Vector3, scale_: float = 1.0) -> void:
	super(at, normal, scale_)
	_light.position = to_local(at + normal * 0.3)
	_light.visible = Settings.quality > 0


func _process(delta: float) -> void:
	super(delta)
	if not is_processing():
		_light.hide()
