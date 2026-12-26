class_name Wire
extends Object
## What a player's page and a room say to each other, and what that has to look like.
##
## A message is a list: what it's about, then the rest in the order given here. Whatever doesn't have exactly that shape is
## junk, and so is a number that isn't finite. Places are seen from the stage, not from the world.

## Raise it whenever a message changes. A page and a room with different ones don't play together.
const VERSION: int = 2

## From a page to its room.
enum Ask { HELLO, PLAN, LOADED, READY, HERE, SHOT, HIT, ORDER, MARK, TAG, MORTAR, CALL_HOME, STEPS, SET_OFF, WATCH, PICK, HELICOPTER, THROW, MODULE }
## From a room to its pages.
enum Tell { WELCOME, ROOM, YOURS, NEWS, END, STILL_HERE, STEPS }
## What there was to see and hear, inside the news.
enum Event { SHOT, USED, STRIKE, SAID, ORDERED, CALLED, THROWN, MODULE }

const ASKS: Dictionary[int, Array] = {
	## The version.
	Ask.HELLO: [TYPE_INT],
	## Where to go, how to get there, when, and in what weather. Only the host decides that.
	Ask.PLAN: [TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_BOOL],
	## The level of this run stands, and this is what Roster counts in it.
	Ask.LOADED: [TYPE_INT, TYPE_PACKED_INT32_ARRAY],
	## Whether they want to leave, and what each of the four carries if it's up to them, as in Loadout.words().
	Ask.READY: [TYPE_BOOL, TYPE_ARRAY],
	## The number of the last Tell.YOURS, so nothing counts that was said before it. Then by the page's own clock, how its
	## operator is, how many times it has taken the controls of its drone, or 0 while it doesn't have them, and where that is.
	## Someone in a menu says IN_A_MENU, and the computer takes over.
	Ask.HERE: [TYPE_INT, TYPE_INT, TYPE_PACKED_BYTE_ARRAY, TYPE_INT, TYPE_VECTOR3],
	## From where, and in which direction.
	Ask.SHOT: [TYPE_VECTOR3, TYPE_VECTOR3],
	## A round hit someone, or something if the first is true: which one, what part, and where.
	Ask.HIT: [TYPE_BOOL, TYPE_INT, TYPE_INT, TYPE_VECTOR3],
	## One of Grenade.MODELS has left their hand: which one, from where, and how fast.
	Ask.THROW: [TYPE_INT, TYPE_VECTOR3, TYPE_VECTOR3],
	## What to do, which one of the squad it's for or -1 for everyone, and where.
	Ask.ORDER: [TYPE_INT, TYPE_INT, TYPE_VECTOR3],
	Ask.MARK: [TYPE_INT],
	Ask.TAG: [TYPE_INT],
	Ask.MORTAR: [TYPE_VECTOR3],
	## Their drone.
	Ask.CALL_HOME: [],
	## The charges they've laid.
	Ask.SET_OFF: [],
	## Whose drone, and where it should watch from. The middle of the stage calls it home.
	Ask.WATCH: [TYPE_INT, TYPE_VECTOR3],
	## Their drone's speaker calls from there, or its pulse goes off.
	Ask.MODULE: [TYPE_VECTOR3],
	## Which one of the four they'd like to be.
	Ask.PICK: [TYPE_INT],
	## Get us out, whether everything is done or not.
	Ask.HELICOPTER: [],
	## In this run, how many times the page has changed a plan by now, whose it is, and all of it as in Step.pack().
	Ask.STEPS: [TYPE_INT, TYPE_INT, TYPE_INT, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY],
}
const IN_A_MENU: int = -1
## No page has been open for that long. Far larger numbers can't be told apart any more.
const MOST_TICKS: int = 1 << 40
## Nothing that a page has to say is longer than this. Most of it has about a hundred bytes.
const MOST_ASK_BYTES: int = 2048
const TELLS: Dictionary[int, Array] = {
	## The room's code, and which one of the four the page's person is. It comes again when they've picked another one.
	Tell.WELCOME: [TYPE_STRING, TYPE_INT],
	## The phase, the run, who the host is, the plan as in Ask.PLAN, how far each of the people is, and in how many seconds
	## everyone leaves.
	Tell.ROOM: [TYPE_INT, TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_INT, TYPE_INT, TYPE_INT, TYPE_BOOL, TYPE_PACKED_BYTE_ARRAY, TYPE_FLOAT],
	## From here on the page steers this one of the squad. First a number to put into Ask.HERE, then who, where, and which way
	## they look.
	Tell.YOURS: [TYPE_INT, TYPE_INT, TYPE_VECTOR3, TYPE_FLOAT],
	## The run, the room's clock, the time of day, how long the helicopter has been coming or less than 0 until it's called,
	## everyone's looks, how sure each guard is of this page's operator, what the world is like if that has changed, and what
	## there was to see and hear. At last everyone's drones, and the number from Ask.HERE of the last flight, or minus that
	## once it's over.
	Tell.NEWS: [TYPE_INT, TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_ARRAY, TYPE_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_INT],
	## In this run: the Mission.State, how it came to that, after how long, the points, and what they were for.
	Tell.END: [TYPE_INT, TYPE_INT, TYPE_STRING, TYPE_FLOAT, TYPE_INT, TYPE_ARRAY],
	## Nothing new. A page that hears nothing at all knows that its line is dead.
	Tell.STILL_HERE: [],
	## In this run, the number of the last Ask.STEPS from this page that's in there, and for each of the squad: whether they've
	## set out for their first step, and all of them as in Step.pack().
	Tell.STEPS: [TYPE_INT, TYPE_INT, TYPE_ARRAY],
}


## How someone is at one moment, as far as others can see it.
class Look:
	extends RefCounted

	const BYTES: int = 21
	## Bits of `does`.
	const SPRINTS: int = 1
	const AIMS: int = 2
	const KEEPS_WEAPON_UP: int = 4
	const TALKS: int = 8
	const USES: int = 16
	const RELOADS: int = 32
	const CHANGES_BATTERY: int = 64
	const LAYS: int = 128
	const TREATS: int = 256
	const THROWS: Dictionary[StringName, int] = {&"": 0, &"smoke": 512, &"flash": 1024}

	var at: Vector3
	var yaw: float
	var pitch: float
	var lean: float
	## The share that's left.
	var health: float = 1.0
	var stance: Operator.Stance = Operator.Stance.STAND
	var state: HealthComponent.State = HealthComponent.State.UP
	## Which of its weapons it holds.
	var weapon: int = 0
	## A guard's EnemyAI.State.
	var mind: int = 0
	var does: int = 0

	## How this one is right now, seen from `origin`.
	static func of(one: Operator, origin: Vector3) -> Look:
		var look: Look = Look.new()
		look.at = one.global_position - origin
		look.yaw = one.facing()
		look.pitch = asin(clampf(-one.sight().basis.z.y, -1.0, 1.0))
		look.lean = one.leaned
		look.health = one.health.health / one.health.maximum
		look.stance = one.stance
		look.state = one.health.state
		look.weapon = one.weapons.find(one.weapon)
		look.does = (int(one.is_sprinting) * SPRINTS | int(one.aiming) * AIMS | int(one.alert or one.trigger) * KEEPS_WEAPON_UP
				| int(one.talk) * TALKS | int(one.use) * USES | int(one.weapon.reload_left > 0.0) * RELOADS | int(one.changes_battery) * CHANGES_BATTERY
				| int(one.lays) * LAYS | int(one.treats) * TREATS | THROWS[one.throwing])
		return look

	func append_to(bytes: PackedByteArray) -> void:
		var from: int = bytes.size()
		bytes.resize(from + BYTES)
		for axis: int in 3:
			bytes.encode_float(from + axis * 4, at[axis])
		bytes.encode_u16(from + 12, roundi(fposmod(yaw, TAU) / TAU * 65535.0))
		bytes.encode_s16(from + 14, roundi(pitch / PI * 32767.0))
		bytes.encode_s8(from + 16, roundi(lean * 100.0))
		# Rounded up, so that only the dead have nothing left.
		bytes.encode_u8(from + 17, ceili(clampf(health, 0.0, 1.0) * 255.0))
		bytes.encode_u8(from + 18, stance | state << 2 | weapon << 4 | mind << 6)
		bytes.encode_u16(from + 19, does)

	## Null if it's junk.
	static func read(bytes: PackedByteArray, from: int) -> Look:
		if bytes.size() < from + BYTES:
			return null
		var look: Look = Look.new()
		for axis: int in 3:
			look.at[axis] = bytes.decode_float(from + axis * 4)
		if not look.at.is_finite():
			return null
		look.yaw = bytes.decode_u16(from + 12) / 65535.0 * TAU
		look.pitch = bytes.decode_s16(from + 14) / 32767.0 * PI
		look.lean = bytes.decode_s8(from + 16) / 100.0
		look.health = bytes.decode_u8(from + 17) / 255.0
		var packed: int = bytes.decode_u8(from + 18)
		look.stance = mini(packed & 3, 2) as Operator.Stance
		look.state = mini(packed >> 2 & 3, 2) as HealthComponent.State
		look.weapon = packed >> 4 & 3
		look.mind = packed >> 6
		look.does = bytes.decode_u16(from + 19)
		return look


## A drone at one moment, somebody's or one of theirs.
class Flight:
	extends RefCounted

	const BYTES: int = 15

	var state: Drone.State
	var spares: int
	var battery: float
	var at: Vector3

	static func append(drone: Drone, origin: Vector3, bytes: PackedByteArray) -> void:
		_write(drone.state | drone.spares << 3, drone.battery, drone.global_position - origin, bytes)

	## `follows` is the number of whom it follows among the squad, or -1.
	static func append_theirs(sentinel: Sentinel, follows: int, origin: Vector3, bytes: PackedByteArray) -> void:
		_write((follows + 1) << 3, 0.0, sentinel.global_position - origin, bytes)

	static func _write(first: int, battery_: float, at_: Vector3, bytes: PackedByteArray) -> void:
		var from: int = bytes.size()
		bytes.resize(from + BYTES)
		bytes.encode_u8(from, first)
		bytes.encode_u16(from + 1, roundi(battery_ * 65535.0))
		for axis: int in 3:
			bytes.encode_float(from + 3 + axis * 4, at_[axis])

	static func read(bytes: PackedByteArray, from: int) -> Flight:
		var flight: Flight = Flight.new()
		flight.state = (bytes.decode_u8(from) & 7) as Drone.State
		flight.spares = bytes.decode_u8(from) >> 3
		flight.battery = bytes.decode_u16(from + 1) / 65535.0
		for axis: int in 3:
			flight.at[axis] = bytes.decode_float(from + 3 + axis * 4)
		return flight


## An eye there that looks this way.
static func eye_at(from: Vector3, way: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.99 else Vector3.FORWARD), from)


static func write(message: Array) -> PackedByteArray:
	return var_to_bytes(message)


## What a page says in these bytes, or nothing if it's junk.
static func read_ask(bytes: PackedByteArray) -> Array:
	return read(bytes, ASKS) if bytes.size() <= MOST_ASK_BYTES else []


## The message in these bytes, or nothing if it's junk. `shapes` are ASKS or TELLS.
static func read(bytes: PackedByteArray, shapes: Dictionary[int, Array]) -> Array:
	if bytes.size() < 8 or bytes.decode_u32(0) != TYPE_ARRAY:
		return []
	# Or Godot writes a line about everything it can't read, and a server that gets enough junk does nothing else.
	Engine.print_error_messages = false
	var message: Variant = bytes_to_var(bytes)
	Engine.print_error_messages = true
	if not message is Array or message.is_empty() or not message[0] is int or message[0] not in shapes:
		return []
	var shape: Array = shapes[message[0]]
	if message.size() != shape.size() + 1:
		return []
	for i: int in shape.size():
		var value: Variant = message[i + 1]
		if typeof(value) != shape[i] or value is float and not is_finite(value) or value is Vector3 and not value.is_finite():
			return []
		if value is PackedVector3Array and Array(value).any(func(place: Vector3) -> bool: return not place.is_finite()):
			return []
	return message
