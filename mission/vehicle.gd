class_name Vehicle
extends Node3D
## A truck or helicopter that something else moves around. Guards who hear it send someone to look.

const ENGINES: Dictionary[String, StringName] = {"truck": &"truck_engine", "pickup": &"truck_engine", "helicopter": &"helicopter"}
const EVERY_SECONDS: float = 3.0
const TURNS_PER_SECOND: float = 5.0

## Guards hear it from this far away.
var carries_m: float

var _until_next: float = 0.0
var _rotor: Node3D


func _init(model: String, carries: float) -> void:
	carries_m = carries
	var view: Node3D = (load(Prop.FOLDER % model) as PackedScene).instantiate()
	add_child(view)
	_rotor = view.find_child("Rotor", true, false)
	Sounds.loop(self, ENGINES[model], maxf(carries, 40.0) * 1.6, 4.0)


func _physics_process(delta: float) -> void:
	_until_next -= delta
	if _until_next <= 0.0:
		_until_next = EVERY_SECONDS
		var climate: Climate = Climate.of(self)
		get_tree().call_group(&"garrisons", &"send_one_to", global_position, carries_m * (climate.hearing() if climate else 1.0))


func _process(delta: float) -> void:
	if _rotor:
		_rotor.rotate_y(TAU * TURNS_PER_SECOND * delta)
