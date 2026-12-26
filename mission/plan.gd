class_name Plan
extends RefCounted
## What gets decided before a mission: where, when, in what weather, how the squad gets there, and who goes where from
## then on.


## One thing to pick from. `values` are the hour, or rain and fog.
class Option:
	var title: String
	var icon: String
	var note: String
	var values: Vector2

	func _init(title_: String, icon_: String, note_: String, values_: Vector2 = Vector2.ZERO) -> void:
		title = title_
		icon = icon_
		note = note_
		values = values_


static var MOMENTS: Array[Option] = [
	Option.new("Dawn", "sunrise", "Half dark, and lighter by the minute.", Vector2(6.0, 0.0)),
	Option.new("Day", "sun", "Everyone sees far, you included.", Vector2(11.0, 0.0)),
	Option.new("Dusk", "sunset", "It gets dark while you're in there.", Vector2(18.2, 0.0)),
	Option.new("Night", "moon", "Guards see poorly away from their lamps.", Vector2(23.0, 0.0)),
]
static var SKIES: Array[Option] = [
	Option.new("Clear", "sun", "Sounds carry far.", Vector2(0.0, 0.0)),
	Option.new("Rain", "cloud-rain", "Covers your footsteps and your shots.", Vector2(0.9, 0.2)),
	Option.new("Fog", "cloud-fog", "Nobody sees much further than a stone's throw.", Vector2(0.0, 0.75)),
]
static var SNOW: Option = Option.new("Snow", "cloud-snow", "Muffles your steps, and hides you from afar.", Vector2(0.9, 0.2))
static var WAYS_IN: Dictionary[Arrival.Kind, Option] = {
	Arrival.Kind.FOOT: Option.new("On foot", "footprints", "Nobody notices."),
	Arrival.Kind.TRUCK: Option.new("Truck", "truck", "Close to the gate. Guards within %d m hear it and send someone to look." % roundi(Arrival.CARRIES_M[Arrival.Kind.TRUCK])),
	Arrival.Kind.HELICOPTER: Option.new("Helicopter", "helicopter", "Onto the high ground. Guards within %d m hear it and send someone to look." % roundi(Arrival.CARRIES_M[Arrival.Kind.HELICOPTER])),
}

var level: StringName = &"forest":
	set(value):
		if value != level:
			routes.clear()
		level = value
var way_in: Arrival.Kind = Arrival.Kind.FOOT
var moment: int = 2
var sky: int = 0
## Whether nobody steers Red Horizon's drones any more, because the uplink on the ridge is gone.
var is_blinded: bool = false
## Who does what, by their number in the squad, as Step.pack() writes it down. It outlives the stage it was made on, so
## it's still there with a new attempt.
var routes: Dictionary[int, Array] = {}


## What the weather can be like there.
static func skies(at: StringName) -> Array[Option]:
	return [SKIES[0], SNOW if Region.place_of(at).is_snowy else SKIES[1], SKIES[2]]


## What the briefing says about the place, and about its drones.
func story() -> String:
	var about: String = Region.place_of(level).story
	if level == &"valley":
		about += " Without the uplink, its drones are blind." if is_blinded else " Its drones look for you, as long as Skyhook ridge steers them."
	return about


## In two words, for the title at the start.
func moment_and_sky() -> String:
	return "%s, %s" % [MOMENTS[moment].title, skies(level)[sky].title.to_lower()]


func keep_routes(stage: Stage) -> void:
	routes.clear()
	for i: int in stage.squad.minds.size():
		if stage.squad.minds[i].steps():
			routes[i] = Step.pack(stage.squad.minds[i].steps(), stage)


func hand_out_routes(stage: Stage) -> void:
	for i: int in routes:
		stage.squad.minds[i].carry_out(Step.unpack(routes[i], stage))


func apply_to(stage: Stage) -> void:
	if is_blinded:
		for one: Sentinel in Sentinel.all_of(stage):
			one.stay_down()
	if stage.level.is_training:
		stage.set_moment(MOMENTS[1].values.x, 0.0, 0.0)
		return
	stage.set_moment(MOMENTS[moment].values.x, SKIES[sky].values.x, SKIES[sky].values.y)
