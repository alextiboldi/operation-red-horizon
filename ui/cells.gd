class_name Cells
extends StyleBox
## A bar made of slanted cells, each as wide as the next. The last one can be there in part.

@export var fill: Color = Color(0.91, 0.93, 0.9)
@export var cell_px: float = 8.0
@export var gap_px: float = 2.0
@export var slant: float = 0.45


func _draw(canvas: RID, rect: Rect2) -> void:
	var lean: float = rect.size.y * slant
	var points: PackedVector2Array = []
	var corners: PackedInt32Array = []
	var x: float = 0.0
	while x < rect.size.x - 0.5:
		var wide: float = minf(cell_px - gap_px, rect.size.x - x)
		var first: int = points.size()
		for corner: Vector2 in [Vector2(x + lean, 0.0), Vector2(x + wide + lean, 0.0), Vector2(x + wide, rect.size.y), Vector2(x, rect.size.y)] as Array[Vector2]:
			points.append(rect.position + corner)
		corners.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		x += cell_px
	if corners:
		RenderingServer.canvas_item_add_triangle_array(canvas, corners, points, [fill])
