class_name SettingsScreen
extends Screen
## Sound, picture and keys. Everything takes effect at once and stays.

signal left

const YES_NO: Array[String] = ["Off", "On"]
const CODES_THAT_CANCEL: Array[Key] = [KEY_ESCAPE]
## Together with these, half the keyboard closes the page or opens another, and no page can prevent that.
const FOR_THE_BROWSER: Array[Key] = [KEY_CTRL, KEY_META]

## The action that gets the next key, or nothing.
var _waits_for: StringName = &""
var _keys: Dictionary[StringName, Button] = {}
var _graphics: HBoxContainer
var _news: Label


func _ready() -> void:
	super()
	Settings.changed.connect(_name_keys)
	Settings.changed.connect(_name_graphics)


func _build() -> void:
	_first = Kit.button("Done", "check", left.emit)
	var options: GridContainer = GridContainer.new()
	options.columns = 2
	options.add_theme_constant_override(&"h_separation", 24)
	options.add_theme_constant_override(&"v_separation", 12)
	_add(options, "Volume", _slider(&"loudness", 0.0, 1.0))
	_add(options, "World", _slider(&"world_loudness", 0.0, 1.0))
	_add(options, "Radio", _slider(&"radio_loudness", 0.0, 1.0))
	_add(options, "Music", _slider(&"music_loudness", 0.0, 1.0))
	_add(options, "Mouse speed", _slider(&"look_speed", Settings.LOOK_SPEEDS.x, Settings.LOOK_SPEEDS.y))
	_graphics = Kit.choices(["Automatic", "Low", "Medium", "High"], [], 0 if Settings.is_quality_automatic else Settings.quality + 1, Settings.pick_quality)
	_add(options, "Graphics", _graphics)
	_add(options, "Describe sounds in text", _switch(&"captions"))
	_add(options, "Colour-blind safe markers", _switch(&"safe_colors"))
	_add(options, "Camera shakes", _switch(&"camera_shake"))

	var keys: GridContainer = GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override(&"h_separation", 18)
	keys.add_theme_constant_override(&"v_separation", 5)
	for action: StringName in Settings.ACTIONS:
		var what: Label = Kit.text(Settings.ACTIONS[action])
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		keys.add_child(what)
		_keys[action] = Kit.button("", "", _ask_for_key.bind(action), &"Choice")
		_keys[action].custom_minimum_size.x = 150.0
		keys.add_child(_keys[action])
	var list: ScrollContainer = ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.follow_focus = true
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(keys)
	_news = Kit.text("", &"Small", true)
	var right_side: PanelContainer = Kit.sheet(Kit.column(12, [Kit.text("Keys", &"Subheading"), list, _news]))
	right_side.custom_minimum_size.x = 420.0
	var left_side: PanelContainer = Kit.sheet(Kit.column(0, [
		Kit.text("Settings", &"Heading"),
		Kit.space(20.0),
		options,
		Kit.spring(),
		Kit.row(18, [_first, Kit.button("Reset everything", "rotate-ccw", _reset, &"Quiet")]),
	]))
	left_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lay_out(Kit.row(24, [left_side, right_side]))
	_name_keys()
	_name_graphics()


func _input(event: InputEvent) -> void:
	if not _waits_for:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			left.emit()
		return
	var key: InputEventKey = event as InputEventKey
	var button: InputEventMouseButton = event as InputEventMouseButton
	if not (key and key.pressed and not key.echo) and not (button and button.pressed):
		return
	var action: StringName = _waits_for
	if button and button.button_index == MOUSE_BUTTON_LEFT and not _keys[action].get_global_rect().has_point(button.position):
		# They'd rather do what they clicked.
		_stop_waiting()
		return
	get_viewport().set_input_as_handled()
	if key and key.physical_keycode in FOR_THE_BROWSER:
		_news.text = "Browsers need that key, as in Ctrl+W. Pick another one."
		return
	_stop_waiting()
	if key and key.physical_keycode in CODES_THAT_CANCEL:
		return
	if key:
		Settings.learn(key)
	_news.text = Settings.bind(action, key.physical_keycode as int if key else -button.button_index)


func _stop_waiting() -> void:
	_waits_for = &""
	_news.text = ""
	_name_keys()


func _ask_for_key(action: StringName) -> void:
	_name_keys()
	_waits_for = action
	_keys[action].text = "Press a key"
	_news.text = "Or a mouse button, right here. Esc keeps the old one."


func _name_keys() -> void:
	for action: StringName in _keys:
		_keys[action].text = Settings.key_name(action)


## What the game has picked, for someone who left it to the game.
func _name_graphics() -> void:
	var in_use: Button = _graphics.get_child(Settings.quality + 1) as Button
	(_graphics.get_child(0) as Button).text = "Automatic (%s)" % in_use.text.to_lower() if Settings.is_quality_automatic else "Automatic"


func _reset() -> void:
	Settings.start_over()
	# Every control shows the old value.
	rebuild()


func _slider(name_: StringName, from: float, to: float) -> HSlider:
	return Kit.slider(from, to, Settings.get(name_), func(value: float) -> void: Settings.set(name_, value))


func _switch(name_: StringName) -> HBoxContainer:
	return Kit.choices(YES_NO, [], int(Settings.get(name_)), func(index: int) -> void: Settings.set(name_, index == 1))


func _add(options: GridContainer, title: String, control: Control) -> void:
	var label: Label = Kit.text(title)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_child(label)
	options.add_child(control)
