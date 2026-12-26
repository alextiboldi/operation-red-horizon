class_name Alarm
extends Device
## The box that guards run to for reinforcements. Cut it or shoot it first, and nobody comes.

signal rang

const SIZE: Vector3 = Vector3(0.36, 0.5, 0.16)
const TOUGHNESS: float = 60.0
const CUT_SECONDS: float = 2.0
const FLASHES_PER_SECOND: float = 2.0

var is_ringing: bool = false

var _light: OmniLight3D = OmniLight3D.new()
var _siren: AudioStreamPlayer3D


func _init() -> void:
	super("alarm_box", SIZE, TOUGHNESS, "cut the alarm", CUT_SECONDS, Taggable.Kind.ALARM, true)
	_light.light_color = Color(1.0, 0.15, 0.1)
	_light.omni_range = 7.0
	_light.position = Vector3(0.0, 0.5, 0.4)
	_light.hide()
	add_child(_light)


func _ready() -> void:
	add_to_group("alarms")
	add_to_group(&"electric")
	set_process(false)


func _process(_delta: float) -> void:
	_light.visible = fmod(Time.get_ticks_msec() / 1000.0 * FLASHES_PER_SECOND, 1.0) < 0.5


## Without power it's silent until that's back.
func feel_power() -> void:
	if is_ringing:
		var is_out: bool = Pulse.covers(global_position)
		_siren.stream_paused = is_out
		set_process(not is_out)
		_light.hide()


## What a guard does to it. Nothing happens if it's broken, or while it has no power.
func ring() -> void:
	if works and not is_ringing and not Pulse.covers(global_position):
		is_ringing = true
		_siren = Sounds.loop(self, &"siren", 90.0)
		set_process(true)
		rang.emit()


func stop() -> void:
	super()
	remove_from_group(&"electric")
	is_ringing = false
	set_process(false)
	_light.hide()
	if _siren:
		_siren.queue_free()
		_siren = null
