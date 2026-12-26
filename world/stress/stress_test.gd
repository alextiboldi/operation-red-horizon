extends Node3D
## Measures every level while all of its guards fight the squad at once, through the eyes of a player who turns around in
## the middle of it.
##
## The start screen has a button for it, and the results appear on screen, so anyone with a browser can measure their own
## computer. ?levels=valley,alpine at the end of the page's address measures only those, and so do their names after -- on
## a command line.

const PLAYER: PackedScene = preload("res://player/player.tscn")
const HUD: PackedScene = preload("res://ui/hud.tscn")
## Long enough for everybody to get there, and for Godot's once-a-second readings to forget what was before.
const SETTLE_SECONDS: float = 4.0
const DRONES_UP_M: float = 18.0
const SAMPLE_SECONDS: float = 5.0
## Readings that change from frame to frame, so each sample keeps the highest.
const PEAKS: Dictionary[String, Performance.Monitor] = {
	"physics_worst_s": Performance.TIME_PHYSICS_PROCESS,
	"draw_calls": Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME,
	"triangles": Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME,
	"nodes": Performance.OBJECT_NODE_COUNT,
}

var _player: PlayerController
var _stage: Stage
var _turned: float = 0.0
var _frames_ms: PackedFloat64Array = []
var _last_frame_usec: int = 0
var _peaks: Dictionary[String, float] = {}
## Guards who were busy with the squad, added up over all frames.
var _fighting: int = 0

@onready var _results: Label = $Results/Label


func _ready() -> void:
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		wanted = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('levels') ?? ''")).split(",", false)
	for place: Region.Place in Region.PLACES:
		if wanted.is_empty() or place.level in wanted:
			await _start_a_fight(place.level)
			await get_tree().create_timer(SETTLE_SECONDS).timeout
			_begin()
			await get_tree().create_timer(SAMPLE_SECONDS).timeout
			_report(place)
	_results.text += "Done. Send these back with the computer's model. Reload the page to play."
	print("stress done")


func _process(delta: float) -> void:
	# Godot trims long frames out of delta, so time them separately.
	var now: int = Time.get_ticks_usec()
	_frames_ms.append((now - _last_frame_usec) / 1000.0)
	_last_frame_usec = now
	for reading: String in PEAKS:
		_peaks[reading] = maxf(_peaks.get(reading, 0.0), Performance.get_monitor(PEAKS[reading]))
	if _player:
		_fighting += _stage.level.garrison.standing().filter(func(guard: EnemyAI) -> bool: return guard.state != EnemyAI.State.PATROL).size()
		_turned += delta * TAU / SAMPLE_SECONDS
		_player.look(_turned, -0.12)


## Everyone shoots, nobody gets hurt, and everyone's drone watches from above.
func _start_a_fight(level: StringName) -> void:
	_player = null
	if _stage:
		_stage.queue_free()
		await get_tree().process_frame
	_stage = Stage.new()
	add_child(_stage)
	_stage.prepare(level)
	await _stage.prepared
	_stage.set_moment(12.0, 0.0, 0.0)
	_stage.deploy(Arrival.Kind.FOOT)
	if not _stage.mission:
		await _stage.deployed
	var guards: Array[EnemyAI] = _stage.level.garrison.standing()
	var middle: Vector3 = Vector3.ZERO
	for guard: EnemyAI in guards:
		(guard.get_parent() as Operator).health.damage_share = 0.0
		middle += guard.global_position() / guards.size()
	for one: Operator in _stage.squad.everyone():
		one.health.damage_share = 0.0
		one.global_position = guards[0].path.nearest_to(middle + Vector3.RIGHT * 1.5 * one.get_index()) + Vector3.UP * 0.1
		one.drone.is_along = true
		one.drone.health.damage_share = 0.0
		one.drone.fly()
		one.drone.global_position += Vector3(4.0 * one.get_index(), DRONES_UP_M, 0.0)
		one.drone.let_go()
	_stage.squad.give(Squad.Order.OPEN_FIRE)
	_stage.level.garrison.tell(middle, _stage.squad.leader.global_position)
	var player: PlayerController = PLAYER.instantiate()
	player.operator = _stage.squad.leader
	player.squad = _stage.squad
	player.mortar = _stage.mortar
	_stage.add_child(player)
	player.rig.camera.make_current()
	var hud: Hud = HUD.instantiate()
	hud.player = player
	hud.stage = _stage
	_stage.add_child(hud)
	_player = player


## Every sample starts from the same view and makes one full turn.
func _begin() -> void:
	print("stress begin")
	_turned = 0.0
	_fighting = 0
	_frames_ms.clear()
	_peaks.clear()


func _report(place: Region.Place) -> void:
	var sorted: PackedFloat64Array = _frames_ms.duplicate()
	sorted.sort()
	var total_ms: float = 0.0
	for frame: float in sorted:
		total_ms += frame
	var fps: float = 1000.0 * sorted.size() / total_ms
	var slow_fps: float = 1000.0 / sorted[int(sorted.size() * 0.99)]
	var size: Vector2i = DisplayServer.window_get_size()
	var fighting: float = float(_fighting) / sorted.size()
	_results.text += "%s, %d guards fighting, at %dx%d: %.0f fps, slowest 1%% of frames at %.0f fps\n" % [
			place.title, roundi(fighting), size.x, size.y, fps, slow_fps]
	var report: Dictionary = {
		"level": place.level,
		"fighting": fighting,
		"fps": fps,
		"slow_fps": slow_fps,
	}
	report.merge(_peaks)
	print("stress ", JSON.stringify(report))
