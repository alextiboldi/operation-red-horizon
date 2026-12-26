extends Node
## Works out what a browser would need far too long for: a simple shape around each solid model, and where people can
## walk in each level. Both are saved next to what they're about. `uv run tools/web.py bake` runs it. Do that after
## changing a model, or a level's layout.

const FOLDER: String = "res://world/levels/"
const PROPS: String = "res://world/props/"


func _ready() -> void:
	for name_: String in solid_props():
		ResourceSaver.save(hull_of(name_), Prop.HULL % name_, ResourceSaver.FLAG_COMPRESS)
	print("ok    %d hulls" % solid_props().size())
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	for file: String in DirAccess.get_files_at(FOLDER):
		if file.get_extension() == "tscn" and (wanted.is_empty() or file.get_basename() in wanted):
			await _bake(file.get_basename())
	get_tree().quit()


func _bake(name: String) -> void:
	var level: Level = (load(FOLDER + name + ".tscn") as PackedScene).instantiate()
	var ways: NavigationMesh = await survey(level, self)
	var path: String = FOLDER + name + "_ways.res"
	ResourceSaver.save(ways, path, ResourceSaver.FLAG_COMPRESS)
	print("ok    %s: %d polygons, %d KB" % [name, ways.get_polygon_count(), FileAccess.get_file_as_bytes(path).size() / 1024])


## Every model that needs a hull.
static func solid_props(folder: String = "") -> PackedStringArray:
	var found: PackedStringArray = []
	for file: String in DirAccess.get_files_at(PROPS + folder):
		if file.get_extension() == "glb" and file.get_basename() not in Prop.SOFT and folder + file.get_basename() not in Prop.POSTS:
			found.append(folder + file.get_basename())
	for inner: String in DirAccess.get_directories_at(PROPS + folder):
		found.append_array(solid_props(folder + inner + "/"))
	return found


static func hull_of(name: String) -> ConvexPolygonShape3D:
	return Prop.mesh_of(name).create_convex_shape(true, true)


## Lays out a level under `parent`, and returns where people can walk in it.
static func survey(level: Level, parent: Node) -> NavigationMesh:
	parent.add_child(level)
	if not level.is_laid_out:
		await level.laid_out
	await parent.get_tree().process_frame
	level.navigation_mesh = (load("res://world/walkable.tres") as NavigationMesh).duplicate()
	level.bake_navigation_mesh(false)
	level.queue_free()
	return _connected(level.navigation_mesh)


## Without roofs, rock tops and other places that nobody can walk to: only the biggest part that hangs together.
static func _connected(ways: NavigationMesh) -> NavigationMesh:
	var neighbours: Dictionary[Vector2i, Array] = {}
	for i: int in ways.get_polygon_count():
		var corners: PackedInt32Array = ways.get_polygon(i)
		for k: int in corners.size():
			var a: int = corners[k]
			var b: int = corners[(k + 1) % corners.size()]
			neighbours.get_or_add(Vector2i(mini(a, b), maxi(a, b)), []).append(i)
	var part_of: PackedInt32Array = []
	part_of.resize(ways.get_polygon_count())
	part_of.fill(-1)
	var biggest: Array[int] = []
	for start: int in part_of.size():
		if part_of[start] >= 0:
			continue
		var part: Array[int] = [start]
		part_of[start] = start
		var next: int = 0
		while next < part.size():
			var corners: PackedInt32Array = ways.get_polygon(part[next])
			next += 1
			for k: int in corners.size():
				var a: int = corners[k]
				var b: int = corners[(k + 1) % corners.size()]
				for other: int in neighbours[Vector2i(mini(a, b), maxi(a, b))]:
					if part_of[other] < 0:
						part_of[other] = start
						part.append(other)
		if part.size() > biggest.size():
			biggest = part
	var points: PackedVector3Array = ways.get_vertices()
	var kept: PackedVector3Array = []
	var new_place: Dictionary[int, int] = {}
	var result: NavigationMesh = ways.duplicate()
	result.clear_polygons()
	biggest.sort()
	for i: int in biggest:
		var corners: PackedInt32Array = []
		for corner: int in ways.get_polygon(i):
			if corner not in new_place:
				new_place[corner] = kept.size()
				kept.append(points[corner])
			corners.append(new_place[corner])
		result.add_polygon(corners)
	result.set_vertices(kept)
	return result
