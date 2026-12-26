class_name PlayerController
extends Node
## Steers one operator with the keyboard and mouse, and shows the world from its shoulder, through its binoculars,
## from its drone, or from somebody else's helmet.

## The player has picked this guard for a sync shot, or changed their mind.
signal marked(guard: Operator)
## The drone can't do what they ask for, and this is why.
signal refused(what: String, why: String)
## The player wants to go on as the one whose helmet camera they look through.
signal stepped_over(to: SquadMate)
## The map is open now, or closed again. Until then, the mouse belongs to it.
signal map_turned

## Radians per pixel of mouse travel, over the shoulder. Zooming in slows it down to match.
const LOOK_SPEED: float = 0.002
## How far up and down it can look, in radians. Lying down, wounded or not, leaves less room.
const MAX_PITCH: float = 1.2
const MAX_PITCH_LYING: float = 0.5
const PITCH_BACK_SPEED: float = 2.0
const ZOOMS_PER_SECOND: float = 6.0
## Share of the usual speed with binoculars at the eyes.
const SPOTTING_PACE: float = 0.4
## How far from the middle of the picture something gets tagged, through binoculars and from the drone.
const BINOCULARS_ANGLE: float = deg_to_rad(2.0)
const DRONE_ANGLE: float = deg_to_rad(6.0)
## How far from the crosshair someone can be to get marked for a sync shot, without zooming in.
const MARK_ANGLE: float = deg_to_rad(5.0)
## The same through a helmet camera, which nobody can point at them.
const MARK_ANGLE_WATCHING: float = deg_to_rad(20.0)
## An explosion further away than this doesn't shake the view.
const SHAKEN_WITHIN_M: float = 45.0
## A shot that lands further than this from the crosshair hit something in between.
const OFF_TARGET_M: float = 0.5
const PICKS: Array[StringName] = [&"pick_1", &"pick_2", &"pick_3"]
## Whoever is told to look at the sky looks that way, at something this far off.
const SKY_M: float = 100.0
## An order at a mark is meant for it if the middle of the view isn't further off than this.
const MARK_DEGREES: float = 3.0
## Holding the drone's key for this long calls it home. A tap takes the controls, or lets go of them.
const CALLS_HOME_SECONDS: float = 0.5
## A key that does one thing for a tap and another when it's held takes anything shorter than this for a tap.
const TAP_SECONDS: float = 0.25

@export var operator: Operator
## The squad it leads, if any.
@export var squad: Squad
## The mortar it can call, if any.
var mortar: Mortar
## The room where the squad really is, for someone who plays with friends. Orders go there instead.
var link: Guest

## Looking through the binoculars.
var is_spotting: bool = false
var is_reading_map: bool = false:
	set(value):
		is_reading_map = value
		map_turned.emit()
var night_vision: bool = false
var spotter: Spotter = Spotter.new()
var wheel: CommandWheel = CommandWheel.new()
var drone: Drone:
	get: return operator.drone
## Whose helmet camera the player looks through, or null.
var watched: SquadMate

var _watched_last: SquadMate
## How long the drone's key has been down, or -1 if that doesn't matter.
var _drone_key_seconds: float = -1.0
## The same for the key that sets off charges, and how many were in the pack when it was pressed.
var _charge_key_seconds: float = -1.0
var _charges_before: int = 0
## Crouching ends a sprint until the key is pressed again.
var _ducked: bool = false

@onready var rig: CameraRig = $CameraRig
## Shows what the drone sees, or somebody else.
@onready var remote: Camera3D = $Remote


func _ready() -> void:
	var climate: Climate = Climate.of(operator)
	# Whoever comes back from a menu, or goes on as somebody else, still has them on.
	night_vision = climate != null and climate.view != null and climate.view.night_vision
	operator.night_vision = night_vision
	operator.body.clear_the_view()
	operator.fired.connect(_on_fired)
	operator.threw.connect(func(kind: StringName, _from: Vector3, _velocity: Vector3) -> void:
		if kind == Grenade.LAUNCHED:
			_on_fired(Vector2(0.0, Operator.LAUNCHER_KICK)))
	for trouble: Signal in [operator.health.hurt, operator.health.went_down] as Array[Signal]:
		trouble.connect(let_go_of_drone)
		trouble.connect(stop_watching)
	drone.changed.connect(_on_drone_changed)
	for one: Operator in squad.everyone() if squad else [operator] as Array[Operator]:
		one.drone.marked.connect(_on_drone_marked)
	SignalBus.exploded.connect(_on_exploded)
	wheel.chosen.connect(_give)
	wheel.has = _has_any
	spotter.tagged.connect(func(_tag: Taggable) -> void: Beeper.play(self, &"tag", -6.0))
	if link:
		spotter.asks = true
		spotter.asked.connect(link.tag)
	if squad:
		squad.ordered.connect(func(_order: Squad.Order, _whom: SquadMate, _by: Operator, _at: Vector3) -> void: Beeper.play(self, &"order", -8.0))


## Turns the view to a direction, in radians. Up is positive.
func look(yaw: float, pitch: float) -> void:
	rig.rotation = Vector3(clampf(pitch, -MAX_PITCH, MAX_PITCH), yaw, 0.0)


func is_flying() -> bool:
	return drone.state == Drone.State.FLOWN


## Whether the player is somewhere else with their eyes and hands. Their operator stands still meanwhile.
func is_away() -> bool:
	return is_flying() or watched != null


## What the player looks through right now.
func camera() -> Camera3D:
	return remote if is_away() else rig.camera


## Whether it looks through a scope, which fills the whole view.
func is_scoped() -> bool:
	return operator.weapon.data.magnification > 1.0 and rig.aim >= 1.0 and not is_spotting and not is_away()


## Whether it looks through something that shows who's warm.
func sees_warmth() -> bool:
	return is_scoped() and operator.sees_warmth() or is_flying() and drone.has_thermal_camera()


## Where the next round or grenade would come down, or INF if their sights can't tell, or if that's nowhere.
func lands_at() -> Vector3:
	var eye: Transform3D = operator.sight()
	var weapon: WeaponComponent = operator.weapon
	var space: PhysicsDirectSpaceState3D = operator.get_world_3d().direct_space_state
	if operator.uses_launcher and not is_away() and not is_spotting:
		return Bullet.end_of(weapon.muzzle_at(eye), Grenade.launched_along(eye), weapon.own, space)
	if weapon.data.measures and is_scoped():
		return Bullet.end_of(eye.origin, (-eye.basis.z).rotated(eye.basis.x, weapon.data.elevation()) * weapon.data.muzzle_velocity, weapon.own, space)
	return Vector3.INF


## The point in the middle of what it looks through.
func looks_at() -> Vector3:
	if not is_away():
		return rig.looks_at
	var from: Vector3 = remote.global_position
	var to: Vector3 = from - remote.global_basis.z * CameraRig.FAR_M
	var found: Dictionary = drone.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, CameraRig.WORLD))
	return found["position"] if found else to


## The guard closest to the crosshair, if it's in view or tagged, or null.
func guard_in_sight() -> Operator:
	var from: Transform3D = camera().global_transform
	var best: Operator = null
	var smallest: float = MARK_ANGLE_WATCHING if watched else MARK_ANGLE * camera().fov / CameraRig.FOV
	for guard: Operator in get_tree().get_nodes_in_group(Operator.ENEMY):
		var angle: float = (-from.basis.z).angle_to(guard.middle() - from.origin)
		if angle < smallest and ((guard.get_node("Tag") as Taggable).is_tagged or _sees_past().call(from.origin, guard.middle())):
			best = guard
			smallest = angle
	return best


func toggle_night_vision() -> void:
	night_vision = not night_vision
	operator.night_vision = night_vision
	var climate: Climate = Climate.of(operator)
	if climate and climate.view:
		climate.view.night_vision = night_vision
	Beeper.play(self, &"night_vision_on" if night_vision else &"night_vision_off", -4.0)


## Asks for a strike on what it looks at, through binoculars or from the drone. Returns whether one is coming.
func call_mortar() -> bool:
	if not mortar or not (is_flying() or rig.zoom >= 1.0):
		return false
	var at: Vector3 = _ground_under(looks_at())
	return at != Vector3.INF and (link.call_mortar(at) if link else mortar.call_on(at))


## Whether anybody whom an order is for right now has one of these.
func _has_any(thing: StringName) -> bool:
	var others: Array[SquadMate] = squad.others_than(operator)
	return ([others[wheel.whom]] if wheel.whom >= 0 else others).any(func(mate: SquadMate) -> bool:
			return mate.operator.health.state == HealthComponent.State.UP and mate.operator.pack.get(thing, 0) > 0)


## An order to the squad, or to one of them, about the place it looks at.
func _give(order: Squad.Order) -> void:
	var whom: SquadMate = squad.others_than(operator)[wheel.whom] if wheel.whom >= 0 else null
	var at: Vector3 = _end_of_the_arrow() if order in [Squad.Order.LOOK, Squad.Order.ADVANCE] else _ground_under(looks_at())
	if order == Squad.Order.OPEN_FIRE:
		at = mark_there().target() if mark_there() else Vector3.INF
	if (order == Squad.Order.MOVE or order in Squad.THROWS) and at == Vector3.INF:
		Beeper.play(self, &"ui_back")
	elif link:
		link.order(order, at, whom)
	else:
		squad.give(order, at, whom, operator)


## What somebody would see to if they were sent to where the player looks, or null.
func task_there() -> Usable:
	var at: Vector3 = _ground_under(looks_at())
	return Usable.task_at(squad.minds[0].path.nearest_to(at), get_tree()) if at != Vector3.INF else null


## The mark in the middle of the view, as far as rounds fly and even if there's a wall in front of it, or null.
func mark_there() -> Taggable:
	var eye: Transform3D = camera().global_transform
	var best: Taggable = null
	var closest: float = deg_to_rad(MARK_DEGREES)
	for tag: Taggable in get_tree().get_nodes_in_group("taggables"):
		var off: float = (-eye.basis.z).angle_to(tag.target() - eye.origin)
		if tag.is_tagged and off < closest and tag.target().distance_to(eye.origin) < Bullet.RANGE_M:
			best = tag
			closest = off
	return best


## Whoever waits for it sets off, or only this one.
func go(whom: SquadMate = null) -> void:
	if not squad.minds.any(func(mind: SquadMate) -> bool: return mind.plan and mind.plan[0].waits and (not whom or mind == whom)):
		Beeper.play(self, &"ui_back")
	elif link:
		link.order(Squad.Order.GO, Vector3.INF, whom)
	else:
		squad.give(Squad.Order.GO, Vector3.INF, whom, operator)


func _end_of_the_arrow() -> Vector3:
	var from: Vector3 = camera().global_position
	var to: Vector3 = looks_at()
	return to if from.distance_to(to) < CameraRig.FAR_M - 1.0 else from + from.direction_to(to) * SKY_M


func _call_home() -> void:
	if link:
		let_go_of_drone()
		link.call_home()
	else:
		drone.come_home()


## Shows what this one sees, until the player lets go of the key or their own operator gets hit.
func watch(mate: SquadMate) -> void:
	if not mate or mate.operator.health.state == HealthComponent.State.DEAD:
		return
	let_go_of_drone()
	is_spotting = false
	_let_go()
	watched = mate
	_watched_last = mate
	mate.operator.body.clear_the_view()
	_show_remote()
	remote.make_current()
	Beeper.play(self, &"camera_on", -10.0)


func stop_watching() -> void:
	if watched:
		watched = null
		rig.camera.make_current()


## The last one they watched, or else the first who's still alive.
func _whom_to_watch() -> SquadMate:
	var others: Array[SquadMate] = squad.others_than(operator).filter(func(mate: SquadMate) -> bool: return mate.operator.health.state != HealthComponent.State.DEAD)
	return _watched_last if _watched_last in others else (others[0] if others else null)


## Whether the player could go on as the one they watch. With friends, everyone keeps their own.
func can_step_over() -> bool:
	return watched != null and not link and watched.is_able()


## Hands the keys over to the drone. Its operator stands still until the player lets go of it.
func fly() -> void:
	stop_watching()
	if drone.fly():
		is_spotting = false
		_let_go()
		_show_remote()
		Beeper.play(self, &"camera_on", -6.0)
	else:
		refused.emit("Drone", "Their jammer keeps it on the ground." if Jammer.covers(operator.global_position) else "The battery only lasts for the way home.")


## Uses the drone's speaker or its pulse. The speaker calls from the point in the middle of the picture, or from as far that
## way as it can.
func use_module() -> void:
	if drone.module not in Drone.COSTS:
		return
	var at: Vector3 = drone.global_position
	if drone.module == &"speaker":
		at = _ground_under(at.move_toward(looks_at(), Drone.CALLS_TO_M * 0.9))
	if not drone.may_use_module(at):
		Beeper.play(self, &"ui_back")
	elif link:
		link.use_module(at)
	else:
		drone.use_module(at)


## It stays up there, and the player is back with their operator.
func let_go_of_drone() -> void:
	if is_flying():
		drone.let_go()


## How far a movement of the mouse turns the view, in radians. The same movement turns it as far in a small window
## as on a large, sharp screen.
func turn_for(motion: InputEventMouseMotion) -> Vector2:
	return motion.screen_relative / DisplayServer.screen_get_scale() * LOOK_SPEED * Settings.look_speed * rig.camera.fov / CameraRig.FOV


## Whether something between the weapon and the crosshair, such as the edge of its own cover, would catch the shot.
func is_shot_blocked() -> bool:
	var eye: Transform3D = operator.sight()
	if not operator.weapon.has_room(eye):
		return true
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			eye.origin, operator.aim_at, Bullet.STOPPED_BY, operator.weapon.own)
	ray.collide_with_areas = true
	var found: Dictionary = operator.get_world_3d().direct_space_state.intersect_ray(ray)
	return not found.is_empty() and rig.looks_at.distance_to(found["position"]) > OFF_TARGET_M


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		# The keys may be let go of in the meantime, and nobody would hear about it.
		wheel.cancel()
		stop_watching()
		_drone_key_seconds = -1.0
		_charge_key_seconds = -1.0
		operator.break_off()


func _exit_tree() -> void:
	if is_instance_valid(operator) and operator.is_inside_tree():
		let_go_of_drone()
		operator.break_off()


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if is_reading_map and (motion or event is InputEventMouseButton and event.is_pressed()):
		return
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var turn: Vector2 = turn_for(motion)
		if wheel.is_open:
			wheel.flick(motion.screen_relative / DisplayServer.screen_get_scale())
		elif is_flying():
			drone.look(drone.rotation.y - turn.x, drone.pitch() - turn.y)
		elif not watched:
			look(rig.rotation.y - turn.x, rig.rotation.x - turn.y)
	elif squad and event.is_action_pressed("go"):
		go(squad.others_than(operator)[wheel.whom] if wheel.is_open and wheel.whom >= 0 else watched)
	elif event.is_action_pressed("night_vision"):
		toggle_night_vision()
	elif event.is_action_pressed("mortar"):
		call_mortar()
	elif event.is_action_pressed("drone"):
		_press_drone_key()
	elif event.is_action_released("drone"):
		_release_drone_key()
	elif squad and event.is_action_pressed("charge"):
		_charge_key_seconds = 0.0
		_charges_before = operator.charges
	elif squad and event.is_action_released("charge"):
		_release_charge_key()
	elif squad and event.is_action_pressed("command"):
		wheel.open()
	elif wheel.is_open and event.is_action_released("command"):
		wheel.close()
	elif wheel.is_open and _picked_by(event) >= 0:
		wheel.pick(_picked_by(event))
	elif squad and event.is_action_pressed("helmet"):
		watch(_whom_to_watch())
	elif event.is_action_released("helmet"):
		stop_watching()
	elif watched and _picked_by(event) >= 0:
		watch(squad.others_than(operator)[_picked_by(event)])
	elif event.is_action_pressed("use") and can_step_over():
		stepped_over.emit(watched)
	elif squad and event.is_action_pressed("mark"):
		var guard: Operator = guard_in_sight()
		if guard and link:
			link.mark(guard)
		elif guard:
			squad.sync.mark(guard)
		if guard:
			marked.emit(guard)
	elif is_flying() and event.is_action_pressed("fire"):
		use_module()
	elif is_away():
		return
	elif event.is_action_pressed("binoculars") and is_scoped():
		operator.weapon.zoom()
	elif event.is_action_pressed("binoculars"):
		is_spotting = not is_spotting
	elif event.is_action_pressed("sprint"):
		_ducked = false
	elif event.is_action_pressed("crouch"):
		_toggle(Operator.Stance.CROUCH)
	elif event.is_action_pressed("prone"):
		_toggle(Operator.Stance.PRONE)
	elif event.is_action_pressed("first_aid"):
		_press_first_aid_key()
	elif event.is_action_released("first_aid"):
		operator.treats = false
	elif event.is_action_pressed("smoke"):
		throw(&"smoke")
	elif event.is_action_pressed("flash"):
		throw(&"flash")
	elif event.is_action_pressed("reload"):
		operator.reload()
	elif event.is_action_pressed("weapon_1") and operator.weapon == operator.weapons[0]:
		operator.switch_launcher()
	elif event.is_action_pressed("weapon_1"):
		operator.equip(0)
	elif event.is_action_pressed("weapon_2"):
		operator.equip(1)
	elif event.is_action_pressed("swap_shoulder"):
		rig.shoulder = -rig.shoulder


## Whose number was just pressed, or -1.
func _picked_by(event: InputEvent) -> int:
	return PICKS.find_custom(func(action: StringName) -> bool: return event.is_action_pressed(action))


## Up it goes. Once it's in the air, only time tells a tap from holding the key.
func _press_drone_key() -> void:
	if not drone.is_along:
		refused.emit("Drone", "They shot it down." if drone.state == Drone.State.LOST else "You have none with you.")
	elif drone.state != Drone.State.PACKED:
		_drone_key_seconds = 0.0
	elif drone.charge >= Drone.LOWEST_BATTERY_TO_START:
		fly()
	elif drone.takes_battery():
		operator.changes_battery = true
	else:
		refused.emit("Drone", "The battery is empty, and there's no spare one.")


func _press_first_aid_key() -> void:
	if operator.pack.get(&"first_aid", 0) == 0:
		refused.emit("First aid", "You have no kit with you.")
	elif not operator.health.is_hurt():
		refused.emit("First aid", "You don't need it.")
	else:
		operator.treats = true


## To the point in the middle of the picture, or as far that way as anybody can.
func throw(kind: StringName) -> void:
	var from: Vector3 = operator.global_position
	var at: Vector3 = rig.looks_at
	if from.distance_to(at) > Grenade.REACH_M:
		at = _ground_under(rig.camera.global_position.move_toward(at, Grenade.REACH_M * 0.9))
	if operator.pack.get(kind, 0) == 0:
		refused.emit(Stock.THINGS[kind].title, "You have none with you.")
	elif not operator.throw_at(kind, at):
		Beeper.play(self, &"ui_back")


## A tap sets off whatever lies there.
func _release_charge_key() -> void:
	operator.lays = false
	if _charge_key_seconds >= 0.0 and _charge_key_seconds <= TAP_SECONDS:
		if squad.charges_of(operator).is_empty():
			refused.emit("Charges", "Hold %s to lay one first." % Settings.key_name(&"charge") if operator.charges > 0 else "None on the ground, and none with you.")
		elif link:
			link.set_off()
		else:
			squad.set_off(operator)
	_charge_key_seconds = -1.0


## Whoever holds it longer kneels down and lays one, until it's done or they let go.
func _hold_charge_key(delta: float) -> void:
	_charge_key_seconds += delta
	if operator.charges < _charges_before or is_away():
		operator.lays = false
	elif _charge_key_seconds > TAP_SECONDS and operator.charges > 0:
		operator.lays = true
	elif _charge_key_seconds > TAP_SECONDS:
		_charge_key_seconds = -1.0
		refused.emit("Charges", "None left.")


func _release_drone_key() -> void:
	operator.changes_battery = false
	if _drone_key_seconds < 0.0:
		return
	_drone_key_seconds = -1.0
	if is_flying():
		let_go_of_drone()
	else:
		fly()


func _physics_process(_delta: float) -> void:
	var keys: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if is_flying():
		drone.steer(Vector3(keys.x, Input.get_axis("drone_down", "drone_up"), keys.y))
	if is_away():
		return
	operator.sprint = Input.is_action_pressed("sprint") and not _ducked
	if operator.sprint or Input.is_action_pressed("aim") or operator.uses_whole_body():
		is_spotting = false
	operator.move = Vector3(keys.x, 0.0, keys.y).rotated(Vector3.UP, rig.rotation.y) * (SPOTTING_PACE if is_spotting else 1.0)
	operator.aiming = Input.is_action_pressed("aim") and not is_reading_map
	operator.trigger = Input.is_action_pressed("fire") and not is_spotting and not is_reading_map
	operator.use = Input.is_action_pressed("use")
	operator.lean = Input.get_axis("lean_left", "lean_right")


func _process(delta: float) -> void:
	# A launcher has no sights to look through, only a mark where the grenade comes down.
	var is_at_the_sights: bool = operator.is_at_the_sights() and not operator.uses_launcher
	rig.aim = move_toward(rig.aim, float(is_at_the_sights or is_spotting), delta / operator.weapon.data.raise_seconds(night_vision))
	rig.zoom = move_toward(rig.zoom, float(is_spotting and rig.aim >= 1.0), ZOOMS_PER_SECOND * delta)
	if _drone_key_seconds >= 0.0:
		_drone_key_seconds += delta
		if _drone_key_seconds >= CALLS_HOME_SECONDS:
			_drone_key_seconds = -1.0
			_call_home()
	if _charge_key_seconds >= 0.0:
		_hold_charge_key(delta)
	if watched and watched.operator.health.state == HealthComponent.State.DEAD:
		stop_watching()
	if is_away():
		_show_remote()
	if is_flying():
		spotter.look(remote, DRONE_ANGLE, _sees_past(), delta)
	elif rig.zoom >= 1.0:
		spotter.look(rig.camera, BINOCULARS_ANGLE, _sees_past(), delta)
	if operator.stance == Operator.Stance.PRONE or operator.health.state != HealthComponent.State.UP:
		var limit: float = clampf(rig.rotation.x, -MAX_PITCH_LYING, MAX_PITCH_LYING)
		rig.rotation.x = move_toward(rig.rotation.x, limit, PITCH_BACK_SPEED * delta)
	rig.place(operator, delta)
	operator.weapon.show_from_behind(is_scoped())
	var climate: Climate = Climate.of(operator)
	if climate and climate.view:
		climate.view.shows_warmth = sees_warmth()
	operator.aim_at = rig.crosshair_point(operator)


func _show_remote() -> void:
	remote.global_transform = watched.operator.sight(true) if watched else drone.sight(true)


## Tells whether nothing is in between two points, for whatever the player looks through.
func _sees_past() -> Callable:
	if watched:
		return watched.operator.sees_past
	return drone.sees_past if is_flying() else operator.sees_past


func _on_drone_changed() -> void:
	if is_flying():
		remote.make_current()
	elif remote.is_current() and not watched:
		rig.camera.make_current()


func _on_drone_marked(_enemy: Operator) -> void:
	Beeper.play(self, &"tag", -6.0)


## Takes back every order that would hold by itself.
func _let_go() -> void:
	operator.move = Vector3.ZERO
	operator.sprint = false
	operator.aiming = false
	operator.trigger = false
	operator.use = false
	operator.treats = false
	operator.lean = 0.0


## Straight down from there, so an order that points at a wall sends them to its foot. INF for the sky.
func _ground_under(point: Vector3) -> Vector3:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			point.move_toward(camera().global_position, 0.5) + Vector3.UP * 0.2, point + Vector3.DOWN * CameraRig.FAR_M, CameraRig.WORLD)
	return operator.get_world_3d().direct_space_state.intersect_ray(ray).get("position", Vector3.INF)


func _toggle(stance: Operator.Stance) -> void:
	_ducked = true
	operator.take_stance(Operator.Stance.STAND if operator.stance == stance else stance)


func _on_exploded(at: Vector3, _radius: float) -> void:
	if Settings.camera_shake and not is_away():
		rig.shaken = maxf(rig.shaken, 1.0 - operator.global_position.distance_to(at) / SHAKEN_WITHIN_M)


## The view climbs with every shot and stays there. Pulling it back down is up to the player.
func _on_fired(kick: Vector2) -> void:
	look(rig.rotation.y + deg_to_rad(kick.x), rig.rotation.x + deg_to_rad(kick.y))
