class_name RangeMeter
extends Node
## Measures what the weapon in someone's hands really does. The firing range shows it, and the tests rely on it.

const TOGETHER_SECONDS: float = 0.03

## Whose weapon. This node goes under them.
var operator: Operator

# Everything is 0 until it has happened with the weapon that's in their hands now.
## Of the last round as it left the barrel, in metres per second.
var velocity: float = 0.0
## How far the first round of the last burst threw the barrel up, in degrees.
var kick: float = 0.0
## How far away the last shot could be heard.
var heard_m: float = 0.0
## From the hip to the eye.
var raise_seconds: float = 0.0
## The fastest so far, upright and without running.
var walk_speed: float = 0.0
## The most that were ever in it.
var rounds: int = 0
## The last hit on a plate: how far away it was, what all of that shot would have done to somebody's chest, and whether a heavy
## vest would have stopped it.
var hit_m: float = 0.0
var damage: float = 0.0
var is_through: bool = false
## What its sights do for whoever looks through them. Only a player does, so the display fills these in.
var magnifies: float = 0.0
var sees_through_leaves: bool = false

var _weapon: WeaponComponent
var _raising_seconds: float = 0.0
var _last_sound_m: float = 0.0
var _seconds_since_shot: float = INF
var _seconds_since_hit: float = INF


func _ready() -> void:
	operator.fired.connect(_on_fired)
	operator.hit.connect(_on_hit)
	SignalBus.sound_made.connect(func(_at: Vector3, radius: float, maker: Operator) -> void:
		if maker == operator:
			_last_sound_m = radius)


func is_complete() -> bool:
	return velocity > 0.0 and kick > 0.0 and heard_m > 0.0 and raise_seconds > 0.0


func describe() -> String:
	return "%.0f m/s, kicks %.2f degrees, heard up to %.0f m, up in %.2f s" % [velocity, kick, heard_m, raise_seconds]


func _physics_process(delta: float) -> void:
	if operator.weapon != _weapon:
		_weapon = operator.weapon
		velocity = 0.0
		kick = 0.0
		heard_m = 0.0
		raise_seconds = 0.0
		walk_speed = 0.0
		rounds = 0
		hit_m = 0.0
		damage = 0.0
		magnifies = 0.0
	rounds = maxi(rounds, _weapon.rounds)
	_seconds_since_shot += delta
	_seconds_since_hit += delta
	if operator.raised >= 1.0 and _raising_seconds > 0.0:
		raise_seconds = _raising_seconds
		_raising_seconds = 0.0
	elif operator.raised > 0.0 and operator.raised < 1.0:
		_raising_seconds += delta
	elif operator.raised == 0.0:
		_raising_seconds = 0.0
	if operator.stance == Operator.Stance.STAND and not operator.is_sprinting:
		walk_speed = maxf(walk_speed, Vector2(operator.velocity.x, operator.velocity.z).length())


## The sound of a shot goes out right before this.
func _on_fired(kicked: Vector2) -> void:
	for child: Node in operator.weapon.get_children():
		if child is Bullet:
			velocity = (child as Bullet).velocity.length()
	heard_m = _last_sound_m
	if _seconds_since_shot > 0.5:
		kick = kicked.y
	_seconds_since_shot = 0.0


func _on_hit(what: Object, at: Vector3) -> void:
	var steel: Plate.Steel = (what as Hitbox).health as Plate.Steel if what is Hitbox else null
	if not steel:
		return
	hit_m = operator.global_position.distance_to(at)
	# The pellets of one shell arrive together.
	damage = steel.took + (damage if _seconds_since_hit < TOGETHER_SECONDS else 0.0)
	is_through = steel.is_pierced
	_seconds_since_hit = 0.0
