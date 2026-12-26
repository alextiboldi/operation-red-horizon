class_name LaserBeam
extends MeshInstance3D
## The beam of a laser, from its lens to whatever the weapon points at, and the spot it makes there. Only night vision shows
## it, so guards never see it.

const REACH_M: float = 120.0
## The spot stays this large on the screen, however far away it is.
const SPOT: float = 0.0045
const THICK_M: float = 0.006
## Where the light comes out, seen from the laser.
const LENS: Vector3 = Vector3(-0.017, 0.001, -0.055)

## Null in the gunsmith's window, where nobody holds it.
@onready var _weapon: WeaponComponent = get_parent().get_parent().get_parent() as WeaponComponent
@onready var _climate: Climate = Climate.of(self)
@onready var _spot: MeshInstance3D = $Spot


func _process(_delta: float) -> void:
	var operator: Operator = _weapon.get_parent() if _weapon else null
	visible = operator != null and operator.raised >= 1.0 and _climate != null and _climate.view != null and _climate.view.night_vision
	if not visible:
		return
	var eye: Transform3D = operator.sight(true)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye.origin, eye.origin - eye.basis.z * REACH_M, Bullet.STOPPED_BY, _weapon.own)
	ray.collide_with_areas = true
	var from: Vector3 = (get_parent() as Node3D).to_global(LENS)
	var end: Vector3 = get_world_3d().direct_space_state.intersect_ray(ray).get("position", ray.to)
	var camera: Camera3D = get_viewport().get_camera_3d()
	global_transform = Transform3D(Basis.looking_at(end - from, eye.basis.y) * Basis.from_scale(Vector3(THICK_M, THICK_M, from.distance_to(end))), (from + end) / 2.0)
	_spot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * SPOT * (camera.global_position.distance_to(end) if camera else 1.0)), end)
