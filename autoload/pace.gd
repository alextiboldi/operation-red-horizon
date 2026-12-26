class_name Pace
extends RefCounted
## Watches how fast the game runs, for players who leave the quality of the graphics to it. When it's too slow, the
## graphics go down a step. If that doesn't make it any faster, something else holds it up, and they come back.

const JUDGES_AFTER_SECONDS: float = 4.0
const TOO_SLOW_FPS: float = 48.0
const NO_GAIN: float = 1.05
## After a step that was in vain, it only tries another one when the game has become this much faster or slower. Maybe a
## fight began just then, or the computer is plugged in again.
const SAME_SPEED: float = 0.15
## After so many steps in vain, it leaves the graphics alone.
const TRIES: int = 2
## After a change, the browser is busy with it for a moment.
const SETTLES_SECONDS: float = 1.0
## The slowest frames are hiccups, and lower graphics don't prevent those. This share of all frames doesn't count.
const HICCUPS: float = 0.05
## If this much passes between two frames, the player was somewhere else.
const BREAK_SECONDS: float = 1.0

## Gives the time in microseconds. Godot's own frame times won't do, because it never admits to more than 8 physics steps.
var clock: Callable = Time.get_ticks_usec

var _settings: Node
var _last_frame: int = 0
var _seconds: float = 0.0
var _frames: PackedFloat32Array = []
## How fast it was before the step down that it's judging right now, if it is.
var _fps_before: float = 0.0
## How fast it was when a step down didn't help.
var _fps_in_vain: float = 0.0
var _tries_left: int = TRIES
## The lowest quality that was too slow, since it started over.
var _too_much: int = 0


func _init(settings: Node) -> void:
	_settings = settings
	settings.quality_picked.connect(start_over)
	start_over()


## The player wants a new try.
func start_over() -> void:
	_fps_before = 0.0
	_fps_in_vain = 0.0
	_tries_left = TRIES
	_too_much = _settings.Quality.size()
	_count_from(-SETTLES_SECONDS)


## Whatever kept the computer busy the last time may be over. So each mission begins a step better, unless that has been
## too slow already.
func try_better() -> void:
	_fps_before = 0.0
	if _settings.is_quality_automatic and _settings.quality + 1 < _too_much:
		_step(1)


## One more frame of the game itself. Menus and loading don't count.
func count() -> void:
	var now: int = clock.call()
	var took: float = (now - _last_frame) / 1e6
	_last_frame = now
	if not _settings.is_quality_automatic or not _tries_left or took > BREAK_SECONDS:
		return
	_seconds += took
	if _seconds > 0.0:
		_frames.append(took)
	if _seconds >= JUDGES_AFTER_SECONDS:
		_judge(_typical_fps())


func _judge(fps: float) -> void:
	_count_from(0.0)
	var before: float = _fps_before
	_fps_before = 0.0
	if before > 0.0 and fps < before * NO_GAIN:
		_fps_in_vain = fps
		_tries_left -= 1
		_step(1)
		_too_much = _settings.quality + 1
		return
	if before > 0.0:
		# It helped.
		_fps_in_vain = 0.0
		_tries_left = TRIES
	if fps < TOO_SLOW_FPS and _settings.quality > 0 and absf(fps - _fps_in_vain) >= _fps_in_vain * SAME_SPEED:
		_fps_before = fps
		_too_much = _settings.quality
		_step(-1)


func _step(by: int) -> void:
	_settings.quality += by
	_count_from(-SETTLES_SECONDS)


func _count_from(seconds: float) -> void:
	_seconds = seconds
	_frames.clear()


func _typical_fps() -> float:
	_frames.sort()
	var count_: int = ceili(_frames.size() * (1.0 - HICCUPS))
	var seconds: float = 0.0
	for i: int in count_:
		seconds += _frames[i]
	return count_ / seconds
