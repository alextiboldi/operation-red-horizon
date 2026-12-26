class_name RoomCase
extends TestCase
## Milestone 7: a room and its pages, joined by lines that are as slow as the internet. All of them live side by side in
## one process here.

const TRIP_SECONDS: float = 0.075
## The room is in the middle of the lane, and its pages are around it, too far away to hear or see each other.
const PLACES: Array[Vector3] = [Vector3(-180.0, 0.0, -270.0), Vector3(180.0, 0.0, -270.0), Vector3(-180.0, 0.0, 270.0), Vector3(180.0, 0.0, 270.0)]

var room: Room
var pages: Array[Page] = []


## One end of a connection in which everything takes a while, and not always equally long.
class SlowLine:
	extends Line

	var other: SlowLine
	var is_cut: bool = false
	var why: int = 0
	var _on_the_way: Array[Array] = []

	func send(message: PackedByteArray) -> void:
		if not is_cut:
			var last: int = other._on_the_way[-1][0] if other._on_the_way else 0
			var trip: int = roundi(TRIP_SECONDS * 60.0) + randi_range(0, 2)
			other._on_the_way.append([maxi(Engine.get_physics_frames() + trip, last), message])

	func has_next() -> bool:
		return not _on_the_way.is_empty() and _on_the_way[0][0] <= Engine.get_physics_frames()

	func next() -> PackedByteArray:
		return _on_the_way.pop_front()[1]

	func is_open() -> bool:
		return not is_cut

	func is_closed() -> bool:
		return is_cut

	func hang_up(because: int) -> void:
		is_cut = true
		other.is_cut = true
		other.why = because

	func closed_because() -> int:
		return why

	func poll() -> void:
		pass


## What main.gd is for a real page, without a screen.
class Page:
	extends Node3D

	var guest: Guest = Guest.new()
	var own: Operator
	var took_over: int = 0
	var report: Mission.Report
	var lines: Array[String] = []
	var calls: Array[String] = []
	var called_at: Vector3

	func _ready() -> void:
		add_child(guest)
		guest.took_over.connect(func(operator: Operator, _yaw: float) -> void:
			own = operator
			took_over += 1)
		guest.ended.connect(func(how: Mission.Report) -> void: report = how)
		guest.stage_changed.connect(func() -> void:
			guest.stage.prepared.connect(func() -> void:
				guest.stage.squad.said.connect(func(_who: Operator, line: String) -> void: lines.append(line))
				guest.stage.squad.called.connect(func(who: Operator, what: String, at: Vector3) -> void:
					calls.append("%s: %s" % [who.call_sign, what])
					called_at = at)))


func open_room() -> void:
	room = Room.new()
	room.code = "TESTS"
	add_child(room)


func join() -> Page:
	var page: Page = Page.new()
	page.position = PLACES[pages.size()]
	add_child(page)
	pages.append(page)
	var here: SlowLine = SlowLine.new()
	var there: SlowLine = SlowLine.new()
	here.other = there
	there.other = here
	room.let_in(there)
	page.guest.join(here)
	return page


## One after the other, so the first page is the host.
func fill_a_room(people: int) -> void:
	open_room()
	for i: int in people:
		var page: Page = join()
		await until(func() -> bool: return page.guest.number >= 0, 3.0)


## So many people in the briefing, on foot into the forest at noon.
func meet_in_the_briefing(people: int) -> void:
	await fill_a_room(people)
	pages[0].guest.plan.moment = 1
	pages[0].guest.propose()
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.guest.stage and page.guest.stage.is_prepared), 30.0)


## The same with everyone at the controls.
func begin_a_mission(people: int) -> void:
	await meet_in_the_briefing(people)
	await set_out()


func set_out() -> void:
	for page: Page in pages:
		page.guest.say_ready(true)
	await until(func() -> bool: return pages.all(func(page: Page) -> bool: return page.own != null), 5.0)
	expect(pages.all(func(page: Page) -> bool: return page.own != null), "not everybody got to play")


## How much someone's speed changed in one tick, in metres per second.
func jump_at(places: PackedVector3Array, tick: int) -> float:
	return (places[tick] - 2.0 * places[tick - 1] + places[tick - 2]).length() * 60.0


## Where someone is, seen from their own stage.
func place_of(stage: Stage, index: int) -> Vector3:
	return stage.to_local(stage.squad.minds[index].operator.global_position)


func stages() -> Array[Stage]:
	var all: Array[Stage] = [room.stage]
	for page: Page in pages:
		all.append(page.guest.stage)
	return all


func state_of(roster: Roster, index: int) -> HealthComponent.State:
	return roster.people[index].health.state


## How far a page is off with where someone is.
func gap(page: Page, index: int) -> float:
	return page.guest.stage.to_local(page.guest.roster.people[index].global_position).distance_to(room.stage.to_local(room.roster.people[index].global_position))


## No guard does anything any more, so that whatever happens is up to the test.
func calm_down() -> void:
	for i: int in range(4, room.roster.people.size()):
		room.roster.mind_of(i).path.stop()
		room.roster.mind_of(i).process_mode = Node.PROCESS_MODE_DISABLED


func kill(index: int) -> void:
	room.roster.people[index].health.take_damage(INF)
	room.roster.people[index].health.bleed_out_left = 0.01


var _placed: int = 0


## Puts the next guard this far from someone in the squad, in plain sight, looking away. Returns which one.
func place_guard(from: int, away_m: float) -> int:
	_placed += 1
	var guard: Operator = room.roster.people[3 + _placed]
	var one: Operator = room.roster.people[from]
	for i: int in 48:
		var way: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0 + from * 0.9) * (away_m + i / 16 * 1.5)
		var place: Vector3 = room.stage.squad.minds[from].path.nearest_to(one.global_position + way)
		var is_free: bool = range(4, 3 + _placed).all(func(other: int) -> bool: return room.roster.people[other].global_position.distance_to(place) > 2.0)
		if is_free and absf(place.distance_to(one.global_position) - away_m) < 4.0 and one.is_clear(one.sight().origin, place + Vector3.UP * 1.6) and one.is_clear(one.sight().origin, place + Vector3.UP * 0.9):
			guard.put_at(place, place + way * 10.0)
			return 3 + _placed
	expect(false, "there's no place for a guard")
	return 3 + _placed


## Someone aims at a guard they see on their page, and fires once.
func shoot(page: Page, guard: int) -> void:
	page.own.aiming = true
	for tick: int in 60:
		page.own.aim_at = page.guest.roster.people[guard].body.head()
		await get_tree().physics_frame
	page.own.trigger = true
	await wait(0.1)
	page.own.trigger = false
	page.own.aiming = false
