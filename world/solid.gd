class_name Solid
extends StaticBody3D
## Walls, floors, stairs and roofs made of boxes, with pipes, lights and signs on them. However much there is, it's all
## drawn in one go, with the one material that props, weapons and people share too.

## What things are made of: the layers of look/kit. One of these goes into the alpha of a colour. Without, it's concrete.
const CONCRETE: float = 0.0
const SLAB: float = 0.05
const PANELS: float = 0.1
const PLATE: float = 0.15
const RIBBED: float = 0.2
const TREAD: float = 0.25
const TRIMS: float = 0.35
const DECALS: float = 0.4
const STEEL: float = 0.45
## Added to one of those where neither rain nor much light from the sky gets to.
const INDOORS: float = 0.5
## How many metres each layer covers before it repeats.
const LAYER_M: Array[float] = [3.0, 3.0, 2.4, 2.0, 1.5, 1.0, 0.5, 1.0, 1.0, 1.6]

## Strips on the layer TRIMS, from top to bottom.
enum Trim { LIGHT, DASHES, BOLTS, SEAMS, CABLES, PIPE, HAZARD, RAIL, FINS, SLOTS, TYRE, MESH, HOSE, BOXES, LETTERS, EDGE }
## Squares on the layer DECALS, row by row.
enum Sign { GLASS, MAP, TEXT, WARNING, LAMP, FAN, EMBLEM, BUTTONS, HATCH, LOUVRES, EXHAUST, NUMBER, WINDOW_LIT, WINDOW_DARK, DOOR, HOLOGRAM }

const SIDES: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
## Which way a picture on each of those sides runs, from its left to its right and from its top down.
const ACROSS: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.LEFT]
const DOWNWARD: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3.DOWN, Vector3.DOWN]
## Stands for a face without edges. See look/kit.gdshaderinc.
const ENDLESS: Vector2 = Vector2(1000.0, 1000.0)
const THICK: float = 0.2
const STEP_UP: float = 0.2
const FRAME: float = 0.08
const BASE: float = 0.32
const STEP_IN: float = 0.28
const DRUM_SIDES: int = 20
## How far strips and signs stand off from what they're on.
const OFF_M: float = 0.012
const FRAMES: Color = Color(0.16, 0.165, 0.17, PLATE)
## What walls look like from inside.
const LINING: Color = Color(0.4, 0.43, 0.43, PANELS + INDOORS)

var material: Material = preload("res://look/kit.tres")
## The colour of the lights over its doors.
var accent: Color = Color(1.0, 0.25, 0.08)

var _points: PackedVector3Array = []
var _normals: PackedVector3Array = []
var _tangents: PackedFloat32Array = []
var _colors: PackedColorArray = []
var _uvs: PackedVector2Array = []
var _edges: PackedVector2Array = []
var _corners: PackedInt32Array = []


func _ready() -> void:
	_show.call_deferred()


## Once all of it is there.
func _show() -> void:
	if _points.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _edges
	arrays[Mesh.ARRAY_INDEX] = _corners
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh
	add_child(view)


## A box around `at`. Without `solid` it's only for show. `inner` is the side of it that's indoors, if any.
func box(size: Vector3, at: Vector3, color: Color, turn: Basis = Basis.IDENTITY, solid: bool = true, inner: Vector3 = Vector3.ZERO) -> void:
	for side: int in 6:
		var across: Vector3 = turn * ACROSS[side]
		var down: Vector3 = turn * DOWNWARD[side]
		var half: Vector2 = Vector2(absf(size.dot(ACROSS[side])), absf(size.dot(DOWNWARD[side]))) / 2.0
		var paint: Color = color
		if inner and inner == SIDES[side]:
			paint = _indoors(color, side)
		elif SIDES[side] == Vector3.UP and _layer(color) == 0:
			# On a floor, the streaks that rain leaves on walls would look like wood.
			paint.a = SLAB + (INDOORS if is_equal_approx(color.a, INDOORS) else 0.0)
		_quad(at + turn * (SIDES[side] * size / 2.0), across, down, half, Vector2(at.dot(across), at.dot(down)) / LAYER_M[_layer(paint)], half / LAYER_M[_layer(paint)], paint)
	if solid:
		var shape: BoxShape3D = BoxShape3D.new()
		shape.size = size
		_add_shape(shape, Transform3D(turn, at))


## A wall from one point on the ground to another. Each opening is how far along its middle is, how wide it is, and
## where it starts and ends above the ground. Seen from outside, it goes from left to right. If it's `lined`, there's a
## room behind it.
func wall(from: Vector3, to: Vector3, height: float, color: Color, openings: Array[Vector4] = [], thick: float = THICK, lined: bool = false) -> void:
	var way: Vector3 = to - from
	var turn: Basis = Basis(Vector3.UP, atan2(-way.z, way.x))
	var inner: Vector3 = Vector3.FORWARD if lined else Vector3.ZERO
	var cuts: Array[float] = [0.0, way.length()]
	for hole: Vector4 in openings:
		cuts.append(hole.x - hole.y / 2.0)
		cuts.append(hole.x + hole.y / 2.0)
		_frame(from + way.normalized() * hole.x, turn, hole, thick)
	cuts.sort()
	for i: int in cuts.size() - 1:
		# From one edge to the next, the wall is the same all the way: solid, except for the openings in this strip.
		var middle: float = (cuts[i] + cuts[i + 1]) / 2.0
		var holes: Array[Vector4] = openings.filter(func(hole: Vector4) -> bool: return absf(hole.x - middle) < hole.y / 2.0)
		holes.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.z < b.z)
		holes.append(Vector4(0.0, 0.0, height, 0.0))
		var bottom: float = 0.0
		for hole: Vector4 in holes:
			var size: Vector3 = Vector3(cuts[i + 1] - cuts[i], hole.z - bottom, thick)
			if size.x > 0.01 and size.y > 0.01:
				box(size, from + way.normalized() * middle + Vector3.UP * (bottom + hole.z) / 2.0, color, turn, true, inner)
				if bottom == 0.0:
					box(Vector3(size.x, BASE, thick + 0.05), from + way.normalized() * middle + Vector3.UP * BASE / 2.0, Color(color.darkened(0.45), PLATE), turn, false, inner)
			bottom = hole.w


## Steel around an opening, and a light over doors. It's only for show, so nobody gets stuck on it.
func _frame(at: Vector3, turn: Basis, hole: Vector4, thick: float) -> void:
	var tall: float = hole.w - hole.z
	var up: Vector3 = at + Vector3.UP * (hole.z + tall / 2.0)
	for side: float in [-1.0, 1.0] as Array[float]:
		box(Vector3(FRAME, tall, thick + 0.1), up + turn.x * side * (hole.y - FRAME) / 2.0, FRAMES, turn, false)
		if side > 0.0 or hole.z > 0.0:
			box(Vector3(hole.y + 0.1, FRAME, thick + 0.12), up + Vector3.UP * side * (tall - FRAME) / 2.0, FRAMES, turn, false)
		if hole.z < 0.3 and thick > 0.15:
			var over: Vector3 = at + Vector3.UP * (hole.w + 0.1) + turn.z * side * thick / 2.0
			strip(Trim.LIGHT, over - turn.x * hole.y * 0.42, over + turn.x * hole.y * 0.42, 0.07, turn.z * side, accent)


## Steps that start at `from` and climb in the direction of `way` until they're `height` higher.
func stairs(from: Vector3, way: Vector3, height: float, width: float, color: Color) -> void:
	var turn: Basis = Basis(Vector3.UP, atan2(-way.z, way.x))
	var count: int = roundi(height / STEP_UP)
	for i: int in count:
		var top: float = height * (i + 1) / count
		var tall: float = minf(top, STEP_UP * 2.0)
		box(Vector3(STEP_IN + 0.02, tall, width), from + way * (i + 0.5) * STEP_IN + Vector3.UP * (top - tall / 2.0), color, turn)


## Something round that stands on `at`: a tank, a silo, or a chimney that gets narrower toward the top.
func drum(radius: float, height: float, at: Vector3, color: Color, top_radius: float = radius) -> void:
	var scale_: float = LAYER_M[_layer(color)]
	var tilt: Vector3 = Vector3.UP * (radius - top_radius) / height
	var first: int = _points.size()
	for i: int in DRUM_SIDES + 1:
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * i / DRUM_SIDES)
		var across: Vector3 = Vector3.UP.cross(out)
		for top: int in 2:
			var tall: float = height * top
			_points.append(at + out * lerpf(radius, top_radius, top) + Vector3.UP * tall)
			_normals.append((out + tilt).normalized())
			_tangents.append_array([across.x, across.y, across.z, 1.0])
			_colors.append(color)
			# Whole repeats all the way around, so there's no seam.
			_uvs.append(Vector2(float(i) / DRUM_SIDES * maxf(roundf(TAU * radius / scale_), 1.0), -(at.y + tall) / scale_))
			# Its rims are worn like any edge, and its sides have none.
			_edges.append(Vector2(ENDLESS.x, height * (0.5 - top)))
		if i < DRUM_SIDES:
			var here: int = first + i * 2
			_corners.append_array([here, here + 1, here + 3, here, here + 3, here + 2])
	first = _points.size()
	for i: int in DRUM_SIDES:
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * i / DRUM_SIDES) * top_radius
		_add(at + out + Vector3.UP * height, Vector3.UP, Vector3.RIGHT, color.darkened(0.15), Vector2(out.x, out.z) / scale_, ENDLESS)
		if i > 1:
			_corners.append_array([first, first + i, first + i - 1])
	var shape: CylinderShape3D = CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_add_shape(shape, Transform3D(Basis.IDENTITY, at + Vector3.UP * height / 2.0))


## A pipe or a cable from one point to another. Nobody can touch it.
func pipe(from: Vector3, to: Vector3, radius: float, color: Color, sides: int = 7) -> void:
	var way: Vector3 = (to - from).normalized()
	var out: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var scale_: float = LAYER_M[_layer(color)]
	var long: float = from.distance_to(to) / scale_
	var first: int = _points.size()
	for i: int in sides + 1:
		var normal: Vector3 = out.rotated(way, TAU * i / sides)
		var across: Vector3 = way.cross(normal)
		_add(from + normal * radius, normal, across, color, Vector2(float(i) / sides * TAU * radius / scale_, 0.0), ENDLESS)
		_add(to + normal * radius, normal, across, color, Vector2(float(i) / sides * TAU * radius / scale_, -long), ENDLESS)
		if i < sides:
			var here: int = first + i * 2
			_corners.append_array([here, here + 1, here + 3, here, here + 3, here + 2])


## A pitched roof over a house of this size, with its ridge along x, and the walls that close its ends.
func pitched_roof(size: Vector2, base: float, height: float, roof: Color, walls: Color, overhang: float = 0.4) -> void:
	var half: float = size.y / 2.0 + overhang
	var slope: float = atan2(height, size.y / 2.0)
	var length: float = half / cos(slope)
	for side: float in [-1.0, 1.0] as Array[float]:
		var middle: Vector3 = Vector3(0.0, base + height - sin(slope) * length / 2.0 + 0.06, side * cos(slope) * length / 2.0)
		box(Vector3(size.x + overhang * 2.0, 0.12, length), middle, roof, Basis(Vector3.RIGHT, side * slope), true, Vector3.DOWN)
		var end: Array[Vector3] = [Vector3(side * size.x / 2.0, base, -size.y / 2.0), Vector3(side * size.x / 2.0, base, size.y / 2.0), Vector3(side * size.x / 2.0, base + height, 0.0)]
		gable(end, Vector3.RIGHT * side * -THICK, walls)


## A wall in the shape of a triangle, as thick as `depth` says. The side that it's extended to is indoors.
func gable(corners: Array[Vector3], depth: Vector3, color: Color) -> void:
	var normal: Vector3 = -depth.normalized()
	for back: bool in [false, true]:
		var face: Array[Vector3] = corners.duplicate()
		var out: Vector3 = depth.normalized() if back else normal
		var paint: Color = _indoors(color, 0) if back else color
		if (face[1] - face[0]).cross(face[2] - face[0]).dot(out) > 0.0:
			face.reverse()
		var across: Vector3 = Vector3.UP.cross(out)
		for corner: Vector3 in face:
			_corners.append(_points.size())
			_add(corner + (depth if back else Vector3.ZERO), out, across, paint, Vector2(corner.dot(across), -corner.y) / LAYER_M[_layer(paint)], ENDLESS)
	var points: PackedVector3Array = []
	for corner: Vector3 in corners:
		points.append(corner)
		points.append(corner + depth)
	var shape: ConvexPolygonShape3D = ConvexPolygonShape3D.new()
	shape.points = points
	_add_shape(shape, Transform3D.IDENTITY)


## Lights, pipes, cables or anything else in a strip, from one point to another on something that faces `normal`.
## Lights shine in the colour given.
func strip(kind: Trim, from: Vector3, to: Vector3, width: float, normal: Vector3, color: Color = Color(0.3, 0.3, 0.3)) -> void:
	# Words read from left to right, whichever way they were given.
	if kind == Trim.LETTERS and (to - from).dot(Vector3.UP.cross(normal)) < 0.0:
		strip(kind, to, from, width, normal, color)
		return
	var way: Vector3 = to - from
	var row: float = 1.0 / Trim.size()
	# A little less than the whole row, so its neighbours never show at the edge.
	_quad((from + to) / 2.0 + normal * OFF_M, way.normalized(), way.normalized().cross(normal), Vector2(way.length(), width) / 2.0,
			Vector2(way.length() / width * row / 2.0, (kind + 0.5) * row), Vector2(way.length() / width * row / 2.0, row * 0.47), Color(color, TRIMS), ENDLESS)


## A strip around something round.
func ring(kind: Trim, radius: float, at: Vector3, width: float, color: Color) -> void:
	for i: int in DRUM_SIDES:
		var from: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * i / DRUM_SIDES)
		var to: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * (i + 1) / DRUM_SIDES)
		strip(kind, at + from * radius, at + to * radius, width, (from + to).normalized(), color)


## One picture on something that faces `normal`, upright unless `up` says otherwise.
func decal(kind: Sign, at: Vector3, size: Vector2, normal: Vector3, color: Color = Color(0.3, 0.3, 0.3), up: Vector3 = Vector3.UP) -> void:
	_quad(at + normal * OFF_M, up.cross(normal), -up, size / 2.0, Vector2(kind % 4 + 0.5, kind / 4 + 0.5) / 4.0, Vector2.ONE * 0.1235, Color(color, DECALS), ENDLESS)


## What walking on something with this paint sounds like.
static func sound_of(color: Color) -> StringName:
	return &"concrete" if _layer(color) < 2 else &"metal"


func _add_shape(shape: Shape3D, at: Transform3D) -> void:
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	collision.transform = at
	add_child(collision)


## The same colour, or for walls another, where neither rain nor much light from the sky gets to.
func _indoors(color: Color, side: int) -> Color:
	return LINING if absf(SIDES[side].y) < 0.5 else Color(color, color.a + INDOORS if color.a < INDOORS else color.a)


static func _layer(color: Color) -> int:
	return 0 if color.a > 0.97 else roundi(fposmod(color.a, INDOORS) * 20.0)


## Four corners around `middle`. `from` is the place of that middle on the texture, and `reach` how far it is from there
## to the sides.
func _quad(middle: Vector3, across: Vector3, down: Vector3, half: Vector2, from: Vector2, reach: Vector2, color: Color, edges: Vector2 = half) -> void:
	var first: int = _points.size()
	var right: Vector3 = across * half.x
	var under: Vector3 = down * half.y
	var normal: Vector3 = down.cross(across)
	_points.append_array([middle - right - under, middle + right - under, middle + right + under, middle - right + under])
	_normals.append_array([normal, normal, normal, normal])
	_tangents.append_array([across.x, across.y, across.z, 1.0, across.x, across.y, across.z, 1.0, across.x, across.y, across.z, 1.0, across.x, across.y, across.z, 1.0])
	_colors.append_array([color, color, color, color])
	_uvs.append_array([from - reach, from + Vector2(reach.x, -reach.y), from + reach, from + Vector2(-reach.x, reach.y)])
	_edges.append_array([-edges, Vector2(edges.x, -edges.y), edges, Vector2(-edges.x, edges.y)])
	_corners.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


func _add(at: Vector3, normal: Vector3, across: Vector3, color: Color, uv: Vector2, edges: Vector2) -> void:
	_points.append(at)
	_normals.append(normal)
	_tangents.append_array([across.x, across.y, across.z, 1.0])
	_colors.append(color)
	_uvs.append(uv)
	_edges.append(edges)
