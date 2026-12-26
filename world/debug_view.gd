class_name DebugView
extends MeshInstance3D
## Makes the guards' world visible: a ring for every sound, as wide as it carries, and where each guard looks,
## greener or redder by how sure it is of someone. F3 shows and hides it, but not in the players' build.

const SECONDS: float = 1.0
const POINTS: int = 48
const LOOK_M: float = 12.0

## The sounds of the last second: where, and how far each carries.
var rings: Array[Vector4] = []

var _ages: PackedFloat32Array = []


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	mesh = ImmediateMesh.new()
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.no_depth_test = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_override = paint
	SignalBus.sound_made.connect(_on_sound_made)


func _unhandled_key_input(event: InputEvent) -> void:
	if OS.is_debug_build() and (event as InputEventKey).keycode == KEY_F3 and event.is_pressed() and not event.is_echo():
		visible = not visible


func _process(delta: float) -> void:
	for i: int in range(rings.size() - 1, -1, -1):
		_ages[i] += delta
		if _ages[i] > SECONDS:
			_ages.remove_at(i)
			rings.remove_at(i)
	var lines: ImmediateMesh = mesh
	lines.clear_surfaces()
	if not is_visible_in_tree():
		return
	var guards: Array[Node] = get_tree().get_nodes_in_group(Operator.ENEMY)
	if rings.is_empty() and guards.is_empty():
		return
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for i: int in rings.size():
		var middle: Vector3 = Vector3(rings[i].x, rings[i].y + 0.1, rings[i].z)
		lines.surface_set_color(Color(1.0, 0.8, 0.3, 1.0 - _ages[i] / SECONDS))
		for point: int in POINTS:
			for end: int in 2:
				lines.surface_add_vertex(middle + Vector3.RIGHT.rotated(Vector3.UP, TAU * (point + end) / POINTS) * rings[i].w)
	for guard: Operator in guards:
		var eye: Transform3D = guard.sight(true)
		var sure: float = 0.0
		for senses: DetectionComponent in guard.find_children("*", "DetectionComponent", false, false):
			sure = 0.0 if senses.noticed.is_empty() else senses.noticed.values().max()
		lines.surface_set_color(Color(0.4, 1.0, 0.4).lerp(Color(1.0, 0.2, 0.2), sure))
		for side: float in [-1.0, 1.0] as Array[float]:
			lines.surface_add_vertex(eye.origin)
			lines.surface_add_vertex(eye.origin - eye.basis.z.rotated(Vector3.UP, side * DetectionComponent.CONE_ANGLE) * LOOK_M)
	lines.surface_end()


func _on_sound_made(at: Vector3, radius: float, _maker: Operator) -> void:
	rings.append(Vector4(at.x, at.y, at.z, radius))
	_ages.append(0.0)
