class_name Markers
extends Control
## Icons over everything that's tagged, wherever it is. They show through walls, which costs far less than drawing
## outlines around things.

const ICONS: Dictionary[Taggable.Kind, Texture2D] = {
	Taggable.Kind.GUARD: preload("res://ui/icons/user.svg"),
	Taggable.Kind.SNIPER: preload("res://ui/icons/crosshair.svg"),
	Taggable.Kind.HEAVY: preload("res://ui/icons/shield.svg"),
	Taggable.Kind.OFFICER: preload("res://ui/icons/star.svg"),
	Taggable.Kind.ALARM: preload("res://ui/icons/siren.svg"),
	Taggable.Kind.GENERATOR: preload("res://ui/icons/zap.svg"),
	Taggable.Kind.INTEL: preload("res://ui/icons/cpu.svg"),
	Taggable.Kind.FUEL: preload("res://ui/icons/fuel.svg"),
	Taggable.Kind.WEAK_SPOT: preload("res://ui/icons/bomb.svg"),
	Taggable.Kind.RADAR: preload("res://ui/icons/radio-tower.svg"),
	Taggable.Kind.CARGO: preload("res://ui/icons/package.svg"),
	Taggable.Kind.HELICOPTER: preload("res://ui/icons/helicopter.svg"),
	Taggable.Kind.JAMMER: preload("res://ui/icons/wifi-off.svg"),
	Taggable.Kind.SENTINEL: preload("res://ui/icons/scan-eye.svg"),
}
const SHOT_ICONS: Dictionary[SyncShotManager.State, Texture2D] = {
	SyncShotManager.State.MOVING: preload("res://ui/icons/loader.svg"),
	SyncShotManager.State.LOCKED: preload("res://ui/icons/lock.svg"),
	SyncShotManager.State.BLOCKED: preload("res://ui/icons/ban.svg"),
}
const SHOT_SIZE: float = 34.0
## What each colour stands for. Nobody needs to tell them apart, because the icons differ too, but it helps.
const USUAL: Dictionary[StringName, Color] = {
	&"enemy": Color(1.0, 0.42, 0.28), &"device": Color(1.0, 0.75, 0.3), &"goal": Color(0.91, 0.93, 0.9), &"own": Color(0.62, 0.9, 0.86),
	&"locked": Color(0.45, 1.0, 0.78), &"waiting": Color(1.0, 0.8, 0.36), &"unsure": Color(1.0, 0.8, 0.36), &"sure": Color(1.0, 0.3, 0.18),
}
## Blue, orange and white look different to everyone.
const SAFE: Dictionary[StringName, Color] = {
	&"enemy": Color(1.0, 0.55, 0.12), &"device": Color(0.42, 0.76, 1.0), &"goal": Color(1.0, 1.0, 1.0), &"own": Color(1.0, 1.0, 1.0),
	&"locked": Color(0.42, 0.76, 1.0), &"waiting": Color(1.0, 1.0, 1.0), &"unsure": Color(1.0, 1.0, 1.0), &"sure": Color(1.0, 0.55, 0.12),
}
const PEOPLE: Array[Taggable.Kind] = [Taggable.Kind.GUARD, Taggable.Kind.SNIPER, Taggable.Kind.HEAVY, Taggable.Kind.OFFICER]
const SIZE: float = 22.0
## Goals out of view stick to the edge of the screen, this far inside.
const EDGE: float = 46.0
## A plate for the many small marks, and how much wider that picture is than the plate on it.
const PLATE: Texture2D = preload("res://ui/plate.svg")
const PLATE_MARGIN: float = 17.0 / 16.0
const SHADE: Color = Color(0.027, 0.035, 0.043, 0.66)
## Where a grenade comes down, there's a ring on the ground, as wide as it's deadly. A round leaves a small one.
const RING_POINTS: int = 32
const LANDS_SIZE: float = 7.0
## Sights that measure say how far away it is right next to the crosshair.
const MEASURED_AT: Vector2 = Vector2(52.0, 26.0)
## Close to the middle of the screen, a mark also says how far away it is.
const TELLS_DISTANCE_WITHIN: float = 110.0
const FONT_SIZE: int = 15

var player: PlayerController
## Shows the goals of this one, if any.
var mission: Mission
## Where each mark is on the screen.
var places: Dictionary[Taggable, Vector2] = {}

var _panels: Array[Control] = []


static func color_of(what: StringName) -> Color:
	return (SAFE if Settings.safe_colors else USUAL)[what]


## A mark on top of a panel would be hard to read, and so would the panel. So a mark stops where a panel begins, as it
## does at the edge of the screen. Sideways, because marks move sideways when the player turns.
static func clear_of(panels: Array[Rect2], at: Vector2, middle: Vector2) -> Vector2:
	# Below a mark there's a line of text.
	var taken: Array[Rect2] = Array(panels.map(func(panel: Rect2) -> Rect2: return panel.grow_individual(SIZE, SIZE * 2.0, SIZE, SIZE)), TYPE_RECT2, &"", null)
	# From the narrow ones to those that reach further in.
	taken.sort_custom(func(one: Rect2, other: Rect2) -> bool: return absf(_way_out(one, middle) - middle.x) > absf(_way_out(other, middle) - middle.x))
	for panel: Rect2 in taken:
		if not panel.has_point(at):
			continue
		if middle.x > panel.position.x and middle.x < panel.end.x:
			at.y = panel.end.y if panel.end.y < middle.y else panel.position.y
		else:
			at.x = _way_out(panel, middle)
	return at


static func _way_out(panel: Rect2, middle: Vector2) -> float:
	return panel.end.x if panel.end.x < middle.x else panel.position.x


func _ready() -> void:
	_panels.assign(get_parent().find_children("*", "PanelContainer", true, false))


func _process(_delta: float) -> void:
	places.clear()
	var camera: Camera3D = player.camera()
	var screen: Rect2 = Rect2(Vector2.ZERO, size).grow(SHOT_SIZE)
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		if tag.is_tagged and not camera.is_position_behind(tag.global_position) and not _is_goal(tag):
			var at: Vector2 = camera.unproject_position(tag.global_position)
			if screen.has_point(at):
				places[tag] = at
	queue_redraw()


func _is_goal(tag: Taggable) -> bool:
	return mission != null and mission.objectives.any(func(one: Objective) -> bool:
			return one.state == Objective.State.OPEN and one.place() != Vector3.INF and one.is_about(tag) and not _is_marked(tag.get_parent()))


## For a sync shot, whose mark says more.
func _is_marked(target: Node) -> bool:
	return player.squad != null and player.squad.sync.shots.any(func(shot: SyncShotManager.Shot) -> bool: return shot.target == target)


func _draw() -> void:
	var camera: Vector3 = player.camera().global_position
	if mission and mission.state == Mission.State.ACTIVE:
		for objective: Objective in mission.objectives:
			if objective.state == Objective.State.OPEN and objective.place() != Vector3.INF:
				_draw_goal(objective.place() + Vector3.UP * 0.6, objective.icon())
		if mission.extraction.is_open:
			_draw_goal(mission.extraction.global_position + Vector3.UP * 2.0, preload("res://ui/icons/helicopter.svg"))
	var lands: Vector3 = player.lands_at()
	if lands.is_finite():
		_draw_landing(lands)
	var shots: Dictionary[Node, SyncShotManager.Shot] = {}
	for shot: SyncShotManager.Shot in player.squad.sync.shots if player.squad else [] as Array[SyncShotManager.Shot]:
		shots[shot.target] = shot
	for tag: Taggable in places:
		var at: Vector2 = places[tag]
		if tag.get_parent() in shots:
			_draw_shot(at, shots[tag.get_parent()])
			continue
		var color: Color = color_of(&"enemy" if tag.kind in PEOPLE else &"device")
		draw_small_plate(self, at, SIZE * 0.72, color)
		draw_texture_rect(ICONS[tag.kind], Rect2(at - Vector2.ONE * SIZE * 0.42, Vector2.ONE * SIZE * 0.84), false, color)
		if at.distance_to(size / 2.0) < TELLS_DISTANCE_WITHIN:
			write(self, at + Vector2(0.0, SIZE + 8.0), "%d m" % roundi(camera.distance_to(tag.global_position)))
	for mind: SquadMate in player.squad.minds if player.squad else [] as Array[SquadMate]:
		if mind.post and mind.operator.global_position.distance_to(mind.post.at) > SquadMate.AWAY_M and not player.camera().is_position_behind(mind.post.at):
			_draw_pin(player.camera().unproject_position(mind.post.at + Vector3.UP * 0.4), mind.operator.call_sign)


## Where the next round or grenade comes down. It turns red once that would hurt one of them.
func _draw_landing(at: Vector3) -> void:
	var camera: Camera3D = player.camera()
	if camera.is_position_behind(at):
		return
	var middle: Vector2 = camera.unproject_position(at)
	if not player.operator.uses_launcher:
		draw_arc(middle, LANDS_SIZE, 0.0, TAU, RING_POINTS, SHADE, 4.0, true)
		draw_arc(middle, LANDS_SIZE, 0.0, TAU, RING_POINTS, color_of(&"own"), 1.6, true)
		write(self, size / 2.0 + MEASURED_AT, "%d m" % roundi(camera.global_position.distance_to(player.rig.looks_at)), color_of(&"own"))
		return
	var hurts: bool = (player.squad.everyone() if player.squad else [player.operator] as Array[Operator]).any(func(one: Operator) -> bool:
			return one.global_position.distance_to(at) < Grenade.BLAST_M)
	var color: Color = color_of(&"sure" if hurts else &"own")
	var ring: PackedVector2Array = []
	for i: int in RING_POINTS + 1:
		var point: Vector3 = at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / RING_POINTS) * Grenade.DEADLY_M
		if camera.is_position_behind(point):
			return
		ring.append(camera.unproject_position(point))
	draw_polyline(ring, SHADE, 4.5, true)
	draw_polyline(ring, color, 1.8, true)
	draw_circle(middle, 2.5, color)
	write(self, middle + Vector2(0.0, SIZE), "%d m" % roundi(player.operator.global_position.distance_to(at)), color)


## Where somebody is headed.
func _draw_pin(at: Vector2, who: String) -> void:
	draw_small_plate(self, at, SIZE * 0.6, color_of(&"own"))
	draw_texture_rect(WheelView.ICONS[Squad.Order.MOVE], Rect2(at - Vector2.ONE * SIZE * 0.36, Vector2.ONE * SIZE * 0.72), false, color_of(&"own"))
	write(self, at + Vector2(0.0, SIZE), who, color_of(&"own"))


## Something to get to. It's always on the screen, at the edge if need be, and tells how far it is.
func _draw_goal(point: Vector3, icon: Texture2D) -> void:
	var camera: Camera3D = player.camera()
	var at: Vector2 = camera.unproject_position(point)
	var inside: Rect2 = Rect2(Vector2.ZERO, size).grow(-EDGE)
	if camera.is_position_behind(point):
		# Behind the camera everything appears upside down.
		at = size - at
		at.y = size.y
	if not inside.has_point(at):
		var out: Vector2 = at - size / 2.0
		at = size / 2.0 + out * minf(inside.size.x / 2.0 / maxf(absf(out.x), 1.0), inside.size.y / 2.0 / maxf(absf(out.y), 1.0))
	var taken: Array[Rect2] = []
	for panel: Control in _panels:
		if panel.is_visible_in_tree():
			taken.append(panel.get_global_rect())
	at = clear_of(taken, at, size / 2.0)
	var color: Color = Color(color_of(&"goal"), 0.85)
	draw_plate(self, at, SIZE * 0.78, color, 1.6)
	draw_texture_rect(icon, Rect2(at - Vector2.ONE * SIZE * 0.42, Vector2.ONE * SIZE * 0.84), false, color)
	write(self, at + Vector2(0.0, SIZE + 8.0), "%d m" % roundi(player.operator.global_position.distance_to(point)))


## Someone marked for a sync shot: a ring, its number, and how far the mate has got.
func _draw_shot(at: Vector2, shot: SyncShotManager.Shot) -> void:
	var color: Color = color_of(&"locked" if shot.state == SyncShotManager.State.LOCKED else &"waiting")
	draw_plate(self, at, SHOT_SIZE * 0.7, color, 3.0)
	draw_texture_rect(SHOT_ICONS[shot.state], Rect2(at - Vector2.ONE * SIZE / 2.0, Vector2.ONE * SIZE), false, color)
	write(self, at - Vector2(0.0, SHOT_SIZE), str(shot.number), color)


## What a mark stands on: a dark square with its corners cut off, like every panel here.
static func draw_plate(on: CanvasItem, at: Vector2, half: float, edge: Color, wide: float) -> void:
	var near: float = half * 0.55
	var shape: PackedVector2Array = [Vector2(-near, -half), Vector2(near, -half), Vector2(half, -near), Vector2(half, near),
			Vector2(near, half), Vector2(-near, half), Vector2(-half, near), Vector2(-half, -near)]
	shape = Transform2D(0.0, at) * shape
	on.draw_colored_polygon(shape, SHADE)
	shape.append(shape[0])
	on.draw_polyline(shape, edge, wide, true)


## The same with a thin edge, from a picture. There are many of these, and drawing shapes takes a browser far longer.
static func draw_small_plate(on: CanvasItem, at: Vector2, half: float, color: Color) -> void:
	on.draw_texture_rect(PLATE, Rect2(at, Vector2.ZERO).grow(half * PLATE_MARGIN), false, color)


## A line of text around this point, with an edge so it reads on any background.
static func write(on: Control, at: Vector2, text: String, color: Color = Color.WHITE) -> void:
	var font: Font = on.get_theme_default_font()
	var from: Vector2 = at + Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x / 2.0, FONT_SIZE * 0.35)
	on.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 5, SHADE)
	on.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
