class_name Specialist
extends RefCounted
## One of the four who go: what they're called, what they're better at than everybody else, and what they usually carry.
## docs/research.md says where the titles and numbers come from.

var call_sign: String
var title: String
## The strength, for the briefing.
var good_at: String
## In the words of a Loadout.
var usual: PackedStringArray
## A model that goes on top of the squad's body, so everybody knows who that is. Empty for whoever is without.
var wears: String
## How far they see and line up sync shots while the computer steers, in clear weather.
var sees_m: float
var shoots_m: float
## How far drones see that they send up, compared with the usual.
var drones_see: float
## How much they carry before it slows them down.
var free_kg: float

const SEES_M: float = 100.0
const SHOOTS_M: float = 110.0
const FREE_KG: float = 22.0

## In the order of squad.tscn.
static var ALL: Array[Specialist] = [
	Specialist.new("Lead", "Team leader", "Decides, and answers for it.", ["rifle suppressor", "pistol", "drone 1", "battery 1"], ""),
	Specialist.new("Ash", "Automatic rifleman", "Carries more before it slows them down.", ["heavy", "pistol suppressor"], "res://characters/looks/ash.glb",
			SEES_M, SHOOTS_M, 1.0, 28.0),
	Specialist.new("Kite", "Drone specialist", "Drones they send up see further.", ["smg suppressor", "pistol", "drone 1", "battery 2", "charge 2"],
			"res://characters/looks/kite.glb", SEES_M, SHOOTS_M, 1.25),
	Specialist.new("Vega", "Sniper", "Sees and shoots twice as far.", ["sniper suppressor", "pistol"], "res://characters/looks/vega.glb", 200.0, 200.0),
]


func _init(call_sign_: String, title_: String, good_at_: String, usual_: PackedStringArray, wears_: String, sees_m_: float = SEES_M,
		shoots_m_: float = SHOOTS_M, drones_see_: float = 1.0, free_kg_: float = FREE_KG) -> void:
	call_sign = call_sign_
	title = title_
	good_at = good_at_
	usual = usual_
	wears = wears_
	sees_m = sees_m_
	shoots_m = shoots_m_
	drones_see = drones_see_
	free_kg = free_kg_


## The first one, for somebody without a name.
static func named(who: String) -> Specialist:
	for one: Specialist in ALL:
		if one.call_sign == who:
			return one
	return ALL[0]
