extends Door
## A room in which `uv run tools/web.py check` arranges what happens. It reads one wish after the other from a file.

const Together: GDScript = preload("res://tests/together.gd")
const LOOKS_EVERY_SECONDS: float = 0.1

var _file: String
var _done: int = 0


func _ready() -> void:
	super()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--wishes="):
			_file = argument.trim_prefix("--wishes=")
	var clock: Timer = Timer.new()
	clock.timeout.connect(_look)
	add_child(clock)
	clock.start(LOOKS_EVERY_SECONDS)


func _look() -> void:
	var wishes: PackedStringArray = FileAccess.get_file_as_string(_file).split("\n", false)
	for i: int in range(_done, wishes.size()):
		var words: PackedStringArray = wishes[i].split(" ")
		callv(words[0], Array(words.slice(1)))
		print("granted ", wishes[i])
	_done = wishes.size()


func tell() -> void:
	print("marks ", room.stage.squad.sync.describe(), ", ", room.stage.squad.sync.shots.map(func(shot: SyncShotManager.Shot) -> String: return shot.mate.operator.call_sign if shot.mate else "nobody"))
	print("steered ", JSON.stringify(room.stage.squad.minds.map(func(mind: SquadMate) -> bool: return mind.is_resting)))
	print("truth ", JSON.stringify(Together.describe(room.roster)))


## No guard does anything any more, and nobody shoots at them.
func calm() -> void:
	room.stage.squad.give(Squad.Order.HOLD_FIRE)
	for i: int in range(4, room.roster.people.size()):
		room.roster.mind_of(i).path.stop()
		room.roster.mind_of(i).process_mode = Node.PROCESS_MODE_DISABLED


## The guards from `first` to `last` stand around the squad, look away, and wait.
func gather(first: String, last: String) -> void:
	var leader: Operator = room.stage.squad.leader
	for i: int in range(int(first), int(last) + 1):
		for turn: int in 64:
			var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, i * 0.7 + turn * 0.4) * (13.0 + turn * 0.15)
			var place: Vector3 = room.stage.squad.minds[1].path.nearest_to(leader.global_position + way)
			if place.distance_to(leader.global_position) > 9.0 and room.stage.squad.everyone().all(func(one: Operator) -> bool: return one.is_clear(one.sight().origin, place + Vector3.UP * 1.5)):
				room.roster.people[i].put_at(place, place + way)
				room.roster.people[i].health.died.connect(func() -> void: print("fell %d at %d" % [i, Engine.get_physics_frames()]))
				break


## Three of them get marked.
func mark(first: String) -> void:
	for i: int in 3:
		room.stage.squad.sync.mark(room.roster.people[int(first) + i])


func countdown() -> void:
	room.stage.squad.give(Squad.Order.SYNC_SHOT)


## Everyone who was calm knows where the squad is, and nobody in the squad gets hurt for good.
func fight() -> void:
	for one: Operator in room.stage.squad.everyone():
		one.health.maximum = 100000.0
		one.health.health = 100000.0
	for i: int in range(4, room.roster.people.size()):
		var mind: EnemyAI = room.roster.mind_of(i)
		mind.process_mode = Node.PROCESS_MODE_INHERIT
		mind.hear_of(room.stage.squad.leader.global_position)
	room.stage.squad.give(Squad.Order.OPEN_FIRE)


func reinforce() -> void:
	room.stage.level.garrison.reinforce()


func win() -> void:
	for goal: Objective in room.roster.goals:
		if not goal.is_optional:
			goal.win("Done by a wish.")
	for one: Operator in room.stage.squad.everyone():
		one.global_position = room.stage.level.extraction.global_position
	room.stage.level.extraction.is_done = true
