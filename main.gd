extends Node
## Leads through the game: title, region, briefing, mission, debriefing, and round again. Alone, or in a room with friends.
##
## A browser hands over the mouse and sound only after a click, and takes the mouse back on Esc without telling the
## game. So the mouse decides: a mission runs only while the game holds the mouse. With friends it goes on without the
## player, and the computer plays for them until they're back.

enum State { MENU, PLAYING, PAUSED, OVER }

const PLAYER: PackedScene = preload("res://player/player.tscn")
const HUD: PackedScene = preload("res://ui/hud.tscn")
const STRESS_TEST: String = "res://world/stress/stress_test.tscn"
## Chrome refuses to hand the mouse back for 1.25 s after Esc, so one click keeps asking.
const ASK_FOR_SECONDS: float = 4.0
const ASK_EVERY_SECONDS: float = 0.25
## Someone who hasn't touched anything for so long has gone to get coffee, and the computer takes over. Only where others
## would have to wait for them.
const IDLE_SECONDS: float = 60.0
## How long the field stays in view after the end, before the debriefing.
const LINGER_SECONDS: float = 3.5
const FADES_PER_SECOND: float = 1.6
const STRIP_TAKES: float = 4.0

var state: State = State.MENU
var plan: Plan = Plan.new()
var stage: Stage
var player: PlayerController
var hud: Hud
## The room, for someone who plays with friends. It has a stage of its own.
var guest: Guest

var _screen: Screen
## Only while this is above 0 does anyone want the mouse.
var _asking_left: float = 0.0
var _until_next_ask: float = 0.0
var _idle_seconds: float = 0.0
## The last mission with friends in which the player was at the controls: the room's code and its run.
var _played: String = ""
var _on_visibility_changed: JavaScriptObject
var _pace: Pace = Pace.new(Settings)
## What the player reads at the bottom of the screen, unless there's trouble with the room.
var _advice: String = ""
## The weapon that the player last looked at in the gunsmith of the firing range.
var _tried: StringName = &""

@onready var _score: Score = $Score
@onready var _cover: TextureRect = %Cover
@onready var _shade: ColorRect = %Shade
@onready var _pages: Control = %Pages
@onready var _strip: RoomStrip = %RoomStrip
@onready var _hint: Label = %Hint


func _ready() -> void:
	_set_stage()
	_show_title()
	if OS.has_feature("web"):
		# A page in the background gets no frames, but its sounds would go on.
		_on_visibility_changed = JavaScriptBridge.create_callback(func(_arguments: Array) -> void:
			_hush(bool(JavaScriptBridge.eval("document.hidden"))))
		JavaScriptBridge.get_interface("document").set("onvisibilitychange", _on_visibility_changed)
	print("ready")


func _hush(is_hidden: bool) -> void:
	_hold_time()
	if is_hidden:
		get_tree().paused = true
	_score.hold(is_hidden)
	print("hidden" if is_hidden else "visible")


## Alone, the world waits during a pause, and while the player plans on the map.
func _hold_time() -> void:
	get_tree().paused = not guest and (state == State.PAUSED or player != null and player.is_reading_map)


func _process(delta: float) -> void:
	var has_mouse: bool = _has_mouse()
	_idle_seconds += delta
	if guest and player and state == State.PLAYING and _idle_seconds > IDLE_SECONDS:
		_hold_mouse(false)
	if state == State.PLAYING and not has_mouse:
		_pause()
	elif state in [State.MENU, State.PAUSED] and has_mouse:
		if _asking_left > 0.0:
			_play()
		else:
			# It comes after the player has gone somewhere else.
			_hold_mouse(false)
	elif _asking_left > 0.0:
		_keep_asking(delta)
	if state == State.PLAYING and stage.is_prepared:
		_pace.count()
	# Whoever waits in a briefing for the others isn't in the mission yet.
	_score.garrison = stage.level.garrison if state == State.PAUSED or state == State.PLAYING and not is_instance_valid(_screen) else null
	_score.is_hushed = state == State.PAUSED
	_cover.modulate.a = move_toward(_cover.modulate.a, 0.0 if stage.is_prepared and state != State.OVER else 1.0,
			FADES_PER_SECOND * delta * (0.3 if state == State.OVER else 1.0))
	_cover.visible = _cover.modulate.a > 0.0
	var trouble: String = _trouble_with_the_room()
	_hint.text = trouble if trouble else _advice
	_strip.visible = guest != null and guest.number >= 0 and is_instance_valid(_screen)
	# Most of it fits into the margin that pages have anyway.
	_pages.offset_top = STRIP_TAKES if _strip.visible else 0.0


## Browsers swallow the Esc that frees the mouse. Everywhere else, it arrives here.
func _input(event: InputEvent) -> void:
	_idle_seconds = 0.0
	if state != State.PLAYING:
		return
	if event.is_action_pressed("ui_cancel"):
		_hold_mouse(false)
	elif guest:
		return
	elif event.is_action_pressed("ui_accept") and not player:
		stage.arrival.skip()
	elif OS.is_debug_build() and stage.mission and event is InputEventKey and event.is_pressed():
		_end_early((event as InputEventKey).physical_keycode)


## For `uv run tools/web.py check`, which can't play well enough to get to an end. Players' builds don't have it.
func _end_early(key: Key) -> void:
	var everyone: Array[Operator] = stage.squad.everyone()
	if key == KEY_F9 and stage.mission.is_goal_reached():
		# Pressed twice: without waiting for the helicopter.
		stage.level.extraction.is_done = true
	elif key == KEY_F9:
		for objective: Objective in stage.level.objectives:
			if not objective.is_optional:
				objective.win("Done with a test key.")
		for one: Operator in everyone:
			one.global_position = stage.level.extraction.global_position
	elif key == KEY_F10:
		for one: Operator in everyone:
			one.health.take_damage(INF)


# The screens.

func _show_title() -> void:
	var title: Title = Title.new()
	title.play_chosen.connect(_show_region)
	title.together_chosen.connect(_show_together)
	title.settings_chosen.connect(_show_settings.bind(_show_title))
	title.credits_chosen.connect(_show_credits)
	title.stress_test_chosen.connect(_start_stress_test)
	_show(title)


func _show_credits() -> void:
	var credits: Credits = Credits.new()
	credits.left.connect(_show_title)
	_show(credits, true)


func _start_stress_test() -> void:
	# It may still be busy building, and couldn't finish outside the tree.
	stage.free()
	get_tree().change_scene_to_file(STRESS_TEST)


## `code` is that of the room they were in, if any.
func _show_together(trouble: String = "", code: String = "") -> void:
	var together: Together = Together.new()
	together.trouble = trouble
	together.code = code
	together.guest = guest
	together.start_chosen.connect(_call.bind("/new"))
	together.join_chosen.connect(func(typed: String) -> void: _call("/join/" + typed, typed))
	together.left.connect(_leave_room if guest else _show_title)
	_show(together, true)


func _show_region() -> void:
	var region: RegionScreen = RegionScreen.new()
	region.picked = plan.level
	region.is_shared = guest != null
	region.is_mission_on = guest != null and guest.phase == Room.Phase.MISSION
	region.level_chosen.connect(_go_to)
	region.loadouts_chosen.connect(_show_loadouts.bind(_show_region))
	region.left.connect(_show_title if not guest else (_show_pause if state == State.PAUSED else _show_briefing))
	region.room_left.connect(_leave_room)
	_show(region, true)


func _go_to(level: StringName) -> void:
	plan.level = level
	plan.is_blinded = &"alpine" in Progress.best
	if guest:
		guest.propose()
		if guest.phase != Room.Phase.BRIEFING or stage.level_name != level:
			# The room says when.
			return
	elif stage.level_name != level:
		_set_stage()
	_show_briefing()


func _show_briefing() -> void:
	var briefing: Briefing = Briefing.new()
	briefing.stage = stage
	briefing.plan = plan
	briefing.guest = guest
	briefing.deploy_chosen.connect(_ask_for_mouse)
	briefing.loadouts_chosen.connect(_show_loadouts.bind(_show_briefing))
	briefing.planner_chosen.connect(_show_planner)
	briefing.retry_chosen.connect(guest.try_again if guest else _start_over)
	briefing.left.connect(func() -> void:
		if guest and not guest.is_host():
			_leave_room()
		else:
			_show_region())
	_show(briefing)


func _show_planner() -> void:
	var page: PlanScreen = PlanScreen.new()
	page.stage = stage
	page.plan = plan
	page.guest = guest
	page.planner.changed.connect(print.bind("planned"))
	page.left.connect(_show_briefing)
	_show(page, true)


func _show_loadouts(back: Callable) -> void:
	var page: LoadoutScreen = LoadoutScreen.new()
	page.gunsmith_chosen.connect(func(whose: int, kind: StringName) -> void: _show_gunsmith(whose, kind, _show_loadouts.bind(back)))
	page.left.connect(func() -> void:
		if guest:
			guest.say_ready(false)
		back.call())
	_show(page, true)


## On the firing range, `whose` is -1, and everything can be tried out there that the squad owns.
func _show_gunsmith(whose: int, kind: StringName, back: Callable) -> void:
	var gunsmith: GunsmithScreen = GunsmithScreen.new()
	gunsmith.whose = whose
	gunsmith.kind = kind
	gunsmith.offers_range = whose >= 0 and plan.level != Region.RANGE.level and not guest
	gunsmith.range_chosen.connect(_go_to.bind(Region.RANGE.level))
	gunsmith.left.connect(func() -> void:
		if player and whose < 0:
			_tried = gunsmith.main
			player.operator.carry(gunsmith.tries())
		back.call())
	_show(gunsmith, true)


func _show_settings(back: Callable) -> void:
	var settings: SettingsScreen = SettingsScreen.new()
	settings.left.connect(back)
	_show(settings, true)


func _show_pause() -> void:
	var pause: Pause = Pause.new()
	pause.offers_gunsmith = stage.level.is_training
	pause.offers_helicopter = stage.mission != null and not stage.mission.extraction.is_open
	pause.is_shared = guest != null
	pause.is_host = guest != null and guest.is_host()
	pause.resumed.connect(_ask_for_mouse)
	pause.helicopter_called.connect(func() -> void:
		if guest:
			guest.call_helicopter()
		else:
			stage.mission.extraction.open()
		_ask_for_mouse())
	pause.map_chosen.connect(_show_region)
	pause.gunsmith_chosen.connect(func() -> void: _show_gunsmith(-1, _tried if _tried else StringName(Gear.loadout().main[0]), _show_pause))
	pause.restart_chosen.connect(_start_over)
	pause.settings_chosen.connect(_show_settings.bind(_show_pause))
	pause.left.connect(_leave_room if guest else _leave)
	_show(pause, true)


## Counts right away, and gets ready to be shown.
func _debrief(report: Mission.Report) -> Debrief:
	var debrief: Debrief = Debrief.new()
	debrief.report = report
	debrief.guest = guest
	debrief.best = Progress.best.get(plan.level, 0)
	debrief.is_the_end = plan.level == Region.PLACES[-1].level
	debrief.pay = Progress.earn(plan.level, report)
	debrief.money = Progress.money
	if report.state == Mission.State.WON:
		debrief.news = Region.news_from(plan.level, Progress.best)
		Progress.record(plan.level, debrief.report.points)
	debrief.again_chosen.connect(_start_over)
	debrief.left.connect(_show_region if guest else _leave)
	debrief.room_left.connect(_leave_room)
	return debrief


func _show(screen: Screen, is_dark: bool = false) -> void:
	_close()
	_asking_left = 0.0
	_screen = screen
	_pages.add_child(screen)
	_shade.show()
	(_shade.material as ShaderMaterial).set_shader_parameter("whole", float(is_dark))


func _close() -> void:
	_advice = ""
	_shade.hide()
	if is_instance_valid(_screen):
		_screen.queue_free()
		_screen = null


# The mission.

## A fresh one, in place of whatever there was.
func _set_stage() -> void:
	get_tree().paused = false
	state = State.MENU
	_mind_the_page(false)
	_cover.modulate.a = 1.0
	_clear_player()
	if stage:
		stage.queue_free()
	stage = Stage.new()
	# Menus go on while the game is paused, but the world doesn't.
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	stage.deployed.connect(_on_deployed)
	stage.prepared.connect(func() -> void: print("prepared ", stage.level_name))
	add_child(stage)
	stage.prepare(plan.level)
	stage.set_moment(Plan.MOMENTS[plan.moment].values.x, 0.0, 0.0)


func _start_over() -> void:
	if guest:
		guest.propose()
		return
	_set_stage()
	_show_briefing()


func _leave() -> void:
	_set_stage()
	_show_region()


func _play() -> void:
	_asking_left = 0.0
	if guest:
		guest.is_in_menu = false
		if guest.phase == Room.Phase.BRIEFING:
			# The page stays until everyone leaves.
			state = State.PLAYING
			guest.say_ready(true)
			return
	if _screen is Briefing:
		_pace.try_better()
		if not stage.level.is_training:
			stage.add_child(PlaceTitle.new(Region.place_of(plan.level).title, plan.moment_and_sky()))
	_close()
	if state == State.MENU:
		Beeper.play(self, &"ui_deploy")
	if state == State.MENU and not guest:
		_tried = &""
		var four: Array[Loadout] = Gear.four()
		for i: int in stage.squad.minds.size():
			stage.squad.minds[i].operator.carry(four[i])
		stage.deploy(plan.way_in if plan.way_in in stage.level.entries else stage.level.entries.keys()[0])
	_mind_the_page(true)
	if not player and not guest:
		_advice = "Space to skip"
	if hud:
		hud.show()
	state = State.PLAYING
	_hold_time()
	print("playing")


func _pause() -> void:
	if guest:
		guest.is_in_menu = true
		if guest.phase == Room.Phase.BRIEFING:
			# Not ready after all.
			state = State.MENU
			guest.say_ready(false)
			return
		if player:
			_clear_player()
			stage.overview.make_current()
	else:
		if hud:
			hud.hide()
	state = State.PAUSED
	_hold_time()
	_show_pause()
	print("paused")


func _on_deployed() -> void:
	if OS.is_debug_build():
		var guards_view: DebugView = DebugView.new()
		guards_view.hide()
		stage.add_child(guards_view)
	_advice = ""
	_take_controls(stage.squad.leader, stage.squad.leader.facing())
	if stage.mission:
		stage.mission.ended.connect(func(_is_won: bool) -> void: _on_ended(stage.mission.report()))


## From here on the player steers this one, looking that way.
func _take_controls(one: Operator, yaw: float) -> void:
	_clear_player()
	player = PLAYER.instantiate()
	player.operator = one
	player.squad = stage.squad
	player.mortar = stage.mortar
	player.link = guest
	stage.add_child(player)
	player.stepped_over.connect(_step_over)
	player.look(yaw, 0.0)
	player.rig.camera.make_current()
	hud = HUD.instantiate()
	hud.player = player
	hud.stage = stage
	stage.add_child(hud)
	hud.planner.changed.connect(print.bind("planned"))
	# Not before everyone has heard of the key. Whoever stands still hears nothing.
	player.map_turned.connect(_hold_time, CONNECT_DEFERRED)
	_idle_seconds = 0.0
	if guest:
		_played = _this_mission()
	print("deployed")


## The player goes on as this one, and the computer keeps the one they had.
func _step_over(to: SquadMate) -> void:
	stage.squad.step_over(stage.squad.mind_of(player.operator), to)
	_take_controls(to.operator, to.operator.facing())


func _on_ended(report: Mission.Report) -> void:
	state = State.OVER
	_mind_the_page(false)
	Beeper.play(self, &"objective_failed" if report.state == Mission.State.LOST else &"objective_done")
	var ended: Stage = stage
	var debrief: Debrief = _debrief(report)
	await get_tree().create_timer(LINGER_SECONDS).timeout
	if stage != ended:
		debrief.free()
		return
	_hold_mouse(false)
	_clear_player()
	stage.overview.make_current()
	state = State.MENU
	_show(debrief)
	print("ended")


## Closing the page in the middle of a mission would throw it away, so then the browser asks first.
func _mind_the_page(is_busy: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.onbeforeunload = %s" % ("event => event.preventDefault()" if is_busy else "null"))


func _clear_player() -> void:
	if player:
		player.queue_free()
		hud.queue_free()
	player = null
	hud = null


# The room.

func _call(path: String, code: String = "") -> void:
	guest = Guest.new()
	guest.process_mode = Node.PROCESS_MODE_PAUSABLE
	guest.plan = plan
	guest.is_in_menu = true
	guest.room_changed.connect(_on_room_changed)
	guest.stage_changed.connect(_on_stage_changed)
	guest.took_over.connect(func(one: Operator, yaw: float) -> void:
		# Someone who gets put back doesn't need another pair of eyes.
		if state == State.PLAYING and not (player and player.operator == one):
			_take_controls(one, yaw))
	guest.ended.connect(func(report: Mission.Report) -> void:
		# Whoever came later or never joined in reads in the briefing that it's over. So does whoever comes back after this.
		if _played == _this_mission():
			_played = ""
			_on_ended(report))
	guest.lost.connect(_on_lost.bind(code))
	add_child(guest)
	_show_together("", code)
	var line: Line = _dial(path)
	if line:
		guest.join(line)
	else:
		_on_lost(0, code)


func _on_room_changed() -> void:
	_strip.guest = guest
	_strip.show_room()
	if guest.host < 0:
		return
	var is_mission_on: bool = guest.phase == Room.Phase.MISSION
	if _screen is Together and guest.phase == Room.Phase.CHOOSING:
		if guest.is_host():
			_show_region()
		else:
			_show_together()
	elif _screen is Briefing and is_mission_on and state == State.PLAYING:
		_play()
	elif _screen is Briefing and guest.phase == Room.Phase.OVER and guest.is_host() and state != State.OVER:
		# Nobody else picks the next one.
		_show_region()
	elif _screen is RegionScreen and (_screen as RegionScreen).is_mission_on != is_mission_on and state != State.OVER:
		# The others have set out in the meantime, or they're done.
		if is_mission_on:
			_show_briefing()
		else:
			_show_region()
	elif _screen is Pause and (_screen as Pause).is_host != guest.is_host():
		_show_pause()


func _this_mission() -> String:
	return "%s %d" % [guest.code, guest.run]


## What stands between this page and its room right now, if anything.
func _trouble_with_the_room() -> String:
	if guest and guest.silent_seconds > Guest.SILENT_FROM_SECONDS:
		return "No word from the server. Waiting for the connection to come back."
	if guest and state == State.PLAYING and guest.has_nobody():
		return "Everyone in the squad has a person or is dead. You'll take over as soon as somebody is free."
	return ""


## Everybody goes somewhere else, or there again.
func _on_stage_changed() -> void:
	if stage != guest.stage and stage.get_parent() == self:
		stage.queue_free()
	_clear_player()
	_hold_mouse(false)
	_mind_the_page(false)
	guest.is_in_menu = true
	state = State.MENU
	_cover.modulate.a = 1.0
	stage = guest.stage
	stage.prepared.connect(func() -> void: print("prepared %s with friends" % stage.level_name))
	_show_briefing()


func _on_lost(because: int, code: String) -> void:
	var was_inside: bool = guest.number >= 0
	var last_code: String = guest.code if was_inside else code
	_hang_up()
	_show_together(Together.trouble_with(because, was_inside), last_code)


func _leave_room() -> void:
	var code: String = guest.code
	guest.leave()
	_hang_up()
	_show_together("", code)


func _hang_up() -> void:
	guest.queue_free()
	guest = null
	_hold_mouse(false)
	if not Region.is_open(plan.level, Progress.best):
		# Friends took them there.
		plan.level = Region.PLACES[0].level
	_set_stage()


func _dial(path: String) -> Line:
	return Line.to(Guest.server() + path)


# The mouse.

func _ask_for_mouse() -> void:
	_asking_left = ASK_FOR_SECONDS
	_ask()


func _keep_asking(delta: float) -> void:
	_asking_left -= delta
	_until_next_ask -= delta
	if _asking_left <= 0.0:
		_advice = "Your browser kept the mouse. Click again."
	elif _until_next_ask <= 0.0:
		_ask()


func _ask() -> void:
	_until_next_ask = ASK_EVERY_SECONDS
	_hold_mouse(true)


# Tests have no browser that hands over the mouse, and replace these two.

func _has_mouse() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _hold_mouse(holds: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if holds else Input.MOUSE_MODE_VISIBLE
