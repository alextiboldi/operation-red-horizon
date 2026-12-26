class_name Screen
extends Control
## One page of the menus. It works with the mouse, and with the keyboard alone.

const MARGIN: int = 72

var _first: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_show_up()


func _show_up() -> void:
	_build()
	if _first:
		# The outline appears once someone uses the keyboard.
		_first.grab_focus(true)
	_tell_where_buttons_are.call_deferred()


## All over again, after something changed that decides what's on it.
func rebuild() -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	_show_up()


## Puts its controls in place.
func _build() -> void:
	pass


## Fills the window with this, minus a margin.
func _lay_out(content: Control) -> void:
	var margins: MarginContainer = MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right"] as Array[StringName]:
		margins.add_theme_constant_override(side, MARGIN)
	for side: StringName in [&"margin_top", &"margin_bottom"] as Array[StringName]:
		margins.add_theme_constant_override(side, MARGIN / 2)
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margins.add_child(content)
	add_child(margins)


## So that tools/web.py can click them, and see which choice is picked. Pages with long texts take a few frames to settle.
func _tell_where_buttons_are() -> void:
	var places: String = ""
	var settled: int = 0
	while settled < 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var now: String = JSON.stringify(_buttons())
		settled = settled + 1 if now == places else 0
		places = now
	print("screen %s %s" % [(get_script() as GDScript).get_global_name(), places])


func _buttons() -> Dictionary[String, Array]:
	var places: Dictionary[String, Array] = {}
	for one: Control in find_children("*", "Button", true, false) + find_children("*", "LineEdit", true, false):
		if one.is_visible_in_tree():
			var at: Vector2 = get_viewport().get_screen_transform() * one.get_global_rect().get_center()
			var is_picked: bool = one is Button and (one as Button).button_pressed
			# Those with only an icon say what they do when the mouse is on them.
			var words: String = (one as Button).text if one is Button else (one as LineEdit).placeholder_text
			places[words if words else one.tooltip_text] = [roundi(at.x), roundi(at.y), is_picked]
	return places
