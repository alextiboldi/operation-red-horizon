"""Builds the dead trees, thorns and rocks in world/props/. Runs inside Blender, see docs/art.md."""
import importlib
import math
import pathlib
import random
import sys
import time

import bmesh
import numpy as np
from mathutils import Vector, noise

ROOT = pathlib.Path(globals().get("PROJECT", "."))
# What to build, from whoever calls this or from Blender's command line. Nothing means everything.
WHICH = globals().get("WHICH") or (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
sys.path.insert(0, str(ROOT / "tools/blender"))
import kit

importlib.reload(kit)
from kit import Model, X, Y

CHARRED, BONE = (0.25, 0.235, 0.225), (0.56, 0.53, 0.48)
UP = np.array((0.0, 1.0, 0.0))


def limb(m, path, radii, sides, colour, tip=False):
	"""A branch. Its bark runs around and along it without a seam."""
	path = [Vector(p) for p in path]
	repeats = max(1, round(math.tau * max(radii) * 1.6))
	rings, across, along = [], None, 0.0
	for i, p in enumerate(path):
		way = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
		across = way.cross(X if abs(way.x) < 0.9 else Y).normalized() if across is None else (across - way * across.dot(way)).normalized()
		other = way.cross(across)
		along += (p - path[i - 1]).length if i else m.random.random() * 5.0
		ring = []
		for k in range(sides + 1):
			out = across * math.cos(math.tau * k / sides) + other * math.sin(math.tau * k / sides)
			ring.append((p + out * radii[i], out, (k / sides * repeats, along)))
		rings.append(ring)
	corners = []
	for a, b in zip(rings, rings[1:]):
		for k in range(sides):
			corners += [a[k], a[k + 1], b[k + 1], a[k], b[k + 1], b[k]]
	put(m, corners, ("bark", *colour))


def put(m, corners, paint):
	p, n, uv = (np.array([c[i][:] for c in corners], dtype=float) for i in range(3))
	m.nodes[m.now].append((p, n, uv, paint, None))


BOUGH, TWIGS, BRAMBLE, GRASS = range(4)


def card(m, start, along, across, picture, colour, normal, sag=0.0, pieces=1):
	"""A cut-out from look/leaves.webp, growing from the middle of its near side. `normal` gives each corner its light:
	that of the crown it's in, so nothing turns black. It bends down at its end."""
	start, along, across = Vector(start), Vector(along), Vector(across)

	def corner(s, t):
		u, v = (s, t) if picture < 2 else (t, 1.0 - s)
		p = start + along * s + across * (t - 0.5) - Y * sag * s * s
		return p, normal(p), (picture % 2 * 0.5 + 0.004 + 0.492 * u - 1.0, picture // 2 * 0.5 + 0.004 + 0.492 * v)

	shade = m.random.uniform(0.8, 1.15)
	for k in range(pieces):
		a, b, c, d = corner(k / pieces, 0), corner((k + 1) / pieces, 0), corner((k + 1) / pieces, 1), corner(k / pieces, 1)
		put(m, [a, b, c, a, c, d], ("leaf", *(v * shade for v in colour)))


def sways(m, height, much=0.5):
	m.sway = lambda p, kind: np.clip(much * (np.maximum(p[:, 1], 0.0) / height) ** 2 + (0.12 if kind == "leaf" else 0.0), 0.0, 1.0)


def along(path, t):
	at = min(max(t, 0.0), 0.9999) * (len(path) - 1)
	return path[int(at)].lerp(path[int(at) + 1], at % 1.0)


def spruce(seed, height, spread, branches, needles=(0.4, 0.34, 0.25)):
	"""Burnt, but still standing."""
	m = Model(seed)
	r = m.random
	lean, bend = Vector((r.gauss(0, 0.03), 0, r.gauss(0, 0.03))), Vector((r.gauss(0, 0.012), 0, r.gauss(0, 0.012)))
	trunk = [Vector((0, height * t, 0)) + lean * height * t + bend * height * math.sin(t * 5.0) for t in (0.0, 0.035, 0.16, 0.34, 0.54, 0.76, 1.0)]
	limb(m, trunk, [0.36, 0.25, 0.215, 0.175, 0.125, 0.07, 0.012], 7, CHARRED)
	for k in range(4):
		turn = k * 1.57 + r.random()
		out = Vector((math.cos(turn), 0, math.sin(turn)))
		limb(m, [Y * 0.32 + out * 0.16, out * 0.42 + Y * 0.06, out * 0.75 - Y * 0.08], [0.1, 0.07, 0.02], 4, CHARRED)
	light = lambda p: (Vector((p.x, 0, p.z)) * (1.3 / spread) + Y * 0.75).normalized()
	for k in range(branches):
		t = 0.15 + 0.8 * ((k + 0.5) / branches) ** 0.9
		turn = k * 2.39996 + r.gauss(0, 0.3)
		out = Vector((math.cos(turn), 0, math.sin(turn)))
		side = Vector((-out.z, 0, out.x))
		long = (spread * (1.0 - t) ** 0.8 + 0.45) * r.choice((0.45, 0.75, 0.9, 1.0, 1.0)) * r.uniform(0.85, 1.05)
		start, rise = along(trunk, t), r.uniform(-0.02, 0.22)
		way = out * long + Y * long * rise
		sag = long * r.uniform(0.3, 0.55)
		is_bare = t < 0.42 and r.random() < 0.45
		if t < 0.62:
			reach = 1.0 if is_bare else 0.62
			base = 0.02 + 0.034 * (1.0 - t)
			limb(m, [start + way * s * reach - Y * sag * (s * reach) ** 2 for s in (0.0, 0.5, 1.0)], [base, base * 0.6, 0.007], 3, CHARRED)
		if not is_bare:
			card(m, start, way * 1.08, side * long * 0.95 + Y * r.uniform(-0.25, 0.25) * long, BOUGH, needles, light, sag, 2)
			card(m, start - Y * 0.03, way * 1.02, (Y + side * r.uniform(-0.5, 0.5)) * long * 0.62, BOUGH, needles, light, sag, 2)
	for k in range(3):
		side = Vector((math.cos(k * 1.05), 0, math.sin(k * 1.05)))
		card(m, along(trunk, 0.8), Y * height * 0.215, side * 0.9, BOUGH, needles, light)
	sways(m, height)
	return m


def broadleaf(seed, height, spread, fork, colour=BONE, shreds=0.0):
	"""A crown of bare branches."""
	m = Model(seed)
	r = m.random

	def light(p):
		return (Vector((p.x, max(p.y - height * 0.45, 0.0), p.z)) * (1.6 / height) + Y * 0.4).normalized()

	def grow(start, way, long, thick, level):
		steps = 4 if level == 0 else 3 if level == 1 else 2
		path, at, now = [start], start.copy(), way.normalized()
		for _ in range(steps):
			now = (now + Vector((r.gauss(0, 0.17), r.gauss(0.05, 0.1), r.gauss(0, 0.17)))).normalized()
			at = at + now * long / steps
			path.append(at)
		end = thick * (0.62 if level < 2 else 0.3)
		limb(m, path, [thick * (1 - i / steps) + end * i / steps for i in range(steps + 1)], (7, 5, 4)[level], colour)
		if level == 2:
			for k in range(3):
				from_ = along(path, (0.95, 0.55, 0.3)[k])
				angle = r.random() * math.tau
				out = (now + Vector((math.cos(angle), 0.35, math.sin(angle))) * (0.35 + 0.35 * k)).normalized()
				reach = long * r.uniform(1.15, 1.5)
				roll = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1)))
				card(m, from_, out * reach, out.cross(roll).normalized() * reach * 0.95, TWIGS, [v * 0.86 for v in colour], light, reach * 0.12)
				if r.random() < shreds:
					card(m, from_, out * reach * 0.8, out.cross(Y).normalized() * reach * 0.6, BRAMBLE, (0.42, 0.25, 0.14), light)
			return
		turn = r.random() * math.tau
		count = (3, 2)[level] + (r.random() < 0.4)
		for k in range(count):
			angle = turn + k * math.tau / count + r.gauss(0, 0.3)
			out = Vector((math.cos(angle), 0, math.sin(angle)))
			lift = (1.25, 0.75)[level]
			grow(along(path, 1.0 - 0.16 * k * (level > 0)), now * 0.55 + out * (0.55 + 0.25 * level) * spread + Y * lift * 0.6, long * r.uniform(0.8, 1.05), end * r.uniform(0.75, 0.95), level + 1)

	limb(m, [Vector((0, -0.05, 0)), Vector((0, 0.12, 0)), Vector((0, 0.5, 0))], [0.33, 0.235, 0.19], 7, colour)
	for k in range(4):
		turn = k * 1.57 + r.random()
		out = Vector((math.cos(turn), 0, math.sin(turn)))
		limb(m, [Y * 0.24 + out * 0.13, out * 0.4 + Y * 0.04, out * 0.65 - Y * 0.08], [0.08, 0.055, 0.02], 4, colour)
	grow(Vector((0, 0.3, 0)), Vector((r.gauss(0, 0.06), 1, r.gauss(0, 0.06))), height * fork, 0.2, 0)
	stretch(m, (None, height / max(p[0][:, 1].max() for p in m.nodes["Model"]), None))
	sways(m, height)
	return m


def bush(seed, size, height, cards, remains=(0.42, 0.28, 0.2)):
	"""Thorns, as thick as a hedge."""
	m = Model(seed)
	r = m.random
	light = lambda p: (Vector((p.x / size[0], 0, p.z / size[1])) * 0.7 + Y * (0.35 + 0.6 * p.y / height)).normalized()
	for k in range(cards):
		turn = k * 2.39996
		far = 0.0 if k < 3 else r.uniform(0.3, 0.55)
		out = Vector((math.cos(turn) * size[0], 0, math.sin(turn) * size[1]))
		face = turn + r.gauss(0, 0.35) if k >= 3 else k * 1.047
		side = Vector((-math.sin(face), 0, math.cos(face)))
		wide = 2.0 * min(size) * (1.0 if k < 3 else r.uniform(0.62, 0.85))
		tall = height * (1.0 if k < 3 else r.uniform(0.62, 0.95))
		card(m, out * far - Y * 0.03, Y * tall + out * far * 0.35, side * wide, BRAMBLE, remains, light)
	fit(m, (-size[0], None, -size[1]), (size[0], height, size[1]))
	sways(m, height, 0.4)
	return m


def stretch(m, by):
	for name, parts in m.nodes.items():
		m.nodes[name] = [(p * np.array([v or 1.0 for v in by]), n, uv, paint, bone) for p, n, uv, paint, bone in parts]


def fit(m, low, high):
	"""Makes it exactly this big, where a number is given."""
	points = np.concatenate([part[0] for part in m.nodes["Model"]])
	lo, hi = points.min(0), points.max(0)
	move, by = np.zeros(3), np.ones(3)
	for i in range(3):
		if low[i] is not None:
			by[i] = (high[i] - low[i]) / (hi[i] - lo[i])
			move[i] = low[i] - lo[i] * by[i]
		elif high[i] is not None:
			by[i] = high[i] / hi[i]
	for name, parts in m.nodes.items():
		m.nodes[name] = [(p * by + move, n, uv, paint, bone) for p, n, uv, paint, bone in parts]


def log(seed, colour=CHARRED):
	m = Model(seed)
	r = m.random
	path = [Vector((r.gauss(0, 0.02), 0.27 + r.gauss(0, 0.015), z)) for z in np.linspace(-1.46, 1.46, 7)]
	limb(m, path, [0.24, 0.27, 0.265, 0.27, 0.28, 0.285, 0.3], 10, colour)
	for z, way, inner in ((-1.46, -1, 0.24), (1.46, 1, 0.3)):
		ring = [Vector((math.cos(math.tau * k / 10) * inner, 0.27 + math.sin(math.tau * k / 10) * inner, z)) for k in range(10)]
		heart = Vector((0.03, 0.29, z - way * 0.1))
		for k in range(10):
			a, b = ring[k], ring[(k + 1) % 10]
			put(m, [(a, (0, 0.2, way), (0, 0)), (b, (0, 0.2, way), (0.4, 0)), (heart, (0, 0.3, way), (0.2, 0.3))], ("bark", 0.4, 0.29, 0.2))
			if k % 2:
				tip = (a + b) / 2 + Vector((0, 0, way * r.uniform(0.03, 0.12)))
				put(m, [(a, (0, 0.2, way), (0, 0)), (b, (0, 0.2, way), (0.4, 0)), (tip, (0, 0.3, way), (0.2, 0.3))], ("bark", *colour))
	for z, turn, long in ((-0.8, 75, 0.34), (0.1, 110, 0.2), (0.75, 60, 0.28), (0.4, 150, 0.16)):
		out = Vector((math.cos(math.radians(turn)), math.sin(math.radians(turn)), 0.2))
		at = Vector((0, 0.27, z))
		limb(m, [at + out * 0.2, at + out * (0.25 + long * 0.5), at + out * (0.25 + long)], [0.06, 0.04, 0.02], 4, colour)
	for k in range(9):
		z, turn = r.uniform(-1.3, 1.3), math.radians(r.choice((r.uniform(-10, 45), r.uniform(135, 190))))
		out = Vector((math.cos(turn), math.sin(turn), 0))
		at, wide = Vector((0, 0.27, z)) + out * 0.25, r.uniform(0.05, 0.1)
		rim = [at + out * wide * math.sin(a) + Vector((0, 0, wide * math.cos(a))) for a in np.linspace(0, math.pi, 5)]
		for a, b in zip(rim, rim[1:]):
			put(m, [(at + Y * 0.02, (0, 1, 0), (0, 0)), (a, (0, 1, 0), (0.2, 0)), (b, (0, 1, 0), (0.2, 0.1))], ("bark", 0.62, 0.45, 0.27))
	fit(m, (-0.32, 0.0, -1.5), (0.32, 0.84, 1.5))
	sways(m, 1.0, 0.0)
	return m


def stump(seed):
	m = Model(seed)
	r = m.random
	limb(m, [Vector((0, -0.02, 0)), Vector((0, 0.07, 0)), Vector((0, 0.22, 0)), Vector((0.01, 0.36, 0))], [0.42, 0.33, 0.28, 0.27], 11, CHARRED)
	ring = [Vector((math.cos(math.tau * k / 11) * 0.27, 0.36, math.sin(math.tau * k / 11) * 0.27)) for k in range(11)]
	for k in range(11):
		a, b = ring[k], ring[(k + 1) % 11]
		put(m, [(a, (0, 1, 0), (0, 0)), (b, (0, 1, 0), (0.4, 0)), (Vector((0, 0.3, 0)), (0, 1, 0), (0.2, 0.3))], ("bark", 0.42, 0.3, 0.2))
		out = ((a + b) / 2 - Y * 0.36).normalized()
		put(m, [(a, out, (0, 0)), (b, out, (0.4, 0)), ((a + b) / 2 * 0.94 + Y * r.uniform(0.03, 0.14), out, (0.2, 0.3))], ("bark", *CHARRED))
	for k in range(6):
		turn = k * 1.047 + r.gauss(0, 0.25)
		out = Vector((math.cos(turn), 0, math.sin(turn)))
		limb(m, [out * 0.2 + Y * 0.2, out * 0.42 + Y * 0.07, out * 0.7 - Y * 0.05], [0.12, 0.08, 0.02], 5, CHARRED)
	# Tall enough that nobody walks over it.
	fit(m, (-0.55, None, -0.42), (0.55, 0.62, 0.42))
	sways(m, 1.0, 0.0)
	return m


def rock(seed, low, high, pieces, snow=False):
	"""Broken slabs that lean on each other. The first is the biggest."""
	m = Model(seed)
	r = m.random
	corners = []
	for k in range(pieces):
		small = 1.0 if k == 0 else r.uniform(0.42, 0.7)
		size = Vector((r.uniform(0.62, 0.95), 1.0 if k == 0 else r.uniform(0.35, 0.8), r.uniform(0.62, 0.95)))
		bm = bmesh.new()
		for i in range(15):
			p = Vector([r.uniform(-1, 1) for _ in range(3)])
			p = p / max(abs(v) for v in p) * r.uniform(0.86, 1.0)
			narrow = 1.0 - 0.34 * max(p.y, 0.0)
			bm.verts.new((p.x * size.x * small * narrow, p.y * size.y, p.z * size.z * small * narrow))
		hull = bmesh.ops.convex_hull(bm, input=bm.verts[:])
		bmesh.ops.delete(bm, geom=list({v for v in hull["geom_interior"] + hull["geom_unused"] if isinstance(v, bmesh.types.BMVert)}), context="VERTS")
		bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(13), verts=bm.verts[:], edges=bm.edges[:])
		bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.035, segments=1, profile=0.6, affect="EDGES", clamp_overlap=True)
		turn = r.random() * math.tau
		place = Vector((0, 0, 0)) if k == 0 else Vector((math.cos(turn) * 0.62, -0.35, math.sin(turn) * 0.62))
		lean = kit.turned((r.gauss(0, 9), r.uniform(0, 360), r.gauss(0, 9)))
		bm.transform(kit.Matrix.Translation(place) @ lean)
		for _ in range(1 if pieces > 2 else 0):
			long = [e for e in bm.edges if e.calc_length() > 0.62]
			bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
		for v in bm.verts:
			v.co += Vector(noise.noise_vector(v.co * 2.6 + Vector((seed, k, 0)))) * 0.035
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		bm.normal_update()
		layer = bm.loops.layers.float_vector.new("normal")
		Model._smooth(bm, layer, math.cos(math.radians(34)))
		bmesh.ops.triangulate(bm, faces=bm.faces[:])
		for face in bm.faces:
			if all(v.co.y < -0.62 for v in face.verts):
				continue
			for loop in face.loops:
				n = loop[layer].normalized()
				bare = 1.0 if not snow else 1.0 - min(max((n.y - 0.45) / 0.3, 0.0), 1.0)
				corners.append((loop.vert.co.copy(), n, (bare, 0.0)))
		bm.free()
	for p, _, _ in corners:
		p.y = max(p.y, -0.62)
	put(m, corners, ("rock", 0.93, 0.95, 0.99) if snow else ("rock", 0.86, 0.84, 0.81))
	fit(m, low, high)
	m.sway = lambda p, kind: np.zeros(len(p))
	return m


FROST = (0.3, 0.31, 0.33)
PLANTS = {
	"pine_1": lambda: spruce(1, 8.0, 2.4, 25), "pine_2": lambda: spruce(2, 11.0, 2.6, 31), "pine_3": lambda: spruce(3, 10.0, 2.7, 28), "pine_4": lambda: spruce(4, 9.0, 1.5, 26),
	"birch_1": lambda: broadleaf(5, 9.0, 0.85, 0.3), "birch_2": lambda: broadleaf(6, 10.0, 0.7, 0.34), "birch_3": lambda: broadleaf(7, 8.0, 0.65, 0.32),
	"tree_1": lambda: broadleaf(8, 7.0, 1.25, 0.24, (0.36, 0.33, 0.3), 0.4),
	"bush_1": lambda: bush(9, (0.64, 0.82), 1.2, 13), "bush_2": lambda: bush(10, (0.48, 0.48), 0.8, 11), "bush_3": lambda: bush(11, (0.95, 0.93), 1.6, 15, (0.41, 0.3, 0.2)),
	"log": lambda: log(12), "stump": lambda: stump(13),
	"rock_1": lambda: rock(1, (-0.16, 0, -0.28), (0.16, 0.34, 0.28), 1), "rock_2": lambda: rock(2, (-0.44, 0, -0.55), (0.44, 0.68, 0.55), 2),
	"rock_3": lambda: rock(3, (-0.7, 0, -0.7), (0.7, 1.6, 0.7), 3), "rock_4": lambda: rock(4, (-1.06, 0, -1.15), (1.06, 1.94, 1.15), 4), "rock_5": lambda: rock(5, (-0.83, 0, -0.8), (0.83, 3.0, 0.8), 4),
	"alpine/pine_snow_1": lambda: spruce(21, 8.0, 2.4, 25, (0.36, 0.35, 0.31)), "alpine/pine_snow_2": lambda: spruce(22, 11.0, 2.6, 31, (0.36, 0.35, 0.31)),
	"alpine/pine_snow_3": lambda: spruce(23, 10.0, 2.7, 28, (0.36, 0.35, 0.31)), "alpine/pine_snow_4": lambda: spruce(24, 9.0, 1.5, 26, (0.36, 0.35, 0.31)),
	"alpine/bush_snow_1": lambda: bush(25, (0.64, 0.82), 1.2, 13, (0.4, 0.31, 0.25)), "alpine/bush_snow_2": lambda: bush(26, (0.48, 0.48), 0.8, 11, (0.4, 0.31, 0.25)),
	"alpine/log_snow": lambda: log(27, FROST),
	"alpine/rock_snow_3": lambda: rock(33, (-0.7, 0, -0.7), (0.7, 1.6, 0.7), 3, True), "alpine/rock_snow_4": lambda: rock(34, (-1.06, 0, -1.15), (1.06, 1.94, 1.15), 4, True),
	"alpine/rock_snow_5": lambda: rock(35, (-0.83, 0, -0.8), (0.83, 3.0, 0.8), 4, True)}

began = time.time()
for name in WHICH or PLANTS:
	model = PLANTS[name]()
	model.shade(reach=0.9 if "rock" in name else 0.6, ground="rock" in name or "log" in name or "stump" in name, rays=24, least=0.4)
	print(name, *model.write(ROOT / f"world/props/{name}.glb"))
print(f"{time.time() - began:.1f} s")
