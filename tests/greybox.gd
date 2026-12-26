class_name Greybox
extends NavigationRegion3D
## Grey-box zone: ground, buildings, crates and trees placed from a fixed seed, so every visit and
## every measurement sees the same place.

@export var size_m: float = 300.0
@export var building_count: int = 40
@export var crate_count: int = 160
@export var tree_count: int = 1500
## Trees are drawn in square patches, so the ones behind the camera cost nothing.
@export var tree_patch_m: float = 50.0

var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_random.seed = 4
	_add_box(Vector3(size_m, 1.0, size_m), Vector3(0.0, -0.5, 0.0), Color(0.23, 0.26, 0.2))
	for i: int in building_count:
		var size: Vector3 = Vector3(_random.randf_range(6.0, 16.0), _random.randf_range(3.0, 9.0), _random.randf_range(6.0, 16.0))
		_add_box(size, _random_spot() + Vector3.UP * size.y / 2.0, Color(0.42, 0.42, 0.4))
	for i: int in crate_count:
		var side: float = _random.randf_range(1.0, 1.6)
		_add_box(Vector3.ONE * side, _random_spot() + Vector3.UP * side / 2.0, Color(0.45, 0.36, 0.25))
	_plant_trees()


## Keeps the middle clear, so there is somewhere to stand.
func _random_spot() -> Vector3:
	var half: float = size_m / 2.0 - 8.0
	var spot: Vector3 = Vector3(_random.randf_range(-half, half), 0.0, _random.randf_range(-half, half))
	return spot if spot.length() > 14.0 else spot.normalized() * 14.0


func _add_box(size: Vector3, at: Vector3, color: Color) -> void:
	var block: Block = Block.new()
	block.size = size
	block.color = color
	block.position = at
	add_child(block)


func _add_solid(shape: Shape3D, at: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = at
	add_child(body)
	return body


func _plant_trees() -> void:
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = 0.15
	trunk.bottom_radius = 0.25
	trunk.height = 4.0
	trunk.radial_segments = 8
	trunk.rings = 1
	trunk.material = _paint(Color(0.29, 0.22, 0.16))
	var crown: SphereMesh = SphereMesh.new()
	crown.radius = 1.7
	crown.height = 5.0
	crown.radial_segments = 16
	crown.rings = 10
	crown.material = _paint(Color(0.17, 0.27, 0.16))
	var trunk_shape: CylinderShape3D = CylinderShape3D.new()
	trunk_shape.radius = 0.25
	trunk_shape.height = 4.0

	var patches: Dictionary[Vector2i, Array] = {}
	for i: int in tree_count:
		var spot: Vector3 = _random_spot()
		_add_solid(trunk_shape, spot + Vector3.UP * 2.0)
		var patch: Vector2i = Vector2i((Vector2(spot.x, spot.z) / tree_patch_m).floor())
		if not patches.has(patch):
			patches[patch] = []
		patches[patch].append(spot)
	for spots: Array in patches.values():
		_add_copies(trunk, spots, 2.0)
		_add_copies(crown, spots, 5.5)


func _add_copies(mesh: Mesh, spots: Array, height: float) -> void:
	var copies: MultiMesh = MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = mesh
	copies.instance_count = spots.size()
	for i: int in spots.size():
		var spot: Vector3 = spots[i]
		copies.set_instance_transform(i, Transform3D(Basis.IDENTITY, spot + Vector3.UP * height))
	var view: MultiMeshInstance3D = MultiMeshInstance3D.new()
	view.multimesh = copies
	add_child(view)


func _paint(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
