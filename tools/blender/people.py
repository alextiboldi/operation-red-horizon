"""Builds everybody's body and gear: characters/swat.glb, which is the squad, and characters/looks/. Runs inside Blender,
see docs/art.md.

They all hang on the skeleton in characters/swat.glb, in the pose it was bound in: arms out, facing +Z, left at +X. The
suit bends with the joints, and every plate follows a single bone, so the animations and the hit boxes stay as they are.
"""
import importlib
import math
import pathlib
import sys
import time

import numpy as np
from mathutils import Vector

ROOT = pathlib.Path(globals().get("PROJECT", "."))
# What to build, from whoever calls this or from Blender's command line. Nothing means everything.
WHICH = globals().get("WHICH") or (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
sys.path[:0] = [str(ROOT / "tools/blender"), str(ROOT / "tools")]
import glb
import kit
import prepare_character

importlib.reload(kit)
from kit import Model

CYAN, HOT, AMBER = (0.5, 0.95, 1.0), (1.0, 0.12, 0.04), (1.0, 0.5, 0.1)
BLACK, STEEL, GLASS = ("plate", 0.15, 0.15, 0.16), ("steel", 0.5, 0.5, 0.52), ("steel", 0.12, 0.15, 0.17)
SIDES = (-1, 1)


class Skeleton:
	"""Everything about characters/swat.glb but its mesh."""

	def __init__(self):
		self.game = glb.Model((ROOT / "characters/swat.glb").read_bytes())
		self.skin = self.game.data["skins"][0]
		armature, _ = prepare_character.bound_pose(self.game, self.skin)
		self.back = np.linalg.inv(np.array(armature, dtype=float))
		self.slots = {self.game.nodes[j]["name"]: i for i, j in enumerate(self.skin["joints"])}

	def local(self, rows, w=1.0):
		out = rows @ self.back[:3, :3].T + self.back[:3, 3] * w
		return out if w else out / np.linalg.norm(out, axis=1, keepdims=True)

	def document(self, store):
		data = self.game.data
		binds = store(np.array(self.game.read(self.skin["inverseBindMatrices"]), dtype="<f4").reshape(-1, 16), "MAT4", 5126)
		return {key: data[key] for key in ("scene", "scenes", "nodes")} | {"skins": [{"joints": self.skin["joints"], "inverseBindMatrices": binds}]}


# Which bones a point of the suit follows. Between two joints it follows both.

def steps(v, marks):
	if v <= marks[0][0]:
		return {marks[0][1]: 1.0}
	for (a, one), (b, two) in zip(marks, marks[1:]):
		if v <= b:
			t = (v - a) / (b - a)
			t = t * t * (3 - 2 * t)
			return {one: 1.0 - t, two: t} if one != two else {one: 1.0}
	return {marks[-1][1]: 1.0}


def left_or_right(p):
	return ".L" if p[0] >= 0 else ".R"


def trunk(p):
	share = steps(p[1], [(0.95, "Body"), (1.06, "Abdomen"), (1.2, "Torso"), (1.33, "Chest"), (1.49, "Chest"), (1.535, "Neck"), (1.6, "Head")])
	out = min(max((abs(p[0]) - 0.085) / 0.09, 0.0), 1.0) * min(max((p[1] - 1.3) / 0.08, 0.0), 1.0) * 0.6
	return {k: v * (1.0 - out) for k, v in share.items()} | {"Shoulder" + left_or_right(p): out}


def arm(p):
	share = steps(abs(p[0]), [(0.09, "Chest"), (0.14, "Shoulder"), (0.195, "UpperArm"), (0.3, "UpperArm"), (0.365, "LowerArm"), (0.545, "LowerArm"), (0.592, "Wrist")])
	return {k if k == "Chest" else k + left_or_right(p): v for k, v in share.items()}


def leg(p):
	share = steps(-p[1], [(-1.0, "Body"), (-0.9, "UpperLeg"), (-0.59, "UpperLeg"), (-0.48, "LowerLeg"), (-0.11, "LowerLeg"), (-0.05, "Foot")])
	return {k if k == "Body" else k + left_or_right(p): v for k, v in share.items()}


def skirt(p):
	"""A coat below the belt goes along with the leg on its side."""
	low = min(max((0.99 - p[1]) / 0.24, 0.0), 1.0) * 0.85
	left = min(max((p[0] + 0.09) / 0.18, 0.0), 1.0)
	return {"Body": 1.0 - low, "UpperLeg.L": low * left, "UpperLeg.R": low * (1.0 - left)}


def curve_of(a, power):
	s, c = math.sin(a), math.cos(a)
	return math.copysign(abs(s) ** (2.0 / power), s), math.copysign(abs(c) ** (2.0 / power), c)


def ring(y, wide, front, back, z=0.055, n=20, power=2.4, x=0.0):
	"""A level cut through a body or a leg. It starts in front."""
	out = []
	for k in range(n):
		s, c = curve_of(math.tau * k / n, power)
		out.append((x + wide * s, y, z + (front if c > 0 else back) * c))
	return out


def cuff(x, tall, deep, z, y=1.432, n=14, power=2.2):
	"""A cut across an arm."""
	return [(x, y + tall * curve_of(math.tau * k / n, power)[1], z + deep * curve_of(math.tau * k / n, power)[0]) for k in range(n)]


def around(m, rows, first, last, columns, paint, thick=0.01, across="leg"):
	"""A curved plate. For a leg or the trunk a row is (y, x, z, how far it is in x, in z), and degrees count from the
	front to the outside. For an arm it's (x, y, z, how far up, how far to the front), and they count from the top."""
	grid = []
	for one, two, three, a, b in rows:
		line = []
		for k in range(columns + 1):
			turn = math.radians(first + (last - first) * k / columns)
			s, c = math.sin(turn), math.cos(turn)
			line.append((two + s * a, one, three + c * b) if across == "leg" else (one, two + c * a, three + s * b))
		grid.append(line)
	m.sheet(grid, paint, thick)


def glow(m, points, width, normal, colour):
	"""A strip of light along some points, on whatever faces that way there."""
	for a, b in zip(points, points[1:]):
		way = normal((Vector(a) + Vector(b)) / 2) if callable(normal) else normal
		m.trim("light", a, b, width, way, colour, 0.0008)


# What everybody has.

def suit(m, paint, bulk=1.0, shoes=BLACK, glove=BLACK, sole=("grip", 0.13, 0.13, 0.13)):
	b = bulk
	with m.on(trunk):
		m.loft([ring(0.85, 0.075, 0.05, 0.055), ring(0.885, 0.14 * b, 0.085 * b, 0.095 * b), ring(0.95, 0.158 * b, 0.095 * b, 0.108 * b), ring(1.03, 0.146 * b, 0.092 * b, 0.09 * b),
			ring(1.12, 0.138 * b, 0.092 * b, 0.082 * b), ring(1.22, 0.15 * b, 0.102 * b, 0.09 * b), ring(1.32, 0.163 * b, 0.11 * b, 0.1 * b), ring(1.4, 0.166 * b, 0.1 * b, 0.102 * b),
			ring(1.455, 0.14, 0.078, 0.09), ring(1.495, 0.086, 0.064, 0.072), ring(1.54, 0.062, 0.056, 0.06), ring(1.61, 0.056, 0.05, 0.055)], paint)
	with m.mirrored(), m.on(arm):
		m.loft([cuff(0.095, 0.07 * b, 0.075, 0.06), cuff(0.15, 0.078 * b, 0.078, 0.06), cuff(0.205, 0.066 * b, 0.066, 0.059), cuff(0.27, 0.057 * b, 0.058, 0.058), cuff(0.315, 0.05 * b, 0.051, 0.056), cuff(0.345, 0.05 * b, 0.051, 0.057),
			cuff(0.4, 0.052 * b, 0.052, 0.063), cuff(0.47, 0.046 * b, 0.046, 0.073), cuff(0.545, 0.035, 0.039, 0.083), cuff(0.59, 0.029, 0.036, 0.087)], paint)
		# A joint with ribs. Cloth would look smeared here, because raising an arm stretches it to twice its length.
		ribs = [0.0765, 0.081, 0.083, 0.081] * 6
		m.loft([cuff(0.09 + 0.0045 * k, r * b, r + 0.001, 0.06) for k, r in enumerate(ribs)], ("grip", 0.15, 0.15, 0.155), soft=120, caps=(False, False))
	with m.mirrored(), m.on(leg):
		r = lambda y, wide, z, x=0.121: ring(y, wide * b, wide * b * 1.04, wide * b, z, 14, 2.15, x)
		m.loft([r(0.96, 0.078, 0.052, 0.098), r(0.9, 0.096, 0.052, 0.108), r(0.82, 0.094, 0.056, 0.116), r(0.72, 0.084, 0.066), r(0.62, 0.073, 0.078), r(0.56, 0.066, 0.085), r(0.51, 0.064, 0.086), r(0.45, 0.068, 0.08), r(0.38, 0.067, 0.074),
			r(0.28, 0.056, 0.069), r(0.17, 0.049, 0.064), r(0.09, 0.048, 0.062)], paint)
		boot(m, shoes, sole)
	with m.mirrored():
		hand(m, glove)


def boot(m, paint, sole):
	section = lambda z, wide, low, top: [(0.128 + wide * s, (low + top) / 2 + (top - low) / 2 * c, z) for s, c in (curve_of(math.tau * k / 12, 3.0) for k in range(12))]
	m.loft([section(-0.034, 0.03, 0.025, 0.075), section(-0.02, 0.042, 0.02, 0.11), section(0.05, 0.05, 0.02, 0.125), section(0.11, 0.05, 0.02, 0.105), section(0.17, 0.053, 0.02, 0.082), section(0.23, 0.05, 0.022, 0.068), section(0.268, 0.034, 0.026, 0.05)], paint, soft=50)
	with m.on("Foot.L"):
		outline = [(0.128 + x, z) for x, z in ((-0.036, -0.04), (0.036, -0.04), (0.046, 0.0), (0.05, 0.1), (0.06, 0.18), (0.052, 0.245), (0.026, 0.282), (-0.02, 0.282), (-0.048, 0.245), (-0.054, 0.18), (-0.046, 0.1), (-0.044, 0.0))]
		m.prism(outline, 0.032, (0, 0.015, 0), sole, 0.007, axis="y")
		m.box((0.082, 0.03, 0.06), (0.128, 0.062, 0.218), paint, 0.014, turn=(18, 0, 0))
	m.loft([ring(0.3, 0.063, 0.066, 0.064, 0.069, 12, 2.3, 0.121), ring(0.285, 0.069, 0.071, 0.069, 0.069, 12, 2.3, 0.121), ring(0.17, 0.059, 0.063, 0.06, 0.064, 12, 2.3, 0.122), ring(0.1, 0.057, 0.064, 0.064, 0.056, 12, 2.4, 0.124), ring(0.05, 0.054, 0.07, 0.074, 0.05, 12, 2.6, 0.127)], paint, soft=50)
	with m.on("LowerLeg.L"):
		for y in (0.24, 0.165):
			m.loft([ring(y + 0.013, 0.07 - (0.24 - y) * 0.1, 0.072 - (0.24 - y) * 0.1, 0.07, 0.067, 12, 2.4, 0.122), ring(y - 0.013, 0.07 - (0.24 - y) * 0.1, 0.072 - (0.24 - y) * 0.1, 0.07, 0.067, 12, 2.4, 0.122)], ("web", 0.24, 0.24, 0.23))


def hand(m, paint):
	section = lambda x, tall, deep, z: [(x, 1.432 + tall * curve_of(math.tau * k / 10, 3.2)[1], z + deep * curve_of(math.tau * k / 10, 3.2)[0]) for k in range(10)]
	with m.on(lambda p: {k + left_or_right(p): v for k, v in steps(abs(p[0]), [(0.575, "Wrist"), (0.62, "Middle1")]).items()}):
		m.loft([section(0.55, 0.036, 0.041, 0.084), section(0.578, 0.032, 0.038, 0.086), section(0.61, 0.027, 0.041, 0.088), section(0.665, 0.0225, 0.048, 0.082), section(0.715, 0.019, 0.045, 0.078), section(0.728, 0.013, 0.038, 0.077)], paint, soft=50)
	tips = {"Index": ((0.717, 1.432, 0.116), (0.749, 1.437, 0.119), (0.778, 1.441, 0.12), (0.812, 1.445, 0.122)), "Middle": ((0.719, 1.439, 0.089), (0.76, 1.444, 0.088), (0.8, 1.448, 0.089), (0.836, 1.452, 0.09)),
		"Ring": ((0.716, 1.437, 0.061), (0.749, 1.44, 0.056), (0.782, 1.444, 0.052), (0.817, 1.448, 0.048)), "Pinky": ((0.705, 1.436, 0.039), (0.731, 1.44, 0.032), (0.757, 1.443, 0.024), (0.784, 1.446, 0.016))}
	for name, points in tips.items():
		marks = [(points[0][0] - 0.006, name + "1"), (points[0][0] + 0.008, name + "2"), (points[1][0] - 0.006, name + "2"), (points[1][0] + 0.006, name + "3"), (points[2][0] - 0.006, name + "3"), (points[2][0] + 0.006, name + "4")]
		with m.on(lambda p, marks=marks: {k + left_or_right(p): v for k, v in steps(abs(p[0]), marks).items()}):
			first = Vector(points[0]) - Vector((0.024, 0.003, 0))
			slim = 0.86 if name == "Pinky" else 1.0
			path = [first, Vector(points[0]), Vector(points[1]), Vector(points[2]), Vector(points[3]) - Vector((0.008, 0, 0)), Vector(points[3])]
			m.tube(path, [v * slim for v in (0.013, 0.0132, 0.0122, 0.0112, 0.0096, 0.0045)], paint, 7)
	thumb = [(0.612, 1.428, 0.112), (0.648, 1.411, 0.144), (0.672, 1.404, 0.164), (0.7, 1.4, 0.184), (0.708, 1.4, 0.19)]
	with m.on(lambda p: {k + left_or_right(p): v for k, v in steps(p[2], [(0.105, "Wrist"), (0.125, "Thumb1"), (0.138, "Thumb1"), (0.15, "Thumb2"), (0.16, "Thumb2"), (0.17, "Thumb3")]).items()}):
		m.tube(thumb, [0.017, 0.0148, 0.0128, 0.0106, 0.005], paint, 7)
	with m.on("Middle1.L"):
		m.box((0.05, 0.012, 0.076), (0.688, 1.4535, 0.08), STEEL if paint is BLACK else BLACK, 0.004, turn=(0, 0, -6))


def limbs(m, plate, dark, bulk=1.0, light=None):
	"""Plates on arms and legs."""
	b = bulk
	with m.mirrored():
		with m.on("UpperArm.L"):
			# Their upper rims close around the arm, or you'd look into them when it hangs down.
			around(m, [(0.126, 1.433, 0.06, 0.07 * b, 0.068 * b), (0.142, 1.436, 0.06, 0.09 * b, 0.088 * b), (0.175, 1.44, 0.059, 0.089 * b, 0.087 * b), (0.235, 1.436, 0.058, 0.077 * b, 0.077 * b), (0.268, 1.434, 0.058, 0.066 * b, 0.068 * b)], -104, 104, 8, dark, 0.008, "arm")
			around(m, [(0.137, 1.434, 0.06, 0.086 * b, 0.082 * b), (0.15, 1.436, 0.06, 0.1 * b, 0.096 * b), (0.18, 1.441, 0.059, 0.1 * b, 0.096 * b), (0.236, 1.438, 0.058, 0.087 * b, 0.085 * b)], -72, 72, 6, plate, 0.01, "arm")
			m.loft([cuff(0.276, 0.0605 * b, 0.0615 * b, 0.058), cuff(0.298, 0.0565 * b, 0.0575 * b, 0.057)], ("web", 0.24, 0.24, 0.23), caps=(False, False))
		with m.on("LowerArm.L"):
			around(m, [(0.312, 1.432, 0.056, 0.05 * b, 0.063 * b), (0.337, 1.432, 0.056, 0.053 * b, 0.069 * b), (0.364, 1.432, 0.058, 0.052 * b, 0.064 * b)], -140, -40, 5, dark, 0.012, "arm")
			around(m, [(0.385, 1.434, 0.062, 0.061 * b, 0.061 * b), (0.42, 1.434, 0.066, 0.062 * b, 0.062 * b), (0.51, 1.434, 0.079, 0.05 * b, 0.051 * b), (0.54, 1.434, 0.083, 0.043 * b, 0.047 * b)], -118, 62, 7, plate, 0.009, "arm")
			m.loft([cuff(0.4, 0.056 * b, 0.0565 * b, 0.063), cuff(0.42, 0.056 * b, 0.0565 * b, 0.066)], ("web", 0.24, 0.24, 0.23), caps=(False, False))
		with m.on("UpperLeg.L"):
			around(m, [(0.86, 0.112, 0.056, 0.106 * b, 0.112 * b), (0.8, 0.116, 0.058, 0.108 * b, 0.11 * b), (0.7, 0.12, 0.068, 0.096 * b, 0.1 * b), (0.655, 0.121, 0.074, 0.086 * b, 0.09 * b)], -28, 108, 7, plate, 0.01)
			# A darker plate on it, screwed on, and the strap that holds both up.
			around(m, [(0.832, 0.114, 0.057, 0.116 * b, 0.12 * b), (0.79, 0.1165, 0.059, 0.1165 * b, 0.1185 * b), (0.7, 0.12, 0.068, 0.105 * b, 0.109 * b)], 4, 72, 4, dark, 0.007)
			for y, r in ((0.838, 0.116), (0.682, 0.1005)):
				for turn in (-18, 94):
					s, c = math.sin(math.radians(turn)), math.cos(math.radians(turn))
					m.cyl(0.0055, 0.005, (0.117 + s * r * b, y, 0.062 + c * (r + 0.004) * b), STEEL, axis=(s, 0, c), sides=8, bevel=0.001)
			m.box((0.009, 0.13, 0.032), (0.117 + 0.098 * b, 0.9, 0.056), ("web", 0.24, 0.24, 0.23), 0.002, turn=(0, 0, 7))
			for y in (0.735, 0.665):
				m.loft([ring(y + 0.014, 0.09 * b + (y - 0.7) * 0.1, 0.092 * b, 0.09 * b, 0.066, 14, 2.15, 0.12), ring(y - 0.014, 0.088 * b + (y - 0.7) * 0.1, 0.09 * b, 0.088 * b, 0.068, 14, 2.15, 0.12)], ("web", 0.24, 0.24, 0.23))
		with m.on("LowerLeg.L"):
			around(m, [(0.605, 0.121, 0.084, 0.066 * b, 0.078 * b), (0.575, 0.121, 0.086, 0.074 * b, 0.09 * b), (0.515, 0.121, 0.088, 0.074 * b, 0.092 * b), (0.475, 0.121, 0.086, 0.066 * b, 0.08 * b)], -64, 64, 6, dark, 0.012)
			m.prism([(-0.034, 0.5), (0.034, 0.5), (0.044, 0.53), (0.036, 0.578), (-0.036, 0.578), (-0.044, 0.53)], 0.022, (0.121, 0, 0.088 + 0.094 * b), plate, 0.005, axis="z")
			around(m, [(0.468, 0.121, 0.08, 0.078 * b, 0.082 * b), (0.4, 0.121, 0.076, 0.078 * b, 0.08 * b), (0.27, 0.121, 0.069, 0.07, 0.074), (0.2, 0.121, 0.066, 0.064, 0.072)], -68, 68, 6, plate, 0.01)
			for y, r in ((0.425, 0.0735), (0.315, 0.0645)):
				m.loft([ring(y + 0.012, r * b, r * b, (r + 0.001) * b, 0.071 + (y - 0.315) * 0.07, 14, 2.15, 0.121), ring(y - 0.012, r * b, r * b, (r + 0.001) * b, 0.07 + (y - 0.315) * 0.07, 14, 2.15, 0.121)], ("web", 0.24, 0.24, 0.23), caps=(False, False))
			around(m, [(0.44, 0.121, 0.08, 0.05, 0.096 * b), (0.34, 0.121, 0.074, 0.05, 0.09 * b), (0.24, 0.121, 0.068, 0.042, 0.083)], -34, 34, 3, dark, 0.006)
	if light:
		for side in SIDES:
			with m.on("UpperArm" + (".L" if side > 0 else ".R")):
				top = 1.4415 + 0.1 * b
				glow(m, [(side * 0.172, top, 0.075), (side * 0.172, top, 0.043)], 0.009, "y", light)


def belt(m, paint, pouches, bulk=1.0):
	b = bulk
	with m.on("Body"):
		m.loft([ring(1.006, 0.156 * b, 0.105 * b, 0.107 * b), ring(1.0, 0.162 * b, 0.11 * b, 0.112 * b), ring(0.962, 0.166 * b, 0.112 * b, 0.118 * b), ring(0.955, 0.16 * b, 0.105 * b, 0.112 * b)], ("web", 0.25, 0.25, 0.235), soft=30)
		m.box((0.06, 0.044, 0.02), (0, 0.981, 0.055 + 0.112 * b), STEEL, 0.005)
		for turn, wide, tall, deep in ((52, 0.075, 0.105, 0.045), (-52, 0.075, 0.105, 0.045), (98, 0.085, 0.12, 0.05), (-98, 0.085, 0.12, 0.05), (142, 0.08, 0.1, 0.05), (-142, 0.08, 0.1, 0.05)):
			a = math.radians(turn)
			with m.at((math.sin(a) * 0.178 * b, 0.952, 0.055 + math.cos(a) * 0.13 * b), (0, turn, 0)):
				m.box((wide, tall, deep), (0, 0, 0), pouches, 0.01)
				m.box((wide + 0.004, tall * 0.36, deep + 0.005), (0, tall * 0.34, 0.001), pouches, 0.008)
				m.box((0.016, 0.026, 0.006), (0, tall * 0.2, deep / 2 + 0.004), STEEL, 0.002)


def straps(m, paint, wide=0.088):
	with m.mirrored(), m.on("Chest"):
		grid = []
		for y, z in ((1.395, -0.062), (1.45, -0.042), (1.482, 0.0), (1.49, 0.045), (1.474, 0.09), (1.43, 0.14), (1.39, 0.168)):
			grid.append([(wide - 0.022, y + 0.004, z), (wide + 0.022, y - 0.004, z)])
		m.sheet(grid, paint, 0.01)


def holster(m, plate, dark):
	with m.on("UpperLeg.R"):
		m.prism([(0.0, 0.69), (0.085, 0.69), (0.1, 0.74), (0.105, 0.835), (0.0, 0.845)], 0.05, (-0.232, 0, 0), dark, 0.008)
		m.prism([(0.03, 0.83), (0.09, 0.83), (0.075, 0.862), (0.03, 0.868)], 0.028, (-0.232, 0, 0), BLACK, 0.005)
		m.prism([(0.012, 0.862), (0.052, 0.86), (0.035, 0.93), (0.0, 0.925)], 0.028, (-0.232, 0, 0), ("grip", 0.2, 0.2, 0.2), 0.006)
		m.box((0.02, 0.07, 0.08), (-0.212, 0.77, 0.05), plate, 0.006)


# Heads.

def shell_of_helmet(m, paint, big=1.0, low=1.6, z=0.05, power=2.5):
	rows = [(low, 0.1, 0.092, 0.1), (1.66, 0.113, 0.116, 0.122), (1.71, 0.118, 0.122, 0.13), (1.765, 0.114, 0.116, 0.126), (1.81, 0.097, 0.098, 0.107), (1.843, 0.068, 0.068, 0.075), (1.86, 0.03, 0.03, 0.034)]
	m.loft([ring(1.71 + (y - 1.71) * big, w * big, f * big, b * big, z, 20, power) for y, w, f, b in rows], paint, soft=40)


def bowed(y, reach, first, last, n, z=0.05, wide=0.12, deep=0.128):
	"""Points on a bow in front of the face."""
	return [(math.sin(math.radians(a)) * wide * reach, y, z + math.cos(math.radians(a)) * deep * reach) for a in np.linspace(first, last, n)]


def ghost_head(m, plate, dark):
	"""The squad: a sealed helmet, one wide visor."""
	with m.on("Head"):
		m.loft([ring(1.545, 0.062, 0.075, 0.062), ring(1.575, 0.082, 0.11, 0.08), ring(1.63, 0.096, 0.128, 0.098), ring(1.7, 0.104, 0.126, 0.112), ring(1.78, 0.1, 0.108, 0.108)], dark, soft=40)
		rows = [(1.655, 0.112, 0.06, 0.122), (1.715, 0.118, 0.118, 0.13), (1.765, 0.115, 0.12, 0.126), (1.812, 0.098, 0.1, 0.107), (1.845, 0.068, 0.07, 0.075), (1.862, 0.03, 0.03, 0.034)]
		around(m, [(y, 0, 0.05, w, b) for y, w, _, b in rows[:2]], 80, 280, 12, plate, 0.01)
		m.loft([ring(y, w, f, b, 0.05, 20, 2.5) for y, w, f, b in rows[1:]], plate, soft=30)
		m.prism([(-0.075, 1.846), (0.085, 1.854), (0.15, 1.81), (0.172, 1.765), (0.156, 1.765), (0.08, 1.835), (-0.07, 1.83)], 0.05, (0, 0.008, 0), dark, 0.005)
		# The visor.
		m.sheet([bowed(1.722, 1.02, -74, 74, 9), bowed(1.69, 1.075, -74, 74, 9), bowed(1.662, 1.05, -72, 72, 9)], GLASS, 0.008)
		glow(m, bowed(1.692, 1.15, -40, 40, 7), 0.0095, lambda p: (p.x, 0.02, p.z - 0.05), CYAN)
		m.sheet([bowed(1.738, 1.07, -78, 78, 9), bowed(1.72, 1.1, -78, 78, 9)], plate, 0.01)
		# Breathing gear.
		m.prism([(0.13, 1.655), (0.19, 1.64), (0.2, 1.6), (0.172, 1.565), (0.12, 1.56)], 0.075, (0, 0, 0), plate, 0.01)
		m.trim("slots", (-0.026, 1.614, 0.1965), (0.026, 1.614, 0.1965), 0.016, (0, 0.1, 1), dark[1:], 0.001)
		for side in SIDES:
			m.cyl(0.024, 0.036, (side * 0.062, 1.598, 0.158), dark, axis=(side * 0.75, -0.1, 0.66), sides=12, bevel=0.004, hole=0.018, deep=0.006)
			m.cyl(0.036, 0.03, (side * 0.118, 1.69, 0.045), dark, axis=(side, 0, 0), sides=14, bevel=0.005)
			m.cyl(0.022, 0.012, (side * 0.136, 1.69, 0.045), plate, axis=(side, 0, 0), sides=12, bevel=0.003)
		# Guards along the jaw, and a rail over each ear.
		with m.mirrored():
			around(m, [(1.648, 0, 0.05, 0.109, 0.137), (1.612, 0, 0.05, 0.101, 0.131), (1.576, 0, 0.05, 0.09, 0.117)], 33, 84, 4, plate, 0.009)
			m.box((0.011, 0.016, 0.1), (0.1205, 1.747, 0.045), dark, 0.003)
			for z in (0.012, 0.045, 0.078):
				m.box((0.013, 0.02, 0.012), (0.121, 1.747, z), BLACK, 0.002)
		m.tube([(0.128, 1.7, 0.03), (0.13, 1.8, 0.005), (0.128, 1.905, -0.01)], [0.005, 0.0038, 0.0025], BLACK, 6)
		m.box((0.05, 0.03, 0.02), (0, 1.77, -0.082), dark, 0.005)
		m.trim("light", (0.018, 1.77, -0.0935), (-0.018, 1.77, -0.0935), 0.01, "-z", CYAN, 0.0008)


def scarf(m, paint):
	with m.on(lambda p: steps(p[1], [(1.47, "Chest"), (1.56, "Neck")])):
		for y, wide, tilt, r in ((1.49, 0.112, 0.012, 0.03), (1.522, 0.096, -0.008, 0.028), (1.545, 0.086, 0.01, 0.022)):
			points = [(math.sin(a) * wide, y + tilt * math.sin(a * 2 + y * 40) - 0.012 * math.cos(a), 0.052 + math.cos(a) * wide * 0.92) for a in np.linspace(0, math.tau, 15)]
			m.tube(points, [r * (1.0 + 0.16 * math.sin(k * 2.3)) for k in range(15)], paint, 7)


def ghost(accent=None):
	"""Lead, Ash, Kite and Vega. Seen from behind most of the time, so their backs matter."""
	m = Model(60, uv=0.5)
	plate, dark, cloth, web = ("plate", 0.42, 0.42, 0.385), ("plate", 0.23, 0.235, 0.245), ("suit", 0.25, 0.255, 0.265), ("web", 0.36, 0.34, 0.29)
	suit(m, cloth)
	limbs(m, plate, dark, light=CYAN)
	belt(m, web, ("weave", 0.34, 0.325, 0.28))
	straps(m, web)
	holster(m, plate, dark)
	scarf(m, ("weave", 0.44, 0.4, 0.33))
	ghost_head(m, plate, dark)
	with m.on("Chest"):
		m.loft([ring(1.17, 0.156, 0.113, 0.1), ring(1.3, 0.174, 0.122, 0.112), ring(1.4, 0.158, 0.11, 0.112), ring(1.43, 0.13, 0.09, 0.1)], ("web", 0.27, 0.265, 0.25), caps=(False, False))
		m.prism([(-0.06, 1.215), (0.06, 1.215), (0.082, 1.255), (0.082, 1.375), (0.055, 1.418), (-0.055, 1.418), (-0.082, 1.375), (-0.082, 1.255)], 0.026, (0, 0, 0.181), plate, 0.006, axis="z")
		m.prism([(-0.036, 1.25), (0.036, 1.25), (0.052, 1.275), (0.052, 1.34), (0.03, 1.366), (-0.03, 1.366), (-0.052, 1.34), (-0.052, 1.275)], 0.016, (0, 0, 0.196), dark, 0.004, axis="z")
		m.trim("light", (-0.02, 1.392, 0.1945), (0.02, 1.392, 0.1945), 0.007, "z", CYAN, 0.0008)
		with m.mirrored(), m.at((0.118, 1.318, 0.155), (0, 34, 0)):
			m.prism([(-0.042, -0.085), (0.024, -0.062), (0.044, -0.02), (0.044, 0.055), (0.014, 0.096), (-0.042, 0.098)], 0.024, (0, 0, 0), plate, 0.006, axis="z")
		for x in (-0.066, 0.066):
			for y in (1.262, 1.372):
				m.cyl(0.005, 0.005, (x, y, 0.1945), STEEL, axis="z", sides=8, bevel=0.001)
		with m.mirrored():
			m.box((0.05, 0.026, 0.014), (0.089, 1.432, 0.149), STEEL, 0.004, turn=(-42, 0, 0))
		# A knife, handle down, on the plate at the right.
		with m.at((-0.128, 1.315, 0.1705), (0, -34, 14)):
			m.prism([(-0.013, -0.045), (0.013, -0.045), (0.013, 0.05), (0.004, 0.072), (-0.013, 0.06)], 0.013, (0, 0, 0), BLACK, 0.003, axis="z")
			m.box((0.034, 0.008, 0.015), (0, -0.049, 0), STEEL, 0.002)
			m.box((0.018, 0.062, 0.014), (0, -0.083, 0), ("grip", 0.2, 0.2, 0.2), 0.004)
		m.box((0.034, 0.075, 0.03), (0.075, 1.345, 0.2), BLACK, 0.005)
		m.trim("light", (0.066, 1.37, 0.2155), (0.084, 1.37, 0.2155), 0.007, "z", CYAN, 0.0006)
	with m.on("Torso"):
		for x in (-0.076, 0.0, 0.076):
			m.box((0.066, 0.11, 0.036), (x, 1.135, 0.168 - abs(x) * 0.2), ("weave", 0.34, 0.325, 0.28), 0.009, turn=(0, x * 200, 0))
			m.box((0.056, 0.03, 0.028), (x, 1.198, 0.168 - abs(x) * 0.2), BLACK, 0.004, turn=(0, x * 200, 0))
		with m.mirrored():
			around(m, [(1.265, 0, 0.055, 0.176, 0.126), (1.2, 0, 0.055, 0.17, 0.123), (1.115, 0, 0.055, 0.158, 0.115)], 62, 124, 4, dark, 0.009)
			for y in (1.235, 1.155):
				around(m, [(y + 0.01, 0, 0.055, 0.181 - (1.235 - y) * 0.13, 0.13), (y - 0.01, 0, 0.055, 0.179 - (1.235 - y) * 0.13, 0.128)], 56, 130, 5, web, 0.004)
	with m.on("Body"):
		# Two cans of smoke.
		for turn in (24, -24):
			a = math.radians(turn)
			with m.at((math.sin(a) * 0.178, 0.945, 0.055 + math.cos(a) * 0.134), (0, turn, 0)):
				m.cyl(0.0185, 0.082, (0, 0, 0), ("plate", 0.36, 0.38, 0.3), sides=12, bevel=0.004)
				m.cyl(0.0192, 0.009, (0, 0.016, 0), ("plate", 0.55, 0.78, 0.8), sides=12, bevel=0.001)
				m.cyl(0.009, 0.02, (0, 0.05, 0), STEEL, sides=8, bevel=0.002)
				m.box((0.007, 0.05, 0.004), (0.012, 0.034, 0.014), STEEL, 0.001, turn=(0, 0, -8))
	with m.on("Abdomen"):
		for y in (1.028, 1.062):
			around(m, [(y + 0.017, 0, 0.055, 0.15, 0.104), (y - 0.017, 0, 0.055, 0.154, 0.108)], -58, 58, 8, dark, 0.008)
	# The pack.
	with m.on("Chest"):
		m.prism([(-0.085, 1.155), (0.085, 1.155), (0.122, 1.2), (0.13, 1.36), (0.095, 1.44), (-0.095, 1.44), (-0.13, 1.36), (-0.122, 1.2)], 0.045, (0, 0, -0.072), dark, 0.01, axis="z")
		m.prism([(-0.034, 1.185), (0.034, 1.185), (0.046, 1.215), (0.046, 1.385), (0.03, 1.415), (-0.03, 1.415), (-0.046, 1.385), (-0.046, 1.215)], 0.05, (0, 0, -0.112), plate, 0.009, axis="z")
		m.box((0.024, 0.175, 0.01), (0, 1.3, -0.138), BLACK, 0.003)
		m.trim("dashes", (0, 1.222, -0.1435), (0, 1.378, -0.1435), 0.0135, "-z", CYAN, 0.0008)
		with m.mirrored():
			m.cyl(0.031, 0.19, (0.082, 1.295, -0.112), STEEL, sides=12, bevel=0.012)
			for y in (1.225, 1.362):
				m.cyl(0.035, 0.026, (0.082, y, -0.112), dark, sides=12, bevel=0.004)
			m.box((0.05, 0.02, 0.03), (0.082, 1.4, -0.1), dark, 0.004)
		m.trim("fins", (0.075, 1.177, -0.0945), (-0.075, 1.177, -0.0945), 0.03, "-z", dark[1:], 0.001)
		m.tube([(-0.11, 1.4, -0.085), (-0.118, 1.55, -0.092), (-0.124, 1.76, -0.104)], [0.006, 0.004, 0.0025], BLACK, 6)
	with m.on("Torso"):
		m.box((0.2, 0.075, 0.085), (0, 1.105, -0.068), ("weave", 0.34, 0.325, 0.28), 0.022, segments=2)
		for x in (-0.06, 0.06):
			m.box((0.022, 0.08, 0.09), (x, 1.105, -0.068), web, 0.008)
	with m.mirrored(), m.on(lambda p: steps(p[1], [(1.44, "Chest"), (1.6, "Head")])):
		m.tube(m.curve([(0.08, 1.4, -0.105), (0.088, 1.47, -0.112), (0.085, 1.55, -0.095), (0.07, 1.62, -0.055)], 4), 0.0105, ("web", 0.17, 0.17, 0.17), 7)
	with m.on("LowerArm.L"):
		m.box((0.09, 0.016, 0.066), (0.465, 1.492, 0.072), BLACK, 0.004, turn=(0, -8, -7))
		m.decal("map", (0.465, 1.5015, 0.072), (0.078, 0.054), (0.12, 1, 0), "-z", CYAN, 0.0008)
	return m


# What tells the squad apart from 30 m away: by the outline during the day, and by the lamps at night. It goes on top of
# their pack, so it's all behind z = -0.145.

def ammo_box():
	"""Ash: a box as wide as their back, with a belt that runs round to the front."""
	m = Model(66, uv=0.5)
	olive, dark = ("plate", 0.42, 0.41, 0.27), ("plate", 0.23, 0.235, 0.245)
	with m.on("Chest"):
		m.prism([(-0.215, 1.08), (0.155, 1.08), (0.215, 1.14), (0.215, 1.6), (-0.155, 1.6), (-0.215, 1.54)], 0.2, (0, 0, -0.25), olive, 0.014, axis="z")
		m.box((0.2, 0.03, 0.12), (0.02, 1.612, -0.25), dark, 0.008)
		m.tube(m.curve([(-0.07, 1.62, -0.25), (-0.06, 1.665, -0.25), (0.1, 1.665, -0.25), (0.11, 1.62, -0.25)], 3), 0.011, BLACK, 7)
		for x in (-0.15, 0.15):
			m.box((0.032, 0.4, 0.02), (x, 1.33, -0.352), dark, 0.005)
		for y in (1.5, 1.41):
			m.trim("light", (0.12, y, -0.3505), (-0.12, y, -0.3505), 0.04, "-z", CYAN, 0.0015)
		m.decal("number", (0, 1.27, -0.3505), 0.15, "-z", colour=olive[1:], off=0.0015)
		for side in SIDES:
			m.box((0.016, 0.3, 0.05), (side * 0.218, 1.34, -0.25), dark, 0.005)
			m.trim("light", (side * 0.2265, 1.48, -0.25), (side * 0.2265, 1.2, -0.25), 0.03, (side, 0, 0), CYAN, 0.001)
	with m.on(lambda p: steps(p[1], [(1.05, "Abdomen"), (1.2, "Chest")])):
		m.tube(m.curve([(-0.17, 1.13, -0.27), (-0.27, 1.09, -0.21), (-0.285, 1.045, -0.05), (-0.24, 1.03, 0.1), (-0.13, 1.045, 0.19)], 5), 0.036, ("grip", 0.3, 0.3, 0.27), 8)
	with m.on("UpperArm.L"), m.at((0.2, 1.505, 0.06), (0, 0, -8)):
		m.prism([(-0.115, -0.07), (-0.1, 0.035), (-0.055, 0.07), (0.055, 0.07), (0.1, 0.035), (0.115, -0.07)], 0.13, (0, 0, 0), olive, 0.016)
		m.trim("light", (0, 0.07, 0.045), (0, 0.07, -0.045), 0.035, "y", CYAN, 0.001)
	return m


def antennas():
	"""Kite: two blades as tall as an arm, and a dish between them."""
	m = Model(67, uv=0.5)
	plate, dark = ("plate", 0.42, 0.42, 0.385), ("plate", 0.23, 0.235, 0.245)
	with m.on("Chest"):
		m.box((0.27, 0.075, 0.08), (0, 1.445, -0.155), dark, 0.012)
		m.cyl(0.135, 0.045, (0, 1.545, -0.215), plate, axis=(0, 0.3, -1), sides=20, bevel=0.008, hole=0.115, deep=0.02)
		m.cyl(0.05, 0.05, (0, 1.548, -0.225), dark, axis=(0, 0.3, -1), sides=12, bevel=0.01)
		away, up = Vector((0, 0.3, -1)).normalized(), Vector((0, 1, 0.3)).normalized()
		rim = [Vector((0, 1.545, -0.215)) + away * 0.0235 + (Vector((math.cos(a), 0, 0)) + up * math.sin(a)) * 0.124 for a in np.linspace(0, math.tau, 17)]
		glow(m, rim, 0.022, away, CYAN)
		m.box((0.03, 0.12, 0.03), (0, 1.48, -0.185), BLACK, 0.005)
		for side in SIDES:
			m.cyl(0.026, 0.07, (side * 0.115, 1.465, -0.165), STEEL, axis="z", sides=12, bevel=0.005)
			# Turned halfway, so they're as wide from the side as from behind.
			with m.at((side * 0.225, 1.86, -0.205), (6, 0, side * -15)), m.at(turn=(0, 45, 0)):
				m.prism([(-0.028, -0.4), (0.028, -0.4), (0.046, -0.3), (0.046, 0.33), (0.02, 0.4), (-0.046, 0.4), (-0.046, -0.3)], 0.017, (0, 0, 0), plate, 0.004, axis="z")
				m.box((0.05, 0.42, 0.024), (0, -0.05, 0), dark, 0.004)
				for face in SIDES:
					m.trim("light", (0, 0.2, face * 0.0085), (0, 0.375, face * 0.0085), 0.07, (0, 0, face), CYAN, 0.001)
	return m


def rifle_case():
	"""Vega: what the long rifle travels in, from the right hip to high above the left shoulder. The camera looks over the
	other one."""
	m = Model(68, uv=0.5)
	cloth, web = ("weave", 0.4, 0.375, 0.3), ("web", 0.2, 0.195, 0.18)
	with m.on("Chest"), m.at((0.035, 1.47, -0.2), (0, 0, -29)):
		m.prism([(-0.05, -0.6), (0.045, -0.6), (0.078, -0.54), (0.078, -0.06), (0.052, 0.07), (0.048, 0.56), (0.02, 0.6), (-0.045, 0.6), (-0.06, 0.56), (-0.06, 0.07), (-0.082, -0.06), (-0.082, -0.54)], 0.095, (0, 0, 0), cloth, 0.016, axis="z")
		m.cyl(0.03, 0.17, (-0.005, 0.67, 0), BLACK, sides=12, bevel=0.006, hole=0.012, deep=0.03)
		m.cyl(0.036, 0.03, (-0.005, 0.61, 0), STEEL, sides=12, bevel=0.005)
		for y, wide in ((-0.42, 0.172), (-0.16, 0.172), (0.2, 0.124), (0.46, 0.12)):
			m.box((wide, 0.035, 0.107), (-0.003, y, 0), web, 0.006)
		m.trim("light", (0, -0.52, -0.0475), (0, 0.54, -0.0475), 0.034, "-z", CYAN, 0.0075)
		for side in SIDES:
			m.trim("light", (side * (0.082 if side < 0 else 0.078), -0.38, 0), (side * (0.082 if side < 0 else 0.078), -0.2, 0), 0.04, (side, 0, 0), CYAN, 0.001)
			m.trim("light", (side * (0.06 if side < 0 else 0.05), 0.24, 0), (side * (0.06 if side < 0 else 0.05), 0.42, 0), 0.04, (side, 0, 0), CYAN, 0.001)
	with m.on(trunk):
		m.tube(m.curve([(0.15, 1.5, -0.03), (0.13, 1.475, 0.1), (0.05, 1.34, 0.222), (-0.07, 1.19, 0.215), (-0.17, 1.04, 0.1), (-0.18, 1.0, -0.04)], 4), 0.014, ("web", 0.36, 0.34, 0.29), 6)
	return m


def vest():
	"""Whoever wants to take more hits wears this on top of everything: plates in front, at the sides and on the shoulders, and
	a collar. It has to go over what the others wear, too."""
	m = Model(69, uv=0.5)
	plate, dark, web = ("plate", 0.42, 0.42, 0.385), ("plate", 0.23, 0.235, 0.245), ("web", 0.2, 0.2, 0.19)
	with m.on("Chest"):
		m.prism([(-0.095, 1.2), (0.095, 1.2), (0.142, 1.255), (0.148, 1.36), (0.105, 1.437), (-0.105, 1.437), (-0.148, 1.36), (-0.142, 1.255)], 0.03, (0, 0, 0.233), plate, 0.01, axis="z")
		m.prism([(-0.05, 1.235), (0.05, 1.235), (0.082, 1.272), (0.082, 1.33), (0.05, 1.37), (-0.05, 1.37), (-0.082, 1.33), (-0.082, 1.272)], 0.014, (0, 0, 0.252), dark, 0.005, axis="z")
		m.trim("light", (-0.045, 1.404, 0.2485), (0.045, 1.404, 0.2485), 0.009, "z", CYAN, 0.0008)
		around(m, [(1.452, 0, 0.05, 0.158, 0.142), (1.52, 0, 0.05, 0.17, 0.154), (1.552, 0, 0.05, 0.163, 0.147)], 28, 332, 18, plate, 0.014)
		around(m, [(1.437, 0, 0.05, 0.165, 0.149), (1.468, 0, 0.05, 0.17, 0.154)], 20, 340, 18, dark, 0.016)
		glow(m, [(math.sin(a) * 0.1685, 1.51, 0.05 + math.cos(a) * 0.1525) for a in np.linspace(math.radians(152), math.radians(208), 5)], 0.013, lambda p: (p.x, -0.1, p.z - 0.05), CYAN)
	for side in SIDES:
		with m.on("Torso"):
			first, last = (58, 122) if side > 0 else (-122, -58)
			around(m, [(1.33, 0, 0.05, 0.2, 0.15), (1.2, 0, 0.05, 0.192, 0.146), (1.06, 0, 0.05, 0.182, 0.14)], first, last, 4, plate, 0.016)
			for y, wide in ((1.29, 0.205), (1.12, 0.193)):
				around(m, [(y + 0.018, 0, 0.05, wide, wide * 0.76), (y - 0.018, 0, 0.05, wide - 0.002, wide * 0.76)], first - 8, last + 8, 5, web, 0.012)
		with m.on("UpperArm" + (".L" if side > 0 else ".R")), m.at((side * 0.2, 1.505, 0.06), (0, 0, side * -8)):
			m.prism([(side * x, y) for x, y in ((-0.125, -0.075), (-0.108, 0.042), (-0.06, 0.082), (0.06, 0.082), (0.112, 0.04), (0.128, -0.08))], 0.148, (0, 0, 0), plate, 0.016)
			m.prism([(side * x, y) for x, y in ((0.02, -0.12), (0.03, -0.02), (0.115, -0.02), (0.14, -0.13))], 0.12, (0, 0, 0), dark, 0.012)
			m.trim("light", (0, 0.082, -0.05), (0, 0.082, 0.05), 0.02, "y", CYAN, 0.001)
	with m.on("Body"):
		m.prism([(-0.05, 0.8), (0.05, 0.8), (0.082, 0.95), (-0.082, 0.95)], 0.024, (0, 0, 0.196), plate, 0.008, axis="z")
	return m


def guard(second=False):
	"""Red Horizon's infantry. The second kind has another helmet and lighter plates."""
	m = Model(61 + second, uv=0.5)
	plate, dark = (("plate", 0.5, 0.465, 0.42), ("plate", 0.27, 0.26, 0.25)) if second else (("plate", 0.4, 0.4, 0.41), ("plate", 0.24, 0.24, 0.245))
	red, web = ("plate", 0.55, 0.1, 0.055), ("web", 0.24, 0.225, 0.2)
	suit(m, ("weave", 0.34, 0.32, 0.3) if second else ("weave", 0.31, 0.31, 0.31))
	limbs(m, plate, dark)
	belt(m, web, ("weave", 0.27, 0.25, 0.22))
	straps(m, web)
	with m.on("UpperArm.L"):
		around(m, [(0.186, 1.442, 0.059, 0.104, 0.1), (0.208, 1.441, 0.0585, 0.0985, 0.0945)], -74, 74, 6, red, 0.011, "arm")
	with m.on("Chest"):
		m.loft([ring(1.165, 0.158, 0.114, 0.102), ring(1.3, 0.176, 0.124, 0.114), ring(1.4, 0.16, 0.112, 0.114), ring(1.435, 0.13, 0.09, 0.1)], ("web", 0.2, 0.195, 0.185), caps=(False, False))
		m.prism([(-0.095, 1.2), (0.095, 1.2), (0.115, 1.24), (0.112, 1.36), (0.07, 1.42), (-0.07, 1.42), (-0.112, 1.36), (-0.115, 1.24)], 0.034, (0, 0, 0.179), plate, 0.009, axis="z")
		m.decal("number", (0.05, 1.352, 0.196), 0.07, "z", colour=plate[1:], off=0.0012)
		m.box((0.046, 0.06, 0.022), (-0.058, 1.35, 0.204), dark, 0.005)
		m.trim("light", (-0.072, 1.362, 0.2155), (-0.044, 1.362, 0.2155), 0.008, "z", HOT, 0.0008)
		# A stiff collar, and a box with a radio on the back.
		around(m, [(1.425, 0, 0.05, 0.128, 0.112), (1.5, 0, 0.05, 0.118, 0.108)], 62, 298, 12, dark, 0.012)
		m.box((0.2, 0.25, 0.075), (0, 1.29, -0.095), plate, 0.016)
		m.box((0.13, 0.1, 0.03), (0, 1.345, -0.138), dark, 0.008)
		m.trim("light", (0.045, 1.352, -0.1535), (-0.045, 1.352, -0.1535), 0.014, "-z", HOT, 0.0008)
		m.decal("louvres", (0, 1.225, -0.133), (0.14, 0.08), "-z", colour=plate[1:], off=0.0012)
		m.tube([(0.085, 1.4, -0.09), (0.09, 1.6, -0.1), (0.092, 1.8, -0.112)], [0.006, 0.004, 0.0022], BLACK, 6)
	with m.on("Torso"):
		for x in (-0.076, 0.0, 0.076):
			m.box((0.068, 0.115, 0.04), (x, 1.125, 0.17 - abs(x) * 0.2), ("weave", 0.27, 0.25, 0.22), 0.009, turn=(0, x * 200, 0))
	with m.on("Head"):
		m.loft([ring(1.545, 0.062, 0.07, 0.062), ring(1.58, 0.084, 0.108, 0.08), ring(1.64, 0.098, 0.124, 0.1), ring(1.7, 0.102, 0.122, 0.11), ring(1.78, 0.096, 0.104, 0.104)], dark, soft=40)
		if second:
			# One slit, under a brim.
			m.loft([ring(y, w, f, b, 0.046, 20, 2.8) for y, w, f, b in ((1.7, 0.128, 0.142, 0.14), (1.72, 0.127, 0.14, 0.14), (1.79, 0.114, 0.118, 0.124), (1.84, 0.08, 0.082, 0.088), (1.862, 0.036, 0.036, 0.04))], plate, soft=30)
			m.sheet([bowed(1.712, 1.02, -66, 66, 7), bowed(1.672, 1.06, -66, 66, 7), bowed(1.64, 1.04, -62, 62, 7)], BLACK, 0.012)
			glow(m, bowed(1.678, 1.17, -34, 34, 5), 0.013, lambda p: (p.x, 0, p.z - 0.05), HOT)
			m.prism([(0.125, 1.63), (0.182, 1.618), (0.186, 1.575), (0.125, 1.56)], 0.085, (0, 0, 0), plate, 0.012)
		else:
			# Two round eyes, like a gas mask.
			shell_of_helmet(m, plate, 1.03, 1.69, 0.046, 2.3)
			m.loft([ring(1.722, 0.132, 0.155, 0.142, 0.044, 20, 2.3), ring(1.71, 0.137, 0.165, 0.148, 0.044, 20, 2.3), ring(1.7, 0.128, 0.145, 0.138, 0.044, 20, 2.3)], plate, soft=30)
			for side in SIDES:
				m.cyl(0.031, 0.03, (side * 0.045, 1.664, 0.168), BLACK, axis=(side * 0.3, 0.05, 1), sides=14, bevel=0.004, hole=0.024, deep=0.007)
				m.decal("lamp", (side * 0.0475, 1.6645, 0.1765), 0.05, (side * 0.3, 0.05, 1), colour=HOT, off=0.0015)
			m.box((0.034, 0.05, 0.04), (0, 1.64, 0.17), dark, 0.008)
		m.cyl(0.032, 0.06, (0, 1.588, 0.178), STEEL, axis=(0, -0.3, 1), sides=14, bevel=0.006, hole=0.025, deep=0.012)
		for side in SIDES:
			m.cyl(0.03, 0.026, (side * 0.108, 1.66, 0.04), dark, axis=(side, 0, 0), sides=12, bevel=0.005)
	with m.on(lambda p: steps(p[1], [(1.4, "Chest"), (1.56, "Head")])):
		m.tube(m.curve([(-0.03, 1.575, 0.17), (-0.085, 1.54, 0.168), (-0.115, 1.45, 0.14), (-0.09, 1.37, 0.18)], 4), 0.012, ("web", 0.15, 0.15, 0.15), 7)
	return m


def heavy():
	"""Walks behind a wall of its own. The core on its back glows."""
	m = Model(63, uv=0.55)
	plate, dark, trim = ("plate", 0.42, 0.405, 0.39), ("plate", 0.24, 0.24, 0.245), ("plate", 0.66, 0.34, 0.08)
	suit(m, ("weave", 0.28, 0.28, 0.28), 1.12)
	limbs(m, plate, dark, 1.2)
	belt(m, dark, ("plate", 0.24, 0.23, 0.22), 1.16)
	with m.mirrored():
		with m.on("UpperArm.L"), m.at((0.205, 1.5, 0), (0, 0, -12)):
			# Shoulders like doors.
			m.prism([(-0.085, -0.06), (-0.06, 0.055), (0.02, 0.09), (0.14, 0.085), (0.2, 0.045), (0.21, -0.06), (0.19, -0.09), (-0.065, -0.09)], 0.15, (0, 0, 0), plate, 0.022)
			m.prism([(-0.05, -0.04), (-0.03, 0.045), (0.03, 0.072), (0.13, 0.07), (0.168, 0.035), (0.176, -0.04)], 0.02, (0.088, 0, 0), dark, 0.008)
		with m.on("LowerArm.L"):
			m.box((0.17, 0.085, 0.12), (0.45, 1.47, 0.07), plate, 0.02, turn=(0, -7, -4))
		with m.on("LowerLeg.L"):
			m.box((0.13, 0.2, 0.05), (0.122, 0.33, 0.165), plate, 0.016, turn=(4, 0, 0))
	for side in SIDES:
		with m.on("UpperArm" + (".L" if side > 0 else ".R")), m.at((side * 0.205, 1.5, 0), (0, 0, side * -12)):
			a, b = (0.16, -0.04) if side > 0 else (-0.04, 0.16)
			m.trim("hazard", (side * 0.0985, -0.01, a), (side * 0.0985, -0.01, b), 0.034, (side, 0, 0), dark[1:], 0.002)
	with m.on("Chest"):
		m.loft([ring(1.14, 0.18, 0.145, 0.125), ring(1.24, 0.205, 0.17, 0.14), ring(1.36, 0.212, 0.172, 0.142), ring(1.44, 0.18, 0.14, 0.13), ring(1.475, 0.14, 0.11, 0.11)], dark, soft=25, caps=(False, False))
		m.prism([(-0.1, 1.17), (0.1, 1.17), (0.14, 1.23), (0.14, 1.37), (0.09, 1.44), (-0.09, 1.44), (-0.14, 1.37), (-0.14, 1.23)], 0.04, (0, 0, 0.226), plate, 0.013, axis="z")
		m.decal("emblem", (0, 1.31, 0.246), 0.13, "z", colour=plate[1:], off=0.0015)
		m.trim("light", (-0.05, 1.405, 0.246), (0.05, 1.405, 0.246), 0.012, "z", HOT, 0.0015)
		# A collar that goes up to the eyes.
		around(m, [(1.44, 0, 0.055, 0.175, 0.16), (1.53, 0, 0.055, 0.18, 0.17), (1.592, 0, 0.05, 0.17, 0.158)], -180, 180, 20, plate, 0.018)
		# The core.
		m.box((0.3, 0.31, 0.1), (0, 1.29, -0.12), dark, 0.02)
		m.cyl(0.075, 0.27, (0, 1.29, -0.2), BLACK, sides=16, bevel=0.01)
		for turn in (-62, -31, 0, 31, 62):
			a = math.radians(turn)
			m.trim("light", (-math.sin(a) * 0.0762, 1.19, -0.2 - math.cos(a) * 0.0762), (-math.sin(a) * 0.0762, 1.39, -0.2 - math.cos(a) * 0.0762), 0.024, (-math.sin(a), 0, -math.cos(a)), AMBER, 0.001)
		for y in (1.17, 1.29, 1.41):
			m.cyl(0.092, 0.03, (0, y, -0.2), plate, sides=16, bevel=0.007)
		with m.mirrored():
			m.cyl(0.036, 0.3, (0.118, 1.3, -0.185), STEEL, sides=12, bevel=0.014)
			m.box((0.045, 0.04, 0.06), (0.118, 1.46, -0.17), dark, 0.008)
			m.cyl(0.026, 0.07, (0.118, 1.505, -0.17), BLACK, sides=10, bevel=0.003, hole=0.02, deep=0.03)
	with m.on("Abdomen"):
		for y in (1.03, 1.075, 1.12):
			around(m, [(y + 0.021, 0, 0.055, 0.168, 0.128), (y - 0.021, 0, 0.055, 0.176, 0.136)], -75, 75, 10, plate if y == 1.075 else dark, 0.012)
	with m.on("Body"):
		m.prism([(-0.06, 0.78), (0.06, 0.78), (0.085, 0.95), (-0.085, 0.95)], 0.03, (0, 0, 0.185), plate, 0.01, axis="z")
		m.trim("hazard", (-0.066, 0.92, 0.2005), (0.066, 0.92, 0.2005), 0.03, "z", dark[1:], 0.001)
	with m.on("Head"):
		m.loft([ring(1.55, 0.08, 0.09, 0.08), ring(1.62, 0.108, 0.128, 0.112), ring(1.7, 0.114, 0.134, 0.12), ring(1.77, 0.106, 0.12, 0.114), ring(1.825, 0.08, 0.088, 0.086), ring(1.85, 0.04, 0.04, 0.044)], plate, soft=30)
		m.sheet([bowed(1.735, 1.05, -58, 58, 7), bowed(1.7, 1.11, -58, 58, 7), bowed(1.665, 1.09, -58, 58, 7)], BLACK, 0.012)
		glow(m, bowed(1.702, 1.22, -42, 42, 5), 0.013, lambda p: (p.x, 0, p.z - 0.05), HOT)
		m.prism([(-0.08, 1.835), (0.09, 1.845), (0.16, 1.77), (0.145, 1.765), (0.08, 1.82), (-0.08, 1.81)], 0.06, (0, 0.012, 0), dark, 0.008)
	with m.mirrored(), m.on(lambda p: steps(p[1], [(1.12, "Abdomen"), (1.22, "Chest")])):
		m.tube(m.curve([(0.15, 1.2, -0.12), (0.2, 1.14, -0.03), (0.19, 1.1, 0.09), (0.12, 1.09, 0.185)], 4), 0.017, ("web", 0.16, 0.16, 0.16), 7)
	return m


def officer():
	"""A long coat, a cap, and a face of polished steel."""
	m = Model(64, uv=0.5)
	coat, lining, dark, red = ("weave", 0.2, 0.195, 0.2), ("weave", 0.42, 0.07, 0.05), ("plate", 0.16, 0.16, 0.165), ("plate", 0.55, 0.08, 0.045)
	suit(m, ("weave", 0.22, 0.215, 0.22))
	with m.on(trunk):
		m.loft([ring(1.0, 0.162, 0.114, 0.112), ring(1.12, 0.156, 0.116, 0.1), ring(1.24, 0.17, 0.124, 0.108), ring(1.34, 0.182, 0.13, 0.116), ring(1.42, 0.172, 0.11, 0.112), ring(1.475, 0.12, 0.078, 0.092)], coat, caps=(False, False))
	with m.mirrored(), m.on(arm):
		m.loft([cuff(0.12, 0.086, 0.09, 0.06), cuff(0.17, 0.086, 0.086, 0.06), cuff(0.25, 0.07, 0.07, 0.058), cuff(0.33, 0.062, 0.064, 0.057), cuff(0.42, 0.06, 0.06, 0.065), cuff(0.5, 0.054, 0.056, 0.077), cuff(0.535, 0.053, 0.056, 0.082)], coat, caps=(False, False))
		m.loft([cuff(0.49, 0.062, 0.064, 0.0755), cuff(0.545, 0.06, 0.063, 0.083)], red, caps=(False, False))
	# Below the belt it's open in front.
	with m.on(skirt):
		def wrap(r):
			return [[(math.sin(math.radians(a)) * wide * r * (1.0 + 0.035 * math.sin(a * 0.105) * fall), y, 0.05 + math.cos(math.radians(a)) * deep * r * (1.0 + 0.035 * math.sin(a * 0.105) * fall)) for a in np.linspace(16, 344, 21)]
				for y, wide, deep, fall in ((1.0, 0.166, 0.118, 0.0), (0.9, 0.188, 0.14, 0.5), (0.74, 0.205, 0.165, 1.2), (0.56, 0.222, 0.19, 1.9), (0.42, 0.236, 0.21, 2.4))]
		m.sheet(wrap(1.0), coat, 0.006)
		m.sheet(wrap(0.965), lining, 0.004)
	with m.on("Body"):
		m.loft([ring(1.012, 0.166, 0.118, 0.116), ring(1.006, 0.172, 0.124, 0.122), ring(0.966, 0.174, 0.126, 0.126), ring(0.96, 0.168, 0.12, 0.12)], dark, soft=30)
		m.box((0.066, 0.056, 0.02), (0, 0.986, 0.182), STEEL, 0.006)
		m.box((0.05, 0.12, 0.1), (-0.19, 0.93, 0.05), dark, 0.012)
	with m.mirrored():
		with m.on("LowerLeg.L"):
			around(m, [(0.5, 0.121, 0.084, 0.078, 0.084), (0.4, 0.121, 0.076, 0.079, 0.082), (0.27, 0.121, 0.069, 0.072, 0.076), (0.2, 0.121, 0.066, 0.066, 0.074)], -180, 180, 14, dark, 0.008)
		with m.on("Shoulder.L"):
			m.box((0.13, 0.016, 0.075), (0.155, 1.522, 0.058), dark, 0.006, turn=(0, 0, -9))
			m.trim("light", (0.21, 1.522, 0.058), (0.105, 1.5385, 0.058), 0.012, (0.15, 1, 0), HOT, 0.0012)
		with m.on("Chest"):
			m.sheet([[(0.012, 1.18, 0.182), (0.06, 1.2, 0.178)], [(0.03, 1.3, 0.188), (0.095, 1.33, 0.172)], [(0.05, 1.42, 0.158), (0.125, 1.41, 0.128)]], lining, 0.008)
	with m.on("Chest"):
		around(m, [(1.44, 0, 0.05, 0.122, 0.104), (1.52, 0, 0.048, 0.112, 0.1), (1.585, 0, 0.044, 0.122, 0.112)], 38, 322, 14, coat, 0.01)
		around(m, [(1.45, 0, 0.05, 0.114, 0.097), (1.52, 0, 0.048, 0.104, 0.093), (1.58, 0, 0.044, 0.114, 0.105)], 40, 320, 14, lining, 0.004)
		m.decal("emblem", (0.085, 1.37, 0.1735), 0.04, (0.45, 0.1, 1), colour=coat[1:], off=0.002)
		m.tube(m.curve([(-0.15, 1.5, 0.08), (-0.13, 1.42, 0.165), (-0.075, 1.33, 0.192), (-0.03, 1.36, 0.196)], 5), 0.005, ("steel", 0.72, 0.55, 0.3), 6)
	with m.on("Head"):
		m.loft([ring(1.545, 0.06, 0.066, 0.062), ring(1.59, 0.076, 0.096, 0.08), ring(1.65, 0.09, 0.11, 0.1), ring(1.72, 0.095, 0.112, 0.108), ring(1.78, 0.09, 0.1, 0.1)], dark, soft=50)
		face = [bowed(1.755, 1.0, -58, 58, 9, 0.045, 0.094, 0.118), bowed(1.71, 1.05, -60, 60, 9, 0.045, 0.094, 0.118), bowed(1.67, 1.08, -60, 60, 9, 0.045, 0.092, 0.12), bowed(1.61, 1.02, -56, 56, 9, 0.045, 0.082, 0.118), bowed(1.572, 0.92, -44, 44, 9, 0.045, 0.07, 0.112)]
		m.sheet(face, ("plate", 0.74, 0.71, 0.66), 0.008)
		for side in SIDES:
			m.box((0.034, 0.011, 0.01), (side * 0.036, 1.703, 0.169), BLACK, 0.002, turn=(0, side * 20, side * -8))
			m.trim("light", (side * 0.036 - 0.013, 1.703 + side * 0.0018, 0.1752 - side * 0.0045), (side * 0.036 + 0.013, 1.703 - side * 0.0018, 0.1752 + side * 0.0045), 0.006, (side * 0.36, 0, 1), HOT, 0.002)
		m.trim("slots", (-0.022, 1.615, 0.1745), (0.022, 1.615, 0.1745), 0.02, "z", (0.4, 0.38, 0.36), 0.002)
		# The cap.
		m.loft([ring(1.75, 0.106, 0.118, 0.112, 0.045, 20, 2.1), ring(1.785, 0.108, 0.122, 0.114, 0.045, 20, 2.1)], red, soft=30)
		m.loft([ring(1.785, 0.11, 0.124, 0.116, 0.045, 20, 2.1), ring(1.838, 0.15, 0.158, 0.146, 0.05, 20, 2.1), ring(1.862, 0.142, 0.148, 0.135, 0.048, 20, 2.1), ring(1.868, 0.07, 0.07, 0.07, 0.046, 20, 2.1)], coat, soft=30)
		m.sheet([bowed(1.757, 1.0, -62, 62, 9, 0.045, 0.108, 0.12), bowed(1.742, 1.28, -52, 52, 9, 0.045, 0.108, 0.125), bowed(1.728, 1.46, -40, 40, 9, 0.045, 0.108, 0.124)], BLACK, 0.007)
		m.decal("emblem", (0, 1.812, 0.1935), 0.044, (0, -0.55, 1), colour=coat[1:], off=0.003)
	return m


def sniper():
	"""A hood, a cloak in rags, and one eye."""
	m = Model(65, uv=0.5)
	rags, darker, plate, dark = ("weave", 0.33, 0.295, 0.245), ("weave", 0.25, 0.225, 0.19), ("plate", 0.3, 0.285, 0.26), ("plate", 0.17, 0.17, 0.17)
	suit(m, ("weave", 0.235, 0.225, 0.205))
	limbs(m, plate, dark)
	belt(m, dark, ("weave", 0.27, 0.245, 0.21))
	r = m.random
	with m.on("Chest"):
		m.loft([ring(1.17, 0.156, 0.113, 0.1), ring(1.3, 0.174, 0.122, 0.112), ring(1.4, 0.158, 0.11, 0.112), ring(1.43, 0.13, 0.09, 0.1)], ("web", 0.2, 0.19, 0.17), caps=(False, False))
		m.box((0.15, 0.13, 0.03), (0, 1.32, 0.178), plate, 0.01)
		m.tube(m.curve([(0.14, 1.45, 0.05), (0.09, 1.36, 0.185), (-0.02, 1.24, 0.195), (-0.14, 1.12, 0.12)], 4), 0.015, ("web", 0.28, 0.25, 0.2), 6)
	# The cloak: over the shoulders, and down the back in strips.
	with m.on(lambda p: arm(p) if abs(p[0]) > 0.15 else trunk(p)):
		m.loft([ring(1.545, 0.105, 0.1, 0.098, 0.046), ring(1.5, 0.15, 0.125, 0.13, 0.05), ring(1.475, 0.205, 0.14, 0.142, 0.052), ring(1.41, 0.228, 0.15, 0.152, 0.052), ring(1.335, 0.215, 0.156, 0.156, 0.052)], rags, soft=70, caps=(False, False))
	for k in range(15):
		a = math.radians(98 + k * 11.7)
		wide = 0.05 + r.uniform(-0.006, 0.014)
		low = r.uniform(0.5, 0.78)
		out, side = Vector((math.sin(a), 0, math.cos(a))), Vector((math.cos(a), 0, -math.sin(a)))
		grid = []
		for t in np.linspace(0, 1, 6):
			y = 1.36 + (low - 1.36) * t
			far = Vector((out.x * (0.2 + 0.03 * t), y, 0.05 + out.z * (0.155 + 0.05 * t))) + out * 0.01 * math.sin(k * 2.1 + t * 5)
			narrow = 1.0 if t < 0.9 else r.uniform(0.2, 0.7)
			grid.append([far - side * wide * narrow, far + side * wide * narrow])
		with m.on(lambda p: skirt(p) if p[1] < 0.99 else trunk(p)):
			m.sheet(grid, rags if k % 3 else darker, 0.004)
	for k in range(34):
		a, y = r.uniform(0, math.tau), r.uniform(1.36, 1.5)
		reach = 1.0 + (1.5 - y) * 0.5
		at = Vector((math.sin(a) * 0.205 * reach, y, 0.052 + math.cos(a) * 0.145 * reach))
		out = Vector((math.sin(a), -0.6, math.cos(a))).normalized()
		side = Vector((math.cos(a), 0, -math.sin(a))) * r.uniform(0.01, 0.022)
		tip = at + out * 0.03 + Vector((0, -r.uniform(0.07, 0.15), 0))
		with m.on(lambda p: arm(p) if abs(p[0]) > 0.15 else trunk(p)):
			m.sheet([[at - side, at + side], [(at + tip) / 2 + out * 0.012 - side * 0.9, (at + tip) / 2 + out * 0.012 + side * 0.9], [tip - side * 0.25, tip + side * 0.25]], rags if k % 2 else darker, 0.003)
	with m.on("Head"):
		m.loft([ring(1.545, 0.062, 0.072, 0.062), ring(1.6, 0.086, 0.112, 0.085), ring(1.68, 0.097, 0.122, 0.105), ring(1.76, 0.092, 0.11, 0.1)], dark, soft=40)
		m.cyl(0.036, 0.05, (0.026, 1.692, 0.178), BLACK, axis=(0.1, 0, 1), sides=16, bevel=0.005, hole=0.029, deep=0.01)
		m.decal("lamp", (0.0285, 1.692, 0.1925), 0.058, (0.1, 0, 1), colour=HOT, off=0.002)
		m.cyl(0.014, 0.03, (-0.036, 1.7, 0.168), BLACK, axis=(-0.2, 0, 1), sides=10, bevel=0.003, hole=0.01, deep=0.006)
		m.prism([(0.12, 1.65), (0.178, 1.635), (0.18, 1.585), (0.12, 1.565)], 0.08, (0, 0, 0), plate, 0.012)
		# The hood: open in front, deep enough to keep the face dark.
		grid = []
		for t in np.linspace(0, 1, 8):
			z, wide, top, low = 0.178 - 0.275 * t, (0.116, 0.126, 0.131, 0.13, 0.124, 0.108, 0.078, 0.03)[round(t * 7)], (1.838, 1.868, 1.885, 1.887, 1.876, 1.848, 1.8, 1.73)[round(t * 7)], 1.53 + 0.02 * t
			middle = 1.71 - 0.02 * t
			grid.append([(math.sin(a) * wide * (1.0 if math.cos(a) > 0 else 0.92), middle + math.cos(a) * ((top - middle) if math.cos(a) > 0 else (middle - low)), z) for a in np.linspace(math.radians(-148), math.radians(148), 13)])
		m.sheet(grid, rags, 0.008, soft=70)
		m.tube([Vector(p) + Vector((0, 0, 0.002)) for p in grid[0]], 0.0085, darker, 6)
	return m


LOOKS = {"swat": ghost, "looks/ash": ammo_box, "looks/kite": antennas, "looks/vega": rifle_case, "looks/vest": vest,
	"looks/guard": guard, "looks/guard_2": lambda: guard(True), "looks/heavy": heavy, "looks/officer": officer, "looks/sniper": sniper}

began = time.time()
skeleton = Skeleton()
for name in WHICH or LOOKS:
	model = LOOKS[name]()
	model.shade(reach=0.09, rays=24, least=0.4, off=0.0015)
	print(name, *model.write(ROOT / f"characters/{name}.glb", skeleton))
print(f"{time.time() - began:.1f} s")
