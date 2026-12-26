class_name Blasts
extends Node3D
## What an explosion looks and sounds like: a flash, a shock wave, a ball of fire, sparks, smoke that drifts off, and
## burnt ground. A flash grenade is nothing but light.

const FIRES: int = 7
const SMOKES: int = 9
## How much bigger its sparks and its flash are than those of a bullet.
const SPARKS: float = 15.0
const FLASH: float = 24.0
const FLASH_SECONDS: float = 0.4
const LOUD_M: float = 45.0
const FIRELIGHT: Color = Color(1.0, 0.66, 0.3)
const WHITE: Color = Color(0.88, 0.96, 1.0)
const DAZZLES_M: float = 22.0

var _light: OmniLight3D = OmniLight3D.new()
var _flash_left: float = 0.0

@onready var _fires: Marks = $"../Fires"
@onready var _smokes: Marks = $"../Smokes"
@onready var _scorches: Marks = $"../Scorches"
@onready var _waves: Marks = $"../Waves"
@onready var _embers: Marks = $"../Embers"
@onready var _sparks: Marks = $"../Sparks"
@onready var _flashes: Marks = $"../Flashes"
@onready var _dazzles: Marks = $"../Dazzles"


func _init() -> void:
	_light.hide()
	add_child(_light)


func _ready() -> void:
	SignalBus.exploded.connect(add)
	set_process(false)


func add(at: Vector3, radius: float) -> void:
	var size: float = radius / 5.0
	for i: int in FIRES:
		_fires.add(at + _anywhere() * size * 0.9 + Vector3.UP * size * 0.5, Vector3.UP, size * randf_range(0.7, 1.2))
	for i: int in SMOKES:
		_smokes.add(at + _anywhere() * size * 1.2 + Vector3.UP * size, Vector3.UP, size * randf_range(0.7, 1.3))
	for i: int in 3:
		_sparks.add(at + _anywhere() * size * 0.4, Vector3.UP, size * SPARKS * randf_range(0.7, 1.2))
	_embers.add(at + Vector3.UP * size, Vector3.UP, size)
	_waves.add(at + Vector3.UP * size * 0.5, Vector3.UP, size)
	_flashes.add(at + Vector3.UP * size * 0.5, Vector3.UP, size * FLASH)
	_scorches.add(at + Vector3.DOWN * 0.25, Vector3.UP, size)
	_light_up(at + Vector3.UP * size, radius * 4.0, FIRELIGHT)
	Sounds.play(self, &"explosion", at, 3.0, LOUD_M)


func dazzle(at: Vector3) -> void:
	_dazzles.add(at, Vector3.UP)
	_light_up(at + Vector3.UP, DAZZLES_M, WHITE)
	Sounds.play(self, &"flash_bang", at, 3.0, LOUD_M)


func _light_up(at: Vector3, reach_m: float, color: Color) -> void:
	_light.global_position = at
	_light.omni_range = reach_m
	_light.light_color = color
	_flash_left = FLASH_SECONDS
	set_process(true)


func _process(delta: float) -> void:
	_flash_left -= delta
	_light.visible = _flash_left > 0.0
	_light.light_energy = 11.0 * pow(maxf(_flash_left, 0.0) / FLASH_SECONDS, 2.0)
	if _flash_left <= 0.0:
		set_process(false)


func _anywhere() -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 1.0), randf_range(-1.0, 1.0))
