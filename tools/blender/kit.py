"""Shapes, paint and baked shade for the models in this folder. Runs inside Blender, see docs/art.md.

Everything is in the game's own terms: metres, y up, and forward is -Z. A model is a set of parts, and each part gets
round edges, its place on the shared textures (look/kit), and a paint. A paint is ("plate", r, g, b), in sRGB like the
game's colours. The layers are the ones in textures.py, in the same order as in world/solid.gd.
"""
import json
import math
import random
import struct
from contextlib import contextmanager

import bmesh
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

# Name: the layer, how many metres it covers, and for a quarter of the cloth layer its corner and what repeats in it.
KINDS = {
	"concrete": (0, 3.0), "slab": (1, 3.0), "panels": (2, 1.6), "plate": (3, 0.6), "ribbed": (4, 1.5), "tread": (5, 1.0),
	"weave": (6, 0.8, (0.0, 0.0), (1 / 64, 1 / 64)), "suit": (6, 0.8, (0.5, 0.0), (1 / 24, 1 / 14)),
	"grip": (6, 0.8, (0.0, 0.5), (1 / 64, 1 / 64)), "web": (6, 0.8, (0.5, 0.5), (1 / 8, 1 / 16)),
	"trims": (7, 1.0), "decals": (8, 1.0), "steel": (9, 0.5),
	# These have a shader of their own.
	"bark": (0, 1.0), "leaf": (0, 1.0), "rock": (0, 1.0)}
TRIMS = ["light", "dashes", "bolts", "seams", "cables", "pipe", "hazard", "rail", "fins", "slots", "tyre", "mesh", "hose", "boxes", "letters", "edge"]
DECALS = ["glass", "map", "text", "warning", "lamp", "fan", "emblem", "buttons", "hatch", "louvres", "exhaust", "number", "window", "dark_window", "door", "hologram"]
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
AXES = {"x": X, "y": Y, "z": Z, "-x": -X, "-y": -Y, "-z": -Z}


def vec(v):
	return AXES[v].copy() if isinstance(v, str) else Vector(v)


def turned(degrees):
	return Euler([math.radians(d) for d in degrees]).to_matrix().to_4x4()


def between(a, b, up=Y):
	"""Turns +z into the way from a to b."""
	z = (vec(b) - vec(a)).normalized()
	up = vec(up) if abs(z.dot(vec(up))) < 0.98 else X
	x = up.cross(z).normalized()
	return Matrix((x, z.cross(x), z)).transposed().to_4x4()


class Model:
	"""Collects parts for one or more nodes. `soft` is the steepest edge, in degrees, that still gets smoothed over."""

	def __init__(self, seed=1, uv=1.0, tess=0.0):
		self.nodes, self.pivots, self.now = {}, {}, None
		self.place, self.is_mirrored, self.bone = Matrix.Identity(4), False, None
		self.uv, self.tess = uv, tess
		self.sway = None  # For plants: how far the wind moves a point, 0 to 1. It takes the place of the layer.
		self.random = random.Random(seed)
		self.node("Model")

	def node(self, name, pivot=(0, 0, 0)):
		self.now = name
		self.nodes.setdefault(name, [])
		self.pivots.setdefault(name, vec(pivot))

	@contextmanager
	def at(self, place=(0, 0, 0), turn=(0, 0, 0), scale=1.0):
		"""Puts everything in this block somewhere else."""
		before = self.place
		scale = scale if hasattr(scale, "__len__") else (scale,) * 3
		self.place = before @ Matrix.Translation(vec(place)) @ turned(turn) @ Matrix.Diagonal((*scale, 1.0))
		yield
		self.place = before

	@contextmanager
	def mirrored(self):
		"""Everything in this block comes twice: the second time with left and right swapped."""
		self.is_mirrored = True
		yield
		self.is_mirrored = False

	@contextmanager
	def on(self, bone):
		"""Everything in this block hangs on this bone. It's a name, or a function that gives a point its weights."""
		before, self.bone = self.bone, bone
		yield
		self.bone = before

	# Shapes.

	def box(self, size, at, paint, bevel=0.01, turn=(0, 0, 0), taper=(1, 1), shift=(0, 0), segments=1, tess=None):
		"""`taper` shrinks its top in x and z, and `shift` moves it."""
		bm = bmesh.new()
		bmesh.ops.create_cube(bm, size=1.0)
		for v in bm.verts:
			top = v.co.y > 0
			v.co = Vector((v.co.x * size[0] * (taper[0] if top else 1) + (shift[0] if top else 0), v.co.y * size[1],
				v.co.z * size[2] * (taper[1] if top else 1) + (shift[1] if top else 0)))
		self._round(bm, bevel, segments)
		self._add(bm, paint, Matrix.Translation(vec(at)) @ turned(turn), tess=tess)

	def prism(self, outline, depth, at, paint, bevel=0.004, axis="x", turn=(0, 0, 0), segments=1, narrow=1.0, tess=None):
		"""A flat outline with a thickness. Along x, its points are (z, y): what the thing looks like from the side.
		Along y they're (x, z), and along z (x, y). `narrow` shrinks it toward both faces."""
		bm = bmesh.new()
		put = {"x": lambda a, b, d: (d, b, a), "y": lambda a, b, d: (a, d, b), "z": lambda a, b, d: (a, b, d)}[axis]
		rings = []
		middle = (sum(p[0] for p in outline) / len(outline), sum(p[1] for p in outline) / len(outline))
		for d in (-depth / 2, depth / 2):
			rings.append([bm.verts.new(put(middle[0] + (a - middle[0]) * narrow, middle[1] + (b - middle[1]) * narrow, d)) for a, b in outline])
		bm.faces.new(rings[0])
		bm.faces.new(rings[1])
		for i in range(len(outline)):
			j = (i + 1) % len(outline)
			bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		self._round(bm, bevel, segments)
		self._add(bm, paint, Matrix.Translation(vec(at)) @ turned(turn), tess=tess)

	def lathe(self, profile, at, paint, axis="y", sides=16, turn=(0, 0, 0), soft=40, flat=1.0, open_=False):
		"""Turns a profile of (radius, how far along the axis) around that axis. `flat` squeezes it in depth."""
		bm = bmesh.new()
		rings = []
		for r, h in profile:
			if r < 1e-5:
				rings.append([bm.verts.new((0, h, 0))])
			else:
				rings.append([bm.verts.new((math.sin(math.tau * i / sides) * r, h, math.cos(math.tau * i / sides) * r * flat)) for i in range(sides)])
		for a, b in zip(rings, rings[1:]):
			for i in range(sides):
				j = (i + 1) % sides
				corners = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
				corners = [c for k, c in enumerate(corners) if c not in corners[:k]]
				if len(corners) > 2:
					bm.faces.new(corners)
		if not open_:
			for ring in (rings[0], rings[-1]):
				if len(ring) > 1:
					bm.faces.new(ring)
			bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		stand = between((0, 0, 0), vec(axis)) @ Matrix.Rotation(math.pi / 2, 4, "X") if axis != "y" else Matrix.Identity(4)
		self._add(bm, paint, Matrix.Translation(vec(at)) @ turned(turn) @ stand, soft=soft, wrap=True)

	def cyl(self, radius, length, at, paint, axis="y", sides=16, bevel=0.004, r2=None, turn=(0, 0, 0), hole=0.0, deep=0.02, flat=1.0):
		"""Around `at`, along `axis`. With a `hole` its far end is open, `deep` metres."""
		r2, h, b = radius if r2 is None else r2, length / 2, min(bevel, length / 2.1)
		profile = [(0, -h), (radius - b, -h), (radius, -h + b), (r2, h - b), (r2 - b, h)]
		profile += [(hole, h), (hole, h - deep), (0, h - deep)] if hole else [(0, h)]
		self.lathe(profile, at, paint, axis, sides, turn, flat=flat)

	def tube(self, points, radius, paint, sides=8, closed=False):
		"""A pipe or cable along some points. `radius` can be a number for each."""
		points = [vec(p) for p in points]
		radii = radius if hasattr(radius, "__len__") else [radius] * len(points)
		bm = bmesh.new()
		rings, across = [], None
		for i, p in enumerate(points):
			way = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
			if across is None:
				across = way.cross(Y if abs(way.y) < 0.9 else X).normalized()
			else:
				across = (across - way * across.dot(way)).normalized()
			other = way.cross(across)
			rings.append([bm.verts.new(p + (across * math.cos(math.tau * k / sides) + other * math.sin(math.tau * k / sides)) * radii[i]) for k in range(sides)])
		for a, b in zip(rings, rings[1:]):
			for k in range(sides):
				j = (k + 1) % sides
				bm.faces.new((a[k], a[j], b[j], b[k]))
		bm.faces.new(rings[0])
		bm.faces.new(rings[-1])
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		self._add(bm, paint, Matrix.Identity(4), wrap=True)

	def curve(self, points, steps=5):
		"""More points on a smooth line through these."""
		p = [vec(v) for v in points]
		p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
		out = []
		for i in range(1, len(p) - 2):
			for k in range(steps):
				t = k / steps
				out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
					+ (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
		return out + [p[-2]]

	def loft(self, rings, paint, soft=60, caps=(True, True), tess=None):
		"""Skin over rings with equally many points each."""
		bm = bmesh.new()
		made = [[bm.verts.new(vec(p)) for p in ring] for ring in rings]
		n = len(made[0])
		for a, b in zip(made, made[1:]):
			for i in range(n):
				bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
		for ring, wanted in zip((made[0], made[-1]), caps):
			if wanted:
				bm.faces.new(ring)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		self._add(bm, paint, Matrix.Identity(4), soft=soft, tess=tess)

	def sheet(self, grid, paint, thick=0.006, soft=60):
		"""A curved plate: rows of points, extruded away from where they face. Armour, mostly."""
		bm = bmesh.new()
		made = [[bm.verts.new(vec(p)) for p in row] for row in grid]
		faces = [bm.faces.new((made[r][c], made[r][c + 1], made[r + 1][c + 1], made[r + 1][c])) for r in range(len(made) - 1) for c in range(len(made[0]) - 1)]
		bm.normal_update()
		out = bmesh.ops.solidify(bm, geom=faces, thickness=thick)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		self._add(bm, paint, Matrix.Identity(4), soft=soft)

	# Pictures from the kit. They lie just above what they're on.

	def trim(self, name, a, b, width, normal, colour=(0.3, 0.3, 0.3), off=0.002):
		a, b, normal = vec(a), vec(b), vec(normal).normalized()
		way = b - a
		row, long = 1.0 / 16, way.length / width / 32
		down = way.normalized().cross(normal)
		v = (TRIMS.index(name) + 0.5) * row
		middle = (a + b) / 2 + normal * off
		self._picture(middle, way / 2, down * width / 2, (long, v), (long, row * 0.46), ("trims", *colour))

	def decal(self, name, at, size, normal, up=Y, colour=(0.3, 0.3, 0.3), off=0.002):
		size = size if hasattr(size, "__len__") else (size, size)
		normal, up, k = vec(normal).normalized(), vec(up), DECALS.index(name)
		up = (up - normal * up.dot(normal)).normalized()
		self._picture(vec(at) + normal * off, up.cross(normal) * size[0] / 2, -up * size[1] / 2, (k % 4 / 4 + 0.125, k // 4 / 4 + 0.125), (0.1235, 0.1235), ("decals", *colour))

	def _picture(self, middle, right, down, uv, reach, paint):
		bm = bmesh.new()
		layer = bm.loops.layers.uv.new("uv")
		corners = [(-1, -1), (-1, 1), (1, 1), (1, -1)]
		face = bm.faces.new([bm.verts.new(middle + right * a + down * b) for a, b in corners])
		for loop, (a, b) in zip(face.loops, corners):
			loop[layer].uv = (uv[0] + reach[0] * a, uv[1] + reach[1] * b)
		self._add(bm, paint, Matrix.Identity(4), has_uv=True, tess=0)

	# How parts become numbers.

	@staticmethod
	def _round(bm, bevel, segments):
		if bevel > 0:
			bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)
			bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges[:])

	def _add(self, bm, paint, local, soft=50, has_uv=False, wrap=False, tess=None):
		tess = self.tess if tess is None else tess
		while tess and (long := [e for e in bm.edges if e.calc_length() > tess]):
			bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
			bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
		bm.normal_update()
		uv = bm.loops.layers.uv.verify() if has_uv else bm.loops.layers.uv.new("uv")
		if not has_uv:
			self._project(bm, uv, paint[0])
		normal = bm.loops.layers.float_vector.new("normal")
		self._smooth(bm, normal, math.cos(math.radians(soft)))
		bmesh.ops.triangulate(bm, faces=bm.faces[:])
		place = self.place @ local
		for flip in ((False, True) if self.is_mirrored else (False,)):
			m = Matrix.Diagonal((-1, 1, 1, 1)) @ place if flip else place
			turn = m.to_3x3().inverted().transposed()
			inside_out = m.determinant() < 0
			points, normals, uvs = [], [], []
			for face in bm.faces:
				loops = list(face.loops)[::-1] if inside_out else list(face.loops)
				for loop in loops:
					points.append((m @ loop.vert.co)[:])
					normals.append((turn @ loop[normal]).normalized()[:])
					uvs.append(loop[uv].uv[:])
			bone = self.bone
			if flip and isinstance(bone, str):
				bone = bone[:-2] + {".L": ".R", ".R": ".L"}.get(bone[-2:], bone[-2:])
			if points:
				self.nodes[self.now].append((np.array(points), np.array(normals), np.array(uvs), paint, bone))
		bm.free()

	def _project(self, bm, uv, kind):
		"""Lays the texture on from the side that each face looks at. Every part gets another piece of it."""
		scale = KINDS[kind][1] * self.uv
		off = Vector((self.random.random(), self.random.random()))
		for face in bm.faces:
			n = face.normal
			way = max(range(3), key=lambda i: abs(n[i]))
			spots = []
			for loop in face.loops:
				x, y, z = loop.vert.co
				spots.append(Vector(((-z if n.x > 0 else z, -y) if way == 0 else (x, z if n.y > 0 else -z) if way == 1 else (x if n.z > 0 else -x, -y))) / scale)
			if len(KINDS[kind]) > 2:
				# A quarter of its layer: each face moves by whole repeats, until it's in the middle of that quarter.
				_, _, corner, period = KINDS[kind]
				middle = sum(spots, Vector((0, 0))) / len(spots)
				move = Vector([corner[i] + 0.25 - middle[i] for i in range(2)])
				move = Vector([round(move[i] / period[i]) * period[i] for i in range(2)])
				spots = [s + move for s in spots]
			else:
				spots = [s + off for s in spots]
			for loop, spot in zip(face.loops, spots):
				loop[uv].uv = spot

	@staticmethod
	def _smooth(bm, layer, limit):
		"""Rounds the shading over soft edges. Big faces count for more, so they stay flat and the bevels do the bending."""
		areas = {f: f.calc_area() for f in bm.faces}
		for vert in bm.verts:
			todo = set(vert.link_loops)
			while todo:
				first = todo.pop()
				group, stack = [first], [first]
				while stack:
					loop = stack.pop()
					for edge in (loop.edge, loop.link_loop_prev.edge):
						for face in edge.link_faces:
							if face is not loop.face and face.normal.dot(loop.face.normal) > limit:
								for other in face.loops:
									if other.vert is vert and other in todo:
										todo.remove(other)
										group.append(other)
										stack.append(other)
				total = sum((l.face.normal * areas[l.face] for l in group), Vector())
				total = total.normalized() if total.length > 1e-12 else first.face.normal
				for loop in group:
					loop[layer] = total

	# The finished file.

	def shade(self, reach=0.35, ground=False, rays=40, least=0.35, off=None):
		"""How open each corner is: rays that hit something nearby make it darker. Lights and pictures keep their colour."""
		points = np.concatenate([part[0] for parts in self.nodes.values() for part in parts])
		size = float(np.max(points.max(0) - points.min(0)))
		off = off or min(size * 0.006, 0.02)
		corners = [tuple(p) for p in points]
		faces = [(i, i + 1, i + 2) for i in range(0, len(corners), 3)]
		if ground:
			g, low = size * 4, float(points[:, 1].min()) - 0.001
			first = len(corners)
			corners += [(-g, low, -g), (-g, low, g), (g, low, g), (g, low, -g)]
			faces += [(first, first + 1, first + 2), (first, first + 2, first + 3)]
		tree = BVHTree.FromPolygons(corners, faces)
		ways = []
		for i in range(rays):
			z = math.sqrt(1.0 - (i + 0.5) / rays)
			turn, flat = i * 2.399963, math.sqrt(1.0 - z * z)
			ways.append(Vector((math.cos(turn) * flat, math.sin(turn) * flat, z)))
		known, out = {}, {}
		for name, parts in self.nodes.items():
			out[name] = []
			for p, n, uv, paint, bone in parts:
				if paint[0] in ("decals",) or (paint[0] == "trims" and uv[:, 1].max() < 0.126):
					out[name].append(np.ones(len(p)))
					continue
				shades = np.empty(len(p))
				for i in range(len(p)):
					key = (*np.round(p[i], 4), *np.round(n[i], 2))
					if key not in known:
						normal = Vector(n[i])
						start = Vector(p[i]) + normal * off
						turn = normal.to_track_quat("Z", "Y")
						open_ = 0.0
						for way in ways:
							hit = tree.ray_cast(start, turn @ way, reach)[3]
							open_ += 1.0 if hit is None else (hit / reach) ** 0.7
						known[key] = least + (1.0 - least) * open_ / rays
					shades[i] = known[key]
				out[name].append(shades)
		self.shades = out

	def write(self, path, skeleton=None):
		"""One GLB with a mesh for each node. Returns its corners and triangles."""
		if not hasattr(self, "shades"):
			self.shade()
		blob, views, accessors, meshes, nodes = b"", [], [], [], []

		def store(rows, kind, code, **extra):
			nonlocal blob
			data = np.ascontiguousarray(rows).tobytes()
			views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
			accessors.append({"bufferView": len(views) - 1, "componentType": code, "count": len(rows), "type": kind} | extra)
			blob += data + b"\0" * (-len(data) % 4)
			return len(accessors) - 1

		total = [0, 0]
		for name, parts in self.nodes.items():
			if not parts:
				continue
			rows = []
			for (p, n, uv, paint, bone), shade in zip(parts, self.shades[name]):
				tangent = self._tangents(p, n, uv)
				colour = np.empty((len(p), 4))
				# Shade is linear, and paint isn't.
				colour[:, :3] = np.clip(np.array(paint[1:4])[None] * shade[:, None] ** 0.5, 0, 1)
				colour[:, 3] = self.sway(p, paint[0]) if self.sway else KINDS[paint[0]][0] * 0.05
				weights = self._weights(p, bone, skeleton) if skeleton else np.zeros((len(p), 8))
				if skeleton:
					p, n, tangent = skeleton.local(p), skeleton.local(n, 0.0), np.hstack([skeleton.local(tangent[:, :3], 0.0), tangent[:, 3:]])
				rows.append(np.hstack([np.round(p - np.array(self.pivots[name]), 7 if skeleton else 5), np.round(n, 3), np.round(tangent, 3), np.round(uv, 4), np.round(colour * 255), weights]))
			rows = np.concatenate(rows)
			unique, order = np.unique(rows, axis=0, return_inverse=True)
			order = order.reshape(-1)
			f = unique.astype("<f4")
			at = {"POSITION": store(f[:, 0:3], "VEC3", 5126, min=f[:, 0:3].min(0).tolist(), max=f[:, 0:3].max(0).tolist()),
				"NORMAL": store(f[:, 3:6], "VEC3", 5126), "TANGENT": store(f[:, 6:10], "VEC4", 5126), "TEXCOORD_0": store(f[:, 10:12], "VEC2", 5126),
				"COLOR_0": store(unique[:, 12:16].astype("u1"), "VEC4", 5121, normalized=True)}
			if skeleton:
				at["JOINTS_0"] = store(unique[:, 16:20].astype("u1"), "VEC4", 5121)
				at["WEIGHTS_0"] = store(f[:, 20:24], "VEC4", 5126)
			small = len(unique) < 65536
			index = store(order.astype("<u2" if small else "<u4"), "SCALAR", 5123 if small else 5125)
			nodes.append({"name": name, "mesh": len(meshes)} | ({"translation": list(self.pivots[name])} if any(self.pivots[name]) else {}))
			meshes.append({"name": "Mesh" if skeleton else name, "primitives": [{"attributes": at, "indices": index, "material": 0}]})
			total[0] += len(unique)
			total[1] += len(order) // 3
		document = {"asset": {"version": "2.0", "generator": "tools/blender/kit.py"}, "scene": 0,
			"scenes": [{"nodes": [0]}], "materials": [{"name": "kit"}], "meshes": meshes}
		if skeleton:
			document |= skeleton.document(store)
		elif len(nodes) == 1:
			document["nodes"] = nodes
		else:
			document["nodes"] = [{"name": "Root", "children": list(range(1, len(nodes) + 1))}] + nodes
			# Or Godot puts one more node between a model and its parts.
			document["extensionsUsed"], document["extensions"] = ["GODOT_single_root"], {"GODOT_single_root": {}}
		document |= {"accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
		text = json.dumps(document, separators=(",", ":")).encode()
		text += b" " * (-len(text) % 4)
		with open(path, "wb") as file:
			file.write(b"glTF" + struct.pack("<III", 2, 28 + len(text) + len(blob), len(text)) + b"JSON" + text + struct.pack("<I", len(blob)) + b"BIN\0" + blob)
		return total

	@staticmethod
	def _tangents(p, n, uv):
		"""Which way the texture runs to the right, and in the last number whether it's mirrored."""
		a, b = p[1::3] - p[0::3], p[2::3] - p[0::3]
		s, t = uv[1::3] - uv[0::3], uv[2::3] - uv[0::3]
		size = s[:, 0] * t[:, 1] - t[:, 0] * s[:, 1]
		size = np.where(np.abs(size) < 1e-12, 1e-12, size)[:, None]
		right = np.repeat((a * t[:, 1:2] - b * s[:, 1:2]) / size, 3, 0)
		down = np.repeat((b * s[:, 0:1] - a * t[:, 0:1]) / size, 3, 0)
		right -= n * np.sum(right * n, 1, keepdims=True)
		length = np.linalg.norm(right, axis=1, keepdims=True)
		spare = np.cross(n, np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))
		right = np.where(length > 1e-9, right / np.maximum(length, 1e-9), spare / np.maximum(np.linalg.norm(spare, axis=1, keepdims=True), 1e-9))
		return np.hstack([right, np.where(np.sum(np.cross(n, right) * down, 1, keepdims=True) < 0, 1.0, -1.0)])

	@staticmethod
	def _weights(p, bone, skeleton):
		out = np.zeros((len(p), 8))
		for i, at in enumerate(p):
			share = {bone: 1.0} if isinstance(bone, str) else bone(at)
			best = sorted(((w, name) for name, w in share.items() if w > 0.004), reverse=True)[:4]
			total = sum(w for w, _ in best)
			for k, (w, name) in enumerate(best):
				out[i, k], out[i, 4 + k] = skeleton.slots[name], round(w / total, 3)
			out[i, 4] += 1.0 - out[i, 4:].sum()
		return out
