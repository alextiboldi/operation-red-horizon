class_name WheelView
extends Control
## Draws the command wheel while its key is held.

const TITLES: Dictionary[Squad.Order, String] = {
	Squad.Order.MOVE: "Move",
	Squad.Order.LOOK: "Look there",
	Squad.Order.ADVANCE: "Advance",
	Squad.Order.OPEN_FIRE: "Open fire",
	Squad.Order.SYNC_SHOT: "Sync shot",
	Squad.Order.REGROUP: "Regroup",
	Squad.Order.HOLD_FIRE: "Hold fire",
	Squad.Order.STAY: "Stay",
	Squad.Order.GO: "Go",
	Squad.Order.THROW_SMOKE: "Throw smoke",
	Squad.Order.THROW_FLASH: "Throw flash",
	Squad.Order.LAUNCH: "Launch grenade",
}
const ICONS: Dictionary[Squad.Order, Texture2D] = {
	Squad.Order.MOVE: preload("res://ui/icons/map-pin.svg"),
	Squad.Order.LOOK: preload("res://ui/icons/eye.svg"),
	Squad.Order.ADVANCE: preload("res://ui/icons/chevrons-up.svg"),
	Squad.Order.OPEN_FIRE: preload("res://ui/icons/flame.svg"),
	Squad.Order.SYNC_SHOT: preload("res://ui/icons/target.svg"),
	Squad.Order.REGROUP: preload("res://ui/icons/users.svg"),
	Squad.Order.HOLD_FIRE: preload("res://ui/icons/hand.svg"),
	Squad.Order.STAY: preload("res://ui/icons/anchor.svg"),
	Squad.Order.GO: preload("res://ui/icons/play.svg"),
	Squad.Order.THROW_SMOKE: preload("res://ui/icons/cloud-fog.svg"),
	Squad.Order.THROW_FLASH: preload("res://ui/icons/zap.svg"),
	Squad.Order.LAUNCH: preload("res://ui/icons/bomb.svg"),
}
const WORK: Texture2D = preload("res://ui/icons/wrench.svg")
const INNER: float = 66.0
const OUTER: float = 186.0
## What there is to throw sticks out, because there's less room for it.
const STICKS_OUT: float = 52.0
const GAP: float = 0.03
const ICON_SIZE: float = 34.0
const FONT_SIZE: int = 16
const IDLE: Color = Color(0.027, 0.035, 0.043, 0.78)
const PICKED: Color = Color(0.8, 0.2, 0.1, 0.92)
const EDGE: Color = Color(0.91, 0.93, 0.9, 0.3)
const FADED: Color = Color(1.0, 1.0, 1.0, 0.5)
const NUMBERS_APART: float = 26.0
## Finding the place on the walking map takes long in a browser, so it doesn't do that for every picture.
const LOOKS_EVERY_FRAMES: int = 8

var player: PlayerController

var _task: Usable
var _until_look: int = 0


## Where there's something to see to, "Move" says what that is. At a mark, "Open fire" is about that one.
static func title_of(order: Squad.Order, task: Usable, mark: Taggable = null) -> String:
	if order == Squad.Order.OPEN_FIRE and mark:
		return "Pin them down" if mark.kind in Markers.PEOPLE else "Shoot at it"
	return task.title() if task and order == Squad.Order.MOVE else TITLES[order]


func labels() -> Array[String]:
	return player.wheel.orders().map(func(order: Squad.Order) -> String: return TITLES[order]) as Array[String]


func _process(_delta: float) -> void:
	visible = player.wheel.is_open
	_until_look = _until_look - 1 if visible else 0
	if visible:
		if _until_look <= 0:
			_until_look = LOOKS_EVERY_FRAMES
			_task = player.task_there()
		queue_redraw()


func _draw() -> void:
	var task: Usable = _task if is_instance_valid(_task) else null
	var mark: Taggable = player.mark_there()
	var orders: Array[Squad.Order] = player.wheel.orders()
	var turns: Array[float] = []
	turns.assign(orders.map(CommandWheel.turn_of))
	var places: PackedVector2Array = []
	for i: int in orders.size():
		var order: Squad.Order = orders[i]
		# Halfway to its neighbours.
		var from: float = turns[i] - fposmod(turns[i] - turns[i - 1], TAU) / 2.0 - PI / 2.0 + GAP
		var to: float = turns[i] + fposmod(turns[(i + 1) % orders.size()] - turns[i], TAU) / 2.0 - PI / 2.0 - GAP
		var outer: float = OUTER + (STICKS_OUT if order in CommandWheel.THROWS else 0.0)
		draw_arc(size / 2.0, (INNER + outer) / 2.0, from, to, 24, PICKED if i == player.wheel.picked() else IDLE, outer - INNER, true)
		for radius: float in [INNER, outer] as Array[float]:
			draw_arc(size / 2.0, radius, from, to, 24, EDGE, 1.5, true)
		places.append(size / 2.0 + Vector2.from_angle((from + to) / 2.0) * (outer - (OUTER - INNER) / 2.0))
	# On top of everything, because words can be wider than what they stand on.
	for i: int in orders.size():
		var order: Squad.Order = orders[i]
		var at: Vector2 = places[i]
		draw_texture_rect(WORK if task and order == Squad.Order.MOVE else ICONS[order], Rect2(at - Vector2(ICON_SIZE / 2.0, ICON_SIZE), Vector2.ONE * ICON_SIZE), false)
		var words: PackedStringArray = title_of(order, task, mark).split(" ") if order in CommandWheel.THROWS else PackedStringArray([title_of(order, task, mark)])
		for line: int in words.size():
			Markers.write(self, at + Vector2.DOWN * FONT_SIZE * (1.0 + line), words[line])
	var others: Array[SquadMate] = player.squad.others_than(player.operator)
	var whom: int = player.wheel.whom
	draw_circle(size / 2.0, INNER - 6.0, Color(IDLE, 0.92))
	Markers.write(self, size / 2.0 + Vector2.UP * FONT_SIZE * 0.6, others[whom].operator.call_sign if whom >= 0 else "Everyone")
	for i: int in others.size():
		Markers.write(self, size / 2.0 + Vector2((i - 1) * NUMBERS_APART, FONT_SIZE), Settings.key_name(PlayerController.PICKS[i]), Color.WHITE if i == whom else FADED)
