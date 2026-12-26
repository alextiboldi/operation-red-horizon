"""Where players find each other. It starts a process for every room, and connects pages to it.

	/new          a new room
	/join/ABCDE   the room with this code

Rooms speak WebSocket by themselves. So the lobby only reads the first lines that a browser sends, decides whether it may
come in, and from then on passes everything along as it is. Encryption is up to whatever stands in front of it, see
docs/server.md.

	python3 lobby.py --port 8061 godot --headless --main-pack game.pck res://net/room.tscn --
"""

import argparse
import asyncio
import base64
import collections
import dataclasses
import hashlib
import ipaddress
import re
import secrets
import signal
import struct
import time

# Without I and O, which look like 1 and 0.
LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ"
CODE_LETTERS = 5
# What a browser hears when it can't come in. The game knows them too, see net/line.gd.
NO_SUCH_ROOM = 4004
TOO_BUSY = 4029

MOST_HEAD_BYTES = 8192
MOST_CONNECTIONS = 200
HTTP = {403: "Forbidden", 404: "Not Found", 426: "Upgrade Required"}


@dataclasses.dataclass
class Room:
	process: asyncio.subprocess.Process | None
	port: asyncio.Future
	# The address of whoever started it, and how many connections lead there.
	starter: str
	people: int = 0
	task: asyncio.Task | None = None


class Refused(Exception):
	"""`number` is one of the above, or an answer in plain HTTP."""

	def __init__(self, number: int):
		self.number = number


class Lobby:
	def __init__(self, command: list[str], origins: list[str] = (), proxies: int = 0, most_rooms: int = 4, most_per_address: int = 8,
			most_tries: int = 20, most_bytes_per_second: int = 1 << 16, patience_seconds: float = 5, start_seconds: float = 30,
			longest_seconds: float = 12 * 3600):
		self.command = command
		self.origins = origins
		self.proxies = proxies
		self.most_rooms = most_rooms
		self.most_per_address = most_per_address
		self.most_tries = most_tries
		# From a page to its room. A real one sends less than a tenth of that.
		self.most_bytes_per_second = most_bytes_per_second
		self.patience_seconds = patience_seconds
		self.start_seconds = start_seconds
		self.longest_seconds = longest_seconds
		self.rooms: dict[str, Room] = {}
		self.visitors: collections.Counter[str] = collections.Counter()
		# When each address knocked in the last minute.
		self.tries: dict[str, collections.deque[float]] = {}
		self.connections = 0
		self.tasks: set[asyncio.Task] = set()

	async def listen(self, host: str, port: int) -> asyncio.Server:
		return await asyncio.start_server(self._receive, host, port, limit=MOST_HEAD_BYTES)

	async def close(self) -> None:
		for task in list(self.tasks):
			task.cancel()
		await asyncio.gather(*self.tasks, return_exceptions=True)

	async def _receive(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
		self.connections += 1
		try:
			if self.connections <= MOST_CONNECTIONS:
				await self._show_in(reader, writer)
		except (TimeoutError, asyncio.IncompleteReadError, asyncio.LimitOverrunError, OSError, ValueError):
			# Gone, or it never was a browser.
			pass
		finally:
			self.connections -= 1
			writer.close()

	async def _show_in(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
		head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), self.patience_seconds)
		path, headers = read_head(head)
		address = self._address_of(writer.get_extra_info("peername")[0], headers)
		if self.visitors[address] >= 2 * self.most_per_address:
			# Those who only wait to hear why they can't come in take up space, too.
			return
		self.visitors[address] += 1
		room = None
		try:
			room = await self._room_for(path, headers, address)
			room.people += 1
			upstream = await asyncio.open_connection("127.0.0.1", await asyncio.shield(room.port))
			upstream[1].write(head)
			await connect((reader, writer), upstream, self.most_bytes_per_second)
		except Refused as why:
			await asyncio.wait_for(refuse(reader, writer, headers.get("sec-websocket-key", ""), why.number), self.patience_seconds)
		finally:
			if room:
				room.people -= 1
			self.visitors[address] -= 1
			self.visitors += collections.Counter()

	def _address_of(self, peer: str, headers: dict[str, str]) -> str:
		"""Whoever is behind it. Every proxy adds an address to the end, and anything before those is only a claim."""
		if self.proxies and "x-forwarded-for" in headers:
			peer = headers["x-forwarded-for"].split(",")[-self.proxies].strip()
		one = ipaddress.ip_address(peer)
		# With IPv6, everybody has billions of them.
		return str(ipaddress.ip_network((one, 64), strict=False) if one.version == 6 else one)

	async def _room_for(self, path: str, headers: dict[str, str], address: str) -> Room:
		wish = re.fullmatch(rf"/(new|join/([A-Za-z]{{{CODE_LETTERS}}}))", path)
		if not wish:
			raise Refused(404)
		if headers.get("upgrade", "").lower() != "websocket" or "sec-websocket-key" not in headers:
			raise Refused(426)
		if self.origins and headers.get("origin") not in self.origins:
			raise Refused(403)
		if self.visitors[address] > self.most_per_address or self._tries_of(address) > self.most_tries:
			raise Refused(TOO_BUSY)
		if wish[2]:
			room = self.rooms.get(wish[2].upper())
			if not room:
				raise Refused(NO_SUCH_ROOM)
			return room
		# Nobody gets more than half of the rooms. But somebody who starts over doesn't need the one they left.
		while len(theirs := [room for room in self.rooms.values() if room.starter == address]) >= max(1, self.most_rooms // 2):
			empty = next((room for room in theirs if not room.people), None)
			if not empty:
				raise Refused(TOO_BUSY)
			empty.task.cancel()
			await asyncio.wait([empty.task])
		if len(self.rooms) >= self.most_rooms:
			raise Refused(TOO_BUSY)
		return self._open_room(address)

	def _tries_of(self, address: str) -> int:
		"""How often somebody there has knocked within a minute, this time included."""
		now = time.monotonic()
		self.tries = {who: when for who, when in self.tries.items() if when[-1] > now - 60}
		when = self.tries.setdefault(address, collections.deque(maxlen=self.most_tries + 1))
		when.append(now)
		return sum(one > now - 60 for one in when)

	def _open_room(self, starter: str) -> Room:
		code = ""
		while not code or code in self.rooms:
			code = "".join(secrets.choice(LETTERS) for _ in range(CODE_LETTERS))
		port = asyncio.get_running_loop().create_future()
		# Taken before it's there, so that nobody opens one too many in the meantime.
		self.rooms[code] = room = Room(None, port, starter)
		room.task = asyncio.create_task(self._look_after(code, room))
		self.tasks.add(room.task)
		room.task.add_done_callback(self.tasks.discard)
		return room

	async def _look_after(self, code: str, room: Room) -> None:
		"""For as long as there is this room."""
		try:
			room.process = await asyncio.create_subprocess_exec(*self.command, f"--code={code}",
				stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
			async with asyncio.timeout(self.start_seconds) as patience:
				while output := await room.process.stdout.readline():
					line = output.decode(errors="replace").strip()
					if line:
						print(code, line, flush=True)
					if line.startswith("listening ") and not room.port.done():
						room.port.set_result(int(line.split()[1]))
						patience.reschedule(asyncio.get_running_loop().time() + self.longest_seconds)
		except TimeoutError:
			print(code, "has been open for too long" if room.port.done() else "never opened", flush=True)
		finally:
			del self.rooms[code]
			if not room.port.done():
				room.port.set_exception(Refused(TOO_BUSY))
				# Whoever asked for it may have left, and then Python complains that nobody wants to know.
				room.port.exception()
			if room.process and room.process.returncode is None:
				room.process.kill()
				await room.process.wait()
			print(code, "is closed", flush=True)


def read_head(head: bytes) -> tuple[str, dict[str, str]]:
	"""The path and the headers of a request, with their names in small letters."""
	first, *lines = head.decode("latin-1").split("\r\n")
	method, path, version = first.split(" ")
	if method != "GET" or not version.startswith("HTTP/1."):
		raise ValueError(first)
	headers: dict[str, str] = {}
	for line in filter(None, lines):
		name, value = line.split(":", 1)
		name = name.strip().lower()
		headers[name] = f"{headers[name]}, {value.strip()}" if name in headers else value.strip()
	return path, headers


async def refuse(reader: asyncio.StreamReader, writer: asyncio.StreamWriter, key: str, number: int) -> None:
	"""Browsers don't tell a page why a connection failed. So it gets one, and hears why it's over."""
	if number in HTTP:
		writer.write(f"HTTP/1.1 {number} {HTTP[number]}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".encode())
		await writer.drain()
		return
	proof = base64.b64encode(hashlib.sha1((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
	writer.write(f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {proof}\r\n\r\n".encode())
	writer.write(struct.pack("!BBH", 0x88, 2, number))
	await writer.drain()
	# It says goodbye, too.
	await reader.read(100)


async def connect(page: tuple[asyncio.StreamReader, asyncio.StreamWriter], room: tuple[asyncio.StreamReader, asyncio.StreamWriter],
		most_bytes_per_second: int) -> None:
	"""Passes on what each end says to the other one, until either of them is gone."""
	async def pump(reader: asyncio.StreamReader, writer: asyncio.StreamWriter, seconds_per_byte: float) -> None:
		while data := await reader.read(1 << 14):
			writer.write(data)
			await writer.drain()
			if seconds_per_byte:
				await asyncio.sleep(len(data) * seconds_per_byte)
	(from_page, to_page), (from_room, to_room) = page, room
	pumps = [asyncio.create_task(pump(from_page, to_room, 1 / most_bytes_per_second)), asyncio.create_task(pump(from_room, to_page, 0))]
	try:
		await asyncio.wait(pumps, return_when=asyncio.FIRST_COMPLETED)
	finally:
		for one in pumps:
			one.cancel()
		await asyncio.gather(*pumps, return_exceptions=True)
		to_room.close()


async def main() -> None:
	options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	options.add_argument("--host", default="127.0.0.1")
	options.add_argument("--port", type=int, default=8061)
	options.add_argument("--origin", action="append", default=[], help="only pages from here may come in, such as https://play.example.com. Can be given more than once")
	options.add_argument("--proxies", type=int, default=0, help="how many proxies stand in front of it")
	options.add_argument("--most-rooms", type=int, default=4)
	options.add_argument("command", nargs=argparse.REMAINDER, help="what starts a room. The code gets added to it")
	chosen = options.parse_args()
	lobby = Lobby(chosen.command, chosen.origin, chosen.proxies, chosen.most_rooms)
	server = await lobby.listen(chosen.host, chosen.port)
	print(f"the lobby is open on port {server.sockets[0].getsockname()[1]}", flush=True)
	stop = asyncio.Event()
	for one in (signal.SIGTERM, signal.SIGINT):
		asyncio.get_running_loop().add_signal_handler(one, stop.set)
	await stop.wait()
	server.close()
	await lobby.close()


if __name__ == "__main__":
	asyncio.run(main())
