class_name PlanScreen
extends Screen
## The same map as during a mission, before anyone is there. Routes start at the way in, and wait for the first "Go".

signal left

const WIDTH: float = 226.0

var stage: Stage
var plan: Plan
## The room, for those who play with friends.
var guest: Guest
var planner: Planner = Planner.new()


func _build() -> void:
	planner.stage = stage
	planner.own = stage.squad.minds[guest.number].operator if guest else stage.squad.leader
	planner.link = guest
	planner.map.way_in = plan.way_in
	planner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if guest:
		# The host may think again about how to get there.
		guest.room_changed.connect(func() -> void: planner.map.way_in = plan.way_in)
	else:
		planner.changed.connect(func() -> void: plan.keep_routes(stage))
	_first = Kit.button("Done", "check", left.emit)
	var words: VBoxContainer = Kit.column(12, [
		Kit.text("Plan", &"Heading"),
		Kit.text("Pick somebody, then click where they should go, and drag to what they should watch. If you click on a goal, a weak wall or an alarm, they see to it.", &"", true),
		Kit.text(("Nobody sets off until somebody presses %s. To your friends, it's only a suggestion." if guest
				else "Everyone stays with you until you press %s.") % Settings.key_name(&"go"), &"", true),
		Kit.spring(),
		Kit.button("Remove all", "x", planner.remove_all, &"Quiet"),
		_first,
	])
	words.custom_minimum_size.x = WIDTH
	_lay_out(Kit.row(24, [words, planner]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		left.emit()
