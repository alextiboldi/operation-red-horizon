class_name RegionScreen
extends Screen
## The whole region: where to go next, what's known about it, and what it would earn.

signal level_chosen(level: StringName)
signal loadouts_chosen
signal left
signal room_left

const SHADER: Shader = preload("res://ui/region.gdshader")
const WIDTH: float = 400.0
const LINE: Color = Color(1.0, 1.0, 1.0, 0.45)
const EDGE: float = 14.0

## The place whose page is open.
var picked: StringName = &"forest"
## Whether friends come along.
var is_shared: bool = false
## They're in the middle of a mission, and another plan would end it.
var is_mission_on: bool = false

var _map: ColorRect
## Over the map, whose shader would swallow whatever is drawn on itself.
var _ways: Control
var _pins: Dictionary[StringName, Button] = {}
var _page: VBoxContainer


func _build() -> void:
	_first = Kit.button("Plan the mission", "chevron-right", func() -> void: level_chosen.emit(picked))
	_page = Kit.column(0, [])
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var others: HBoxContainer = Kit.row(10, [])
	if not is_mission_on:
		others.add_child(Kit.button("Loadouts", "backpack", loadouts_chosen.emit, &"Quiet"))
	if _leads_back():
		others.add_child(Kit.button("Back", "undo-2", left.emit, &"Quiet"))
	if is_shared:
		others.add_child(Kit.button("Leave room", "log-out", room_left.emit, &"Quiet"))
	var warning: Label = Kit.text("The others are in the middle of a mission. Another plan ends it for everyone.", &"", true)
	warning.visible = is_mission_on
	var sheet: PanelContainer = Kit.sheet(Kit.column(10, [_page, warning, _first, others]))
	sheet.custom_minimum_size.x = WIDTH
	_map = ColorRect.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.material = ShaderMaterial.new()
	(_map.material as ShaderMaterial).shader = SHADER
	_map.resized.connect(_place_pins)
	_ways = Control.new()
	_ways.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ways.draw.connect(_draw_ways)
	_map.add_child(_ways)
	var group: ButtonGroup = ButtonGroup.new()
	for place: Region.Place in Region.PLACES + ([] if is_shared else [Region.RANGE]) as Array[Region.Place]:
		var is_open: bool = Region.is_open(place.level, Progress.best)
		var pin: Button = Kit.button(place.title, place.icon if is_open else "lock", _pick.bind(place.level), &"Choice")
		pin.toggle_mode = true
		pin.button_group = group
		pin.button_pressed = place.level == picked
		if place.level in Progress.best:
			pin.icon = load(Kit.ICON % "circle-check")
		_pins[place.level] = pin
		_map.add_child(pin)
	_lay_out(Kit.row(24, [sheet, _map]))
	_pick(picked)
	_place_pins.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _leads_back():
		left.emit()


## In a room, this page is the first one, unless there's a mission to go back to.
func _leads_back() -> bool:
	return not is_shared or is_mission_on


func _pick(level: StringName) -> void:
	picked = level
	var place: Region.Place = Region.place_of(level)
	var is_open: bool = Region.is_open(level, Progress.best)
	for old: Node in _page.get_children():
		old.queue_free()
	_first.disabled = not is_open
	_first.text = "Go there" if place == Region.RANGE else ("End the mission, plan this one" if is_mission_on else "Plan the mission")
	_page.add_child(Kit.text(place.title, &"Heading", true))
	_page.add_child(Kit.space(8.0))
	if is_open:
		_page.add_child(Kit.text(place.intel, &"", true))
	else:
		var missing: Array[String] = []
		for needed: StringName in place.needs:
			if needed not in Progress.best:
				missing.append(Region.place_of(needed).title)
		_page.add_child(Kit.text("Nobody knows what's there yet. Win %s to find out." % " and ".join(missing), &"", true))
	if level in Progress.best:
		_page.add_child(Kit.space(10.0))
		_page.add_child(Kit.row(8, [Kit.icon("trophy", 22.0), Kit.text("Your best is %d points" % Progress.best[level])]))
	if Region.is_gear_open or not place.earns:
		return
	_page.add_child(Kit.space(18.0))
	_page.add_child(Kit.text("What it earns", &"Subheading"))
	_page.add_child(Kit.space(4.0))
	for id: StringName in place.earns:
		_page.add_child(Kit.row(8, [Kit.icon("lock-open" if level in Progress.best else "lock", 20.0), Kit.text(Region.title_of(id))]))


func _place_pins() -> void:
	(_map.material as ShaderMaterial).set_shader_parameter("size", _map.size)
	for level: StringName in _pins:
		_pins[level].reset_size()
		var room: Vector2 = _map.size - _pins[level].size - Vector2.ONE * EDGE
		_pins[level].position = (Region.place_of(level).at * _map.size - _pins[level].size / 2.0).clamp(Vector2.ONE * EDGE, room)
	_ways.queue_redraw()


## From each place to those it opens.
func _draw_ways() -> void:
	for place: Region.Place in Region.PLACES:
		for needed: StringName in place.needs:
			_ways.draw_dashed_line(Region.place_of(needed).at * _map.size, place.at * _map.size, LINE, 2.0, 8.0)
