class_name Generator
extends Device
## Feeds the lamps and machines around it. Once it stops so do they, for everyone, and a guard comes to look.

const SIZE: Vector3 = Vector3(2.0, 1.5, 1.0)
const TOUGHNESS: float = 160.0
const CUT_SECONDS: float = 2.5
const HUM_M: float = 26.0

var lamps: Array[Lamp] = []
var dins: Array[Din] = []
var jammers: Array[Jammer] = []

var _hum: AudioStreamPlayer3D


func _init() -> void:
	super("generator", SIZE, TOUGHNESS, "cut the power", CUT_SECONDS, Taggable.Kind.GENERATOR)


func _ready() -> void:
	_hum = Sounds.loop(self, &"generator_hum", HUM_M)


func stop() -> void:
	if not works:
		return
	super()
	_hum.stop()
	for lamp: Lamp in lamps:
		lamp.is_on = false
	for din: Din in dins:
		din.is_on = false
	for jammer: Jammer in jammers:
		jammer.stop()
	var garrison: Garrison = Garrison.of(self)
	if garrison:
		garrison.send_one_to(global_position)
