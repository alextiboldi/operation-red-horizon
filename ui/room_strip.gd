class_name RoomStrip
extends PanelContainer
## Runs along the top of every page while someone plays with friends: the code to share, who's here, and when they leave.

const ICONS: Dictionary[Room.Standing, String] = {
	Room.Standing.NOBODY: "bot", Room.Standing.LOADING: "loader", Room.Standing.LOADED: "user", Room.Standing.READY: "user-check"}
const COPIED_SECONDS: float = 1.5

var guest: Guest

var _copy: Button
var _note: Label


func _init() -> void:
	theme_type_variation = &"Strip"


## Says how it is right now.
func show_room() -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	_copy = Kit.button(guest.code, "copy", _copy_code, &"Link")
	_copy.tooltip_text = "Copy the code"
	_note = Kit.text("The others are on the mission" if guest.phase == Room.Phase.MISSION else "")
	var line: HBoxContainer = Kit.row(8, [Kit.text("Room", &"Small"), _copy, Kit.spring(), _note, Kit.spring()])
	for i: int in Squad.CALL_SIGNS.size():
		line.add_child(Kit.icon(ICONS[guest.standings[i] as Room.Standing], 20.0))
		line.add_child(Kit.text(Squad.CALL_SIGNS[i] + _role_of(i), &"Small"))
		line.add_child(_gap())
	add_child(line)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not guest or guest.phase != Room.Phase.BRIEFING:
		return
	var is_ready: bool = guest.standings[guest.number] == Room.Standing.READY
	if guest.leaves_in < INF:
		_note.text = "Everyone leaves in %d s" % ceili(guest.leaves_in)
	else:
		_note.text = "Waiting for the others" if is_ready else ""
	if is_ready:
		_note.text += ". Esc if you aren't ready after all"


func _role_of(number: int) -> String:
	if guest.standings[number] == Room.Standing.NOBODY:
		return " (computer)"
	if number == guest.number:
		return " (you)"
	return " (host)" if number == guest.host else ""


func _copy_code() -> void:
	DisplayServer.clipboard_set(guest.code)
	var button: Button = _copy
	button.text = "Copied"
	await get_tree().create_timer(COPIED_SECONDS).timeout
	if is_instance_valid(button):
		button.text = guest.code


func _gap() -> Control:
	var gap: Control = Control.new()
	gap.custom_minimum_size.x = 10.0
	return gap
