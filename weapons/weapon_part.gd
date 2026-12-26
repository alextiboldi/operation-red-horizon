class_name WeaponPart
extends Resource
## Something to put on a weapon, and what that changes. Whatever multiplies changes nothing at 1.

## In the order they go on: a suppressor belongs on the end of whatever barrel there is.
enum Slot { BARREL, MUZZLE, OPTIC, STOCK, UNDER, SIDE, MAGAZINE, ROUNDS }

@export var title: String = ""
@export var slot: Slot = Slot.MUZZLE
## What it's good for, in a few words.
@export var note: String = ""
## The weapons it fits on, by their names in Gunsmith.
@export var fits: Array[StringName] = []

@export_group("Effects")
## Comes on top.
@export var weight_kg: float = 0.0
@export var velocity: float = 1.0
## In metres per second. Its rounds are never faster than this, and the sights get set closer to match.
@export var fastest: float = INF
@export var damage: float = 1.0
## It gets through armour that's better by so many classes.
@export var pierces: int = 0
## How many rounds a magazine holds. It gets as much heavier.
@export var rounds: float = 1.0
@export var reloading: float = 1.0
@export var recoil: float = 1.0
## Once more, for someone who lies down.
@export var recoil_lying: float = 1.0
## How long it takes to raise the weapon, apart from what its weight does to that.
@export var handling: float = 1.0
## The same once more, for someone in night vision.
@export var handling_in_the_dark: float = 1.0
## How far away a shot can be heard.
@export var carries: float = 1.0
@export var suppresses: bool = false
@export var magnifies: float = 1.0
## It can do without that, too.
@export var zooms_out: bool = false
## Shows who's warm, even behind leaves, in haze and in smoke.
@export var is_thermal: bool = false
## Shows how far away something is, and where the next round will land.
@export var measures: bool = false
## So many grenades come with it, and it fires them.
@export var grenades: int = 0

@export_group("Looks")
## Goes where the weapon's marker for this slot is. An optic has a marker Sight, and what goes on the muzzle has an End.
@export var model: PackedScene
## Adds to the magazine.
@export var deeper_m: float = 0.0
## Adds to the barrel, or takes from it.
@export var longer_m: float = 0.0
## The piece of the weapon that it replaces, if it has one.
@export var hides: String = ""


func does_nothing() -> bool:
	return weight_kg == 0.0 and pierces == 0 and [velocity, damage, rounds, recoil, recoil_lying, handling, carries, magnifies].all(func(factor: float) -> bool: return factor == 1.0)
