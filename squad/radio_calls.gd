class_name RadioCalls
extends Node
## What the computer's mates say over the radio about the enemies they find: how many, what they are, and where. Those who
## are together make one call, an attack goes before everything else, and there's a pause after each call, so nobody has to
## read all the time. Whoever doesn't get called is still marked.

## It waits this long for others who come with them. When somebody attacks, there's less time.
const GATHERS_SECONDS: float = 0.7
const GATHERS_IN_AN_ATTACK_SECONDS: float = 0.2
const APART_SECONDS: float = 3.5
## Whoever turns up next to somebody from a call belongs to them, for this long.
const REMEMBERS_SECONDS: float = 12.0
## By then it's old news.
const STALE_SECONDS: float = 8.0
const NAMES: Dictionary[Taggable.Kind, String] = {
	Taggable.Kind.GUARD: "guard", Taggable.Kind.HEAVY: "heavy", Taggable.Kind.SNIPER: "sniper", Taggable.Kind.OFFICER: "officer"}
const NUMBERS: Array[String] = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]


class Find:
	extends RefCounted

	var who: Operator
	var enemy: Operator
	var is_attack: bool
	var at: Vector3
	var seconds: float = 0.0


var _waiting: Array[Find] = []
var _called: Array[Find] = []
var _silent_seconds: float = INF

@onready var _squad: Squad = get_parent()


## A mate has found somebody, or gets attacked by them.
func report(who: Operator, enemy: Operator, is_attack: bool = false) -> void:
	for other: Find in _called:
		if (other.is_attack or not is_attack) and other.at.distance_to(enemy.global_position) < SquadMate.COMPANY_M:
			# They're still at it.
			other.seconds = 0.0
			return
	for other: Find in _waiting:
		if other.enemy == enemy:
			other.is_attack = other.is_attack or is_attack
			return
	var find: Find = Find.new()
	find.who = who
	find.enemy = enemy
	find.is_attack = is_attack
	find.at = enemy.global_position
	_waiting.append(find)


func _physics_process(delta: float) -> void:
	_silent_seconds += delta
	for find: Find in _waiting + _called:
		find.seconds += delta
	_called = _called.filter(func(find: Find) -> bool: return find.seconds < REMEMBERS_SECONDS)
	_waiting = _waiting.filter(func(find: Find) -> bool: return find.seconds < STALE_SECONDS and find.enemy.health.state == HealthComponent.State.UP)
	if _waiting.is_empty() or _silent_seconds < APART_SECONDS:
		return
	var first: Find = _waiting[0]
	for find: Find in _waiting:
		if _comes_before(find, first):
			first = find
	if first.seconds >= (GATHERS_IN_AN_ATTACK_SECONDS if first.is_attack else GATHERS_SECONDS):
		_call(first)


## Attackers first, and then whoever is closest to the leader.
func _comes_before(find: Find, other: Find) -> bool:
	if find.is_attack != other.is_attack:
		return find.is_attack
	return find.at.distance_to(_squad.leader.global_position) < other.at.distance_to(_squad.leader.global_position)


func _call(first: Find) -> void:
	var middle: Vector3 = Vector3.ZERO
	var kinds: Array[Taggable.Kind] = []
	for find: Find in _waiting.duplicate():
		if find.at.distance_to(first.at) < SquadMate.COMPANY_M:
			_waiting.erase(find)
			_called.append(find)
			find.is_attack = first.is_attack
			find.seconds = 0.0
			middle += find.enemy.global_position
			kinds.append((find.enemy.get_node("Tag") as Taggable).kind)
	var words: String = words_for(kinds)
	if first.is_attack:
		words = "contact! " + words[0].to_upper() + words.substr(1)
	_silent_seconds = 0.0
	_squad.called.emit(first.who, words, middle / kinds.size())


## As in "two guards and a sniper".
static func words_for(kinds: Array[Taggable.Kind]) -> String:
	var parts: PackedStringArray = []
	for kind: Taggable.Kind in NAMES:
		var many: int = kinds.count(kind)
		if many == 1:
			parts.append(("an " if NAMES[kind][0] in "aeiou" else "a ") + NAMES[kind])
		elif many > 1:
			parts.append("%s %s" % [NUMBERS[many] if many < NUMBERS.size() else str(many), "heavies" if kind == Taggable.Kind.HEAVY else NAMES[kind] + "s"])
	return " and ".join([", ".join(parts.slice(0, -1)), parts[-1]] if parts.size() > 1 else parts)
