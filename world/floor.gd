class_name Floor
extends RefCounted
## What the map shows of one part of a level once everything higher than `top_m` is cut away. Without that, it would only
## show roofs.

var title: String
## A square, by x and z.
var area: Rect2
var top_m: float
## From straight above, by day. Null where nothing can be drawn.
var photo: Texture2D


func _init(title_: String, middle: Vector2, wide_m: float, top_m_: float) -> void:
	title = title_
	area = Rect2(middle - Vector2.ONE * wide_m / 2.0, Vector2.ONE * wide_m)
	top_m = top_m_
