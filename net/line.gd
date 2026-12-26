class_name Line
extends RefCounted
## One end of a connection between a page and its room.

## Why someone hangs up.
const BYE: int = 1000
const OTHER_VERSION: int = 4001
const FULL: int = 4003
const JUNK: int = 4008
## Why the lobby doesn't let anyone in. See server/lobby.py.
const NO_SUCH_ROOM: int = 4004
const TOO_BUSY: int = 4029
## A room has no use for messages longer than this, and a page gets at most so much while its tab is hidden.
const ROOM_BUFFER: int = 1 << 14
const PAGE_BUFFER: int = 1 << 18
## With this much still waiting to be sent, more would only come late.
const BUSY_FROM: int = 1 << 15
## And with this much, nobody reads it. Even a program that only asks for signs of life gets an answer to each, and all
## of them take up memory until then.
const STUCK_FROM: int = 1 << 17
## A room asks this often whether the page is still there, and hangs up if there's no answer until the next time. Browsers
## answer that by themselves. It has to be quicker than Guest.GIVES_UP_SECONDS, so that a place is free again when
## somebody comes back.
const ASKS_EVERY_SECONDS: float = 5.0

var _socket: WebSocketPeer = WebSocketPeer.new()


## From a page to a room. Null if the address makes no sense.
static func to(address: String) -> Line:
	var line: Line = Line.new()
	line._socket.inbound_buffer_size = PAGE_BUFFER
	return line if line._socket.connect_to_url(address) == OK else null


## A page calls.
static func from(stream: StreamPeerTCP) -> Line:
	var line: Line = Line.new()
	line._socket.inbound_buffer_size = ROOM_BUFFER
	line._socket.outbound_buffer_size = PAGE_BUFFER
	line._socket.heartbeat_interval = ASKS_EVERY_SECONDS
	line._socket.accept_stream(stream)
	return line


## To be called often, or nothing moves.
func poll() -> void:
	_socket.poll()


func is_open() -> bool:
	return _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func is_closed() -> bool:
	return _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED


## Why it's closed: one of the numbers above, or something else if nobody said why.
func closed_because() -> int:
	return _socket.get_close_code()


func has_next() -> bool:
	return _socket.get_available_packet_count() > 0


func next() -> PackedByteArray:
	return _socket.get_packet()


func send(message: PackedByteArray) -> void:
	_socket.send(message)


func is_busy() -> bool:
	return _socket.get_current_outbound_buffered_amount() > BUSY_FROM


func is_stuck() -> bool:
	return _socket.get_current_outbound_buffered_amount() > STUCK_FROM


func hang_up(because: int) -> void:
	_socket.close(because)
