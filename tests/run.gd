extends Node3D
## Plays every test_* function in this folder's scripts at the same time, each in its own lane, and prints
## how it went. `uv run tools/web.py test` runs it without a browser, and `check` runs it in two. Both split it into
## parts that run side by side: ?part=1/3, or --part=1/3 without a browser, plays the second third. --level=forest
## plays the tests that every level has to pass, and nothing else. --alone, with the name of a test, plays one of those that
## would disturb the others, because they pause the game or build several levels. ?together plays the game itself, see
## tests/together.gd.

## Lanes lie in rows, far enough apart that nobody hears a shot or sees a guard from another test.
const LANE_M: Vector2 = Vector2(600.0, 800.0)
const LANES_PER_ROW: int = 10
const PATIENCE_SECONDS: float = 90.0
## A level is the same in a browser, and other checks play it there. Files can't be read there at all.
const LEVEL_TESTS: String = "test_levels.gd"
const ALONE: Array[String] = ["test_rooms.gd", "test_flow.gd", "test_together.gd", "test_planner.gd", "test_loadout_screen.gd"]
const NATIVE_ONLY: Array[String] = [LEVEL_TESTS, "test_rooms.gd", "test_flow.gd", "test_together.gd", "test_planner.gd", "test_loadout_screen.gd", "test_files.gd"]

var _running: Dictionary[String, TestCase] = {}


func _ready() -> void:
	if OS.has_feature("web") and JavaScriptBridge.eval("new URLSearchParams(location.search).has('together')"):
		get_tree().change_scene_to_file.call_deferred("res://tests/together.tscn")
		return
	# On a slow page everything plays in slow motion, instead of skipping frames that a test should see.
	Engine.max_physics_steps_per_frame = 1
	# Tests look at the poses of everyone, in view or not.
	Body.rests_unseen = false
	# Whatever players start with, a test finds one of everything. Those about the locks lock it themselves.
	Region.is_gear_open = true
	# Or a busy computer gets a lane's walking map ready a second late, and somebody runs for the next lane.
	NavigationServer3D.map_set_use_async_iterations(get_world_3d().navigation_map, false)
	var wanted: PackedStringArray = []
	var part: PackedStringArray = ["0", "1"]
	var only: Array[String] = []
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = argument.trim_prefix("--part=").split("/")
		elif argument.begins_with("--level="):
			only = [LEVEL_TESTS]
		elif argument == "--alone":
			only = ALONE
		else:
			wanted.append(argument)
	if OS.has_feature("web"):
		part = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('part')")).split("/")
	var lane: int = 0
	for file: String in ResourceLoader.list_directory("res://tests"):
		if not file.begins_with("test_") or file == "test_case.gd" or OS.has_feature("web") and file in NATIVE_ONLY:
			continue
		if file not in only if only else file == LEVEL_TESTS or file in ALONE:
			continue
		var script: GDScript = load("res://tests/" + file)
		for method: Dictionary in script.get_script_method_list():
			var test: String = method["name"]
			if test.begins_with("test_") and (wanted.is_empty() or test in wanted):
				if lane % int(part[1]) == int(part[0]):
					_run(script, test, lane)
				lane += 1
	if _running.is_empty():
		_finish()
		return
	await get_tree().create_timer(PATIENCE_SECONDS).timeout
	for test: String in _running:
		print("FAIL  %s: never finished. %s" % [test, "; ".join(_running[test].problems)])
	_finish()


func _run(script: GDScript, test: String, lane: int) -> void:
	var case: TestCase = script.new()
	# Positions get less exact further out, so the lanes lie around the middle.
	case.position = Vector3((lane % LANES_PER_ROW - LANES_PER_ROW / 2) * LANE_M.x, 0.0, _from_the_middle(lane / LANES_PER_ROW) * LANE_M.y)
	_running[test] = case
	add_child(case)
	await get_tree().physics_frame
	await case.call(test)
	print("ok    " + test if case.problems.is_empty() else "FAIL  %s: %s" % [test, "; ".join(case.problems)])
	_running.erase(test)
	case.queue_free()
	if _running.is_empty():
		_finish()


## 1, -1, 2, -2 and so on. Row 0 is for tests that need the most exact positions, and move there.
func _from_the_middle(row: int) -> int:
	return (row / 2 + 1) * (1 if row % 2 == 0 else -1)


func _finish() -> void:
	print("tests done")
	if not OS.has_feature("web"):
		# Sounds that just stopped need a moment, or Godot complains that they're still in use.
		for i: int in 5:
			await get_tree().process_frame
			OS.delay_msec(30)
		get_tree().quit()
