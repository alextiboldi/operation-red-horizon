class_name ClimateView
extends Node3D
## Draws the climate it belongs to: the sky, the sun or moon, the fog and the rain.

## The sky and the light change so slowly that this is often enough.
const EVERY_SECONDS: float = 0.4
const DROPS: int = 1300
const ROOF_M: float = 14.0
## Walls that are further away than this don't make a room.
const ROOM_M: float = 16.0
const WAYS: int = 8
const WORLD: int = 1
## At low, medium and high quality: how far away things still cast shadows, in how many steps those get coarser, and how
## fine they are. Godot rounds the last one up to a power of two.
const SHADOWS_M: Array[float] = [45.0, 70.0, 100.0]
const SHADOW_STEPS: Array[DirectionalLight3D.ShadowMode] = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS]
const SHADOW_PIXELS: Array[int] = [2048, 2048, 4096]

const TOP_BY_NIGHT: Color = Color(0.05, 0.062, 0.095)
const HORIZON_BY_NIGHT: Color = Color(0.13, 0.145, 0.19)
const HORIZON_AT_DUSK: Color = Color(0.86, 0.5, 0.3)
const TOP_AT_DUSK: Color = Color(0.17, 0.2, 0.29)
const GREY_BY_DAY: Color = Color(0.42, 0.42, 0.43)
const GREY_BY_NIGHT: Color = Color(0.05, 0.055, 0.07)
const SUN_BY_DAY: Color = Color(1.0, 0.9, 0.78)
const SUN_AT_DUSK: Color = Color(1.0, 0.62, 0.36)
const MOONLIGHT: Color = Color(0.6, 0.72, 0.92)
## Linear. The city lights up its own smog, so it never gets as dark as a night should be.
const BY_NIGHT: Color = Color(0.56, 0.62, 0.76)
const AMBIENT_BY_NIGHT: Color = Color(0.38, 0.44, 0.56)
const ASH: Color = Color(0.2, 0.18, 0.17)
## The least light that comes from the sky.
const DIMMEST: float = 0.3

## The air of this level, see Level.
var haze: Color = Color(0.7, 0.4, 0.25)
var zenith: Color = Color(0.33, 0.24, 0.22)
var city: Color = Color(1.0, 0.42, 0.2)
var skyline: int = 0:
	set(value):
		skyline = value
		_sky.set_shader_parameter("row", value)
## How thick the smog is on a clear day. 1 is usual.
var smog: float = 1.0

## Looking through night vision goggles, which make the most of what light there is.
var night_vision: bool = false:
	set(value):
		night_vision = value
		_until_next = 0.0

## Looking through something that shows who's warm. Neither haze nor smoke nor leaves are in the way of that.
var shows_warmth: bool = false:
	set(value):
		if value != shows_warmth:
			shows_warmth = value
			_until_next = 0.0
			RenderingServer.global_shader_parameter_set("look_heat", float(value))

var _until_next: float = 0.0
## How much there is around the camera, see enclosed_at.
var _enclosed: float = 0.0
var _indoors: float = 0.0

@onready var ambience: Ambience = $Ambience
@onready var _climate: Climate = get_parent()
@onready var _light: DirectionalLight3D = $Light
@onready var _environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
@onready var _sky: ShaderMaterial = _environment.sky.sky_material
@onready var _rain: MultiMeshInstance3D = $Rain


func _ready() -> void:
	var drops: MultiMesh = _rain.multimesh
	drops.instance_count = DROPS
	for i: int in DROPS:
		# The shader makes a place in its box from this.
		drops.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(randf(), randf(), randf())))
		drops.set_instance_custom_data(i, Color(randf(), randf(), 0.0))
	RenderingServer.global_shader_parameter_set("look_heat", 0.0)
	show_quality(Settings.quality)
	Settings.changed.connect(func() -> void: show_quality(Settings.quality))
	_draw()


func _process(delta: float) -> void:
	# Eyes take a moment to get used to a room.
	_indoors = move_toward(_indoors, _enclosed, delta * 1.6)
	RenderingServer.global_shader_parameter_set("look_indoors", _indoors)
	_until_next -= delta
	if _until_next <= 0.0:
		_until_next = EVERY_SECONDS
		_draw()


func show_quality(quality: int) -> void:
	_environment.glow_enabled = quality > 0
	_environment.ssao_enabled = quality > 1
	RenderingServer.global_shader_parameter_set("look_detail", float(quality > 0))
	_light.directional_shadow_mode = SHADOW_STEPS[quality]
	_light.directional_shadow_max_distance = SHADOWS_M[quality]
	RenderingServer.directional_shadow_atlas_set_size(SHADOW_PIXELS[quality], true)


## 1 while the sun is close to the horizon.
func dusk() -> float:
	var height: float = absf(Climate.sun_at(_climate.hour).y)
	return 1.0 - smoothstep(0.05, 0.42, height)


## Right now, instead of within a moment.
func redraw() -> void:
	_until_next = 0.0
	_draw()


## How much light reaches what's in the dark, as the camera sees it.
func brightness() -> float:
	return _environment.ambient_light_energy * _environment.tonemap_exposure


func is_under_roof() -> bool:
	return _enclosed > 0.0


func _draw() -> void:
	var day: float = _climate.daylight()
	var red: float = dusk() * smoothstep(0.02, 0.35, day) * (1.0 - _climate.rain)
	var grey: float = maxf(_climate.rain * 0.75, _climate.fog)
	var top: Color = TOP_BY_NIGHT.lerp(zenith, day).lerp(zenith.lerp(TOP_AT_DUSK, 0.6), red)
	var horizon: Color = HORIZON_BY_NIGHT.lerp(haze, day).lerp(haze.lerp(HORIZON_AT_DUSK, 0.6), red)
	# Even fog has the colour of the smog in it.
	var overcast: Color = GREY_BY_NIGHT.lerp(GREY_BY_DAY.lerp(haze, 0.35), day)
	var sun: Color = MOONLIGHT.lerp(SUN_BY_DAY.lerp(haze, 0.25), smoothstep(0.0, 0.3, day)).lerp(SUN_AT_DUSK, red)
	horizon = horizon.lerp(overcast, grey)
	top = top.lerp(overcast.darkened(0.3), grey)
	_sky.set_shader_parameter("top", top)
	_sky.set_shader_parameter("horizon", horizon)
	_sky.set_shader_parameter("glow", sun.lerp(overcast, grey) * lerpf(0.35, 1.0, day))
	_sky.set_shader_parameter("city", city)
	_sky.set_shader_parameter("to_light", _climate.direction_to_light)
	_sky.set_shader_parameter("disc", 1.0 - grey)
	_sky.set_shader_parameter("stars", (1.0 - day) * (1.0 - grey))
	_sky.set_shader_parameter("clouds", lerpf(0.55, 1.0, grey))
	_sky.set_shader_parameter("lights", lerpf(1.0, 0.16, day) + red * 0.3)
	_sky.set_shader_parameter("veil", lerpf(0.34, 1.0, pow(grey, 0.6)))

	_light.look_at_from_position(Vector3.ZERO, -_climate.direction_to_light, Vector3.RIGHT)
	_light.light_color = sun
	# Smog scatters the light of a high sun, so shade is never deep by day.
	var soft: float = smoothstep(0.35, 1.0, day) * (1.0 - red) * (1.0 - grey)
	_light.light_energy = lerpf(0.85, 1.5, day) * lerpf(1.0, 0.3, grey) * (1.0 - 0.3 * soft)

	_environment.ambient_light_color = AMBIENT_BY_NIGHT.lerp(top.lerp(horizon, 0.5).lightened(0.2), day)
	_environment.ambient_light_energy = lerpf(0.34, 0.6, day) + red * 0.1
	_environment.fog_light_color = horizon.lerp(top, 0.12 + 0.3 * red)
	# Thick enough that the player can't see further than the guards can.
	_environment.fog_density = lerpf(0.0042 * smog, 0.045, pow(_climate.fog, 1.5)) + _climate.rain * 0.006
	_environment.tonemap_exposure = 1.0
	var from_above: Color = _paler(top.srgb_to_linear() * 2.7 + horizon.srgb_to_linear() * lerpf(0.55, 0.2, red), 0.35).lerp(BY_NIGHT, (1.0 - day) * 0.85)
	var from_below: Color = _paler(horizon.srgb_to_linear() * 0.42, 0.4) + Color(0.01, 0.011, 0.014) + (city.srgb_to_linear() * 0.12 + BY_NIGHT * 0.12) * (1.0 - day)
	# Eyes get used to the dark, too. Without this, slopes that face away from a low sun are black.
	from_above *= maxf(1.0, DIMMEST / _brightness_of(from_above)) * (1.0 + 1.6 * soft)
	from_below *= 1.0 + 1.6 * soft
	if shows_warmth:
		_environment.fog_density = 0.0
	if night_vision or shows_warmth:
		_environment.ambient_light_color = Color.WHITE
		_environment.ambient_light_energy = lerpf(0.85, 1.4, day)
		_environment.tonemap_exposure = 1.7
		_environment.fog_light_color = horizon.lerp(Color(0.35, 0.35, 0.35), 0.7)
		from_above = Color.WHITE * lerpf(1.3, 1.6, day)
		from_below = from_above * 0.6

	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera:
		_enclosed = enclosed_at(camera.global_position)
	_share("look_sky", from_above)
	_share("look_ground", from_below)
	_share("look_top", top.srgb_to_linear() + (BY_NIGHT * 0.09 + _paler(city.srgb_to_linear(), 0.55) * 0.05) * (1.0 - day))
	_share("look_horizon", horizon.srgb_to_linear() + (BY_NIGHT * 0.06 + _paler(city.srgb_to_linear(), 0.55) * 0.12) * (1.0 - day))
	_share("look_glow", sun.srgb_to_linear() * lerpf(0.12, 0.6, day) * (1.0 - grey * 0.8))
	RenderingServer.global_shader_parameter_set("look_to_light", _climate.direction_to_light)
	RenderingServer.global_shader_parameter_set("look_wet", 0.0 if _climate.snows else _climate.rain)
	RenderingServer.global_shader_parameter_set("look_snow", 1.0 if _climate.snows else 0.0)
	_draw_what_falls(horizon)


## Rain or snow, and on every other day ash.
func _draw_what_falls(horizon: Color) -> void:
	var is_dry: bool = _climate.rain <= 0.02
	_rain.visible = not is_under_roof() and not shows_warmth
	var falling: ShaderMaterial = _rain.material_override
	falling.set_shader_parameter("amount", 0.3 if is_dry else _climate.rain)
	falling.set_shader_parameter("color", horizon.lerp(ASH, 0.7) if is_dry and not _climate.snows else horizon.lightened(0.65 if _climate.snows else 0.3))
	falling.set_shader_parameter("snow", float(_climate.snows or is_dry))
	falling.set_shader_parameter("embers", float(is_dry and not _climate.snows))
	falling.set_shader_parameter("wind", maxf(_climate.wind, 0.12))


## Eyes get used to the colour of the air, and see some of it as white.
static func _paler(light: Color, by: float) -> Color:
	return light.lerp(Color.WHITE * _brightness_of(light), by)


static func _brightness_of(light: Color) -> float:
	return light.r * 0.3 + light.g * 0.6 + light.b * 0.1


static func _share(name_: String, light: Color) -> void:
	RenderingServer.global_shader_parameter_set(name_, Vector3(light.r, light.g, light.b))


## From 0 in the open to 1 in a room. The more walls there are around, the darker it is under a roof.
func enclosed_at(spot: Vector3) -> float:
	if not _hits(spot, Vector3.UP * ROOF_M):
		return 0.0
	var walls: int = 0
	for i: int in WAYS:
		walls += int(_hits(spot, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / WAYS) * ROOM_M))
	return lerpf(0.25, 1.0, float(walls) / WAYS)


func _hits(from: Vector3, way: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way, WORLD)).is_empty()
