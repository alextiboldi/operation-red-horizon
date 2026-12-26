class_name Breachable
extends Solid
## A patched-up part of a wall. A charge on it opens a new way in, for everybody.

const SIZE: Vector3 = Vector3(2.2, 2.6, 0.2)
const PLACE_SECONDS: float = 2.0
const BOARDS: Color = Color(0.7, 0.4, 0.06, PLATE)
const TIN: Color = Color(0.42, 0.34, 0.28, RIBBED)

var is_open: bool = false

var _spot: Usable = Usable.new()
var _tag: Taggable = Taggable.new()
var _link: NavigationLink3D = NavigationLink3D.new()


func _init() -> void:
	var middle: Vector3 = Vector3.UP * SIZE.y / 2.0
	box(SIZE, middle, TIN)
	for side: float in [-1.0, 1.0] as Array[float]:
		box(Vector3(2.7, 0.18, 0.05), middle + Vector3(0.0, 0.1, side * 0.13), BOARDS, Basis(Vector3.BACK, 0.75), false)
		box(Vector3(2.7, 0.18, 0.05), middle + Vector3(0.0, 0.1, side * 0.16), BOARDS.darkened(0.15), Basis(Vector3.BACK, -0.75), false)
	_spot.action = "place a charge"
	_spot.seconds = PLACE_SECONDS
	_spot.position = Vector3.UP * 1.1
	_spot.tag = _tag
	_spot.is_wanted_by = func(one: Operator) -> bool: return one.charges > 0
	_spot.takes = "Takes a charge, and you have none"
	_spot.used.connect(_on_used)
	add_child(_spot)
	_tag.kind = Taggable.Kind.WEAK_SPOT
	_tag.position = Vector3.UP * 1.6
	add_child(_tag)
	_link.start_position = Vector3.BACK * 1.2
	_link.end_position = Vector3.FORWARD * 1.2
	_link.enabled = false
	add_child(_link)


func open() -> void:
	if is_open:
		return
	is_open = true
	_spot.enabled = false
	_tag.clear()
	_link.enabled = true
	for part: Node in get_children():
		if part is CollisionShape3D or part is MeshInstance3D:
			part.queue_free()
	# What's left of it, for show.
	var rubble: Solid = Solid.new()
	for i: int in 9:
		var turn: Basis = Basis.from_euler(Vector3(randf(), randf() * TAU, randf()) * 0.6)
		rubble.box(Vector3(randf_range(0.25, 0.6), 0.09, randf_range(0.15, 0.35)), Vector3(randf_range(-1.2, 1.2), 0.05, randf_range(-1.5, 1.5)),
				TIN if i % 2 else BOARDS, turn, false)
	add_child(rubble)


func _on_used(by: Operator) -> void:
	_spot.enabled = false
	if not by.health.is_told:
		by.charges -= 1
	var charge: Charge = Charge.new()
	add_child(charge)
	var side: float = signf(to_local(by.global_position).z)
	charge.position = Vector3(0.0, 1.2, side * 0.18)
	charge.rotation.x = side * PI / 2.0
	charge.went_off.connect(open)
