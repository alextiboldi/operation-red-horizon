class_name Captions
extends VBoxContainer
## Says in words what there is to hear, and from where, for everyone who can't hear it or plays without sound.

const SECONDS: float = 2.6
const MOST: int = 4
const LISTENS_EVERY_SECONDS: float = 1.0
## By how a sound's name begins. Whatever isn't here isn't worth reading.
const WORDS: Dictionary[String, String] = {
	"rifle": "Gunfire", "smg": "Gunfire", "pistol": "Gunfire", "heavy": "Gunfire", "shotgun": "Gunfire", "marksman": "Rifle shot", "sniper": "Rifle shot",
	"carbine": "Gunfire", "cannon": "Heavy rifle", "grenade_launcher": "Grenade launcher",
	"explosion": "Explosion", "breach": "Explosion", "mortar_launch": "Mortar fires", "mortar_whistle": "Mortar round comes down",
	"alert_spotted": "Guard shouts", "alert_suspicious": "Guard mutters", "guard_radio": "Guard on the radio",
	"siren": "Siren", "helicopter": "Helicopter", "truck_engine": "Engine", "drone_down": "Drone crashes", "drone": "Drone", "sentinel_buzz": "Their drone", "sentinel_call": "Their drone calls the guards", "beep_charge": "Charge beeps",
	"grenade_clatter": "Something clatters", "smoke": "Smoke hisses", "flash_bang": "Flash grenade",
	"step": "Footsteps", "crawl": "Rustling", "foliage": "Rustling", "bodyfall": "Someone falls", "whizz": "Bullet flies past", "thunder": "Thunder",
}
## Nobody hears footsteps and the like from further away than this many times the distance at which they're loudest.
const CARRIES: float = 6.0
const SIDES: Array[String] = ["ahead", "right", "behind", "left"]

var player: PlayerController
var is_on: bool = Settings.captions

var _until_next: float = 0.0
var _left: Dictionary[String, float] = {}
var _labels: Dictionary[String, Label] = {}


func _ready() -> void:
	# Everyone who plays a sound calls this group.
	add_to_group("sounds")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.changed.connect(func() -> void: is_on = Settings.captions)


func add(name_: StringName, at: Vector3, _decibels: float, loud_m: float) -> void:
	if not is_on:
		return
	var words: String = _words_for(name_)
	var ears: Transform3D = player.camera().global_transform
	var distance: float = ears.origin.distance_to(at)
	# The player knows what they do themselves.
	if not words or distance > loud_m * CARRIES or player.operator.global_position.distance_to(at) < 2.5:
		return
	var to: Vector3 = ears.basis.inverse() * (at - ears.origin)
	words += ", " + SIDES[posmod(roundi(atan2(to.x, -to.z) / (PI / 2.0)), 4)]
	if words not in _labels:
		if _labels.size() >= MOST:
			_remove(_labels.keys()[0])
		_labels[words] = Kit.text("")
		_labels[words].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_labels[words].add_theme_constant_override(&"outline_size", 6)
		_labels[words].add_theme_color_override(&"font_outline_color", Markers.SHADE)
		add_child(_labels[words])
		_labels[words].text = "%s, %d m" % [words, roundi(player.operator.global_position.distance_to(at))]
	_left[words] = SECONDS


func _process(delta: float) -> void:
	_until_next -= delta
	if is_on and _until_next <= 0.0:
		_until_next = LISTENS_EVERY_SECONDS
		for loop: AudioStreamPlayer3D in get_tree().get_nodes_in_group("loops"):
			# In a browser, a sound that's paused still counts as playing.
			if loop.playing and not loop.stream_paused and loop.is_inside_tree():
				add(loop.get_meta(&"sound"), loop.global_position, 0.0, loop.max_distance / CARRIES)
	for words: String in _left.keys():
		_left[words] -= delta
		if _left[words] <= 0.0:
			_remove(words)


func _remove(words: String) -> void:
	_labels[words].queue_free()
	_labels.erase(words)
	_left.erase(words)


func _words_for(name_: StringName) -> String:
	for start: String in WORDS:
		if name_.begins_with(start):
			return WORDS[start]
	return ""
