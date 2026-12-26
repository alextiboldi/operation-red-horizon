class_name GoalList
extends VBoxContainer
## The time, what's left to do, what's urgent about it, and how to get out afterwards.

const DONE: Color = Color(1.0, 1.0, 1.0, 0.5)
const ICON_SIZE: float = 22.0

var stage: Stage
## Whom the player steers.
var own: Operator

var _time: Label
var _titles: Array[Label] = []
var _notes: Array[Label] = []
var _marks: Array[TextureRect] = []
var _way_out: Label


func _ready() -> void:
	add_theme_constant_override(&"separation", 4)
	_time = Kit.text("", &"Subheading")
	add_child(_time)
	for objective: Objective in stage.mission.objectives:
		_marks.append(Kit.icon("circle", ICON_SIZE))
		_titles.append(Kit.text(objective.title))
		_notes.append(Kit.text(""))
		_notes[-1].add_theme_color_override(&"font_color", Hud.WARNING)
		add_child(Kit.row(8, [_marks[-1], _titles[-1], _notes[-1]]))
	_way_out = Kit.text("", &"Subheading")
	add_child(_way_out)


func _process(_delta: float) -> void:
	var minutes: int = int(stage.climate.hour * 60.0)
	_time.text = "%d:%02d" % [minutes / 60, minutes % 60]
	for i: int in _titles.size():
		var objective: Objective = stage.mission.objectives[i]
		_marks[i].texture = load(Kit.ICON % ["circle", "circle-check", "circle-x"][objective.state])
		_titles[i].modulate = Color.WHITE if objective.state == Objective.State.OPEN else DONE
		_marks[i].modulate = _titles[i].modulate
		_notes[i].text = objective.remark()
	_way_out.text = _next_step()
	_way_out.visible = _way_out.text != ""


func _next_step() -> String:
	var exit: Extraction = stage.mission.extraction
	if not exit.is_open:
		return ""
	var missing: Array[Operator] = exit.missing(stage.squad)
	if (own if own else stage.squad.leader) in missing or missing.is_empty():
		return "Get to the helicopter" if missing else "Hold on"
	return "Waiting for " + " and ".join(missing.map(func(one: Operator) -> String: return one.call_sign))
