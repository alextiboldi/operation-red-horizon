extends TestCase
## Mistakes that only show on someone else's computer. Natively only, because an export has no source files to read.


## Which of the two wins depends on the order in which Godot finds them, so a fresh copy can behave differently.
func test_no_two_scripts_share_a_class_name() -> void:
	var owners: Dictionary[String, String] = {}
	for path: String in _files("res://", "gd"):
		for line: String in FileAccess.get_file_as_string(path).split("\n"):
			if line.begins_with("class_name "):
				var name_: String = line.get_slice(" ", 1)
				expect(name_ not in owners, "%s and %s are both called %s" % [owners.get(name_), path, name_])
				owners[name_] = path
	expect(owners.size() > 50, "found only %d named scripts" % owners.size())


func _files(folder: String, kind: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file: String in DirAccess.get_files_at(folder):
		if file.get_extension() == kind:
			found.append(folder.path_join(file))
	for inner: String in DirAccess.get_directories_at(folder):
		if not inner.begins_with(".") and inner != "build":
			found.append_array(_files(folder.path_join(inner), kind))
	return found


## Working out a hull takes a browser too long, so `uv run tools/web.py bake` does it ahead of time.
func test_every_solid_thing_has_a_fresh_hull() -> void:
	const BAKE: GDScript = preload("res://tools/bake.gd")
	var names: PackedStringArray = BAKE.solid_props()
	expect(names.size() > 40, "found only %d solid things" % names.size())
	for name_: String in names:
		if not ResourceLoader.exists(Prop.HULL % name_):
			expect(false, "%s has no hull. Run `uv run tools/web.py bake`" % name_)
			continue
		var kept: AABB = _around((load(Prop.HULL % name_) as ConvexPolygonShape3D).points)
		var fresh: AABB = _around(BAKE.hull_of(name_).points)
		expect(kept.position.distance_to(fresh.position) + kept.end.distance_to(fresh.end) < 0.02, "the hull of %s is out of date. Run `uv run tools/web.py bake`" % name_)


func _around(points: PackedVector3Array) -> AABB:
	var box: AABB = AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(point)
	return box


## Story 14.7: one body for all, and only what's different comes on top.
func test_the_looks_of_the_squad_are_small() -> void:
	var megabytes: float = 0.0
	for one: Specialist in Specialist.ALL:
		if one.wears:
			var kept: ConfigFile = ConfigFile.new()
			kept.load(one.wears + ".import")
			megabytes += FileAccess.get_file_as_bytes(kept.get_value("remap", "path")).compress(FileAccess.COMPRESSION_GZIP).size() / 1e6
	expect(megabytes > 0.01 and megabytes < 1.0, "what they wear takes %.2f MB to download" % megabytes)


## Whoever publishes the game has to know that they may. LICENCES.md says for each file, two lists say more about the many
## props and sounds, and nothing may be missing from any of them.
func test_every_asset_says_where_it_comes_from() -> void:
	const KINDS: Array[String] = ["glb", "gltf", "png", "jpg", "svg", "webp", "hdr", "exr", "wav", "ogg", "mp3", "ttf", "otf", "woff2"]
	const TERMS: Array[String] = ["CC0", "public domain", "Public Domain Mark 1.0", "own work"]
	var files: PackedStringArray = []
	for kind: String in KINDS:
		files.append_array(_files("res://", kind))
	expect(files.size() > 300, "found only %d files" % files.size())
	var quoted: RegEx = RegEx.create_from_string("`([^`]+)`")
	var patterns: Dictionary[String, int] = {}
	for line: String in FileAccess.get_file_as_string("res://LICENCES.md").split("\n"):
		for found: RegExMatch in quoted.search_all(line.get_slice("|", 1) if line.begins_with("| `") else ""):
			patterns["res://" + found.get_string(1)] = 0
	for file: String in files:
		var known: Array[String] = patterns.keys().filter(func(pattern: String) -> bool: return file.match(pattern))
		expect(known.size() == 1, "%s is in %d lines of LICENCES.md" % [file, known.size()])
		for pattern: String in known:
			patterns[pattern] += 1
	for pattern: String in patterns:
		expect(patterns[pattern] > 0, "LICENCES.md lists %s, but there's no such file" % pattern)

	for list: String in ["res://sounds/sources.tsv", "res://world/props/sources.tsv"] as Array[String]:
		var column: int = 2 if "sounds" in list else 3
		var listed: Dictionary[String, bool] = {}
		for row: String in FileAccess.get_file_as_string(list).strip_edges().split("\n").slice(1):
			var name_: String = row.get_slice("\t", 0)
			listed[name_ if "sounds" in list else name_ + ".glb"] = true
			for term: String in row.get_slice("\t", column).split("; "):
				expect(term in TERMS, "%s: \"%s\" doesn't say whether the game may use %s" % [list, term, name_])
		var folder: String = list.get_base_dir() + "/"
		var there: Array = Array(files).filter(func(file: String) -> bool: return file.begins_with(folder)).map(func(file: String) -> String: return file.trim_prefix(folder))
		for file: String in there:
			expect(file in listed, "%s lacks %s" % [list, file])
		for file: String in listed:
			expect(file in there, "%s lists %s, but there's no such file" % [list, file])
