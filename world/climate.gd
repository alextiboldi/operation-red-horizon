class_name Climate
extends Node3D
## The time of day and the weather in a level, and what they do to light, sight and hearing. A level has one, next to
## its other parts. ClimateView draws it.

const WORLD: int = 1
## Less daylight than this calls for night vision.
const DARK: float = 0.3
## Anything higher than this can't keep the sun off.
const SKY_M: float = 60.0
## Light from the sky alone, and what the sun or moon adds outside its shadows. 1 is broad daylight.
const SKY_BY_DAY: float = 0.4
const SKY_BY_NIGHT: float = 0.07
const SUN: float = 0.6
const MOON: float = 0.13
## The share of its light the sun keeps behind rain clouds.
const SUN_IN_RAIN: float = 0.45
## How far people see in the thickest fog and the heaviest rain, and how far sounds carry in that rain or in a storm.
const SIGHT_IN_FOG: float = 0.3
const SIGHT_IN_RAIN: float = 0.75
const HEARING_IN_RAIN: float = 0.55
const HEARING_IN_WIND: float = 0.65
## The sun never climbs straight up, and light never comes in flatter than this, or shadows would go on forever.
const HIGHEST_SUN: float = deg_to_rad(62.0)
const LOWEST_LIGHT: float = deg_to_rad(9.0)

## In hours, from 0 to 24.
@export var hour: float = 12.0
## How fast the clock runs. 0.4 makes a whole day last an hour.
@export var hours_per_minute: float = 0.0
## From 0 to 1.
@export var rain: float = 0.0
@export var fog: float = 0.0
## How hard the wind blows, from 0 to 1.
@export var wind: float = 0.0
## Too cold for rain, birds and crickets.
@export var snows: bool = false

## Where the sun is, or the moon at night.
var direction_to_light: Vector3 = Vector3.UP
## What draws it, if anything does.
var view: ClimateView


func _enter_tree() -> void:
	add_to_group("climates")
	view = get_node_or_null("View")


func _physics_process(delta: float) -> void:
	if hours_per_minute > 0.0:
		hour = fposmod(hour + hours_per_minute * delta / 60.0, 24.0)
		direction_to_light = light_from(hour)


## The climate of the level that this node is in, or null.
static func of(node: Node) -> Climate:
	for climate: Climate in node.get_tree().get_nodes_in_group("climates"):
		if climate.get_parent().is_ancestor_of(node):
			return climate
	return null


## Where the sun stands. It rises in the east, +x, and passes through the south, +z.
static func sun_at(at_hour: float) -> Vector3:
	var turn: float = (at_hour - 6.0) / 12.0 * PI
	var height: float = sin(turn) * HIGHEST_SUN
	return Vector3(cos(turn), 0.0, absf(sin(turn))).normalized() * cos(height) + Vector3.UP * sin(height)


## Where most of the light comes from: the sun, or by night the moon, across from it.
static func light_from(at_hour: float) -> Vector3:
	var sun: Vector3 = sun_at(at_hour if at_hour > 6.0 and at_hour < 18.0 else at_hour + 12.0)
	var flat: Vector3 = Vector3(sun.x, 0.0, sun.z).normalized()
	var height: float = maxf(asin(sun.y), LOWEST_LIGHT)
	return flat * cos(height) + Vector3.UP * sin(height)


## 1 by day and 0 at night, with dawn and dusk in between.
func daylight() -> float:
	return smoothstep(5.0, 7.5, hour) - smoothstep(18.5, 21.0, hour)


## The share of its usual distance that someone can see.
func sight() -> float:
	return lerpf(1.0, SIGHT_IN_FOG, fog) * lerpf(1.0, SIGHT_IN_RAIN, rain)


## The share of its usual distance that a sound carries.
func hearing() -> float:
	return lerpf(1.0, HEARING_IN_RAIN, rain) * lerpf(1.0, HEARING_IN_WIND, wind)


## How well lit someone is there, from 0 to 1.
func light_at(point: Vector3) -> float:
	var day: float = daylight()
	var light: float = lerpf(SKY_BY_NIGHT, SKY_BY_DAY, day)
	var to_light: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(point, point + direction_to_light * SKY_M, WORLD)
	if get_world_3d().direct_space_state.intersect_ray(to_light).is_empty():
		light += lerpf(MOON, SUN, day) * lerpf(1.0, SUN_IN_RAIN, rain)
	for lamp: Lamp in get_tree().get_nodes_in_group("lamps"):
		light += lamp.light_at(point)
	return minf(light, 1.0)
