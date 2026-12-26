class_name Objective
extends Node3D
## One thing to get done. It can be won, and it can be lost.

signal settled

enum State { OPEN, DONE, LOST }

@export var title: String = ""
## Losing it doesn't end the mission, and winning it earns extra points.
@export var is_optional: bool = false

var state: State = State.OPEN
## How it ended, for the debriefing.
var outcome: String = ""
## A server says how it's going, so it doesn't work that out by itself.
var is_told: bool = false:
	set(value):
		is_told = value
		set_physics_process(not value)

var _told_note: String = ""


## The squad is there, and the clock starts.
func begin() -> void:
	pass


## Whether this tag is on what the goal is about, so one mark is enough.
func is_about(tag: Taggable) -> bool:
	return is_ancestor_of(tag)


func win(how: String) -> void:
	_settle(State.DONE, how)


func lose(why: String) -> void:
	_settle(State.LOST, why)


## What the server says about it.
func be_told(now: State, how: String, what_is_urgent: String) -> void:
	_told_note = what_is_urgent
	if now != State.OPEN:
		_settle(now, how)


## What to show about it, wherever that comes from.
func remark() -> String:
	return _told_note if is_told else note()


## What's urgent about it right now, if anything.
func note() -> String:
	return ""


## Where to look for it, or INF if nobody knows.
func place() -> Vector3:
	return global_position


func icon() -> Texture2D:
	return preload("res://ui/icons/target.svg")


static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _settle(to: State, how: String) -> void:
	if state == State.OPEN:
		state = to
		outcome = how
		settled.emit()
