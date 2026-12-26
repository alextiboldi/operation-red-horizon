"""Renders what stands on the horizon, look/skyline.webp: the city, the uplink's masts on a ridge, a steelworks, and the
citadel. Runs inside Blender, see docs/art.md.

Each is a strip that goes all the way around, from a bit below the horizon up to a slope of 0.42. North is at both ends.
world/sky.gdshader lights them, so there are no colours in here. Red: how much light falls on it. Green: windows and
signs. Blue: how near it is. Alpha: how much of the sky it hides.
"""
import math
import pathlib
import sys
import tempfile

import bpy
import numpy as np
import OpenImageIO

ROOT = pathlib.Path(globals().get("PROJECT", "."))
# What to build, from whoever calls this or from Blender's command line. Nothing means everything.
WHICH = globals().get("WHICH") or (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
WIDE, TALL, LOW, HIGH = 4096, 256, -0.03, 0.42
# Nearer than this isn't hazy at all, and beyond it can barely be seen.
NEAR_M, FAR_M = 900.0, 7500.0
UNDER = -260.0
# Instead of how many windows are lit.
ROCK = -1.0


class Place:
	"""Collects simple solids. A direction is an angle: north is 0, east a quarter turn."""

	def __init__(self, seed):
		self.r = np.random.default_rng(seed)
		self.points, self.faces, self.lit, self.glow = [], [], [], []

	def solid(self, points, faces, lit=0.0, glow=0.0):
		first = len(self.points)
		self.points += [tuple(p) for p in points]
		self.faces += [tuple(first + i for i in face) for face in faces]
		self.lit += [lit] * len(faces)
		self.glow += [glow] * len(faces)

	def block(self, way, away, low, size, turn=0.0, lit=0.0, glow=0.0, top=1.0, aside=0.0, front=0.0):
		"""A box that stands at a height. `aside` and `front` move it along its own sides."""
		s, c = math.sin(way + turn), math.cos(way + turn)
		x, y = math.sin(way) * away + c * aside - s * front, math.cos(way) * away - s * aside - c * front
		points = []
		for up, much in ((low, 1.0), (low + size[2], top)):
			for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
				u, v = a * size[0] / 2 * much, b * size[1] / 2 * much
				points.append((x + c * u + s * v, y - s * u + c * v, up))
		self.solid(points, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], lit, glow)

	def drum(self, way, away, profile, sides=20, lit=0.0, glow=0.0, aside=0.0):
		"""Something round: radius and height, from the bottom up."""
		x, y = math.sin(way) * away + math.cos(way) * aside, math.cos(way) * away - math.sin(way) * aside
		points = [(x + math.cos(math.tau * k / sides) * r, y + math.sin(math.tau * k / sides) * r, h) for r, h in profile for k in range(sides)]
		faces = [(i * sides + k, i * sides + (k + 1) % sides, (i + 1) * sides + (k + 1) % sides, (i + 1) * sides + k) for i in range(len(profile) - 1) for k in range(sides)]
		self.solid(points, faces + [tuple((len(profile) - 1) * sides + k for k in range(sides))], lit, glow)

	def beam(self, a, b, thick, glow=0.0):
		a, b = np.array(a, float), np.array(b, float)
		along = (b - a) / np.linalg.norm(b - a)
		one = np.cross(along, (0, 0, 1) if abs(along[2]) < 0.9 else (1, 0, 0))
		one /= np.linalg.norm(one)
		two = np.cross(along, one)
		points = [end + (one * u + two * v) * thick / 2 for end in (a, b) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
		self.solid(points, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)], 0.0, glow)

	def at(self, way, away, up, aside=0.0):
		return math.sin(way) * away + math.cos(way) * aside, math.cos(way) * away - math.sin(way) * aside, up


def waves(r, way, strongest=1.0, first=2, n=5):
	"""A smooth number from 0 to 1 that depends on the direction."""
	out, total = 0.0, 0.0
	for k in range(n):
		share = strongest / (k + 1)
		out += math.sin(way * (first + k * 2) + r[k]) * share
		total += share
	return 0.5 + 0.5 * out / total


def tower(p, way, away, wide, high, lit, turn=None):
	"""Tiers that get narrower, fins up the sides, and whatever ended up on the roof."""
	r = p.r
	turn = r.uniform(-0.6, 0.6) if turn is None else turn
	deep, low = wide * r.uniform(0.7, 1.2), UNDER
	tiers = int(r.integers(1, 5))
	tops = sorted(r.uniform(0.35, 0.95, tiers - 1)) + [1.0]
	for k, share in enumerate(tops):
		up = high * share
		p.block(way, away, low, (wide, deep, up - low), turn, lit * r.uniform(0.5, 1.4), top=r.uniform(0.82, 1.0) if k == tiers - 1 and r.random() < 0.4 else 1.0)
		if r.random() < 0.55:
			fins = int(r.integers(2, 6))
			for i in range(fins):
				p.block(way, away, low, (wide * 0.05, deep * 1.06, up - low + high * 0.02), turn, aside=wide * (i / (fins - 1) - 0.5) * 0.94)
		if r.random() < 0.3:
			p.block(way, away, up - high * 0.012, (wide * 1.07, deep * 1.07, high * 0.014), turn, glow=0.5 if r.random() < 0.35 else 0.0)
		low = up
		wide, deep = wide * r.uniform(0.55, 0.9), deep * r.uniform(0.55, 0.9)
	for k in range(int(r.integers(1, 4))):
		p.block(way, away, high, (wide * r.uniform(0.15, 0.4), deep * 0.3, high * r.uniform(0.015, 0.05)), turn, aside=wide * r.uniform(-0.35, 0.35))
	if r.random() < 0.5:
		tall, off = high * r.uniform(0.08, 0.3), wide * r.uniform(-0.3, 0.3)
		thick = max(away * 0.0009, 2.2)
		p.block(way, away, high, (thick, thick, tall), turn, aside=off)
		p.block(way, away, high + tall, (thick * 2.0, thick * 2.0, thick * 2.0), turn, glow=1.0, aside=off)


def sign(p, way, away, wide, high, up, aside=0.0):
	"""A picture as tall as a building."""
	for k in range(5):
		if p.r.random() < 0.8:
			p.block(way, away, up + high * k / 5.0, (wide * p.r.uniform(0.5, 1.0), 4.0, high / 5.0 * 0.8), glow=p.r.uniform(0.35, 1.0), aside=aside)


def half_sun(p, way, away, up, radius):
	"""Red Horizon's own sign: half a sun, cut into bars."""
	for k in range(6):
		low = k / 6.0
		half = math.sqrt(max(1.0 - (low + 0.05) ** 2, 0.0))
		p.block(way, away, up + radius * low, (radius * 2.0 * half, 6.0, radius / 6.0 * (0.45 + 0.09 * k)), glow=1.0)


def city():
	p = Place(11)
	r = p.r
	swing = r.uniform(0, math.tau, 5)
	for way in r.uniform(0, math.tau, 1500):
		dense = waves(swing, way)
		if r.random() < 0.25 + dense:
			away = r.uniform(4200, 7200)
			tower(p, way, away, r.uniform(60, 190), away * r.uniform(0.035, 0.075 + 0.1 * dense), r.uniform(0.08, 0.3))
	for way in r.uniform(0, math.tau, 330):
		dense = waves(swing, way)
		if r.random() < dense * 1.1:
			away = r.uniform(2100, 4000)
			tower(p, way, away, r.uniform(60, 170), away * r.uniform(0.05, 0.1 + 0.15 * dense), r.uniform(0.06, 0.26))
			if r.random() < 0.13:
				sign(p, way, away - 130, r.uniform(30, 60), away * 0.04, away * r.uniform(0.05, 0.1), r.uniform(-40, 40))
	# Where the people live who own all that: terraces as big as a mountain.
	for way, away, wide, high in ((0.32, 4300, 1500, 1330), (2.75, 4900, 1650, 1240), (4.6, 5200, 1500, 1500)):
		for k in range(17):
			t = k / 17.0
			p.block(way, away, UNDER if k == 0 else high * t, (wide * (1 - t * 0.86), wide * 0.8 * (1 - t * 0.86), high / 17 * 0.8 - (UNDER if k == 0 else 0)), 0.5, 0.13)
			p.block(way, away, high * (t + 0.8 / 17), (wide * (0.97 - t * 0.86), wide * 0.77 * (1 - t * 0.86), high / 17 * 0.2), 0.5, glow=0.16)
		for side in (-1, 1):
			p.block(way, away, high, (46, 60, high * 0.12), 0.5, 0.1, aside=side * 60)
	# Two towers that hold on to each other, a needle with rings, and a wall of flats.
	for side in (-1, 1):
		p.block(5.72, 2900, UNDER, (150, 170, 1105 - UNDER), 0.2, 0.22, top=0.72, aside=side * 175)
		p.block(5.72, 2900, UNDER, (12, 180, 1090 - UNDER), 0.2, glow=0.45, top=0.9, aside=side * 118)
	for up in (430, 700, 930):
		p.block(5.72, 2900, up, (330, 90, 34), 0.2, 0.7)
	p.drum(1.42, 3300, [(75, UNDER), (46, 500), (30, 900), (12, 1270), (5, 1480)], 14, 0.12)
	for up, wide in ((620, 190), (690, 150), (1010, 95)):
		p.drum(1.42, 3300, [(wide * 0.6, up - 26), (wide, up), (wide, up + 16), (wide * 0.6, up + 36)], 26, 0.5)
	p.drum(1.42, 3300, [(9, 1478), (9, 1492)], 8, glow=1.0)
	for k in range(9):
		p.block(3.7 + k * 0.045, 2300, UNDER, (108, 70, 330 + 26 * (k % 3) - UNDER), 0.0, 0.42)
	for k in range(3):
		a, b = p.at(5.05, 2500, 0, k * 120), p.at(5.05, 2500, 560 + k * 60, k * 120)
		p.beam(a, b, 16)
		p.beam((b[0] - 130, b[1], b[2] - 6), (b[0] + 260, b[1] + 60, b[2] - 6), 12)
	return p


def ridge(p, near, far, low, high, seed, sharp):
	"""Mountains all the way around."""
	r = np.random.default_rng(seed)
	ways, rows = 3000, 56
	a, t = np.meshgrid(np.linspace(0, math.tau, ways, endpoint=False), np.linspace(0, 1, rows), indexing="ij")
	up, much = np.zeros_like(a), 1.0
	for octave in range(9):
		n = 5 * 2 ** octave
		around = r.random((n, max(n // 3, 2) + 2))
		u, v = a / math.tau * n, t * (around.shape[1] - 1.001)
		i, j = u.astype(int), v.astype(int)
		fu, fv = u - i, v - j
		fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
		value = (around[i % n, j] * (1 - fu) + around[(i + 1) % n, j] * fu) * (1 - fv) + (around[i % n, j + 1] * (1 - fu) + around[(i + 1) % n, j + 1] * fu) * fv
		up += (1.0 - abs(value * 2.0 - 1.0)) ** sharp * much
		much *= 0.54
	up = up / up.max()
	envelope = np.sin(np.pi * np.clip(t * 1.15, 0, 1)) ** 0.8
	z = UNDER * (1 - envelope) + (low + (high - low) * up ** 1.6) * envelope
	away = near + (far - near) * t
	points = np.stack([np.sin(a) * away, np.cos(a) * away, z], axis=-1).reshape(-1, 3)
	faces = [(i * rows + j, ((i + 1) % ways) * rows + j, ((i + 1) % ways) * rows + j + 1, i * rows + j + 1) for i in range(ways) for j in range(rows - 1)]
	p.solid(points, faces, ROCK)


def uplink():
	p = Place(12)
	r = p.r
	ridge(p, 1700, 3000, 60, 760, 3, 1.5)
	ridge(p, 3300, 5200, 250, 1750, 4, 1.7)
	ridge(p, 5300, 7600, 500, 2700, 5, 1.6)
	# Masts with dishes.
	for way, away, high in ((0.5, 2600, 980), (0.62, 2750, 790), (1.9, 3100, 1010), (3.6, 2900, 900), (3.75, 2800, 660), (5.3, 3000, 1080)):
		p.drum(way, away, [(34, 0), (17, high * 0.6), (7, high)], 10)
		for k in range(4):
			up = high * (0.62 + 0.09 * k)
			p.drum(way, away, [(20, up - 9), (58 - k * 8, up), (58 - k * 8, up + 5), (12, up + 15)], 22, 0.4)
			p.drum(way, away, [(60 - k * 8, up + 1), (60 - k * 8, up + 4)], 22, glow=0.55)
		p.drum(way, away, [(6, high), (6, high + 12)], 8, glow=1.0)
	# The cable that leaves for orbit.
	foot = p.at(5.95, 3600, 300)
	for side in (-9, 9):
		p.beam((foot[0] + side, foot[1], foot[2]), (foot[0] + side + 40, foot[1] + 60, 2200), 5.5)
	for k in range(19):
		t = k / 19
		p.block(5.95, 3600, 330 + 1500 * t, (34, 20, 8), glow=0.9)
	p.drum(5.95, 3600, [(230, 100), (190, 480), (120, 560), (60, 640), (36, 800)], 28, 0.35)
	p.drum(5.95, 3600, [(238, 330), (238, 342)], 28, glow=0.6)
	# Whoever keeps it running lives at its feet.
	for way in np.concatenate([r.normal(5.95, 0.12, 70), r.normal(0.56, 0.08, 26), r.normal(3.68, 0.07, 22)]):
		away = r.uniform(1900, 2700)
		p.block(way, away, 0, (r.uniform(30, 80), 40, away * r.uniform(0.05, 0.16)), r.uniform(-0.5, 0.5), 0.4)
	return p


def steelworks():
	p = Place(13)
	r = p.r
	swing = r.uniform(0, math.tau, 5)
	for way in r.uniform(0, math.tau, 520):
		dense = waves(swing, way)
		away = r.uniform(2200, 6800)
		if r.random() < 0.3 + dense * 0.8:
			high = away * r.uniform(0.02, 0.05 + 0.05 * dense)
			p.block(way, away, UNDER, (r.uniform(90, 420), r.uniform(60, 160), high - UNDER), r.uniform(-0.5, 0.5), r.uniform(0.03, 0.2))
			if r.random() < 0.4:
				for k in range(int(r.integers(3, 8))):
					p.block(way, away, high, (24, 90, 20), aside=(k - 3) * 40, top=0.35)
	chimneys = []
	for way in r.uniform(0, math.tau, 175):
		dense = waves(swing, way)
		if r.random() < 0.2 + dense:
			away = r.uniform(1900, 6200)
			high = away * r.uniform(0.07, 0.13 + 0.17 * dense)
			thick = max(high * r.uniform(0.022, 0.034), 7)
			for k in range(int(r.integers(1, 5))):
				off, up = k * thick * 5, high * (1.0 - 0.07 * k)
				p.drum(way, away, [(thick * 1.35, UNDER), (thick, up * 0.6), (thick * 0.82, up)], 14, aside=off)
				p.drum(way, away, [(thick * 0.95, up * 0.93), (thick * 0.95, up * 0.945)], 14, glow=0.75, aside=off)
				if r.random() < 0.5:
					chimneys.append((way + off / away, up / away, thick / away, r.random()))
	# Flares, cooling towers and furnaces.
	for way in (0.2, 0.95, 2.3, 3.3, 4.05, 5.6):
		away, high = 2600, r.uniform(430, 760)
		p.drum(way, away, [(9, UNDER), (6, high)], 10)
		p.drum(way, away, [(9, high), (24, high + 26), (19, high + 66), (3, high + 125)], 12, glow=1.0)
	for way, away in ((0.62, 3600), (0.74, 3700), (0.86, 3650), (2.95, 3300), (3.09, 3350), (5.1, 4200), (5.21, 4300)):
		p.drum(way, away, [(215, UNDER), (205, 0), (152, 330), (140, 480), (160, 600), (166, 640)], 34)
		chimneys.append((way, 640 / away, 150 / away, r.random()))
	for way, away in ((0.05, 2300), (1.75, 2500), (4.45, 2400), (6.05, 2350)):
		p.drum(way, away, [(120, UNDER), (120, 260), (70, 350), (52, 560), (80, 600), (30, 690)], 20, 0.12)
		p.drum(way, away, [(123, 190), (123, 214)], 20, glow=0.7)
		for side in (-1, 1):
			for k in range(3):
				p.drum(way, away, [(46, UNDER), (46, 360), (30, 420), (6, 440)], 16, aside=side * (210 + k * 105))
			a, b = p.at(way, away, 420, side * 210), p.at(way, away, 640, side * 30)
			p.beam(a, b, 40)
			p.beam(p.at(way, away, 0, side * 640), p.at(way, away, 590, side * 60), 30)
			for t in np.linspace(0.1, 0.9, 5):
				p.block(way, away, UNDER, (12, 12, 590 * t - UNDER), aside=side * (640 - 580 * t))
	p.smoke = chimneys
	return p


def citadel():
	p = Place(14)
	r = p.r
	swing = r.uniform(0, math.tau, 5)
	for way in r.uniform(0, math.tau, 620):
		dense = waves(swing, way)
		if r.random() < 0.2 + dense:
			away = r.uniform(2800, 7000)
			high = away * r.uniform(0.03, 0.07 + 0.12 * dense)
			wide = r.uniform(110, 330)
			p.block(way, away, UNDER, (wide, wide * r.uniform(0.6, 1.0), high - UNDER), r.uniform(-0.25, 0.25), r.uniform(0.02, 0.16), top=r.uniform(0.72, 1.0))
			if r.random() < 0.35:
				p.block(way, away, high * 0.2, (wide * 0.035, wide * 1.1, high * 0.66), glow=0.8)
			if r.random() < 0.3:
				p.block(way, away, high, (wide * 0.25, wide * 0.3, high * 0.12), 0.0, 0.0)
	# A wall around all of it.
	for k in range(200):
		way = math.tau * k / 200
		p.block(way, 2500, UNDER, (84, 60, (185 if k % 5 else 250) - UNDER), 0.0, 0.02, top=0.86)
		if k % 5 == 0:
			p.block(way, 2468, 205, (16, 8, 12), glow=1.0)
	# The spire, with the sun that never rises any further.
	for way, away, big in ((0.06, 3900, 1.0), (3.3, 5600, 0.95)):
		for wide, low, up in ((980, UNDER, 260), (760, 260, 430), (520, 430, 620), (330, 620, 1010), (210, 1010, 1330), (110, 1330, 1540)):
			p.block(way, away, low * big, (wide * big, wide * 0.8 * big, (up - low) * big), 0.0, 0.07, top=0.88)
			p.block(way, away - wide * 0.42 * big, low * big, (13, 10, (up - low) * big), glow=1.0)
			for side in (-1, 1):
				p.block(way, away, low * big, (wide * 0.08 * big, wide * 0.86 * big, (up - low) * 1.1 * big), aside=side * wide * 0.43 * big, top=0.8)
		half_sun(p, way, away - 330 * big, 720 * big, 150 * big)
	for way in (0.62, 1.35, 2.1, 2.62, 4.2, 4.95, 5.62):
		away = r.uniform(2900, 4200)
		high = away * r.uniform(0.2, 0.31)
		for side in (-1, 1):
			p.block(way, away, UNDER, (100, 130, high - UNDER), 0.0, 0.05, top=0.8, aside=side * 68)
		p.block(way, away, UNDER, (26, 90, high * 0.94 - UNDER), glow=0.55)
	return p


PLACES = {"city": city, "uplink": uplink, "steelworks": steelworks, "citadel": citadel}


def materials():
	"""One material. Windows are cells on the walls, some of them lit, in clusters."""
	made = bpy.data.materials.new("skyline")
	made.use_nodes = True
	n, link = made.node_tree.nodes, made.node_tree.links.new
	n.clear()

	def maths(what, *values):
		one = n.new("ShaderNodeMath")
		one.operation = what
		for i, v in enumerate(values):
			if isinstance(v, (int, float)):
				one.inputs[i].default_value = v
			else:
				link(v, one.inputs[i])
		return one.outputs[0]

	def attribute(name):
		one = n.new("ShaderNodeAttribute")
		one.attribute_name = name
		return one.outputs["Fac"]

	def noise(vector, scale):
		one = n.new("ShaderNodeTexNoise")
		one.inputs["Scale"].default_value = scale
		link(vector, one.inputs["Vector"])
		return one.outputs[0]

	where = n.new("ShaderNodeNewGeometry")
	at, facing = n.new("ShaderNodeSeparateXYZ"), n.new("ShaderNodeSeparateXYZ")
	link(where.outputs["Position"], at.inputs[0])
	link(where.outputs["True Normal"], facing.inputs[0])
	along = maths("SUBTRACT", maths("MULTIPLY", at.outputs[1], facing.outputs[0]), maths("MULTIPLY", at.outputs[0], facing.outputs[1]))
	u, v = maths("DIVIDE", along, 13.0), maths("DIVIDE", at.outputs[2], 11.0)
	cell = n.new("ShaderNodeCombineXYZ")
	link(maths("FLOOR", u), cell.inputs[0])
	link(maths("FLOOR", v), cell.inputs[1])
	link(maths("ROUND", maths("MULTIPLY", facing.outputs[0], 9.0)), cell.inputs[2])
	chance = n.new("ShaderNodeTexWhiteNoise")
	link(cell.outputs[0], chance.inputs["Vector"])
	pane = maths("MULTIPLY", maths("LESS_THAN", maths("ABSOLUTE", maths("SUBTRACT", maths("FRACT", u), 0.5)), 0.34), maths("LESS_THAN", maths("ABSOLUTE", maths("SUBTRACT", maths("FRACT", v), 0.5)), 0.26))
	clusters = maths("POWER", maths("MULTIPLY", noise(where.outputs["Position"], 0.012), 1.75), 3.0)
	lit = maths("LESS_THAN", chance.outputs["Value"], maths("MULTIPLY", attribute("lit"), clusters))
	upright = maths("LESS_THAN", maths("ABSOLUTE", facing.outputs[2]), 0.45)
	shine = maths("ADD", maths("MULTIPLY", maths("MULTIPLY", lit, pane), maths("MULTIPLY", upright, 1.7)), attribute("glow"))
	seen = n.new("ShaderNodeLightPath")
	light = n.new("ShaderNodeEmission")
	link(maths("MULTIPLY", shine, seen.outputs["Is Camera Ray"]), light.inputs["Strength"])
	wall = n.new("ShaderNodeBsdfDiffuse")
	# Storeys and panels, so that big walls aren't blank.
	storeys = maths("MULTIPLY", maths("LESS_THAN", maths("FRACT", maths("DIVIDE", at.outputs[2], 44.0)), 0.16), 0.17)
	tone = maths("SUBTRACT", maths("ADD", 0.5, maths("MULTIPLY", noise(where.outputs["Position"], 0.02), 0.45)), maths("MULTIPLY", maths("MULTIPLY", storeys, upright), maths("GREATER_THAN", attribute("lit"), -0.5)))
	grey = n.new("ShaderNodeCombineColor")
	for i in range(3):
		link(tone, grey.inputs[i])
	link(grey.outputs[0], wall.inputs["Color"])
	both, out = n.new("ShaderNodeAddShader"), n.new("ShaderNodeOutputMaterial")
	link(wall.outputs[0], both.inputs[0])
	link(light.outputs[0], both.inputs[1])
	link(both.outputs[0], out.inputs[0])
	return made


def render(name):
	"""What the camera sees all around: how much light falls on it, its own light, how far it is, how much it covers."""
	place = PLACES[name]()
	mesh = bpy.data.meshes.new("skyline")
	mesh.from_pydata(place.points, [], place.faces)
	for what in ("lit", "glow"):
		mesh.attributes.new(what, "FLOAT", "FACE").data.foreach_set("value", np.array(getattr(place, what), dtype=np.float32))
	mesh.materials.append(materials())
	scene = bpy.data.scenes.new("skyline")
	thing = bpy.data.objects.new("skyline", mesh)
	eye = bpy.data.objects.new("skyline_eye", bpy.data.cameras.new("skyline_eye"))
	sun = bpy.data.objects.new("skyline_sun", bpy.data.lights.new("skyline_sun", "SUN"))
	world = bpy.data.worlds.new("skyline")
	for one in (thing, eye, sun):
		scene.collection.objects.link(one)
	scene.camera, scene.world = eye, world
	eye.location, eye.rotation_euler = (0, 0, 8), (math.pi / 2, 0, math.pi)
	lens = eye.data
	lens.type, lens.panorama_type, lens.clip_end = "PANO", "CENTRAL_CYLINDRICAL", 20000
	lens.central_cylindrical_range_u_min, lens.central_cylindrical_range_u_max = -math.pi, math.pi
	lens.central_cylindrical_range_v_min, lens.central_cylindrical_range_v_max, lens.central_cylindrical_radius = LOW, HIGH, 1.0
	sun.data.energy, sun.data.angle, sun.rotation_euler = 1.6, 0.3, (0.75, 0.0, 0.6)
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.75
	world.mist_settings.start, world.mist_settings.depth, world.mist_settings.falloff = NEAR_M, FAR_M - NEAR_M, "LINEAR"
	layer = scene.view_layers[0]
	layer.use_pass_diffuse_direct = layer.use_pass_diffuse_indirect = layer.use_pass_diffuse_color = layer.use_pass_emit = layer.use_pass_mist = True
	how = scene.render
	how.engine, how.film_transparent = "CYCLES", True
	how.resolution_x, how.resolution_y, how.resolution_percentage = WIDE, TALL, 100
	scene.cycles.device, scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.max_bounces = "CPU", 72, False, 2
	settings = how.image_settings
	if hasattr(settings, "media_type"):
		settings.media_type = "MULTI_LAYER_IMAGE"
	settings.file_format, settings.color_depth = "OPEN_EXR_MULTILAYER", "16"
	how.filepath = str(pathlib.Path(tempfile.gettempdir()) / f"skyline_{name}.exr")
	bpy.ops.render.render(write_still=True, scene=scene.name)
	seen = {}
	file, part = OpenImageIO.ImageInput.open(how.filepath), 0
	while file.seek_subimage(part, 0):
		pixels = np.asarray(file.read_image(part, 0, 0, file.spec().nchannels, OpenImageIO.FLOAT))
		seen |= {channel.split(".", 1)[-1]: pixels[..., i] for i, channel in enumerate(file.spec().channelnames)}
		part += 1
	file.close()
	pathlib.Path(how.filepath).unlink()
	bpy.data.scenes.remove(scene)
	for kind, one in ((bpy.data.meshes, mesh), (bpy.data.cameras, lens), (bpy.data.lights, sun.data), (bpy.data.worlds, world)):
		kind.remove(one)
	for one in [m for m in bpy.data.materials if m.name.startswith("skyline")]:
		bpy.data.materials.remove(one)
	get = lambda pass_: next(v for k, v in seen.items() if k.split(".")[-2:] == pass_.split("."))
	cover = np.clip(get("Combined.A"), 0, 1)
	whole = np.maximum(cover, 0.02)
	light = (get("Diffuse Direct.R") + get("Diffuse Indirect.R")) * get("Diffuse Color.R")
	mist = [v for k, v in seen.items() if "Mist" in k][0]
	near = np.clip(1.0 - (mist - (1.0 - cover)) / whole, 0, 1)
	strip = np.dstack([np.clip(light * 1.15, 0, 1), np.clip([v for k, v in seen.items() if "Emi" in k][0] / whole, 0, 1), np.where(cover > 0.02, near, 0.0), cover])
	strip[..., 0] = np.clip(light / whole, 0, 1)
	if hasattr(place, "smoke"):
		smoke(strip, place.smoke)
	# What can't be seen still gets the colour of what's under it, for the sake of the edges.
	for y in range(TALL - 2, -1, -1):
		hidden = strip[y, :, 3] < 0.05
		strip[y, hidden, 0], strip[y, hidden, 2] = strip[y + 1, hidden, 0], strip[y + 1, hidden, 2]
	return strip


def smoke(strip, chimneys):
	"""Plumes, all of them blown the same way."""
	r = np.random.default_rng(5)
	for way, slope, thick, seed in chimneys:
		wide = max(thick / math.tau * WIDE, 2.0)
		x0, y0 = way / math.tau * WIDE, (HIGH - slope) / (HIGH - LOW) * TALL
		for k in range(64):
			t = k / 64.0
			size = min(wide * (1.0 + 7.0 * t) + 2.0, wide + 26.0 * t + 2.0)
			x = x0 + 250 * t ** 1.4 * (0.6 + seed * 0.7) + r.normal(0, size * 0.32)
			y = y0 - 74 * t ** 0.62 * (0.5 + seed * 0.6) + r.normal(0, size * 0.26)
			reach = int(size * 1.6) + 1
			ys, xs = np.arange(int(y) - reach, int(y) + reach + 1), np.arange(int(x) - reach, int(x) + reach + 1)
			ok = (ys >= 0) & (ys < TALL)
			gx, gy = np.meshgrid((xs - x) / size, (ys[ok] - y) / size)
			puff = np.exp(-(gx ** 2 + gy ** 2) * 1.8) * 0.3 * (1.0 - t) ** 0.8
			spot = np.ix_(ys[ok], xs % WIDE)
			there = strip[spot]
			over = puff + there[..., 3] * (1 - puff)
			tone = 0.5 - gy * 0.28 + 0.12 * r.random()
			for channel, value in ((0, tone), (2, 0.45)):
				there[..., channel] = np.where(over > 0.001, (value * puff + there[..., channel] * there[..., 3] * (1 - puff)) / np.maximum(over, 0.001), value)
			there[..., 1] *= 1 - puff * 0.6
			there[..., 3] = over
			strip[spot] = there


keep = pathlib.Path(tempfile.gettempdir())
for name in WHICH or PLACES:
	np.save(keep / f"skyline_{name}.npy", render(name).astype(np.float32))
	print("rendered", name)
if all((keep / f"skyline_{name}.npy").exists() for name in PLACES):
	out = np.vstack([np.load(keep / f"skyline_{name}.npy") for name in PLACES])
	# WebP forgets the colour of whatever can't be seen at all.
	out[..., 3] = np.maximum(out[..., 3], 1.01 / 255)
	picture = bpy.data.images.new("skyline", WIDE, TALL * len(PLACES), alpha=True)
	picture.alpha_mode, picture.colorspace_settings.name = "CHANNEL_PACKED", "Non-Color"
	picture.pixels.foreach_set(out[::-1].ravel().astype(np.float32))
	picture.filepath_raw, picture.file_format = str(ROOT / "look/skyline.webp"), "WEBP"
	picture.save(quality=100)
	bpy.data.images.remove(picture)
	print("wrote look/skyline.webp")
