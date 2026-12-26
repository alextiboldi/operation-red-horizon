class_name TestCase
extends Node3D
## One test gets one of these: its own lane of an empty world, and helpers to fill it.

const OPERATOR: PackedScene = preload("res://player/operator.tscn")
const PLAYER: PackedScene = preload("res://player/player.tscn")
const GUARD: PackedScene = preload("res://enemy/guard.tscn")
const SQUAD: PackedScene = preload("res://squad/squad.tscn")

## Which test presses keys right now.
static var _typist: TestCase

var problems: PackedStringArray = []


func expect(is_true: bool, problem: String) -> void:
	if not is_true:
		problems.append(problem)


## Waits in game time, so a slow browser doesn't change the result.
func wait(seconds: float) -> void:
	for tick: int in ceili(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


## Everyone in a process has the same keyboard. A test that presses keys waits until nobody else does.
func take_the_keyboard() -> void:
	while is_instance_valid(_typist):
		await wait(0.1)
	_typist = self


## A solid box with its centre at `at`, in this lane.
func add_box(size: Vector3, at: Vector3) -> StaticBody3D:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	var box: StaticBody3D = StaticBody3D.new()
	box.add_child(collision)
	box.position = at
	add_child(box)
	return box


func add_floor() -> void:
	add_box(Vector3(50.0, 1.0, 700.0), Vector3(0.0, -0.5, 0.0))


func add_operator(at: Vector3 = Vector3.ZERO) -> Operator:
	var operator: Operator = OPERATOR.instantiate()
	operator.position = at
	add_child(operator)
	operator.aim_at = to_global(at + Vector3(0.0, 1.5, -100.0))
	return operator


## A guard with eyes and ears but no will of its own, facing -z.
func add_senses(at: Vector3) -> DetectionComponent:
	var guard: Operator = OPERATOR.instantiate()
	guard.side = Operator.ENEMY
	guard.position = at
	# Whoever plays in another lane looks for it, too.
	var tag: Taggable = Taggable.new()
	tag.name = "Tag"
	guard.add_child(tag)
	add_child(guard)
	guard.aim_at = to_global(at + Vector3(0.0, 1.5, -100.0))
	var senses: DetectionComponent = DetectionComponent.new()
	guard.add_child(senses)
	return senses


## Ground that guards and squadmates can find their way on, with walls and cover standing on it. The boxes are
## given by their footprint and height, so they always stand on the ground.
func add_ground(size: Vector2, walls: Array[AABB] = []) -> void:
	var region: NavigationRegion3D = NavigationRegion3D.new()
	region.navigation_mesh = (load("res://world/walkable.tres") as NavigationMesh).duplicate()
	add_child(region)
	NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
	add_box(Vector3(size.x, 1.0, size.y), Vector3(0.0, -0.5, 0.0)).reparent(region)
	for wall: AABB in walls:
		add_box(wall.size, wall.get_center()).reparent(region)
	region.bake_navigation_mesh(false)


func add_guard(at: Vector3, looks_at: Vector3, garrison: Garrison = null) -> EnemyAI:
	var guard: Operator = GUARD.instantiate()
	(garrison if garrison else self).add_child(guard)
	guard.global_position = to_global(at)
	guard.aim_at = to_global(looks_at + Vector3.UP * 1.5)
	return guard.get_node("EnemyAI")


## One that stands there, looks along -z and does nothing.
func add_still_guard(at: Vector3) -> Operator:
	var guard: Operator = add_guard(at, at + Vector3(0.0, 0.0, -50.0)).get_parent()
	guard.get_node("EnemyAI").process_mode = Node.PROCESS_MODE_DISABLED
	return guard


func until(is_done: Callable, seconds: float) -> void:
	for i: int in ceili(seconds * 20.0):
		if is_done.call():
			return
		await wait(0.05)


## The time of day in this lane. The sun or moon stands right overhead.
func add_climate(hour: float) -> Climate:
	var climate: Climate = Climate.new()
	climate.hour = hour
	add_child(climate)
	climate.direction_to_light = Vector3.UP
	return climate


func add_lamp(at: Vector3) -> Lamp:
	var lamp: Lamp = Lamp.new()
	lamp.position = at
	add_child(lamp)
	return lamp


## Foliage, or mud if it doesn't block the view.
func add_hiding_place(size: Vector3, at: Vector3, blocks_sight: bool = true) -> HidingPlace:
	var place: HidingPlace = HidingPlace.new()
	place.size = size
	place.blocks_sight = blocks_sight
	place.position = at
	add_child(place)
	return place


## A leader, whom the test steers, and three mates behind them.
func add_squad(at: Vector3) -> Squad:
	var squad: Squad = SQUAD.instantiate()
	squad.position = at
	add_child(squad)
	squad.leader.aim_at = to_global(at + Vector3(0.0, 1.5, -100.0))
	return squad


## The same with a quiet rifle for everybody, for whatever doesn't depend on who's who.
func add_equal_squad(at: Vector3) -> Squad:
	var squad: Squad = add_squad(at)
	for one: Operator in squad.everyone():
		one.carry(Loadout.from_words(["rifle suppressor", "pistol", "drone 1", "battery 1"]))
	return squad


## Someone at the keyboard who leads this squad.
func add_player_for(squad: Squad) -> PlayerController:
	var player: PlayerController = PLAYER.instantiate()
	player.operator = squad.leader
	player.squad = squad
	add_child(player)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	return player


## A player and the operator they steer. Without `keys`, the test gives the orders instead of the keyboard.
func add_player(at: Vector3, keys: bool = false) -> PlayerController:
	var player: PlayerController = PLAYER.instantiate()
	player.operator = add_operator(at)
	add_child(player)
	player.set_physics_process(keys)
	player.set_process_unhandled_input(keys)
	return player


## Steers it straight to a place, like someone with a steady hand.
func steer_to(drone: Drone, at: Vector3) -> void:
	for tick: int in 900:
		var way: Vector3 = at - drone.global_position
		if way.length() < 0.35:
			break
		drone.steer((way * Vector3(1.0 / drone.kind.speed, 1.0 / Drone.CLIMB_SPEED, 1.0 / drone.kind.speed) * 3.0).limit_length().rotated(Vector3.UP, -drone.rotation.y))
		await get_tree().physics_frame
	drone.steer(Vector3.ZERO)


## Somebody's progress in a file of its own, empty unless told otherwise.
func add_progress(name_: String, is_new: bool = true) -> Node:
	var progress: Node = (load("res://autoload/progress.gd") as GDScript).new()
	progress.set("file", "user://test_%s_%d.cfg" % [name_, OS.get_process_id()])
	if is_new and FileAccess.file_exists(progress.get("file")):
		DirAccess.remove_absolute(progress.get("file"))
	add_child(progress)
	tree_exiting.connect(func() -> void: DirAccess.remove_absolute(progress.get("file")), CONNECT_ONE_SHOT)
	return progress
