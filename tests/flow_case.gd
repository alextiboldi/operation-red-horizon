class_name FlowCase
extends RoomCase
## The whole game with all its screens, for tests that click through them. A pause stops everybody else, so each of these
## tests has a process of its own.

const MAIN: PackedScene = preload("res://main.tscn")

var game: Game
## The map that a test works on, if it does.
var planner: Planner
var _files: String = "user://test_flow_%d_%%s.cfg" % OS.get_process_id()


## Without a browser, nobody hands over the mouse, and without a server, the test says who answers.
class Game:
	extends "res://main.gd"

	var answers: Callable
	var has_it: bool = false
	## Chrome refuses for a moment after Esc.
	var is_refused: bool = false

	func _has_mouse() -> bool:
		return has_it

	func _hold_mouse(holds: bool) -> void:
		has_it = holds and (has_it or not is_refused)

	func _dial(path: String) -> Line:
		return answers.call(path)


func _exit_tree() -> void:
	for file: String in [Settings.file, Progress.file] as Array[String]:
		DirAccess.remove_absolute(file)


## At the title, with nothing kept from earlier.
func begin() -> void:
	Settings.file = _files % "settings"
	Settings.start_over()
	Progress.file = _files % "progress"
	Progress.start_over()
	var root: Node = MAIN.instantiate()
	root.set_script(Game)
	game = root as Game
	game.answers = answer
	add_child(game)
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	await wait(0.2)


## From the map into the forest.
func play() -> void:
	game._show_region()
	await wait(0.1)
	press("Plan the mission")
	await until(func() -> bool: return game.stage.is_prepared, 20.0)
	await wait(0.2)
	press("Deploy")
	await wait(0.2)
	expect(game.state == game.State.PLAYING, "doesn't start")


func press_escape() -> void:
	game.has_it = false
	await wait(0.1)
	expect(shown() == "Pause" and get_tree().paused, "Esc leads to %s" % shown())


func shown() -> String:
	return String((game._screen.get_script() as GDScript).get_global_name()) if is_instance_valid(game._screen) else "the game"


func button(words: String) -> Button:
	for one: Button in game._screen.find_children("*", "Button", true, false):
		if words in [one.text, one.tooltip_text] and one.is_visible_in_tree() and not one.is_queued_for_deletion():
			return one
	return null


func press(words: String) -> void:
	var one: Button = button(words) if is_instance_valid(game._screen) else null
	expect(one != null and not one.disabled, "%s has no button \"%s\"" % [shown(), words])
	if one:
		one.pressed.emit()
		_expect_it_fits()


## The smallest window gives a page this much room, whatever its real size.
func _expect_it_fits() -> void:
	var page: Screen = game._screen
	# Until its texts have found their width.
	await wait(0.08)
	if is_instance_valid(page) and page == game._screen:
		var needs: Vector2 = (game._screen.get_child(0) as Control).get_combined_minimum_size()
		expect(needs.x <= 1280.0 and needs.y <= 720.0, "%s needs %s" % [shown(), needs])


## Whether these words are anywhere on the screen.
func says(words: String) -> bool:
	return (game.find_children("*", "Label", true, false) + game.find_children("*", "Button", true, false)).any(func(one: Control) -> bool:
			return words in one.get(&"text") and one.is_visible_in_tree() and not one.is_queued_for_deletion())


## What the lobby does: it opens a room, or connects to the one with this code.
func answer(path: String) -> Line:
	var here: SlowLine = SlowLine.new()
	var there: SlowLine = SlowLine.new()
	here.other = there
	there.other = here
	if path == "/new":
		open_room()
	if room and path in ["/new", "/join/" + room.code]:
		room.let_in(there)
	else:
		there.hang_up(Line.NO_SUCH_ROOM)
	return here


func click(on: Control) -> void:
	for is_down: bool in [true, false] as Array[bool]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = get_viewport().get_screen_transform() * on.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = is_down
		Input.parse_input_event(event)


func type(key: Key) -> void:
	for is_down: bool in [true, false] as Array[bool]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = is_down
		Input.parse_input_event(event)


## Presses and lets go, or just one of the two.
func tap(action: StringName, only: Variant = null) -> void:
	for is_down: bool in ([true, false] if only == null else [only]) as Array[bool]:
		var event: InputEventAction = InputEventAction.new()
		event.action = action
		event.pressed = is_down
		Input.parse_input_event(event)
		await wait(0.05)


# The mouse on that map.

func _point_at_in_the_world(at: Vector3) -> void:
	await _move_to(planner.map.global_position + planner.map.to_map(at))


## With the usual mouse, before the mission.
func _click_there(at: Vector3) -> void:
	for kind: String in ["move", "down", "up"] as Array[String]:
		var event: InputEventMouse = InputEventMouseMotion.new() if kind == "move" else InputEventMouseButton.new()
		event.position = get_viewport().get_screen_transform() * (planner.map.global_position + planner.map.to_map(planner.stage.to_global(at)))
		event.global_position = event.position
		if kind != "move":
			(event as InputEventMouseButton).button_index = MOUSE_BUTTON_LEFT
			(event as InputEventMouseButton).pressed = kind == "down"
		Input.parse_input_event(event)
		await wait(0.05)


## Someone who only moves the mouse. The game has to work out where that leads.
func _move_to(at: Vector2) -> void:
	for i: int in 4:
		var event: InputEventMouseMotion = InputEventMouseMotion.new()
		event.relative = (get_viewport().get_screen_transform().basis_xform(at - planner.cursor)) / (4 - i)
		Input.parse_input_event(event)
		await wait(0.02)
	expect(planner.cursor.distance_to(at) < 1.5, "the cursor is at %s, not at %s" % [planner.cursor, at])


func _mouse(button_: MouseButton, is_down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button_
	event.pressed = is_down
	Input.parse_input_event(event)
	await wait(0.05)


func _click() -> void:
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _mouse(MOUSE_BUTTON_LEFT, false)
