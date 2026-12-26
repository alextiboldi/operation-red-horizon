#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["playwright==1.66.1"]
# ///
"""Build Operation: Red Horizon for the web and prove it runs in real browsers.

uv run tools/web.py test     play every test in tests/ without a browser, or only the ones you name
uv run tools/web.py bake     work out again where people can walk in each level, after changing its layout
uv run tools/web.py play     let a bot play every level from every way in, quietly and loudly, without a browser
uv run tools/web.py balance  let it do that with eight different sets of loadouts, and compare them
uv run tools/web.py soak     walk a squad past patrols for ten minutes with six different routes, without a browser
uv run tools/web.py build    export the release build to build/web, zip it for itch.io, and pack build/server for a server
uv run tools/web.py check    play the tests and the game itself in Chrome, Firefox and Edge, or only in the ones you name: chrome, edge, firefox
uv run tools/web.py stress   measure a fight against everybody in every level in Chrome, or only in the ones you name
uv run tools/web.py serve    play the release build at http://localhost:8060

Needs Godot 4.8 with web export templates, and Google Chrome. Set GODOT if Godot lives somewhere else.
First run only: PLAYWRIGHT_SKIP_BROWSER_GC=1 uv run --with playwright==1.66.1 playwright install firefox
"""
import concurrent.futures
import contextlib
import faulthandler
import functools
import gzip
import http.server
import json
import math
import os
import pathlib
import queue
import random
import re
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import typing

from playwright.sync_api import Error as PlaywrightError, sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / "build"
GODOT = os.environ.get("GODOT", "/Applications/Godot_4.8.app/Contents/MacOS/Godot")

# The title shows it, so it comes with the game. The others are fetched when somebody picks them.
FIRST_LEVEL = "forest"
# How much slower the stress test makes this computer's processor. Three times slower than an M4 Max is
# roughly a mid-range laptop from 2020. Nothing here can slow the graphics chip, or even time it: the
# browser's timer counts the pauses while the chip waits for the processor. To judge graphics, run the start
# screen's stress test on a real laptop.
LAPTOP = 3
# The tests are split over this many pages in each browser, or processes without one, which run side by side.
TEST_PAGES = 6
SOAK_SEEDS = 6
# How often the bot tries each way through a level, how often at most if it hasn't won by then, and how many of
# them run at once. Something it wins two times out of five goes wrong four times in a row about once in eight.
PLAY_TRIES = 4
PLAY_MOST_TRIES = 12
PLAY_AT_ONCE = 8
# A loadout that wins this share of its missions in some place does so with ease.
WITH_EASE = 0.75
TESTS_AT_ONCE = 12
# The whole check takes about seven minutes. After this many seconds something hangs, and it stops and says what.
CHECK_SECONDS = 720
# How long Chrome may take to show an empty page, even with seven others starting at the same time.
STARTS_SECONDS = 20
START_TRIES = 3
# Tells the browsers that belong to this run from everybody else's.
RUN = secrets.token_hex(4)
# Real browsers on this computer. Firefox isn't one: Playwright brings its own.
CHANNELS = {"chrome": "chrome", "edge": "msedge"}
# Where the game looks for a lobby when it comes from this computer. See net/guest.gd.
LOBBY_PORT = 8061

# Runs in the page before the game does, to see things the game can't report about itself.
# Playwright waits for the fonts before it takes a picture. When a page stands still, Firefox sometimes says forever that
# they're loading, even though they're there.
os.environ["PW_TEST_SCREENSHOT_NO_FONTS_READY"] = "1"

PROBE = """
window.probe = { sounds: 0, recordings: 0, playing: new Set(), audio: null, cpu: [], samples: [] };
probe.heard = () => [...probe.playing].filter(sound => sound.playbackRate.value > 0).length;
const RealAudioContext = window.AudioContext;
const RealSocket = window.WebSocket;
window.WebSocket = class extends RealSocket {
	constructor(...args) { super(...args); probe.socket = this; }
};
window.AudioContext = class extends RealAudioContext {
	constructor(...args) { super(...args); window.probe.audio = this; }
};
const start = AudioBufferSourceNode.prototype.start;
AudioBufferSourceNode.prototype.start = function (...args) {
	probe.sounds++;
	probe.playing.add(this);
	this.addEventListener('ended', () => probe.playing.delete(this));
	return start.apply(this, args);
};
const createBuffer = BaseAudioContext.prototype.createBuffer;
BaseAudioContext.prototype.createBuffer = function (...args) { probe.recordings++; return createBuffer.apply(this, args); };

// Time every frame on the processor.
const realFrame = window.requestAnimationFrame;
window.requestAnimationFrame = callback => realFrame.call(window, time => {
	const began = performance.now();
	callback(time);
	probe.cpu.push(performance.now() - began);
});
const realContext = HTMLCanvasElement.prototype.getContext;
HTMLCanvasElement.prototype.getContext = function (...args) {
	const context = realContext.apply(this, args);
	if (this.id === 'canvas' && args[0] === 'webgl2') probe.gl ??= context;
	return context;
};
const at = (times, share) => times.length ? [...times].sort((a, b) => a - b)[Math.floor((times.length - 1) * share)] : null;
const realLog = console.log;
console.log = (...args) => {
	if (args[0] === 'stress begin') probe.cpu = [];
	if (String(args[0]).startsWith('stress {')) probe.samples.push({
		cpu_ms: at(probe.cpu, 0.5), cpu_slow_ms: at(probe.cpu, 0.99),
		memory_mb: (probe.memory?.buffer.byteLength ?? 0) / 1048576,
	});
	realLog(...args);
};
for (const name of ['instantiate', 'instantiateStreaming']) {
	const real = WebAssembly[name];
	WebAssembly[name] = async (...args) => {
		const result = await real.apply(WebAssembly, args);
		for (const item of Object.values((result.instance ?? result).exports ?? {}))
			if (item instanceof WebAssembly.Memory) probe.memory = item;
		return result;
	};
}
"""


# What Chrome does when a player presses Esc: takes the mouse, tells the game nothing, and refuses to give
# it back for 1.25 s. A scripted Esc skips all that, so act it out.
BROWSER_ESC = """
document.exitPointerLock();
const pressed = performance.now(), canvas = document.getElementById('canvas'), real = canvas.requestPointerLock;
canvas.requestPointerLock = function (...args) {
	if (performance.now() - pressed > 1250) return real.apply(this, args);
};
"""


class Broken(Exception):
	"""The build does not work in a browser."""


def export(folder_name: str, preset: str = "Web", mode: str = "release") -> pathlib.Path:
	if not shutil.which(GODOT):
		raise Broken(f"no Godot at {GODOT}. Install Godot 4.8 there, or set GODOT to its path.")
	folder = BUILD / folder_name
	shutil.rmtree(folder, ignore_errors=True)
	folder.mkdir(parents=True)
	(BUILD / ".gdignore").touch()
	run = subprocess.run(
		[GODOT, "--headless", "--path", ROOT, f"--export-{mode}", preset, folder / "index.html"],
		capture_output=True, text=True, timeout=300)
	log = run.stdout + run.stderr
	# Godot can exit 0 with scripts that don't compile, so the log counts too.
	problems = [line for line in log.splitlines() if re.search(r"ERROR:|Parse Error", line)]
	if run.returncode or problems or not (folder / "index.wasm").exists():
		raise Broken(f"export '{preset}' ({mode}) failed\n" + "\n".join(problems or log.splitlines()[-15:]))
	# The loading page shows it before there's a game.
	shutil.copy(ROOT / "ui" / "cover.webp", folder)
	if preset == "Web":
		pack_zones(folder / "zones")
	return folder


def pack_zones(folder: pathlib.Path) -> None:
	"""Every level but the first, each in a file that the game fetches when somebody picks it."""
	later = [level for level in levels() + ["range"] if level != FIRST_LEVEL]
	presets = (ROOT / "export_presets.cfg").read_text()
	for level in later:
		if f"world/levels/{level}*, world/props/{level}/*" not in presets:
			raise Broken(f"{level} would be part of the first download. Add it to exclude_filter in export_presets.cfg.")
	folder.mkdir()
	run = subprocess.run([GODOT, "--headless", "--path", ROOT, "--script", "tools/pack.gd", "--", folder, *later], capture_output=True, text=True, timeout=60)
	if "ERROR" in run.stdout + run.stderr or len(list(folder.iterdir())) != len(later):
		raise Broken(f"packing the zones failed\n{run.stdout}{run.stderr}")


def pack_server(page: pathlib.Path) -> pathlib.Path:
	"""Everything that a server needs, in one folder. See docs/server.md."""
	folder = BUILD / "server"
	shutil.rmtree(folder, ignore_errors=True)
	folder.mkdir(parents=True)
	for name in ("Dockerfile", "compose.yaml", "Caddyfile", "lobby.py"):
		shutil.copy(ROOT / "server" / name, folder)
	shutil.copytree(page, folder / "web")
	run = subprocess.run([GODOT, "--headless", "--path", ROOT, "--export-pack", "Server", folder / "game.pck"], capture_output=True, text=True, timeout=300)
	problems = [line for line in (run.stdout + run.stderr).splitlines() if re.search(r"ERROR:|Parse Error", line)]
	if run.returncode or problems or not (folder / "game.pck").exists():
		raise Broken("packing the server failed\n" + "\n".join(problems))
	return folder


def test_results(log: list[str]) -> list[str]:
	"""One line per test that passed. Raises if any failed, never ran, or logged an error."""
	passed = [line for line in log if line.startswith("ok ")]
	# The line after an error says where it happened.
	problems = [f"{line} {after.strip()}" if "ERROR:" in line else line for line, after in zip(log, [*log[1:], ""]) if re.search("^FAIL|ERROR:", line)]
	if problems or not passed or "tests done" not in log:
		raise Broken("\n".join([f"{len(passed)} tests passed", *(problems[:20] or ["the tests never finished", *log[-15:]])]))
	return passed


def test(names: list[str]) -> int:
	godot = [GODOT, "--headless", "--path", ROOT]
	# Importing also tells Godot about new scripts and their class names.
	subprocess.run([*godot, "--import"], capture_output=True, timeout=300)
	def run(part: str, *which: str) -> list[str]:
		lines = subprocess.run([*godot, "--fixed-fps", "75", "res://tests/run.tscn", "--", part, *which],
			stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=300).stdout.splitlines()
		if "tests done" not in lines:
			lines.append(f"FAIL  the tests with {part} {' '.join(which)} never finished: {' '.join(lines[-3:])}")
		return [re.sub("^(ok   |FAIL )", rf"\1 {part[8:]}:", line) if part.startswith("--level") else line for line in lines]
	# These pause the game, build up to five levels, or move the mouse, so each has a process of its own.
	alone = [name for file in ("rooms", "flow", "together", "planner", "loadout_screen") for name in re.findall(r"^func (test_\w+)", (ROOT / f"tests/test_{file}.gd").read_text(), re.M) if not names or name in names]
	def meet() -> list[str]:
		if names:
			return []
		lines = subprocess.run([sys.executable, "test_lobby.py"], cwd=ROOT / "server", stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=120).stdout.splitlines()
		return [re.sub("^ok   ", "ok    lobby:", line) for line in lines] if "tests done" in lines else [f"FAIL  the lobby: {' '.join(lines[-4:])}"]
	jobs = [(f"--part={part}/{TEST_PAGES}", *names) for part in range(TEST_PAGES)] + [(f"--level={level}", *names) for level in levels()] + [("--alone", name) for name in alone]
	with concurrent.futures.ThreadPoolExecutor(TESTS_AT_ONCE) as pool:
		lobby = pool.submit(meet)
		log = [line for lines in pool.map(lambda job: run(*job), jobs) for line in lines] + lobby.result()
	print("\n".join(test_results(log)))
	return 0


def levels() -> list[str]:
	"""Every level with a mission in it."""
	return sorted(path.stem for path in (ROOT / "world/levels").glob("*.tscn") if path.stem != "range")


def bake(names: list[str]) -> int:
	godot = [GODOT, "--headless", "--path", ROOT]
	subprocess.run([*godot, "--import"], capture_output=True, timeout=300)
	run = subprocess.run([*godot, "res://tools/bake.tscn", "--", *names], capture_output=True, text=True, timeout=300)
	log = (run.stdout + run.stderr).splitlines()
	print("\n".join(line for line in log if re.search("^ok|ERROR", line) and "still in use" not in line))
	return int(any("ERROR" in line and "still in use" not in line for line in log))


def ways_into(level: str) -> list[str]:
	return re.findall(r"way_in\(Arrival\.Kind\.(\w+)", (ROOT / f"world/levels/{level}.gd").read_text())


def let_the_bot_play(level: str, way_in: str, style: str, word: str, seed: int) -> str:
	"""One mission, and how it went. The word is one of those in tests/play.gd."""
	# Longer than the bot's own patience, in case it doesn't even start.
	lines = subprocess.run([GODOT, "--headless", "--path", ROOT, "--fixed-fps", "60", "--quit-after", "60000", "res://tests/play.tscn", "--", level, way_in, style, str(seed), word],
		stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True).stdout.splitlines()
	return "\n".join(line for line in lines if re.search("^won|^lost|ERROR", line)) or f"lost  {level} {way_in} {style} {seed} {word}: broke down"


def play(names: list[str]) -> int:
	"""Every level, from every way in, quietly and loudly. One win for each shows that it can be done."""
	wanted = names or levels()
	never = 0
	surrounded = []
	with concurrent.futures.ThreadPoolExecutor(PLAY_AT_ONCE) as pool:
		# Whoever wins the ridge first finds no drones in the foundry.
		tries = {(level, way_in, style, drones): [pool.submit(let_the_bot_play, level, way_in, style, drones, seed) for seed in range(1, PLAY_TRIES + 1)]
			for level in wanted for way_in in ways_into(level) for style in ("quiet", "loud") for drones in (("", "blinded") if level == "valley" else ("",))}
		for one, runs in tries.items():
			results = [run.result() for run in runs]
			if not any(result.startswith("won") for result in results):
				results += pool.map(functools.partial(let_the_bot_play, *one), range(PLAY_TRIES + 1, PLAY_MOST_TRIES + 1))
			won = [result for result in results if result.startswith("won")]
			never += not won
			surrounded += [result for result in won if one[0] == "valley" and "mates on 3 sides" in result]
			print(f"{'ok   ' if won else 'FAIL '} {' '.join(one)}: won {len(won)} of {len(results)}", *(result[result.index(":"):][:260] for result in results), sep="\n      ", flush=True)
	if "valley" in wanted:
		never += not surrounded
		print(f"{'ok   ' if surrounded else 'FAIL '} takes Foundry 9 with mates on three sides: {len(surrounded)} times")
	return never


def balance(names: list[str]) -> int:
	"""The same with loadouts that people are likely to pick. None may fail where another one wins with ease."""
	packs = ["usual", *re.findall(r'^\t"(\w+)": \[\[', (ROOT / "tests/play.gd").read_text(), re.M)]
	wanted = [name for name in names if name not in packs] or levels()
	picked = [name for name in names if name in packs] or packs
	unfair = 0
	total = dict.fromkeys(picked, 0.0)
	with concurrent.futures.ThreadPoolExecutor(PLAY_AT_ONCE) as pool:
		tries = {(level, way_in, style): {pack: [pool.submit(let_the_bot_play, level, way_in, style, pack, seed) for seed in range(1, PLAY_TRIES + 1)] for pack in picked}
			for level in wanted for way_in in ways_into(level) for style in ("quiet", "loud")}
		print(f"{'share of missions won':<30}", *(f"{pack:>8}" for pack in picked), flush=True)
		for one, runs in tries.items():
			share = {}
			for pack, futures in runs.items():
				results = [run.result() for run in futures]
				if not any(result.startswith("won") for result in results):
					results += pool.map(functools.partial(let_the_bot_play, *one, pack), range(PLAY_TRIES + 1, PLAY_MOST_TRIES + 1))
				if any("ERROR" in result for result in results):
					raise Broken("\n".join(results))
				share[pack] = sum(result.startswith("won") for result in results) / len(results)
				total[pack] += share[pack] / len(tries)
			is_unfair = min(share.values()) == 0 and max(share.values()) >= WITH_EASE
			unfair += is_unfair
			print(f"{'FAIL ' if is_unfair else 'ok   '} {' '.join(one):<24}", *(f"{part:>8.0%}" for part in share.values()), flush=True)
		print(f"{'everywhere':<30}", *(f"{part:>8.0%}" for part in total.values()))
	return unfair


def soak() -> int:
	"""Play ten minutes with several seeds, side by side and as fast as they go."""
	runs = [subprocess.Popen([GODOT, "--headless", "--path", ROOT, "--fixed-fps", "60", "res://tests/soak.tscn", "--", str(seed)],
		stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True) for seed in range(1, SOAK_SEEDS + 1)]
	for seed, run in enumerate(runs, 1):
		lines = run.communicate(timeout=600)[0].splitlines()
		print("\n".join(f"seed {seed}  {line}" for line in lines if re.search("^ok|^FAIL|became|stuck|ERROR", line)))
	return sum(run.returncode != 0 for run in runs)


@contextlib.contextmanager
def served(folder: pathlib.Path, port: int = 0):
	class Quiet(http.server.SimpleHTTPRequestHandler):
		def log_message(self, *_args): pass

		def copyfile(self, source, outputfile):
			# A page that closes in the middle of a download is nobody's fault.
			with contextlib.suppress(ConnectionError):
				super().copyfile(source, outputfile)

	server = http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(Quiet, directory=folder))
	threading.Thread(target=server.serve_forever, daemon=True).start()
	try:
		# "localhost" would try IPv6 first, where some other program may have the same port and never answer.
		yield f"http://{'localhost' if port else '127.0.0.1'}:{server.server_port}/index.html"
	finally:
		server.shutdown()


@contextlib.contextmanager
def lobby(port: int = 0, scene: str = "res://net/room.tscn", *arguments: str):
	"""The real lobby, with a real Godot for every room. Gives its port, its process, and what it prints."""
	run = subprocess.Popen([sys.executable, ROOT / "server/lobby.py", "--port", str(port), GODOT, "--headless", "--path", ROOT, scene, "--", *arguments],
		stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
	said: list[str] = []
	def listen() -> None:
		for line in run.stdout:
			said.append(line.strip())
	try:
		first = run.stdout.readline()
		if not first.startswith("the lobby is open"):
			raise Broken(f"the lobby doesn't open: {first}{run.stdout.read()[-400:]}")
		threading.Thread(target=listen, daemon=True).start()
		yield int(first.split()[-1]), run, said
	finally:
		run.terminate()
		run.wait()


class Detour:
	"""A way to a port on this computer that takes as long as a trip around the world."""

	def __init__(self, port: int, seconds: float):
		self.goal = port
		self.seconds = seconds
		self.server = socket.create_server(("127.0.0.1", 0))
		self.port = self.server.getsockname()[1]
		threading.Thread(target=self._receive, daemon=True).start()

	def _receive(self) -> None:
		while True:
			page, _ = self.server.accept()
			room = socket.create_connection(("127.0.0.1", self.goal))
			for one, other in ((page, room), (room, page)):
				one.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
				waiting = queue.SimpleQueue()
				threading.Thread(target=self._take_in, args=(one, waiting), daemon=True).start()
				threading.Thread(target=self._pass_on, args=(other, waiting), daemon=True).start()

	def _take_in(self, source: socket.socket, waiting: queue.SimpleQueue) -> None:
		with contextlib.suppress(OSError):
			while data := source.recv(1 << 16):
				# It never takes exactly as long as the last time.
				waiting.put((time.monotonic() + self.seconds + random.uniform(0, 0.03), data))
		waiting.put((time.monotonic() + self.seconds, b""))

	def _pass_on(self, target: socket.socket, waiting: queue.SimpleQueue) -> None:
		with contextlib.suppress(OSError):
			while True:
				due, data = waiting.get()
				time.sleep(max(0.0, due - time.monotonic()))
				if not data:
					target.shutdown(socket.SHUT_RDWR)
				target.sendall(data)
				if not data:
					return


def launch(playwright, browser: str, flags: list[str] = []):
	"""A browser that has already shown an empty page. Now and then Chrome freezes at its start, and Playwright would wait
	for it forever."""
	if browser not in CHANNELS:
		return playwright.firefox.launch()
	for _ in range(START_TRIES):
		# Browsers ignore flags they don't know, so this one gives the process a name.
		name = f"red-horizon-check={RUN}-{secrets.token_hex(4)}"
		froze = threading.Event()
		patience = threading.Timer(STARTS_SECONDS, lambda: (froze.set(), stop_browsers(name)))
		patience.start()
		try:
			started = playwright.chromium.launch(channel=CHANNELS[browser], args=[*flags, f"--{name}"])
			started.new_page().close()
			return started
		except PlaywrightError:
			if not froze.is_set():
				raise
			print(f"      {browser} froze while starting, so another one tries", flush=True)
		finally:
			patience.cancel()
	raise Broken(f"{browser} froze {START_TRIES} times while starting")


def stop_browsers(name: str) -> None:
	subprocess.run(["pkill", "-9", "-f", name])


class Game:
	"""The game running in one browser page, with everything it logs and every error it hits."""

	def __init__(self, playwright, browser: str, url: str, slowdown: int = 1, uncapped: bool = False):
		self.log: list[str] = []
		self.read = 0
		self.errors: list[str] = []
		self.obeyed = 0
		self.asked_for: list[str] = []
		self.browser = launch(playwright, browser, ["--disable-frame-rate-limit", "--disable-gpu-vsync"] if uncapped else [])
		self.page = self.browser.new_page(viewport={"width": 1280, "height": 720})
		self.page.on("console", self._on_console)
		self.page.on("request", lambda request: self.asked_for.append(request.url))
		self.page.on("pageerror", lambda error: self.errors.append(f"page error: {error}"))
		self.page.on("requestfailed", lambda request: self.errors.append(f"request failed: {request.url}"))
		self.page.on("response", lambda r: r.status >= 400 and self.errors.append(f"HTTP {r.status}: {r.url}"))
		self.page.add_init_script(PROBE)
		if slowdown > 1:
			self.page.context.new_cdp_session(self.page).send("Emulation.setCPUThrottlingRate", {"rate": slowdown})
		self.page.goto(url)

	def _on_console(self, message) -> None:
		self.log.append(message.text)
		if message.type == "error":
			self.errors.append(message.text)

	def until(self, ready, problem: str, seconds: float = 6.0) -> None:
		deadline = time.monotonic() + seconds
		while not ready():
			if time.monotonic() > deadline:
				self.page.screenshot(path=BUILD / "broken.png")
				raise Broken("\n".join([problem, *self.errors[:10], f"The last it said: {[line[:90] for line in self.log[-4:]]}"]))
			self.page.wait_for_timeout(50)

	def js(self, expression: str, argument=None):
		return self.page.evaluate(expression, argument)

	def wait_for(self, line: str, seconds: float = 6.0) -> str:
		"""The next line of the log that starts like this, after the last one that was waited for."""
		found = lambda: next((i for i in range(self.read, len(self.log)) if self.log[i].startswith(line)), None)
		self.until(lambda: found() is not None, f"the game never said '{line}'", seconds)
		self.read = found() + 1
		return self.log[self.read - 1]

	def ready_for(self, level: str, times: int = 1) -> None:
		"""Waits until this level got ready for the so-manieth time. That can be before its briefing opens, or after."""
		self.until(lambda: self.log.count(f"prepared {level}") >= times, f"{level} never got ready", 40)

	def screen(self, name: str, seconds: float = 6.0) -> dict:
		"""Where the buttons are once this screen opens: name -> x, y, and whether it's picked."""
		self.buttons = json.loads(self.wait_for(f"screen {name} ", seconds).split(" ", 2)[2])
		return self.buttons

	def hide(self, is_hidden: bool) -> None:
		"""What another tab in front of it does."""
		self.js("hidden => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => hidden }); document.dispatchEvent(new Event('visibilitychange')); }", is_hidden)

	def buttons_on(self, name: str) -> list[str]:
		"""What the last page showed, if it was this one."""
		last = next((line for line in reversed(self.log) if line.startswith("screen ")), "")
		return [*json.loads(last.split(" ", 2)[2])] if last.startswith(f"screen {name} ") else []

	def stored(self, file: str) -> str:
		"""What the browser keeps of a file in user://, or nothing."""
		return self.js("""file => new Promise(done => {
			const open = indexedDB.open('/userfs');
			open.onerror = () => done('');
			open.onsuccess = () => {
				const files = open.result.transaction('FILE_DATA').objectStore('FILE_DATA').openCursor();
				files.onsuccess = () => {
					const found = files.result;
					if (found && !found.key.endsWith('/' + file)) return found.continue();
					open.result.close();
					done(found ? new TextDecoder().decode(found.value.contents) : '');
				};
			};
		})""", file)

	def press(self, button: str) -> None:
		self.page.mouse.click(*self.buttons[button][:2])

	def start_stress_test(self) -> None:
		"""In the levels that the address names after ?levels=, or in all of them."""
		self.screen("Title", 25)
		self.press("Stress test")

	def stress_reports(self) -> list[dict]:
		if self.errors:
			raise Broken("\n".join(self.errors[:10]))
		reports = [json.loads(line.removeprefix("stress ")) for line in self.log if line.startswith("stress {")]
		for report in reports:
			if report["fighting"] < 12:
				raise Broken(f"only {report['fighting']:.0f} guards fought in {report['level']}, so the numbers mean nothing")
		return reports

	def obey(self) -> None:
		"""Do what the tests ask for in the log, with real input: "please down key W", "please move 100 50"."""
		wishes = [line.split()[1:] for line in self.log if line.startswith("please ")]
		for verb, *what in wishes[self.obeyed:]:
			self.obeyed += 1
			if verb == "move":
				for step in range(1, 11):
					self.page.mouse.move(640 + int(what[0]) * step / 10, 360 + int(what[1]) * step / 10)
			elif what[0] == "button":
				getattr(self.page.mouse, verb)(button=what[1])
			else:
				key = what[1] if len(what[1]) > 1 else ("Digit" if what[1].isdigit() else "Key") + what[1]
				getattr(self.page.keyboard, verb)(key)


def run_the_tests(browser: str, folder: pathlib.Path, part: int) -> str:
	with served(folder) as url, sync_playwright() as playwright:
		game = Game(playwright, browser, f"{url}?part={part}/{TEST_PAGES}")
		try:
			game.page.mouse.move(640, 360)
			began = time.monotonic()
			game.until(lambda: game.obey() or "tests done" in game.log, "the tests never finished", 240)
			return f"part {part + 1} of the tests, {len(test_results(game.log + game.errors))} passed in {time.monotonic() - began:.0f} s"
		finally:
			game.browser.close()


def play_the_start(browser: str, folder: pathlib.Path) -> str:
	"""Change a setting, start a mission, pause, resume, and leave, the way a player would."""
	began = time.monotonic()
	with served(folder) as url, sync_playwright() as playwright:
		game = Game(playwright, browser, url)
		try:
			game.wait_for("ready", 25)
			booted = time.monotonic() - began
			game.screen("Title")
			game.press("Credits")
			game.screen("Credits")
			game.page.screenshot(path=BUILD / f"credits-{browser}.png")
			game.press("Done")
			game.screen("Title")
			game.press("Settings")
			if game.screen("SettingsScreen")["Low"][2]:
				raise Broken("the graphics are on Low before anyone chose that")
			game.press("Low")
			game.until(lambda: "quality=0" in game.stored("settings.cfg"), "the browser never stored the settings", 10)
			# Without this, what the old page says while it reloads could pass for the new one being ready.
			game.ready_for("forest")
			before, began_again = game.log.count("prepared forest"), time.monotonic()
			game.page.reload()
			game.screen("Title", 25)
			game.press("Settings")
			if not game.screen("SettingsScreen")["Low"][2]:
				raise Broken("the settings are gone after a refresh")
			game.press("Done")
			game.screen("Title")
			game.press("Play")
			game.screen("RegionScreen")
			game.press("Plan the mission")
			game.screen("Briefing")
			game.ready_for("forest", before + 1)
			loaded = time.monotonic() - began_again
			game.press("Deploy")
			game.until(lambda: game.js("!!document.pointerLockElement"), "Deploy did not capture the mouse")
			game.wait_for("playing")
			game.until(lambda: game.js("probe.audio?.state === 'running' && probe.sounds > 0"), "no sound after Deploy")
			game.page.wait_for_timeout(1000)
			shot = game.page.screenshot(path=BUILD / f"{folder.name}-{browser}.png")
			# ponytail: a blank 1280x720 PNG is a few KB; decode the pixels if this ever misfires.
			if len(shot) < 20_000:
				raise Broken("the screen looks blank")

			for hidden, line in ((True, "hidden"), (False, "visible")):
				game.hide(hidden)
				game.wait_for(line)
				game.until(lambda: (game.js("probe.heard()") > 0) == (line == "visible"), f"the wrong sounds play while the page is {line}")

			questions = []
			game.page.on("dialog", lambda dialog: (questions.append(dialog.type), dialog.dismiss()))
			game.js("setTimeout(() => location.reload())")
			game.until(lambda: questions == ["beforeunload"], "a refresh, or closing the page, throws the mission away without asking")
			game.page.wait_for_timeout(500)
			if not game.js("!!document.pointerLockElement"):
				# Firefox takes the mouse to ask that.
				game.wait_for("paused")
				game.screen("Pause")
				game.press("Resume")
				game.wait_for("playing")

			for name, release in {
				"Esc": lambda: game.page.keyboard.press("Escape"),
				"the browser's own Esc": lambda: game.js(f"(() => {{ {BROWSER_ESC} }})()"),
			}.items():
				release()
				game.until(lambda: not game.js("!!document.pointerLockElement"), f"{name} did not release the mouse")
				game.wait_for("paused")
				game.screen("Pause")
				game.press("Resume")
				game.until(lambda: game.js("!!document.pointerLockElement"), f"Resume did not recapture the mouse after {name}")
				game.wait_for("playing")
				game.page.wait_for_timeout(1000)  # some errors only start a moment into play
			game.page.keyboard.press("Escape")
			game.screen("Pause")
			game.press("Leave mission")
			game.screen("RegionScreen")
			game.ready_for("forest", before + 2)
			if game.js("window.onbeforeunload") is not None:
				raise Broken("the page doesn't let anyone go, even without a mission")
			if game.errors:
				raise Broken("\n".join(game.errors[:10]))
		finally:
			game.browser.close()
	return f"start screen after {booted:.1f} s, mission ready {loaded:.1f} s after a refresh"


def play_to_the_end(browser: str, folder: pathlib.Path) -> str:
	"""Lose a mission, try again, win it, and try out what that earned, all without a refresh. Keys that only debug builds
	know bring on the end."""
	with served(folder) as url, sync_playwright() as playwright:
		game = Game(playwright, browser, url)
		try:
			game.wait_for("ready", 25)
			game.js("window.hasStayed = true")
			game.screen("Title")
			game.press("Play")
			game.screen("RegionScreen")
			game.press("Plan the mission")
			for times, (key, button) in enumerate((("F10", "Try again"), ("F9", "To the map")), 1):
				game.screen("Briefing")
				game.ready_for("forest", times)
				game.press("Deploy")
				# On foot, which is how a mission starts unless the player chooses otherwise, there's no ride to sit through.
				game.wait_for("deployed", 15)
				game.page.wait_for_timeout(500)
				game.page.keyboard.press(key)
				# The helicopter takes 11 s to come and leave.
				game.wait_for("ended", 40)
				game.screen("Debrief")
				if game.js("!!document.pointerLockElement"):
					raise Broken("the debriefing keeps the mouse")
				game.page.screenshot(path=BUILD / f"debrief-{key}-{browser}.png")
				game.press(button)
			game.screen("RegionScreen")
			game.press("Loadouts")
			game.screen("LoadoutScreen")
			game.page.screenshot(path=BUILD / f"loadouts-{browser}.png")
			game.press("Parts for Lead's main weapon")
			game.screen("GunsmithScreen")
			game.press("Red dot")
			game.until(lambda: "forest" in game.stored("progress.cfg") and "rifle suppressor red_dot" in game.stored("progress.cfg"), "the browser never stored the win and the new sight", 10)
			plan_without_a_connection(game, "range", "Firing range", "stalled", browser)
			game.press("Try again")
			game.screen("Briefing")
			game.ready_for("range")
			game.press("Deploy")
			game.wait_for("deployed", 15)
			game.page.mouse.down(button="right")
			game.page.wait_for_timeout(1500)
			game.page.mouse.down()
			game.page.wait_for_timeout(300)
			game.page.mouse.up()
			game.page.screenshot(path=BUILD / f"range-{browser}.png")
			if not game.js("window.hasStayed"):
				raise Broken("the page was loaded again")
			if game.errors:
				raise Broken("\n".join(game.errors[:10]))
			return "lost, tried again, won, and tried a red dot on the range"
		finally:
			game.browser.close()


def plan_without_a_connection(game: Game, level: str, button: str, how: str, browser: str) -> None:
	"""The briefing has to say what's wrong, and offer another try. That takes longer if the server just never answers."""
	game.page.route(f"**/{level}.pck", lambda route: route.abort() if how == "broken" else None)
	game.press(button)
	game.screen("Briefing")
	if "Try again" not in game.buttons:
		game.screen("Briefing", 6 if how == "broken" else 20)
	if "Try again" not in game.buttons:
		raise Broken("without a connection, the briefing doesn't offer another try")
	game.page.screenshot(path=BUILD / f"no-connection-{how}-{browser}.png")
	game.page.unroute(f"**/{level}.pck")
	game.errors.clear()


def plan_a_route(game: Game) -> None:
	"""Send Vega somewhere on the map of the first level: before the mission, and in the middle of it, when the browser holds the mouse."""
	mouse, keys = game.page.mouse, game.page.keyboard
	is_there = "deployed" in game.log
	if is_there:
		# The game's own cursor starts in the middle of the map, wherever the browser thinks the mouse is.
		mouse.move(715, 348)
		keys.press("m")
	else:
		game.press("Plan the routes")
		game.screen("PlanScreen")
	game.page.wait_for_timeout(300)
	keys.press("3")
	mouse.move(*((600, 500) if is_there else (640, 470)), steps=10)
	game.page.wait_for_timeout(200)
	mouse.down()
	game.page.wait_for_timeout(50)
	mouse.up()
	game.wait_for("planned")
	if is_there:
		keys.press("m")
	else:
		game.press("Done")
		game.screen("Briefing")


def play_every_mission(browser: str, folder: pathlib.Path) -> str:
	"""Start as a new player and win one mission after the other, up to the last."""
	places = re.findall(r'Place\.new\(&"(\w+)", "([^"]+)"', (ROOT / "mission/region.gd").read_text().split("static var RANGE")[0])
	last = places[-1][1]
	with served(folder) as url, sync_playwright() as playwright:
		game = Game(playwright, browser, url)
		try:
			game.wait_for("ready", 25)
			game.screen("Title")
			game.press("Play")
			slowest = 0.0
			for level, title in places:
				game.screen("RegionScreen")
				if title != last:
					game.press(last)
					game.press("Plan the mission")
					game.page.wait_for_timeout(300)
					if any(line.startswith("screen Briefing") for line in game.log[game.read:]):
						raise Broken(f"{last} is open before {title} is won")
				game.press(title)
				if any(address.endswith(f"/{level}.pck") for address in game.asked_for):
					raise Broken(f"{title} was downloaded before anyone picked it")
				began = time.monotonic()
				if level == places[1][0]:
					plan_without_a_connection(game, level, "Plan the mission", "broken", browser)
					game.press("Try again")
				else:
					game.press("Plan the mission")
				game.screen("Briefing")
				game.ready_for(level)
				slowest = max(slowest, time.monotonic() - began)
				game.page.screenshot(path=BUILD / f"briefing-{level}-{browser}.png")
				if level == places[0][0]:
					plan_a_route(game)
				game.press("Deploy")
				game.wait_for("deployed", 25)
				game.page.wait_for_timeout(2500)
				if level == places[0][0]:
					plan_a_route(game)
				game.page.screenshot(path=BUILD / f"mission-{level}-{browser}.png")
				game.page.keyboard.press("F9")
				game.page.wait_for_timeout(200)
				game.page.keyboard.press("F9")
				game.wait_for("ended", 20)
				game.screen("Debrief")
				game.page.screenshot(path=BUILD / f"debrief-{level}-{browser}.png")
				game.press("To the map")
			game.screen("RegionScreen")
			# Browsers never let go of a recording, and a phone or an old laptop runs out of memory.
			recordings, files = game.js("probe.recordings"), len([*(ROOT / "sounds").rglob("*.ogg"), *(ROOT / "sounds").rglob("*.wav")])
			if recordings > files:
				raise Broken(f"{recordings} recordings were unpacked, but there are only {files}")
			if game.errors:
				raise Broken("\n".join(game.errors[:10]))
			return f"won every mission from the first to the last, each ready within {slowest:.1f} s, {recordings} of {files} recordings unpacked"
		finally:
			game.browser.close()


def meet(playwright, address: str, kinds: list[str], said: list[str]) -> tuple[list[Game], str]:
	"""Opens these browsers. The first one starts a room, and the others join with its code. Gives the code, too."""
	pages = [Game(playwright, kind, address) for kind in kinds]
	for page in pages:
		page.screen("Title", 40)
		page.press("Play together")
		page.screen("Together")
	pages[0].press("Start a room")
	pages[0].screen("RegionScreen", 20)
	code = next(line.split()[0] for line in said if " listening " in line)
	for page in pages[1:]:
		join(page, code)
	return pages, code


def join(page: Game, code: str) -> None:
	page.press("Code")
	page.page.wait_for_timeout(200)
	# As fast as people type. Within one slow frame, the game would hear of a click before the letters.
	page.page.keyboard.type(code.lower(), delay=80)
	page.page.wait_for_timeout(200)
	page.press("Join")
	page.until(lambda: any(line.startswith("screen ") and "Leave room" in line for line in page.log), f"nobody gets in with {code}", 15)


def play_together(browser: str, folder: pathlib.Path) -> str:
	"""Four people in four browsers, whose messages need 150 ms there and back. They fire together, two of them only come in the
	middle of a fight, one looks away, one disappears, and one goes mad."""
	with served(folder) as url, tempfile.TemporaryDirectory() as temporary, sync_playwright() as playwright:
		wishes = pathlib.Path(temporary) / "wishes"
		wishes.touch()
		with lobby(0, "res://tests/arranged_door.tscn", f"--wishes={wishes}") as (port, run, said):
			address = f"{url}?together&server=ws://127.0.0.1:{Detour(port, 0.075).port}"
			everyone: list[Game] = []

			def hear(line: str, problem: str, seconds: float = 6) -> str:
				everyone[0].until(lambda: any(line in one for one in said), problem, seconds)
				return next(one for one in reversed(said) if line in one)

			def wish(words: str) -> None:
				before = len(said)
				with wishes.open("a") as file:
					file.write(words + "\n")
				everyone[0].until(lambda: any(f"granted {words}" in one for one in said[before:]), f"the room never granted '{words}'")

			def agree(pages: list[Game], when: str) -> dict:
				"""Everyone has to see what's true, as soon as they've heard of it. That takes a while on a busy computer."""
				for _ in range(9):
					everyone[0].page.wait_for_timeout(700)
					wish("tell")
					truth = json.loads(hear(" truth ", "the room says nothing").split(" truth ", 1)[1])
					wrong = {}
					for number, page in enumerate(pages, 1):
						page.page.keyboard.press("Digit8")
						seen = json.loads(page.wait_for("seen ").removeprefix("seen "))
						wrong |= {(number, key): (seen[key], truth[key]) for key in truth if seen[key] != truth[key]}
					if not wrong:
						return truth
				raise Broken(f"{when}, these pages don't agree with the room: {wrong}")

			def expect_people(number: int, when: str) -> None:
				steered = json.loads(hear(" steered ", "the room says nothing").split(" steered ", 1)[1])
				if steered.count(True) != number:
					raise Broken(f"{when}, there should be {number} people at the controls, but it's {steered}")

			def set_out(page: Game, button: str) -> None:
				page.until(lambda: "prepared forest with friends" in page.log, "the forest never got ready", 40)
				page.page.wait_for_timeout(300)
				page.press(button)

			try:
				everyone, code = meet(playwright, address, ["chrome", "firefox"], said)
				host, friend = everyone
				host.press("Plan the mission")
				for page in everyone:
					page.screen("Briefing")
				host.press("Day")
				for page in everyone:
					set_out(page, "Ready")
				for page in everyone:
					page.wait_for("deployed", 20)
				room = subprocess.run(["pgrep", "-P", str(run.pid)], capture_output=True, text=True).stdout.split()[0]
				cost = lambda: subprocess.run(["ps", "-o", "time=,rss=", "-p", room], capture_output=True, text=True).stdout.split()
				began, cost_before = time.monotonic(), cost()[0]

				# Two people and a mate of the computer's, at once.
				wish("calm")
				wish("gather 4 6")
				host.page.wait_for_timeout(700)
				wish("mark 4")
				host.page.wait_for_timeout(500)
				for page in everyone:
					page.page.keyboard.press("Digit6")
				# Which of the computer's mates is nearest depends on where the guards found room, and sometimes that one has to
				# creep a long way to a place with a clear line. If a busy computer holds up one of the pages for a second, the
				# room plays for that person, until they're back and take their guard again.
				for _ in range(50):
					host.page.wait_for_timeout(500)
					wish("tell")
					marks = hear(" marks ", "nobody has a mark")
					if marks.count("Locked") == 3 and marks.endswith(('["Lead", "Ash", "Kite"]', '["Lead", "Ash", "Vega"]')):
						break
				else:
					raise Broken(f"after 25 s there's a mark without a shot, or with the wrong one: {marks}, {hear(' steered ', '')}")
				wish("countdown")
				for page in everyone:
					page.wait_for("fired together", 15)
				host.page.wait_for_timeout(800)
				fell = [int(line.split()[-1]) for line in said if " fell " in line]
				if len(fell) != 3 or max(fell) - min(fell) > 25:
					raise Broken(f"of three guards, {len(fell)} fell, at ticks {fell}")

				# In the middle of a fight, two more come.
				wish("fight")
				newcomers = [Game(playwright, kind, address) for kind in ("chrome", "firefox")]
				everyone += newcomers
				for page in newcomers:
					page.screen("Title", 40)
					page.press("Play together")
					page.screen("Together")
					join(page, code)
					page.screen("Briefing")
				for page in newcomers:
					set_out(page, "Join them")
				for page in newcomers:
					page.wait_for("deployed", 15)
				for page in everyone:
					page.page.mouse.down()
				host.page.wait_for_timeout(1500)
				for number, page in enumerate(everyone, 1):
					page.page.mouse.up()
					page.page.screenshot(path=BUILD / f"together-{number}.png")
				wish("calm")
				wish("reinforce")
				wish("calm")
				agree(everyone, "after the fight")

				# Everyone walks, and has to look on every other page the way they do on their own. If somebody meets a tree, which is
				# where mates like to stand in a fight, they all turn and try again.
				for left in (640, 240, 60):
					for number, page in enumerate(everyone):
						page.page.mouse.move(left + number * 150, 360, steps=8)
						page.page.keyboard.down("KeyW")
					host.page.wait_for_timeout(700)
					for page in everyone:
						page.page.keyboard.press("Digit7")
					host.page.wait_for_timeout(1200)
					for page in everyone:
						page.page.mouse.move(left + 420, 360, steps=30)
					walks = [json.loads(page.wait_for("walked ", 10).removeprefix("walked ")) for page in everyone]
					for page in everyone:
						page.page.keyboard.up("KeyW")
					# Everyone's places at the moments that all pages have noted.
					moments = sorted(set.intersection(*(set(page["noted"]) for page in walks)), key=int)
					if len(moments) < 4:
						raise Broken(f"the pages wrote down different moments: {[sorted(page['noted']) for page in walks]}")
					metres = {walker["own"]: math.dist(walker["noted"][moments[0]][walker["own"]], walker["noted"][moments[-1]][walker["own"]]) for walker in walks}
					if min(metres.values()) >= 1.5:
						break
				else:
					raise Broken(f"somebody can't walk, whichever way they turn. That's how many metres they got: {metres}")
				roughest = worst = furthest_off = 0.0
				for walker in walks:
					who = walker["own"]
					own = walker["walks"][who][0]
					for other in walks:
						shown, at_worst = other["walks"][who]
						roughest, worst = max(roughest, shown - own), max(worst, at_worst)
						# Others see them about a third of a second later than they do themselves.
						off = max(math.dist(other["noted"][moment][who], walker["noted"][moment][who]) for moment in moments)
						furthest_off = max(furthest_off, off)
						# On a busy computer, messages get held up for a moment. That may show, but not as a jump.
						if shown > max(own, 1.5) + 0.5 or at_worst > 11 or off > 3:
							raise Broken(f"person {who} walks {metres[who]:.1f} m and changes their speed by {own} m/s, but someone else sees them up to {off:.1f} m away from there, and {shown} m/s, at worst {at_worst}")

				# Someone looks at another tab for a while, and the computer plays for them.
				wish("fight")
				newcomers[1].hide(True)
				host.page.wait_for_timeout(3000)
				wish("tell")
				expect_people(3, "while one page is in the background")
				newcomers[1].hide(False)
				host.page.wait_for_timeout(700)
				wish("calm")
				agree(everyone, "after one page was in the background")
				expect_people(4, "after that page has come back")

				# Someone's computer breaks down, and somebody else sends nothing but junk.
				wish("fight")
				friend.browser.close()
				newcomers[0].js("() => { for (let i = 0; i < 40; i++) probe.socket.send(new Uint8Array(300)); }")
				newcomers[0].until(lambda: "Join" in newcomers[0].buttons_on("Together"), "junk doesn't get anyone thrown out", 6)
				host.page.wait_for_timeout(1500)
				wish("calm")
				agree([host, newcomers[1]], "after two of them left")
				expect_people(2, "after two of them left")
				everyone.remove(friend)

				wish("win")
				for page in (host, newcomers[1]):
					page.wait_for("ended", 15)
				if "To the map" not in host.screen("Debrief") or "To the map" in newcomers[1].screen("Debrief"):
					raise Broken("the wrong one can decide what's next")
				seconds = time.monotonic() - began
				minutes, rest = cost()[0].split(":")
				busy = (int(minutes) * 60 + float(rest) - int(cost_before.split(":")[0]) * 60 - float(cost_before.split(":")[1])) / seconds
				memory = int(cost()[1]) / 1024
				newcomers[1].press("Leave room")
				newcomers[1].screen("Together")
				if problems := [error for page in everyone for error in page.errors] + [line for line in said if "ERROR" in line]:
					raise Broken("\n".join(problems[:10]))
				return (f"four people played together: fired within {(max(fell) - min(fell)) / 60:.2f} s, moved smoothly ({roughest:+.1f} m/s, at worst {worst:.1f}, and {furthest_off:.1f} m behind), came, left, and agreed. "
					f"The room took {busy:.0%} of a processor core and {memory:.0f} MB")
			except Broken as problem:
				(BUILD / "together-room.txt").write_text("\n".join(said))
				for number, page in enumerate(everyone, 1):
					(BUILD / f"together-page-{number}.txt").write_text("\n".join(page.log))
				raise Broken(f"{problem}\nthe room said: {said[-8:]}, and all of it is in build/together-room.txt, next to what the pages said") from None
			finally:
				for page in everyone:
					page.browser.close()


def meet_like_friends(browser: str, folder: pathlib.Path) -> str:
	"""What players get, with the real room: start and join, ride in, look into the menu, come back, and leave."""
	with served(folder) as url, lobby() as (port, _, said), sync_playwright() as playwright:
		pages: list[Game] = []
		try:
			pages, _ = meet(playwright, f"{url}?server=ws://127.0.0.1:{port}", ["chrome", "firefox"], said)
			pages[0].press("Plan the mission")
			for page in pages:
				page.screen("Briefing")
			pages[0].press("Truck")
			for page in pages:
				page.until(lambda: "prepared forest with friends" in page.log, "the forest never got ready", 40)
				page.page.wait_for_timeout(300)
				page.page.screenshot(path=BUILD / f"room-{len(page.buttons)}.png")
				page.press("Ready")
			for page in pages:
				page.wait_for("deployed", 40)
			pages[1].page.wait_for_timeout(800)
			pages[1].page.keyboard.press("Escape")
			pages[1].wait_for("paused")
			pages[1].screen("Pause")
			pages[1].page.wait_for_timeout(600)
			pages[1].page.screenshot(path=BUILD / "room-pause.png")
			pages[1].press("Resume")
			pages[1].wait_for("deployed")
			for page in pages:
				page.page.keyboard.press("Escape")
				page.wait_for("paused")
				page.screen("Pause")
				page.press("Leave room")
				page.screen("Together")
			if problems := [error for page in pages for error in page.errors] + [line for line in said if "ERROR" in line]:
				raise Broken("\n".join(problems[:10]))
			return "two friends met, rode in together, and left again"
		finally:
			for page in pages:
				page.browser.close()


# What stands in the way, what the page does about it before the game starts, and what it has to say. The last one is whether
# there's a button to go on anyway.
class Obstacle(typing.NamedTuple):
	"""Something that keeps people from playing."""
	# Some of what the page has to say about it.
	words: str
	# Fakes it before the page loads.
	script: str = ""
	# This one doesn't arrive the way it should...
	file: str = ""
	# ...but like this. With a status of 0 the connection breaks, and without an answer nothing ever comes.
	answer: dict | None = None
	# Whether the page has a button that starts the game anyway, or once the file is all right.
	starts: bool = True


NO_WEBGL_2 = ("const real = HTMLCanvasElement.prototype.getContext; HTMLCanvasElement.prototype.getContext = function (kind, how, ...rest)"
	" { return kind === 'webgl2' && %s ? null : real.call(this, kind, how, ...rest); };")
# Seconds pass like minutes, until somebody presses "Try again".
NO_PATIENCE = ("if (performance.getEntriesByType('navigation')[0]?.type !== 'reload') { const real = performance.now.bind(performance);"
	" performance.now = () => real() * 30; }")
OBSTACLES = {
	"an old browser": Obstacle("can't run the game", "delete window.WebGL2RenderingContext;" + NO_WEBGL_2 % "true", starts=False),
	"no WebAssembly": Obstacle("can't run the game", "delete window.WebAssembly;", starts=False),
	"a phone": Obstacle("mouse and a keyboard", "const real = window.matchMedia; window.matchMedia = query => query.includes('pointer') ? { matches: false } : real.call(window, query);"),
	"no graphics chip": Obstacle("hardware acceleration", NO_WEBGL_2 % "how?.failIfMajorPerformanceCaveat"),
	# Current versions of Chrome don't fall back on the processor any more.
	"no hardware acceleration": Obstacle("hardware acceleration", NO_WEBGL_2 % "true", starts=False),
	"no loader": Obstacle("download failed", file="index.js", answer={"status": 404, "body": "Not found"}),
	"half a loader": Obstacle("download failed", file="index.js", answer={"status": 200, "content_type": "text/javascript", "body": "const Engine = ("}),
	"a loader that never comes": Obstacle("download has stopped", NO_PATIENCE, "index.js"),
	"no connection": Obstacle("download failed", file="index.wasm", answer={"status": 0}),
	"a download that stops": Obstacle("download has stopped", NO_PATIENCE, "index.wasm"),
	"half an engine": Obstacle("download is broken", file="index.wasm", answer={"status": 200, "content_type": "application/wasm", "body": b"\0asm\1\0\0\0\1"}),
	"a login page instead of the game": Obstacle("download is broken", file="index.pck", answer={"status": 200, "content_type": "text/html", "body": "<h1>Welcome to our Wi-Fi</h1>"}),
}


def meet_an_obstacle(driver, url: str, name: str, picture: pathlib.Path) -> None:
	"""Instead of a black screen, there's a sentence that people can do something with."""
	words, script, file, answer, starts = OBSTACLES[name]
	held: list = []
	page = driver.new_page(viewport={"width": 1280, "height": 720})
	log: list[str] = []
	page.on("console", lambda message: log.append(message.text))
	said = lambda: page.evaluate("document.getElementById('cover').hidden ? 'nothing, and shows the game' : document.body.innerText")

	def until(is_done, trouble, seconds: float) -> None:
		deadline = time.monotonic() + seconds
		while not is_done():
			if time.monotonic() > deadline:
				raise Broken(trouble())
			page.wait_for_timeout(50)

	try:
		page.add_init_script(script)
		if file and not answer:
			# Only the first time. If it came later after all, the page would go on without the button.
			page.route(f"**/{file}", held.append, times=1)
		elif file:
			page.route(f"**/{file}", lambda route: route.fulfill(**answer) if answer["status"] else route.abort())
		page.goto(url, wait_until="commit")
		page.wait_for_selector("#cover", state="attached")
		until(lambda: words in said(), lambda: f"the page says {said()!r}", 10)
		page.screenshot(path=picture)
		if starts:
			if answer:
				page.unroute(f"**/{file}")
			page.get_by_role("button").click()
			until(lambda: "ready" in log, lambda: "the button doesn't start the game", 30)
		if name == "no connection":
			# While the game runs, the graphics chip gives up.
			page.evaluate("document.querySelector('canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext()")
			until(lambda: "stopped working" in said(), lambda: f"after that the graphics chip gives up, and the page says {said()!r}", 5)
	finally:
		for route in held:
			with contextlib.suppress(PlaywrightError):
				route.abort()
		page.close()


def tell_who_cant_play(browser: str, folder: pathlib.Path) -> str:
	troubles = []
	with served(folder) as url, sync_playwright() as playwright:
		driver = launch(playwright, browser)
		try:
			for name in OBSTACLES:
				try:
					meet_an_obstacle(driver, url, name, BUILD / f"obstacle-{name.replace(' ', '-')}-{browser}.png")
				except (Broken, PlaywrightError) as trouble:
					troubles.append(f"{name}: " + str(trouble).splitlines()[0])
		finally:
			driver.close()
	if troubles:
		raise Broken("; ".join(troubles))
	return "whoever can't play is told why: " + ", ".join(OBSTACLES)


def run_the_stress_scene(browser: str, folder: pathlib.Path) -> str:
	"""One level of the stress test, to catch script errors that a release build would hide."""
	with served(folder) as url, sync_playwright() as playwright:
		game = Game(playwright, browser, f"{url}?levels=forest")
		try:
			game.start_stress_test()
			game.until(lambda: "stress done" in game.log, "the stress test never finished", 60)
			return f"stress test runs, {game.stress_reports()[0]['fighting']:.0f} guards fought"
		finally:
			game.browser.close()


def installed_browsers() -> list[str]:
	with sync_playwright() as playwright:
		try:
			launch(playwright, "edge").close()
		except PlaywrightError:
			print("skip  edge     isn't on this computer", flush=True)
			return ["chrome", "firefox"]
	return ["chrome", "firefox", "edge"]


def check(browsers: list[str]) -> int:
	if unknown := set(browsers) - {*CHANNELS, "firefox"}:
		raise Broken(f"doesn't know the browser {', '.join(unknown)}")
	# The debug build reports script errors; the release build is the one players get.
	folders = [export("web-debug", mode="debug"), export("web")]
	tests = export("web-tests", "Web tests", "debug")
	# Friends play together in both. How evenly they see each other move depends on how busy this computer is, so that comes
	# first, with nothing beside it.
	first = [] if browsers else [(play_together, "both", tests)]
	jobs = [] if browsers else [(meet_like_friends, "both", folders[1])]
	browsers = browsers or installed_browsers()
	jobs += [(run_the_tests, browser, tests, part) for browser in browsers for part in range(TEST_PAGES)]
	jobs += [(play_the_start, browser, folder) for folder in folders for browser in browsers]
	jobs += [(tell_who_cant_play, browser, folders[1]) for browser in browsers]
	jobs += [(one, browser, folders[0]) for one in (play_every_mission, play_to_the_end, run_the_stress_scene) for browser in browsers]
	failed = 0
	running: dict = {}

	def give_up() -> None:
		print(f"FAIL  still busy after {CHECK_SECONDS} s:", *(f"{what.__name__} {' '.join(map(str, [browser, folder.name, *more]))}" for job, (what, browser, folder, *more) in running.items() if not job.done()), sep="\n      ", flush=True)
		faulthandler.dump_traceback()
		stop_browsers(f"red-horizon-check={RUN}")
		os._exit(1)

	patience = threading.Timer(CHECK_SECONDS, give_up)
	patience.daemon = True
	patience.start()
	for batch in (first, jobs):
		with concurrent.futures.ThreadPoolExecutor(8) as pool:
			running = {pool.submit(*job): job for job in batch}
			for result in concurrent.futures.as_completed(running):
				what, browser, folder, *_ = running[result]
				try:
					print(f"ok    {browser:8} {folder.name:12} {result.result()}", flush=True)
				except Exception as problem:  # report every browser, not just the first to break
					failed += 1
					print(f"FAIL  {browser:8} {folder.name:12} {what.__name__}: {problem}", flush=True)
	patience.cancel()
	return failed


def sizes(build: pathlib.Path) -> str:
	compressed = lambda files: sum(len(gzip.compress(file.read_bytes(), 6)) for file in files) / 1048576
	return (f"first download {compressed(file for file in build.iterdir() if file.is_file()):.1f} MB compressed, "
		f"and later {', '.join(f'{file.stem} {compressed([file]):.2f} MB' for file in sorted((build / 'zones').iterdir()))}")


def stress(names: list[str]) -> int:
	build = export("web")
	print(sizes(build) + "\n")
	print(f"{'slowdown':>8} {'level':<11}{'guards':>7}{'fps':>7}{'slowest 1%':>12}{'CPU ms':>8}{'slowest':>9}{'physics':>9}"
		f"{'draws':>7}{'triangles':>11}{'nodes':>8}{'memory':>8}")
	# One at a time: running these side by side would spoil the timings. The first isn't held to 60 fps.
	for slowdown, uncapped in ((1, True), (LAPTOP, False)):
		with served(build) as url, sync_playwright() as playwright:
			game = Game(playwright, "chrome", f"{url}?levels={','.join(names)}", slowdown, uncapped)
			try:
				game.start_stress_test()
				game.page.set_viewport_size({"width": 1920, "height": 1080})
				game.until(lambda: "stress done" in game.log, "the stress test never finished", 150)
				chip = game.js("probe.gl.getParameter(probe.gl.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL)")
				if re.search("swiftshader|llvmpipe|software", chip, re.I):
					raise Broken(f"no real graphics chip, so the numbers would mean nothing: {chip}")
				for r, sample in zip(game.stress_reports(), game.js("probe.samples"), strict=True):
					r |= sample
					print(f"{slowdown:>7}x {r['level']:<11}{r['fighting']:>7.0f}{r['fps']:>7.0f}{r['slow_fps']:>12.0f}{r['cpu_ms']:>8.1f}"
						f"{r['cpu_slow_ms']:>9.1f}{r['physics_worst_s'] * 1000:>9.1f}{r['draw_calls']:>7.0f}"
						f"{r['triangles']:>11,.0f}{r['nodes']:>8.0f}{r['memory_mb']:>5.0f} MB")
				game.page.screenshot(path=BUILD / "stress.png")
			finally:
				game.browser.close()
	print(f"\nmeasured on {chip}")
	return 0


def main() -> int:
	command, *names = sys.argv[1:] or [""]
	try:
		if command == "test":
			return test(names)
		if command == "bake":
			return bake(names)
		if command == "build":
			folder = export("web")
			print(f"built {folder}: {sizes(folder)}\nzipped {shutil.make_archive(str(BUILD / 'red-horizon-web'), 'zip', folder)}\npacked {pack_server(folder)}")
			return 0
		if command == "check":
			return check(names)
		if command == "play":
			return play(names)
		if command == "balance":
			return balance(names)
		if command == "soak":
			return soak()
		if command == "stress":
			return stress(names)
		if command == "serve":
			with served(export("web"), 8060) as url, lobby(LOBBY_PORT):
				print(f"playing at {url} (Ctrl+C to stop). Open it twice to play together")
				with contextlib.suppress(KeyboardInterrupt):
					threading.Event().wait()
			return 0
	except Broken as problem:
		print(f"FAIL  {problem}")
		return 1
	print(__doc__)
	return 2


if __name__ == "__main__":
	sys.exit(main())
