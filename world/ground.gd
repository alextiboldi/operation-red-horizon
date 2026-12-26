class_name Ground
extends StaticBody3D
## Hills, flat places to build on, and roads. It's cut into patches, so what's behind the camera costs nothing.

const PATCH_M: float = 40.0
const CELL_M: float = 2.0

## Asphalt, trodden earth, mud, or a place where the level's other soil shows.
enum Kind { ROAD, TRACK, MUD, BARE }


## A road, or a path: where it goes, how wide it is, and what it's made of. The ground under it is smoothed out.
class Road:
	var points: PackedVector2Array
	var width: float
	var kind: Kind


## A place that's level, with a soft edge around it.
class Terrace:
	var area: Rect2
	var height: float
	var edge: float

	func height_at(_at: Vector2) -> float:
		return height

	## How far outside it this point is.
	func away(at: Vector2) -> float:
		return at.distance_to(at.clamp(area.position, area.end))


## A way up, level from side to side.
class Ramp:
	extends Terrace
	var from: Vector3
	var to: Vector3
	var width: float

	func height_at(at: Vector2) -> float:
		var start: Vector2 = Vector2(from.x, from.z)
		var way: Vector2 = Vector2(to.x, to.z) - start
		return lerpf(from.y, to.y, clampf((at - start).dot(way) / way.length_squared(), 0.0, 1.0))

	func away(at: Vector2) -> float:
		return maxf(at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(from.x, from.z), Vector2(to.x, to.z))) - width / 2.0, 0.0)


var size_m: float = 240.0
## Height in metres of the untouched land at (x, z).
var land: Callable
## What it's made of: look/land, or look/land_snow.
var paint: Material = preload("res://look/land.tres")
## Tints for it. Those of grey soil change how it looks from place to place.
var soil: Color = Color(1.0, 0.98, 0.95)
var dry_soil: Color = Color(1.0, 0.93, 0.84)
## Steeper than this it's bare rock: 0 is flat, and 1 straight up.
var rock_slope: float = 0.62
## What steps on it sound like.
var surface: StringName = &"grass"
var roads: Array[Road] = []
var terraces: Array[Terrace] = []

var _tint: FastNoiseLite = FastNoiseLite.new()


func road(points: PackedVector2Array, width: float, kind: Kind = Kind.ROAD) -> void:
	var one: Road = Road.new()
	one.points = points
	one.width = width
	one.kind = kind
	roads.append(one)


func level(area: Rect2, height: float, edge: float = 14.0) -> void:
	var one: Terrace = Terrace.new()
	one.area = area
	one.height = height
	one.edge = edge
	terraces.append(one)


func ramp(from: Vector3, to: Vector3, width: float, edge: float) -> void:
	var one: Ramp = Ramp.new()
	one.from = from
	one.to = to
	one.width = width
	one.edge = edge
	terraces.append(one)


func height_at(x: float, z: float) -> float:
	var at: Vector2 = Vector2(x, z)
	var height: float = land.call(x, z)
	for one: Terrace in terraces:
		height = lerpf(one.height_at(at), height, smoothstep(0.0, one.edge, one.away(at)))
	return height


## How far a point is from the middle of the nearest road, in half widths: 1 is its edge.
func off_road(at: Vector2) -> float:
	var nearest: float = INF
	for one: Road in roads:
		nearest = minf(nearest, _along(one, at) / (one.width / 2.0))
	return nearest


## `breathe` gets called between two pieces of work, in case there's a screen that has to catch up.
func build(breathe: Callable = Callable()) -> void:
	set_meta(&"surface", surface)
	_tint.frequency = 0.035
	_tint.seed = 3
	var patches: int = ceili(size_m / PATCH_M)
	for x: int in patches:
		for z: int in patches:
			_add_patch(Vector2(x, z) * PATCH_M - Vector2.ONE * patches * PATCH_M / 2.0)
			if breathe:
				await breathe.call()


func _add_patch(corner: Vector2) -> void:
	var cells: int = roundi(PATCH_M / CELL_M)
	var row: int = cells + 1
	# One more on every side, to tell how the edges slope.
	var wide_row: int = row + 2
	var heights: PackedFloat32Array = []
	for i: int in wide_row * wide_row:
		heights.append(height_at(corner.x + (i % wide_row - 1) * CELL_M, corner.y + (i / wide_row - 1) * CELL_M))
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var colors: PackedColorArray = []
	# How much rock and road there is, and how much mud and other soil. See look/land.gdshader.
	var hard: PackedVector2Array = []
	var soft: PackedVector2Array = []
	for i: int in row * row:
		var at: Vector2 = corner + Vector2(i % row, i / row) * CELL_M
		var here: int = (i / row + 1) * wide_row + i % row + 1
		var slope: Vector3 = Vector3(heights[here - 1] - heights[here + 1], CELL_M * 2.0, heights[here - wide_row] - heights[here + wide_row]).normalized()
		points.append(Vector3(at.x, heights[here], at.y))
		normals.append(slope)
		var tint: float = _tint.get_noise_2dv(at) * 0.5 + 0.5
		colors.append(soil.lerp(dry_soil, smoothstep(0.35, 0.75, tint)))
		var there: Vector4 = _what_lies(at, slope, tint)
		hard.append(Vector2(there.x, there.y))
		soft.append(Vector2(there.z, there.w))
	var corners: PackedInt32Array = []
	for z: int in cells:
		for x: int in cells:
			var i: int = z * row + x
			corners.append_array([i, i + 1, i + row, i + 1, i + row + 1, i + row])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = hard
	arrays[Mesh.ARRAY_TEX_UV2] = soft
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, paint)
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh
	# Everything that needs a shadow stands on the ground. Hills shading each other isn't worth drawing it twice.
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	add_child(collision)


## Rock, road, mud and other soil, each from 0 to 1.
func _what_lies(at: Vector2, normal: Vector3, tint: float) -> Vector4:
	var there: Vector4 = Vector4(smoothstep(rock_slope - 0.12, rock_slope + 0.12, 1.0 - normal.y + (tint - 0.5) * 0.2), 0.0, 0.0, 0.0)
	for one: Road in roads:
		var share: float = 1.0 - smoothstep(0.7, 1.4, _along(one, at) / (one.width / 2.0) + (tint - 0.5) * 0.5)
		if share > 0.0:
			there = there.lerp([Vector4(0, 1, 0, 0), Vector4(0, 0, 0.62, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1)][one.kind], share)
	return there


func _along(one: Road, at: Vector2) -> float:
	var nearest: float = INF
	for i: int in one.points.size() - 1:
		nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, one.points[i], one.points[i + 1])))
	return nearest
