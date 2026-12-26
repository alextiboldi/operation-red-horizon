class_name Door
extends Node
## All that runs in a room's process on the server: it lets in whom the lobby sends, and ends once nobody is left.

const EMPTY_SECONDS: float = 60.0

var room: Room = Room.new()

var _server: TCPServer = TCPServer.new()
var _empty_seconds: float = 0.0


func _ready() -> void:
	# Nobody looks here, so there's no point in more frames than that.
	Engine.max_fps = Engine.physics_ticks_per_second
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--code="):
			room.code = argument.trim_prefix("--code=")
	add_child(room)
	# Only for programs on the same computer. Which port doesn't matter, because the lobby reads this line.
	if _server.listen(0, "127.0.0.1") == OK:
		print("listening ", port())
	else:
		get_tree().quit(1)


func port() -> int:
	return _server.get_local_port()


func _process(delta: float) -> void:
	while _server.is_connection_available():
		var stream: StreamPeerTCP = _server.take_connection()
		# Or the system holds back short messages to send several at once.
		stream.set_no_delay(true)
		room.let_in(Line.from(stream))
	_empty_seconds = 0.0 if room.members else _empty_seconds + delta
	if _empty_seconds > EMPTY_SECONDS:
		get_tree().quit()
