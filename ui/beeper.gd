class_name Beeper
extends Node
## Plays the sounds that come from nowhere in the world: buttons, radio, and what the display has to say.

const VOICES: int = 6

var _next: int = 0


static func play(node: Node, name_: StringName, decibels: float = 0.0, bus: StringName = &"Master") -> void:
	node.get_tree().call_group(&"beepers", &"add", name_, decibels, bus)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	add_to_group("beepers")
	for i: int in VOICES:
		add_child(AudioStreamPlayer.new())


func add(name_: StringName, decibels: float, bus: StringName) -> void:
	var voice: AudioStreamPlayer = get_child(_next)
	_next = (_next + 1) % VOICES
	voice.stream = Sounds.stream_of(name_)
	voice.volume_db = decibels
	voice.bus = bus
	voice.play()
