class_name SmokeCloud
extends MultiMeshInstance3D
## Smoke that nobody sees through: no guard, no mate, no binoculars and no drone. Rounds fly on as if it weren't there.
##
## It's made of a few puffs that spread from where it went off, as far as walls let them.

const GROWS_SECONDS: float = 1.5
const SECONDS: float = 30.0
## At the end it gets thinner for so long. Halfway through that, everybody sees again.
const THINS_SECONDS: float = 6.0
const PUFF_M: float = 1.9
## Rings of puffs: how many, how far out, and how high.
const RINGS: Array[Vector3] = [Vector3(1.0, 0.0, 1.0), Vector3(8.0, 2.7, 1.1), Vector3(4.0, 1.4, 2.5)]
## None of it gets any further than this.
const REACH_M: float = 4.8
const OFF_WALLS_M: float = 0.4
## Whoever is this deep in it sees nothing else.
const DEEP_M: float = 0.6
## Its edges are thin, so every puff is drawn more than once, and larger than it hides.
const COPIES: int = 2
const DRAWN: float = 2.7
const HISSES_WITHIN_M: float = 24.0
const WORLD: int = 1

static var _all: Array[SmokeCloud] = []

## Where each puff ends up, seen from here.
var _puffs: PackedVector3Array = []
## How high the ground is below each of them.
var _grounds: PackedFloat32Array = []
## How far each picture is from the middle of its puff.
var _strays: PackedVector3Array = []
var _seconds: float = 0.0


static func add(to: Node, at: Vector3) -> void:
	var cloud: SmokeCloud = SmokeCloud.new()
	to.add_child(cloud)
	cloud.global_position = at
	cloud._spread_out()


## Whether nobody there can see what's at the other end.
static func hides(from: Vector3, to: Vector3) -> bool:
	return _all.any(func(cloud: SmokeCloud) -> bool: return cloud._is_between(from, to))


## How little somebody with their eyes here can see, from 0 to 1.
static func thickness_at(point: Vector3) -> float:
	var most: float = 0.0
	for cloud: SmokeCloud in _all:
		most = maxf(most, cloud._thickness_at(point))
	return most


func _init() -> void:
	add_to_group("smoke")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = QuadMesh.new()
	material_override = preload("res://look/smoke.tres")


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _spread_out() -> void:
	for ring: Vector3 in RINGS:
		for i: int in int(ring.x):
			var way: Vector3 = Vector3(0.0, ring.z, ring.y).rotated(Vector3.UP, TAU * i / ring.x)
			var wall: Dictionary = _between(global_position, global_position + way)
			_puffs.append(way if not wall else way.limit_length(maxf(global_position.distance_to(wall["position"]) - OFF_WALLS_M, 0.0)))
			var ground: Dictionary = _between(global_position + _puffs[-1], global_position + _puffs[-1] + Vector3.DOWN * REACH_M)
			_grounds.append((ground["position"] as Vector3).y - global_position.y if ground else -REACH_M)
	multimesh.instance_count = _puffs.size() * COPIES
	for i: int in multimesh.instance_count:
		_strays.append(Vector3(randf_range(-0.7, 0.7), randf_range(-0.5, 0.4), randf_range(-0.7, 0.7)))
	custom_aabb = AABB(-Vector3.ONE * REACH_M * 1.5, Vector3.ONE * REACH_M * 3.0)
	_show()
	var can: MeshInstance3D = MeshInstance3D.new()
	can.mesh = Prop.mesh_of(Grenade.MODELS[&"smoke"])
	can.rotation = Vector3(0.0, randf() * TAU, PI / 2.0)
	add_child(can)
	Sounds.play(self, &"smoke_pop", global_position, 0.0, 6.0)
	Sounds.loop(self, &"smoke_hiss", HISSES_WITHIN_M)


## How much of it has come out by now, and how much is still there, both from 0 to 1.
func _out() -> float:
	return 1.0 - pow(1.0 - minf(_seconds / GROWS_SECONDS, 1.0), 3.0)


func _left() -> float:
	return clampf((SECONDS - _seconds) / THINS_SECONDS, 0.0, 1.0)


func _is_between(from: Vector3, to: Vector3) -> bool:
	if _left() < 0.5 or global_position.distance_to(Geometry3D.get_closest_point_to_segment(global_position, from, to)) > REACH_M:
		return false
	var out: float = _out()
	for puff: Vector3 in _puffs:
		var middle: Vector3 = global_position + puff * out
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(middle, from, to)
		if closest.distance_to(middle) < PUFF_M * out and not _between(middle, closest):
			return true
	return false


func _thickness_at(point: Vector3) -> float:
	var most: float = 0.0
	if global_position.distance_to(point) < REACH_M:
		var out: float = _out()
		for puff: Vector3 in _puffs:
			var middle: Vector3 = global_position + puff * out
			var here: float = minf((PUFF_M * out - middle.distance_to(point)) / DEEP_M, 1.0)
			if here > most and not _between(middle, point):
				most = here
	return most * _left()


## The wall in between, if there is one.
func _between(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD))


func _physics_process(delta: float) -> void:
	_seconds += delta
	if _seconds > SECONDS:
		queue_free()


func _process(_delta: float) -> void:
	_show()


## It churns a little, and turns while it gets old.
func _show() -> void:
	var out: float = _out()
	var fade: float = _left() * lerpf(1.0, 0.8, _seconds / SECONDS)
	for i: int in _strays.size():
		var phase: float = i * 2.4
		var sway: Vector3 = Vector3(sin(_seconds * 0.5 + phase), sin(_seconds * 0.7 + phase * 1.7) * 0.6, cos(_seconds * 0.6 + phase)) * 0.18
		var at: Vector3 = (_puffs[i / COPIES] + _strays[i] + sway) * out
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * PUFF_M * DRAWN * maxf(out, 0.05)), at))
		multimesh.set_instance_color(i, Color(fposmod(phase * 0.37, 1.0), at.y - _grounds[i / COPIES], 1.0, fade))
