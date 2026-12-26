extends Kept
## What the player chose: keys, sound, looks. An autoload.

signal changed
## The player chose a quality, or left it to the game once more.
signal quality_picked

enum Quality { LOW, MEDIUM, HIGH }

## Everything that can go on another key, in the order the settings list it.
const ACTIONS: Dictionary[StringName, String] = {
	&"move_forward": "Forward",
	&"move_back": "Back",
	&"move_left": "Left",
	&"move_right": "Right",
	&"sprint": "Sprint",
	&"crouch": "Crouch",
	&"prone": "Lie down",
	&"lean_left": "Lean left",
	&"lean_right": "Lean right",
	&"use": "Use, help, take",
	&"fire": "Fire",
	&"aim": "Aim",
	&"reload": "Reload",
	&"weapon_1": "First weapon",
	&"weapon_2": "Second weapon",
	&"swap_shoulder": "Swap shoulder",
	&"command": "Command wheel",
	&"go": "Go, for whoever waits",
	&"helmet": "Helmet camera (hold)",
	&"pick_1": "Pick the first mate",
	&"pick_2": "Pick the second mate",
	&"pick_3": "Pick the third mate",
	&"mark": "Mark for a sync shot",
	&"binoculars": "Binoculars",
	&"night_vision": "Night vision",
	&"charge": "Set off a charge (hold to lay)",
	&"first_aid": "First aid kit (hold)",
	&"smoke": "Throw smoke",
	&"flash": "Throw flash",
	&"mortar": "Mortar strike",
	&"map": "Map",
	&"drone": "Drone",
	&"drone_up": "Drone up",
	&"drone_down": "Drone down",
}
## These only work while the drone flies, and share keys with what only works on foot.
const IN_THE_AIR: Array[StringName] = [&"drone_up", &"drone_down"]
## And these only while the player decides whom something is for.
const PICKS: Array[StringName] = [&"pick_1", &"pick_2", &"pick_3"]
const ALWAYS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"command", &"go", &"mark", &"charge", &"mortar", &"map", &"drone"]
const BUTTONS: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "Left button", MOUSE_BUTTON_RIGHT: "Right button", MOUSE_BUTTON_MIDDLE: "Middle button",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
	MOUSE_BUTTON_XBUTTON1: "Side button 1", MOUSE_BUTTON_XBUTTON2: "Side button 2",
}
const BUSES: Dictionary[StringName, StringName] = {&"loudness": &"Master", &"world_loudness": &"World", &"radio_loudness": &"Radio", &"music_loudness": &"Music"}
const LOOK_SPEEDS: Vector2 = Vector2(0.2, 3.0)
## How many pixels of the 3D picture each quality draws at most. A larger window gets a softer picture.
const PIXELS: Dictionary[Quality, float] = {Quality.LOW: 0.6e6, Quality.MEDIUM: 1.5e6, Quality.HIGH: 4.0e6}

## How fast the mouse turns the view, compared with the usual.
var look_speed: float = 1.0:
	set(value):
		look_speed = value
		_on_changed()
## From 0 to 1: everything, the world, the radio, and the music.
var loudness: float = 0.8:
	set(value):
		loudness = value
		_on_changed()
var world_loudness: float = 1.0:
	set(value):
		world_loudness = value
		_on_changed()
var radio_loudness: float = 1.0:
	set(value):
		radio_loudness = value
		_on_changed()
var music_loudness: float = 0.7:
	set(value):
		music_loudness = value
		_on_changed()
var quality: Quality = Quality.HIGH:
	set(value):
		quality = value
		_on_changed()
## The game picks the quality, see autoload/pace.gd.
var is_quality_automatic: bool = true:
	set(value):
		is_quality_automatic = value
		_on_changed()
## Writes out what there is to hear, and from where.
var captions: bool = false:
	set(value):
		captions = value
		_on_changed()
## Marker colours that everybody can tell apart.
var safe_colors: bool = false:
	set(value):
		safe_colors = value
		_on_changed()
var camera_shake: bool = true:
	set(value):
		camera_shake = value
		_on_changed()
## Only the keys that aren't where they started. A positive number is a key's place on the keyboard, and a negative one
## a mouse button.
var keys: Dictionary[StringName, int] = {}
## What's printed on the keys, by the place where they are, if it isn't what an American keyboard has there.
var labels: Dictionary[StringName, int] = {}

var _is_busy: bool = false
var _layout: JavaScriptObject


func _ready() -> void:
	if not file:
		file = "user://settings.cfg"
	_is_busy = true
	restore()
	_is_busy = false
	apply()
	get_tree().root.size_changed.connect(_fit_the_picture)
	_ask_for_the_layout()


func start_over() -> void:
	var fresh: Node = (get_script() as GDScript).new()
	_is_busy = true
	keys.clear()
	for name_: StringName in _names():
		if get(name_) is not Dictionary:
			set(name_, fresh.get(name_))
	_is_busy = false
	fresh.free()
	_on_changed()
	quality_picked.emit()


## 0 leaves it to the game, which begins with the best. The others are the qualities, from low to high.
func pick_quality(choice: int) -> void:
	is_quality_automatic = choice == 0
	quality = (Quality.HIGH if choice == 0 else choice - 1) as Quality
	quality_picked.emit()


## Puts an action on a key, or on a mouse button if the number is negative. Whatever was there gets the old key in
## return. If it can't go there, because of a third one, nothing changes. Returns what to tell the player, if anything.
func bind(action: StringName, code: int) -> String:
	var old: int = code_of(action)
	var others: Array[StringName] = _on_the_key(code, action)
	for other: StringName in others:
		for third: StringName in _on_the_key(old, other):
			if third != action:
				return "%s is on that key, and can't go to %s instead because of \"%s\"." % [ACTIONS[other], name_of(old), ACTIONS[third]]
	for other: StringName in others:
		_set_key(other, old)
	_set_key(action, code)
	_on_changed()
	if others.is_empty() or old == code:
		return ""
	return "%s %s on %s now." % [" and ".join(others.map(func(other: StringName) -> String: return ACTIONS[other])), "is" if others.size() == 1 else "are", name_of(old)]


## Everything on this key that someone could mean at the same moment as this action.
func _on_the_key(code: int, action: StringName) -> Array[StringName]:
	var found: Array[StringName] = []
	for name_: StringName in ACTIONS:
		if name_ != action and code_of(name_) == code and _are_both_meant(name_, action):
			found.append(name_)
	return found


## The number of the key that an action is on.
func code_of(action: StringName) -> int:
	return keys.get(action, _usual_code(action))


## What to call the key that an action is on.
func key_name(action: StringName) -> String:
	return name_of(code_of(action))


func name_of(code: int) -> String:
	if code < 0:
		return BUTTONS.get(-code, "Button %d" % -code)
	return OS.get_keycode_string(labels.get(StringName(str(code)), code))


## Remembers what's printed on a key that was just pressed.
func learn(event: InputEventKey) -> void:
	if event.key_label and event.key_label != event.physical_keycode:
		labels[StringName(str(event.physical_keycode))] = event.key_label


## Makes everything the way it was chosen.
func apply() -> void:
	for name_: StringName in BUSES:
		var bus: int = AudioServer.get_bus_index(BUSES[name_])
		var how_loud: float = get(name_)
		AudioServer.set_bus_mute(bus, how_loud <= 0.0)
		if how_loud > 0.0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(how_loud))
	for action: StringName in ACTIONS:
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, _event(code_of(action)))
	_fit_the_picture()


func _names() -> Array[StringName]:
	return [&"look_speed", &"loudness", &"world_loudness", &"radio_loudness", &"music_loudness", &"quality", &"is_quality_automatic", &"captions", &"safe_colors", &"camera_shake", &"keys", &"labels"]


func _tidy() -> void:
	look_speed = clampf(look_speed, LOOK_SPEEDS.x, LOOK_SPEEDS.y)
	for name_: StringName in BUSES:
		set(name_, clampf(get(name_), 0.0, 1.0))
	quality = clampi(quality, Quality.LOW, Quality.HIGH) as Quality
	for action: StringName in keys.keys():
		if action not in ACTIONS or keys[action] == 0:
			keys.erase(action)


func _on_changed() -> void:
	if not _is_busy:
		apply()
		keep()
		changed.emit()


## Whether someone could mean either of them at the same moment.
func _are_both_meant(a: StringName, b: StringName) -> bool:
	return (a in IN_THE_AIR) == (b in IN_THE_AIR) and (a in PICKS) == (b in PICKS) or a in ALWAYS or b in ALWAYS


func _set_key(action: StringName, code: int) -> void:
	if code == _usual_code(action):
		keys.erase(action)
	else:
		keys[action] = code


func _usual_code(action: StringName) -> int:
	var event: InputEvent = ProjectSettings.get_setting("input/" + action)["events"][0]
	return -(event as InputEventMouseButton).button_index if event is InputEventMouseButton else (event as InputEventKey).physical_keycode as int


func _event(code: int) -> InputEvent:
	if code < 0:
		var button: InputEventMouseButton = InputEventMouseButton.new()
		button.device = -1
		button.button_index = -code as MouseButton
		return button
	var key: InputEventKey = InputEventKey.new()
	key.device = -1
	key.physical_keycode = code as Key
	return key


func _fit_the_picture() -> void:
	var root: Window = get_tree().root
	root.scaling_3d_scale = clampf(sqrt(PIXELS[quality] / maxf(root.size.x * root.size.y, 1.0)), 0.3, 1.0)
	root.msaa_3d = Viewport.MSAA_2X if quality == Quality.HIGH else Viewport.MSAA_DISABLED


## Chrome and Edge know what's printed on every key. The other browsers only tell once one is pressed.
func _ask_for_the_layout() -> void:
	if not OS.has_feature("web"):
		return
	_layout = JavaScriptBridge.create_callback(func(found: Array) -> void:
		var letters: Dictionary = JSON.parse_string(found[0])
		for place: String in letters:
			var key: Key = OS.find_keycode_from_string(place.trim_prefix("Key").trim_prefix("Digit"))
			var label: Key = OS.find_keycode_from_string((letters[place] as String).to_upper())
			if key and label and key != label:
				labels[StringName(str(key))] = label
		changed.emit())
	JavaScriptBridge.get_interface("window").set("redHorizonLayout", _layout)
	JavaScriptBridge.eval("navigator.keyboard?.getLayoutMap?.().then(map => window.redHorizonLayout(JSON.stringify(Object.fromEntries([...map].filter(([place]) => /^(Key|Digit)/.test(place)))))).catch(() => {})")
