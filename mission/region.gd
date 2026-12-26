class_name Region
extends Object
## The land around the city: where missions happen, which of them opens which, and what gear each one earns.


class Place:
	var level: StringName
	var title: String
	var icon: String
	## Where it is on the region's map, from (0, 0) in the north-west to (1, 1).
	var at: Vector2
	## What's known about it once it's open.
	var intel: String
	## What the briefing says.
	var story: String
	## The levels to win before this one.
	var needs: Array[StringName]
	## Weapons and parts, by their names in Gunsmith.
	var earns: Array[StringName]
	## Snow falls there instead of rain.
	var is_snowy: bool

	func _init(level_: StringName, title_: String, icon_: String, at_: Vector2, intel_: String, story_: String, needs_: Array[StringName], earns_: Array[StringName], is_snowy_: bool = false) -> void:
		level = level_
		title = title_
		icon = icon_
		at = at_
		intel = intel_
		story = story_
		needs = needs_
		earns = earns_
		is_snowy = is_snowy_


static var PLACES: Array[Place] = [
	Place.new(&"forest", "Blackwood relay", "trees", Vector2(0.24, 0.66),
			"Red Horizon sells the city its light, and listens to everyone in it. Whatever its drones hear goes through this relay in the dying woods.",
			"Through this relay, Red Horizon hears the whole city. The core with its files is in the headquarters, upstairs. Take it before the guards wipe it, and walk out to the clearing in the east.",
			[], [&"carbine", &"scope", &"compensator", &"grip"]),
	Place.new(&"alpine", "Skyhook ridge", "mountain-snow", Vector2(0.42, 0.22),
			"The uplink that steers every drone over the city. Snow, long views, and marksmen who use them.",
			"From this ridge, Red Horizon steers every drone over the city. Blow up the uplink, and they're blind. Their marksmen see far across the snow, so go from rock to rock and let the wind cover your steps.",
			[&"forest"], [&"cannon", &"barrel_long", &"bipod"], true),
	Place.new(&"valley", "Foundry 9", "factory", Vector2(0.6, 0.72),
			"A steelworks that never stops. Its noise covers footsteps, and there's a way through under the yard.",
			"Red Horizon's armour is pressed here, by people who may not leave. Blow up the plates in the hall and the loaded truck. A drain leads in from the stream, and the machines are louder than you are.",
			[&"forest"], [&"launcher", &"barrel_short", &"stock_none", &"stock_padded"]),
	Place.new(&"stronghold", "The Citadel", "castle", Vector2(0.82, 0.36),
			"Where Red Horizon rules from. Walls within walls, alarms on every one, and the director who cut the city's light.",
			"The director who cut the city's light is on the top floor of the keep, and won't run. Capture or kill them, and Red Horizon is finished. Silence the alarms of one wall before you go through the next. A jammer keeps your drones out of the court, as long as the guardhouse feeds it.",
			[&"alpine", &"valley"], [&"smart_scope"]),
]

## For testing, everyone has every weapon and part. Without this, only winning a place brings what it earns.
static var is_gear_open: bool = true

## Not a mission, and open to everyone.
static var RANGE: Place = Place.new(&"range", "Firing range", "target", Vector2(0.1, 0.3),
		"Try out weapons and parts. A display shows what each of them really does.",
		"Steel plates from 10 to 200 m, and all the ammunition you want. Nobody shoots back.", [], [])


static func place_of(level: StringName) -> Place:
	for place: Place in PLACES:
		if place.level == level:
			return place
	return RANGE if level == RANGE.level else null


## `best` is what Progress keeps: the levels that were won.
static func is_open(level: StringName, best: Dictionary[StringName, int]) -> bool:
	return place_of(level).needs.all(func(needed: StringName) -> bool: return needed in best)


static func open_places(best: Dictionary[StringName, int]) -> Array[StringName]:
	var open: Array[StringName] = []
	for place: Place in PLACES:
		if is_open(place.level, best):
			open.append(place.level)
	return open


## What winning here for the first time brings: gear, and places that open. Nothing the second time.
static func news_from(level: StringName, best: Dictionary[StringName, int]) -> Array[String]:
	var news: Array[String] = []
	if level in best or not place_of(level) in PLACES:
		return news
	var after: Dictionary[StringName, int] = best.duplicate()
	after[level] = 0
	for place: Place in PLACES:
		if is_open(place.level, after) and not is_open(place.level, best):
			news.append("%s is open now" % place.title)
	var gear: Array = [] if is_gear_open else place_of(level).earns.map(title_of)
	if gear:
		news.append("New at the gunsmith: " + ", ".join(gear))
	return news


## What a weapon or part is called.
static func title_of(gear: StringName) -> String:
	return Gunsmith.WEAPONS[gear].title if gear in Gunsmith.WEAPONS else Gunsmith.PARTS[gear].title


## The place that earns this weapon or part, or null for everything else.
static func source_of(gear: StringName) -> Place:
	for place: Place in PLACES:
		if gear in place.earns:
			return place
	return null
