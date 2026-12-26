"""Build the props that no downloaded pack has, out of simple shapes.

python3 tools/make_props.py world/props           all of them
python3 tools/make_props.py world/props drone     only some

Sizes are in metres, y is up, the front faces -Z, and each prop stands on the middle of its base. Parts that spin
are a second mesh node, whose origin is where they spin.
"""
import math
import pathlib
import sys

from prepare_prop import face_normal, flat, measure, pack

OLIVE, DARK_OLIVE = (0.29, 0.31, 0.2), (0.21, 0.23, 0.15)
STEEL, DARK_STEEL, BLACK = (0.33, 0.36, 0.38), (0.21, 0.23, 0.24), (0.1, 0.1, 0.11)
CONCRETE, RUST, SAND = (0.45, 0.45, 0.43), (0.42, 0.24, 0.16), (0.55, 0.48, 0.36)
WOOD, GLASS, RED, LAMP = (0.34, 0.26, 0.17), (0.16, 0.24, 0.28), (0.45, 0.11, 0.09), (0.85, 0.82, 0.66)
TYRE, PALE = (0.09, 0.09, 0.09), (0.55, 0.56, 0.54)


def solid(faces, colour):
	"""The triangles of a convex shape, turned so that every face looks outwards."""
	points = [p for face in faces for p in face]
	centre = [sum(p[i] for p in points) / len(points) for i in range(3)]
	triangles = []
	for face in faces:
		for k in range(1, len(face) - 1):
			three = (face[0], face[k], face[k + 1])
			normal = face_normal(*three)
			if sum(normal[i] * (three[0][i] - centre[i]) for i in range(3)) < 0:
				three = (three[0], three[2], three[1])
			triangles.append(flat(three, colour + (1.0,)))
	return triangles


def loft(a, b, colour):
	"""The solid between two rings with the same number of corners."""
	n = len(a)
	return solid([a, b] + [[a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]] for i in range(n)], colour)


def box(x, y, z, w, h, d, colour):
	"""A box around the point (x, y, z)."""
	ring = lambda side: [(x + side * w / 2, y + u * h / 2, z + v * d / 2) for u, v in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
	return loft(ring(-1), ring(1), colour)


def side(profile, width, colour, x=0.0, top=None):
	"""A side view, as (z, y) points, made `width` wide. `top` narrows the points at the profile's greatest height."""
	highest = max(y for _, y in profile)
	ring = lambda s: [(x + s * (top if top and y == highest else width) / 2, y, z) for z, y in profile]
	return loft(ring(-1), ring(1), colour)


def tube(a, b, radius, colour, sides=8, end=None):
	"""A cylinder from a to b, or a cone when the end has another radius."""
	axis = [b[i] - a[i] for i in range(3)]
	length = math.hypot(*axis)
	axis = [v / length for v in axis]
	other = (1, 0, 0) if abs(axis[0]) < 0.9 else (0, 1, 0)
	cross = lambda u, v: (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
	u = cross(axis, other)
	u = [v / math.hypot(*u) for v in u]
	v = cross(axis, u)
	def ring(centre, r):
		return [tuple(centre[i] + r * (u[i] * math.cos(t) + v[i] * math.sin(t)) for i in range(3))
			for t in (2 * math.pi * (k + 0.5) / sides for k in range(sides))]
	return loft(ring(a, radius), ring(b, radius if end is None else end), colour)


def dish(centre, radius, depth, tilt, colour, sides=12):
	"""A bowl with both faces, opening towards -Z and tilted up by `tilt` degrees."""
	cos, sin = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
	def at(r, t):
		x, y, z = r * math.cos(t), r * math.sin(t), -depth * (r / radius) ** 2
		return (centre[0] + x, centre[1] + y * cos - z * sin, centre[2] + y * sin + z * cos)
	triangles = []
	for k in range(sides):
		t0, t1 = (2 * math.pi * i / sides for i in (k, k + 1))
		for r0, r1 in ((0.0, radius * 0.55), (radius * 0.55, radius)):
			for three in ((at(r0, t0), at(r1, t0), at(r1, t1)), (at(r0, t0), at(r1, t1), at(r0, t1))):
				if three[0] == three[2]:
					continue
				triangles.append(flat(three, colour + (1.0,)))
				triangles.append(flat(three[::-1], tuple(v * 0.7 for v in colour) + (1.0,)))
	return triangles


def wheel(x, z, radius, width):
	return (tube((x - width / 2, radius, z), (x + width / 2, radius, z), radius, TYRE, 10)
		+ tube((x - width / 2 - 0.01, radius, z), (x + width / 2 + 0.01, radius, z), radius * 0.45, DARK_STEEL, 8))


def truck():
	parts = side([(-3.5, 0.9), (-3.5, 1.75), (-2.75, 1.85), (-2.75, 0.9)], 2.0, OLIVE)  # bonnet
	parts += side([(-2.75, 0.9), (-2.75, 2.0), (-2.45, 2.85), (-1.25, 2.85), (-1.25, 0.9)], 2.4, OLIVE, top=2.2)  # cab
	parts += side([(-2.74, 2.07), (-2.47, 2.75), (-2.44, 2.74), (-2.71, 2.06)], 2.0, GLASS)
	for x in (-1.19, 1.19):
		parts += box(x, 2.3, -1.85, 0.04, 0.55, 0.9, GLASS)
		parts += box(x * 0.83, 1.35, -3.52, 0.28, 0.22, 0.05, LAMP)
	parts += box(0, 1.35, -3.52, 1.1, 0.5, 0.05, BLACK)
	parts += box(0, 0.85, -3.5, 2.5, 0.28, 0.2, DARK_STEEL)
	parts += box(0, 0.85, 0.2, 1.0, 0.25, 6.4, BLACK)  # chassis
	parts += box(0, 1.2, 1.2, 2.5, 0.15, 4.6, DARK_OLIVE)  # bed
	for x in (-1.21, 1.21):
		parts += box(x, 1.6, 1.2, 0.08, 0.65, 4.6, OLIVE)
	parts += box(0, 1.6, 3.46, 2.5, 0.65, 0.08, OLIVE)
	cover = [(-1.22, 1.9), (-1.22, 2.75), (-0.8, 3.15), (0.8, 3.15), (1.22, 2.75), (1.22, 1.9)]
	parts += loft([(x, y, -1.05) for x, y in cover], [(x, y, 3.4) for x, y in cover], (0.33, 0.33, 0.23))
	for z in (-1.0, 0.45, 1.9, 3.35):
		ribs = [(x * 1.02, y + 0.02 if y > 2 else y) for x, y in cover]
		parts += loft([(x, y, z - 0.05) for x, y in ribs], [(x, y, z + 0.05) for x, y in ribs], DARK_OLIVE)
	for x in (-1.1, 1.1):
		for z in (-2.7, 1.2, 2.55):
			parts += wheel(x, z, 0.6, 0.42)
		parts += box(x, 1.25, -2.7, 0.45, 0.12, 1.4, DARK_OLIVE)  # mudguards
		parts += tube((x * 0.85, 0.85, -0.9), (x * 0.85, 0.85, 0.2), 0.32, DARK_OLIVE)  # fuel tanks
	return {"truck": parts}


def helicopter():
	body = side([(-4.2, 1.0), (-4.3, 1.45), (-3.2, 2.15), (-1.9, 2.65), (1.2, 2.65), (2.2, 2.1), (1.6, 0.85), (-3.3, 0.7)], 2.2, OLIVE, top=1.6)
	body += side([(-4.22, 1.55), (-3.22, 2.17), (-1.95, 2.62), (-2.0, 1.75), (-3.6, 1.5)], 1.75, GLASS)
	for x in (-1.11, 1.11):
		for z in (-0.95, 0.15):
			body += box(x, 1.95, z, 0.03, 0.55, 0.8, GLASS)
		body += box(x, 1.45, -0.4, 0.02, 1.6, 0.05, DARK_OLIVE)  # door edge
		body += box(x * 1.0, 0.08, -1.0, 0.12, 0.12, 4.4, DARK_STEEL)  # skids
		for z in (-2.3, 0.4):
			body += tube((x, 0.1, z), (x * 0.65, 0.95, z), 0.07, DARK_STEEL, 6)
	body += side([(-1.3, 2.6), (-0.9, 3.15), (1.0, 3.15), (1.8, 2.45)], 1.3, DARK_OLIVE, top=0.9)  # engine
	body += tube((0, 3.1, -0.3), (0, 3.55, -0.3), 0.12, DARK_STEEL, 8)  # mast
	body += tube((0, 1.9, 1.6), (0, 2.25, 6.4), 0.55, OLIVE, 8, 0.16)  # tail boom
	body += side([(5.7, 2.2), (6.55, 3.55), (7.0, 3.55), (6.6, 2.1)], 0.14, DARK_OLIVE)  # fin
	body += box(0, 2.15, 5.4, 2.2, 0.08, 0.45, DARK_OLIVE)  # tailplane
	body += tube((0.08, 2.75, 6.55), (0.28, 2.75, 6.55), 0.1, BLACK, 6)
	for angle in (20, 110):
		c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
		body += tube((0.24, 2.75 - 0.75 * s, 6.55 - 0.75 * c), (0.24, 2.75 + 0.75 * s, 6.55 + 0.75 * c), 0.06, BLACK, 4)
	hub = (0, 3.6, -0.3)
	rotor = tube((0, 3.52, -0.3), (0, 3.7, -0.3), 0.24, DARK_STEEL, 8)
	rotor += box(0, 3.62, -0.3, 11.0, 0.05, 0.36, BLACK)
	rotor += box(0, 3.62, -0.3, 0.36, 0.05, 11.0, BLACK)
	return {"helicopter": body, "Rotor": rotor}, {"Rotor": hub}


def drone():
	body = box(0, 0.11, 0, 0.16, 0.07, 0.2, DARK_STEEL) + box(0, 0.155, 0.01, 0.1, 0.025, 0.12, BLACK)
	body += box(0, 0.06, -0.08, 0.07, 0.06, 0.06, BLACK) + tube((0, 0.06, -0.11), (0, 0.06, -0.13), 0.02, GLASS, 8)
	rotors = []
	for x in (-0.17, 0.17):
		for z in (-0.17, 0.17):
			body += tube((0, 0.11, 0), (x, 0.12, z), 0.013, STEEL, 4)
			body += tube((x, 0.095, z), (x, 0.145, z), 0.028, BLACK, 8)
			body += tube((x, 0.0, z), (x, 0.1, z), 0.008, DARK_STEEL, 4)
			rotors += box(x, 0.157, z, 0.16, 0.006, 0.025, PALE) + tube((x, 0.145, z), (x, 0.167, z), 0.01, BLACK, 6)
	return {"drone": body, "Rotors": rotors}, {"Rotors": (0, 0.157, 0)}


def generator():
	parts = box(0, 0.08, 0, 2.0, 0.16, 1.0, BLACK)  # skid
	parts += box(-0.35, 0.73, 0, 1.2, 1.14, 0.94, OLIVE) + box(-0.35, 1.33, 0, 1.26, 0.07, 1.0, DARK_OLIVE)
	for z in (-0.48, 0.48):
		for k in range(5):
			parts += box(-0.75 + k * 0.14, 0.75, z, 0.07, 0.7, 0.02, BLACK)
		parts += box(0.0, 0.95, z, 0.34, 0.3, 0.03, PALE) + box(0.0, 0.65, z, 0.1, 0.06, 0.04, RED)
	parts += tube((0.35, 0.55, 0), (0.95, 0.55, 0), 0.36, STEEL, 10) + box(0.62, 0.22, 0, 0.55, 0.16, 0.6, DARK_STEEL)
	parts += tube((-0.6, 1.3, 0.2), (-0.6, 1.5, 0.2), 0.07, RUST, 8)
	return {"generator": parts}


def alarm_box():
	parts = box(0, 0.2, 0.06, 0.34, 0.4, 0.03, DARK_STEEL) + box(0, 0.18, 0, 0.3, 0.32, 0.1, RED)
	parts += tube((0, 0.19, -0.05), (0, 0.19, -0.085), 0.075, PALE, 10) + tube((0, 0.19, -0.085), (0, 0.19, -0.1), 0.035, BLACK, 8)
	parts += tube((0, 0.34, 0), (0, 0.42, 0), 0.05, (0.75, 0.35, 0.08), 8, 0.03)
	return {"alarm_box": parts}


def siren_pole():
	parts = box(0, 0.08, 0, 0.5, 0.16, 0.5, CONCRETE) + tube((0, 0.1, 0), (0, 4.2, 0), 0.08, STEEL)
	for z, y in ((-1, 3.95), (1, 3.55)):
		parts += tube((0, y, z * 0.08), (0, y, z * 0.55), 0.07, RUST, 10, 0.27)
		parts += tube((0, y, z * 0.55), (0, y, z * 0.57), 0.21, BLACK, 10)
	parts += tube((0, 4.2, 0), (0, 4.4, 0), 0.1, RED, 8, 0.05) + box(0, 1.4, -0.1, 0.24, 0.34, 0.14, DARK_STEEL)
	return {"siren_pole": parts}


def floodlight():
	parts = box(0, 0.1, 0, 0.7, 0.2, 0.7, CONCRETE) + tube((0, 0.1, 0), (0, 4.8, 0), 0.09, STEEL, 8, 0.065)
	parts += box(0, 4.75, 0, 1.1, 0.08, 0.08, DARK_STEEL)
	for x in (-0.38, 0.38):
		parts += side([(-0.2, 4.72), (-0.15, 5.05), (0.12, 5.0), (0.12, 4.78)], 0.5, DARK_STEEL, x=x)
		parts += side([(-0.215, 4.76), (-0.172, 5.0), (-0.16, 5.0), (-0.203, 4.76)], 0.42, LAMP, x=x)
	return {"floodlight": parts}


def radar_dish():
	parts = box(0, 0.2, 0, 1.8, 0.4, 1.8, CONCRETE) + tube((0, 0.4, 0), (0, 1.8, 0), 0.4, OLIVE, 10, 0.26)
	parts += box(0, 1.95, 0.05, 0.8, 0.35, 0.5, DARK_OLIVE) + tube((0, 2.0, 0.2), (0, 2.6, -0.05), 0.12, DARK_STEEL, 6)
	parts += dish((0, 2.75, -0.05), 1.5, 0.45, 25, PALE)
	feed = (0, 3.22, -1.05)
	for x, y in ((-1.2, 2.2), (1.2, 2.2), (0, 3.85)):
		parts += tube((x, y, -0.35 if y < 3 else -0.95), feed, 0.025, DARK_STEEL, 4)
	parts += box(*feed, 0.16, 0.16, 0.2, DARK_STEEL)
	return {"radar_dish": parts}


def mortar():
	parts = tube((0, 0, 0.3), (0, 0.06, 0.3), 0.32, DARK_OLIVE, 10)
	parts += tube((0, 0.07, 0.3), (0, 1.05, -0.3), 0.075, OLIVE, 10) + tube((0, 0.99, -0.263), (0, 1.07, -0.312), 0.09, DARK_STEEL, 10)
	for x in (-0.35, 0.35):
		parts += tube((0, 0.66, -0.06), (x, 0.0, -0.45), 0.025, DARK_STEEL, 5)
	parts += box(0, 0.66, -0.065, 0.2, 0.08, 0.14, BLACK)
	return {"mortar": parts}


def breaching_charge():
	parts = box(0, 0.02, 0, 0.25, 0.04, 0.16, (0.42, 0.37, 0.24))
	for x in (-0.07, 0.07):
		parts += box(x, 0.022, 0, 0.022, 0.048, 0.166, BLACK)
	parts += box(0, 0.05, 0, 0.07, 0.025, 0.06, DARK_OLIVE) + box(0.018, 0.066, -0.012, 0.012, 0.008, 0.012, (0.9, 0.12, 0.08))
	parts += tube((-0.02, 0.055, 0), (-0.09, 0.045, 0.05), 0.004, RED, 4) + tube((0.02, 0.055, 0), (0.09, 0.045, 0.05), 0.004, LAMP, 4)
	return {"breaching_charge": parts}


def intel_case():
	parts = box(0, 0.025, 0, 0.42, 0.05, 0.3, DARK_STEEL) + box(0, 0.052, -0.05, 0.36, 0.006, 0.14, BLACK)
	parts += side([(0.13, 0.05), (0.21, 0.32), (0.235, 0.312), (0.155, 0.045)], 0.42, DARK_STEEL)
	parts += side([(0.135, 0.075), (0.2, 0.295), (0.204, 0.293), (0.139, 0.073)], 0.36, (0.3, 0.55, 0.45))
	for x in (-0.19, 0.19):
		parts += box(x, 0.027, -0.14, 0.05, 0.058, 0.03, RUST)
	return {"intel_case": parts}


def computer():
	parts = box(-0.05, 0.015, 0.05, 0.22, 0.03, 0.18, BLACK) + box(-0.05, 0.11, 0.08, 0.06, 0.18, 0.04, BLACK)
	parts += box(-0.05, 0.3, 0.06, 0.54, 0.34, 0.04, DARK_STEEL) + box(-0.05, 0.3, 0.037, 0.48, 0.28, 0.008, (0.25, 0.45, 0.42))
	parts += box(-0.05, 0.012, -0.18, 0.42, 0.024, 0.15, DARK_STEEL) + box(-0.05, 0.027, -0.18, 0.38, 0.008, 0.11, BLACK)
	parts += box(0.34, 0.2, 0.03, 0.17, 0.4, 0.38, DARK_STEEL) + box(0.34, 0.31, -0.163, 0.1, 0.02, 0.01, (0.4, 0.8, 0.4))
	return {"computer": parts}


def table():
	parts = box(0, 0.73, 0, 1.6, 0.05, 0.8, WOOD)
	for x in (-0.72, 0.72):
		for z in (-0.32, 0.32):
			parts += box(x, 0.355, z, 0.07, 0.71, 0.07, DARK_STEEL)
		parts += box(x, 0.2, 0, 0.04, 0.04, 0.64, DARK_STEEL)
	return {"table": parts}


def crate_2():
	parts = box(0, 0.24, 0, 1.2, 0.48, 0.55, OLIVE) + box(0, 0.515, 0, 1.24, 0.07, 0.59, DARK_OLIVE)
	for x in (-0.45, 0.45):
		parts += box(x, 0.25, 0, 0.08, 0.5, 0.58, DARK_OLIVE) + box(x * 0.6, 0.36, -0.285, 0.07, 0.14, 0.03, DARK_STEEL)
	parts += box(0, 0.24, -0.278, 0.26, 0.12, 0.008, SAND)
	for x in (-0.61, 0.61):
		parts += box(x, 0.32, 0, 0.04, 0.06, 0.24, BLACK)
	return {"crate_2": parts}


def water_tank():
	parts = []
	for x in (-0.7, 0.7):
		for z in (-0.7, 0.7):
			parts += box(x, 0.55, z, 0.14, 1.1, 0.14, DARK_STEEL)
		parts += tube((x, 0.1, -0.7), (x, 1.05, 0.7), 0.035, DARK_STEEL, 4)
	parts += box(0, 1.14, 0, 1.75, 0.1, 1.75, STEEL)
	parts += tube((0, 1.19, 0), (0, 2.85, 0), 0.95, (0.43, 0.45, 0.42), 12)
	for y in (1.45, 2.55):
		parts += tube((0, y, 0), (0, y + 0.08, 0), 0.975, RUST, 12)
	parts += tube((0, 2.85, 0), (0, 3.1, 0), 0.97, DARK_STEEL, 12, 0.15) + tube((0, 0, 0), (0, 1.15, 0), 0.07, RUST, 6)
	return {"water_tank": parts}


def antenna_2():
	parts = box(0, 0.08, 0, 0.6, 0.16, 0.6, CONCRETE) + tube((0, 0.1, 0), (0, 5.0, 0), 0.06, STEEL, 6, 0.035)
	for y, width in ((3.6, 1.2), (4.1, 0.9), (4.6, 0.6)):
		parts += box(0, y, 0, width, 0.035, 0.035, DARK_STEEL)
		for x in (-width / 2, width / 2):
			parts += box(x, y + 0.12, 0, 0.03, 0.3, 0.03, DARK_STEEL)
	for x, z in ((-1.0, -0.6), (1.0, -0.6), (0, 1.1)):
		parts += tube((x, 0, z), (0, 3.0, 0), 0.012, BLACK, 3)
	parts += tube((0, 5.0, 0), (0, 5.12, 0), 0.04, RED, 6)
	return {"antenna_2": parts}


def tuft(height, spread, colour, turn):
	"""Ten bent blades, both sides. Their normals point up, so grass is lit like the ground and never turns black."""
	triangles = []
	for k in range(10):
		angle = turn + k * 2.4  # the golden angle, so the blades never line up
		out, across = (math.cos(angle), math.sin(angle)), (-math.sin(angle), math.cos(angle))
		tall = height * (1.0 if k == 0 else 0.6 + 0.4 * (k * 0.37 % 1.0))
		at = lambda far, y, wide: (out[0] * far * spread + across[0] * wide, y * tall, out[1] * far * spread + across[1] * wide)
		a, b = at(0.15, 0, -0.025), at(0.15, 0, 0.025)
		c, d, tip = at(0.45, 0.65, 0.016), at(0.45, 0.65, -0.016), at(1.0, 1.0, 0)
		shade = tuple(v * (0.85 + 0.3 * (k * 0.61 % 1.0)) for v in colour) + (1.0,)
		for three in ((a, b, c), (a, c, d), (d, c, tip)):
			for face in (three, three[::-1]):
				triangles.append(tuple((point, (0.0, 1.0, 0.0), shade) for point in face))
	return triangles


def grass_1():
	return {"grass_1": tuft(0.85, 0.35, (0.27, 0.32, 0.17), 0.0)}


def grass_2():
	return {"grass_2": tuft(0.6, 0.4, (0.38, 0.36, 0.2), 1.1)}


# Weapon parts point along -Z, like the weapons.

def suppressor():
	parts = tube((0, 0.022, 0.09), (0, 0.022, -0.09), 0.022, BLACK, 10)
	parts += tube((0, 0.022, 0.09), (0, 0.022, 0.065), 0.0235, DARK_STEEL, 10)
	parts += tube((0, 0.022, -0.09), (0, 0.022, -0.092), 0.008, STEEL, 8)
	return {"suppressor": parts}


def red_dot():
	parts = box(0, 0.008, 0, 0.032, 0.016, 0.07, BLACK) + box(0, 0.022, 0.012, 0.042, 0.014, 0.04, DARK_STEEL)
	for x in (-0.019, 0.019):
		parts += box(x, 0.046, -0.015, 0.005, 0.038, 0.024, DARK_STEEL)
	parts += box(0, 0.067, -0.015, 0.043, 0.005, 0.024, DARK_STEEL)
	parts += box(0, 0.044, -0.016, 0.004, 0.004, 0.002, (1.0, 0.15, 0.1))  # the dot; the window stays open
	return {"red_dot": parts}


def foregrip():
	parts = box(0, 0.095, 0, 0.032, 0.014, 0.07, DARK_STEEL)
	parts += tube((0, 0.0, 0.008), (0, 0.09, 0), 0.018, BLACK, 8, 0.016)
	for y in (0.02, 0.04, 0.06):
		parts += tube((0, y, 0.006), (0, y + 0.007, 0.0055), 0.0195, DARK_STEEL, 8)
	return {"foregrip": parts}


def grenade_launcher():
	parts = tube((0, 0.05, 0.02), (0, 0.05, -0.17), 0.033, DARK_STEEL, 10) + tube((0, 0.05, -0.17), (0, 0.05, -0.172), 0.022, BLACK, 10)
	parts += box(0, 0.055, 0.065, 0.055, 0.06, 0.09, BLACK) + box(0, 0.092, -0.02, 0.028, 0.02, 0.2, BLACK)
	parts += side([(0.07, 0.03), (0.095, 0.0), (0.125, 0.0), (0.11, 0.03)], 0.028, BLACK)  # grip
	parts += box(0, 0.012, 0.055, 0.01, 0.008, 0.05, BLACK)
	return {"grenade_launcher": parts}


PROPS = [truck, helicopter, drone, generator, alarm_box, siren_pole, floodlight, radar_dish, mortar, breaching_charge,
	intel_case, computer, table, crate_2, water_tank, antenna_2,
	grass_1, grass_2, suppressor, red_dot, foregrip, grenade_launcher]


def main() -> None:
	if len(sys.argv) < 2:
		sys.exit(__doc__)
	folder, wanted = pathlib.Path(sys.argv[1]), sys.argv[2:]
	for make in PROPS:
		name = make.__name__
		if wanted and name not in wanted:
			continue
		built = make()
		meshes, pivots = built if isinstance(built, tuple) else (built, {})
		everything = [t for triangles in meshes.values() for t in triangles]
		lowest = min(p[1] for t in everything for p, _, _ in t)
		assert abs(lowest) < 0.03, f"{name} does not stand on the ground: {lowest:.3f}"
		(folder / f"{name}.glb").write_bytes(pack(meshes, pivots))
		print(f"{name}: " + " x ".join(f"{v:.2f}" for v in measure(everything)) + f" m, {len(everything)} triangles"
			+ "".join(f", {part} spins at {pivot}" for part, pivot in pivots.items()))


if __name__ == "__main__":
	main()
