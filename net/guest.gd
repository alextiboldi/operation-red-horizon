class_name Guest
extends Node3D
## A player's page in a room somewhere else. It builds the same stage as the room and shows what the room says happens
## there. Only its own operator moves right away, and the page tells the room about that.

## Something about the room is new: who's in it, where they're going, or how far everyone is.
signal room_changed
## There's another stage to get ready.
signal stage_changed
## The player steers this one from here on, who looks that way.
signal took_over(operator: Operator, yaw: float)
signal ended(report: Mission.Report)
## The line is dead. `because` is one of the numbers in Line, or something else.
signal lost(because: int)

## The world is shown this many ticks behind what the room says, because news doesn't arrive evenly.
const LATE_TICKS: float = 7.0
const TELLS_EVERY_TICKS: int = 2
const LOCAL_SERVER: String = "ws://localhost:8061"
## In a menu there's less to say.
const TELLS_IN_A_MENU_EVERY_TICKS: int = 30
## The room says something at least once a second. Without a word for so long, the player hears about it, and in the end
## the page hangs up, so that they can join again.
const SILENT_FROM_SECONDS: float = 3.0
const GIVES_UP_SECONDS: float = 15.0
## The helicopter flies by itself between the news, unless it's off by more than this.
const LANDING_OFF_SECONDS: float = 0.3
## How much of the way a drone makes up for with every tick, once its player has let go of it and the room says where it is.
const GLIDES: float = 0.3

var code: String = ""
## Which one of the four the player has picked, from 0 to 3, or -1 while nobody has answered.
var number: int = -1
var host: int = -1
var phase: Room.Phase = Room.Phase.CHOOSING
var plan: Plan = Plan.new()
## How far each of them is with getting ready.
var standings: PackedByteArray = [0, 0, 0, 0]
## The others are waiting, and leave in so many seconds. INF if nobody waits.
var leaves_in: float = INF
var stage: Stage
var roster: Roster
## Whom the player steers, or did until now.
var own: Operator
## While the player is in a menu, the computer steers for them.
var is_in_menu: bool = false:
	set(value):
		is_in_menu = value
		if value and _has_control:
			_has_control = false
			_say_how_it_is()

## Counts the stages that the room has set. See Room.run.
var run: int = 0
## For how long the room has said nothing.
var silent_seconds: float = 0.0

var _line: Line
var _has_said_hello: bool = false
var _turn: int = 0
var _has_control: bool = false
var _nobody_seconds: float = 0.0
var _clock: NetClock
var _puppets: Array[Puppet] = []
## Where everyone's drones are, and after them where Red Horizon's are.
var _tracks: Array[Track] = []
## How many times the player has taken the controls of their drone, and whether they had them a moment ago.
var _flight: int = 0
var _flew: bool = false
## How many times this page has changed somebody's plan.
var _planned: int = 0
## What everyone in the squad set out with, in words.
var _gear: Array[PackedStringArray] = []
## A message that has to wait until everyone is out of their vehicle.
var _held: Array = []


func _ready() -> void:
	# Everyone has to be moved along before anything else happens.
	process_physics_priority = -1


## Where rooms are: on the player's own computer if the page comes from there, or else on the server that the page came
## from, unless the project names another one.
static func server() -> String:
	if not OS.has_feature("web"):
		return LOCAL_SERVER
	if JavaScriptBridge.eval("['localhost', '127.0.0.1'].includes(location.hostname)"):
		# For tools/web.py, which has a server of its own.
		return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('server') ?? '%s'" % LOCAL_SERVER))
	var named: String = ProjectSettings.get_setting("red_horizon/server_url", "")
	return named if named else str(JavaScriptBridge.eval("location.protocol.replace('http', 'ws') + '//' + location.host"))


## Introduces itself at the other end of this line, once it's open.
func join(line: Line) -> void:
	_line = line


func is_host() -> bool:
	return number >= 0 and number == host


## Whether everyone in the squad has a person or is dead, so that there's nobody for this one to steer.
func has_nobody() -> bool:
	# It takes a moment until the room hands someone over.
	return _nobody_seconds > 1.0


## Whether a person has this one of the squad, or will.
func has_person(index: int) -> bool:
	return stage.squad.minds[index].has_person if stage.mission else standings[index] != Room.Standing.NOBODY


func host_name() -> String:
	return Squad.CALL_SIGNS[maxi(host, 0)]


## Builds the stage once more, after its level didn't arrive.
func try_again() -> void:
	_set_stage()


## Tells the room where to go. Only the host's word counts.
func propose() -> void:
	_say([Wire.Ask.PLAN, String(plan.level), plan.way_in, plan.moment, plan.sky, plan.is_blinded])


func say_ready(is_ready: bool) -> void:
	_say([Wire.Ask.READY, is_ready, Specialist.ALL.map(func(who: Specialist) -> PackedStringArray: return Gear.loadout(who).words())])


## Asks to be this one of the four.
func pick(which: int) -> void:
	_say([Wire.Ask.PICK, which])


## Whether some person is this one, or has picked them.
func is_taken(which: int) -> bool:
	return standings[which] != Room.Standing.NOBODY or has_person(which)


## Whether the player could still pick this one.
func is_free(which: int) -> bool:
	return not is_taken(which) and (not stage.mission or stage.squad.minds[which].operator.health.state == HealthComponent.State.UP)


func leave() -> void:
	if _line:
		_line.hang_up(Line.BYE)
		_line = null


# What the player asks for in the field.

## `at` only matters for orders that are about a place, and is INF if the player looks at the sky.
func order(what: Squad.Order, at: Vector3, whom: SquadMate = null) -> void:
	_say([Wire.Ask.ORDER, what, stage.squad.minds.find(whom), stage.to_local(at) if at.is_finite() else Vector3.ZERO])


## Passes on what this one should do, after the player has changed that.
func plan_for(whom: SquadMate) -> void:
	_planned += 1
	_say([Wire.Ask.STEPS, run, _planned, stage.squad.minds.find(whom)] + Step.pack(whom.steps(), stage))


func mark(guard: Operator) -> void:
	_say([Wire.Ask.MARK, roster.people.find(guard)])


func tag(what: Taggable) -> void:
	_say([Wire.Ask.TAG, roster.tags.find(what)])


## The player's drone.
func call_home() -> void:
	_say([Wire.Ask.CALL_HOME])


func call_helicopter() -> void:
	_say([Wire.Ask.HELICOPTER])


func set_off() -> void:
	_say([Wire.Ask.SET_OFF])


## Sends somebody's drone to a point in the air, or home for INF.
func watch(whom: SquadMate, at: Vector3) -> void:
	_say([Wire.Ask.WATCH, stage.squad.minds.find(whom), stage.to_local(at) if at.is_finite() else Vector3.ZERO])


## Their own drone's.
func use_module(at: Vector3) -> void:
	_say([Wire.Ask.MODULE, stage.to_local(at)])


## Returns whether that's likely to work.
func call_mortar(at: Vector3) -> bool:
	if stage.mortar.is_free():
		_say([Wire.Ask.MORTAR, stage.to_local(at)])
	return stage.mortar.is_free()


func _physics_process(delta: float) -> void:
	if not _line:
		return
	leaves_in -= delta
	_line.poll()
	if _line.is_open() and not _has_said_hello:
		_has_said_hello = true
		_say([Wire.Ask.HELLO, Wire.VERSION])
	silent_seconds = silent_seconds + delta if _line.is_open() and not _line.has_next() else 0.0
	_listen()
	var is_left_out: bool = phase == Room.Phase.MISSION and _is_there() and (not own or own.dead_seconds() > Room.MOURNS_SECONDS)
	_nobody_seconds = _nobody_seconds + delta if is_left_out else 0.0
	if silent_seconds > GIVES_UP_SECONDS:
		_line.hang_up(Line.BYE)
		_line = null
		silent_seconds = 0.0
		lost.emit(0)
	elif _line.is_closed():
		var because: int = _line.closed_because()
		_line = null
		lost.emit(because)
	elif _is_there():
		_move_everyone(delta)
		if Engine.get_physics_frames() % (TELLS_IN_A_MENU_EVERY_TICKS if is_in_menu else TELLS_EVERY_TICKS) == 0:
			_say_how_it_is()


func _say(message: Array) -> void:
	if _line and _line.is_open():
		_line.send(Wire.write(message))


func _say_how_it_is() -> void:
	if is_in_menu or not own:
		_say([Wire.Ask.HERE, _turn, Wire.IN_A_MENU, PackedByteArray(), 0, Vector3.ZERO])
		return
	var look: PackedByteArray = []
	Wire.Look.of(own, stage.global_position).append_to(look)
	var flies: bool = own.drone.state == Drone.State.FLOWN
	_flight += int(flies and not _flew)
	_flew = flies
	_say([Wire.Ask.HERE, _turn, Engine.get_physics_frames(), look, _flight if flies else 0, stage.to_local(own.drone.global_position)])


# What the room says.

func _listen() -> void:
	while _held or _line.has_next():
		var message: Array = _held if _held else Wire.read(_line.next(), Wire.TELLS)
		_held = []
		if message and message[0] in [Wire.Tell.YOURS, Wire.Tell.NEWS] and not _is_there():
			if phase != Room.Phase.MISSION:
				# It's over, and this page has never been there.
				continue
			# The others are there already.
			if stage and stage.arrival:
				stage.arrival.skip()
			_held = message
			return
		if message:
			_hear(message)


## Whether the mission has begun here.
func _is_there() -> bool:
	return stage != null and stage.mission != null


func _hear(message: Array) -> void:
	match message[0]:
		Wire.Tell.WELCOME:
			code = message[1]
			number = message[2]
			room_changed.emit()
		Wire.Tell.ROOM:
			_on_room(message)
		Wire.Tell.YOURS:
			_on_yours(message[1], message[2], stage.to_global(message[3]), message[4])
		Wire.Tell.NEWS:
			if message[1] == run:
				_on_news(message)
		Wire.Tell.END:
			if message[1] == run:
				_on_end(message)
		Wire.Tell.STEPS:
			# Until the room knows the player's last change, that one counts here.
			if message[1] == run and message[2] == _planned:
				_on_steps(message[3])


func _on_room(message: Array) -> void:
	phase = message[1]
	host = message[3]
	# The host knows better, and might have changed their mind again since.
	if not is_host() or message[2] != run:
		plan.level = message[4]
		plan.way_in = message[5]
		plan.moment = message[6]
		plan.sky = message[7]
		plan.is_blinded = message[8]
	standings = message[9]
	leaves_in = message[10] if message[10] <= Room.LEAVES_AFTER_SECONDS else INF
	if message[2] != run:
		run = message[2]
		_set_stage()
	elif stage and stage.is_prepared and phase == Room.Phase.BRIEFING:
		plan.apply_to(stage)
	if phase == Room.Phase.MISSION:
		_deploy()
	room_changed.emit()


func _set_stage() -> void:
	_has_control = false
	own = null
	roster = null
	_puppets.clear()
	_tracks.clear()
	_held = []
	if stage:
		stage.queue_free()
	stage = Stage.new()
	stage.is_shared = true
	stage.is_told = true
	stage.prepared.connect(_on_prepared)
	add_child(stage)
	stage_changed.emit()
	stage.prepare(plan.level)


func _on_prepared() -> void:
	roster = Roster.new(stage)
	_clock = NetClock.new(LATE_TICKS)
	_gear.assign([[], [], [], []].map(func(_none: Array) -> PackedStringArray: return []))
	for mind: SquadMate in stage.squad.minds:
		mind.is_resting = true
		mind.operator.drone.is_told = true
		_tracks.append(Track.new())
	for sentinel: Sentinel in roster.sentinels:
		sentinel.is_told = true
		_tracks.append(Track.new())
	roster.people.map(_take_over)
	stage.level.garrison.reinforced.connect(func(newcomers: Array[Operator]) -> void: newcomers.map(_take_over))
	# What these would decide is up to the room.
	stage.level.garrison.set_physics_process(false)
	stage.squad.sync.process_mode = Node.PROCESS_MODE_DISABLED
	for device: Device in roster.devices:
		device.health.is_told = true
	for goal: Objective in roster.goals:
		goal.is_told = true
	plan.apply_to(stage)
	say_ready(false)
	_say([Wire.Ask.LOADED, run, roster.sizes()])
	if phase == Room.Phase.MISSION:
		_deploy()


## From here on this one only does what the room says.
func _take_over(one: Operator) -> void:
	one.health.is_told = true
	for part: String in ["EnemyAI", "DetectionComponent", "Pathfinder", "Gunner"]:
		if one.has_node(part):
			one.get_node(part).process_mode = Node.PROCESS_MODE_DISABLED
	_puppets.append(Puppet.new(one))


func _deploy() -> void:
	if stage.is_prepared and not stage.arrival:
		stage.deploy(plan.way_in if plan.way_in in stage.level.entries else stage.level.entries.keys()[0])


## The room hands someone over, or puts them back where they are.
func _on_yours(turn: int, index: int, at: Vector3, yaw: float) -> void:
	if own:
		own.fired.disconnect(_on_fired)
		own.hit.disconnect(_on_hit)
		own.threw.disconnect(_on_threw)
	_turn = turn
	own = roster.people[index]
	own.fired.connect(_on_fired)
	own.hit.connect(_on_hit)
	own.threw.connect(_on_threw)
	_puppets[index].let_go()
	own.put_at(at, at + Vector3.FORWARD.rotated(Vector3.UP, yaw) * Puppet.LOOKS_AHEAD_M)
	stage.squad.lead(own)
	_has_control = not is_in_menu
	if is_in_menu:
		# Or they'd stand around for a while.
		_say_how_it_is()
	took_over.emit(own, yaw)


func _on_news(message: Array) -> void:
	_clock.hear(message[2])
	stage.climate.hour = message[3]
	if message[4] >= 0.0:
		stage.level.extraction.open()
		if absf(message[4] - stage.level.extraction.landing) > LANDING_OFF_SECONDS:
			stage.level.extraction.show_landing(message[4])
	# First, because reinforcements have to be there before anything is said about them.
	if message[7]:
		_on_state(message[7])
	var looks: PackedByteArray = message[5]
	for i: int in roster.people.size():
		var look: Wire.Look = Wire.Look.read(looks, i * Wire.Look.BYTES)
		if look:
			_on_look(i, message[2], look)
	var suspicions: Array[Dictionary] = roster.suspicions()
	for i: int in suspicions.size():
		suspicions[i][own] = message[6][i] / 255.0
	for event: Array in message[8]:
		_on_event(event)
	for i: int in _tracks.size():
		var flight: Wire.Flight = Wire.Flight.read(message[9], i * Wire.Flight.BYTES)
		if i < stage.squad.minds.size():
			_on_drone(i, message[2], flight, message[10])
		else:
			_tracks[i].hear(message[2], flight.at)
			roster.sentinels[i - stage.squad.minds.size()].follows = roster.people[flight.spares - 1] if flight.spares else null


## `flight` is what the room thinks of the player's last one.
func _on_drone(index: int, tick: int, news: Wire.Flight, flight: int) -> void:
	var drone: Drone = roster.people[index].drone
	drone.charge = news.battery
	drone.spares = news.spares
	_tracks[index].hear(tick, news.at)
	var is_own: bool = roster.people[index] == own
	if is_own and drone.state == Drone.State.FLOWN and (not _flew or flight != -_flight):
		# The room doesn't know about this flight yet.
		return
	drone.state = Drone.State.HOVERS if is_own and news.state == Drone.State.FLOWN else news.state


func _on_state(state: Array) -> void:
	var unknown: Array[Taggable] = roster.tags.filter(func(tag: Taggable) -> bool: return not tag.is_tagged and tag.get_parent() is Operator)
	roster.be_told(state)
	for tag: Taggable in unknown:
		for one: Operator in stage.squad.everyone() if tag.is_tagged else [] as Array[Operator]:
			if one.drone.is_in_the_air() and one.drone.global_position.distance_to(tag.target()) < one.drone.sees_m():
				one.drone.marked.emit(tag.get_parent())
				break
	for i: int in stage.squad.minds.size():
		var seat: Array = state[-1][i]
		var mind: SquadMate = stage.squad.minds[i]
		mind.told = seat[0]
		if seat[1] != _gear[i]:
			_gear[i] = seat[1]
			mind.operator.carry(Loadout.from_words(seat[1]))
		mind.fire = seat[2]
		mind.operator.pack.assign(seat[3])
		mind.operator.drone.watches = stage.to_global(seat[4]) if seat[4] != Vector3.ZERO else Vector3.INF
		mind.has_person = seat[5]


func _on_steps(plans: Array) -> void:
	for i: int in plans.size():
		var mind: SquadMate = stage.squad.minds[i]
		mind.plan = Step.unpack(plans[i].slice(1), stage, mind.steps())
		for step: Step in mind.plan:
			step.find_task(get_tree())
		mind.post = mind.plan.pop_front() if plans[i][0] else null


func _on_look(index: int, tick: int, look: Wire.Look) -> void:
	var one: Operator = roster.people[index]
	if not _is_own(one):
		_puppets[index].hear(tick, look)
	one.health.be_told(look.health, look.state)
	var mind: EnemyAI = roster.mind_of(index)
	if mind:
		mind.be_told(look.mind as EnemyAI.State)


func _on_event(event: Array) -> void:
	match event[0]:
		Wire.Event.SHOT:
			var weapon: WeaponComponent = roster.people[event[1]].weapon
			weapon.shoot(Wire.eye_at(stage.to_global(event[2]), event[3]))
			weapon.rounds = weapon.data.magazine_size
		Wire.Event.THROWN:
			Grenade.fly(Grenade.MODELS.keys()[event[2]], stage.to_global(event[3]), event[4], roster.people[event[1]])
		Wire.Event.MODULE:
			roster.people[event[1]].drone.show_module(stage.to_global(event[2]))
		Wire.Event.USED:
			roster.usables[event[1]].used.emit(roster.people[event[2]])
		Wire.Event.STRIKE:
			var points: PackedVector3Array = []
			for point: Vector3 in event[1]:
				points.append(stage.to_global(point))
			stage.mortar.fire(points)
		Wire.Event.SAID:
			stage.squad.said.emit(roster.people[event[1]], event[2])
		Wire.Event.CALLED:
			stage.squad.called.emit(roster.people[event[1]], event[2], stage.to_global(event[3]))
		Wire.Event.ORDERED:
			stage.squad.ordered.emit(event[1], stage.squad.minds[event[2]] if event[2] >= 0 else null, roster.people[event[3]], stage.to_global(event[4]) if event[4] != Vector3.ZERO else Vector3.INF)


func _on_end(message: Array) -> void:
	var report: Mission.Report = Mission.Report.new()
	report.state = message[2]
	report.outcome = message[3]
	report.seconds = message[4]
	report.points = message[5]
	report.lines.assign(message[6])
	if _is_there():
		stage.mission.be_told(report.state, report.outcome)
	ended.emit(report)


# What happens here.

func _is_own(one: Operator) -> bool:
	return _has_control and one == own


func _move_everyone(delta: float) -> void:
	_clock.advance()
	for puppet: Puppet in _puppets:
		if not _is_own(puppet.operator):
			puppet.show_at(_clock.now, stage.global_position)
	for i: int in _tracks.size():
		var sentinel: Sentinel = roster.sentinels[i - stage.squad.minds.size()] if i >= stage.squad.minds.size() else null
		var drone: Node3D = sentinel if sentinel else roster.people[i].drone
		var at: Vector3 = _tracks[i].at(_clock.now)
		var falls_by_itself: bool = sentinel and not sentinel.works
		if at != Vector3.INF and not falls_by_itself and not (not sentinel and roster.people[i] == own and own.drone.state == Drone.State.FLOWN):
			drone.global_position = drone.global_position.lerp(stage.to_global(at), GLIDES) if drone.global_position.distance_to(stage.to_global(at)) < Track.JUMP_M else stage.to_global(at)
	var way_out: Extraction = stage.level.extraction
	if way_out.landing > 0.0:
		way_out.show_landing(way_out.landing + delta)


func _on_fired(_kick: Vector2) -> void:
	if _has_control:
		var eye: Transform3D = own.sight()
		_say([Wire.Ask.SHOT, stage.to_local(eye.origin), -eye.basis.z])


func _on_threw(kind: StringName, from: Vector3, velocity: Vector3) -> void:
	if _has_control:
		_say([Wire.Ask.THROW, Grenade.MODELS.keys().find(kind), stage.to_local(from), velocity])


func _on_hit(what: Object, at: Vector3) -> void:
	var hitbox: Hitbox = what as Hitbox
	if not hitbox or hitbox.health.state != HealthComponent.State.UP:
		return
	var person: int = roster.person_with(hitbox.health)
	var thing: int = roster.device_with(hitbox.health)
	if person >= 0 or thing >= 0:
		_say([Wire.Ask.HIT, person < 0, maxi(person, thing), hitbox.zone, stage.to_local(at)])
