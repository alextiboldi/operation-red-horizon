class_name Puppet
extends RefCounted
## Moves an operator the way someone else moved it on another computer, from the looks that arrive of it now and then.

## Someone who gets this far between two looks didn't walk.
const JUMP_M: float = 3.0
## When news was held up on the way, they catch up by this much per tick. That's a little faster than anyone runs, but
## better than a jump.
const CATCHES_UP_M: float = 0.16
const LOOKS_AHEAD_M: float = 100.0

var operator: Operator

var _ticks: PackedInt64Array = []
var _looks: Array[Wire.Look] = []


func _init(who: Operator) -> void:
	operator = who


## How it was at this moment of the other computer's time.
func hear(tick: int, look: Wire.Look) -> void:
	_ticks.append(tick)
	_looks.append(look)


## Puts it where it was at this moment. Places are seen from `origin`.
func show_at(now: float, origin: Vector3) -> void:
	while _ticks.size() > 2 and _ticks[1] <= now:
		_ticks.remove_at(0)
		_looks.remove_at(0)
	if _looks.is_empty():
		return
	var from: Wire.Look = _looks[0]
	var to: Wire.Look = _looks[mini(1, _looks.size() - 1)]
	var share: float = clampf(inverse_lerp(_ticks[0], _ticks[mini(1, _ticks.size() - 1)], now), 0.0, 1.0) if from != to else 0.0
	if from.at.distance_to(to.at) > JUMP_M:
		share = floorf(share)
	var latest: Wire.Look = to if share >= 1.0 else from
	var there: Vector3 = origin + from.at.lerp(to.at, share)
	var here: Vector3 = operator.global_position
	operator.carried_to = here.move_toward(there, CATCHES_UP_M) if here.distance_to(there) < JUMP_M else there
	var way: Vector3 = Vector3.FORWARD.rotated(Vector3.RIGHT, lerpf(from.pitch, to.pitch, share)).rotated(Vector3.UP, lerp_angle(from.yaw, to.yaw, share))
	operator.aim_at = operator.sight().origin + way * LOOKS_AHEAD_M
	operator.lean = lerpf(from.lean, to.lean, share)
	operator.stance = latest.stance
	operator.sprint = latest.does & Wire.Look.SPRINTS
	operator.aiming = latest.does & Wire.Look.AIMS
	operator.alert = latest.does & Wire.Look.KEEPS_WEAPON_UP
	operator.talk = latest.does & Wire.Look.TALKS
	operator.use = latest.does & Wire.Look.USES
	operator.changes_battery = latest.does & Wire.Look.CHANGES_BATTERY
	operator.lays = latest.does & Wire.Look.LAYS
	operator.treats = latest.does & Wire.Look.TREATS
	operator.throwing = &"smoke" if latest.does & Wire.Look.THROWS[&"smoke"] else &"flash" if latest.does & Wire.Look.THROWS[&"flash"] else &""
	if latest.weapon < operator.weapons.size():
		operator.equip(latest.weapon)
	if latest.does & Wire.Look.RELOADS and operator.weapon.reload_left <= 0.0:
		operator.weapon.show_reload()


## From here on somebody else steers it.
func let_go() -> void:
	operator.carried_to = Vector3.INF
	operator.velocity = Vector3.ZERO
	operator.move = Vector3.ZERO
	operator.lean = 0.0
	operator.sprint = false
	operator.aiming = false
	operator.alert = false
	operator.talk = false
	operator.use = false
	operator.throwing = &""
	operator.break_off()
	_ticks.clear()
	_looks.clear()
