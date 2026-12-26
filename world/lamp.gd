class_name Lamp
extends Node3D
## A light that gives away whoever stands in it.

const WORLD: int = 1
## What Red Horizon's lights look like: cold ones over doors and yards, and warm ones where people live.
const COLD: Color = Color(0.62, 0.9, 1.0)
const WARM: Color = Color(1.0, 0.62, 0.3)
const HALO_M: float = 2.6
const BEAM_SIDES: int = 12

@export var reach_m: float = 12.0
## How well lit someone right next to it is, from 0 to 1.
@export var strength: float = 0.9
@export var color: Color = COLD
## Whether it has power. A pulse can keep it dark all the same.
@export var is_on: bool = true:
	set(value):
		is_on = value
		if is_on:
			add_to_group(&"electric")
		else:
			remove_from_group(&"electric")
		feel_power()

static var _halos: Dictionary[String, Mesh] = {}

## It only shines this far around its own forward direction, so PI is every side.
var cone: float

## Everything that vanishes when it goes out is below this.
var _light: Light3D


func _init(cone_: float = PI) -> void:
	cone = cone_
	_light = OmniLight3D.new() if cone == PI else SpotLight3D.new()
	add_child(_light, false, INTERNAL_MODE_FRONT)


func _ready() -> void:
	add_to_group("lamps")
	if is_on:
		add_to_group(&"electric")
	_light.set_param(Light3D.PARAM_RANGE, reach_m)
	_light.light_energy = strength * 3.4
	if cone < PI:
		_light.set_param(Light3D.PARAM_SPOT_ANGLE, rad_to_deg(cone))
		# Nearly as bright at its end as at its start, and all the way to its edge, so that everybody sees where that is.
		_light.set_param(Light3D.PARAM_ATTENUATION, 0.0)
		_light.set_param(Light3D.PARAM_SPOT_ATTENUATION, 5.0)
		_light.light_energy *= 2.5
	_light.light_color = color
	_draw(halo(color, HALO_M))


## A beam that can be seen in the haze, from a point next to the lamp along `way`, and so wide at its end.
func shine(from: Vector3, way: Vector3, radius: float) -> void:
	var drawing: SurfaceTool = SurfaceTool.new()
	drawing.begin(Mesh.PRIMITIVE_TRIANGLES)
	var turn: Basis = Basis(Quaternion(Vector3.FORWARD, way.normalized()))
	for i: int in BEAM_SIDES:
		var ring: Array[Vector3] = []
		for k: int in 2:
			ring.append(turn * Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + k) / BEAM_SIDES))
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i]:
			drawing.set_normal(ring[corner.x])
			drawing.set_color(Color(color, 0.62 * (1.0 - corner.y)))
			var wide: float = lerpf(0.14, radius, corner.y)
			drawing.set_uv(Vector2(wide, 0.0))
			drawing.set_uv2(Vector2.RIGHT)
			drawing.add_vertex(from + way * corner.y + ring[corner.x] * wide)
	_draw(drawing.commit())


func _draw(mesh: Mesh) -> void:
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = preload("res://look/halo.tres")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 110.0
	_light.add_child(view)


## Lights up when it has power, and goes dark without.
func feel_power() -> void:
	_light.visible = is_on and not (is_inside_tree() and Pulse.covers(global_position))


## A round glow, so far to every side.
static func halo(color_: Color, reach: float) -> Mesh:
	var key: String = "%s %s" % [color_, reach]
	if key not in _halos:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 1, 0) * reach, Vector3(1, 1, 0) * reach, Vector3(1, -1, 0) * reach, Vector3(-1, -1, 0) * reach])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(color_, 0.0), Color(color_, 0.0), Color(color_, 0.0), Color(color_, 0.0)])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# It turns toward the camera, so it needs room all around.
		mesh.custom_aabb = AABB(-Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
		_halos[key] = mesh
	return _halos[key]


## What it adds there, from 0 to 1. Walls stop it.
func light_at(point: Vector3) -> float:
	var distance: float = global_position.distance_to(point)
	if not _light.visible or distance >= reach_m or (-global_basis.z).angle_to(point - global_position) > cone:
		return 0.0
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, point, WORLD)
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return 0.0
	return strength * (1.0 - pow(distance / reach_m, 2.0))
