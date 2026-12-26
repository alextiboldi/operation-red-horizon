class_name Loadout
extends RefCounted
## What one of the squad carries: a main weapon and a pistol, each with parts on it, and what's in the pack.

const SIDEARM: StringName = &"pistol"
## What everyone wears: vest, helmet, radio, night vision and water.
const WORN_KG: float = 11.0
## More than this, nobody can carry.
const MOST_KG: float = 33.0
## The share of their speed that somebody loses with that much.
const SLOWS_BY: float = 0.2
const MOST_LETTERS: int = 200

## A weapon's name, and then what's on it.
var main: PackedStringArray
var sidearm: PackedStringArray
var pack: Dictionary[StringName, int] = {}


## What such words stand for, or null if they make no sense: a line for each weapon, and then one for each thing in the pack,
## as in "battery 2". Anyone can send some.
static func from_words(lines: PackedStringArray) -> Loadout:
	if lines.size() < 2 or lines.size() > 2 + Stock.THINGS.size():
		return null
	var made: Loadout = Loadout.new()
	made.main = lines[0].left(MOST_LETTERS).split(" ", false)
	made.sidearm = lines[1].left(MOST_LETTERS).split(" ", false)
	if not made.main or not made.sidearm or made.main[0] == SIDEARM or made.main[0] not in Gunsmith.WEAPONS or made.sidearm[0] != SIDEARM:
		return null
	for line: String in lines.slice(2):
		var thing: StringName = StringName(line.get_slice(" ", 0))
		var number: int = line.get_slice(" ", 1).to_int() if line.get_slice_count(" ") == 2 else 0
		if thing not in Stock.THINGS or thing in made.pack or number < 1 or number > Stock.THINGS[thing].most:
			return null
		made.pack[thing] = number
	# One drone at most, and only one thing on it.
	var drones: int = made._kinds_among(Drone.KINDS.keys())
	return made if drones <= 1 and made._kinds_among(Drone.MODULES) <= drones else null


func words() -> PackedStringArray:
	var lines: PackedStringArray = [" ".join(main), " ".join(sidearm)]
	for thing: StringName in Stock.THINGS:
		if number_of(thing) > 0:
			lines.append("%s %d" % [thing, pack[thing]])
	return lines


## How many of these are in it, weapons included.
func number_of(thing: StringName) -> int:
	return pack.get(thing, 0) + int(main[0] == thing) + int(sidearm[0] == thing)


## Which drone is in it, by its name in Drone.KINDS, or an empty one.
func drone() -> StringName:
	return _first_of(Drone.KINDS.keys())


## What's on that, by its name in Drone.MODULES.
func module() -> StringName:
	return _first_of(Drone.MODULES)


func _first_of(things: Array) -> StringName:
	for thing: StringName in things:
		if number_of(thing) > 0:
			return thing
	return &""


func _kinds_among(things: Array) -> int:
	return things.filter(func(thing: StringName) -> bool: return thing in pack).size()


## Spare magazines from the pack are for the first one.
func weapons() -> Array[WeaponData]:
	var made: Array[WeaponData] = [build(main), build(sidearm)]
	made[0].spare_magazines += number_of(&"magazine")
	return made


## Everything counts, also what everyone wears and the magazines that come with each weapon.
func weight_kg() -> float:
	var sum: float = WORN_KG
	for data: WeaponData in weapons():
		sum += data.weight_kg + data.spare_magazines * data.magazine_kg
	for thing: StringName in pack:
		sum += Stock.THINGS[thing].weight_kg * pack[thing]
	return sum


## What one more of these would weigh.
func weight_of(thing: StringName) -> float:
	return build(main).magazine_kg if thing == &"magazine" else Stock.THINGS[thing].weight_kg


func is_too_heavy() -> bool:
	return weight_kg() > MOST_KG + 0.01


## The share of the usual speed that this one of the four has left with all of it. Things that are used up on the way don't
## change that any more.
func pace(who: Specialist) -> float:
	return 1.0 - SLOWS_BY * clampf((weight_kg() - who.free_kg) / (MOST_KG - Specialist.FREE_KG), 0.0, 1.0)


## The weapon that such a line stands for.
static func build(what: PackedStringArray) -> WeaponData:
	var parts: Array[StringName] = []
	parts.assign(what.slice(1))
	return Gunsmith.build(what[0], parts)
