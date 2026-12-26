class_name WeaponData
extends Resource
## Everything that makes one weapon different from another. Gunsmith makes copies in which parts have changed the numbers.

const GRAVITY: float = 9.8
## Pellets that spread further than this from the middle mostly miss a person.
const PELLETS_WITHIN_M: float = 0.7

@export var title: String = ""
## A scene with the markers Muzzle, Sight (where the eye goes), RightHand and LeftHand (the wrists), and an
## AnimationPlayer whose "reload" lasts one second. For parts to go on it has the markers Rail, Under and Butt, and
## Barrel, in front of which everything moves when the barrel gets longer or shorter.
@export var model: PackedScene
@export var automatic: bool = true
## Rounds per minute.
@export var fire_rate: float = 750.0
@export var magazine_size: int = 30
@export var spare_magazines: int = 4
@export var reload_seconds: float = 2.2
## What a full one weighs.
@export var magazine_kg: float = 0.5
## Decides how fast it comes up to the eye, and how fast a guard walks with it.
@export var weight_kg: float = 3.4
## Raising it takes this many times as long as its weight alone would make it.
@export var handling: float = 1.0
## The same once more, for someone in night vision who has a beam to aim with.
@export var handling_in_the_dark: float = 1.0
## How much closer things look through its sights.
@export var magnification: float = 1.0
## Its scope can do without that, too.
@export var zooms_out: bool = false
## Its sights show who's warm, even behind leaves, in haze and in smoke.
@export var is_thermal: bool = false
## Its sights show how far away something is, and where the next round will land.
@export var measures: bool = false
## For the launcher under it, if there is one.
@export var grenades: int = 0
@export var parts: Array[WeaponPart] = []

@export_group("Round")
@export var damage: float = 40.0
## A shotgun shell holds more than one, and they spread over this angle.
@export var pellets: int = 1
@export var spread_degrees: float = 0.0
## In metres per second.
@export var muzzle_velocity: float = 900.0
## Gets through armour of this class or lower.
@export var penetration: int = 3
## Where the sights are set to. Bullets land on the crosshair at this distance and up close, a little high
## in between, and low further out.
@export var zero_m: float = 200.0

@export_group("Noise and recoil")
## Which recordings in res://sounds/ to play, as in rifle_near, rifle_far and rifle_quiet.
@export var sound: StringName = &"rifle"
## Upward kick in degrees for each round of a burst. X counts the rounds, from 0.
@export var recoil_curve: Curve
@export var recoil: float = 1.0
## Once more, for someone who lies down.
@export var recoil_lying: float = 1.0
@export var is_suppressed: bool = false
## How far away a shot can be heard, in metres.
@export var audible_radius: float = 150.0


func raise_seconds(in_night_vision: bool = false) -> float:
	return (0.08 + 0.04 * weight_kg) * handling * (handling_in_the_dark if in_night_vision else 1.0)


## The share of the usual walking speed that a guard has with it in hand. A rifle doesn't slow anyone down. For the squad,
## everything counts that they carry, see Loadout.
func pace() -> float:
	return clampf(1.1 - 0.025 * weight_kg, 0.8, 1.0)


## Further away than this, too few pellets of a shell hit anybody. A single round has no such limit.
func reach_m() -> float:
	return PELLETS_WITHIN_M / tan(deg_to_rad(spread_degrees / 2.0)) if spread_degrees > 0.0 else INF


## How far this round of a burst kicks upward, in degrees.
func kick(round_: int, is_lying: bool) -> float:
	return recoil_curve.sample(round_) * recoil * (recoil_lying if is_lying else 1.0)


## How far above the line of sight a bullet is at this distance, in metres.
func height_at(distance: float) -> float:
	var seconds: float = distance / muzzle_velocity
	return tan(elevation()) * distance - GRAVITY * seconds * seconds / 2.0


## How far up the barrel points, in radians, so that a bullet comes back down to the line of sight at zero_m.
func elevation() -> float:
	return asin(GRAVITY * zero_m / (muzzle_velocity * muzzle_velocity)) / 2.0
