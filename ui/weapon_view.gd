class_name WeaponView
extends SubViewportContainer
## A weapon from the side, or a drone, in a small world of its own, turning a little so its shape shows.

const FOV: float = 16.0
## Most weapons appear at the same scale: this much fits into the whole width. Only the longest ones are further away.
const WIDTH_M: float = 1.55
const ROOM: float = 1.1
## Drones are anything between 20 cm and more than a metre wide, so each of them fills the picture. The ruler tells them apart.
const DRONE_WIDTH_M: float = 0.42
const DRONE_ROOM: float = 1.5
## Each of them turns its nose toward the camera, and shows its back and its belly by turns.
const DRONE_YAW: float = 0.75
const DRONE_TILT: float = -0.12
const DRONE_NODS: float = 0.42
const MOVES_PER_SECOND: float = 9.0
const SWAY: float = 0.32
const SWAYS_PER_SECOND: float = 0.5

## So much of its right side is behind something else.
var covered_px: float = 0.0

var _bench: ColorRect = ColorRect.new()
var _world: SubViewport = SubViewport.new()
var _camera: Camera3D = Camera3D.new()
var _stand: Node3D = Node3D.new()
var _seconds: float = 0.0
var _long_m: float = 0.0
var _least_m: float = WIDTH_M
var _wide_m: float = WIDTH_M
var _is_drone: bool = false


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bench.show_behind_parent = true
	_bench.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bench.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bench.material = ShaderMaterial.new()
	(_bench.material as ShaderMaterial).shader = preload("res://ui/bench.gdshader")
	add_child(_bench)
	_world.own_world_3d = true
	_world.transparent_bg = true
	_world.msaa_3d = Viewport.MSAA_4X
	add_child(_world)
	var surroundings: Environment = Environment.new()
	surroundings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.ambient_light_color = Color(0.75, 0.82, 0.95)
	surroundings.ambient_light_energy = 2.4
	_camera.environment = surroundings
	_camera.fov = FOV
	_world.add_child(_camera)
	# From above and in front, and two from behind for the edges, one of them red.
	for one: Array in [[Vector3(-0.8, 1.1, 0.0), Color(1.0, 0.96, 0.9), 5.6], [Vector3(-1.1, -2.2, 0.0), Color(0.7, 0.92, 1.0), 4.0], [Vector3(0.5, -1.9, 0.0), Color(1.0, 0.32, 0.2), 3.0]] as Array[Array]:
		var light: DirectionalLight3D = DirectionalLight3D.new()
		light.rotation = one[0]
		light.light_color = one[1]
		light.light_energy = one[2]
		_world.add_child(light)
	_world.add_child(_stand)


func show_weapon(data: WeaponData) -> void:
	var model: Node3D = Gunsmith.assemble(data)
	_put(model, false)
	var front: float = (model.get_node("Muzzle") as Node3D).position.z
	var butt: Node3D = model.get_node_or_null("Butt")
	var back: float = butt.position.z if butt else 0.05
	model.position = Vector3(0.0, -0.06, -(front + back) / 2.0)
	_long_m = back - front


## Nothing at all for an empty name.
func show_drone(kind: StringName, module: StringName) -> void:
	if not kind:
		_put(Node3D.new(), true)
		return
	var model: Node3D = Drone.model_of(kind, module)
	_put(model, true)
	var box: AABB = (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_aabb()
	model.position = -box.get_center()
	_long_m = box.get_longest_axis_size() * DRONE_ROOM


func _put(model: Node3D, is_drone: bool) -> void:
	for old: Node in _stand.get_children():
		old.queue_free()
	_stand.add_child(model)
	_is_drone = is_drone
	_least_m = DRONE_WIDTH_M if is_drone else WIDTH_M


func _process(delta: float) -> void:
	_seconds += delta
	_wide_m = lerpf(_wide_m, maxf(_least_m, _long_m * ROOM * size.x / maxf(size.x - covered_px, 1.0)), 1.0 - exp(-MOVES_PER_SECOND * delta))
	(_bench.material as ShaderMaterial).set_shader_parameter("size_px", size)
	(_bench.material as ShaderMaterial).set_shader_parameter("wide_m", _wide_m)
	_stand.rotation.y = sin(_seconds * SWAYS_PER_SECOND * TAU / 2.0) * SWAY + (DRONE_YAW if _is_drone else 0.0)
	_stand.rotation.z = DRONE_TILT + sin(_seconds * SWAYS_PER_SECOND * TAU / 3.0) * DRONE_NODS if _is_drone else -0.1
	var wide: float = size.x / maxf(size.y, 1.0)
	_camera.position = Vector3(_wide_m / wide / 2.0 / tan(deg_to_rad(FOV) / 2.0), 0.0, -covered_px / 2.0 * _wide_m / maxf(size.x, 1.0))
	_camera.rotation.y = PI / 2.0
