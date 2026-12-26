class_name Stage
extends Node3D
## Everything one mission needs, from the scenery to the score. It knows nothing about a player, a screen or a menu.

signal prepared
## The level had to be downloaded, and didn't arrive.
signal failed
## The squad is out of its vehicle, and the mission counts from here.
signal deployed

const CLIMATE: PackedScene = preload("res://world/climate.tscn")
const EFFECTS: PackedScene = preload("res://world/effects.tscn")
const SQUAD: PackedScene = preload("res://squad/squad.tscn")
const LEVEL: String = "res://world/levels/%s.tscn"
## Next to the page. `uv run tools/web.py build` puts one there for every level but the first.
const PACK: String = "zones/%s.pck"
## A day lasts two hours, so a long mission can begin at dusk and end in the dark.
const HOURS_PER_MINUTE: float = 0.2
const PHOTO_PIXELS: int = 1024
## The map shows floors from closer up.
const FLOOR_PIXELS_PER_M: float = 14.0
## The share of the work that's done once the level is there, and once it stands, for the bar.
const FETCHED_SHARE: float = 0.2
const LEVEL_SHARE: float = 0.45
## A download that stands still for so long has failed.
const PATIENCE_SECONDS: float = 15.0
const LOOKS_EVERY_SECONDS: float = 0.25

## Several people play here together.
var is_shared: bool = false
## A server decides what happens here, and this only shows it.
var is_told: bool = false
## Which level this is, by its file in world/levels/.
var level_name: StringName
var climate: Climate
var level: Level
var squad: Squad
var mortar: Mortar
## There's none where people only practise.
var mission: Mission
var arrival: Arrival
var overview: Overview
## The level from straight above, as wide as `level.size_m`. Null where nothing can be drawn.
var photo: Texture2D
var is_prepared: bool = false
var has_failed: bool = false
## From 0 to 1.
var readiness: float = 0.0


## Builds the level and gets everything ready to be drawn. That takes a few seconds, but never blocks for long.
func prepare(level_name_: StringName) -> void:
	level_name = level_name_
	climate = CLIMATE.instantiate()
	add_child(climate)
	add_child(EFFECTS.instantiate())
	overview = Overview.new()
	overview.far = 500.0
	overview.fov = 48.0
	add_child(overview)
	overview.make_current()
	if not ResourceLoader.exists(LEVEL % level_name) and not await _fetch():
		has_failed = true
		failed.emit()
		return
	level = (load(LEVEL % level_name) as PackedScene).instantiate()
	overview.from = level.seen_from
	overview.toward = level.seen_toward
	climate.wind = level.wind
	climate.view.haze = level.haze
	climate.view.zenith = level.zenith
	climate.view.city = level.city
	climate.view.skyline = level.skyline
	climate.view.smog = level.smog
	climate.snows = Region.place_of(level_name).is_snowy
	add_child(level)
	if not level.is_laid_out:
		await level.laid_out
	readiness = LEVEL_SHARE
	squad = SQUAD.instantiate()
	add_child(squad)
	squad.stand_by()
	mortar = Mortar.new()
	add_child(mortar)
	var warm_up: WarmUp = WarmUp.new()
	add_child(warm_up)
	warm_up.went_on.connect(func(share: float) -> void: readiness = lerpf(LEVEL_SHARE, 0.9, share))
	warm_up.collect_all(self)
	await warm_up.run()
	await _take_photo()
	if photo:
		await overview.stand_behind(squad)
	await warm_up.load_sounds()
	warm_up.queue_free()
	await _find_the_way()
	readiness = 1.0
	is_prepared = true
	prepared.emit()


## Downloads the level. Returns whether that worked. Everywhere but in a browser there's nothing to download.
func _fetch() -> bool:
	if not OS.has_feature("web"):
		return false
	var request: HTTPRequest = HTTPRequest.new()
	# In a browser this folder is memory. The browser itself keeps what it downloaded for the next visit.
	request.download_file = "/tmp/%s.pck" % level_name
	add_child(request)
	var answer: Array[int] = []
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void: answer.assign([result, code]))
	request.request(str(JavaScriptBridge.eval("new URL('%s', document.baseURI).href" % (PACK % level_name))))
	# A clock of its own, so that it stops when this stage goes.
	var clock: Timer = Timer.new()
	add_child(clock)
	clock.start(LOOKS_EVERY_SECONDS)
	var bytes: int = 0
	var idle_seconds: float = 0.0
	while answer.is_empty() and idle_seconds < PATIENCE_SECONDS:
		await clock.timeout
		idle_seconds = idle_seconds + LOOKS_EVERY_SECONDS if request.get_downloaded_bytes() == bytes else 0.0
		bytes = request.get_downloaded_bytes()
		readiness = FETCHED_SHARE * clampf(float(bytes) / maxi(request.get_body_size(), 1), 0.0, 1.0)
	clock.queue_free()
	return (answer == ([HTTPRequest.RESULT_SUCCESS, HTTPClient.RESPONSE_OK] as Array[int])
			and ProjectSettings.load_resource_pack(request.download_file))


## Without a browser, the walking map gets ready in the background, and until then everybody would be sent to the middle
## of the world.
func _find_the_way() -> void:
	var path: Pathfinder = squad.mates[0].path
	var entry: Vector3 = to_global(level.entries.values()[0][-1])
	while path.nearest_to(entry).distance_to(entry) > Arrival.CAMERA_BEHIND.length():
		await get_tree().physics_frame


## The time of day and the weather, for as long as the squad hasn't left.
func set_moment(hour: float, rain: float, fog: float) -> void:
	climate.hour = hour
	climate.rain = rain
	climate.fog = fog
	climate.direction_to_light = Climate.light_from(hour)


## Sends the squad in.
func deploy(kind: Arrival.Kind) -> void:
	climate.hours_per_minute = 0.0 if level.is_training else HOURS_PER_MINUTE
	arrival = Arrival.new()
	arrival.squad = squad
	arrival.kind = kind
	arrival.way = level.entries[kind]
	arrival.finished.connect(_on_arrived)
	add_child(arrival)
	arrival.begin()


func _on_arrived() -> void:
	if level.is_training:
		# There's always more of everything, and nobody gets hurt here, whatever they do with the mortar.
		for one: Operator in squad.everyone():
			one.fired.connect(func(_kick: Vector2) -> void: one.weapon.fill_up())
			one.threw.connect(func(kind: StringName, _from: Vector3, _velocity: Vector3) -> void: one.pack[kind] += 1)
			one.bag.used.connect(func(_by: Operator) -> void: one.charges += 1)
			one.drone.hatch.used.connect(func(_by: Operator) -> void: one.drone.spares += 1)
			one.health.is_safe = true
		deployed.emit()
		return
	mission = Mission.new()
	mission.is_shared = is_shared
	mission.is_told = is_told
	mission.squad = squad
	mission.objectives = level.objectives
	mission.extraction = level.extraction
	add_child(mission)
	deployed.emit()


## At noon and without a cloud, whatever the weather will be. Every floor gets a photo of its own, from right below what's
## above it.
func _take_photo() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var before: Array[float] = [climate.hour, climate.rain, climate.fog]
	set_moment(10.5, 0.0, 0.0)
	climate.view.redraw()
	photo = await _seen_from_above(Vector3.UP * 90.0, level.photo_m, PHOTO_PIXELS)
	# The roofs that these photos leave out would still darken the rooms. Without any shadow, every shader would have to be
	# compiled once more.
	var sun: DirectionalLight3D = climate.view.get_node("Light")
	sun.shadow_opacity = 0.01
	for one: Floor in level.floors:
		var middle: Vector2 = one.area.get_center()
		one.photo = await _seen_from_above(Vector3(middle.x, one.top_m, middle.y), one.area.size.x, roundi(one.area.size.x * FLOOR_PIXELS_PER_M))
	sun.shadow_opacity = 1.0
	set_moment(before[0], before[1], before[2])
	climate.view.redraw()


func _seen_from_above(from: Vector3, wide_m: float, pixels: int) -> Texture2D:
	var view: SubViewport = SubViewport.new()
	view.size = Vector2i.ONE * pixels
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = wide_m
	camera.far = 300.0
	# Ground that's cut open is solid. Without this, the sky below it would show through.
	camera.environment = (climate.view.get_node("WorldEnvironment") as WorldEnvironment).environment.duplicate()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	view.add_child(camera)
	add_child(view)
	camera.global_position = to_global(from)
	camera.rotation.x = -PI / 2.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture: Image = view.get_texture().get_image()
	view.queue_free()
	return ImageTexture.create_from_image(picture) if picture else null
