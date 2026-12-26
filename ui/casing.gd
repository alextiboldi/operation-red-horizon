class_name Casing
extends StyleBox
## A panel like a piece of kit: two corners cut off, a thin edge, and a short mark on top in the color of its owner.

@export var fill: Color = Color(0.027, 0.035, 0.043, 0.7)
@export var edge: Color = Color(0.91, 0.93, 0.9, 0.14)
@export var mark: Color = Color(1.0, 0.27, 0.15)
@export var cut: float = 12.0
@export var mark_px: float = 26.0


func _draw(canvas: RID, rect: Rect2) -> void:
	var from: Vector2 = rect.position
	var to: Vector2 = rect.end
	var shape: PackedVector2Array = [from, Vector2(to.x - cut, from.y), Vector2(to.x, from.y + cut), to, Vector2(from.x + cut, to.y), Vector2(from.x, to.y - cut)]
	RenderingServer.canvas_item_add_polygon(canvas, shape, [fill])
	shape.append(from)
	RenderingServer.canvas_item_add_polyline(canvas, shape, [edge], 1.0, true)
	RenderingServer.canvas_item_add_rect(canvas, Rect2(from, Vector2(mark_px, 2.0)), mark)
	# The cut corners shine a little more, like worn metal.
	RenderingServer.canvas_item_add_line(canvas, shape[1], shape[2], Color(edge, minf(edge.a * 3.5, 1.0)), 1.5, true)
	RenderingServer.canvas_item_add_line(canvas, shape[4], shape[5], Color(edge, minf(edge.a * 3.5, 1.0)), 1.5, true)
