"""Builds the models in world/props/. Runs inside Blender, see docs/art.md. WHICH is a list of names, or everything."""
import importlib
import math
import pathlib
import random
import sys
import time

ROOT = pathlib.Path(globals().get("PROJECT", "."))
# What to build, from whoever calls this or from Blender's command line. Nothing means everything.
WHICH = globals().get("WHICH") or (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
sys.path.insert(0, str(ROOT / "tools/blender"))
import kit

importlib.reload(kit)
from kit import Model

PROPS = {}
# Paints that belong to Red Horizon, and those everybody uses.
OLIVE, SAND, GREY = ("plate", 0.36, 0.37, 0.31), ("plate", 0.5, 0.45, 0.37), ("plate", 0.45, 0.46, 0.47)
DARK, BLACK, WHITE = ("plate", 0.28, 0.285, 0.295), ("plate", 0.12, 0.12, 0.125), ("plate", 0.78, 0.79, 0.78)
RED, ORANGE = ("plate", 0.62, 0.11, 0.05), ("plate", 0.8, 0.42, 0.07)
STEEL, RAW = ("steel", 0.46, 0.47, 0.48), ("steel", 0.62, 0.62, 0.62)
GLASS, RUST, RUBBER = ("steel", 0.13, 0.16, 0.18), ("plate", 0.42, 0.24, 0.15), ("grip", 0.2, 0.2, 0.2)
HOT, COLD, WARM, AMBER = (1.0, 0.13, 0.04), (0.5, 0.95, 1.0), (1.0, 0.6, 0.28), (1.0, 0.55, 0.1)


def prop(name, **shade):
	def keep(make):
		PROPS[name] = (make, shade)
		return make
	return keep


@prop("crate_1", ground=True)
def crate_1():
	"""A supply case, 0.9 m each way, that can be stacked."""
	m = Model(3)
	m.box((0.8, 0.8, 0.8), (0, 0.45, 0), OLIVE, 0.02)
	for x in (-1, 1):
		for z in (-1, 1):
			m.box((0.13, 0.9, 0.13), (x * 0.385, 0.45, z * 0.385), DARK, 0.022)
			for y in (0.075, 0.825):
				m.box((0.17, 0.14, 0.17), (x * 0.365, y, z * 0.365), GREY, 0.025)
	for turn in range(4):
		with m.at(turn=(0, turn * 90, 0)):
			for y in (0.06, 0.84):
				m.box((0.62, 0.1, 0.07), (0, y, 0.405), DARK, 0.015)
			m.prism([(-0.27, -0.24), (0.27, -0.24), (0.3, -0.2), (0.3, 0.2), (0.27, 0.24), (0.1, 0.24), (0.07, 0.21), (-0.07, 0.21), (-0.1, 0.24), (-0.27, 0.24), (-0.3, 0.2), (-0.3, -0.2)],
				0.03, (0, 0.45, 0.405), OLIVE, 0.008, axis="z")
			m.trim("hazard" if turn % 2 else "slots", (-0.24, 0.28, 0.42), (0.24, 0.28, 0.42), 0.06, "z", OLIVE[1:])
			m.trim("light", (-0.12, 0.735, 0.44), (0.12, 0.735, 0.44), 0.035, "z", HOT)
			m.decal("emblem" if turn % 2 == 0 else "number", (0, 0.47, 0.42), 0.27, "z", colour=(0.62, 0.6, 0.55) if turn % 2 == 0 else OLIVE[1:])
	m.box((0.56, 0.05, 0.56), (0, 0.87, 0), DARK, 0.015)
	m.decal("hatch", (0, 0.895, 0), 0.4, "y", "-z", OLIVE[1:])
	return m


def drum(m, paint, light, name):
	for y in (0.04, 0.335, 0.62, 0.91):
		m.cyl(0.36, 0.05, (0, y, 0), DARK, sides=20, bevel=0.015)
	m.cyl(0.335, 0.9, (0, 0.47, 0), paint, sides=20, bevel=0.02)
	m.cyl(0.33, 0.03, (0, 0.925, 0), DARK, sides=20, hole=0.29, deep=0.025)
	m.cyl(0.05, 0.035, (0.17, 0.925, 0.06), RAW, sides=10)
	m.cyl(0.035, 0.03, (-0.18, 0.92, -0.05), RAW, sides=10)
	for turn in (0, 180):
		with m.at(turn=(0, turn, 0)):
			m.decal(name, (0, 0.48, 0.337), 0.2, "z", colour=light)
			for x in (-1, 1):
				with m.at(turn=(0, x * 38, 0)):
					m.trim("light", (0, 0.4, 0.337), (0, 0.56, 0.337), 0.03, "z", light)


@prop("barrel", ground=True)
def barrel():
	m = Model(4)
	drum(m, ("plate", 0.3, 0.33, 0.33), COLD, "text")
	return m


@prop("barrel_red", ground=True)
def barrel_red():
	m = Model(5)
	drum(m, RED, AMBER, "warning")
	return m


@prop("crate_2", ground=True)
def crate_2():
	"""A long case for ammunition."""
	m = Model(6)
	m.box((1.16, 0.4, 0.5), (0, 0.22, 0), OLIVE, 0.02)
	m.box((1.22, 0.1, 0.56), (0, 0.45, 0), DARK, 0.025)
	m.box((1.0, 0.05, 0.4), (0, 0.51, 0), OLIVE, 0.02)
	m.box((1.2, 0.07, 0.54), (0, 0.045, 0), DARK, 0.02)
	for x in (-0.42, 0, 0.42):
		m.box((0.09, 0.44, 0.565), (x, 0.24, 0), DARK, 0.012)
	for z in (-1, 1):
		for x in (-0.21, 0.21):
			m.box((0.12, 0.13, 0.04), (x, 0.38, z * 0.275), RAW, 0.01)
			m.trim("light", (x - 0.05 * z, 0.27, z * 0.25), (x + 0.05 * z, 0.27, z * 0.25), 0.03, (0, 0, z), HOT)
			m.decal("number", (x * 1.0, 0.17, z * 0.25), 0.12, (0, 0, z), colour=OLIVE[1:])
	for x in (-1, 1):
		m.tube([(x * 0.58, 0.3, -0.1), (x * 0.63, 0.32, -0.09), (x * 0.63, 0.32, 0.09), (x * 0.58, 0.3, 0.1)], 0.013, BLACK, 6)
	m.decal("warning", (0, 0.535, 0), 0.2, "y", "-z", AMBER)
	return m


def container(long, seed, paint):
	m = Model(seed, tess=1.3)
	x, y, z = long / 2, 2.6, 1.22
	m.box((long - 0.12, 2.36, 2.36), (0, 1.3, 0), ("ribbed", *paint), 0.02)
	for sx in (-1, 1):
		for sz in (-1, 1):
			m.box((0.17, 2.6, 0.17), (sx * (x - 0.085), 1.3, sz * (z - 0.03)), DARK, 0.02)
			for sy in (0.1, 2.5):
				m.box((0.24, 0.2, 0.2), (sx * (x - 0.12), sy, sz * (z - 0.045)), GREY, 0.025)
	for sz in (-1, 1):
		for sy in (0.1, 2.5):
			m.box((long - 0.2, 0.18, 0.12), (0, sy, sz * (z - 0.02)), DARK, 0.018)
		n = max(int(long / 1.3), 2)
		for k in range(n):
			at = (k + 0.5) / n * (long - 0.4) - (long - 0.4) / 2
			m.box((0.1, 2.3, 0.08), (at + (long - 0.4) / n / 2, 1.3, sz * (z - 0.02)), DARK, 0.015) if k < n - 1 else None
		face = sz * (z - 0.035)
		m.box((1.0, 1.0, 0.06), (-x + 0.95, 1.45, sz * (z - 0.03)), DARK, 0.02)
		m.decal("emblem", (-x + 0.95, 1.45, sz * z), 0.86, (0, 0, sz), colour=paint)
		m.trim("light", (-x + 0.3, 2.28, sz * (z - 0.03)), (x - 0.3, 2.28, sz * (z - 0.03)) if sz > 0 else (x - 0.3, 2.28, sz * (z - 0.03)), 0.05, (0, 0, sz), HOT)
		m.trim("hazard", (-x + 0.25, 0.27, sz * (z - 0.03)), (x - 0.25, 0.27, sz * (z - 0.03)), 0.12, (0, 0, sz))
		if long > 3:
			m.box((2.1, 0.34, 0.05), (-0.12, 1.86, sz * (z + 0.005)), DARK, 0.012)
			m.trim("letters", (-0.12 - sz, 1.86, sz * (z + 0.03)), (-0.12 + sz, 1.86, sz * (z + 0.03)), 0.27, (0, 0, sz), DARK[1:])
			m.decal("number", (x - 0.8, 1.4, face + sz * 0.02), 0.8, (0, 0, sz), colour=paint)
	# Doors on one end, and a cooler on the other.
	for sz in (-1, 1):
		m.box((0.07, 2.2, 1.06), (x - 0.055, 1.3, sz * 0.545), ("panels", *paint), 0.02)
		m.tube([(x - 0.01, 0.3, sz * 0.2), (x - 0.01, 2.3, sz * 0.2)], 0.022, RAW, 8)
		m.box((0.05, 0.08, 0.3), (x - 0.005, 1.15, sz * 0.25), RAW, 0.01)
	m.box((0.12, 1.3, 1.7), (-x + 0.06, 1.55, 0), DARK, 0.03)
	for sz in (-1, 1):
		m.decal("fan", (-x, 1.6, sz * 0.42), 0.74, "-x", colour=GREY[1:])
	m.decal("text", (-x, 0.62, 0), 0.4, "-x", colour=HOT)
	m.trim("boxes", (-0.4 * x, 2.62 - 0.02, 0), (0.6 * x, 2.62 - 0.02, 0), 0.5, "y", DARK[1:])
	return m


@prop("container_long", ground=True, reach=0.7)
def container_long():
	return container(5.32, 7, (0.52, 0.26, 0.16))


@prop("container_small", ground=True, reach=0.7)
def container_small():
	return container(2.68, 8, (0.34, 0.41, 0.42))


@prop("barrier_concrete", ground=True)
def barrier_concrete():
	m = Model(9, tess=0.6)
	m.prism([(-0.37, 0), (0.37, 0), (0.37, 0.1), (0.2, 0.3), (0.13, 0.7), (-0.13, 0.7), (-0.2, 0.3), (-0.37, 0.1)], 2.12, (0, 0, 0), ("concrete", 0.6, 0.59, 0.57), 0.02)
	for x in (-0.98, 0.98):
		m.prism([(-0.38, 0), (0.38, 0), (0.38, 0.12), (0.22, 0.32), (0.155, 0.73), (-0.155, 0.73), (-0.22, 0.32), (-0.38, 0.12)], 0.22, (x, 0, 0), DARK, 0.018)
	for sz in (-1, 1):
		up = (0, 0.4, -sz * 0.07)
		n = (0, 0.17, sz)
		m.trim("hazard", (-0.84 * sz, 0.52, sz * 0.1635), (0.84 * sz, 0.52, sz * 0.1635), 0.2, n)
		m.trim("light", (-0.8 * sz, 0.655, sz * 0.1395), (0.8 * sz, 0.655, sz * 0.1395), 0.025, n, HOT)
	return m


def barricade(wide, tall, parts, seed):
	"""Deployable cover: plates that fold out, with struts behind them."""
	m = Model(seed)
	step = wide / parts
	for k in range(parts):
		x = (k + 0.5) * step - wide / 2
		lean = 6 if k % 2 else -6
		h = tall * (1.0 if k % 2 == 0 or parts < 3 else 0.9)
		for sz in (-1, 1):
			with m.at((x, 0, sz * 0.13), (sz * -9, lean, 0)):
				m.prism([(-step * 0.5 + 0.02, 0.02), (step * 0.5 - 0.02, 0.02), (step * 0.5 - 0.02, h - 0.14), (step * 0.5 - 0.15, h - 0.01), (-step * 0.5 + 0.15, h - 0.01), (-step * 0.5 + 0.02, h - 0.14)],
					0.09, (0, 0, 0), SAND if k % 2 == 0 else OLIVE, 0.018, axis="z")
				m.prism([(-step * 0.3, h * 0.3), (step * 0.3, h * 0.3), (step * 0.34, h * 0.36), (step * 0.34, h * 0.7), (step * 0.24, h * 0.8), (-step * 0.24, h * 0.8), (-step * 0.34, h * 0.7), (-step * 0.34, h * 0.36)],
					0.05, (0, 0, sz * 0.05), DARK, 0.012, axis="z")
				m.trim("light", (-step * 0.2 * sz, h * 0.75, sz * 0.076), (step * 0.2 * sz, h * 0.75, sz * 0.076), 0.022, (0, 0, sz), HOT)
				m.trim("hazard", (-step * 0.42 * sz, h * 0.16, sz * 0.046), (step * 0.42 * sz, h * 0.16, sz * 0.046), 0.09, (0, 0, sz))
				m.decal(["emblem", "number", "warning"][k % 3], (0, h * 0.53, sz * 0.076), h * 0.26, (0, 0, sz), colour=AMBER if k % 3 == 2 else (0.55, 0.52, 0.46))
	m.box((wide * 0.98, 0.1, 0.62), (0, 0.05, 0), DARK, 0.02)
	m.box((wide * 0.94, 0.08, 0.2), (0, tall * 0.86, 0), DARK, 0.02)
	for x in (-wide * 0.42, wide * 0.42):
		for sz in (-1, 1):
			m.tube([(x, 0.05, sz * 0.4), (x, tall * 0.62, sz * 0.14)], 0.025, RAW, 7)
			m.box((0.2, 0.06, 0.14), (x, 0.03, sz * 0.37), GREY, 0.012)
	return m


@prop("sandbags", ground=True)
def sandbags():
	return barricade(3.18, 1.18, 3, 10)


@prop("sandbags_small", ground=True)
def sandbags_small():
	return barricade(2.08, 0.85, 2, 11)


@prop("ac_unit", ground=True)
def ac_unit():
	m = Model(12)
	m.box((1.06, 0.6, 0.78), (0, 0.37, 0), GREY, 0.03)
	m.box((1.1, 0.08, 0.82), (0, 0.66, 0), DARK, 0.02)
	for x in (-0.4, 0.4):
		m.box((0.12, 0.08, 0.8), (x, 0.04, 0), BLACK, 0.01)
	m.cyl(0.29, 0.05, (-0.18, 0.705, 0), DARK, sides=20, hole=0.26, deep=0.02)
	m.decal("fan", (-0.18, 0.71, 0), 0.5, "y", "-z", GREY[1:])
	m.box((0.3, 0.05, 0.6), (0.34, 0.7, 0), GREY, 0.012)
	for sz in (-1, 1):
		m.decal("louvres", (-0.2, 0.36, sz * 0.39), (0.52, 0.46), (0, 0, sz), colour=GREY[1:])
		m.trim("boxes", (0.12, 0.44, sz * 0.39) if sz > 0 else (0.5, 0.44, sz * 0.39), (0.5, 0.44, sz * 0.39) if sz > 0 else (0.12, 0.44, sz * 0.39), 0.2, (0, 0, sz), GREY[1:])
		m.trim("light", (0.16 * sz + 0.0, 0.2, sz * 0.39), (0.16 * sz + 0.24 * sz, 0.2, sz * 0.39), 0.03, (0, 0, sz), COLD)
	m.tube(m.curve([(0.53, 0.2, 0.2), (0.6, 0.2, 0.2), (0.6, 0.1, 0.1), (0.52, 0.05, 0.1)]), 0.03, RAW, 8)
	m.tube(m.curve([(0.53, 0.3, -0.15), (0.6, 0.3, -0.15), (0.6, 0.12, -0.2), (0.52, 0.05, -0.2)]), 0.02, BLACK, 8)
	return m


@prop("trash_container", ground=True)
def trash_container():
	m = Model(13, tess=0.8)
	m.prism([(-0.5, 0.16), (0.5, 0.16), (0.55, 0.5), (0.55, 1.4), (-0.55, 1.4), (-0.55, 0.5)], 2.0, (0, 0, 0), ("panels", 0.36, 0.38, 0.33), 0.025)
	m.prism([(-0.56, 1.36), (0.56, 1.36), (0.56, 1.46), (0.2, 1.72), (-0.2, 1.72), (-0.56, 1.46)], 2.1, (0, 0, 0), DARK, 0.03)
	for x in (-0.94, 0.94):
		m.prism([(-0.54, 0.1), (0.54, 0.1), (0.56, 0.5), (0.56, 1.42), (-0.56, 1.42), (-0.56, 0.5)], 0.14, (x, 0, 0), DARK, 0.02)
	for sz in (-1, 1):
		m.decal("hatch", (-0.45 * sz, 0.95, sz * 0.552), 0.66, (0, 0, sz), colour=(0.36, 0.38, 0.33))
		m.decal("number", (0.4 * sz, 0.95, sz * 0.552), 0.6, (0, 0, sz), colour=(0.36, 0.38, 0.33))
		m.trim("hazard", (-0.85 * sz, 1.28, sz * 0.553), (0.85 * sz, 1.28, sz * 0.553), 0.1, (0, 0, sz))
		for x in (-0.7, 0.7):
			m.cyl(0.11, 0.09, (x, 0.11, sz * 0.36), BLACK, axis="x", sides=12, bevel=0.015)
	m.trim("dashes", (-0.6, 1.63, 0.34), (0.6, 1.63, 0.34), 0.04, (0, 0.83, 0.56), AMBER)
	return m


@prop("pallet", ground=True)
def pallet():
	m = Model(14)
	for z in (-0.42, 0, 0.42):
		m.box((1.18, 0.09, 0.12), (0, 0.045, z), DARK, 0.012)
	for k in range(5):
		m.box((0.2, 0.035, 1.02), (k * 0.245 - 0.49, 0.112, 0), GREY if k % 2 else ORANGE, 0.008)
	return m


@prop("pipes", ground=True)
def pipes():
	"""Six pipes on a rack, 3 m long."""
	m = Model(15)
	for x, y in ((-0.22, 0.13), (0, 0.13), (0.22, 0.13), (-0.11, 0.32), (0.11, 0.32), (0, 0.51)):
		paint = [("steel", 0.42, 0.42, 0.42), ("plate", 0.46, 0.2, 0.12), ("steel", 0.36, 0.37, 0.38)][m.random.randrange(3)]
		slip = m.random.uniform(-0.04, 0.04)
		m.cyl(0.103, 2.9, (x, y, slip), paint, axis="z", sides=14, hole=0.085, deep=0.4)
		m.cyl(0.085, 0.02, (x, y, slip - 1.445), BLACK, axis="z", sides=14)
	for z in (-1.0, 1.0):
		for x in (-0.33, 0.33):
			m.box((0.045, 0.62, 0.08), (x, 0.31, z), DARK, 0.01)
		m.box((0.7, 0.05, 0.1), (0, 0.025, z), DARK, 0.01)
		m.box((0.7, 0.03, 0.05), (0, 0.63, z), ORANGE, 0.008)
	return m


@prop("propane_tank", ground=True)
def propane_tank():
	m = Model(16)
	# Tall enough that nobody walks over it.
	m.lathe([(0, 0.03), (0.17, 0.03), (0.2, 0.09), (0.2, 0.54), (0.17, 0.62), (0.09, 0.65), (0, 0.65)], (0, 0, 0), ("plate", 0.6, 0.62, 0.6), sides=16)
	m.cyl(0.18, 0.05, (0, 0.025, 0), DARK, sides=16)
	for y in (0.14, 0.5):
		m.cyl(0.21, 0.03, (0, y, 0), DARK, sides=16, bevel=0.008)
	m.cyl(0.1, 0.11, (0, 0.69, 0), DARK, sides=8, hole=0.085, deep=0.08)
	m.cyl(0.03, 0.08, (0, 0.68, 0), RAW, sides=8)
	for turn in (0, 180):
		with m.at(turn=(0, turn, 0)):
			m.decal("warning", (0, 0.32, 0.202), 0.15, "z", colour=AMBER)
	return m


@prop("gas_can", ground=True)
def gas_can():
	m = Model(17)
	m.prism([(-0.17, 0.02), (0.17, 0.02), (0.17, 0.33), (0.1, 0.42), (-0.17, 0.42)], 0.15, (0, 0, 0), RED, 0.018, axis="z")
	m.prism([(-0.1, 0.1), (0.1, 0.1), (0.1, 0.28), (-0.1, 0.28)], 0.165, (0, 0, 0), DARK, 0.012, axis="z")
	m.tube(m.curve([(-0.13, 0.4, 0), (-0.11, 0.46, 0), (0.0, 0.455, 0), (0.06, 0.41, 0)]), 0.014, BLACK, 7)
	m.cyl(0.03, 0.06, (0.13, 0.39, 0), BLACK, axis=(0.7, 0.7, 0), sides=10)
	for sz in (-1, 1):
		m.decal("warning", (0, 0.19, sz * 0.083), 0.15, (0, 0, sz), colour=AMBER)
	return m


@prop("backpack", ground=True)
def backpack():
	m = Model(18)
	m.prism([(-0.13, 0.01), (0.1, 0.01), (0.13, 0.08), (0.12, 0.38), (0.05, 0.48), (-0.11, 0.48), (-0.13, 0.42)], 0.36, (0, 0, 0), ("weave", 0.36, 0.36, 0.31), 0.03, segments=2)
	m.box((0.28, 0.24, 0.07), (0, 0.17, 0.12), ("weave", 0.31, 0.31, 0.27), 0.022, segments=2)
	for x in (-0.22, 0.22):
		m.box((0.09, 0.26, 0.17), (x, 0.16, 0), ("weave", 0.31, 0.31, 0.27), 0.025, segments=2)
	m.box((0.3, 0.05, 0.2), (0, 0.475, -0.02), DARK, 0.02)
	for x in (-0.1, 0.1):
		m.tube(m.curve([(x, 0.46, -0.1), (x * 1.2, 0.36, -0.15), (x * 1.3, 0.18, -0.15), (x, 0.06, -0.12)]), 0.016, BLACK, 6)
	m.trim("light", (-0.06, 0.32, 0.13), (0.06, 0.32, 0.13), 0.014, "z", COLD)
	return m


@prop("cardboard_1", ground=True)
def cardboard_1():
	"""Transit boxes of moulded plastic, in a stack."""
	m = Model(19)
	for (x, y, z), (w, h, d), turn, paint in (((-0.02, 0.21, 0.02), (0.92, 0.42, 0.84), 3, GREY), ((0.02, 0.59, -0.02), (0.78, 0.34, 0.7), -6, SAND), ((-0.05, 0.88, 0.03), (0.56, 0.24, 0.5), 12, GREY)):
		with m.at((x, y, z), (0, turn, 0)):
			m.box((w, h, d), (0, 0, 0), paint, 0.025, segments=2)
			m.box((w + 0.03, 0.05, d + 0.03), (0, h / 2 - 0.05, 0), DARK, 0.012)
			for sz in (-1, 1):
				m.box((0.12, 0.09, 0.03), (-w * 0.28, h * 0.22, sz * d / 2), BLACK, 0.008)
				m.box((0.12, 0.09, 0.03), (w * 0.28, h * 0.22, sz * d / 2), BLACK, 0.008)
				m.decal("text", (0, -h * 0.06, sz * d / 2), h * 0.5, (0, 0, sz), colour=COLD)
	return m


@prop("cardboard_2", ground=True)
def cardboard_2():
	"""A rack with computers."""
	m = Model(20)
	m.box((0.86, 1.06, 0.58), (0, 0.56, 0), DARK, 0.02)
	m.box((0.9, 0.06, 0.62), (0, 0.03, 0), BLACK, 0.012)
	m.box((0.9, 0.05, 0.62), (0, 1.075, 0), BLACK, 0.012)
	for k in range(5):
		m.box((0.76, 0.15, 0.03), (0, 0.18 + k * 0.18, -0.29), GREY if k % 2 else BLACK, 0.01)
		m.trim("boxes" if k % 2 else "slots", (0.34, 0.18 + k * 0.18, -0.305), (-0.34, 0.18 + k * 0.18, -0.305), 0.12, "-z", GREY[1:] if k % 2 else BLACK[1:])
		m.trim("dashes", (0.33, 0.25 + k * 0.18, -0.306), (-0.05, 0.25 + k * 0.18, -0.306), 0.014, "-z", COLD if k % 3 else HOT)
	m.decal("louvres", (0, 0.55, 0.29), (0.7, 0.9), "z", colour=DARK[1:])
	return m


@prop("table", ground=True)
def table():
	m = Model(21)
	m.box((1.6, 0.045, 0.8), (0, 0.733, 0), DARK, 0.012)
	m.box((1.46, 0.006, 0.66), (0, 0.757, 0), ("grip", 0.3, 0.3, 0.3), 0.0)
	m.box((1.5, 0.05, 0.7), (0, 0.69, 0), STEEL, 0.01)
	for x in (-0.7, 0.7):
		m.prism([(-0.36, 0.0), (-0.28, 0.0), (-0.2, 0.62), (0.2, 0.62), (0.28, 0.0), (0.36, 0.0), (0.28, 0.69), (-0.28, 0.69)], 0.05, (x, 0, 0), STEEL, 0.008)
		m.box((0.05, 0.05, 0.6), (x, 0.2, 0), DARK, 0.008)
	m.box((1.36, 0.05, 0.05), (0, 0.2, 0), DARK, 0.008)
	m.trim("light", (0.7, 0.733, -0.401), (-0.7, 0.733, -0.401), 0.016, "-z", COLD)
	return m


@prop("computer", ground=True)
def computer():
	"""A terminal. Its screens look toward -Z."""
	m = Model(22)
	m.box((0.26, 0.02, 0.16), (-0.05, 0.01, 0.08), BLACK, 0.006)
	m.prism([(0.06, 0.0), (0.12, 0.0), (0.09, 0.3), (0.06, 0.3)], 0.06, (-0.05, 0, 0), DARK, 0.006)
	for x, turn, name in ((-0.18, -14, "map"), (0.1, 14, "text")):
		with m.at((x, 0.3, 0.03), (8, turn, 0)):
			m.box((0.29, 0.3, 0.022), (0, 0, 0), BLACK, 0.008)
			m.decal(name, (0, 0, -0.011), (0.265, 0.27), "-z", colour=COLD)
	m.box((0.42, 0.02, 0.15), (-0.05, 0.012, -0.17), DARK, 0.006)
	m.decal("buttons", (-0.15, 0.022, -0.17), (0.18, 0.12), "y", "z", COLD)
	m.decal("buttons", (0.05, 0.022, -0.17), (0.18, 0.12), "y", "z", COLD)
	m.box((0.15, 0.4, 0.38), (0.33, 0.2, 0.02), DARK, 0.014)
	m.decal("fan", (0.33, 0.27, -0.17), 0.12, "-z", colour=DARK[1:])
	m.trim("light", (0.38, 0.12, -0.17), (0.28, 0.12, -0.17), 0.018, "-z", COLD)
	return m


@prop("radio", ground=True)
def radio():
	m = Model(23)
	m.box((0.29, 0.19, 0.095), (0, 0.1, 0), OLIVE, 0.014)
	m.box((0.3, 0.03, 0.1), (0, 0.02, 0), BLACK, 0.008)
	m.box((0.3, 0.025, 0.1), (0, 0.185, 0), BLACK, 0.008)
	m.decal("text", (0.06, 0.115, -0.048), (0.13, 0.09), "-z", colour=COLD)
	m.cyl(0.022, 0.02, (-0.08, 0.13, -0.052), BLACK, axis="z", sides=12)
	m.cyl(0.016, 0.02, (-0.08, 0.07, -0.052), BLACK, axis="z", sides=12)
	m.tube([(0.12, 0.19, 0.03), (0.125, 0.38, 0.03)], [0.008, 0.004], BLACK, 6)
	m.tube(m.curve([(-0.11, 0.19, 0), (-0.09, 0.235, 0), (0.05, 0.235, 0), (0.07, 0.19, 0)]), 0.009, BLACK, 6)
	return m


@prop("first_aid", ground=True)
def first_aid():
	m = Model(24)
	m.box((0.38, 0.23, 0.12), (0, 0.12, 0), WHITE, 0.022, segments=2)
	m.box((0.4, 0.03, 0.14), (0, 0.13, 0), DARK, 0.008)
	for x in (-0.12, 0.12):
		m.box((0.05, 0.06, 0.145), (x, 0.13, 0), RAW, 0.008)
	m.tube(m.curve([(-0.07, 0.23, 0), (-0.05, 0.262, 0), (0.05, 0.262, 0), (0.07, 0.23, 0)]), 0.009, BLACK, 6)
	for sz in (-1, 1):
		m.trim("light", (-0.045 * sz, 0.13, sz * 0.071), (0.045 * sz, 0.13, sz * 0.071), 0.045, (0, 0, sz), (0.2, 1.0, 0.55), 0.003)
		m.trim("light", (0, 0.085, sz * 0.071), (0, 0.175, sz * 0.071), 0.045, (0, 0, sz), (0.2, 1.0, 0.55), 0.003)
	return m


@prop("intel_case", ground=True)
def intel_case():
	"""A data core in an open case. The lid stands at its back, +Z."""
	m = Model(25)
	m.box((0.42, 0.055, 0.3), (0, 0.028, 0), DARK, 0.012)
	m.box((0.36, 0.02, 0.24), (0, 0.055, 0), BLACK, 0.006)
	with m.at((0, 0.04, 0.14), (-17, 0, 0)):
		m.box((0.42, 0.26, 0.035), (0, 0.13, 0.017), DARK, 0.01)
		m.decal("map", (0, 0.135, -0.001), (0.32, 0.21), "-z", colour=COLD)
	m.cyl(0.036, 0.2, (0, 0.078, -0.02), RAW, axis="x", sides=14)
	m.trim("light", (-0.07, 0.115, -0.02), (0.07, 0.115, -0.02), 0.03, "y", COLD)
	for x in (-0.13, 0.13):
		m.box((0.035, 0.05, 0.1), (x, 0.075, -0.02), GREY, 0.008)
	for x in (-0.17, 0.17):
		m.box((0.045, 0.06, 0.03), (x, 0.03, -0.145), RAW, 0.006)
	return m


@prop("breaching_charge", ground=True, reach=0.1)
def breaching_charge():
	m = Model(26)
	m.box((0.24, 0.034, 0.15), (0, 0.018, 0), ("web", 0.44, 0.4, 0.3), 0.007)
	for x in (-0.075, 0.075):
		m.box((0.03, 0.044, 0.158), (x, 0.021, 0), BLACK, 0.004)
	m.box((0.085, 0.024, 0.075), (0, 0.045, 0), DARK, 0.006)
	m.trim("light", (-0.025, 0.057, -0.018), (0.025, 0.057, -0.018), 0.014, "y", HOT, 0.001)
	m.cyl(0.01, 0.014, (0.02, 0.06, 0.018), RED, sides=8, bevel=0.002)
	m.tube(m.curve([(-0.03, 0.045, 0.02), (-0.07, 0.055, 0.045), (-0.1, 0.03, 0.05)]), 0.0035, RED, 5)
	m.tube(m.curve([(0.03, 0.045, 0.02), (0.07, 0.055, 0.045), (0.1, 0.03, 0.05)]), 0.0035, ORANGE, 5)
	return m


def grenade(m, long, thick, body):
	"""What every one of them has on top: a fuse, a lever that runs down its side, and a ring to pull."""
	m.cyl(0.013, 0.03, (0, long / 2 + 0.012, 0), STEEL, sides=10, bevel=0.003)
	m.box((0.026, 0.016, 0.03), (0, long / 2 + 0.024, 0.004), DARK, 0.004)
	m.box((0.016, 0.005, 0.03), (0, long / 2 + 0.03, thick * 0.75), STEEL, 0.0015, turn=(24, 0, 0))
	m.box((0.016, long * 0.62, 0.004), (0, long * 0.17, thick + 0.0035), STEEL, 0.0015)
	m.tube([(0.02 + 0.012 * math.cos(math.tau * k / 10), long / 2 + 0.02 + 0.012 * math.sin(math.tau * k / 10), -0.004) for k in range(10)], 0.0018, RAW, 5, closed=True)


@prop("smoke_grenade", reach=0.05)
def smoke_grenade():
	m = Model(56)
	m.cyl(0.03, 0.115, (0, 0, 0), GREY, sides=18, bevel=0.005)
	for y in (-0.05, 0.05):
		m.cyl(0.0316, 0.008, (0, y, 0), DARK, sides=18, bevel=0.002)
	m.cyl(0.0305, 0.012, (0, 0.022, 0), ("plate", 0.55, 0.78, 0.8), sides=18, bevel=0.001)
	m.decal("text", (0, -0.014, -0.0302), (0.03, 0.03), "-z", colour=COLD)
	grenade(m, 0.115, 0.03, GREY)
	return m


@prop("launcher_grenade", reach=0.04)
def launcher_grenade():
	"""A short, fat round with a blunt nose. It flies along its own z."""
	m = Model(58)
	m.lathe([(0, 0.052), (0.011, 0.05), (0.018, 0.038), (0.02, 0.02), (0.02, -0.03), (0.0175, -0.036), (0.0175, -0.05), (0, -0.05)], (0, 0, 0), GREY, axis="-z", sides=16)
	m.cyl(0.0206, 0.008, (0, 0, -0.012), ("plate", 0.72, 0.52, 0.16), axis="z", sides=16, bevel=0.001)
	m.cyl(0.0206, 0.006, (0, 0, 0.026), DARK, axis="z", sides=16, bevel=0.001)
	return m


@prop("flash_grenade", reach=0.05)
def flash_grenade():
	"""Two hexagonal ends, and in between a tube with holes that let the light out."""
	m = Model(57)
	m.cyl(0.019, 0.11, (0, 0, 0), RAW, sides=12, bevel=0.002)
	for y in (-0.052, 0.052):
		m.cyl(0.029, 0.022, (0, y, 0), DARK, sides=6, bevel=0.004)
	for k in range(6):
		turn = math.tau * (k + 0.5) / 6
		m.box((0.009, 0.084, 0.006), (math.sin(turn) * 0.024, 0, math.cos(turn) * 0.024), DARK, 0.0015, turn=(0, math.degrees(turn), 0))
	m.cyl(0.0262, 0.007, (0, 0, 0), ("plate", 0.55, 0.78, 0.8), sides=12, bevel=0.001)
	grenade(m, 0.126, 0.027, DARK)
	return m


# Machines and masts.

@prop("generator", ground=True)
def generator():
	"""A power cell in a frame. The core glows, so everybody sees what to switch off."""
	m = Model(30)
	m.box((2.0, 0.14, 1.0), (0, 0.07, 0), DARK, 0.02)
	m.box((1.02, 1.16, 0.9), (-0.46, 0.72, 0), OLIVE, 0.03)
	m.box((1.08, 0.1, 0.98), (-0.46, 1.33, 0), DARK, 0.025)
	for x in (-0.98, 0.98):
		for z in (-0.45, 0.45):
			m.box((0.045, 1.36, 0.1) if x > 0 else (0.03, 1.2, 0.09), (x, 0.75, z), DARK, 0.012)
	m.cyl(0.33, 0.16, (0.52, 0.24, 0), DARK, sides=18, bevel=0.02)
	m.cyl(0.33, 0.2, (0.52, 1.28, 0), DARK, sides=18, bevel=0.03)
	m.cyl(0.21, 0.9, (0.52, 0.74, 0), BLACK, sides=16)
	for k in range(8):
		with m.at((0.52, 0, 0), (0, k * 45, 0)):
			m.trim("light", (0, 0.36, 0.214), (0, 1.14, 0.214), 0.09, "z", AMBER)
			m.box((0.035, 0.86, 0.04), (0.115, 0.75, 0.25), DARK, 0.008)
	for y in (0.52, 0.96):
		m.cyl(0.285, 0.035, (0.52, y, 0), RAW, sides=18, bevel=0.008)
	for sz in (-1, 1):
		m.decal("fan", (-0.7, 0.92, sz * 0.452), 0.44, (0, 0, sz), colour=OLIVE[1:])
		m.decal("buttons", (-0.2, 1.05, sz * 0.452), (0.32, 0.28), (0, 0, sz), colour=COLD)
		m.decal("warning", (-0.2, 0.7, sz * 0.452), 0.24, (0, 0, sz), colour=AMBER)
		m.trim("hazard", (-0.94 * sz, 0.32, sz * 0.452) if sz > 0 else (0.0, 0.32, sz * 0.452), (0.0, 0.32, sz * 0.452) if sz > 0 else (-0.94, 0.32, sz * 0.452), 0.09, (0, 0, sz))
		m.box((0.94, 0.05, 0.06), (0.515, 1.385, sz * 0.45), DARK, 0.012)
	m.tube(m.curve([(0.05, 0.5, 0.2), (0.16, 0.5, 0.25), (0.22, 0.3, 0.2), (0.3, 0.24, 0.12)]), 0.035, BLACK, 8)
	m.tube(m.curve([(0.05, 0.62, -0.2), (0.18, 0.6, -0.26), (0.2, 0.35, -0.2), (0.3, 0.24, -0.12)]), 0.035, BLACK, 8)
	m.cyl(0.07, 0.14, (-0.75, 1.43, 0.2), RUST, sides=10, hole=0.05, deep=0.06)
	return m


@prop("alarm_box")
def alarm_box():
	"""Hangs on a wall behind it, at +Z."""
	m = Model(31)
	m.box((0.34, 0.4, 0.03), (0, 0.2, 0.055), DARK, 0.01)
	m.prism([(-0.13, 0.03), (0.13, 0.03), (0.15, 0.06), (0.15, 0.32), (0.1, 0.36), (-0.1, 0.36), (-0.15, 0.32), (-0.15, 0.06)], 0.1, (0, 0, -0.005), RED, 0.012, axis="z")
	m.cyl(0.095, 0.035, (0, 0.17, -0.065), DARK, axis="-z", sides=16, hole=0.08, deep=0.025)
	m.decal("fan", (0, 0.17, -0.062), 0.15, "-z", colour=DARK[1:])
	m.trim("light", (0.1, 0.305, -0.055), (-0.1, 0.305, -0.055), 0.045, "-z", HOT)
	m.cyl(0.05, 0.07, (0, 0.38, 0.0), BLACK, sides=12, r2=0.035)
	m.trim("light", (-0.03, 0.385, -0.044), (0.03, 0.385, -0.044), 0.05, "-z", HOT)
	for x in (-0.14, 0.14):
		m.tube([(x, 0.0, 0.05), (x, 0.05, 0.05)], 0.013, BLACK, 6)
	return m


@prop("siren_pole", ground=True)
def siren_pole():
	m = Model(32)
	m.box((0.52, 0.18, 0.52), (0, 0.09, 0), ("concrete", 0.55, 0.55, 0.54), 0.03)
	m.cyl(0.085, 4.1, (0, 2.1, 0), STEEL, sides=10, r2=0.06)
	for y in (0.24, 1.1, 2.6, 3.3):
		m.cyl(0.105, 0.06, (0, y, 0), DARK, sides=10)
	for z, y in ((-1, 3.95), (1, 3.55)):
		with m.at((0, y, 0), (0, 0 if z > 0 else 180, 0)):
			m.cyl(0.09, 0.2, (0, 0, 0.12), DARK, axis="z", sides=10)
			m.lathe([(0.06, 0.18), (0.09, 0.3), (0.16, 0.44), (0.27, 0.56), (0.25, 0.56), (0.13, 0.42), (0, 0.3)], (0, 0, 0), ORANGE, axis="z", sides=14)
	m.box((0.26, 0.4, 0.17), (0, 1.5, -0.12), DARK, 0.02)
	m.decal("text", (0, 1.55, -0.206), 0.2, "-z", colour=HOT)
	m.cyl(0.09, 0.1, (0, 4.2, 0), DARK, sides=10)
	m.cyl(0.07, 0.16, (0, 4.32, 0), BLACK, sides=10, r2=0.045)
	for turn in range(4):
		with m.at(turn=(0, turn * 90, 0)):
			m.trim("light", (-0.045, 4.32, 0.064), (0.045, 4.32, 0.064), 0.09, "z", HOT)
	return m


@prop("floodlight", ground=True)
def floodlight():
	"""Shines toward -Z."""
	m = Model(33)
	m.box((0.72, 0.2, 0.7), (0, 0.1, 0), ("concrete", 0.55, 0.55, 0.54), 0.03)
	m.prism([(-0.15, 0.2), (0.15, 0.2), (0.085, 1.3), (0.065, 4.75), (-0.065, 4.75), (-0.085, 1.3)], 0.15, (0, 0, 0), DARK, 0.02)
	m.trim("light", (0, 0.5, -0.152), (0, 1.15, -0.105), 0.05, "-z", HOT)
	m.box((0.2, 0.36, 0.1), (0, 1.55, 0.12), DARK, 0.015)
	m.box((1.24, 0.1, 0.1), (0, 4.72, 0.03), DARK, 0.015)
	for x in (-0.33, 0.33):
		with m.at((x, 4.89, -0.04), (-14, 0, 0)):
			m.box((0.56, 0.26, 0.2), (0, 0, 0.02), DARK, 0.025)
			m.trim("fins", (-0.25, 0, 0.125), (0.25, 0, 0.125), 0.2, "z", DARK[1:])
			for sx in (-0.13, 0.13):
				m.decal("lamp", (sx, 0, -0.082), 0.225, "-z", colour=(0.85, 0.97, 1.0))
	return m


@prop("street_light", ground=True)
def street_light():
	"""An arm over the road at +Z."""
	m = Model(34)
	m.box((0.44, 0.5, 0.44), (0, 0.25, 0), DARK, 0.04, taper=(0.7, 0.7))
	m.prism([(-0.1, 0.4), (0.1, 0.4), (0.075, 5.2), (0.35, 5.72), (1.2, 5.92), (1.2, 6.0), (0.25, 5.86), (-0.07, 5.3)], 0.13, (0, 0, 0), STEEL, 0.018)
	m.box((0.34, 0.09, 0.95), (0, 5.93, 1.25), DARK, 0.025)
	m.trim("light", (0, 5.884, 0.85), (0, 5.884, 1.65), 0.2, "-y", (1.0, 0.75, 0.45))
	m.box((0.24, 0.5, 0.14), (0, 2.0, -0.12), DARK, 0.015)
	m.decal("text", (0, 2.05, -0.192), 0.2, "-z", colour=AMBER)
	return m


@prop("sign", ground=True)
def sign():
	"""A warning that hangs in the air above its projector."""
	m = Model(35)
	m.prism([(-0.13, 0.0), (0.13, 0.0), (0.11, 0.09), (0.05, 0.14), (-0.05, 0.14), (-0.11, 0.09)], 0.5, (0, 0, 0), DARK, 0.012)
	m.trim("light", (-0.2, 0.142, 0), (0.2, 0.142, 0), 0.05, "y", AMBER)
	for x in (-0.265, 0.265):
		m.box((0.03, 0.98, 0.07), (x, 0.49, 0), DARK, 0.008)
	m.box((0.56, 0.035, 0.08), (0, 0.982, 0), DARK, 0.008)
	m.box((0.5, 0.72, 0.012), (0, 0.58, 0), GLASS, 0.0)
	for sz in (-1, 1):
		m.decal("warning", (0, 0.6, sz * 0.007), 0.48, (0, 0, sz), colour=AMBER)
		m.trim("dashes", (-0.22 * sz, 0.27, sz * 0.007), (0.22 * sz, 0.27, sz * 0.007), 0.05, (0, 0, sz), AMBER)
	return m


def dish(m, at, r, tilt, paint, turn=0):
	with m.at(at, (0, turn, 0)):
		with m.at(turn=(tilt - 90, 0, 0)):
			d = r * 0.3
			m.lathe([(0, 0.0), (r * 0.5, d * 0.22), (r * 0.82, d * 0.62), (r, d), (r, d - 0.05), (r * 0.8, d * 0.6 - 0.05), (r * 0.45, d * 0.2 - 0.06), (0.1, -0.09), (0, -0.09)], (0, 0, 0), paint, sides=20, soft=30)
			m.cyl(r * 1.0, 0.05, (0, d - 0.03, 0), DARK, sides=20, hole=r * 0.965, deep=0.045)
			for k in range(10):
				with m.at(turn=(0, k * 36, 0)):
					m.tube([(0, d * 0.02 - 0.08, r * 0.12), (0, d * 0.2 - 0.07, r * 0.48), (0, d - 0.06, r * 0.96)], 0.016 * r + 0.008, DARK, 5)
			for k in range(3):
				with m.at(turn=(0, k * 120 + 60, 0)):
					m.tube([(0, d * 0.7, r * 0.86), (0, r * 0.78, 0.03)], 0.014, RAW, 5)
			m.cyl(r * 0.08, r * 0.2, (0, r * 0.8, 0), DARK, sides=10)
			m.cyl(r * 0.05, r * 0.05, (0, r * 0.68, 0), HOT_METAL, sides=10)


HOT_METAL = ("plate", 0.7, 0.2, 0.1)


@prop("radar_dish", ground=True)
def radar_dish():
	"""Looks toward -Z and up."""
	m = Model(36)
	m.box((1.8, 0.4, 1.8), (0, 0.2, 0), ("concrete", 0.55, 0.55, 0.54), 0.04)
	m.trim("hazard", (-0.85, 0.3, 0.9), (0.85, 0.3, 0.9), 0.12, "z")
	m.trim("hazard", (0.85, 0.3, -0.9), (-0.85, 0.3, -0.9), 0.12, "-z")
	m.cyl(0.5, 0.16, (0, 0.48, 0), DARK, sides=16, bevel=0.02)
	m.cyl(0.36, 1.2, (0, 1.1, 0), OLIVE, sides=8, r2=0.27, bevel=0.02)
	m.cyl(0.34, 0.12, (0, 1.72, 0), DARK, sides=16, bevel=0.02)
	m.box((0.86, 0.44, 0.56), (0, 1.98, 0.12), DARK, 0.04)
	for x in (-0.36, 0.36):
		m.prism([(-0.2, 1.8), (0.32, 1.8), (0.2, 2.85), (-0.1, 2.85)], 0.09, (x, 0, 0.05), OLIVE, 0.016)
	m.decal("louvres", (0, 1.98, 0.402), (0.5, 0.32), "z", colour=DARK[1:])
	for turn in range(4):
		with m.at(turn=(0, turn * 90 + 45, 0)):
			m.trim("light", (0, 0.72, 0.335), (0, 1.4, 0.285), 0.05, "z", HOT)
	dish(m, (0, 2.78, 0.02), 1.5, 25, GREY)
	return m


@prop("satellite_dish", ground=True)
def satellite_dish():
	m = Model(37)
	m.box((0.7, 0.12, 0.7), (0, 0.06, 0), DARK, 0.02)
	m.cyl(0.11, 0.9, (0, 0.55, 0.05), STEEL, sides=10, r2=0.08)
	m.box((0.26, 0.3, 0.26), (0, 1.02, 0.1), DARK, 0.03)
	dish(m, (0, 1.2, 0.04), 0.84, 38, GREY)
	return m


@prop("antenna_1", ground=True)
def antenna_1():
	m = Model(38)
	m.box((0.3, 0.16, 0.15), (0, 0.08, 0), DARK, 0.015)
	for x in (-0.09, 0.09):
		m.tube([(x, 0.1, 0), (x * 0.5, 3.3, 0)], 0.018, STEEL, 6)
	for k in range(8):
		a, b = 0.35 + k * 0.36, 0.35 + (k + 1) * 0.36
		wide = lambda y: 0.09 * (1 - 0.5 * (y - 0.1) / 3.2)
		m.tube([(wide(a) * (-1) ** k, a, 0), (-wide(b) * (-1) ** k, b, 0)], 0.009, STEEL, 4)
	m.box((0.14, 0.04, 0.06), (0, 3.26, 0), DARK, 0.006)
	m.tube([(0, 3.2, 0), (0, 4.0, 0)], [0.022, 0.012], STEEL, 6)
	for x, y in ((-0.42, 3.0), (0.42, 2.7), (-0.42, 2.1)):
		m.box((0.12, 0.6, 0.09), (x, y, 0), WHITE, 0.018)
		m.box((abs(x), 0.03, 0.03), (x / 2, y, 0), DARK, 0.004)
		m.trim("light", (x - 0.03, y - 0.2, 0.046), (x + 0.03, y - 0.2, 0.046), 0.02, "z", COLD)
	m.box((0.05, 0.06, 0.05), (0, 3.98, 0), HOT_METAL, 0.012)
	return m


@prop("antenna_2", ground=True)
def antenna_2():
	m = Model(39)
	m.box((0.62, 0.18, 0.62), (0, 0.09, 0), ("concrete", 0.55, 0.55, 0.54), 0.03)
	m.box((0.36, 0.7, 0.24), (0, 0.52, -0.14), DARK, 0.02)
	m.decal("text", (0, 0.62, -0.262), 0.26, "-z", colour=COLD)
	m.cyl(0.065, 4.9, (0, 2.6, 0), STEEL, sides=8, r2=0.035)
	for y, width in ((3.55, 1.25), (4.05, 0.95), (4.55, 0.65)):
		m.box((width, 0.04, 0.04), (0, y, 0), DARK, 0.006)
		m.box((0.04, 0.04, width * 0.6), (0, y, 0), DARK, 0.006)
		for x in (-width / 2, width / 2):
			m.box((0.08, 0.36, 0.05), (x, y + 0.05, 0), GREY, 0.01)
			m.trim("light", (x, y - 0.08, 0.026), (x, y + 0.12, 0.026), 0.016, "z", HOT)
	for x, z in ((-1.0, -0.6), (1.0, -0.6), (0, 1.1)):
		m.tube([(x, 0, z), (0, 3.0, 0)], 0.01, BLACK, 4)
		m.box((0.1, 0.05, 0.1), (x * 0.99, 0.025, z * 0.99), DARK, 0.008)
	m.box((0.07, 0.09, 0.07), (0, 5.07, 0), HOT_METAL, 0.015)
	return m


@prop("mortar", ground=True)
def mortar():
	"""Fires itself, toward -Z and up."""
	m = Model(40)
	m.cyl(0.34, 0.07, (0, 0.035, 0.2), DARK, sides=14, bevel=0.012)
	m.cyl(0.26, 0.12, (0, 0.12, 0.2), OLIVE, sides=14, bevel=0.015)
	for x in (-0.24, 0.24):
		m.prism([(0.02, 0.12), (0.4, 0.12), (0.26, 0.62), (0.08, 0.62)], 0.05, (x, 0, 0), OLIVE, 0.01)
		m.tube([(x * 0.6, 0.6, 0.06), (x * 1.4, 0.02, -0.42)], 0.025, STEEL, 6)
		m.box((0.12, 0.04, 0.12), (x * 1.4, 0.02, -0.4), DARK, 0.01)
	with m.at((0, 0.5, 0.17), (-30, 0, 0)):
		for x in (-0.09, 0.09):
			m.cyl(0.075, 1.0, (x, 0.12, 0), DARK, sides=12, hole=0.055, deep=0.3)
			for y in (-0.1, 0.08, 0.26, 0.44):
				m.cyl(0.088, 0.045, (x, y, 0), RAW, sides=12, bevel=0.01)
			m.trim("light", (x, -0.05, -0.077), (x, 0.42, -0.077), 0.02, "-z", HOT)
		m.box((0.4, 0.14, 0.2), (0, -0.28, 0), OLIVE, 0.02)
	m.box((0.2, 0.18, 0.12), (0.2, 0.75, 0.16), DARK, 0.012)
	m.decal("text", (0.2, 0.76, 0.222), 0.14, "z", colour=HOT)
	return m


@prop("water_tank", ground=True)
def water_tank():
	"""Whatever is in there, it isn't water any more."""
	m = Model(41)
	for x in (-0.66, 0.66):
		for z in (-0.66, 0.66):
			m.box((0.15, 1.16, 0.15), (x, 0.58, z), DARK, 0.02)
			m.box((0.26, 0.04, 0.26), (x, 0.02, z), DARK, 0.01)
	for turn in range(4):
		with m.at(turn=(0, turn * 90, 0)):
			m.tube([(-0.66, 0.12, 0.66), (0.66, 1.05, 0.66)], 0.025, STEEL, 5)
	m.cyl(0.94, 0.14, (0, 1.15, 0), DARK, sides=20, bevel=0.03)
	m.lathe([(0.84, 1.2), (0.86, 1.3), (0.86, 2.7), (0.72, 2.94), (0.3, 3.04), (0, 3.04)], (0, 0, 0), ("ribbed", 0.42, 0.45, 0.42), sides=20)
	for y in (1.3, 1.98, 2.66):
		m.cyl(0.905, 0.08, (0, y, 0), DARK, sides=20, bevel=0.015)
	m.cyl(0.24, 0.08, (0, 3.06, 0), DARK, sides=12, bevel=0.015)
	m.cyl(0.09, 1.16, (0, 0.58, 0), RUST, sides=8)
	for turn in range(3):
		with m.at(turn=(0, turn * 120, 0)):
			m.trim("dashes", (0, 1.42, 0.864), (0, 2.58, 0.864), 0.08, "z", AMBER if turn else COLD)
			with m.at(turn=(0, 32, 0)):
				m.decal("warning" if turn else "number", (0, 2.32, 0.868), 0.36, "z", colour=AMBER if turn else (0.42, 0.45, 0.42))
	m.tube(m.curve([(0.86, 2.4, 0.1), (0.93, 2.3, 0.1), (0.92, 1.4, 0.12), (0.72, 1.0, 0.2), (0.3, 0.5, 0.1), (0.05, 0.4, 0)]), 0.04, RUST, 7)
	return m


@prop("tent", ground=True)
def tent():
	"""A shelter that inflates: ribs, skin, and a light in the entrance at both ends."""
	m = Model(42, tess=0.8)
	arch = [(-0.92, 0.0), (-0.86, 0.55), (-0.62, 1.02), (-0.24, 1.26), (0.24, 1.26), (0.62, 1.02), (0.86, 0.55), (0.92, 0.0)]
	skin = ("weave", 0.37, 0.37, 0.32)
	ring = lambda z, s, y=1.0: [(x * s, h * s * y, z) for x, h in arch]
	m.loft([ring(-1.5, 0.96), ring(-0.75, 0.99), ring(0, 0.96), ring(0.75, 0.99), ring(1.5, 0.96)], skin, soft=30)
	for z in (-1.5, -0.5, 0.5, 1.5):
		m.tube([(x, h, z) for x, h in m_arch(arch, 1.0)], 0.055, ("web", 0.3, 0.3, 0.27), 7)
	for sz in (-1, 1):
		m.prism([(-0.42, 0.02), (0.42, 0.02), (0.42, 0.72), (0.24, 0.98), (-0.24, 0.98), (-0.42, 0.72)], 0.05, (0, 0, sz * 1.5), DARK, 0.012, axis="z")
		m.prism([(-0.34, 0.03), (0.34, 0.03), (0.34, 0.68), (0.2, 0.89), (-0.2, 0.89), (-0.34, 0.68)], 0.012, (0, 0, sz * 1.525), BLACK, 0.0, axis="z")
		m.trim("light", (-0.18 * sz, 0.935, sz * 1.526), (0.18 * sz, 0.935, sz * 1.526), 0.03, (0, 0, sz), COLD)
		m.decal("number", (0.6 * sz, 0.5, sz * 1.503), 0.26, (0, 0, sz), colour=skin[1:])
	for x in (-0.9, 0.9):
		m.box((0.08, 0.05, 3.1), (x, 0.025, 0), DARK, 0.012)
	return m


def m_arch(points, scale):
	return [(x * scale, y * scale) for x, y in points]


# Vehicles. Their front is -Z.

def wheel(m, x, y, z, r, w, rim=GREY, light=None, bare=False):
	side = 1 if x > 0 else -1
	with m.at((x, y, z)):
		if not bare:
			m.lathe([(r * 0.55, -w / 2), (r * 0.9, -w / 2), (r * 0.96, -w * 0.38), (r * 0.96, w * 0.38), (r * 0.9, w / 2), (r * 0.55, w / 2)], (0, 0, 0), RUBBER, axis="x", sides=18, open_=True)
			for k in range(16):
				with m.at(turn=(22.5 * k, 0, 0)):
					for s in (-1, 1):
						m.box((w * 0.44, r * 0.08, r * 0.2), (s * w * 0.25, r * 0.965, s * r * 0.08), BLACK, 0)
		m.cyl(r * 0.6, w * 0.8, (side * w * 0.06, 0, 0), DARK, axis="x" if side > 0 else "-x", sides=14, hole=r * 0.5, deep=w * 0.16, bevel=0.01)
		m.cyl(r * 0.2, w * 0.2, (side * w * 0.4, 0, 0), RAW, axis="x", sides=8, bevel=0.01)
		for k in range(6):
			with m.at((side * w * 0.34, 0, 0), (60 * k, 0, 0)):
				m.box((w * 0.1, r * 0.34, r * 0.13), (0, r * 0.32, 0), rim, 0.006)
		if light:
			for k in range(6):
				with m.at((side * w * 0.465, 0, 0), (60 * k + 30, 0, 0)):
					m.trim("light", (0, r * 0.5, r * 0.16 * side), (0, r * 0.5, -r * 0.16 * side), 0.02, (side, 0, 0), light)


def hull(m, rows, paint, soft=22, caps=(True, True), tess=None):
	"""Skin over cross sections: (z, [(x, y) from the bottom up, for the right half])."""
	m.loft([[(x, y, z) for x, y in half] + [(-x, y, z) for x, y in half[::-1]] for z, half in rows], paint, soft=soft, caps=caps, tess=tess)


@prop("truck", ground=True, reach=0.6)
def truck():
	m = Model(50, tess=1.2)
	m.box((1.0, 0.26, 6.4), (0, 0.88, 0.2), BLACK, 0.03)
	for z in (-2.66, 1.2, 2.55):
		m.cyl(0.09, 2.0, (0, 0.6, z), BLACK, axis="x", sides=8, bevel=0.01)
		m.box((0.7, 0.3, 0.2), (0, 0.72, z), BLACK, 0.03)
	for z in (-0.6, 1.2, 3.0):
		m.box((0.9, 0.24, 0.3), (0, 1.08, z), BLACK, 0.02)
	# The cab: a wedge of armour with a slit to look through.
	m.prism([(-3.5, 0.72), (-3.58, 1.3), (-3.38, 1.72), (-2.7, 1.95), (-1.2, 1.95), (-1.2, 0.95), (-1.95, 0.95), (-2.2, 1.35), (-3.1, 1.35), (-3.25, 0.72)], 2.34, (0, 0, 0), OLIVE, 0.03)
	hull(m, [(-2.86, [(1.08, 1.9), (1.0, 2.05), (0.9, 2.12)]), (-2.36, [(1.14, 1.9), (1.08, 2.4), (0.92, 2.78)]), (-1.3, [(1.14, 1.9), (1.1, 2.45), (0.94, 2.86)])], OLIVE)
	hull(m, [(-2.83, [(0.92, 2.1), (0.9, 2.14)]), (-2.43, [(0.97, 2.52), (0.9, 2.66)])], GLASS)
	m.box((1.5, 0.07, 0.12), (0, 2.82, -2.3), DARK, 0.015)
	m.trim("light", (0.68, 2.82, -2.361), (-0.68, 2.82, -2.361), 0.045, "-z", (0.85, 0.96, 1.0))
	for x in (-1, 1):
		with m.at((x * 1.138, 1.9, 0), (0, 0, x * 5.5)):
			m.prism([(-2.24, 0.1), (-1.5, 0.1), (-1.5, 0.46), (-2.16, 0.46)], 0.04, (0, 0, 0), GLASS, 0.008)
		m.box((0.24, 0.04, 0.04), (x * 1.12, 2.16, -2.6), DARK, 0.006)
		m.decal("lamp", (x * 0.86, 1.32, -3.591), 0.34, "-z", colour=(0.85, 0.96, 1.0))
		m.box((0.46, 0.4, 0.1), (x * 0.86, 1.32, -3.54), DARK, 0.02)
		m.trim("light", (x * 0.86 + 0.16, 1.05, -3.56), (x * 0.86 - 0.16, 1.05, -3.56), 0.03, "-z", AMBER)
		m.box((0.12, 0.34, 0.2), (x * 1.24, 2.25, -2.62), DARK, 0.02)
		m.prism([(-3.45, 0.62), (-3.32, 1.28), (-3.1, 1.42), (-2.25, 1.42), (-2.0, 1.22), (-1.86, 0.62), (-2.0, 0.62), (-2.14, 1.12), (-2.32, 1.3), (-3.04, 1.3), (-3.2, 1.16), (-3.3, 0.62)], 0.44, (x * 1.08, 0, 0), DARK, 0.015)
		m.cyl(0.3, 1.1, (x * 0.93, 0.84, -0.42), DARK, axis="z", sides=12, bevel=0.04)
		for z in (-0.72, -0.12):
			m.cyl(0.32, 0.06, (x * 0.93, 0.84, z), RAW, axis="z", sides=12)
		for z in (-2.66, 1.2, 2.55):
			wheel(m, x * 1.08, 0.6, z, 0.6, 0.42, light=HOT if x and z < 0 else None)
		m.box((0.46, 0.06, 2.7), (x * 1.06, 1.27, 1.9), DARK, 0.015)
	m.box((1.16, 0.46, 0.08), (0, 1.34, -3.55), BLACK, 0.02)
	for y in (1.2, 1.34, 1.48):
		m.box((1.06, 0.05, 0.06), (0, y, -3.6), STEEL, 0.01)
	m.box((2.5, 0.26, 0.22), (0, 0.78, -3.5), DARK, 0.03)
	m.trim("hazard", (1.15, 0.78, -3.612), (-1.15, 0.78, -3.612), 0.14, "-z")
	# The load: an armoured box.
	m.box((2.44, 0.14, 4.62), (0, 1.22, 1.2), DARK, 0.02)
	m.prism([(-1.2, 1.28), (1.2, 1.28), (1.2, 2.66), (0.86, 3.08), (-0.86, 3.08), (-1.2, 2.66)], 4.4, (0, 0, 1.2), ("ribbed", 0.33, 0.34, 0.29), 0.025, axis="z")
	for z in (-1.0, 0.47, 1.93, 3.4):
		m.prism([(-1.25, 1.24), (1.25, 1.24), (1.25, 2.69), (0.89, 3.14), (-0.89, 3.14), (-1.25, 2.69)], 0.13, (0, 0, z), DARK, 0.02, axis="z")
	for sx in (-1, 1):
		for z in (-0.27, 1.2, 2.66):
			m.box((0.05, 0.7, 1.0), (sx * 1.205, 1.95, z), OLIVE, 0.02)
		m.decal("emblem", (sx * 1.232, 1.95, 1.2), 0.62, (sx, 0, 0), colour=OLIVE[1:])
		m.decal("number", (sx * 1.232, 1.95, 2.66), 0.6, (sx, 0, 0), colour=OLIVE[1:])
		m.decal("hatch", (sx * 1.232, 1.95, -0.27), 0.62, (sx, 0, 0), colour=OLIVE[1:])
		a, b = (3.3, -0.9) if sx > 0 else (-0.9, 3.3)
		m.trim("light", (sx * 1.203, 2.5, a), (sx * 1.203, 2.5, b), 0.045, (sx, 0, 0), HOT)
		m.trim("hazard", (sx * 1.222, 1.22, a), (sx * 1.222, 1.22, b), 0.11, (sx, 0, 0))
	m.box((2.0, 1.5, 0.06), (0, 2.08, 3.44), DARK, 0.03)
	m.decal("door", (-0.0, 2.0, 3.472), (1.3, 1.3), "z", colour=OLIVE[1:])
	for x in (-1.02, 1.02):
		m.trim("light", (x, 1.45, 3.468), (x, 1.75, 3.468), 0.1, "z", HOT)
	return m


@prop("pickup", ground=True, reach=0.5)
def pickup():
	"""A rover of the security forces."""
	m = Model(51, tess=1.0)
	body = ("plate", 0.4, 0.41, 0.4)
	m.box((1.5, 0.22, 4.6), (0, 0.56, 0), BLACK, 0.03)
	m.prism([(-2.42, 0.55), (-2.5, 0.8), (-2.36, 1.0), (-1.05, 1.16), (2.4, 1.16), (2.5, 1.02), (2.44, 0.55)], 1.78, (0, 0, 0), body, 0.03)
	hull(m, [(-1.2, [(0.86, 1.12), (0.82, 1.16), (0.76, 1.19)]), (-0.5, [(0.88, 1.12), (0.84, 1.45), (0.68, 1.74)]), (0.72, [(0.88, 1.12), (0.84, 1.47), (0.7, 1.8)]), (0.98, [(0.88, 1.12), (0.84, 1.4), (0.7, 1.62)])], body)
	hull(m, [(-1.17, [(0.74, 1.2), (0.7, 1.225)]), (-0.6, [(0.8, 1.5), (0.68, 1.715)])], GLASS)
	for x in (-1, 1):
		with m.at((x * 0.874, 1.16, 0), (0, 0, x * 6.7)):
			m.prism([(-0.48, 0.04), (0.64, 0.04), (0.64, 0.28), (-0.42, 0.28)], 0.03, (0, 0, 0), GLASS, 0.006)
		m.box((0.2, 0.03, 0.04), (x * 0.9, 1.33, -0.7), DARK, 0.006)
		m.box((0.05, 0.42, 0.06), (x * 0.87, 1.38, 0.1), DARK, 0.01)
		for z in (-1.62, 1.55):
			wheel(m, x * 0.95, 0.42, z, 0.42, 0.34, light=None)
			m.prism([(z - 0.62, 0.5), (z - 0.52, 0.92), (z - 0.3, 1.1), (z + 0.3, 1.1), (z + 0.52, 0.92), (z + 0.62, 0.5), (z + 0.52, 0.5), (z + 0.43, 0.82), (z + 0.24, 0.96), (z - 0.24, 0.96), (z - 0.43, 0.82), (z - 0.52, 0.5)], 0.36, (x * 0.96, 0, 0), DARK, 0.014)
		m.box((0.16, 0.14, 1.9), (x * 0.95, 0.52, 0), DARK, 0.025)
		m.trim("light", (x * 1.031, 0.52, 0.8 * x), (x * 1.031, 0.52, -0.8 * x), 0.025, (x, 0, 0), HOT)
		m.box((0.3, 0.13, 0.08), (x * 0.68, 0.88, -2.46), BLACK, 0.015)
		m.trim("light", (x * 0.68 + 0.13, 0.88, -2.503), (x * 0.68 - 0.13, 0.88, -2.503), 0.07, "-z", (0.85, 0.96, 1.0))
		m.trim("light", (x * 0.72 - 0.12, 0.94, 2.495), (x * 0.72 + 0.12, 0.94, 2.495), 0.06, "z", HOT)
		m.box((0.12, 0.3, 1.52), (x * 0.83, 1.28, 1.68), body, 0.02)
		m.box((0.1, 0.12, 0.16), (x * 0.98, 1.36, -0.72), DARK, 0.015)
	m.box((1.7, 0.2, 0.14), (0, 0.6, -2.48), DARK, 0.03)
	m.tube([(-0.6, 0.62, -2.5), (-0.6, 0.98, -2.56), (0.6, 0.98, -2.56), (0.6, 0.62, -2.5)], 0.035, DARK, 8)
	m.trim("letters", (0.5, 0.79, -2.501), (-0.5, 0.79, -2.501), 0.12, "-z", body[1:])
	m.box((1.7, 0.3, 0.1), (0, 1.28, 2.42), body, 0.02)
	m.box((1.6, 0.06, 1.5), (0, 1.17, 1.68), ("tread", 0.35, 0.35, 0.35), 0.008)
	m.box((1.7, 0.16, 0.12), (0, 0.6, 2.48), DARK, 0.03)
	m.box((0.8, 0.34, 0.5), (-0.2, 1.36, 1.3), OLIVE, 0.03)
	m.decal("emblem", (0, 1.075, -1.75), 0.62, (0, 1, -0.12), "z", (0.4, 0.41, 0.4))
	m.box((1.3, 0.09, 0.18), (0, 1.812, 0.3), DARK, 0.015)
	for x in (-0.42, 0.42):
		m.trim("light", (x + 0.17, 1.835, 0.209), (x - 0.17, 1.835, 0.209), 0.04, "-z", HOT)
		m.trim("light", (x - 0.17, 1.835, 0.391), (x + 0.17, 1.835, 0.391), 0.04, "z", HOT)
	return m


@prop("car_wreck", ground=True, reach=0.6)
def car_wreck():
	"""Burnt out, years ago."""
	m = Model(52, tess=0.7)
	burnt = ("ribbed", 0.34, 0.24, 0.18)
	m.box((1.5, 0.2, 3.9), (0, 0.38, 0), BLACK, 0.02, turn=(0, 0, 2))
	with m.at((0, -0.03, 0), (1.5, 0, 2.5)):
		m.prism([(-2.08, 0.35), (-2.12, 0.62), (-1.2, 0.84), (1.7, 0.92), (2.06, 0.82), (2.08, 0.4)], 1.76, (0, 0, 0), burnt, 0.03)
		for x in (-1, 1):
			for z in (-1.32, 1.3):
				m.cyl(0.36, 0.3, (x * 0.82, 0.38, z), BLACK, axis="x" if x > 0 else "-x", sides=12, hole=0.32, deep=0.08)
			m.tube([(x * 0.8, 0.82, -1.0), (x * 0.62, 1.3, -0.3), (x * 0.62, 1.33, 0.8), (x * 0.8, 0.88, 1.6)], 0.045, RUST, 6)
			m.tube([(x * 0.8, 0.84, 0.25), (x * 0.62, 1.33, 0.3)], 0.045, RUST, 6)
		m.sheet([[(-0.66, 1.31, -0.3), (0, 1.35, -0.3), (0.66, 1.31, -0.3)], [(-0.66, 1.34, 0.3), (0, 1.32, 0.3), (0.66, 1.34, 0.3)], [(-0.64, 1.33, 0.8), (0, 1.36, 0.8), (0.64, 1.31, 0.8)]], burnt, 0.03)
		m.box((1.5, 0.06, 1.05), (0.04, 0.96, -1.5), burnt, 0.015, turn=(-22, 4, 3))
		for x in (-0.38, 0.38):
			m.box((0.5, 0.6, 0.14), (x, 0.92, 0.32), BLACK, 0.03, turn=(-12, 0, 0))
		m.box((1.4, 0.14, 0.24), (0, 0.98, -0.78), BLACK, 0.03)
	wheel(m, -0.85, 0.36, 1.32, 0.36, 0.24, rim=RUST)
	wheel(m, 0.86, 0.33, -1.33, 0.36, 0.24, rim=RUST)
	m.box((0.1, 0.62, 0.95), (0.98, 0.34, 0.3), burnt, 0.02, turn=(0, 0, -14))
	return m


@prop("tank_wreck", ground=True, reach=0.8)
def tank_wreck():
	"""An assault tank that didn't make it. Its gun hangs toward -Z."""
	m = Model(53, tess=1.2)
	armour = ("ribbed", 0.36, 0.27, 0.21)
	for x in (-1, 1):
		m.prism([(-2.5, 0.0), (2.4, 0.0), (2.9, 0.42), (2.8, 0.86), (-2.75, 0.86), (-2.95, 0.46)], 0.62, (x * 1.62, 0, 0), BLACK, 0.03)
		for k in range(18):
			m.box((0.7, 0.07, 0.2), (x * 1.62, 0.035, -2.4 + k * 0.28), RUST, 0.012)
			m.box((0.7, 0.07, 0.2), (x * 1.62, 0.86, -2.6 + k * 0.31), RUST, 0.012)
		for k in range(5):
			m.cyl(0.33, 0.1, (x * 1.95, 0.38, -2.0 + k * 1.0), DARK, axis=(x, 0, 0), sides=12, hole=0.24, deep=0.05)
		m.prism([(-3.0, 0.82), (-3.1, 1.0), (-2.6, 1.22), (2.7, 1.22), (3.0, 0.95), (2.9, 0.82)], 0.72, (x * 1.66, 0, 0), armour, 0.025)
		m.prism([(-1.9, 0.52), (-0.5, 0.52), (-0.4, 1.12), (-1.9, 1.12)], 0.06, (x * 2.02, 0, 0.2), OLIVE, 0.015)
		m.prism([(0.6, 0.6), (2.0, 0.52), (2.0, 1.12), (0.5, 1.12)], 0.06, (x * 2.02, 0, 0.1), OLIVE, 0.015) if x > 0 else None
	m.prism([(-3.3, 0.72), (-2.5, 1.3), (2.6, 1.42), (3.1, 1.1), (2.9, 0.4), (-2.9, 0.32)], 2.6, (0, 0, 0), armour, 0.035)
	m.decal("louvres", (0, 1.425, 2.0), (1.6, 0.8), (0, 1, -0.02), "-z", RUST[1:])
	with m.at((0.1, 1.36, 0.15), (2, -16, 4)):
		m.cyl(1.05, 0.16, (0, 0.05, 0), DARK, sides=18, bevel=0.03)
		hull(m, [(-1.35, [(0.5, 0.1), (0.62, 0.3), (0.4, 0.42)]), (-0.5, [(1.0, 0.1), (1.12, 0.36), (0.75, 0.66)]), (0.9, [(1.0, 0.1), (1.1, 0.38), (0.75, 0.7)]), (1.5, [(0.7, 0.14), (0.78, 0.36), (0.5, 0.58)])], armour, tess=1.0)
		m.cyl(0.32, 0.06, (0.35, 0.72, 0.4), DARK, sides=12, hole=0.25, deep=0.05)
		m.box((0.34, 0.3, 0.4), (0, 0.27, -1.4), DARK, 0.03)
		with m.at((0, 0.27, -1.5), (-7, 0, 0)):
			for x in (-0.11, 0.11):
				m.box((0.09, 0.2, 1.7), (x, 0, -0.75), RUST, 0.02)
			for z in (-0.2, -0.7, -1.2):
				m.box((0.36, 0.28, 0.12), (0, 0, z), DARK, 0.02)
		m.decal("emblem", (1.115, 0.33, 0.25), 0.46, (1, 0.0, 0), colour=armour[1:])
	m.box((0.9, 0.05, 0.7), (-0.9, 1.5, -1.6), armour, 0.015, turn=(18, 30, 12))
	return m


@prop("helicopter", ground=True, reach=0.7)
def helicopter():
	"""A dropship that radar can't see: flat facets, no corners that shine back."""
	m = Model(54, tess=1.4)
	skin, edge = ("plate", 0.33, 0.345, 0.36), DARK
	body = [
		(-4.28, [(0.12, 1.28), (0.2, 1.38), (0.2, 1.44), (0.12, 1.52), (0.05, 1.54)]),
		(-3.5, [(0.48, 0.92), (0.78, 1.28), (0.76, 1.42), (0.5, 1.82), (0.2, 1.92)]),
		(-2.4, [(0.68, 0.72), (1.06, 1.24), (1.04, 1.46), (0.78, 2.26), (0.38, 2.44)]),
		(-1.2, [(0.76, 0.66), (1.14, 1.24), (1.12, 1.52), (0.88, 2.46), (0.46, 2.68)]),
		(1.2, [(0.76, 0.66), (1.14, 1.24), (1.12, 1.54), (0.88, 2.5), (0.46, 2.74)]),
		(2.4, [(0.58, 0.92), (0.92, 1.42), (0.9, 1.66), (0.7, 2.42), (0.34, 2.66)]),
		(4.0, [(0.28, 1.42), (0.48, 1.72), (0.47, 1.88), (0.34, 2.34), (0.14, 2.48)]),
		(6.0, [(0.16, 1.74), (0.28, 1.94), (0.27, 2.06), (0.2, 2.32), (0.08, 2.4)]),
		(7.0, [(0.06, 1.98), (0.1, 2.08), (0.1, 2.14), (0.08, 2.3), (0.03, 2.34)])]
	hull(m, body, skin)
	hull(m, [(-3.44, [(0.6, 1.66), (0.53, 1.85), (0.2, 1.955)]), (-2.4, [(0.92, 1.8), (0.79, 2.29), (0.36, 2.475)]), (-1.75, [(0.97, 1.96), (0.84, 2.4), (0.42, 2.6)])], GLASS)
	m.box((0.07, 0.05, 1.9), (0, 2.31, -2.62), edge, 0.01, turn=(-19, 0, 0))
	m.box((0.5, 0.2, 0.5), (0, 0.92, -3.1), edge, 0.05, turn=(24, 0, 0))
	m.decal("lamp", (0, 0.828, -3.141), 0.22, (0, -0.9135, -0.4067), "-z", colour=HOT)
	# Engines on its back.
	hull(m, [(-1.5, [(0.52, 2.6), (0.62, 2.72), (0.44, 2.9)]), (-1.0, [(0.66, 2.55), (0.76, 2.8), (0.5, 3.16)]), (1.0, [(0.66, 2.55), (0.76, 2.82), (0.5, 3.2)]), (2.0, [(0.4, 2.55), (0.5, 2.7), (0.3, 2.9)])], edge)
	m.cyl(0.16, 0.36, (0, 3.32, -0.3), STEEL, sides=10, r2=0.13)
	for x in (-1, 1):
		m.prism([(-1.52, 2.62), (-1.34, 3.02), (-1.2, 3.02), (-1.2, 2.62)], 0.34, (x * 0.45, 0, -0.06), BLACK, 0.02)
		m.cyl(0.115, 0.2, (x * 0.24, 2.71, 1.98), BLACK, axis="z", sides=12, bevel=0.015, hole=0.09, deep=0.08)
		m.decal("lamp", (x * 0.24, 2.71, 2.003), 0.15, "z", colour=AMBER)
		# The door, and the red light inside.
		with m.at((x * 1.13, 1.24, 0), (0, 0, x * 3.9)):
			m.prism([(-1.0, 0), (0.62, 0), (0.62, 0.29), (-1.0, 0.29)], 0.04, (0, 0, 0), edge, 0.01)
			m.trim("light", (x * 0.0205, 0.035, 0.55 * x), (x * 0.0205, 0.035, -0.93 * x), 0.03, (x, 0, 0), HOT)
		with m.at((x * 1.115, 1.53, 0), (0, 0, x * 14.2)):
			m.prism([(-1.0, 0), (0.62, 0), (0.62, 0.62), (0.45, 0.8), (-0.85, 0.8), (-1.0, 0.62)], 0.04, (0, 0, 0), edge, 0.015)
			m.decal("dark_window", (x * 0.0205, 0.4, -0.2), (0.62, 0.46), (x, 0, 0), colour=GLASS[1:])
		m.decal("emblem", (x * 0.998, 2.02, 0.92), 0.44, (x, 0.25, 0), colour=skin[1:])
		# Stub wings with pods.
		m.prism([(0.2, 1.42), (1.35, 1.42), (1.15, 1.56), (0.45, 1.56)], 0.3, (x * 1.2, 0, 0), edge, 0.02)
		# Legs.
		for z in (-2.05, 1.1):
			m.tube([(x * 0.7, 1.0, z), (x * 1.0, 0.17, z)], [0.07, 0.055], STEEL, 8)
			m.box((0.24, 0.16, 0.72), (x * 1.0, 0.11, z), edge, 0.04)
		# The tail, leaning outward.
		m.prism([(5.45, 2.08), (6.3, 3.5), (7.05, 3.5), (6.8, 2.08)], 0.09, (x * 0.42, 0, 0), edge, 0.02, turn=(0, 0, -x * 9), narrow=0.94)
		with m.at((x * 0.42, 0, 0), (0, 0, -x * 9)):
			m.trim("light", (x * 0.0455, 3.36, 6.4 if x < 0 else 6.9), (x * 0.0455, 3.36, 6.9 if x < 0 else 6.4), 0.04, (x, 0, 0), HOT)
		m.prism([(4.6, 2.05), (6.6, 2.05), (6.4, 2.14), (4.85, 2.14)], 0.9, (x * 0.66, 0, 0), edge, 0.015)
	m.node("Rotor", (0, 3.6, -0.3))
	m.cyl(0.26, 0.2, (0, 3.6, -0.3), DARK, sides=12, bevel=0.03)
	for k in range(5):
		with m.at((0, 3.6, -0.3), (0, 72 * k, 0)):
			m.box((0.16, 0.08, 0.7), (0, 0.0, -0.5), STEEL, 0.02)
			m.prism([(-0.13, -0.75), (0.17, -0.75), (0.17, -4.7), (0.34, -5.5), (0.1, -5.5), (-0.13, -4.8)], 0.035, (0, 0.01, 0), BLACK, 0.01, axis="y", turn=(0, 0, 4))
			m.trim("light", (0.2, 0.045, -5.45), (0.12, 0.045, -4.95), 0.03, "y", HOT)
	return m


def motor(m, at, r, tall, paint=BLACK):
	"""It stands on `at`: a foot, a bell with slots, and a bright shaft."""
	x, y, z = at
	m.cyl(r * 1.25, tall * 0.25, (x, y + tall * 0.12, z), GREY, sides=12, bevel=r * 0.12)
	m.cyl(r, tall * 0.7, (x, y + tall * 0.58, z), paint, sides=12, bevel=r * 0.2)
	m.cyl(r * 1.06, tall * 0.1, (x, y + tall * 0.42, z), STEEL, sides=12, bevel=r * 0.06)
	m.cyl(r * 0.28, tall * 0.35, (x, y + tall * 1.0, z), STEEL, sides=6, bevel=0)


def blades(m, at, long, wide, turn, lift=9, tips=None):
	"""Two of them, broad near the middle and thin at the ends, on a hub."""
	for half in (0, 180):
		with m.at(at, (0, turn + half, 0)):
			m.prism([(0, -wide * 0.25), (long * 0.16, -wide * 0.62), (long * 0.4, -wide * 0.55), (long * 0.5, -wide * 0.1), (long * 0.5, wide * 0.18), (long * 0.18, wide * 0.4), (0, wide * 0.25)], wide * 0.16, (0, 0, 0), BLACK, 0, axis="y", turn=(lift, 0, 0))
			if tips:
				m.prism([(long * 0.42, -wide * 0.51), (long * 0.502, -wide * 0.1), (long * 0.502, wide * 0.18), (long * 0.42, wide * 0.25)], wide * 0.2, (0, 0, 0), tips, 0, axis="y", turn=(lift, 0, 0))
	m.cyl(wide * 0.42, wide * 0.4, at, GREY, sides=8, bevel=wide * 0.06)


def eye(m, at, r, lens=COLD, tilt=0):
	"""A camera in a ball that looks forward."""
	with m.at(at, (tilt, 0, 0)):
		m.lathe([(0, -r), (r * 0.6, -r * 0.8), (r, 0), (r * 0.6, r * 0.8), (0, r)], (0, 0, 0), BLACK, sides=14, soft=60)
		m.cyl(r * 0.72, r * 0.5, (0, 0, -r * 0.94), DARK, axis="-z", sides=14, bevel=r * 0.08, hole=r * 0.56, deep=r * 0.16)
		m.decal("lamp", (0, 0, -r * 1.035), r * 1.05, "-z", colour=lens, off=r * 0.01)


@prop("drone", reach=0.12)
def drone():
	m = Model(55)
	# A tray with the battery, and a lid of lighter plates on it.
	hull(m, [(-0.13, [(0.03, 0.085), (0.045, 0.1), (0.03, 0.118)]), (-0.07, [(0.05, 0.068), (0.078, 0.1), (0.05, 0.136)]), (0.06, [(0.05, 0.068), (0.078, 0.1), (0.05, 0.142)]), (0.14, [(0.025, 0.09), (0.04, 0.108), (0.025, 0.126)])], DARK, soft=20)
	m.prism([(-0.024, -0.118), (0.024, -0.118), (0.046, -0.06), (0.046, 0.05), (0.03, 0.108), (-0.03, 0.108), (-0.046, 0.05), (-0.046, -0.06)], 0.012, (0, 0.142, 0), GREY, 0.003, axis="y", turn=(-1.2, 0, 0))
	m.trim("light", (0, 0.1495, 0.05), (0, 0.1465, -0.06), 0.012, "y", COLD, 0.0008)
	m.prism([(-0.02, 0.058), (0.02, 0.058), (0.026, 0.066), (0.02, 0.1), (-0.02, 0.1), (-0.026, 0.066)], 0.01, (0, 0.151, 0), BLACK, 0.002, axis="y")
	for x in (-1, 1):
		m.decal("louvres", (x * 0.0655, 0.119, -0.005), (0.07, 0.026), (x, 0.72, 0), colour=DARK[1:], off=0.001)
		m.trim("bolts", (x * 0.0655, 0.083, 0.045 * x), (x * 0.0655, 0.083, -0.055 * x), 0.01, (x, -0.85, 0), DARK[1:], 0.001)
		m.tube([(x * 0.02, 0.122, 0.105), (x * 0.03, 0.17, 0.14)], [0.0026, 0.0016], BLACK, 5)
	m.box((0.062, 0.03, 0.12), (0, 0.06, 0.03), BLACK, 0.006)
	m.trim("dashes", (0.024, 0.0605, 0.09), (-0.024, 0.0605, 0.09), 0.012, "z", COLD, 0.0008)
	# The camera hangs in a fork under its nose.
	for x in (-1, 1):
		m.prism([(-0.128, 0.076), (-0.092, 0.076), (-0.096, 0.108), (-0.116, 0.108)], 0.005, (x * 0.031, 0, 0), GREY, 0.0012)
	eye(m, (0, 0.082, -0.113), 0.027, tilt=-6)
	for x in (-1, 1):
		for z in (-1, 1):
			at = (x * 0.165, 0.12, z * 0.145)
			# An arm with a hinge, that carries the motor and the ring around it.
			m.cyl(0.013, 0.034, (x * 0.062, 0.104, z * 0.062), STEEL, sides=10, bevel=0.002)
			m.box((0.022, 0.016, 0.142), (x * 0.115, 0.104, z * 0.103), GREY, 0.004, turn=(0, x * z * 51, 0))
			m.box((0.008, 0.007, 0.1), (x * 0.115, 0.1135, z * 0.103), BLACK, 0.0015, turn=(0, x * z * 51, 0))
			motor(m, (at[0], 0.104, at[2]), 0.0135, 0.032)
			m.lathe([(0.0835, -0.016), (0.09, -0.018), (0.0955, -0.008), (0.096, 0.01), (0.092, 0.022), (0.0835, 0.022), (0.082, 0.004), (0.0835, -0.016)], at, DARK, sides=22, open_=True)
			for turn in (0, 60, 120):
				m.box((0.17, 0.007, 0.006), (at[0], 0.107, at[2]), DARK, 0, turn=(0, turn + 21 * x * z, 0))
			m.trim("light", (at[0] + x * 0.0962, 0.123, at[2] + 0.02 * x), (at[0] + x * 0.0962, 0.123, at[2] - 0.02 * x), 0.01, (x, 0, 0), COLD, 0.0008)
			# A leg that folds up against the arm.
			m.cyl(0.0085, 0.018, (x * 0.118, 0.098, z * 0.106), BLACK, axis=(1, 0, -x * z), sides=8, bevel=0.0015)
			m.tube([(x * 0.118, 0.1, z * 0.106), (x * 0.127, 0.052, z * 0.114), (x * 0.133, 0.007, z * 0.119)], [0.0066, 0.0058, 0.0048], DARK, 7)
			m.lathe([(0, 0), (0.009, 0.0008), (0.0085, 0.008), (0.004, 0.013), (0, 0.013)], (x * 0.133, 0.0, z * 0.119), RUBBER, sides=8)
	m.node("Rotors", (0, 0.157, 0))
	for x in (-1, 1):
		for z in (-1, 1):
			for turn in (30, 120):
				blades(m, (x * 0.165, 0.139, z * 0.145), 0.158, 0.019, turn)
	return m


@prop("drone_micro", reach=0.05)
def drone_micro():
	"""It fits into a hand: a slim body with a thin tail, and one rotor on top."""
	m = Model(59, uv=0.5)
	hull(m, [(-0.088, [(0.005, 0.017), (0.0095, 0.023), (0.005, 0.029)]), (-0.076, [(0.0105, 0.0105), (0.0165, 0.022), (0.0095, 0.0345)]), (-0.05, [(0.0135, 0.0075), (0.02, 0.022), (0.012, 0.0405)]), (-0.01, [(0.0135, 0.008), (0.0195, 0.0245), (0.0115, 0.0425)]), (0.024, [(0.009, 0.0155), (0.0135, 0.0275), (0.008, 0.039)]), (0.05, [(0.0035, 0.025), (0.0052, 0.0295), (0.0035, 0.034)])], DARK, soft=32)
	m.prism([(-0.006, -0.056), (0.006, -0.056), (0.0098, -0.04), (0.0098, 0.0), (0.006, 0.014), (-0.006, 0.014), (-0.0098, 0.0), (-0.0098, -0.04)], 0.003, (0, 0.0425, 0), GREY, 0.0008, axis="y", turn=(1.6, 0, 0))
	# One eye in front, one that looks down.
	m.cyl(0.0085, 0.007, (0, 0.0225, -0.0885), BLACK, axis="-z", sides=14, bevel=0.0008, hole=0.0062, deep=0.002)
	m.decal("lamp", (0, 0.0225, -0.09), 0.0125, "-z", colour=COLD, off=0.0002)
	m.cyl(0.0058, 0.006, (0, 0.0075, -0.052), BLACK, axis="-y", sides=12, bevel=0.0006, hole=0.0044, deep=0.0015)
	m.decal("glass", (0, 0.006, -0.052), 0.009, "-y", "-z", colour=GLASS[1:], off=0.0002)
	for x in (-1, 1):
		m.trim("light", (x * 0.01985, 0.0235, -0.045 if x > 0 else -0.015), (x * 0.01985, 0.0235, -0.015 if x > 0 else -0.045), 0.003, (x, 0, 0), COLD, 0.0005)
		m.decal("louvres", (x * 0.0168, 0.0325, -0.03), (0.024, 0.009), (x, 0.5, 0), colour=DARK[1:], off=0.0005)
		m.tube(m.curve([(x * 0.009, 0.0125, -0.046), (x * 0.0165, 0.005, -0.048), (x * 0.0185, 0.0012, -0.05)], 2), 0.0012, BLACK, 5)
		m.tube(m.curve([(x * 0.009, 0.0125, 0.012), (x * 0.0165, 0.005, 0.014), (x * 0.0185, 0.0012, 0.016)], 2), 0.0012, BLACK, 5)
		m.tube([(x * 0.0185, 0.003, -0.062), (x * 0.0185, 0.0014, -0.056), (x * 0.0185, 0.0014, 0.024)], 0.0014, BLACK, 6)
	# The tail, with a fin and a small rotor in a ring.
	m.tube([(0, 0.0295, 0.044), (0, 0.0305, 0.09), (0, 0.031, 0.126)], [0.0036, 0.0027, 0.0022], GREY, 8)
	m.prism([(0.107, 0.012), (0.117, 0.012), (0.123, 0.03), (0.138, 0.05), (0.129, 0.05), (0.112, 0.031)], 0.0022, (0, 0, 0), DARK, 0.0006)
	m.lathe([(0.0118, -0.0014), (0.0136, -0.0014), (0.0136, 0.0014), (0.0118, 0.0014), (0.0118, -0.0014)], (0.004, 0.031, 0.124), DARK, axis="x", sides=16, open_=True)
	m.box((0.0012, 0.0225, 0.0028), (0.004, 0.031, 0.124), BLACK, 0, turn=(24, 0, 0))
	m.box((0.0012, 0.0225, 0.0028), (0.004, 0.031, 0.124), BLACK, 0, turn=(114, 0, 0))
	m.cyl(0.0024, 0.005, (0.003, 0.031, 0.124), STEEL, axis="x", sides=8, bevel=0.0005)
	m.cyl(0.0062, 0.006, (0, 0.0455, -0.012), BLACK, sides=10, bevel=0.001)
	m.cyl(0.0022, 0.018, (0, 0.053, -0.012), STEEL, sides=8, bevel=0.0004)
	m.node("Rotors", (0, 0.061, -0.012))
	m.box((0.006, 0.0022, 0.024), (0, 0.0585, -0.012), STEEL, 0.0006)
	blades(m, (0, 0.061, -0.012), 0.188, 0.0115, 20, 8, ("plate", 0.55, 0.78, 0.8))
	return m


@prop("drone_long", reach=0.18)
def drone_long():
	"""Wings to glide on, four rotors to stand still, and half of it is battery. From below, everybody knows it by its wings."""
	m = Model(60)
	hull(m, [(-0.36, [(0.012, 0.1), (0.022, 0.116), (0.012, 0.13)]), (-0.32, [(0.026, 0.083), (0.041, 0.113), (0.026, 0.142)]), (-0.25, [(0.042, 0.07), (0.06, 0.112), (0.04, 0.155)]), (0.02, [(0.046, 0.066), (0.066, 0.112), (0.044, 0.164)]), (0.2, [(0.03, 0.082), (0.044, 0.116), (0.028, 0.15)]), (0.36, [(0.012, 0.108), (0.018, 0.12), (0.012, 0.132)])], DARK, soft=26)
	m.cyl(0.02, 0.022, (0, 0.114, -0.357), BLACK, axis="-z", sides=14, bevel=0.002, hole=0.015, deep=0.005)
	m.decal("lamp", (0, 0.114, -0.3632), 0.03, "-z", colour=COLD, off=0.0005)
	# Below: the camera it's all about, and the lid of the battery.
	m.cyl(0.034, 0.02, (0, 0.069, -0.2), GREY, sides=16, bevel=0.003)
	eye(m, (0, 0.048, -0.2), 0.026, tilt=-28)
	m.prism([(-0.034, -0.13), (0.034, -0.13), (0.04, -0.115), (0.04, 0.06), (0.03, 0.075), (-0.03, 0.075), (-0.04, 0.06), (-0.04, -0.115)], 0.01, (0, 0.065, 0), GREY, 0.002, axis="y")
	m.decal("warning", (0, 0.06, -0.03), 0.045, "-y", "-z", colour=GREY[1:], off=0.0008)
	m.box((0.076, 0.026, 0.2), (0, 0.166, -0.06), GREY, 0.008)
	m.trim("light", (0, 0.18, 0.03), (0, 0.18, -0.15), 0.014, "y", COLD, 0.0008)
	m.decal("number", (0, 0.1655, 0.13), 0.05, (0, 1, 0.12), "-z", colour=DARK[1:])
	m.tube([(0, 0.15, 0.2), (0, 0.205, 0.225)], [0.004, 0.002], BLACK, 6)
	for x in (-1, 1):
		m.decal("louvres", (x * 0.0575, 0.137, 0.045), (0.07, 0.026), (x, 0.42, 0.06), colour=DARK[1:], off=0.002)
		# A wing with a dark edge in front and a flap at the back, a boom below it with a rotor at each end, and half of the tail.
		m.prism([(x * 0.05, -0.11), (x * 0.3, -0.1), (x * 0.56, -0.03), (x * 0.585, 0.045), (x * 0.3, 0.075), (x * 0.05, 0.1)][::x], 0.016, (0, 0.142, 0), GREY, 0.004, axis="y", turn=(0, 0, x * 3))
		with m.at((0, 0.142, 0), (0, 0, x * 3)):
			m.tube([(x * 0.05, 0, -0.112), (x * 0.3, 0, -0.102), (x * 0.555, 0, -0.034)], [0.0095, 0.009, 0.007], DARK, 8)
			m.prism([(x * 0.36, 0.05), (x * 0.565, 0.028), (x * 0.576, 0.058), (x * 0.365, 0.083)][::x], 0.009, (0, 0.001, 0), DARK, 0.0025, axis="y")
			for far in (0.4, 0.52):
				m.box((0.006, 0.007, 0.03), (x * far, 0.0105, 0.043), BLACK, 0.0015)
			for face in (-1, 1):
				m.trim("seams", (x * 0.2, face * 0.008, 0.08), (x * 0.2, face * 0.008, -0.1), 0.02, (0, face, 0), GREY[1:], 0.0008)
		m.trim("light", (x * 0.592, 0.1735, 0.036), (x * 0.566, 0.1735, -0.022), 0.012, (x, 0.05, -0.3), COLD, 0.0012)
		m.tube([(x * 0.3, 0.132, -0.288), (x * 0.3, 0.132, -0.275), (x * 0.3, 0.132, 0.275), (x * 0.3, 0.132, 0.288)], [0.007, 0.0145, 0.0145, 0.007], DARK, 10)
		m.prism([(-0.08, 0.126), (0.06, 0.126), (0.045, 0.158), (-0.065, 0.158)], 0.034, (x * 0.3, 0, 0), GREY, 0.005)
		m.box((0.007, 0.11, 0.05), (x * 0.052, 0.17, 0.335), GREY, 0.002, turn=(-18, 0, -x * 38))
		m.box((0.009, 0.1, 0.012), (x * 0.0535, 0.172, 0.354), DARK, 0.002, turn=(-18, 0, -x * 38))
		for z in (-1, 1):
			motor(m, (x * 0.3, 0.142, z * 0.26), 0.0185, 0.036)
		for z in (-0.13, 0.1):
			m.tube([(x * 0.04, 0.078, z), (x * 0.075, 0.04, z), (x * 0.1, 0.008, z)], [0.0075, 0.006, 0.005], DARK, 7)
		m.tube(m.curve([(x * 0.1, 0.018, -0.215), (x * 0.1, 0.006, -0.19), (x * 0.1, 0.006, 0), (x * 0.1, 0.006, 0.15)], 3), 0.006, BLACK, 7)
	m.node("Rotors", (0, 0.178, 0))
	for x in (-1, 1):
		for z in (-1, 1):
			blades(m, (x * 0.3, 0.181, z * 0.26), 0.27, 0.026, 25 * x * z + 10)
	return m


# What drones carry. It hangs down from where it's fixed.

def mount(m):
	m.box((0.03, 0.008, 0.03), (0, -0.003, 0), DARK, 0.002)


@prop("night_camera", reach=0.04)
def night_camera():
	"""A ball with two eyes."""
	m = Model(61)
	mount(m)
	m.lathe([(0, 0.022), (0.013, 0.019), (0.021, 0.009), (0.023, 0), (0.021, -0.009), (0.013, -0.019), (0, -0.022)], (0, -0.028, 0), DARK, sides=14)
	for y, r in ((-0.024, 0.0095), (-0.0405, 0.005)):
		m.cyl(r, 0.012, (0, y, -0.02), BLACK, axis="-z", sides=12, hole=r * 0.75, deep=0.003)
		m.decal("lamp", (0, y, -0.0232), r * 1.6, "-z", colour=COLD, off=0.0005)
	return m


@prop("thermal_camera", reach=0.04)
def thermal_camera():
	"""A square head with one lens of dull gold."""
	m = Model(62)
	mount(m)
	m.box((0.057, 0.005, 0.018), (0, -0.0075, 0), STEEL, 0.0015)
	for x in (-1, 1):
		m.box((0.005, 0.034, 0.018), (x * 0.0245, -0.022, 0), STEEL, 0.0015)
	m.box((0.045, 0.036, 0.05), (0, -0.03, -0.002), SAND, 0.005)
	m.cyl(0.0155, 0.014, (0, -0.03, -0.029), BLACK, axis="-z", sides=16, hole=0.0125, deep=0.005)
	m.decal("glass", (0, -0.03, -0.0318), 0.023, "-z", colour=(0.72, 0.45, 0.16), off=0.0005)
	m.trim("light", (-0.0228, -0.018, 0.016), (-0.0228, -0.018, -0.014), 0.005, "-x", AMBER, 0.0006)
	return m


@prop("speaker", reach=0.04)
def speaker():
	"""A horn that points ahead and down."""
	m = Model(63)
	mount(m)
	with m.at((0, -0.034, 0), (-28, 0, 0)):
		m.lathe([(0.012, 0.03), (0.013, 0.004), (0.02, -0.022), (0.034, -0.042), (0.0315, -0.042), (0.0175, -0.02), (0.009, 0.0), (0, 0.002)], (0, 0, 0), GREY, axis="z", sides=16)
		m.lathe([(0.0335, -0.043), (0.0355, -0.043), (0.0355, -0.038), (0.0322, -0.038)], (0, 0, 0), ("plate", 0.55, 0.78, 0.8), axis="z", sides=16)
		m.cyl(0.018, 0.026, (0, 0, 0.034), DARK, axis="z", sides=14, bevel=0.003)
		m.trim("light", (-0.012, 0.0188, 0.034), (0.012, 0.0188, 0.034), 0.006, "y", COLD, 0.0006)
	return m


@prop("pulse", reach=0.05)
def pulse():
	"""Two coils around a cell that glows once it's charged."""
	m = Model(64)
	mount(m)
	m.cyl(0.013, 0.056, (0, -0.034, 0), ("plate", 0.55, 0.78, 0.8), sides=12, bevel=0.002)
	for y in (-0.02, -0.05):
		m.lathe([(0.032, -0.005), (0.04, -0.005), (0.043, 0), (0.04, 0.005), (0.032, 0.005)], (0, y, 0), ("plate", 0.55, 0.3, 0.14), sides=20, open_=True)
	for k in range(4):
		with m.at((0, -0.035, 0), (0, 45 + 90 * k, 0)):
			m.box((0.03, 0.044, 0.004), (0.024, 0, 0), DARK, 0.001)
			m.trim("light", (0.0132, 0.018, 0), (0.0132, -0.018, 0), 0.005, "x", COLD, 0.0012)
	return m


@prop("jammer", ground=True)
def jammer():
	"""Four flat aerials around a mast, one for every side. They glow, so everybody sees what keeps the drones away. Somebody
	cuts it at the cabinet, from any side."""
	m = Model(65)
	m.box((1.1, 0.14, 1.1), (0, 0.07, 0), DARK, 0.03)
	m.trim("hazard", (-0.5, 0.075, 0.552), (0.5, 0.075, 0.552), 0.1, "z")
	m.trim("hazard", (0.5, 0.075, -0.552), (-0.5, 0.075, -0.552), 0.1, "-z")
	m.box((0.78, 0.86, 0.7), (0, 0.58, 0), OLIVE, 0.04)
	m.box((0.86, 0.09, 0.78), (0, 1.03, 0), DARK, 0.025)
	for x in (-0.4, 0.4):
		for z in (-0.36, 0.36):
			m.box((0.08, 0.92, 0.08), (x, 0.58, z), DARK, 0.014)
	for sz in (-1, 1):
		m.decal("buttons", (-0.17 * sz, 0.74, sz * 0.352), (0.32, 0.26), (0, 0, sz), colour=HOT)
		m.decal("warning", (0.2 * sz, 0.75, sz * 0.352), 0.2, (0, 0, sz), colour=HOT)
		m.decal("louvres", (0, 0.36, sz * 0.352), (0.6, 0.3), (0, 0, sz), colour=OLIVE[1:])
		m.decal("fan", (sz * 0.392, 0.6, 0), 0.5, (sz, 0, 0), colour=OLIVE[1:])
	# What feeds the aerials: coils on a mast, and four cables.
	m.cyl(0.06, 1.7, (0, 1.88, 0), STEEL, sides=10)
	m.cyl(0.17, 0.1, (0, 1.12, 0), DARK, sides=16, bevel=0.02)
	for k in range(3):
		m.cyl(0.13, 0.05, (0, 1.24 + k * 0.1, 0), RAW, sides=16, bevel=0.012)
	m.cyl(0.095, 0.3, (0, 1.32, 0), BLACK, sides=12)
	for turn in range(4):
		with m.at(turn=(0, turn * 90 + 45, 0)):
			m.trim("light", (0, 1.19, 0.097), (0, 1.45, 0.097), 0.05, "z", HOT)
			m.tube(m.curve([(0.1, 1.08, 0.14), (0.13, 1.35, 0.22), (0.08, 1.6, 0.2), (0.05, 1.82, 0.2)]), 0.016, BLACK, 6)
			for y in (1.72, 2.36):
				m.box((0.05, 0.04, 0.2), (0, y, 0.13), DARK, 0.008)
			with m.at((0, 2.04, 0.25), (6, 0, 0)):
				m.box((0.3, 0.92, 0.06), (0, 0, 0), DARK, 0.02)
				m.box((0.25, 0.84, 0.03), (0, 0, 0.035), GREY, 0.012)
				m.trim("light", (0, -0.36, 0.051), (0, 0.36, 0.051), 0.035, "z", HOT)
				for y in (-0.3, 0.3):
					m.box((0.31, 0.03, 0.075), (0, y, 0.004), RAW, 0.005)
	m.cyl(0.1, 0.08, (0, 2.6, 0), DARK, sides=12, bevel=0.015)
	m.box((0.07, 0.08, 0.07), (0, 2.68, 0), HOT_METAL, 0.015)
	return m


@prop("sentinel", reach=0.25)
def sentinel():
	"""Theirs: twice as wide as ours, in plates that have seen a lot, around one red eye that looks down."""
	m = Model(66)
	hull(m, [(-0.27, [(0.05, 0.3), (0.075, 0.335), (0.05, 0.365)]), (-0.17, [(0.1, 0.265), (0.15, 0.325), (0.1, 0.4)]), (0.15, [(0.11, 0.26), (0.16, 0.325), (0.1, 0.415)]), (0.27, [(0.06, 0.295), (0.085, 0.335), (0.05, 0.375)])], DARK, soft=20)
	m.box((0.2, 0.03, 0.26), (0, 0.415, 0.0), GREY, 0.01)
	m.decal("fan", (0, 0.4305, 0.03), 0.16, "y", "-z", colour=GREY[1:])
	m.trim("hazard", (-0.085, 0.4305, -0.105), (0.085, 0.4305, -0.105), 0.035, "y")
	# Plates bolted on where they've been hit before, and what cools them.
	for x in (-1, 1):
		with m.at((x * 0.13, 0.364, 0), (0, 0, x * 35)):
			m.prism([(-0.13, -0.034), (-0.05, -0.034), (-0.02, -0.016), (0.11, -0.016), (0.13, 0.0), (0.11, 0.03), (-0.12, 0.03), (-0.145, 0.0)], 0.014, (0, 0, 0), GREY if x > 0 else RUST, 0.004)
			for z in (-0.11, 0.1):
				m.cyl(0.006, 0.006, (x * 0.008, 0.014, z), STEEL, axis="x", sides=8, bevel=0.001)
		m.decal("louvres", (x * 0.131, 0.291, 0.0), (0.13, 0.045), (x, -0.8, 0), colour=DARK[1:], off=0.003)
	m.decal("exhaust", (0, 0.335, 0.2705), (0.1, 0.05), "z", colour=DARK[1:], off=0.0015)
	m.decal("emblem", (0, 0.335, -0.2705), 0.055, "-z", colour=DARK[1:], off=0.0015)
	# The eye, in a fork.
	for x in (-1, 1):
		m.box((0.022, 0.13, 0.06), (x * 0.115, 0.2, 0), GREY, 0.006)
		m.cyl(0.03, 0.02, (x * 0.128, 0.15, 0), DARK, axis="x", sides=12, bevel=0.004)
	m.lathe([(0, 0.1), (0.06, 0.082), (0.095, 0.035), (0.102, -0.01), (0.088, -0.055), (0.07, -0.072), (0.06, -0.066), (0.052, -0.05), (0, -0.05)], (0, 0.15, 0), DARK, sides=18)
	m.decal("lamp", (0, 0.099, 0), 0.105, "-y", "-z", colour=HOT, off=0.001)
	m.lathe([(0.1035, 0.006), (0.106, 0.0), (0.1035, -0.006)], (0, 0.146, 0), HOT_METAL, sides=18, open_=True)
	for x in (-1, 1):
		m.trim("light", (x * 0.161, 0.325, 0.12), (x * 0.151, 0.325, -0.15), 0.018, (x, 0, 0), HOT, 0.002)
		for z in (-1, 1):
			# An arm, a ring around the rotor, and what holds its motor.
			m.box((0.055, 0.035, 0.24), (x * 0.18, 0.335, z * 0.19), DARK, 0.01, turn=(0, x * z * 45, 0))
			m.box((0.028, 0.012, 0.18), (x * 0.18, 0.357, z * 0.19), RUST, 0.003, turn=(0, x * z * 45, 0))
			at = (x * 0.295, 0.34, z * 0.29)
			m.lathe([(0.15, -0.032), (0.168, -0.032), (0.176, 0.0), (0.168, 0.036), (0.15, 0.036)], at, GREY if x * z > 0 else DARK, sides=20, open_=True)
			for turn in (45, 105, 165):
				m.box((0.31, 0.012, 0.012), (at[0], 0.312, at[2]), DARK, 0, turn=(0, turn * x * z, 0))
			m.trim("light", (at[0] + x * 0.1765, 0.342, at[2] + 0.04 * x), (at[0] + x * 0.1765, 0.342, at[2] - 0.04 * x), 0.016, (x, 0, 0), HOT, 0.001)
			motor(m, (at[0], 0.3, at[2]), 0.03, 0.056)
			# A leg: a joint on the body, a strut that springs, and a foot.
			m.box((0.05, 0.05, 0.05), (x * 0.115, 0.285, z * 0.14), GREY, 0.01, turn=(0, 45, 0))
			m.tube([(x * 0.118, 0.285, z * 0.143), (x * 0.186, 0.19, z * 0.18), (x * 0.205, 0.083, z * 0.2)], [0.014, 0.0125, 0.01], DARK, 8)
			m.tube([(x * 0.14, 0.31, z * 0.16), (x * 0.196, 0.185, z * 0.19)], 0.006, STEEL, 6)
			m.cyl(0.018, 0.03, (x * 0.186, 0.19, z * 0.18), RUST, axis=(z, 0, -x), sides=10, bevel=0.003)
			m.prism([(-0.024, -0.016), (0, -0.03), (0.024, -0.016), (0.024, 0.016), (0, 0.03), (-0.024, 0.016)], 0.014, (x * 0.205, 0.075, z * 0.2), BLACK, 0.004, axis="y", turn=(0, 45 * x * z, 0))
	# What it calls with.
	m.cyl(0.005, 0.12, (0.06, 0.44, 0.2), BLACK, sides=6, r2=0.003)
	m.cyl(0.005, 0.09, (-0.06, 0.425, 0.2), BLACK, sides=6, r2=0.003)
	m.node("Rotors", (0, 0.362, 0))
	for x in (-1, 1):
		for z in (-1, 1):
			for turn in (15, 75, 135):
				blades(m, (x * 0.295, 0.362, z * 0.29), 0.29, 0.032, turn)
	return m


if __name__ != "props":
	began = time.time()
	for name in WHICH or PROPS:
		make, shade = PROPS[name]
		model = make()
		model.shade(**shade)
		print(name, *model.write(ROOT / f"world/props/{name}.glb"))
	print(f"{time.time() - began:.1f} s")
