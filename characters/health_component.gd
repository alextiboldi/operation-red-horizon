class_name HealthComponent
extends Node
## How much punishment someone can take, and what happens when it runs out.

## Hit, and still standing.
signal hurt
signal went_down
signal got_up
signal died

enum State { UP, DOWN, DEAD }

## One rifle round to the head ends any fight; legs and arms take more.
const DAMAGE_TAKEN: Dictionary[Hitbox.Zone, float] = {
	Hitbox.Zone.HEAD: 4.0,
	Hitbox.Zone.TORSO: 1.0,
	Hitbox.Zone.LIMB: 0.6,
}
## The share of health someone has when they get back up.
const HEALTH_AFTER_HELP: float = 0.5
## Someone who hasn't been hit for so long starts to feel better, if they're the kind that does.
const BREATH_SECONDS: float = 7.0
const RECOVERS_PER_SECOND: float = 6.0
## The share of a hit to the torso that a heavy vest lets through.
const THROUGH_HEAVY_VEST: float = 2.0 / 3.0

@export var maximum: float = 100.0
## Class of the vest, which covers the torso. It stops rounds that penetrate less. 0 is no vest.
@export var armour: int = 0
## The share of every hit that gets through to it. Plates and training soak up the rest.
@export var damage_share: float = 1.0
## Up to this share of its health it recovers by itself. The rest takes first aid.
@export var recovers_to: float = 0.0
## How long a teammate has to start helping. 0 means no second chance.
@export var bleed_out_seconds: float = 60.0

## A server says how it is, so nothing that happens here changes it.
var is_told: bool = false
## People only practise here.
var is_safe: bool = false
## Wears a heavy vest on top of the usual one.
var has_heavy_vest: bool = false
## How far its middle is above the ground, for things that aren't people.
var middle_m: float = 0.0

var health: float = 0.0
var state: State = State.UP
var bleed_out_left: float = 0.0
## Someone is helping, so it doesn't get worse.
var is_treated: bool = false

var _calm_seconds: float = 0.0


func _ready() -> void:
	health = maximum
	add_to_group("healths")


func _physics_process(delta: float) -> void:
	if is_told:
		return
	_calm_seconds += delta
	if state == State.UP and _calm_seconds > BREATH_SECONDS and health < maximum * recovers_to:
		health = minf(health + RECOVERS_PER_SECOND * delta, maximum * recovers_to)
	elif state == State.DOWN and not is_treated:
		bleed_out_left -= delta
		if bleed_out_left <= 0.0:
			_die()


## Returns whether the round got through.
func take_hit(data: WeaponData, zone: Hitbox.Zone) -> bool:
	if zone == Hitbox.Zone.TORSO and stops(data):
		return false
	take_damage(data.damage * DAMAGE_TAKEN[zone] * damage_share * (THROUGH_HEAVY_VEST if has_heavy_vest and zone == Hitbox.Zone.TORSO else 1.0))
	return true


## Whether one round to the head is enough.
func falls_to(data: WeaponData) -> bool:
	return data.damage * DAMAGE_TAKEN[Hitbox.Zone.HEAD] * damage_share >= health


## Whether its vest does, wherever there is one.
func stops(data: WeaponData) -> bool:
	return data.penetration < armour


func take_damage(amount: float) -> void:
	if state != State.UP or is_told or is_safe:
		return
	health = maxf(health - amount, 0.0)
	_calm_seconds = 0.0
	if health > 0.0:
		hurt.emit()
		return
	if bleed_out_seconds > 0.0:
		state = State.DOWN
		bleed_out_left = bleed_out_seconds
		went_down.emit()
	else:
		_die()


func middle() -> Vector3:
	var whose: Node3D = get_parent()
	return (whose as Operator).middle() if whose is Operator else whose.global_position + Vector3.UP * middle_m


## Tied up. That doesn't kill anyone, and nobody gets up from it by themselves.
func restrain() -> void:
	if state == State.DEAD or is_told:
		return
	bleed_out_left = INF
	if state == State.UP:
		state = State.DOWN
		went_down.emit()


func is_hurt() -> bool:
	return state == State.UP and health < maximum


## Wounds are treated.
func heal() -> void:
	if state == State.UP and not is_told:
		health = maximum


func get_up() -> void:
	if state != State.DOWN or is_told:
		return
	state = State.UP
	health = maximum * HEALTH_AFTER_HELP
	got_up.emit()


## What the server says: how much of its health is left, and what state that leaves it in.
func be_told(share: float, now: State) -> void:
	var is_worse: bool = maximum * share < health
	health = maximum * share
	if now == state:
		if is_worse and state == State.UP:
			hurt.emit()
		return
	state = now
	match now:
		State.UP:
			got_up.emit()
		State.DOWN:
			went_down.emit()
		State.DEAD:
			died.emit()


func _die() -> void:
	state = State.DEAD
	died.emit()
