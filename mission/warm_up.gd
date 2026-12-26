class_name WarmUp
extends Node3D
## Draws everything once, in the light of a lamp and out of it, while something else covers the screen. A browser only
## translates a shader when it's drawn with for the first time, and prepares a sound when it's first played. Both take
## long enough to notice in a firefight.

signal went_on(share: float)

## High up, where nothing else is in view.
const PLACE: Vector3 = Vector3(0.0, 180.0, 0.0)
const PER_ROW: int = 20
const APART_M: float = 0.05
const AHEAD_M: float = 1.5
const LAMP_M: float = 1.2
## What takes long is drawing them, so a few per frame is enough.
const PER_FRAME: int = 5
const WORKS_FOR_MSEC: int = 25

## What isn't in a level from the start.
const LATER: Array[String] = ["res://weapons/bullet.tscn", "res://player/player.tscn"]
const LATER_PROPS: Array[String] = ["truck", "helicopter", "breaching_charge"]

var _samples: Dictionary[String, GeometryInstance3D] = {}


## Looks through everything below a node for something to draw that it hasn't got yet, and returns how much it has.
func collect(root: Node) -> int:
	for thing: Node in [root] + root.find_children("*", "GeometryInstance3D", true, false):
		if thing is MeshInstance3D and (thing as MeshInstance3D).mesh and not (thing as MeshInstance3D).skin:
			var one: MeshInstance3D = thing
			for surface: int in one.mesh.get_surface_count():
				var paint: Material = one.get_active_material(surface)
				if paint and _is_new(paint, "one"):
					_samples[_key(paint, "one")] = _sample_of(one.mesh, paint)
		elif thing is MultiMeshInstance3D and (thing as MultiMeshInstance3D).multimesh.mesh:
			var many: MultiMeshInstance3D = thing
			for surface: int in many.multimesh.mesh.get_surface_count():
				var paint: Material = many.material_override if many.material_override else many.multimesh.mesh.surface_get_material(surface)
				if paint and _is_new(paint, "many"):
					_samples[_key(paint, "many")] = _samples_of(many.multimesh, paint)
	return _samples.size()


## Everything the browser will have to draw or play in this mission.
func collect_all(stage: Node) -> void:
	collect(stage)
	for path: String in LATER:
		var one: Node = (load(path) as PackedScene).instantiate()
		collect(one)
		one.free()
	# The player can still pick another weapon.
	for weapon: StringName in Gunsmith.WEAPONS:
		var one: Node = Gunsmith.assemble(Gunsmith.build(weapon, Gunsmith.parts_for(weapon)))
		collect(one)
		one.free()
	for name_: String in LATER_PROPS:
		var one: Node = Prop.create(name_)
		collect(one)
		one.free()


## Shows a few at a time, so the page stays alive.
func run() -> void:
	var before: Camera3D = get_viewport().get_camera_3d()
	var camera: Camera3D = Camera3D.new()
	camera.near = 0.02
	add_child(camera)
	camera.global_position = PLACE
	camera.make_current()
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.omni_range = LAMP_M
	add_child(lamp)
	lamp.global_position = PLACE + Vector3(-LAMP_M - 0.2, 0.0, -AHEAD_M)
	var shown: Array[Node] = [camera, lamp]
	var keys: Array[String] = _samples.keys()
	for i: int in keys.size():
		for side: float in [-1.0, 1.0] as Array[float]:
			var sample: GeometryInstance3D = _samples[keys[i]].duplicate()
			add_child(sample)
			sample.global_position = PLACE + Vector3(side * (0.35 + APART_M * (i % PER_ROW)), 0.4 - APART_M * (i / PER_ROW), -AHEAD_M)
			shown.append(sample)
		if i % PER_FRAME == PER_FRAME - 1:
			await _next_frame()
			went_on.emit(float(i) / keys.size())
	await _next_frame()
	await _next_frame()
	for one: Node in shown:
		one.queue_free()
	for sample: GeometryInstance3D in _samples.values():
		sample.free()
	_samples.clear()
	if is_instance_valid(before):
		before.make_current()


## Hands every recording to the browser, which would otherwise unpack each one when it's first heard.
func load_sounds() -> void:
	var began: int = Time.get_ticks_msec()
	for stream: AudioStream in Sounds.all():
		if stream.can_be_sampled() and not AudioServer.is_stream_registered_as_sample(stream):
			AudioServer.register_stream_as_sample(stream)
		if Time.get_ticks_msec() - began > WORKS_FOR_MSEC:
			await _next_frame()
			began = Time.get_ticks_msec()


func _exit_tree() -> void:
	for sample: GeometryInstance3D in _samples.values():
		sample.free()
	_samples.clear()


func _next_frame() -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw


func _is_new(paint: Material, how: String) -> bool:
	return _key(paint, how) not in _samples


func _key(paint: Material, how: String) -> String:
	return how + str(paint.get_instance_id())


func _sample_of(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var sample: MeshInstance3D = MeshInstance3D.new()
	sample.mesh = mesh
	sample.material_override = paint
	sample.scale = Vector3.ONE * APART_M * 0.5 / maxf(mesh.get_aabb().get_longest_axis_size(), 0.01)
	return sample


func _samples_of(like: MultiMesh, paint: Material) -> MultiMeshInstance3D:
	var few: MultiMesh = MultiMesh.new()
	few.transform_format = like.transform_format
	few.use_colors = like.use_colors
	few.use_custom_data = like.use_custom_data
	few.mesh = like.mesh
	few.instance_count = 1
	few.set_instance_transform(0, Transform3D())
	if few.use_colors:
		few.set_instance_color(0, Color.WHITE)
	var sample: MultiMeshInstance3D = MultiMeshInstance3D.new()
	sample.multimesh = few
	sample.material_override = paint
	sample.scale = Vector3.ONE * APART_M * 0.5 / maxf(like.mesh.get_aabb().get_longest_axis_size(), 0.01)
	return sample
