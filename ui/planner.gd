class_name Planner
extends HBoxContainer
## The map as something to work on: who goes where, how fast, how they stand there, what they watch, and when they shoot.
## Every change goes straight to whoever it's about.
##
## During a mission the game holds the mouse, so the cursor is one of its own. In the briefing it's the usual one.

## Somebody has something else to do now.
signal changed

enum Grip { NOTHING, PLACE, ARROW }

## What it makes of the mouse comes back to it once more, with this number on it.
const OWN_DEVICE: int = 77
## Something this close to the cursor is what the player means.
const NEAR_PX: float = 13.0
## A mouse that moves less than this with its button down only clicks.
const DRAGS_PX: float = 7.0
const PANEL_PX: float = 224.0
## Higher than anything stands.
const HIGH_M: float = 100.0
## A touchpad turns the wheel many times in one go.
const WHEEL_SECONDS: float = 0.2
## Whoever points at a table means the place next to it.
const SNAPS_M: float = 1.6
const PERSON: Texture2D = preload("res://ui/icons/user.svg")
const SPEEDS: Dictionary[Step.Speed, String] = {Step.Speed.SNEAK: "Sneak", Step.Speed.CAREFUL: "Careful", Step.Speed.RUN: "Run"}
const FIRES: Dictionary[Squad.Fire, String] = {Squad.Fire.HOLD: "Hold fire", Squad.Fire.RETURN: "Return fire", Squad.Fire.OPEN: "Open fire"}

var stage: Stage
## Whom the player steers, or will.
var own: Operator
## The player, during a mission.
var player: PlayerController
## The room, for those who play with friends. What it says is what counts, and time goes on.
var link: Guest
var map: MapView = MapView.new()
## Whose plan it's about, or null.
var whom: SquadMate
## Which of their steps is picked, or null, and how many come before it, or -1.
var picked: Step
var number: int:
	get:
		return whom.steps().find(picked) if whom and picked else -1
## Where the mouse is, on the screen.
var cursor: Vector2
## Nobody could stand below it.
var is_blocked: bool = false
var pointer: TextureRect = Kit.icon("mouse-pointer-2", 26.0)

var people: Array[Button] = []
var stances: Array[Button] = []
var speeds: Array[Button] = []
var fires: Array[Button] = []
var waits: Button
var lays: Button
var remove: Button
## For their drone: the next click says where, and back home.
var sends: Button
var calls_home: Button
## What there is to see to at the picked step.
var job: Label = Kit.text("", &"Small", true)

## How the next step begins.
var _next: Step = Step.new(Vector3.ZERO, Operator.Stance.STAND, Vector3.FORWARD)
var _others: Array[SquadMate] = []
var _title: Label = Kit.text("", &"Subheading")
var _words: Array[Label] = []
## Why something is red.
var _trouble: Label = Kit.text("", &"Small", true)
## Where somebody could stand below the cursor, or INF, and the point on the map that this is about.
var _place: Vector3 = Vector3.INF
var _place_for: Vector2 = Vector2.INF
## What the cursor is on, if somebody could see to it.
var _thing: Usable
## The next click is about the drone, and the point in the air that it would watch from, or INF.
var _is_sending: bool = false
var _spot: Vector3 = Vector3.INF
var _grip: Grip = Grip.NOTHING
var _pressed_at: Vector2
var _is_dragging: bool = false
var _wheel_left: float = 0.0


func _init() -> void:
	# Alone, the world stands still while the player plans.
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	add_theme_constant_override(&"separation", 10)
	map.stage = stage
	map.own = own
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(map)
	map.mouse_filter = Control.MOUSE_FILTER_STOP
	map.mouse_default_cursor_shape = Control.CURSOR_CROSS
	map.gui_input.connect(_on_map_input)
	_others = stage.squad.others_than(own)
	_others.append(stage.squad.mind_of(own))
	add_child(_panel())
	pointer.top_level = true
	pointer.visible = player != null
	add_child(pointer)
	if player:
		player.map_turned.connect(_on_turned)
		_on_turned()
	else:
		_show()


func _on_turned() -> void:
	visible = player.is_reading_map
	# The first time, the map only gets its size once it's shown.
	(func() -> void: cursor = map.get_global_rect().get_center()).call_deferred()
	_grip = Grip.NOTHING
	_place_for = Vector2.INF
	_show()


## A column of buttons, each of which stays the same one, or the cursor would have to move before it can click it again.
func _panel() -> Control:
	var names: GridContainer = GridContainer.new()
	names.columns = 2
	for i: int in _others.size():
		var one: Button = _button(_others[i].operator.call_sign, "", func() -> void: _pick(_others[i]))
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		people.append(one)
		names.add_child(one)
	var rows: VBoxContainer = Kit.column(5, [names, Kit.space(4.0), _title])
	_add_choices(rows, "Stance", ["person", "person-sitting", "person-lying"], stances, func(i: int) -> void: _put(&"stance", i))
	_add_choices(rows, "Pace", ["turtle", "footprints", "rabbit"], speeds, func(i: int) -> void: _put(&"speed", i))
	_add_choices(rows, "Once there", ["hand", "shield", "flame"], fires, func(i: int) -> void: _put(&"fire", i))
	rows.add_child(Kit.space(4.0))
	waits = _button("Wait for go", "hourglass", func() -> void: _put(&"waits", not _step().waits))
	lays = _button("Lay a charge", "bomb", func() -> void: _put(&"lays", not _step().lays))
	remove = _button("Remove step", "x", _remove)
	rows.add_child(waits)
	rows.add_child(lays)
	rows.add_child(remove)
	var both: Array[Button] = []
	_add_choices(rows, "Drone", ["drone", "undo-2"], both, func(i: int) -> void: _on_drone_button(i))
	sends = both[0]
	calls_home = both[1]
	rows.add_child(job)
	_trouble.add_theme_color_override(&"font_color", Hud.WARNING)
	rows.add_child(_trouble)
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.add_child(rows)
	# However much there is to say, the map stays as large as it is, or it would move below the cursor.
	var holder: Control = Control.new()
	holder.custom_minimum_size.x = PANEL_PX
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(panel)
	return holder


func _add_choices(rows: VBoxContainer, title: String, icons: Array[String], into: Array[Button], picked: Callable) -> void:
	var word: Label = Kit.text("", &"Small")
	_words.append(word)
	rows.add_child(Kit.row(0, [Kit.text(title, &"Small"), Kit.spring(), word]))
	var line: HBoxContainer = Kit.row(4, [])
	for i: int in icons.size():
		var one: Button = _button("", icons[i], picked.bind(i))
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		one.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		into.append(one)
		line.add_child(one)
	rows.add_child(line)


func _button(words: String, icon: String, pressed: Callable) -> Button:
	var one: Button = Kit.button(words, icon, pressed, &"Choice")
	one.toggle_mode = true
	# Or the space bar would press it in the middle of a mission.
	one.focus_mode = Control.FOCUS_NONE if player else Control.FOCUS_ALL
	return one


## Everything on the panel, the way it is now.
func _show() -> void:
	var step: Step = _step()
	map.whom = whom
	map.number = number
	for i: int in people.size():
		var key: String = Settings.key_name(PlayerController.PICKS[i]) + "  " if i < PlayerController.PICKS.size() else ""
		people[i].text = key + (_others[i].operator.call_sign if _others[i].operator != own else "You")
		people[i].set_pressed_no_signal(_others[i] == whom)
		people[i].disabled = _others[i].operator.health.state == HealthComponent.State.DEAD
		people[i].icon = PERSON if _is_a_friend(_others[i]) else null
	if not whom:
		_title.text = "Pick somebody"
	elif step:
		_title.text = "Step %d of %d" % [number + 1, whom.steps().size()]
	else:
		_title.text = "Next step" if whom.steps().size() < Step.MOST else "No more steps"
	var shown: Step = step if step else _next
	for group: Array in [[stances, shown.stance], [speeds, shown.speed], [fires, shown.fire]]:
		for i: int in (group[0] as Array).size():
			(group[0][i] as Button).set_pressed_no_signal(i == group[1])
			(group[0][i] as Button).disabled = whom == null
	_words[0].text = Hud.STANCES[shown.stance]
	_words[1].text = SPEEDS[shown.speed]
	_words[2].text = FIRES[shown.fire]
	# Whoever is there already doesn't have to wait for anything, and before the mission everybody has to. People do as they like.
	waits.disabled = step == null or step == whom.post and whom.is_in_place() or not stage.arrival and number == 0 or whom.operator == own or _is_a_friend(whom)
	waits.set_pressed_no_signal(step != null and step.waits)
	# So many as they carry, counting those that are planned.
	lays.disabled = step == null or not step.lays and whom.operator.charges <= whom.steps().filter(func(one: Step) -> bool: return one.lays).size()
	lays.set_pressed_no_signal(step != null and step.lays)
	# With nothing to see to, it says how to go on.
	job.text = "" if not whom else "Click where to go." if not whom.steps() else "" if not step else step.task.title() if step.task and step.task.enabled else "" if step.is_aimed else "Drag the arrow to what to watch."
	job.visible = job.text != ""
	var drone: Drone = whom.operator.drone if whom else null
	var is_theirs: bool = drone != null and drone.is_along and stage.arrival != null and not _is_a_friend(whom)
	sends.disabled = not is_theirs or whom.operator.health.state != HealthComponent.State.UP
	_is_sending = _is_sending and not sends.disabled
	sends.set_pressed_no_signal(_is_sending)
	calls_home.disabled = not is_theirs or drone.watches == Vector3.INF and not drone.is_in_the_air()
	calls_home.set_pressed_no_signal(false)
	_words[3].text = "" if not drone else "Shot down" if drone.state == Drone.State.LOST else "None" if not drone.is_along else Hud.battery_of(drone) + ("  +%d" % drone.spares if drone.spares else "")
	remove.disabled = step == null
	remove.set_pressed_no_signal(false)


## The picked one, unless it's done by now.
func _step() -> Step:
	return picked if number >= 0 else null


func _is_a_friend(mind: SquadMate) -> bool:
	return link != null and mind.operator != own and link.has_person(stage.squad.minds.find(mind))


# What the player does.

func _input(event: InputEvent) -> void:
	if event.device == OWN_DEVICE or player and not (get_parent() as CanvasLayer).visible:
		return
	if not player:
		if _picked_by(event) >= 0:
			_pick(_others[_picked_by(event)])
		return
	if event.is_action_pressed(&"map"):
		player.is_reading_map = not player.is_reading_map
		return
	if not visible:
		return
	if event is InputEventMouse:
		_move_the_cursor(event)
	elif event.is_action_pressed(&"go"):
		player.go(whom)
		_show()
	elif _picked_by(event) >= 0:
		_pick(_others[_picked_by(event)])
	else:
		return
	get_viewport().set_input_as_handled()


## The mouse belongs to the game, and only says how far it goes. For buttons it has to be somewhere.
func _move_the_cursor(event: InputEventMouse) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion:
		cursor = (cursor + motion.relative).clamp(Vector2.ZERO, get_viewport_rect().size - Vector2.ONE)
	var own_event: InputEventMouse = event.duplicate()
	own_event.device = OWN_DEVICE
	own_event.position = cursor
	own_event.global_position = cursor
	# A browser may have told the game that the mouse is elsewhere.
	get_viewport().notification(NOTIFICATION_VP_MOUSE_ENTER)
	get_viewport().push_input(own_event, true)


## Whose number was just pressed, or -1.
func _picked_by(event: InputEvent) -> int:
	return PlayerController.PICKS.find_custom(func(action: StringName) -> bool: return event.is_action_pressed(action))


func _on_map_input(event: InputEvent) -> void:
	var mouse: InputEventMouse = event as InputEventMouse
	if not mouse:
		return
	map.hover = mouse.position
	var button: InputEventMouseButton = event as InputEventMouseButton
	if not button:
		_drag()
	elif button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		_press()
	elif button.button_index == MOUSE_BUTTON_LEFT:
		# Once more, because somebody else may have changed it in the meantime.
		_drag()
		if _is_dragging and _step():
			_send(whom.steps())
		_grip = Grip.NOTHING
	elif button.button_index == MOUSE_BUTTON_RIGHT and button.pressed and _take_hold() == Grip.PLACE:
		_remove()
	elif button.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP] and _wheel_left <= 0.0:
		_wheel_left = WHEEL_SECONDS
		if button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			map.go_down(map.hover)
		else:
			map.go_up()
		_place_for = Vector2.INF


## Whatever is below the cursor, or a new step if that's nothing. Whoever gets picked with this click stays where they are.
func _press() -> void:
	var before: SquadMate = whom
	_pressed_at = map.hover
	_is_dragging = false
	if _is_sending:
		_look_below()
		if is_blocked:
			Beeper.play(self, &"ui_back")
		else:
			_send_drone(_spot)
		return
	_grip = _take_hold()
	if _grip != Grip.NOTHING or not whom or whom != before:
		return
	_look_below()
	var steps: Array[Step] = whom.steps()
	if is_blocked or steps.size() >= Step.MOST:
		Beeper.play(self, &"ui_back")
		return
	var from: Vector3 = steps[-1].at if steps else map.start_of(whom)
	var step: Step = Step.new(_place, _next.stance, _place - from if from.distance_to(_place) > 0.5 else Vector3.FORWARD.rotated(Vector3.UP, whom.operator.facing()))
	step.speed = _next.speed
	step.fire = _next.fire
	picked = step
	_send(steps + ([step] as Array[Step]))
	Beeper.play(self, &"order", -8.0)
	_grip = Grip.ARROW


## Picks what's closest to the cursor, if anything is close: a step, the end of an arrow, or somebody themselves.
func _take_hold() -> Grip:
	var closest: float = NEAR_PX
	var found: Grip = Grip.NOTHING
	var who: SquadMate = null
	var which: int = -1
	for mind: SquadMate in _others:
		if mind.operator.health.state == HealthComponent.State.DEAD:
			continue
		var steps: Array[Step] = mind.steps()
		for i: int in steps.size():
			if not map.is_shown(steps[i].at):
				continue
			for grip: Grip in ([Grip.PLACE, Grip.ARROW] if mind == whom else [Grip.PLACE]) as Array[Grip]:
				var away: float = map.hover.distance_to((map.to_map(steps[i].at) if grip == Grip.PLACE else map.end_of(steps[i])))
				if away < closest:
					closest = away
					found = grip
					who = mind
					which = i
		# Somebody who stands in their place is harder to hit than that place.
		var away_from_them: float = map.hover.distance_to(map.to_map(mind.operator.global_position)) + 3.0
		if stage.arrival and away_from_them < closest and map.is_shown(mind.operator.global_position):
			closest = away_from_them
			found = Grip.NOTHING
			who = mind
			which = -1
	if who and (who != whom or which != number):
		whom = who
		picked = who.steps()[which] if which >= 0 else null
		_begin_like(_step())
		_show()
	return found


func _drag() -> void:
	if _grip == Grip.NOTHING or not _step() or not _is_dragging and map.hover.distance_to(_pressed_at) < DRAGS_PX:
		return
	_is_dragging = true
	_look_below()
	var step: Step = _step()
	if _grip == Grip.ARROW:
		var at: Vector3 = map.to_ground(map.hover)
		step.looks_at = Vector3(at.x, (step.at.y if is_blocked else _place.y) + Step.EYE_M, at.z)
		step.is_aimed = true
	elif not is_blocked:
		var way: Vector3 = step.looks_at - step.at
		step.at = _place
		if not step.is_aimed:
			step.point(way)
	_show()


func _on_drone_button(which: int) -> void:
	_is_sending = which == 0 and not _is_sending
	_place_for = Vector2.INF
	if which == 1:
		_send_drone(Vector3.INF)
	_show()


## To this point in the air, or home for INF.
func _send_drone(to: Vector3) -> void:
	var drone: Drone = whom.operator.drone
	_is_sending = false
	_place_for = Vector2.INF
	if player and drone == player.drone:
		player.let_go_of_drone()
	if link:
		link.watch(whom, to)
	elif to == Vector3.INF:
		drone.come_home()
	else:
		drone.watch(to)
	Beeper.play(self, &"order" if to != Vector3.INF else &"ui_back", -8.0)
	_show()


func _pick(mind: SquadMate) -> void:
	_is_sending = false
	whom = null if mind == whom else mind
	picked = null
	if whom:
		_begin_like(whom.steps()[-1] if whom.steps() else null)
	_show()


func _begin_like(step: Step) -> void:
	if step:
		_next.stance = step.stance
		_next.speed = step.speed
		_next.fire = step.fire


## Changes the picked step, and what the next one begins with.
func _put(what: StringName, value: Variant) -> void:
	if what not in [&"waits", &"lays"]:
		_next.set(what, value)
	if _step():
		_step().set(what, value)
		_send(whom.steps())
	_show()


func _remove() -> void:
	var steps: Array[Step] = whom.steps()
	steps.erase(picked)
	picked = null
	_send(steps)
	Beeper.play(self, &"ui_back")


func remove_all() -> void:
	for mind: SquadMate in _others:
		mind.carry_out([] as Array[Step])
		if link:
			link.plan_for(mind)
	picked = null
	changed.emit()
	_show()


func _send(steps: Array[Step]) -> void:
	if not stage.arrival and steps:
		steps[0].waits = true
	whom.carry_out(steps)
	if link:
		link.plan_for(whom)
	changed.emit()
	_show()


# What it looks like.

func _process(delta: float) -> void:
	_wheel_left -= delta
	if not is_visible_in_tree():
		return
	if link:
		_show()
	pointer.position = cursor
	_look_below()
	map.spot = _place
	map.offer = _thing.title() if _thing and whom else "Watch this from above" if _is_sending and not is_blocked else "Jammed" if _is_sending and Jammer.covers(map.to_ground(map.hover)) else ""
	map.sees_from = _spot if _is_sending else Vector3.INF
	_trouble.text = map.trouble_with(_step()) if _step() else ""
	_trouble.visible = _trouble.text != ""
	pointer.modulate = Hud.WARNING if is_blocked and whom and map.get_global_rect().has_point(cursor) else Color.WHITE


## Something that's marked right there, where nobody might be able to stand.
func _find_thing() -> Usable:
	var closest: float = NEAR_PX
	var found: Usable = null
	for thing: Usable in get_tree().get_nodes_in_group("usables"):
		if not thing.tag or not thing.enabled or not stage.is_ancestor_of(thing) or not map.is_shown(thing.global_position) or not _is_known(thing.tag):
			continue
		var away: float = map.hover.distance_to(map.to_map(thing.tag.global_position))
		if away < closest:
			closest = away
			found = thing
	return found


func _is_known(tag: Taggable) -> bool:
	return tag.is_tagged or stage.level.objectives.any(func(one: Objective) -> bool:
			return one.state == Objective.State.OPEN and one.place() != Vector3.INF and one.is_about(tag))


## Asks what's below the cursor, once for every place it gets to.
func _look_below() -> void:
	if map.hover == _place_for:
		return
	_place_for = map.hover
	_thing = null if _is_sending else _find_thing()
	if _thing:
		_place = _thing.place_for(whom.steps()[-1].at if whom and whom.steps() else map.start_of(whom if whom else _others[0]), stage.squad.minds[0].path)
		is_blocked = _place == Vector3.INF
		return
	var high: Vector3 = map.to_ground(map.hover) + Vector3.UP * (map.floor_.top_m if map.floor_ and not _is_sending else HIGH_M)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(high, high + Vector3.DOWN * HIGH_M * 2.0, Pathfinder.WORLD)
	var ground: Vector3 = stage.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)
	if _is_sending:
		_spot = whom.operator.drone.spot_above(ground) if ground != Vector3.INF else Vector3.INF
		is_blocked = _spot == Vector3.INF
		_place = Vector3.INF if is_blocked else ground
		return
	_place = stage.squad.minds[0].path.nearest_to(ground) if ground != Vector3.INF else Vector3.INF
	is_blocked = not _place.distance_to(ground) < SNAPS_M
	if is_blocked:
		_place = Vector3.INF
