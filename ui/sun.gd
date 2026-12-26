class_name Sun
extends Control
## Red Horizon's sun, cut into bars, as large as a capital letter of the game's name.

const RED: Color = Color(1.0, 0.27, 0.15)
## Where its bars begin and end, from -1 at the top to 1 at the bottom.
const BARS: Array[Vector2] = [Vector2(-1.0, 0.1), Vector2(0.2, 0.42), Vector2(0.54, 0.7), Vector2(0.84, 1.0)]
const POINTS: int = 14


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size.x = _radius() * 2.0 + 14.0


func _radius() -> float:
	return get_theme_font_size(&"font_size", &"Display") * 0.355


func _draw() -> void:
	var font: Font = get_theme_font(&"font", &"Display")
	var radius: float = _radius()
	# On the line that the letters stand on.
	var text_px: int = get_theme_font_size(&"font_size", &"Display")
	var middle: Vector2 = Vector2(size.x / 2.0 - 1.0, (size.y - font.get_height(text_px)) / 2.0 + font.get_ascent(text_px) - radius + 1.0)
	for bar: Vector2 in BARS:
		var shape: PackedVector2Array = []
		for i: int in POINTS + 1:
			shape.append(middle + Vector2.from_angle(lerpf(asin(bar.x), asin(bar.y), float(i) / POINTS)) * radius)
		for i: int in POINTS + 1:
			shape.append(middle + Vector2.from_angle(PI - lerpf(asin(bar.y), asin(bar.x), float(i) / POINTS)) * radius)
		draw_colored_polygon(shape, RED)
