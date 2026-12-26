class_name RadioLog
extends VBoxContainer
## Writes out what comes over the radio, for a few seconds each.

const SECONDS: float = 4.5
const MOST: int = 3
const FONT_SIZE: int = 20

var _left: Dictionary[Label, float] = {}


func say(who: String, line: String) -> void:
	var label: Label = Label.new()
	label.text = "%s: %s" % [who, line] if who else line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0.027, 0.035, 0.043, 0.8))
	add_child(label)
	_left[label] = SECONDS
	Beeper.play(self, &"radio_open", -12.0, &"Radio")
	if _left.size() > MOST:
		_remove(_left.keys()[0])


func _process(delta: float) -> void:
	for label: Label in _left.keys():
		_left[label] -= delta
		if _left[label] <= 0.0:
			_remove(label)


func _remove(label: Label) -> void:
	_left.erase(label)
	label.queue_free()
