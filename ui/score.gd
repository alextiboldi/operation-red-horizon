class_name Score
extends Node
## The music. The menus have a theme. A mission has three layers of one piece that play side by side, so that they always
## fit: one for as long as nobody knows about the squad, one more while guards look for it, and a third in a fight.

enum Mood { MENUS, CALM, TENSE, FIGHT }

const SILENT_DB: float = -60.0
## How loud each recording is in every mood, in decibels.
const LAYERS: Dictionary[StringName, Array] = {
	&"music_theme": [0.0, SILENT_DB, SILENT_DB, SILENT_DB],
	&"music_calm": [SILENT_DB, -3.0, -5.0, -12.0],
	&"music_tense": [SILENT_DB, SILENT_DB, -4.0, -6.0],
	&"music_fight": [SILENT_DB, SILENT_DB, SILENT_DB, -4.0],
}
## Trouble comes fast, and takes its time to go.
const RISES_DB_PER_SECOND: float = 45.0
const FALLS_DB_PER_SECOND: float = 7.0
const LINGERS_SECONDS: float = 5.0
## While the game is paused.
const HUSHED_DB: float = -9.0

## The guards whose moods count. None in the menus.
var garrison: Garrison
var is_hushed: bool = false
var mood: Mood = Mood.MENUS
var voices: Dictionary[StringName, AudioStreamPlayer] = {}
var _lingers_left: float = 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	for name_: StringName in LAYERS:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.stream = Sounds.stream_of(name_)
		voice.volume_db = SILENT_DB
		voice.bus = &"Music"
		add_child(voice)
		voices[name_] = voice


## A page in the background gets no frames, but its music would go on.
func hold(is_held: bool) -> void:
	for voice: AudioStreamPlayer in voices.values():
		voice.stream_paused = is_held


func _process(delta: float) -> void:
	var now: Mood = _mood_of_the_guards()
	_lingers_left -= delta
	if now == Mood.MENUS or now >= mood or _lingers_left <= 0.0:
		_lingers_left = LINGERS_SECONDS
		mood = now
	for name_: StringName in voices:
		var voice: AudioStreamPlayer = voices[name_]
		var wanted: float = LAYERS[name_][mood]
		if is_hushed and wanted > SILENT_DB:
			wanted += HUSHED_DB
		voice.volume_db = move_toward(voice.volume_db, wanted, delta * (RISES_DB_PER_SECOND if wanted > voice.volume_db else FALLS_DB_PER_SECOND * (3.0 if mood == Mood.MENUS or name_ == &"music_theme" else 1.0)))
	# The layers of a mission start together, and those that nobody hears yet keep pace.
	var in_mission: bool = mood != Mood.MENUS
	_play([&"music_theme"], not in_mission)
	_play([&"music_calm", &"music_tense", &"music_fight"], in_mission)


## They stop once they've faded.
func _play(names: Array[StringName], is_on: bool) -> void:
	for name_: StringName in names:
		var voice: AudioStreamPlayer = voices[name_]
		if is_on and not voice.playing:
			voice.play()
		elif not is_on and voice.playing and voice.volume_db <= SILENT_DB:
			voice.stop()


func _mood_of_the_guards() -> Mood:
	if not is_instance_valid(garrison):
		return Mood.MENUS
	var worst: Mood = Mood.CALM
	for guard: EnemyAI in garrison.standing():
		if guard.state == EnemyAI.State.COMBAT:
			return Mood.FIGHT
		if guard.state != EnemyAI.State.PATROL:
			worst = Mood.TENSE
	return worst
