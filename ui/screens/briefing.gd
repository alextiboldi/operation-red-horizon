class_name Briefing
extends Screen
## What the mission is about, and the choices that go with it. The level gets ready behind it in the meantime. With
## friends, only the host decides, and everyone leaves together.

signal deploy_chosen
signal loadouts_chosen
signal planner_chosen
## After the level didn't arrive.
signal retry_chosen
signal left

const WIDTH: float = 560.0

var stage: Stage
var plan: Plan
## The room, for those who play with friends.
var guest: Guest

var _deploy: Button
var _retry: Button
var _trouble: Label
var _bar: ProgressBar
var _goals: VBoxContainer
var _map: MapView
var _planner: Button
var _four: Array[SpecialistCard] = []
var _way_note: Label
var _moment_note: Label
## What the others are doing, once there's nothing to decide any more.
var _others_note: Label
var _decisions: VBoxContainer
var _may_decide: bool = true


func _ready() -> void:
	super()
	_catch_up()
	stage.prepared.connect(_on_prepared)
	stage.failed.connect(_on_failed)
	if guest:
		guest.room_changed.connect(_on_room_changed)


func _build() -> void:
	_deploy = Kit.button(_whats_next(), "play", deploy_chosen.emit)
	_deploy.disabled = true
	_deploy.custom_minimum_size.x = 172.0
	_first = _deploy
	_retry = Kit.button("Try again", "rotate-ccw", retry_chosen.emit)
	_retry.hide()
	_trouble = Kit.text("The download failed. Check your connection, then try again.", &"", true)
	_trouble.hide()
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 6.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_goals = Kit.column(6, [])
	_way_note = Kit.text("", &"Small", true)
	_moment_note = Kit.text("", &"Small", true)
	_others_note = Kit.text("", &"", true)
	var place: Region.Place = Region.place_of(plan.level)
	_decisions = Kit.column(0, [])
	var left_side: VBoxContainer = Kit.column(0, [
		Kit.text(place.title, &"Heading"),
		Kit.space(6.0),
		Kit.text(plan.story(), &"", true),
		Kit.space(12.0),
		_goals,
		_trouble,
		Kit.space(8.0),
		Kit.spring(),
		_decisions,
		_others_note,
		Kit.space(8.0),
		_bar,
		Kit.space(8.0),
		Kit.row(14, [_retry, _deploy, Kit.button("Loadouts", "backpack", loadouts_chosen.emit, &"Quiet"),
				Kit.button("Back", "undo-2", left.emit, &"Quiet") if not guest or guest.is_host() else Kit.button("Leave room", "log-out", left.emit, &"Quiet")]),
	])
	var sheet: PanelContainer = Kit.sheet(left_side)
	sheet.custom_minimum_size.x = WIDTH
	_map = MapView.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planner = Kit.button("Plan the routes", "route", planner_chosen.emit, &"Quiet")
	_planner.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_planner.disabled = true
	_planner.visible = plan.level != Region.RANGE.level
	_four.clear()
	for i: int in Specialist.ALL.size():
		_four.append(SpecialistCard.new(Specialist.ALL[i], Gear.loadout(Specialist.ALL[i]), guest.pick.bind(i) if guest else Callable()))
	var four: PanelContainer = PanelContainer.new()
	four.theme_type_variation = &"Card"
	four.visible = _planner.visible
	four.add_child(Kit.row(10, Array(_four, TYPE_OBJECT, &"Control", null)))
	var right_side: VBoxContainer = Kit.column(12, [_map, four, _planner])
	right_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lay_out(Kit.row(24, [sheet, right_side]))
	_show_decisions()
	_show_notes()


func _process(_delta: float) -> void:
	_bar.modulate.a = float(not stage.is_prepared)
	_bar.value = stage.readiness
	for i: int in _four.size() if guest else 0:
		_four[i].show_whose(guest, i)


## Either to pick from, or what the host has picked.
func _show_decisions() -> void:
	_may_decide = not guest or guest.is_host()
	var is_open: bool = not guest or guest.phase == Room.Phase.BRIEFING
	_decisions.visible = is_open and plan.level != Region.RANGE.level
	_others_note.visible = not is_open
	if not is_open:
		_others_note.text = ("This mission is over. %s picks the next one." % guest.host_name() if guest.phase == Room.Phase.OVER
				else "The others are already there. The computer plays for you until you join them.")
	for old: Node in _decisions.get_children():
		if old not in [_way_note, _moment_note]:
			old.queue_free()
		_decisions.remove_child(old)
	var ways: Array[Arrival.Kind] = Plan.WAYS_IN.keys()
	var parts: Array[Control] = []
	if _may_decide:
		parts = [
			Kit.text("Way in", &"Subheading"),
			Kit.space(6.0),
			Kit.choices(_titles(Plan.WAYS_IN.values()), _icons(Plan.WAYS_IN.values()), ways.find(plan.way_in), _pick_way),
			_way_note,
			Kit.space(12.0),
			Kit.text("Time and weather", &"Subheading"),
			Kit.space(6.0),
			Kit.choices(_titles(Plan.MOMENTS), _icons(Plan.MOMENTS), plan.moment, _pick_moment),
			Kit.space(4.0),
			Kit.choices(_titles(Plan.skies(plan.level)), _icons(Plan.skies(plan.level)), plan.sky, _pick_sky),
			_moment_note,
		]
	else:
		var picked: HBoxContainer = Kit.row(8, [])
		for option: Plan.Option in [Plan.WAYS_IN[plan.way_in], Plan.MOMENTS[plan.moment], Plan.skies(plan.level)[plan.sky]] as Array[Plan.Option]:
			picked.add_child(Kit.icon(option.icon, 22.0))
			picked.add_child(Kit.text(option.title + "   "))
		parts = [Kit.text("%s decides" % guest.host_name(), &"Subheading"), Kit.space(6.0), picked, _way_note, _moment_note]
	for part: Control in parts:
		_decisions.add_child(part)


func _on_room_changed() -> void:
	if _may_decide != guest.is_host():
		rebuild()
		_catch_up()
	elif not _may_decide or guest.phase != Room.Phase.BRIEFING:
		_show_decisions()
		_show_notes()
		_map.way_in = plan.way_in
	_show_whats_next()


func _whats_next() -> String:
	if not guest:
		return "Deploy"
	return "Join them" if guest.phase == Room.Phase.MISSION else "Ready"


## Keeps the big button up to date, for someone with friends.
func _show_whats_next() -> void:
	if not guest:
		return
	var before: String = _deploy.text
	_deploy.text = _whats_next()
	_deploy.disabled = not stage.is_prepared or guest.phase == Room.Phase.OVER or guest.phase == Room.Phase.BRIEFING and guest.standings[guest.number] == Room.Standing.READY
	if _deploy.text != before:
		_tell_where_buttons_are()


func _unhandled_input(event: InputEvent) -> void:
	# Nobody leaves their friends by accident. Browsers take one Esc for the mouse, so many people press it twice.
	if event.is_action_pressed("ui_cancel") and (not guest or guest.is_host()):
		left.emit()


## With what happened before this page opened.
func _catch_up() -> void:
	if stage.is_prepared:
		_on_prepared()
	elif stage.has_failed:
		_on_failed()


func _on_prepared() -> void:
	_deploy.disabled = false
	_show_whats_next()
	_map.stage = stage
	_map.way_in = plan.way_in
	_planner.disabled = false
	plan.apply_to(stage)
	if not guest:
		plan.hand_out_routes(stage)
	for old: Node in _goals.get_children():
		old.queue_free()
	for objective: Objective in stage.level.objectives:
		var line: HBoxContainer = Kit.row(10, [
			_picture(objective.icon()), Kit.text(objective.title), Kit.text("Optional" if objective.is_optional else "", &"Small")])
		_goals.add_child(line)


func _on_failed() -> void:
	_trouble.show()
	_retry.show()
	_deploy.hide()
	_bar.hide()
	_retry.grab_focus(true)
	_tell_where_buttons_are()


func _picture(texture: Texture2D) -> TextureRect:
	var picture: TextureRect = Kit.icon("target", 22.0)
	picture.texture = texture
	return picture


func _pick_way(index: int) -> void:
	plan.way_in = Plan.WAYS_IN.keys()[index]
	_map.way_in = plan.way_in
	_on_picked()


func _pick_moment(index: int) -> void:
	plan.moment = index
	_on_picked()


func _pick_sky(index: int) -> void:
	plan.sky = index
	_on_picked()


func _on_picked() -> void:
	_show_notes()
	if guest:
		guest.propose()


func _show_notes() -> void:
	_way_note.text = Plan.WAYS_IN[plan.way_in].note
	_moment_note.text = Plan.MOMENTS[plan.moment].note + " " + Plan.skies(plan.level)[plan.sky].note
	if stage.is_prepared:
		plan.apply_to(stage)


func _titles(options: Array) -> Array[String]:
	return Array(options.map(func(option: Plan.Option) -> String: return option.title), TYPE_STRING, &"", null)


func _icons(options: Array) -> Array[String]:
	return Array(options.map(func(option: Plan.Option) -> String: return option.icon), TYPE_STRING, &"", null)
