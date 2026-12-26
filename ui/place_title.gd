class_name PlaceTitle
extends CanvasLayer
## Says where a mission begins and when, the way films do. It leaves by itself.

const COMES_SECONDS: float = 0.9
const STAYS_SECONDS: float = 4.2
const LEAVES_SECONDS: float = 1.4
const LETTERS_PX: int = 52
## Between the goals and the squad, where nothing else is.
const FROM_LEFT: float = 72.0
const ABOVE_THE_MIDDLE: float = 162.0
## Any wider, and it would run across whoever stands in the middle of the picture.
const WIDEST: float = 304.0
const INK: Color = Color(0.027, 0.035, 0.043, 0.55)
## Whoever does one of these needs to see what's behind it.
const MAKES_WAY_FOR: Array[StringName] = [&"aim", &"fire", &"binoculars", &"drone", &"map", &"command"]
const MAKES_WAY_SECONDS: float = 0.2

var _place: String
var _when: String
var _lines: VBoxContainer
var _film: Tween


func _init(place: String, when: String) -> void:
	_place = place
	_when = when


func _ready() -> void:
	# Above what goggles do to the picture.
	layer = 2
	var name_: Label = Kit.text(_place, &"Heading")
	name_.uppercase = true
	name_.add_theme_font_size_override("font_size", LETTERS_PX)
	name_.add_theme_constant_override("line_spacing", -10)
	name_.autowrap_mode = TextServer.AUTOWRAP_WORD
	name_.custom_minimum_size.x = WIDEST
	var mark: ColorRect = ColorRect.new()
	mark.color = Title.RED
	mark.custom_minimum_size = Vector2(56.0, 4.0)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var when: Label = Kit.text(_when, &"Subheading")
	for text: Label in [name_, when] as Array[Label]:
		text.add_theme_constant_override("outline_size", 10)
		text.add_theme_color_override("font_outline_color", INK)
	name_.add_child(_shade())
	_lines = Kit.column(4, [mark, name_, when])
	_lines.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_lines.position = Vector2(FROM_LEFT, -ABOVE_THE_MIDDLE)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.modulate.a = 0.0
	add_child(_lines)
	_film = create_tween()
	_film.tween_property(_lines, "modulate:a", 1.0, COMES_SECONDS)
	_film.parallel().tween_property(_lines, "position:x", FROM_LEFT, COMES_SECONDS).from(FROM_LEFT - 24.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_leave(STAYS_SECONDS, LEAVES_SECONDS)


func _input(event: InputEvent) -> void:
	if MAKES_WAY_FOR.any(func(action: StringName) -> bool: return event.is_action_pressed(action)):
		_film.kill()
		# Even while the world waits for the player's plan.
		_film = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_leave(0.0, MAKES_WAY_SECONDS)


## Pale letters need something dark behind them where there's snow.
func _shade() -> TextureRect:
	var soft: GradientTexture2D = GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color(INK, 0.62))
	soft.gradient.set_color(1, Color(INK, 0.0))
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var shade: TextureRect = TextureRect.new()
	shade.texture = soft
	shade.show_behind_parent = true
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.offset_left = -130.0
	shade.offset_right = 130.0
	shade.offset_top = -70.0
	shade.offset_bottom = 100.0
	return shade


func _leave(after: float, takes: float) -> void:
	_film.tween_property(_lines, "modulate:a", 0.0, takes).set_delay(after)
	_film.tween_callback(queue_free)


## It has no business on the page that a pause shows.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		visible = what == NOTIFICATION_UNPAUSED
