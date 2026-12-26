class_name CommandWheel
extends RefCounted
## Eight orders in a circle: hold the key, flick the mouse toward one, let go. A number in between says whom it's for.
## If they've got something to throw, there's an order for that, too.

signal chosen(order: Squad.Order)

## Clockwise from the top.
const ORDERS: Array[Squad.Order] = [
	Squad.Order.MOVE, Squad.Order.LOOK, Squad.Order.ADVANCE, Squad.Order.OPEN_FIRE,
	Squad.Order.SYNC_SHOT, Squad.Order.HOLD_FIRE, Squad.Order.REGROUP, Squad.Order.STAY]
## In between, in radians, so that all the others stay where they are.
const THROWS: Dictionary[Squad.Order, float] = {Squad.Order.THROW_SMOKE: TAU * 0.5625, Squad.Order.THROW_FLASH: TAU * 0.4375, Squad.Order.LAUNCH: TAU * 0.3125}
## A flick shorter than this doesn't count, in pixels.
const SHORTEST: float = 22.0
const LONGEST: float = 90.0

var is_open: bool = false
## Which of the others the next order is for, in the order of the list on the screen, or -1 for all of them.
var whom: int = -1
## Tells whether anybody it's for has one of these, by the names in Grenade.MODELS.
var has: Callable = func(_thing: StringName) -> bool: return false

var _flicked: Vector2 = Vector2.ZERO


func open() -> void:
	is_open = true
	whom = -1
	_flicked = Vector2.ZERO


## Only for this one. The same number again makes it for everyone.
func pick(which: int) -> void:
	whom = -1 if which == whom else which


func flick(by: Vector2) -> void:
	_flicked = (_flicked + by).limit_length(LONGEST)


## Which way to flick for this one.
static func direction_of(order: Squad.Order) -> Vector2:
	return Vector2.UP.rotated(turn_of(order))


## The same as an angle, clockwise from the top.
static func turn_of(order: Squad.Order) -> float:
	return THROWS[order] if order in THROWS else TAU * ORDERS.find(order) / ORDERS.size()


## All that there are right now, clockwise from the top.
func orders() -> Array[Squad.Order]:
	var all: Array[Squad.Order] = ORDERS.duplicate()
	for order: Squad.Order in THROWS:
		if has.call(Squad.THROWS[order]):
			all.append(order)
	all.sort_custom(func(a: Squad.Order, b: Squad.Order) -> bool: return turn_of(a) < turn_of(b))
	return all


## Which of those the mouse is on by now, or -1.
func picked() -> int:
	if not is_open or _flicked.length() < SHORTEST:
		return -1
	var off: Array = orders().map(func(order: Squad.Order) -> float: return absf(_flicked.angle_to(direction_of(order))))
	return off.find(off.min())


func cancel() -> void:
	is_open = false


## Gives the order that the mouse is on.
func close() -> void:
	var index: int = picked()
	is_open = false
	if index >= 0:
		chosen.emit(orders()[index])
