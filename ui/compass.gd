class_name Compass
extends PanelContainer
## Which way the player looks, and which way the goals and everyone tagged are.

const SHOWS_DEGREES: float = 130.0
const NAMES: Dictionary[int, String] = {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
const WORDS: Array[String] = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
const LINE_Y: float = 20.0
const FONT_SIZE: int = 16
const ICON_SIZE: float = 16.0
const HELICOPTER: Texture2D = preload("res://ui/icons/helicopter.svg")
const ROUTE: Texture2D = preload("res://ui/icons/route.svg")
## What a friend asked for stays on it until the player is there, but no longer than this.
const ASKED_SECONDS: float = 30.0
const THERE_M: float = 4.0

var player: PlayerController
## Shows the goals of this one, if any.
var mission: Mission
## Where a friend wants the player to go or to look, or INF.
var asked_for: Vector3 = Vector3.INF

var _asked_icon: Texture2D
var _asked_left: float = 0.0


func ask_for(at: Vector3, icon: Texture2D) -> void:
	asked_for = at
	_asked_icon = icon
	_asked_left = ASKED_SECONDS


## Where the plan says the player should go next, or INF.
func planned() -> Vector3:
	if not player.squad:
		return Vector3.INF
	var steps: Array[Step] = player.squad.mind_of(player.operator).steps()
	return steps[0].at if steps else Vector3.INF


## In degrees, clockwise from north, which is -z.
static func bearing_of(way: Vector3) -> float:
	return fposmod(rad_to_deg(atan2(way.x, -way.z)), 360.0)


## How to get from one place to another, as in "north-west, 60 metres".
static func way_to(from: Vector3, to: Vector3) -> String:
	var metres: float = from.distance_to(to)
	return "%s, %d metres" % [WORDS[roundi(bearing_of(to - from) / 45.0) % 8], snappedi(metres, 10) if metres >= 20.0 else roundi(metres)]


## Where a bearing is on the strip, from -1 at its left end to 1. Beyond that it's out of view.
static func place_of(bearing: float, ahead: float) -> float:
	return (fposmod(bearing - ahead + 180.0, 360.0) - 180.0) / (SHOWS_DEGREES / 2.0)


func _process(delta: float) -> void:
	_asked_left -= delta
	if _asked_left <= 0.0 or asked_for.distance_to(player.operator.global_position) < THERE_M:
		asked_for = Vector3.INF
	queue_redraw()


func _draw() -> void:
	var camera: Transform3D = player.camera().global_transform
	# From what's on the right, because that's level even when the player looks straight down.
	var ahead: float = bearing_of(camera.basis.x.rotated(Vector3.UP, PI / 2.0))
	var font: Font = get_theme_font(&"font", &"Heading")
	for degrees: int in range(0, 360, 5):
		var place: float = place_of(degrees, ahead)
		if absf(place) > 1.0:
			continue
		var paint: Color = Color(0.91, 0.93, 0.9, 1.0 - place * place)
		var x: float = roundf(_x(place))
		var long: float = 9.0 if degrees % 15 == 0 else 4.0
		draw_line(Vector2(x + 1.0, LINE_Y), Vector2(x + 1.0, LINE_Y + long + 1.0), Color(0.0, 0.0, 0.0, 0.5 * paint.a), 1.0)
		draw_line(Vector2(x, LINE_Y), Vector2(x, LINE_Y + long), paint, 1.0)
		if degrees in NAMES:
			_write(font, NAMES[degrees], x, LINE_Y - 5.0, paint)
	draw_colored_polygon([Vector2(size.x / 2.0, LINE_Y + 12.0), Vector2(size.x / 2.0 + 5.0, LINE_Y + 19.0), Vector2(size.x / 2.0 - 5.0, LINE_Y + 19.0)], Markers.color_of(&"own"))
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and tag.kind in Markers.PEOPLE:
			var place: float = place_of(bearing_of(tag.global_position - camera.origin), ahead)
			if absf(place) < 1.0:
				var at: Vector2 = Vector2(_x(place), LINE_Y + 5.0)
				draw_colored_polygon([at + Vector2(0.0, -6.0), at + Vector2(5.0, 0.0), at + Vector2(0.0, 6.0), at + Vector2(-5.0, 0.0)], Markers.color_of(&"enemy"))
	if planned() != Vector3.INF:
		_draw_goal(ROUTE, planned() - camera.origin, ahead)
	if asked_for != Vector3.INF:
		_draw_goal(_asked_icon, asked_for - camera.origin, ahead)
	if not mission or mission.state != Mission.State.ACTIVE:
		return
	for objective: Objective in mission.objectives:
		if objective.state == Objective.State.OPEN and objective.place() != Vector3.INF:
			_draw_goal(objective.icon(), objective.place() - camera.origin, ahead)
	if mission.extraction.is_open:
		_draw_goal(HELICOPTER, mission.extraction.global_position - camera.origin, ahead)


func _x(place: float) -> float:
	return size.x / 2.0 * (1.0 + place)


## Goals out of view wait at the end that's nearer to them.
func _draw_goal(icon: Texture2D, way: Vector3, ahead: float) -> void:
	var place: float = place_of(bearing_of(way), ahead)
	var at: Vector2 = Vector2(_x(clampf(place, -0.97, 0.97)), LINE_Y + 5.0)
	draw_circle(at, ICON_SIZE * 0.74, Color(0.027, 0.035, 0.043, 0.8))
	draw_texture_rect(icon, Rect2(at - Vector2.ONE * ICON_SIZE / 2.0, Vector2.ONE * ICON_SIZE), false, Color(Markers.color_of(&"goal"), 1.0 if absf(place) < 1.0 else 0.6))


func _write(font: Font, text: String, x: float, y: float, paint: Color) -> void:
	var from: Vector2 = Vector2(x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x / 2.0, y)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 4, Color(0.0, 0.0, 0.0, 0.5 * paint.a))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, paint)
