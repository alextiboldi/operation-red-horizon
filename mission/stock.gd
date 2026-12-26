class_name Stock
extends Object
## Everything the squad owns, counted. A weapon can only be in one pair of hands, and a battery in one pack, but a part goes on
## every weapon it fits.


## Something for the pack.
class Thing:
	var title: String
	var icon: String
	var weight_kg: float
	## So many fit into one pack, apart from what they weigh.
	var most: int
	## What it's good for, in a sentence.
	var does: String

	func _init(title_: String, icon_: String, weight_kg_: float, most_: int, does_: String) -> void:
		title = title_
		icon = icon_
		weight_kg = weight_kg_
		most = most_
		does = does_


## Where the weights come from is in docs/research.md. Loadout knows what a magazine weighs.
static var THINGS: Dictionary[StringName, Thing] = {
	&"drone_micro": Thing.new("Micro drone", "drone", 0.3, 1, "Hardly anybody hears it, and it weighs next to nothing. It sees less, and doesn't stay up for long."),
	&"drone": Thing.new("Standard drone", "drone", 1.0, 1, "From 30 m up, it sees most of a camp, and nobody hears it."),
	&"drone_long": Thing.new("Long-endurance drone", "drone", 2.0, 1, "It stays up the longest and sees the furthest, but it's loud. Keep it high up."),
	&"night_camera": Thing.new("Night camera", "moon", 0.2, 1, "With it, the drone sees as far at night as during the day."),
	&"thermal_camera": Thing.new("Thermal camera", "thermometer", 0.3, 1, "Shows who's warm, at night too, and even behind leaves, in fog and in smoke."),
	&"speaker": Thing.new("Speaker", "megaphone", 0.4, 1, "Throws a voice to where the drone looks. Guards within 30 m of that place go there."),
	&"pulse": Thing.new("Pulse", "zap-off", 0.6, 1, "Lamps and alarms within 25 m of the drone go out for 20 seconds. Takes a quarter of a battery."),
	&"battery": Thing.new("Spare battery", "battery", 0.6, 9, "Fits every drone, and makes one more flight."),
	&"charge": Thing.new("Charge", "bomb", 1.0, 9, "Opens a weak wall, or waits on the ground until you set it off."),
	&"first_aid": Thing.new("First aid kit", "bandage", 0.7, 9, "Heals whoever carries it, once."),
	&"smoke": Thing.new("Smoke grenade", "cloud-fog", 0.5, 9, "Hides whoever is behind it for half a minute."),
	&"flash": Thing.new("Flash grenade", "zap", 0.5, 9, "Blinds everyone who sees it go off for four seconds."),
	&"magazine": Thing.new("Magazine", "rows-4", 0.0, 9, "For the main weapon. The computer's mates never run out."),
	&"vest": Thing.new("Heavy vest", "shield", 6.0, 1, "Takes a third off every hit to the body."),
}

## What a new player has. Everyone's usual loadout can be made from it.
const AT_START: Dictionary[StringName, int] = {
	&"rifle": 2, &"smg": 1, &"shotgun": 1, &"sniper": 1, &"heavy": 1, &"pistol": 4, &"suppressor": 1, &"red_dot": 1,
	&"drone": 2, &"battery": 3, &"charge": 2}
## What one more of them costs, in credits. What isn't here comes from winning a place. docs/research.md has the sums.
const PRICES: Dictionary[StringName, int] = {
	&"rifle": 400, &"smg": 400, &"shotgun": 400, &"marksman": 900, &"sniper": 1000, &"heavy": 1200,
	&"drone_micro": 1000, &"drone": 800, &"drone_long": 1500, &"night_camera": 800, &"thermal_camera": 1500, &"speaker": 500, &"pulse": 800,
	&"battery": 150, &"charge": 150, &"first_aid": 100, &"smoke": 100, &"flash": 100, &"magazine": 50, &"vest": 600,
	&"scope_4x": 600, &"scope_6x": 600, &"thermal": 1200, &"laser": 300, &"magazine_long": 300, &"rounds_subsonic": 300, &"rounds_ap": 400}
## For testing, a new player has at least one of every weapon and part, and so many of everything for the pack.
const WHILE_TESTING: int = 4


## Drones and what goes on them have a page of their own.
static func is_for_flying(id: StringName) -> bool:
	return id in Drone.KINDS or id in Drone.MODULES


## As in "1,600".
static func credits(amount: int) -> String:
	return credits(amount / 1000) + ",%03d" % (amount % 1000) if amount >= 1000 else str(amount)


## How many of these there are, whoever has them.
static func owned(id: StringName, progress: Node = Progress) -> int:
	var source: Region.Place = Region.source_of(id)
	var count: int = AT_START.get(id, 0) + int(source != null and source.level in progress.best)
	if Region.is_gear_open:
		count = maxi(count, WHILE_TESTING if id in THINGS else 1)
	return count + progress.stock.get(id, 0)


## One more of these, for good. Returns whether there was enough money.
static func buy(id: StringName, progress: Node = Progress) -> bool:
	if progress.money < PRICES[id]:
		return false
	progress.money -= PRICES[id]
	progress.stock[id] = progress.stock.get(id, 0) + 1
	progress.keep()
	return true
