class_name Title
extends Screen
## The first thing anyone sees.

signal play_chosen
signal together_chosen
signal settings_chosen
signal credits_chosen
signal stress_test_chosen

const RED: Color = Color(1.0, 0.27, 0.15)


func _build() -> void:
	_first = Kit.button("Play", "play", play_chosen.emit)
	var buttons: VBoxContainer = Kit.column(10, [
		_first,
		Kit.button("Play together", "users", together_chosen.emit, &"Quiet"),
		Kit.button("Settings", "settings", settings_chosen.emit, &"Quiet"),
	])
	buttons.custom_minimum_size.x = 250.0
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var warning: Label = Kit.text("" if Progress.will_last() else "This browser won't keep your progress or settings. Private windows don't.", &"Small")
	_lay_out(Kit.column(0, [
		Kit.spring(),
		Kit.text("OPERATION", &"Overline"),
		_name(),
		_horizon(),
		Kit.space(34.0),
		buttons,
		Kit.spring(),
		Kit.row(18, [warning, Kit.spring(), Kit.button("Credits", "info", credits_chosen.emit, &"Link"),
				Kit.button("Stress test", "gauge", stress_test_chosen.emit, &"Link")]),
	]))


## RED HORIZON, with the sun for its first O.
func _name() -> Control:
	var words: HBoxContainer = Kit.row(0, [Kit.text("RED H", &"Display"), Sun.new(), Kit.text("RIZON", &"Display")])
	return words


## A red line that gets lost on its way across the window.
func _horizon() -> Control:
	var colors: Gradient = Gradient.new()
	colors.set_color(0, RED)
	colors.set_color(1, Color(RED, 0.0))
	colors.add_point(0.55, RED)
	var line: TextureRect = TextureRect.new()
	line.texture = GradientTexture1D.new()
	(line.texture as GradientTexture1D).gradient = colors
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.custom_minimum_size = Vector2(0.0, 3.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line
