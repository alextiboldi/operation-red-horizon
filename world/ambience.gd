class_name Ambience
extends Node3D
## What a level sounds like while nothing happens: the city beyond the trees, birds or crickets, the wind, and rain with
## thunder.

const SILENT_DB: float = -46.0
const DB_PER_SECOND: float = 14.0
const NAMES: Array[StringName] = [&"birds", &"night", &"wind", &"wind_strong", &"rain", &"rain_on_roof", &"city"]
## It thunders this often in heavy rain, and from this far away.
const THUNDERS_AFTER: Vector2 = Vector2(14.0, 45.0)
const THUNDER_M: float = 350.0
## Now and then the city calls its workers, or tells them something.
const CALLS: Array[StringName] = [&"city_horn", &"city_speaker"]
const CALLS_AFTER: Vector2 = Vector2(50.0, 130.0)
const CALL_M: float = 300.0
## How much there is to hear of the city, by the skyline behind the level.
const NEAR: Array[float] = [0.3, 0.22, 0.5, 0.65]

var voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _until_thunder: float = THUNDERS_AFTER.x
var _until_call: float = CALLS_AFTER.x

@onready var _view: ClimateView = get_parent()
@onready var _climate: Climate = _view.get_parent()


func _ready() -> void:
	for name_: StringName in NAMES:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.stream = Sounds.stream_of(name_)
		voice.volume_db = SILENT_DB
		voice.bus = &"World"
		add_child(voice)
		voices[name_] = voice


func _process(delta: float) -> void:
	var mix: Dictionary[StringName, float] = _mix()
	for name_: StringName in voices:
		var voice: AudioStreamPlayer = voices[name_]
		voice.volume_db = move_toward(voice.volume_db, maxf(linear_to_db(mix[name_]), SILENT_DB), DB_PER_SECOND * delta)
		if voice.playing != (voice.volume_db > SILENT_DB):
			voice.playing = not voice.playing
	_until_thunder -= delta * float(_climate.rain > 0.6 and not _climate.snows)
	if _until_thunder <= 0.0:
		_until_thunder = randf_range(THUNDERS_AFTER.x, THUNDERS_AFTER.y)
		_from_afar(&"thunder", THUNDER_M)
	_until_call -= delta
	if _until_call <= 0.0:
		_until_call = randf_range(CALLS_AFTER.x, CALLS_AFTER.y)
		_from_afar(CALLS.pick_random(), CALL_M, linear_to_db(NEAR[_view.skyline]))


func _from_afar(name_: StringName, distance: float, decibels: float = 0.0) -> void:
	var ears: Vector3 = get_viewport().get_camera_3d().global_position
	Sounds.play(self, name_, ears + Vector3(distance, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU), decibels, distance)


## How loud each of them is, from 0 to 1.
func _mix() -> Dictionary[StringName, float]:
	var day: float = _climate.daylight()
	var dry: float = 1.0 - _climate.rain
	var outside: float = 0.45 if _view.is_under_roof() else 1.0
	var warm: float = float(not _climate.snows)
	var near: float = NEAR[_view.skyline]
	return {
		&"birds": 0.65 * (1.0 - near) * day * dry * (1.0 - 0.6 * _climate.fog) * outside * warm,
		&"night": 0.6 * (1.0 - near) * (1.0 - day) * dry * outside * warm,
		&"city": near * (1.0 - 0.5 * _climate.rain) * outside,
		&"wind": 0.4 * (1.0 - _climate.wind) * outside,
		&"wind_strong": 0.6 * _climate.wind * outside,
		&"rain": _climate.rain * (0.25 if _view.is_under_roof() else 1.0) * warm,
		&"rain_on_roof": _climate.rain * float(_view.is_under_roof()) * warm,
	}
