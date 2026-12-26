class_name Sounds
extends Node3D
## Plays every short sound in the world. A browser on a laptop needs 0.7 ms to start one, so when a lot happens at
## once, only the nearest sounds of each frame are heard.
##
## Anyone can play one: Sounds.play(self, &"beep_charge", at). A name stands for a file in res://sounds/, or for all
## that only differ by a number at the end, such as step_grass_1 and step_grass_2.

const FOLDER: String = "res://sounds/"
const STARTS_PER_FRAME: int = 2
const VOICES: int = 14
## In metres. At the first, a sound is as loud as it was recorded, and past the second it's silent.
const LOUD_M: float = 25.0
const SILENT_M: float = 400.0
## Past this many times the distance at which it's loudest, a sound isn't worth playing.
const CARRIES: float = 16.0
## Closer than this a shot cracks, and from further away it rumbles.
const NEAR_M: float = 65.0


class Sound:
	var name: StringName
	var at: Vector3
	var decibels: float
	var loud_m: float


static var _files: Dictionary[StringName, Array] = {}
## A browser unpacks every recording it hasn't seen before and never lets go of it, so none may be loaded twice.
static var _streams: Dictionary[String, AudioStream] = {}

var _asked: Array[Sound] = []
var _next: int = 0


## `loud_m` is how close it has to be to sound as loud as it was recorded. Quiet things need to be closer.
static func play(node: Node, name: StringName, at: Vector3, decibels: float = 0.0, loud_m: float = LOUD_M) -> void:
	node.get_tree().call_group(&"sounds", &"add", name, at, decibels, loud_m)


## A sound that goes on for as long as its player exists. Nobody hears it from further than `reach_m`.
static func loop(on: Node3D, name: StringName, reach_m: float, decibels: float = 0.0) -> AudioStreamPlayer3D:
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.stream = stream_of(name)
	player.unit_size = reach_m / 5.0
	player.max_distance = reach_m
	player.volume_db = decibels
	player.autoplay = true
	player.bus = &"World"
	player.set_meta(&"sound", name)
	player.add_to_group(&"loops")
	on.add_child(player)
	return player


## What a step on this sounds like, or a bullet in it.
static func surface_of(thing: Object) -> StringName:
	return thing.get_meta(&"surface", &"concrete")


## The recording with this name, or one of them. Null, with a complaint, if there's none.
static func stream_of(name: StringName) -> AudioStream:
	if name not in _all_files():
		push_error("no sound called " + name)
		return null
	return _stream_from(_files[name].pick_random())


## Every recording there is.
static func all() -> Array[AudioStream]:
	var streams: Array[AudioStream] = []
	for name: StringName in _all_files():
		for path: String in _files[name]:
			var stream: AudioStream = _stream_from(path)
			if stream not in streams:
				streams.append(stream)
	return streams


static func _stream_from(path: String) -> AudioStream:
	if path not in _streams:
		_streams[path] = load(path)
	return _streams[path]


static func _all_files() -> Dictionary[StringName, Array]:
	if _files.is_empty():
		for file: String in ResourceLoader.list_directory(FOLDER):
			if file.get_extension() in ["wav", "ogg"]:
				var whole: StringName = file.get_basename()
				var parts: PackedStringArray = whole.rsplit("_", true, 1)
				var short: StringName = parts[0] if parts.size() == 2 and parts[1].is_valid_int() else String(whole)
				for key: StringName in [whole] if whole == short else [whole, short]:
					_files.get_or_add(key, []).append(FOLDER + file)
	return _files


func _ready() -> void:
	add_to_group("sounds")
	for i: int in VOICES:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.max_distance = SILENT_M
		voice.bus = &"World"
		add_child(voice)


func add(name: StringName, at: Vector3, decibels: float, loud_m: float) -> void:
	var sound: Sound = Sound.new()
	sound.name = name
	sound.at = at
	sound.decibels = decibels
	sound.loud_m = loud_m
	_asked.append(sound)


func _process(_delta: float) -> void:
	if _asked.is_empty():
		return
	var ears: Vector3 = get_viewport().get_camera_3d().global_position
	# What matters is how loud it would be, and that's the distance compared with how far it carries.
	_asked.sort_custom(func(a: Sound, b: Sound) -> bool: return a.at.distance_to(ears) / a.loud_m < b.at.distance_to(ears) / b.loud_m)
	for sound: Sound in _asked.slice(0, STARTS_PER_FRAME):
		var distance: float = sound.at.distance_to(ears)
		if distance > minf(SILENT_M, sound.loud_m * CARRIES):
			break
		# The oldest one makes room.
		var voice: AudioStreamPlayer3D = get_child(_next)
		_next = (_next + 1) % VOICES
		voice.stream = stream_of(_as_heard_from(sound.name, distance))
		voice.global_position = sound.at
		voice.unit_size = sound.loud_m
		voice.volume_db = sound.decibels
		voice.play()
	_asked.clear()


## Loud things were recorded twice, from close by and from far away.
func _as_heard_from(name: StringName, distance: float) -> StringName:
	var heard: StringName = StringName(name + ("_near" if distance < NEAR_M else "_far"))
	return heard if heard in _all_files() else name
