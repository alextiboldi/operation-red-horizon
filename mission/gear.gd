class_name Gear
extends Object
## What each of the four carries, made from what the squad owns. Progress keeps it.

const SIDEARM: StringName = Loadout.SIDEARM


## What they usually carry, in the order of Specialist.ALL.
static func usual() -> Array[Loadout]:
	return _all(func(who: Specialist) -> Loadout: return Loadout.from_words(who.usual))


## What they carry now. A file that asks for what can't be, such as one sniper rifle for two, means the usual.
static func four(progress: Node = Progress) -> Array[Loadout]:
	var made: Array[Loadout] = _all(func(who: Specialist) -> Loadout: return Loadout.from_words(progress.loadouts.get(StringName(who.call_sign), PackedStringArray())))
	if made.all(func(one: Loadout) -> bool: return one != null) and _is_possible(made, progress):
		for one: Loadout in made:
			one.main = _with_owned_parts(one.main, progress)
			one.sidearm = _with_owned_parts(one.sidearm, progress)
		return made
	made = usual()
	if not progress.loadouts:
		# From before there were four of them. The first one was the player's.
		var picked: StringName = progress.gear.get(&"weapon", &"")
		if picked in Gunsmith.WEAPONS and picked != SIDEARM and Stock.owned(picked, progress) > 0:
			give(made, 0, picked, progress)
		made[0].main = _from_the_rack(made[0].main[0], progress)
		made[0].sidearm = _from_the_rack(SIDEARM, progress)
	return made


static func loadout(who: Specialist = Specialist.ALL[0], progress: Node = Progress) -> Loadout:
	return four(progress)[Specialist.ALL.find(who)]


static func save(all: Array[Loadout], progress: Node = Progress) -> void:
	for i: int in all.size():
		progress.loadouts[StringName(Specialist.ALL[i].call_sign)] = all[i].words()
	progress.keep()


## How many of these nobody carries.
static func left(id: StringName, all: Array[Loadout], progress: Node = Progress) -> int:
	var count: int = Stock.owned(id, progress)
	for one: Loadout in all:
		count -= one.number_of(id)
	return count


## Hands one of the four this kind of main weapon: one that nobody carries, or else that of whoever has it, who gets theirs.
static func give(all: Array[Loadout], whom: int, weapon: StringName, progress: Node = Progress) -> void:
	var others: Array[Loadout] = all.filter(func(one: Loadout) -> bool: return one.main[0] == weapon)
	if left(weapon, all, progress) > 0:
		all[whom].main = _from_the_rack(weapon, progress)
	elif others:
		swap(all[whom], others[0])


static func swap(one: Loadout, other: Loadout) -> void:
	var before: PackedStringArray = one.main
	one.main = other.main
	other.main = before


## What's on a weapon in this place, or an empty name. `line` is that weapon in the words of a Loadout.
static func part(line: PackedStringArray, slot: WeaponPart.Slot) -> StringName:
	for id: String in line.slice(1):
		if id in Gunsmith.PARTS and Gunsmith.PARTS[id].slot == slot:
			return StringName(id)
	return &""


## This kind of weapon in the hands of one of the four, or for -1 the one that hangs in the rack.
static func weapon_of(kind: StringName, whose: int, progress: Node = Progress) -> PackedStringArray:
	if whose < 0:
		return _from_the_rack(kind, progress)
	var one: Loadout = four(progress)[whose]
	return one.sidearm if kind == SIDEARM else one.main


## Puts a part on it, or for an empty name takes off what's there. Returns whether they can carry that.
static func choose_part(kind: StringName, whose: int, slot: WeaponPart.Slot, id: StringName, progress: Node = Progress) -> bool:
	var all: Array[Loadout] = four(progress)
	if whose >= 0:
		var line: PackedStringArray = weapon_of(kind, whose, progress)
		var before: int = line.find(part(line, slot))
		if before > 0:
			line.remove_at(before)
		if id:
			line.append(id)
		line = _with_owned_parts(line, progress)
		if kind == SIDEARM:
			all[whose].sidearm = line
		else:
			all[whose].main = line
		if all[whose].is_too_heavy():
			return false
	# The next one of its kind gets it, too.
	progress.gear[_key(kind, slot)] = id
	save(all, progress)
	return true


## Gives them this drone with this module below it, or for an empty name none. Without a drone, there's no module. Returns
## whether nobody else has it, and they can carry it.
static func choose_drone(whose: int, kind: StringName, module: StringName, progress: Node = Progress) -> bool:
	var all: Array[Loadout] = four(progress)
	for thing: StringName in all[whose].pack.keys().filter(Stock.is_for_flying):
		all[whose].pack.erase(thing)
	for thing: StringName in [kind, module if kind else &""] as Array[StringName]:
		if thing:
			all[whose].pack[thing] = 1
	if not _is_possible(all, progress):
		return false
	save(all, progress)
	return true


## With the parts that were last on one like it.
static func _from_the_rack(kind: StringName, progress: Node) -> PackedStringArray:
	var line: PackedStringArray = [kind]
	for slot: WeaponPart.Slot in WeaponPart.Slot.values() as Array[WeaponPart.Slot]:
		line.append(progress.gear.get(_key(kind, slot), &""))
	return _with_owned_parts(line, progress)


## Leaves out what nobody has, what doesn't fit, and a second part in the same place.
static func _with_owned_parts(line: PackedStringArray, progress: Node) -> PackedStringArray:
	var made: PackedStringArray = [line[0]]
	for slot: WeaponPart.Slot in WeaponPart.Slot.values() as Array[WeaponPart.Slot]:
		for id: String in line.slice(1):
			if id in Gunsmith.PARTS and Gunsmith.PARTS[id].slot == slot and line[0] in Gunsmith.PARTS[id].fits and Stock.owned(id, progress) > 0:
				made.append(id)
				break
	return made


## Whether there's enough of everything for all of them, and nobody carries too much.
static func _is_possible(all: Array[Loadout], progress: Node) -> bool:
	return not all.any(func(one: Loadout) -> bool: return one.is_too_heavy()) and (Gunsmith.WEAPONS.keys() + Stock.THINGS.keys()).all(func(id: StringName) -> bool: return left(id, all, progress) >= 0)


static func _all(of: Callable) -> Array[Loadout]:
	var made: Array[Loadout] = []
	made.assign(Specialist.ALL.map(of))
	return made


static func _key(on: StringName, slot: WeaponPart.Slot) -> StringName:
	return StringName("%s:%d" % [on, slot])
