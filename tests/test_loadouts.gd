extends TestCase
## Stories 15.1 and 15.2: one stock for four loadouts, and what they weigh.

const LEAD: int = 0
const ASH: int = 1
const KITE: int = 2
const VEGA: int = 3


func test_the_stock_is_enough_for_everyone_and_a_little_more() -> void:
	Region.is_gear_open = false
	var progress: Node = add_progress("stock")
	var four: Array[Loadout] = Gear.four(progress)
	expect(four.map(func(one: Loadout) -> String: return one.main[0]) == ["rifle", "heavy", "smg", "sniper"], "they start with %s" % [_mains(four)])
	expect(Stock.owned(&"rifle", progress) == 2 and Gear.left(&"rifle", four, progress) == 1, "there isn't a second rifle")
	expect(Gear.left(&"shotgun", four, progress) == 1 and Gear.left(&"sniper", four, progress) == 0, "somebody has the shotgun, or nobody the sniper rifle")
	expect(Stock.owned(&"drone", progress) == 2 and Gear.left(&"drone", four, progress) == 0 and Gear.left(&"battery", four, progress) == 0, "drones or batteries lie around")
	for id: StringName in Stock.AT_START:
		expect(id in Gunsmith.WEAPONS or id in Gunsmith.PARTS or id in Stock.THINGS, "there's a %s, whatever that is" % id)
	# Whatever is bought comes on top, and what a place earns.
	progress.stock[&"sniper"] = 1
	progress.best[&"alpine"] = 100
	expect(Stock.owned(&"sniper", progress) == 2 and Stock.owned(&"bipod", progress) == 1 and Stock.owned(&"scope", progress) == 0, "doesn't count what's new")
	Region.is_gear_open = true
	var missing: Array = (Gunsmith.WEAPONS.keys() + Gunsmith.PARTS.keys() + Stock.THINGS.keys()).filter(func(id: StringName) -> bool: return Stock.owned(id, progress) < 1)
	expect(missing.is_empty(), "nobody can try out %s" % [missing])


func test_the_one_sniper_rifle_changes_hands() -> void:
	Region.is_gear_open = false
	var progress: Node = add_progress("swap")
	var four: Array[Loadout] = Gear.four(progress)
	Gear.give(four, LEAD, &"sniper", progress)
	expect(_mains(four) == ["sniper suppressor", "heavy", "smg suppressor", "rifle suppressor"], "after Lead takes it, they have %s" % [_mains(four)])
	Gear.give(four, VEGA, &"shotgun", progress)
	expect(_mains(four)[VEGA] == "shotgun" and Gear.left(&"rifle", four, progress) == 2 and Gear.left(&"shotgun", four, progress) == 0, "Vega's rifle isn't back in the rack")
	Gear.save(four, progress)
	expect(_mains(Gear.four(add_progress("swap", false))) == _mains(four), "it's all gone after a refresh")
	# Two of them in somebody's file.
	four[KITE].main = four[LEAD].main
	Gear.save(four, progress)
	expect(_mains(Gear.four(progress)) == _mains(Gear.usual()), "two people have the one sniper rifle: %s" % [_mains(Gear.four(progress))])
	Region.is_gear_open = true


func test_a_file_that_makes_no_sense_means_the_usual() -> void:
	Region.is_gear_open = false
	var progress: Node = add_progress("nonsense")
	for lines: Array in [["laser", "pistol"], ["rifle"], ["rifle", "pistol", "drone 2"], ["rifle", "pistol", "battery 4"], ["rifle", "pistol", "charge -1"], ["heavy", "pistol", "battery 1"]]:
		progress.loadouts.clear()
		Gear.save(Gear.usual(), progress)
		progress.loadouts[&"Lead"] = PackedStringArray(lines)
		expect(_words(Gear.four(progress)) == _words(Gear.usual()), "%s makes %s" % [lines, _words(Gear.four(progress))])
	# A part that nobody has yet is only left out.
	progress.loadouts[&"Lead"] = PackedStringArray(["rifle suppressor scope no_such_thing compensator", "pistol scope", "drone 1"])
	expect(_words(Gear.four(progress))[LEAD] == "rifle suppressor|pistol|drone 1", "Lead gets %s" % _words(Gear.four(progress))[LEAD])
	progress.best[&"forest"] = 100
	expect(_words(Gear.four(progress))[LEAD] == "rifle suppressor scope|pistol|drone 1", "after the win, Lead gets %s" % _words(Gear.four(progress))[LEAD])
	Region.is_gear_open = true


## Before there were four loadouts, Progress only kept one weapon for the player, and the parts on each.
func test_an_old_save_keeps_everything() -> void:
	Region.is_gear_open = false
	var progress: Node = add_progress("old")
	progress.best.assign({&"forest": 180, &"alpine": 120})
	progress.gear.assign({&"weapon": &"sniper", &"sniper:0": &"barrel_long", &"sniper:4": &"bipod", &"rifle:1": &"suppressor", &"rifle:2": &"scope", &"pistol:1": &"suppressor"})
	var four: Array[Loadout] = Gear.four(progress)
	expect(_words(four)[LEAD] == "sniper barrel_long bipod|pistol suppressor|drone 1|battery 1", "the player has %s" % _words(four)[LEAD])
	expect(_mains(four)[VEGA] == "rifle suppressor", "Vega has %s" % _mains(four)[VEGA])
	expect(Gear.left(&"sniper", four, progress) == 0 and Stock.owned(&"scope", progress) == 1, "something they've earned is gone")
	# What comes from the rack has the parts that were on it last.
	Gear.give(four, KITE, &"rifle", progress)
	expect(_mains(four)[KITE] == "rifle suppressor scope", "Kite gets %s" % _mains(four)[KITE])
	Gear.save(Gear.usual(), progress)
	expect(_words(Gear.four(progress)) == _words(Gear.usual()), "the usual loadouts don't come back")
	Region.is_gear_open = true


func test_parts_belong_to_whoever_has_the_weapon() -> void:
	var progress: Node = add_progress("parts")
	Gear.choose_part(&"rifle", LEAD, WeaponPart.Slot.OPTIC, &"scope", progress)
	Gear.choose_part(&"pistol", KITE, WeaponPart.Slot.MUZZLE, &"suppressor", progress)
	Gear.choose_part(&"heavy", ASH, WeaponPart.Slot.UNDER, &"bipod", progress)
	Gear.choose_part(&"heavy", ASH, WeaponPart.Slot.UNDER, &"", progress)
	# This one hangs in the rack.
	Gear.choose_part(&"shotgun", -1, WeaponPart.Slot.OPTIC, &"red_dot", progress)
	var four: Array[Loadout] = Gear.four(add_progress("parts", false))
	expect(_words(four).map(func(words: String) -> String: return words.get_slice("|", 0) + "|" + words.get_slice("|", 1)) == ["rifle suppressor scope|pistol", "heavy|pistol suppressor", "smg suppressor|pistol suppressor", "sniper suppressor|pistol"], "they have %s" % [_words(four)])
	expect(four[LEAD].weapons()[0].magnification > 2.0, "the scope isn't on it")
	Gear.give(four, VEGA, &"shotgun", progress)
	expect(_mains(four)[VEGA] == "shotgun red_dot", "Vega gets %s" % _mains(four)[VEGA])


## Story 15.2. The numbers come from docs/research.md.
func test_everything_they_carry_weighs_something() -> void:
	var four: Array[Loadout] = Gear.usual()
	expect(_kilos(four) == ["20.2", "25.7", "21.9", "20.3"], "the usual loadouts weigh %s" % [_kilos(four)])
	expect(_paces(four) == ["1.00", "1.00", "1.00", "1.00"], "somebody is slow with what they usually carry: %s" % [_paces(four)])
	Gear.swap(four[LEAD], four[VEGA])
	expect(_kilos(four)[LEAD] == "21.9" and _kilos(four)[VEGA] == "18.6" and _paces(four)[LEAD] == "1.00", "with Vega's rifle, Lead carries %s kg" % _kilos(four)[LEAD])
	four = Gear.usual()
	Gear.swap(four[LEAD], four[ASH])
	expect(_kilos(four)[LEAD] == "26.9" and _paces(four)[LEAD] == "0.91", "with the machine gun, Lead carries %s kg at %s" % [_kilos(four)[LEAD], _paces(four)[LEAD]])


## A part that makes it too much stays where it is. Otherwise everybody's things would be gone.
func test_a_part_that_would_be_too_heavy_stays_off() -> void:
	var progress: Node = add_progress("one_part_more")
	progress.stock.assign({&"charge": 20, &"flash": 20})
	var four: Array[Loadout] = Gear.usual()
	four[LEAD].pack[&"charge"] = 9
	four[LEAD].pack[&"flash"] = 7
	expect(snappedf(four[LEAD].weight_kg(), 0.1) == 32.7, "Lead already carries %.1f kg" % four[LEAD].weight_kg())
	Gear.save(four, progress)
	var before: Array = _words(four)
	expect(not Gear.choose_part(&"rifle", LEAD, WeaponPart.Slot.OPTIC, &"thermal", progress) and _words(Gear.four(progress)) == before, "after a thermal sight, they have %s" % [_words(Gear.four(progress))])
	expect(Gear.choose_part(&"rifle", LEAD, WeaponPart.Slot.OPTIC, &"red_dot", progress) and "red_dot" in _words(Gear.four(progress))[LEAD], "not even a red dot")
	expect(not Gear.choose_drone(LEAD, &"drone_long", &"", progress) and Gear.four(progress)[LEAD].drone() == &"drone", "takes a drone that's too heavy")


## Stories 16.4 and 16.5. One for each, as long as there are any, and never a module without one.
func test_everybody_picks_their_own_drone() -> void:
	Region.is_gear_open = false
	var progress: Node = add_progress("drones")
	progress.stock.assign({&"drone_micro": 1, &"speaker": 1})
	expect(Gear.choose_drone(VEGA, &"drone_micro", &"speaker", progress), "Vega can't have the new one")
	expect(_words(Gear.four(progress))[VEGA] == "sniper suppressor|pistol|drone_micro 1|speaker 1", "Vega has %s" % _words(Gear.four(progress))[VEGA])
	expect(not Gear.choose_drone(ASH, &"drone_micro", &"", progress) and not Gear.choose_drone(LEAD, &"drone", &"speaker", progress), "two people have the only one")
	expect(Gear.four(progress)[LEAD].drone() == &"drone" and Gear.four(progress)[LEAD].number_of(&"battery") == 1, "Lead's is gone")
	expect(Gear.choose_drone(VEGA, &"", &"speaker", progress) and Gear.four(progress)[VEGA].module() == &"", "carries a speaker without a drone")
	expect(Gear.choose_drone(LEAD, &"drone_micro", &"speaker", progress) and Gear.left(&"drone", Gear.four(progress), progress) == 1, "Lead can't change")
	Region.is_gear_open = true


func test_nobody_packs_more_than_33_kg() -> void:
	var progress: Node = add_progress("heavy")
	progress.stock.assign({&"charge": 20, &"battery": 20})
	var four: Array[Loadout] = Gear.usual()
	four[LEAD] = Loadout.from_words(["rifle suppressor", "pistol", "battery 9", "charge 9"])
	expect(_kilos(four)[LEAD] == "33.0" and _paces(four)[LEAD] == "0.80" and not four[LEAD].is_too_heavy(), "33 kg are too much")
	Gear.save(four, progress)
	expect(_words(Gear.four(progress)) == _words(four), "Lead can't have it: %s" % [_words(Gear.four(progress))])
	four[LEAD].sidearm = ["pistol", "suppressor"]
	expect(four[LEAD].is_too_heavy(), "%s kg aren't too much" % _kilos(four)[LEAD])
	Gear.save(four, progress)
	expect(_words(Gear.four(progress)) == _words(Gear.usual()), "carries %s" % _words(Gear.four(progress))[LEAD])


## Up to 22 kg nobody gets slower, and from there on by up to a fifth. Ash only from 28 kg.
func test_weight_slows_people_down() -> void:
	add_floor()
	var packs: Array[Array] = [
		["Lead", ["rifle suppressor", "pistol", "drone 1", "battery 4"], 1.0], ["Lead", ["heavy", "pistol", "drone 1", "battery 1"], 0.911],
		["Lead", ["rifle suppressor", "pistol", "battery 9", "charge 9"], 0.8], ["Ash", ["heavy", "pistol suppressor", "battery 2", "charge 1"], 1.0],
		["Ash", ["heavy", "pistol suppressor", "battery 2", "charge 6"], 0.911]]
	var walkers: Array[Operator] = []
	for i: int in packs.size():
		var one: Operator = OPERATOR.instantiate()
		one.side = Operator.SQUAD
		one.call_sign = packs[i][0]
		one.position = Vector3(i * 2.0, 0.0, 0.0)
		add_child(one)
		one.carry(Loadout.from_words(PackedStringArray(packs[i][1])))
		one.move = Vector3.FORWARD
		walkers.append(one)
	await wait(1.0)
	var from: Array = walkers.map(func(one: Operator) -> float: return one.position.z)
	await wait(2.0)
	for i: int in packs.size():
		var speed: float = (from[i] - walkers[i].position.z) / 2.0 / Operator.SPEED[Operator.Stance.STAND]
		expect(absf(speed - packs[i][2]) < 0.005, "%s with %s goes at %.3f instead of %.3f" % [packs[i][0], packs[i][1], speed, packs[i][2]])


func _kilos(four: Array[Loadout]) -> Array:
	return four.map(func(one: Loadout) -> String: return "%.1f" % one.weight_kg())


func _paces(four: Array[Loadout]) -> Array:
	return range(four.size()).map(func(i: int) -> String: return "%.2f" % four[i].pace(Specialist.ALL[i]))


func _mains(four: Array[Loadout]) -> Array:
	return four.map(func(one: Loadout) -> String: return " ".join(one.main))


func _words(four: Array[Loadout]) -> Array:
	return four.map(func(one: Loadout) -> String: return "|".join(one.words()))
