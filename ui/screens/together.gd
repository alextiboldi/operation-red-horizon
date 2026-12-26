class_name Together
extends Screen
## Where friends find each other. One of them starts a room, and the others join it with its code.

signal start_chosen
signal join_chosen(code: String)
signal left

const WIDTH: float = 470.0
const CODE_LETTERS: int = 5
## What to do when it didn't work, by the number that the other end gave as the reason.
const TROUBLE: Dictionary[int, String] = {
	Line.OTHER_VERSION: "The room runs another version of the game. Reload the page, then try again.",
	Line.FULL: "That room is full. Four people is the most.",
	Line.NO_SUCH_ROOM: "There's no room with that code. Rooms close a minute after everyone has left.",
	Line.TOO_BUSY: "The server is busy right now. Try again in a few minutes.",
	Line.JUNK: "The room lost track of you. Join again.",
}

## What went wrong last time, if anything.
var trouble: String = ""
## The code of the last room, to get back in.
var code: String = ""
## The room that somebody is in, or tries to reach.
var guest: Guest

var _field: LineEdit
var _join: Button


## Why it ended. Someone may have been in there already, or never got that far.
static func trouble_with(because: int, was_inside: bool) -> String:
	if because in TROUBLE:
		return TROUBLE[because]
	return "The connection broke. Join again to go on where you were." if was_inside else "Can't reach the server. Check your connection, then try again."


func _is_inside() -> bool:
	return guest != null and guest.number >= 0


func _build() -> void:
	var content: VBoxContainer
	if _is_inside():
		_first = Kit.button("Leave room", "log-out", left.emit, &"Quiet")
		content = Kit.column(0, [
			Kit.text("You're in", &"Heading"),
			Kit.space(6.0),
			Kit.text("%s picks the mission. You'll see the briefing as soon as that's done." % guest.host_name(), &"", true),
			Kit.space(22.0),
			Kit.row(0, [_first]),
		])
	else:
		content = _build_door()
	var sheet: PanelContainer = Kit.sheet(content)
	sheet.custom_minimum_size.x = WIDTH
	_lay_out(Kit.row(0, [Kit.column(0, [Kit.spring(), sheet, Kit.spring()])]))


func _build_door() -> VBoxContainer:
	var start: Button = Kit.button("Start a room", "users", start_chosen.emit)
	start.disabled = guest != null
	_field = LineEdit.new()
	_field.placeholder_text = "Code"
	_field.max_length = CODE_LETTERS
	_field.text = code
	_field.editable = guest == null
	_field.custom_minimum_size.x = 170.0
	_field.text_changed.connect(_on_typed)
	_field.text_submitted.connect(func(_text: String) -> void: _on_join())
	_join = Kit.button("Join", "log-in", _on_join)
	_on_typed(code)
	_first = _join if code else start
	return Kit.column(0, [
		Kit.text("Play together", &"Heading"),
		Kit.space(6.0),
		Kit.text("Up to four people, one squad. The computer plays for whoever is missing.", &"", true),
		Kit.space(22.0),
		Kit.row(0, [start]),
		Kit.space(24.0),
		Kit.text("Did a friend send you a code?", &"Subheading"),
		Kit.space(8.0),
		Kit.row(10, [_field, _join]),
		Kit.space(12.0),
		Kit.text("Connecting…" if guest else trouble, &"", true),
		Kit.space(16.0),
		Kit.row(0, [Kit.button("Back", "undo-2", left.emit, &"Quiet")]),
	])


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _is_inside():
		left.emit()


func _on_typed(text: String) -> void:
	var caret: int = _field.caret_column
	_field.text = text.to_upper()
	_field.caret_column = caret
	_join.disabled = guest != null or text.length() < CODE_LETTERS


func _on_join() -> void:
	if not _join.disabled:
		join_chosen.emit(_field.text)
