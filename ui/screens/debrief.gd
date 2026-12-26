class_name Debrief
extends Screen
## How it went.

signal again_chosen
signal left
signal room_left

var report: Mission.Report
## What each line of it pays, and what the player has with that.
var pay: Array[int] = []
var money: int = 0
## The most points so far, or 0.
var best: int = 0
## What this win has brought.
var news: Array[String] = []
## It was the last mission of all.
var is_the_end: bool = false
## The room, for those who play with friends. There, only the host decides what's next.
var guest: Guest

var _may_decide: bool = true


func _ready() -> void:
	super()
	if guest:
		guest.room_changed.connect(func() -> void:
			if _may_decide != guest.is_host():
				rebuild())


func _build() -> void:
	_may_decide = not guest or guest.is_host()
	var is_won: bool = report.state == Mission.State.WON
	var is_lost: bool = report.state == Mission.State.LOST
	var next: HBoxContainer
	if _may_decide:
		_first = Kit.button("Play again" if is_won else "Try again", "rotate-ccw", again_chosen.emit)
		next = Kit.row(18, [_first, Kit.button("To the map", "map", left.emit, &"Quiet")])
	else:
		_first = Kit.button("Leave room", "log-out", room_left.emit, &"Quiet")
		next = Kit.row(18, [_first, Kit.text("%s picks what's next." % guest.host_name())])
	var lines: GridContainer = GridContainer.new()
	lines.columns = 3
	lines.add_theme_constant_override(&"h_separation", 14)
	lines.add_theme_constant_override(&"v_separation", 8)
	for i: int in report.lines.size():
		var line: Array = report.lines[i]
		lines.add_child(Kit.icon("circle-check" if line[2] else "circle", 22.0))
		var what: Label = Kit.text(line[1])
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.add_child(what)
		var brought: Label = Kit.text("+" + Stock.credits(pay[i]) if pay[i] else "", &"Subheading")
		brought.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		lines.add_child(brought)
	var sum: int = pay.reduce(func(so_far: int, one: int) -> int: return so_far + one, 0)
	var total: HBoxContainer = Kit.row(12, [
		Kit.icon("coins", 32.0),
		Kit.text("%s credits" % Stock.credits(sum), &"Heading"),
		Kit.text("You have %s now" % Stock.credits(money), &"Small"),
	])
	var points: Label = Kit.text("%d points, your best yet" % report.points if report.points > best else "%d points. Your best is %d" % [report.points, best], &"Small")
	points.visible = is_won
	var why_less: Label = Kit.text("That's half. Bring it home, and you get the rest." if is_lost else "You were paid for some of it before, so that pays less.", &"Small")
	why_less.visible = sum > 0 and (is_lost or sum < report.points * Progress.CREDITS_PER_POINT)
	var opened: VBoxContainer = Kit.column(6, [])
	for line: String in news:
		opened.add_child(Kit.row(10, [Kit.icon("lock-open", 22.0), Kit.text(line)]))
	var heading: String = "Mission accomplished" if is_won else "Mission failed" if is_lost else "You got out"
	var outcome: String = report.outcome if is_lost else (report.outcome + " Back at base after %s." % Objective.clock(report.seconds)).strip_edges()
	if is_the_end and is_won:
		heading = "Red Horizon is finished"
		outcome += " Block by block, the city's lights come back on, and nobody sends a bill. Every mission stays open, in case you want to do it better."
	var sheet: PanelContainer = Kit.sheet(Kit.column(0, [
		Kit.text(heading, &"Heading"),
		Kit.text(outcome, &"", true),
		Kit.space(20.0),
		lines,
		Kit.space(14.0),
		total,
		points,
		why_less,
		Kit.space(8.0),
		opened,
		Kit.space(22.0),
		next,
	]))
	sheet.custom_minimum_size.x = 620.0
	_lay_out(Kit.row(0, [Kit.column(0, [Kit.spring(), sheet, Kit.spring()])]))
