"""Tests the lobby with a stand-in for rooms, over real connections. `uv run tools/web.py test` runs it too."""

import asyncio
import base64
import hashlib
import struct
import sys

import lobby

KEY = "dGhlIHNhbXBsZSBub25jZQ=="
ORIGIN = "https://play.example.com"
# Answers with its own code and the first line it gets, and then says everything twice. "bye" ends the whole room.
ROOM = """
import asyncio, sys
async def talk(reader, writer):
	head = await reader.readuntil(b"\\r\\n\\r\\n")
	writer.write(sys.argv[-1].encode() + b" " + head.split(b"\\r\\n")[0] + b"\\n")
	while data := await reader.read(1000):
		if data == b"bye": sys.exit()
		writer.write(data * 2)
	writer.close()
async def main():
	server = await asyncio.start_server(talk, "127.0.0.1", 0)
	print("Some engine v1\\n", flush=True)
	print("listening", server.sockets[0].getsockname()[1], flush=True)
	await server.serve_forever()
asyncio.run(main())
"""


def ask(path: str, origin: str = ORIGIN, extra: str = "") -> bytes:
	return (f"GET {path} HTTP/1.1\r\nHost: play.example.com\r\nUpgrade: websocket\r\nConnection: keep-alive, Upgrade\r\n"
		f"Origin: {origin}\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: {KEY}\r\n{extra}\r\n").encode()


class Page:
	"""A browser's end of a connection to the lobby."""

	def __init__(self, port: int):
		self.port = port

	async def say(self, data: bytes) -> "Page":
		self.reader, self.writer = await asyncio.open_connection("127.0.0.1", self.port)
		self.writer.write(data)
		return self

	async def line(self) -> str:
		return (await asyncio.wait_for(self.reader.readline(), 5)).decode().strip()

	async def refusal(self) -> int:
		"""The number a browser would report after a proper handshake and goodbye."""
		head = (await asyncio.wait_for(self.reader.readuntil(b"\r\n\r\n"), 5)).decode()
		proof = base64.b64encode(hashlib.sha1((KEY + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode()).digest()).decode()
		assert head.startswith("HTTP/1.1 101 ") and f"Sec-WebSocket-Accept: {proof}\r\n" in head, head
		first, length, number = struct.unpack("!BBH", await asyncio.wait_for(self.reader.readexactly(4), 5))
		assert (first, length) == (0x88, 2)
		return number


class Open:
	"""A lobby on a port of its own, for one test."""

	def __init__(self, room: str = ROOM, **limits):
		self.lobby = lobby.Lobby([sys.executable, "-c", room], origins=[ORIGIN], **limits)
		self.pages: list[Page] = []

	async def __aenter__(self) -> "Open":
		self.server = await self.lobby.listen("127.0.0.1", 0)
		self.port = self.server.sockets[0].getsockname()[1]
		return self

	async def __aexit__(self, *_why):
		self.server.close()
		await self.lobby.close()

	async def page(self, path: str, **more) -> Page:
		# Python hangs up for whoever nobody remembers.
		self.pages.append(await Page(self.port).say(ask(path, **more)))
		return self.pages[-1]


async def test_friends_meet_in_a_room():
	async with Open() as site:
		first = await site.page("/new")
		code, *what = (await first.line()).split(" ", 1)
		code = code.removeprefix("--code=")
		assert what == ["GET /new HTTP/1.1"] and len(code) == 5 and set(code) <= set(lobby.LETTERS), (code, what)
		friend = await site.page(f"/join/{code.lower()}")
		assert (await friend.line()).startswith(f"--code={code} GET /join/"), "in another room"
		for page in (first, friend):
			page.writer.write(b"\x00\xffab\n")
			assert await page.reader.readexactly(10) == b"\x00\xffab\n" * 2
		other = await site.page("/new")
		assert code not in await other.line(), "in the same room"


async def test_a_room_that_ended_is_gone():
	async with Open() as site:
		page = await site.page("/new")
		code = (await page.line()).split()[0].removeprefix("--code=")
		page.writer.write(b"bye")
		assert await asyncio.wait_for(page.reader.read(), 5) == b""
		await asyncio.sleep(0.2)
		assert await (await site.page(f"/join/{code}")).refusal() == lobby.NO_SUCH_ROOM
		assert not site.lobby.rooms


async def test_whoever_cant_come_in_hears_why():
	async with Open() as site:
		assert await (await site.page("/join/QQQQQ")).refusal() == lobby.NO_SUCH_ROOM
	async with Open(most_rooms=1) as site:
		await (await site.page("/new")).line()
		assert await (await site.page("/new")).refusal() == lobby.TOO_BUSY
	async with Open(most_per_address=2) as site:
		pages = [await site.page("/new"), await site.page("/new")]
		for page in pages:
			await page.line()
		assert await (await site.page("/new")).refusal() == lobby.TOO_BUSY
		# Whoever leaves makes room.
		pages[0].writer.close()
		await asyncio.sleep(0.2)
		await (await site.page("/new")).line()
	async with Open(most_tries=3) as site:
		assert [await (await site.page("/join/QQQQQ")).refusal() for _ in range(4)] == [lobby.NO_SUCH_ROOM] * 3 + [lobby.TOO_BUSY], "anybody can go through all the codes"


async def test_people_behind_a_proxy_are_told_apart():
	async with Open(most_per_address=1, proxies=1) as site:
		await (await site.page("/new", extra="X-Forwarded-For: 6.6.6.6, 1.1.1.1\r\n")).line()
		await (await site.page("/new", extra="X-Forwarded-For: 6.6.6.6, 2.2.2.2\r\n")).line()
		assert await (await site.page("/new", extra="X-Forwarded-For: 7.7.7.7, 2.2.2.2\r\n")).refusal() == lobby.TOO_BUSY, "believes what a page says about itself"


async def test_one_address_cant_take_every_room():
	async with Open(proxies=1) as site:
		visitor, friend = "X-Forwarded-For: 6.6.6.6\r\n", "X-Forwarded-For: 2.2.2.2\r\n"
		pages = [await site.page("/new", extra=visitor) for _ in range(2)]
		codes = [(await page.line()).split()[0].removeprefix("--code=") for page in pages]
		assert await (await site.page("/new", extra=visitor)).refusal() == lobby.TOO_BUSY, "one visitor can have all the rooms there are"
		await (await site.page("/new", extra=friend)).line()
		# Somebody who starts once more after leaving gets a room at once, in place of the empty one.
		pages[0].writer.close()
		await asyncio.sleep(0.2)
		await (await site.page("/new", extra=visitor)).line()
		assert codes[0] not in site.lobby.rooms and codes[1] in site.lobby.rooms and len(site.lobby.rooms) == 3, list(site.lobby.rooms)
	async with Open(proxies=1) as site:
		for page in [await site.page("/new", extra=visitor) for _ in range(2)]:
			await page.line()
			page.writer.close()
		await asyncio.sleep(0.2)
		# All at once.
		crowd = [await site.page("/new", extra=visitor) for _ in range(6)]
		await asyncio.sleep(1.0)
		assert crowd and len(site.lobby.rooms) == 2, f"whoever is quick gets {len(site.lobby.rooms)} rooms"


async def test_one_address_cant_block_the_door():
	async with Open(proxies=1) as site:
		# None of them says goodbye after hearing that there's no such room.
		crowd = [await site.page("/join/QQQQQ", extra="X-Forwarded-For: 6.6.6.6\r\n") for _ in range(lobby.MOST_CONNECTIONS)]
		await asyncio.sleep(0.5)
		friend = await site.page("/new", extra="X-Forwarded-For: 2.2.2.2\r\n")
		assert (await friend.line()).startswith("--code="), "nobody else gets in"
		assert crowd


async def test_nobody_sends_more_than_a_page_would():
	async with Open(most_bytes_per_second=20000) as site:
		page = await site.page("/new")
		await page.line()
		page.writer.write(b"x" * 1_000_000)
		await asyncio.sleep(1.0)
		# The room says everything twice.
		got = len(await page.reader.read(1 << 20)) / 2
		assert 0 < got < 60000, f"{got:.0f} bytes got through within a second"


async def test_nonsense_gets_nowhere():
	async with Open(patience_seconds=0.5) as site:
		for nonsense, answer in [
			(ask("/new", origin="https://elsewhere.example"), b"HTTP/1.1 403 "), (ask("/secret"), b"HTTP/1.1 404 "), (ask("/join/../../etc"), b"HTTP/1.1 404 "),
			(b"GET /new HTTP/1.1\r\nHost: x\r\n\r\n", b"HTTP/1.1 426 "), (b"\x16\x03\x01\r\n\r\n", b""), (b"GET /new HTTP/1.1\r\n" + b"x" * 20000, b""), (b"GET /ne", b"")]:
			page = await Page(site.port).say(nonsense)
			got = await asyncio.wait_for(page.reader.read(), 5)
			assert got.startswith(answer) and (answer or not got), (nonsense[:40], got[:60])
		assert not site.lobby.rooms and not site.lobby.visitors, "somebody is still counted"
		assert (await (await site.page("/new")).line()).endswith("GET /new HTTP/1.1"), "nobody gets in any more"


async def test_nobody_waits_for_a_room_that_never_opens():
	for room in ("import time; print('Some engine v1', flush=True); time.sleep(60)", "no python at all"):
		async with Open(room, start_seconds=0.5, most_rooms=1) as site:
			for _ in range(2):
				assert await (await site.page("/new")).refusal() == lobby.TOO_BUSY
			assert not site.lobby.rooms, "it's still there"


async def test_nothing_is_left_behind():
	site = Open(longest_seconds=0.6)
	async with site:
		page = await site.page("/new")
		await page.line()
		room = next(iter(site.lobby.rooms.values()))
		assert await asyncio.wait_for(page.reader.read(), 5) == b"", "a room can go on forever"
		assert room.process.returncode is not None
		await (await site.page("/new")).line()
		room = next(iter(site.lobby.rooms.values()))
	assert room.process.returncode is not None, "a room outlives its lobby"


if __name__ == "__main__":
	for name, test in list(globals().items()):
		if name.startswith("test_"):
			asyncio.run(asyncio.wait_for(test(), 30))
			print("ok   ", name)
	print("tests done")
