"""Paints the textures that everything in the game shares. Runs inside Blender, see docs/art.md.

Every surface starts as a height map in metres. Its slopes become the relief, its edges lose their paint, and dirt
collects where it's low. Nothing here comes from a photo, so it's all ours.

look/kit_paint and look/kit_relief hold ten square layers, one below the other: walls, plates, cloth, trims, decals.
look/land_paint and look/land_relief hold what the ground is made of.

paint: colour, and in alpha how much of the model's own colour goes on top, from 0.5 to 1.
relief: the slope to the right and down, how rough it is, and in alpha metal, from 0.2 to 0.5, or light, from 0.5 to 1.
Alpha never gets to 0, because WebP forgets the colour of whatever can't be seen.
"""
import math
import pathlib
import sys

import bpy
import numpy as np

ROOT = pathlib.Path(globals().get("PROJECT", "."))
# What to build, from whoever calls this or from Blender's command line. Nothing means everything.
WHICH = globals().get("WHICH") or (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
N = 1024
FONT = ROOT / "ui/fonts/BarlowCondensed-SemiBold.ttf"

centres = (np.arange(N) + 0.5) / N
X, Y = np.meshgrid(centres, centres)


# Noise and shapes. All of them repeat at the edges.

def noise(seed, low, high, beta=1.0, along=(1.0, 1.0)):
	"""From 0 to 1, with features that repeat `low` to `high` times per tile. `along` stretches them."""
	f = np.fft.fftfreq(N) * N
	fx, fy = np.meshgrid(f * along[0], f * along[1])
	r = np.hypot(fx, fy)
	share = np.where((r >= low) & (r <= high), 1.0 / np.maximum(r, 1e-6) ** beta, 0.0)
	out = np.fft.ifft2(np.fft.fft2(np.random.default_rng(seed).standard_normal((N, N))) * share).real
	return np.clip(0.5 + out / out.std() * 0.18, 0.0, 1.0)


def cells(seed, n):
	"""How far it is to the nearest and the second nearest of n x n scattered points, and a number for the nearest."""
	g = np.random.default_rng(seed)
	jx, jy, ids = g.random((n, n)), g.random((n, n)), g.random((n, n))
	cx, cy = np.floor(X * n).astype(int), np.floor(Y * n).astype(int)
	first, second, who = np.full((N, N), 9.0), np.full((N, N), 9.0), np.zeros((N, N))
	for dy in (-1, 0, 1):
		for dx in (-1, 0, 1):
			ix, iy = cx + dx, cy + dy
			d = np.hypot(X - (ix + jx[iy % n, ix % n]) / n, Y - (iy + jy[iy % n, ix % n]) / n)
			nearer = d < first
			second = np.where(nearer, first, np.minimum(second, d))
			who = np.where(nearer, ids[iy % n, ix % n], who)
			first = np.where(nearer, d, first)
	return first, second, who


def rect(x, y, w, h, r=0.0):
	"""How far outside a rounded rectangle each pixel is. Below 0 is inside."""
	dx = np.abs((X - x + 0.5) % 1.0 - 0.5) - w / 2 + r
	dy = np.abs((Y - y + 0.5) % 1.0 - 0.5) - h / 2 + r
	return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - r


def disc(x, y, r):
	return np.hypot((X - x + 0.5) % 1.0 - 0.5, (Y - y + 0.5) % 1.0 - 0.5) - r


def inside(distance, soft=1.0 / N):
	return np.clip(0.5 - distance / soft, 0.0, 1.0)


def rise(distance, width):
	"""0 at the edge of a shape, and 1 from `width` inside."""
	return np.clip(-distance / width, 0.0, 1.0)


def blur(a, pixels):
	f = np.fft.fftfreq(N)
	fx, fy = np.meshgrid(f, f)
	return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2.0 * (np.pi * pixels) ** 2 * (fx * fx + fy * fy))).real


def smooth(a, low, high):
	t = np.clip((a - low) / (high - low), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def fill(triangles, soft=2):
	"""Which pixels some triangles cover. Corners are in tiles, y down."""
	big = N * soft
	out = np.zeros((big, big), bool)
	for tri in np.asarray(triangles, float).reshape(-1, 3, 2) * big:
		lo, hi = np.floor(tri.min(0)).astype(int), np.ceil(tri.max(0)).astype(int) + 1
		lo, hi = np.maximum(lo, 0), np.minimum(hi, big)
		if (hi <= lo).any():
			continue
		px, py = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
		side = []
		for (ax, ay), (bx, by) in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
			side.append((bx - ax) * (py - ay) - (by - ay) * (px - ax))
		side = np.array(side)
		out[lo[1]:hi[1], lo[0]:hi[0]] |= (side >= 0).all(0) | (side <= 0).all(0)
	return out.reshape(N, soft, N, soft).mean((1, 3))


def polygon(points):
	return fill([(points[0], points[i], points[i + 1]) for i in range(1, len(points) - 1)])


def words(text, x, y, height, anchor="LEFT", wide=1.0):
	"""Lettering. (x, y) is on its baseline, and all of it is in tiles."""
	curve = bpy.data.curves.new("words", "FONT")
	curve.body, curve.size, curve.align_x = text, 1.0, anchor
	curve.font = bpy.data.fonts.load(str(FONT), check_existing=True)
	thing = bpy.data.objects.new("words", curve)
	bpy.context.scene.collection.objects.link(thing)
	mesh = thing.to_mesh()
	mesh.calc_loop_triangles()
	points = np.array([v.co[:2] for v in mesh.vertices]).reshape(-1, 2)
	triangles = [[(x + points[i][0] * height * wide * 1.4, y - points[i][1] * height * 1.4) for i in t.vertices] for t in mesh.loop_triangles]
	thing.to_mesh_clear()
	bpy.data.objects.remove(thing)
	bpy.data.curves.remove(curve)
	return fill(triangles)


class Surface:
	"""One layer. Starts as a flat sheet of paint that takes the model's own colour."""

	def __init__(self, metres, shade=0.85, rough=0.6, metal=0.0, tint=1.0):
		self.metres = metres
		self.h = np.zeros((N, N))
		self.rgb = np.full((N, N, 3), float(shade))
		self.rough, self.metal, self.light, self.tint = (np.full((N, N), float(v)) for v in (rough, metal, 0.0, tint))

	def coat(self, where, rgb=None, rough=None, metal=None, tint=None, light=None):
		"""Puts something else on part of it."""
		where = np.clip(where, 0.0, 1.0)
		if rgb is not None:
			rgb = np.broadcast_to(np.asarray(rgb, float) if np.ndim(rgb) else np.full(3, float(rgb)), self.rgb.shape)
			self.rgb += (rgb - self.rgb) * where[..., None]
		for name, value in (("rough", rough), ("metal", metal), ("tint", tint), ("light", light)):
			if value is not None:
				old = getattr(self, name)
				setattr(self, name, old + (value - old) * where)

	def shade(self, by):
		self.rgb *= np.asarray(by)[..., None]

	def edges(self, pixels=2.5):
		"""Above 0 on edges that stick out, below 0 in corners. About 1 for a clean edge."""
		curve = self.h - blur(self.h, pixels)
		return curve / (np.abs(curve).max() * 0.5 + 1e-9)

	def wear(self, amount, seed, rgb=(0.42, 0.42, 0.43), metal=1.0, rough=0.4):
		"""Paint comes off edges first, and in scratches."""
		grit = noise(seed, 8, 260, 0.7)
		self.coat(smooth(self.edges() * 0.9 + (grit - 0.5) * 1.6, 1.0 - amount, 1.25 - amount), rgb, rough, metal, 0.0)

	def dirty(self, amount, seed, rgb=(0.09, 0.075, 0.06)):
		"""Dirt sits in corners and runs down."""
		low = np.clip(-self.edges(6), 0.0, 1.0)
		runs = noise(seed, 2, 90, 0.9, (1.0, 9.0)) * noise(seed + 1, 2, 12)
		where = np.clip(low * 0.8 + smooth(runs, 0.28, 0.55) * 0.5, 0.0, 1.0) * amount
		self.coat(where, rgb, 0.92, 0.0, self.tint * (1.0 - where * 0.8))

	def packed(self):
		sx = (np.roll(self.h, -1, 1) - np.roll(self.h, 1, 1)) * N / (2.0 * self.metres)
		sy = (np.roll(self.h, -1, 0) - np.roll(self.h, 1, 0)) * N / (2.0 * self.metres)
		length = np.sqrt(sx * sx + sy * sy + 1.0)
		paint = np.dstack([np.clip(self.rgb, 0, 1), 0.5 + 0.5 * np.clip(self.tint, 0, 1)])
		special = np.where(self.light > 0.004, 0.5 + 0.5 * np.clip(self.light, 0, 1), 0.2 + 0.3 * np.clip(self.metal, 0, 1))
		# look/grain adds what's finer than this. Without it, the file is a third as big.
		steps = lambda v: 0.5 + 0.5 * np.round(np.sign(v) * np.maximum(np.abs(v) - 0.05, 0.0) * 40.0) / 40.0
		relief = np.dstack([steps(-sx / length), steps(-sy / length), np.round(np.clip(blur(self.rough, 1.2), 0.04, 1) * 20) / 20, np.round(special * 40) / 40])
		return paint, relief


# The ten layers of the kit. Their order is part of every model: see LAYERS in tools/blender/kit.py and world/solid.gd.

def concrete():
	"""Precast panels, as high as a storey, with the holes that the moulds left."""
	s = Surface(3.0, 0.8, 0.86)
	big, fine = noise(1, 1, 7, 1.0), noise(2, 20, 400, 0.6)
	s.h += (big - 0.5) * 0.006 + (blur(fine, 1.5) - 0.5) * 0.0008
	joint = -rect(0.5, 0.5, 1.0 - 0.009, 1.0 - 0.009, 0.004)
	s.h -= (1.0 - rise(-joint, 0.006)) * 0.014
	for u, v in ((0.5, None), (None, 0.5)):
		line = np.abs((X if u else Y) - 0.5)
		s.h -= inside(line - 0.0012, 0.002) * 0.0016
	s.shade(0.86 + 0.22 * (big - 0.5) * 2.0 * 0.5 + 0.16 * (fine - 0.5))
	for x in (0.17, 0.83):
		for y in (0.2, 0.8, 0.34, 0.66):
			hole = disc(x, y, 0.0085)
			s.h -= rise(hole, 0.003) * 0.012
			s.coat(inside(hole, 0.003), 0.3, 0.9, tint=0.6)
			s.coat(inside(rect(x, (y + 0.06), 0.012, 0.12, 0.006), 0.02) * (noise(int(x * 90 + y * 9), 4, 60, 0.8) - 0.2), (0.3, 0.2, 0.14), 0.8, tint=0.3)
	first, second, _ = cells(5, 5)
	crack = inside((second - first) - 0.0012, 0.0016) * smooth(noise(6, 1, 5), 0.56, 0.62)
	s.h -= crack * 0.004
	s.coat(crack * 0.8, 0.2, 0.95, tint=0.5)
	pits = smooth(noise(7, 60, 300, 0.2), 0.83, 0.92)
	s.h -= pits * 0.003
	s.shade(1.0 - pits * 0.35)
	runs = noise(8, 3, 120, 0.8, (1.0, 14.0))
	s.coat(smooth(runs, 0.55, 0.85) * (0.75 - 0.5 * Y), (0.17, 0.15, 0.13), 0.7, tint=0.55)
	s.coat(smooth(noise(9, 2, 50, 1.1), 0.62, 0.85) * 0.35, (0.24, 0.17, 0.12), 0.8, tint=0.6)
	return s


def slab():
	"""Floors, roofs and pavements: big slabs, scuffed, with oil on them."""
	s = Surface(3.0, 0.78, 0.8)
	big, fine = noise(11, 1, 9), noise(12, 80, 500, 0.2)
	gap = np.minimum(0.5 - np.abs((X * 2.0) % 1.0 - 0.5), 0.5 - np.abs((Y * 2.0) % 1.0 - 0.5)) / 2.0
	who = (np.floor(X * 2) * 0.37 + np.floor(Y * 2) * 0.61) % 1.0
	s.h += rise(-gap, 0.004) * 0.009 + who * 0.003 + (big - 0.5) * 0.004
	s.shade(0.84 + 0.2 * (big - 0.5) + 0.24 * (fine - 0.5) + 0.1 * (who - 0.5))
	first, second, _ = cells(15, 7)
	crack = inside((second - first) - 0.001, 0.0015) * smooth(noise(16, 1, 6), 0.55, 0.62)
	s.h -= crack * 0.004
	s.coat(crack * 0.7, 0.15, 0.95, tint=0.5)
	s.coat(inside(gap - 0.0022, 0.002) * 0.9, 0.12, 0.95, tint=0.3)
	oil = smooth(noise(17, 1, 24, 1.3), 0.62, 0.7)
	s.coat(oil * 0.6, 0.18, 0.32, tint=0.5)
	scuffs = smooth(noise(18, 4, 300, 0.5, (0.35, 6.0)), 0.8, 0.95)
	s.coat(scuffs * 0.3, 0.12, 0.6, tint=0.5)
	return s


def split(seed, x, y, w, h, smallest):
	"""Cuts a rectangle into smaller ones, the way panels are laid out."""
	g = np.random.default_rng(seed)
	todo, done = [(x, y, w, h)], []
	while todo:
		x, y, w, h = todo.pop()
		if max(w, h) < smallest * 1.6 or (max(w, h) < smallest * 3.2 and g.random() < 0.28):
			done.append((x, y, w, h))
			continue
		cut = g.choice([0.32, 0.5, 0.5, 0.68])
		if w > h * 0.9:
			todo += [(x, y, w * cut, h), (x + w * cut, y, w * (1 - cut), h)]
		else:
			todo += [(x, y, w, h * cut), (x, y + h * cut, w, h * (1 - cut))]
	return done


def armour():
	"""Bolted, painted panels, for walls, vehicles and containers."""
	s = Surface(2.4, 0.86, 0.52)
	g = np.random.default_rng(23)
	s.h -= 0.008
	for k, (x, y, w, h) in enumerate(split(21, 0.0, 0.0, 1.0, 1.0, 0.15)):
		cx, cy = x + w / 2, y + h / 2
		d = rect(cx, cy, w - 0.006, h - 0.006, 0.008)
		tall = g.choice([0.0, 0.0, 0.003, 0.006])
		s.h += rise(d, 0.0035) * (0.008 + tall)
		s.rgb *= 1.0 + (inside(d) * (g.random() - 0.5) * 0.16)[..., None]
		kind = g.random()
		if kind < 0.5 and min(w, h) > 0.12:
			for u, v in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
				bolt = disc(cx + u * (w / 2 - 0.02), cy + v * (h / 2 - 0.02), 0.0052)
				s.h += rise(bolt, 0.002) * 0.0035
		if 0.5 < kind < 0.68 and min(w, h) > 0.14:
			for j in range(6):
				slot = rect(cx, cy + (j - 2.5) * 0.017, w * 0.55, 0.008, 0.004)
				s.h -= rise(slot, 0.003) * 0.01
				s.coat(inside(slot, 0.003), 0.06, 0.95, tint=0.2)
		if kind > 0.86 and min(w, h) > 0.13:
			ring = np.abs(rect(cx, cy, w * 0.62, h * 0.62, 0.02)) - 0.002
			s.h -= inside(ring, 0.002) * 0.004
	s.shade(0.94 + 0.16 * (noise(24, 1, 9) - 0.5) + 0.05 * (noise(25, 60, 400, 0.3) - 0.5))
	s.rough += 0.22 * (noise(26, 2, 60) - 0.5)
	s.wear(0.42, 27)
	s.dirty(0.6, 28)
	return s


def plate():
	"""Painted metal or polymer without any features, for whatever has its shape from the model."""
	s = Surface(0.5, 0.9, 0.5)
	s.h += (noise(31, 60, 400, 0.3) - 0.5) * 0.00012
	s.shade(0.95 + 0.12 * (noise(32, 1, 12) - 0.5))
	s.rough += 0.28 * (noise(33, 2, 90, 0.8) - 0.5)
	g = np.random.default_rng(34)
	scratch = np.zeros((N, N))
	for _ in range(26):
		x, y, a, long = g.random(), g.random(), g.normal(0.5, 0.5), g.uniform(0.02, 0.14)
		dx, dy = (X - x + 0.5) % 1.0 - 0.5, (Y - y + 0.5) % 1.0 - 0.5
		u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
		scratch = np.maximum(scratch, inside(np.abs(v) - 0.0006, 0.0014) * inside(np.abs(u) - long, 0.03) * g.uniform(0.25, 0.9))
	s.h -= scratch * 0.0001
	s.coat(scratch * 0.55, (0.5, 0.5, 0.5), 0.4, 0.7, 0.0)
	chips = smooth(noise(35, 12, 160, 0.8) * noise(36, 2, 14), 0.55, 0.6)
	s.coat(chips * 0.6, (0.4, 0.4, 0.4), 0.42, 0.7, 0.0)
	s.coat(smooth(noise(37, 1, 40, 1.0), 0.6, 0.95) * 0.17, (0.11, 0.095, 0.08), 0.85, 0.0, 0.3)
	return s


def corrugated():
	"""Ribbed sheets that have been out in the rain for decades."""
	s = Surface(1.5, 0.86, 0.55)
	rib = np.abs((X * 9.0) % 1.0 - 0.5) * 2.0
	s.h += np.clip((rib - 0.3) / 0.35, 0.0, 1.0) * 0.022
	seam = np.abs((Y - 0.5 + 0.5) % 1.0 - 0.5) - 0.002
	s.h -= inside(seam, 0.003) * 0.004
	for k in range(9):
		screw = disc((k + 0.5) / 9.0, 0.03, 0.006)
		s.h += rise(screw, 0.003) * 0.005
	s.shade(0.92 + 0.2 * (noise(41, 1, 14) - 0.5) + 0.06 * (noise(42, 60, 400, 0.4) - 0.5))
	# In streaks all over, because a hall shows this sheet 200 times, and nobody should find the same spot twice.
	rust = smooth(noise(43, 9, 220, 0.8, (1.0, 7.0)), 0.62, 0.86)
	tone = noise(45, 10, 300, 0.7)[..., None]
	s.coat(rust * 0.85, np.array([0.22, 0.12, 0.075]) * (0.55 + 0.9 * tone), 0.93, 0.0, 0.0)
	s.wear(0.25, 46)
	s.dirty(0.5, 47)
	return s


def tread():
	"""Steel decking with raised diamonds, walked bare."""
	s = Surface(1.0, 0.62, 0.45, 0.8, 0.55)
	n = 12
	for turn, off in ((1, 0.0), (-1, 0.5)):
		u, v = X * n + off, Y * n + off
		dx, dy = u - np.floor(u) - 0.5, v - np.floor(v) - 0.5
		dx, dy = (dx + dy * turn) * 0.7071, (dy - dx * turn) * 0.7071
		lens = np.hypot(dx / 0.34, dy / 0.085) - 1.0
		s.h += np.clip(-lens / 0.6, 0.0, 1.0) * 0.0022
	seam = 0.5 - np.maximum(np.abs(X - 0.5), np.abs(Y - 0.5))
	s.h -= inside(seam - 0.003, 0.002) * 0.004
	s.shade(0.9 + 0.3 * (noise(51, 1, 16) - 0.5))
	s.coat(inside(seam - 0.0035, 0.002), 0.08, 0.95, 0.0, 0.0)
	s.coat(smooth(-(s.h - 0.001) * 900, 0.0, 1.0) * smooth(noise(52, 2, 60), 0.35, 0.7) * 0.8, (0.11, 0.09, 0.075), 0.9, 0.0, 0.2)
	return s


def cloth():
	"""Four squares: ballistic weave, padded undersuit, stippled grip, and webbing."""
	s = Surface(0.5, 0.85, 0.9)
	left, top = X < 0.5, Y < 0.5
	# Weave.
	u, v = X * 128.0, Y * 128.0
	over = (np.floor(u) + np.floor(v)) % 2.0
	thread = np.where(over > 0, np.sin(np.pi * (u % 1.0)) * (0.6 + 0.4 * np.sin(np.pi * (v % 1.0))), np.sin(np.pi * (v % 1.0)) * (0.6 + 0.4 * np.sin(np.pi * (u % 1.0))))
	where = (left & top).astype(float)
	s.h += where * thread * 0.0006
	s.rgb *= 1.0 - (where * (1.0 - thread) * 0.35)[..., None]
	# Undersuit: small hexagonal pads.
	u, v = X * 24.0, Y * 28.0
	row = np.floor(v)
	hx, hy = (u + 0.5 * (row % 2.0)) % 1.0 - 0.5, v % 1.0 - 0.5
	hexa = np.maximum(np.abs(hx) * 1.0, np.abs(hx) * 0.5 + np.abs(hy) * 0.86)
	pad = np.clip((0.47 - hexa) / 0.16, 0.0, 1.0)
	where = (~left & top).astype(float)
	s.h += where * pad * 0.0016
	s.rgb *= 1.0 - (where * (1.0 - pad) * 0.5)[..., None]
	s.rough -= where * pad * 0.28
	# Stippled polymer.
	first, _, _ = cells(63, 110)
	dots = np.clip(1.0 - first * 110.0 * 1.5, 0.0, 1.0)
	where = (left & ~top).astype(float)
	s.h += where * dots * 0.0007
	s.rough -= where * 0.25
	s.rgb *= 1.0 - (where * (1.0 - dots) * 0.18)[..., None]
	# Webbing: bands with stitches.
	band = np.abs((Y * 16.0) % 1.0 - 0.5)
	strip = np.clip((0.36 - band) / 0.05, 0.0, 1.0)
	stitch = inside(np.abs(band - 0.28) - 0.02, 0.03) * (((X * 96.0) % 1.0) < 0.55)
	fold = inside(np.abs((X * 8.0) % 1.0 - 0.5) - 0.03, 0.03)
	where = (~left & ~top).astype(float)
	s.h += where * (strip * 0.0014 - stitch * 0.0004 - fold * strip * 0.0009 + 0.0003 * np.sin(np.pi * ((X * 160.0) % 1.0)))
	s.rgb *= 1.0 - (where * ((1.0 - strip) * 0.45 + fold * 0.3))[..., None]
	s.coat(where * stitch * 0.5, 1.0, tint=1.0)
	s.shade(0.95 + 0.08 * (noise(64, 20, 200) - 0.5))
	return s


def trims():
	"""Sixteen strips that repeat sideways. Row by row, top to bottom."""
	s = Surface(1.0, 0.86, 0.5)
	row = 1.0 / 16.0
	at = lambda k: (Y - k * row) / row  # 0 at a strip's top, 1 at its bottom
	on = lambda k: ((Y >= k * row) & (Y < (k + 1) * row)).astype(float)
	g = np.random.default_rng(71)
	lip = lambda k, low, high, deep: on(k) * -inside(np.abs(at(k) - (low + high) / 2) - (high - low) / 2, 0.06) * deep
	# 0 and 1: light in a metal channel, whole and in dashes.
	for k in (0, 1):
		t = at(k)
		s.h += lip(k, 0.22, 0.78, 0.006)
		s.coat(on(k) * inside(np.abs(t - 0.5) - 0.3, 0.05), 0.05, 0.5, 0.6, 0.0)
		band = inside(np.abs(t - 0.5) - 0.17, 0.05)
		if k == 1:
			band = band * inside(np.abs((X * 8.0) % 1.0 - 0.5) - 0.36, 0.03)
		s.coat(on(k) * band, 1.0, 0.3, 0.0, 1.0, 1.0)
	# 2: bolts.
	k = 2
	for j in range(16):
		bolt = disc((j + 0.5) / 16.0, (k + 0.5) * row, 0.0105)
		s.h += on(k) * rise(bolt, 0.004) * 0.005
		s.h -= on(k) * inside(rect((j + 0.5) / 16.0, (k + 0.5) * row, 0.012, 0.0025), 0.002) * 0.003
	# 3: a double seam.
	for c in (0.35, 0.65):
		s.h -= on(3) * inside(np.abs(at(3) - c) - 0.035, 0.05) * 0.005
	# 4: a bundle of cables.
	t = at(4) * 5.0
	round_ = np.sqrt(np.clip(1.0 - (2.0 * (t % 1.0) - 1.0) ** 2, 0.0, 1.0))
	s.h += on(4) * round_ * 0.007
	hue = np.array([[0.07, 0.07, 0.075], [0.3, 0.06, 0.04], [0.07, 0.07, 0.075], [0.13, 0.13, 0.14], [0.07, 0.07, 0.075]])
	s.coat(on(4), hue[np.clip(t, 0, 4.99).astype(int)] * (0.35 + 0.65 * round_)[..., None], 0.55, 0.0, 0.0)
	tie = on(4) * inside(np.abs((X * 4.0) % 1.0 - 0.5) - 0.03, 0.01)
	s.h += tie * 0.002
	s.coat(tie, 0.16, 0.6, 0.0, 0.0)
	# 5: a pipe with couplings.
	t = at(5)
	round_ = np.sqrt(np.clip(1.0 - (2.0 * t - 1.0) ** 2, 0.0, 1.0))
	ring = inside(np.abs((X * 3.0) % 1.0 - 0.5) - 0.045, 0.01)
	s.h += on(5) * (round_ * 0.028 + ring * 0.004)
	# 6: hazard stripes.
	stripe = inside(np.abs(((X * 16.0) + at(6)) % 1.0 - 0.5) - 0.25, 0.03)
	s.coat(on(6), 0.05, 0.6, 0.0, 0.0)
	s.coat(on(6) * stripe, (0.78, 0.42, 0.04), 0.55, 0.0, 0.0)
	# 7: an accessory rail.
	tooth = inside(np.abs((X * 40.0) % 1.0 - 0.5) - 0.27, 0.1)
	s.h += on(7) * tooth * inside(np.abs(at(7) - 0.5) - 0.4, 0.1) * 0.006
	s.coat(on(7) * (1.0 - tooth) * 0.6, 0.03, 0.8, 0.0, 0.0)
	# 8: cooling fins.
	fin = np.clip((0.5 - np.abs((X * 48.0) % 1.0 - 0.5) - 0.16) / 0.1, 0.0, 1.0)
	s.h += on(8) * fin * 0.008
	s.coat(on(8) * (1.0 - fin) * 0.85, 0.03, 0.9, 0.0, 0.0)
	# 9: slots.
	slot = (np.maximum(np.abs((X * 16.0) % 1.0 - 0.5) - 0.3, (np.abs(at(9) - 0.5) - 0.26) * 1.0))
	s.h -= on(9) * np.clip(-slot / 0.08, 0.0, 1.0) * 0.012
	s.coat(on(9) * inside(slot, 0.05), 0.02, 0.95, 0.0, 0.0)
	# 10: a tyre.
	t = at(10)
	block = inside(np.maximum(np.abs((X * 20.0 + np.abs(t - 0.5) * 1.3) % 1.0 - 0.5) - 0.34, -1.0), 0.08) * (1.0 - inside(np.abs(np.abs(t - 0.5) - 0.18) - 0.03, 0.05))
	s.h += on(10) * block * 0.009
	s.coat(on(10), np.repeat((0.045 + 0.05 * block)[..., None], 3, 2), 0.92, 0.0, 0.0)
	# 11: wire mesh over darkness.
	u, v = (X * 64.0 + at(11) * 4.0) % 1.0, (X * 64.0 - at(11) * 4.0) % 1.0
	wire = np.maximum(inside(np.abs(u - 0.5) - 0.12, 0.1), inside(np.abs(v - 0.5) - 0.12, 0.1))
	s.h += on(11) * wire * 0.003
	s.coat(on(11), np.repeat((0.02 + 0.3 * wire)[..., None], 3, 2), 0.6, 0.0, 0.0)
	# 12: a ribbed hose.
	t = at(12)
	round_ = np.sqrt(np.clip(1.0 - (2.0 * t - 1.0) ** 2, 0.0, 1.0))
	s.h += on(12) * (round_ * 0.026 + 0.004 * np.abs(np.sin(np.pi * X * 40.0)))
	s.coat(on(12), np.repeat((0.05 + 0.07 * round_ * np.abs(np.sin(np.pi * X * 40.0)))[..., None], 3, 2), 0.7, 0.0, 0.0)
	# 13: a row of boxes, ports and small lights.
	x = 0.0
	while x < 0.97:
		w = g.choice([0.03, 0.045, 0.06, 0.09])
		tall = g.uniform(0.4, 0.86) * row
		box_ = rect(x + w / 2, 13.5 * row, w - 0.008, tall, 0.003)
		s.h += on(13) * rise(box_, 0.003) * g.uniform(0.004, 0.012)
		s.rgb *= 1.0 + (on(13) * inside(box_) * g.uniform(-0.35, 0.1))[..., None]
		if g.random() < 0.4:
			s.coat(on(13) * inside(disc(x + w / 2, 13.5 * row, 0.0035), 0.002), 1.0, 0.3, 0.0, 1.0, 1.0)
		x += w
	# 14: lettering.
	s.coat(on(14) * words("RED HORIZON  //  SECTOR 09  //  NO ENTRY  //  ", 0.012, 14.78 * row, 0.036, wide=1.16) * (noise(72, 20, 200, 0.6) > 0.33), 0.92, 0.7, 0.0, 0.0)
	# 15: a bare edge.
	s.coat(on(15), 0.42, 0.38, 1.0, 0.0)
	rows = np.floor(Y * 16).astype(int)
	painted = np.isin(rows, [2, 3, 5, 7, 8, 9, 13, 14]).astype(float)
	grit = noise(73, 8, 260, 0.7)
	s.coat(painted * smooth(s.edges(2) * 0.8 + (grit - 0.5) * 1.6, 0.72, 0.95), (0.42, 0.42, 0.43), 0.4, 1.0, 0.0)
	s.coat((1.0 - (s.light > 0.01)) * smooth(noise(74, 3, 120, 0.9), 0.62, 0.9) * 0.3, (0.1, 0.085, 0.07), 0.9, 0.0, 0.3)
	return s


def emblem(cx, cy, size):
	"""Red Horizon's mark: a sun cut by three lines, going down behind a black edge."""
	sun = inside(disc(cx, cy, size * 0.42), 2.0 / N) * (Y < cy + size * 0.13)
	for k, thick in enumerate((0.03, 0.045, 0.06)):
		sun *= 1.0 - inside(np.abs(Y - (cy - size * 0.13 + k * size * 0.1)) - size * thick / 2, 1.5 / N)
	bar = inside(rect(cx, cy + size * 0.22, size * 1.0, size * 0.06), 2.0 / N)
	return np.clip(sun + bar, 0.0, 1.0)


def decals():
	"""Sixteen squares that each stand for one thing. Row by row, from the top left."""
	s = Surface(1.0, 0.86, 0.5)
	q = 0.25
	mid = lambda c, r: ((c + 0.5) * q, (r + 0.5) * q)
	at = lambda c, r: ((X >= c * q) & (X < (c + 1) * q) & (Y >= r * q) & (Y < (r + 1) * q)).astype(float)
	g = np.random.default_rng(81)
	# 0: dark glass. 1, 2, 3: screens.
	s.coat(at(0, 0), (0.012, 0.014, 0.018), 0.06, 0.0, 0.0)
	for c in (1, 2, 3):
		x, y = mid(c, 0)
		glass = rect(x, y, q * 0.94, q * 0.94, 0.012)
		s.h -= at(c, 0) * rise(glass, 0.004) * 0.004
		s.coat(at(c, 0), 0.06, 0.5, 0.3, 0.0)
		s.coat(inside(glass), (0.02, 0.03, 0.035), 0.12, 0.0, 0.0)
		glow = np.zeros((N, N))
		left, top = x - q * 0.4, y - q * 0.4
		if c == 1:  # A map with contour lines and a route.
			hills = blur(noise(82, 1, 22, 1.2), 2)
			lines = inside(np.abs((hills * 14.0) % 1.0 - 0.5) - 0.06, 0.08)
			glow += inside(rect(x, y, q * 0.8, q * 0.8)) * lines * 0.35
			for r in (0.04, 0.08):
				glow += inside(np.abs(disc(x + 0.02, y - 0.01, r)) - 0.001, 0.002) * 0.8
			glow += inside(disc(x + 0.02, y - 0.01, 0.006), 0.003)
		elif c == 2:  # Lines of text and bars.
			for j in range(13):
				long = g.uniform(0.2, 0.75) * q
				glow += inside(rect(left + long / 2, top + j * 0.0155 + 0.004, long, 0.0055)) * g.choice([0.35, 0.6, 1.0]) * (((X * 256) % 1.0) < 0.62 + 0.38 * (j % 3 == 0))
		else:  # A warning.
			tri = polygon([(x, y - 0.075), (x + 0.085, y + 0.07), (x - 0.085, y + 0.07)])
			hole = polygon([(x, y - 0.052), (x + 0.062, y + 0.058), (x - 0.062, y + 0.058)])
			glow += tri - hole + inside(rect(x, y + 0.008, 0.01, 0.052, 0.003)) + inside(disc(x, y + 0.045, 0.006))
			glow += inside(rect(x, y + 0.096, q * 0.7, 0.006)) * 0.5
		glow *= 0.86 + 0.14 * (((Y * 512) % 1.0) < 0.5)
		s.coat(np.clip(glow, 0, 1) * inside(glass), 1.0, 0.3, 0.0, 1.0, 1.0)
	# 4: a lamp.
	x, y = mid(0, 1)
	d = disc(x, y, 0.0)
	s.h += at(0, 1) * (rise(d - 0.115, 0.008) * 0.012 - rise(d - 0.095, 0.006) * 0.01)
	s.coat(at(0, 1) * inside(d - 0.092, 0.004), 1.0, 0.2, 0.0, 1.0, np.clip(1.25 - d / 0.092 * 0.55, 0.0, 1.0))
	# 5: a fan behind bars.
	x, y = mid(1, 1)
	d, turn = disc(x, y, 0.0), np.arctan2(Y - y, X - x)
	s.h -= at(1, 1) * rise(d - 0.11, 0.006) * 0.02
	blade = 0.5 + 0.5 * np.sin(turn * 7.0 + d * 26.0)
	s.coat(at(1, 1) * inside(d - 0.108, 0.003), np.repeat((0.02 + 0.09 * blade)[..., None], 3, 2), 0.6, 0.3, 0.0)
	for r in (0.03, 0.055, 0.08):
		bar = at(1, 1) * inside(np.abs(d - r) - 0.0022, 0.002)
		s.h += bar * 0.02
		s.coat(bar, 0.3, 0.45, 0.8, 0.0)
	s.coat(at(1, 1) * inside(d - 0.02, 0.003), 0.25, 0.45, 0.8, 0.0)
	# 6: the emblem.
	x, y = mid(2, 1)
	s.coat(at(2, 1), 1.0, 0.6, 0.0, 1.0)
	s.coat(at(2, 1) * (1.0 - emblem(x, y, 0.21)), 0.035, 0.6, 0.0, 0.0)
	# 7: buttons.
	for j in range(4):
		for i in range(4):
			x, y = 0.75 + 0.05 + i * 0.05, 0.25 + 0.05 + j * 0.05
			key = rect(x, y, 0.034, 0.034, 0.004)
			s.h += rise(key, 0.004) * 0.005
			s.coat(inside(key), 0.1 + 0.12 * g.random(), 0.6, 0.0, 0.0)
			if g.random() < 0.45:
				s.coat(inside(rect(x, y + 0.008, 0.018, 0.005)), 1.0, 0.3, 0.0, 1.0, 1.0)
	# 8: a hatch with a handle.
	x, y = mid(0, 2)
	hatch = rect(x, y, q * 0.84, q * 0.84, 0.02)
	s.h += at(0, 2) * (rise(hatch, 0.005) * 0.009 - inside(np.abs(hatch + 0.014) - 0.0015, 0.002) * 0.004)
	hole = rect(x, y + 0.055, 0.11, 0.03, 0.01)
	s.h -= rise(hole, 0.005) * 0.012
	s.coat(inside(hole), 0.05, 0.8, 0.0, 0.3)
	s.h += rise(rect(x, y + 0.055, 0.1, 0.009, 0.004), 0.003) * 0.014
	s.coat(inside(rect(x, y - 0.045, 0.12, 0.036)), (0.78, 0.42, 0.04), 0.6, 0.0, 0.0)
	s.coat(words("DANGER", x, y - 0.034, 0.024, "CENTER", 1.1), 0.03, 0.6, 0.0, 0.0)
	# 9: louvres.
	x, y = mid(1, 2)
	frame = rect(x, y, q * 0.8, q * 0.8, 0.008)
	s.h -= at(1, 2) * rise(frame, 0.003) * 0.012
	slat = ((Y - y) * 44.0) % 1.0
	s.h += inside(frame) * slat * 0.012
	s.rgb *= 1.0 - (inside(frame) * (1.0 - slat) * 0.85)[..., None]
	# 10: an exhaust.
	x, y = mid(2, 2)
	d = disc(x, y, 0.0)
	s.h += at(2, 2) * (rise(d - 0.118, 0.01) * 0.02 - rise(d - 0.1, 0.05) * 0.05)
	s.coat(at(2, 2) * inside(d - 0.102, 0.004), np.repeat(np.clip(0.02 + (d - 0.04) * 2.2, 0.01, 0.2)[..., None], 3, 2), 0.7, 0.7, 0.0)
	# 11: a stencilled number and a bar code.
	x, y = mid(3, 2)
	s.coat(at(3, 2) * words("09", x, y + 0.03, 0.15, "CENTER", 1.1) * (noise(83, 14, 160, 0.7) > 0.36), 0.93, 0.65, 0.0, 0.0)
	code = (np.sin(np.floor(X * 420.0) * 12.9898) * 43758.5453) % 1.0
	s.coat(inside(rect(x, y + 0.08, 0.17, 0.03)) * (code > 0.5), 0.93, 0.65, 0.0, 0.0)
	# 12: a window with someone home, 13: one without.
	for c in (0, 1):
		x, y = mid(c, 3)
		pane = rect(x, y, q * 0.9, q * 0.9, 0.004)
		s.h -= at(c, 3) * rise(pane, 0.004) * 0.012
		s.coat(at(c, 3), 0.1, 0.5, 0.4, 0.4)
		s.coat(inside(pane), (0.015, 0.02, 0.025), 0.05, 0.0, 0.0)
		if c == 0:
			blind = 0.35 + 0.65 * (((Y - y) * 60.0) % 1.0 > 0.3)
			room = np.clip(0.95 - np.abs(X - x) * 3.0, 0.0, 1.0) * blind * (0.55 + 0.45 * noise(84, 1, 6))
			s.coat(inside(pane), 1.0, 0.1, 0.0, 1.0, np.clip(room, 0.02, 1.0))
		cross = np.minimum(np.abs(X - x), 9.0) - 0.003
		s.coat(inside(pane) * inside(cross, 0.003), 0.08, 0.5, 0.5, 0.0, 0.0)
	# 14: a sliding door's leaf.
	x, y = mid(2, 3)
	leaf = rect(x, y, q * 0.96, q * 0.96, 0.004)
	s.h += at(2, 3) * rise(leaf, 0.004) * 0.008
	for off in (-0.07, 0.07):
		s.h -= at(2, 3) * inside(np.abs(X - x - off + (Y - y) * 0.35 * np.sign(off)) - 0.002, 0.003) * 0.006
	s.coat(at(2, 3) * inside(rect(x, y, 0.012, q * 0.8, 0.004)), 1.0, 0.3, 0.0, 1.0, 1.0)
	# 15: a hologram's lines.
	s.coat(at(3, 3), 1.0, 0.3, 0.0, 1.0, np.clip(emblem(*mid(3, 3), 0.21) + 0.06, 0, 1) * (0.72 + 0.28 * (((Y * 128.0) % 1.0) < 0.5)))
	painted = np.clip(at(0, 1) + at(1, 1) + at(3, 1) + at(0, 2) + at(1, 2) + at(2, 2) + at(3, 2) + at(2, 3), 0, 1) * (s.light < 0.01)
	grit = noise(85, 8, 260, 0.7)
	s.coat(painted * smooth(s.edges(2) * 0.7 + (grit - 0.5) * 1.5, 0.72, 0.95), (0.42, 0.42, 0.43), 0.4, 1.0, 0.0)
	s.coat(painted * smooth(noise(86, 3, 120, 0.9), 0.62, 0.9) * 0.3, (0.1, 0.085, 0.07), 0.9, 0.0, 0.3)
	return s


def gunmetal():
	"""Dark steel that nobody painted."""
	s = Surface(0.5, 0.3, 0.38, 1.0, 0.35)
	s.rgb *= np.array([0.94, 1.0, 1.07])
	brushed = noise(91, 6, 500, 0.35, (0.05, 1.0))
	s.shade(0.9 + 0.5 * (brushed - 0.5) + 0.3 * (noise(92, 1, 10) - 0.5))
	s.rough += 0.24 * (noise(93, 2, 80, 0.8) - 0.5) + 0.14 * (brushed - 0.5)
	s.h += (brushed - 0.5) * 0.00006
	s.coat(smooth(noise(94, 2, 60, 1.0), 0.68, 0.9) * 0.4, (0.12, 0.1, 0.085), 0.75, 0.3, 0.0)
	return s


# What the ground is made of. See look/land.gdshader.

def strokes(seed, count, long, wide, bend=0.0):
	"""Needles or twigs that lie around, as pixels. Lengths and widths are in tiles."""
	g = np.random.default_rng(seed)
	triangles = []
	for _ in range(count):
		at, turn = g.random(2), g.random() * math.tau
		size, thick = g.uniform(*long), wide * g.uniform(0.6, 1.2) / 2.0
		for _ in range(1 if not bend else 3):
			way = np.array([math.cos(turn), math.sin(turn)])
			end, side = at + way * size, np.array([-way[1], way[0]]) * thick
			for dx in (-1, 0, 1):
				for dy in (-1, 0, 1):
					by = np.array([dx, dy])
					if ((np.maximum(at, end) + by > 0) & (np.minimum(at, end) + by < 1)).all():
						triangles += [(at + side + by, at - side + by, end + by), (at - side + by, end + by, end - side + by)]
			at, turn, thick, size = end, turn + g.normal() * bend, thick * 0.75, size * 0.7
	return fill(triangles)


def ash():
	"""Burnt soil with grit, gravel, needles and twigs. The ash has half buried everything, and it has everything's colour."""
	s = Surface(3.0, 0.5, 0.95, tint=0.0)
	big, lumps, fine = noise(101, 1, 12, 1.1), noise(108, 5, 90, 1.0), noise(102, 40, 500, 0.4)
	soil = np.array([0.158, 0.147, 0.135])
	s.h += (big - 0.5) * 0.05 + (lumps - 0.5) * 0.036 + (fine - 0.5) * 0.016
	s.rgb = soil * (0.5 + 0.45 * big + 0.6 * lumps + 0.6 * (fine - 0.5))[..., None]
	first, second, _ = cells(110, 8)
	dried = inside(second - first - 0.003, 0.005) * smooth(noise(106, 1, 6), 0.48, 0.62)
	s.h -= dried * 0.012
	s.coat(dried * 0.8, soil * 0.42)
	for seed, n, high, least in ((103, 17, 0.024, 0.9), (104, 41, 0.013, 0.78), (109, 96, 0.007, 0.66)):
		first, second, who = cells(seed, n)
		kind = (who - least) / (1.0 - least)
		stone = np.clip((second - first) * n * 1.7 - 0.3, 0.0, 1.0) * (who > least) * smooth(lumps + kind * 0.3, 0.36, 0.62)
		s.h += np.sqrt(stone) * high * (0.5 + kind)
		s.coat(smooth(stone, 0.02, 0.4) * 0.85, soil * (0.95 + 0.7 * kind + 0.7 * (fine - 0.5))[..., None], 0.85)
	s.coat(smooth(noise(107, 2, 40, 0.9), 0.6, 0.9) * 0.4, soil * 1.8, 0.97)
	for seed, count, long, wide, bend, high, shade in ((111, 1500, (0.012, 0.024), 0.0016, 0.0, 0.002, 0.45), (112, 700, (0.012, 0.022), 0.0016, 0.0, 0.002, 1.7), (120, 46, (0.03, 0.06), 0.005, 0.5, 0.011, 0.5)):
		lies = strokes(seed, count, long, wide, bend)
		s.h += blur(lies, 0.8) * high
		s.coat(lies * 0.85, soil * shade * [1.06, 1.0, 0.92], 0.9)
	# The colours of all levels were chosen for this brightness.
	s.shade(np.full((N, N), 0.184 / s.rgb.mean()))
	return s


def rock():
	"""Split, layered rock."""
	s = Surface(4.0, 0.5, 0.88, tint=0.0)
	g = np.random.default_rng(113)
	beds, who = np.zeros((N, N)), np.zeros((N, N))
	for n, deep, bent in ((7, 0.1, 1.1), (23, 0.045, 1.6)):
		at = Y * n + (noise(111 + n, 1, 9, 1.2) - 0.5) * bent
		out = g.random(n)
		layer, part = np.floor(at).astype(int) % n, at % 1.0
		# Each bed sticks out by its own amount, is worn round at the top, and cut in at the bottom.
		s.h += deep * (out[layer] * 0.8 + 0.35 * np.sqrt(np.clip(part * 5.0, 0, 1)) - 0.5 * smooth(part, 0.86, 1.0))
		beds += out[layer] * 0.5
	first, second, who = cells(119, 6)
	s.h += who * 0.035 + (noise(114, 6, 300, 0.8) - 0.5) * 0.12 - inside(second - first - 0.003, 0.004) * 0.05
	s.rgb = np.array([0.235, 0.22, 0.21]) * (0.55 + 0.6 * beds + 0.2 * who + 0.5 * (noise(115, 20, 400, 0.6) - 0.5))[..., None]
	s.coat(np.clip(-s.edges(8), 0, 1) * 0.7, (0.07, 0.06, 0.055), 0.95)
	s.coat(smooth(noise(116, 2, 60, 1.0), 0.66, 0.86) * 0.35, (0.3, 0.17, 0.1), 0.92)
	return s


def road():
	"""Broken asphalt. Low places hold water."""
	s = Surface(4.0, 0.5, 0.82, tint=0.0)
	big, grit = noise(121, 1, 7, 1.2), noise(122, 90, 500, 0.1)
	s.h += (big - 0.5) * 0.035 + (grit - 0.5) * 0.007
	s.rgb = np.array([0.125, 0.123, 0.125]) * (0.7 + 0.35 * big + 0.75 * (grit - 0.5))[..., None]
	for seed, n, wide in ((123, 4, 0.0022), (124, 11, 0.0012)):
		first, second, _ = cells(seed, n)
		crack = inside((second - first) - wide, 0.002) * smooth(noise(seed + 5, 1, 7), 0.44, 0.56)
		s.h -= crack * 0.02
		s.coat(crack * 0.9, 0.03, 0.95)
	patch = inside(rect(0.62, 0.3, 0.3, 0.22, 0.02), 0.008)
	s.coat(patch * 0.55, (0.075, 0.075, 0.08), 0.75)
	s.coat(smooth(noise(127, 2, 50, 0.9), 0.6, 0.85) * 0.5, (0.2, 0.17, 0.145), 0.95)
	return s


def snow():
	"""Old snow with soot on it."""
	s = Surface(4.0, 0.5, 0.62, tint=0.0)
	drift, fine = noise(131, 1, 14, 1.3, (0.6, 1.0)), noise(132, 20, 400, 0.7)
	s.h += (drift - 0.5) * 0.08 + (fine - 0.5) * 0.012
	s.rgb = np.array([0.70, 0.745, 0.80]) * (0.88 + 0.16 * drift + 0.12 * (fine - 0.5))[..., None]
	s.coat(smooth(noise(133, 2, 90, 0.9), 0.62, 0.9) * 0.3, (0.3, 0.29, 0.3), 0.8)
	return s


def mud():
	"""Churned, wet ground with tracks through it."""
	s = Surface(3.0, 0.5, 0.55, tint=0.0)
	big, fine = noise(141, 1, 14, 1.1), noise(142, 14, 300, 0.8)
	s.h += (big - 0.5) * 0.06 + (fine - 0.5) * 0.02
	s.rgb = np.array([0.10, 0.08, 0.066]) * (0.6 + 0.6 * big + 0.6 * (fine - 0.5))[..., None]
	first, second, who = cells(143, 26)
	s.h += np.clip((second - first) * 26 - 0.2, 0, 1) * 0.012 * (who > 0.5)
	return s


KIT = [concrete, slab, armour, plate, corrugated, tread, cloth, trims, decals, gunmetal]
LAND = [ash, rock, road, snow, mud]


def save(name, layers):
	"""One picture with all layers below each other."""
	pixels = np.concatenate(layers).astype(np.float32)
	picture = bpy.data.images.new(name, pixels.shape[1], len(pixels), alpha=True)
	picture.colorspace_settings.name = "Non-Color"
	picture.alpha_mode = "CHANNEL_PACKED"
	# Blender counts rows from the bottom.
	picture.pixels.foreach_set(pixels[::-1].ravel())
	picture.filepath_raw, picture.file_format = str(ROOT / f"look/{name}.webp"), "WEBP"
	picture.save(quality=100)
	bpy.data.images.remove(picture)


def make(name, what):
	paints, reliefs = zip(*(make_one().packed() for make_one in what))
	save(name + "_paint", paints)
	save(name + "_relief", reliefs)


def fine_grain():
	"""Too fine for the layers, and laid over all of them: two slopes, a roughness, and big blotches in alpha."""
	h = (noise(151, 16, 500, 0.35) - 0.5) * 0.002
	s = Surface(0.5)
	s.h = h
	_, relief = s.packed()
	out = np.dstack([relief[..., 0], relief[..., 1], noise(152, 3, 300, 0.6), 0.1 + 0.9 * noise(153, 1, 16, 1.1)])
	save("grain", [out[::2, ::2]])


def boughs():
	"""Cut-outs for plants, a quarter each: a burnt bough, bare twigs, brambles, dry grass. Grey, so models tint them.
	The first two grow to the right, the others upward."""
	g = np.random.default_rng(140)
	colour, cover = np.full((N, N), 0.6), np.zeros((N, N))

	def stroke(q, x0, y0, x1, y1, w0, w1, tone):
		"""A line in quarter q, from 0 to 1, and as wide as this many pixels."""
		half = N // 2
		x0, x1 = (np.clip((x0, x1), 0.012, 0.988) + q % 2) * half
		y0, y1 = (np.clip((y0, y1), 0.012, 0.988) + q // 2) * half
		left, right = int(max(min(x0, x1) - 5, 0)), int(min(max(x0, x1) + 6, N))
		top, bottom = int(max(min(y0, y1) - 5, 0)), int(min(max(y0, y1) + 6, N))
		yy, xx = np.mgrid[top:bottom, left:right] + 0.5
		dx, dy = x1 - x0, y1 - y0
		t = np.clip(((xx - x0) * dx + (yy - y0) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
		d = np.hypot(xx - x0 - t * dx, yy - y0 - t * dy)
		a = np.clip((w0 + (w1 - w0) * t) / 2 + 0.5 - d, 0, 1)
		colour[top:bottom, left:right] = colour[top:bottom, left:right] * (1 - a) + tone * a
		cover[top:bottom, left:right] = np.maximum(cover[top:bottom, left:right], a)

	def line(q, points, w0, w1, tone):
		n = len(points) - 1
		for i in range(n):
			stroke(q, *points[i], *points[i + 1], w0 + (w1 - w0) * i / n, w0 + (w1 - w0) * (i + 1) / n, tone)

	# 0: the bough. Its needles are thin, and whole twigs are missing.
	stem = [(t, 0.42 + 0.16 * t * t) for t in np.linspace(0.0, 0.97, 12)]
	for k in range(62):
		t = 0.05 + 0.92 * k / 62
		if g.random() < 0.12:
			continue
		side, long = (-1) ** k, (0.42 * (1 - t) ** 0.7 + 0.06) * g.uniform(0.55, 1.05)
		x, y = t, 0.42 + 0.16 * t * t
		angle = side * g.uniform(0.75, 1.1)
		twig = [(x + math.cos(angle) * long * s, y + math.sin(angle) * long * s + 0.1 * long * s * s) for s in np.linspace(0, 1, 6)]
		bare = g.uniform(0.0, 0.5) if g.random() < 0.6 else 1.0
		n = int(long * 150)
		for i in range(n):
			s = (i + 0.5) / n
			if s < bare * 0.6 and bare < 1.0 or g.random() < 0.12:
				continue
			at = np.array(twig[0]) + (np.array(twig[-1]) - twig[0]) * s
			for way in (-1, 1):
				lean = angle + way * g.uniform(0.45, 0.95)
				far = g.uniform(0.028, 0.05) * (1.1 - 0.5 * s)
				stroke(0, at[0], at[1], at[0] + math.cos(lean) * far, at[1] + math.sin(lean) * far + 0.006, 1.9, 1.0, g.uniform(0.55, 1.0))
		line(0, twig, 2.4, 1.2, 0.42)
	line(0, stem, 5.5, 2.0, 0.36)

	# 1: twigs, forking until they're as thin as they can get.
	def fork(x, y, angle, long, wide, level):
		points = [(x, y)]
		for _ in range(4):
			angle += g.normal(0, 0.09)
			x, y = x + math.cos(angle) * long / 4, y + math.sin(angle) * long / 4
			points.append((x, y))
		line(1, points, wide, wide * 0.7, g.uniform(0.62, 0.9))
		if level < 5:
			for k in range(3 if level < 2 else 2):
				px, py = points[(4, 2, 3)[k]]
				fork(px, py, angle + (g.uniform(-0.2, 0.15), g.uniform(0.35, 0.75), -g.uniform(0.35, 0.75))[k] * (1 if g.random() < 0.8 else -1), long * g.uniform(0.62, 0.86), wide * 0.68, level + 1)
	fork(0.0, 0.5, 0.0, 0.27, 7.5, 0)

	# 2: brambles.
	for layer in range(3):
		for k in range(17):
			x, way = 0.5 + g.normal(0, 0.09), g.uniform(-1, 1)
			tall = g.uniform(0.55, 0.97) * (1.0 - 0.3 * abs(way))
			cane = [(x + way * 0.5 * s ** 1.4, 1.0 - tall * (1.0 - (1.0 - s) ** 1.7) + 0.2 * abs(way) * s ** 4) for s in np.linspace(0, 1, 9)]
			tone = 0.3 + 0.13 * layer
			line(2, cane, 4.2, 1.6, tone)
			for i in range(34):
				s = g.uniform(0.04, 1.0) * 8
				a, b = np.array(cane[int(min(s, 7.99))]), np.array(cane[int(min(s, 7.99)) + 1])
				at, lean = a + (b - a) * (s % 1.0), g.uniform(0, math.tau)
				far = g.uniform(0.02, 0.05)
				tip = at + np.array((math.cos(lean), math.sin(lean) * 0.8)) * far
				if i % 4 == 0:
					stroke(2, *at, *(at + (tip - at) * 0.6), 2.0, 0.8, tone * 0.8)
				else:
					middle = (at + tip) / 2
					bright = g.uniform(0.5, 0.75) + 0.12 * layer
					stroke(2, *at, *middle, 1.5, 8.5, bright)
					stroke(2, *middle, *tip, 8.5, 1.0, bright)

	# 3: grass that dried up standing.
	for k in range(150):
		x, way = 0.5 + g.normal(0, 0.13), g.normal(0, 0.24)
		tall = g.uniform(0.35, 0.97) * (1.0 - 0.7 * abs(way))
		blade = [(x + way * s ** 2, 1.0 - tall * (s - 0.18 * abs(way) * s ** 3)) for s in np.linspace(0, 1, 7)]
		tone = g.uniform(0.45, 0.85)
		line(3, blade, g.uniform(2.6, 4.6), 1.0, tone)
		if k % 5 == 0:
			for i in range(16):
				s = 0.76 + 0.24 * i / 16
				px, py = x + way * s ** 2, 1.0 - tall * (s - 0.18 * abs(way) * s ** 3)
				stroke(3, px, py, px + (-1) ** i * 0.016, py - 0.02, 3.0, 1.0, min(tone + 0.2, 1.0))

	image = bpy.data.images.new("leaves", N, N, alpha=True)
	out = np.dstack([colour, colour, colour, cover]).astype(np.float32)
	image.pixels.foreach_set(out[::-1].ravel())
	image.filepath_raw, image.file_format = str(ROOT / "look/leaves.webp"), "WEBP"
	image.save(quality=92)
	bpy.data.images.remove(image)


def cloud(seed, burns=False, dense=17.0, far=0.82, lumps=3):
	"""Smoke that's lit from above, or a ball of fire. Returns how bright it is and how much it hides, 512 x 512. It adds up
	what a ray meets on its way through a block of 256 x 256 x 256."""
	n = 256
	line = ((np.arange(n) + 0.5) / n * 2.0 - 1.0).astype(np.float32)
	# From the front to the back, from the top down, and from left to right.
	deep, down, right = line[:, None, None], line[None, :, None], line[None, None, :]
	f = np.fft.fftfreq(n) * n
	rate = np.sqrt(f[:, None, None] ** 2 + f[None, :, None] ** 2 + np.arange(n // 2 + 1)[None, None, :] ** 2).astype(np.float32)

	def field(which, low, high, beta):
		"""noise(), but in a block."""
		share = np.where((rate >= low) & (rate <= high), 1.0 / np.maximum(rate, 1e-6) ** beta, 0.0)
		out = np.fft.irfftn(np.fft.rfftn(np.random.default_rng(which).standard_normal((n, n, n), dtype=np.float32)) * share, s=(n, n, n))
		return (out / out.std()).astype(np.float32)

	# Round billows with creases between them.
	billows = 0.8 - np.abs(field(seed * 10 + 1, lumps, lumps * 14, 2.3))
	shape = (1.0 - np.sqrt(deep ** 2 + down ** 2 + right ** 2) / far) * 1.9 + billows * 0.42 + field(seed * 10 + 2, 1, 5, 2.0) * 0.3 - 0.25
	body = np.clip(shape * 2.2, 0.0, 1.0) * dense * 2.0 / n
	before = np.exp(-(np.cumsum(body, axis=0) - body))
	if burns:
		shines = np.clip(shape - 0.12, 0.0, 1.0) ** 1.5 * (0.5 + 0.5 * np.clip(billows, 0.0, 1.0))
		light = (body * before * shines).sum(axis=0) * 2.6
	else:
		above = np.exp(-(np.cumsum(body, axis=1) - body) * 0.5)
		light = (body * before * (0.16 + 0.84 * above)).sum(axis=0)
	cover = 1.0 - np.exp(-body.sum(axis=0))
	light = light / np.maximum(cover, 0.03)
	fade = np.clip((0.99 - np.hypot(*np.meshgrid(line, line))) / 0.2, 0.0, 1.0)
	double = lambda a: np.kron(a, np.ones((2, 2)))
	return double(np.clip(light / np.percentile(light[cover > 0.5], 98), 0.0, 1.0)), double(cover * fade)


def effects():
	"""look/effects.webp: 4 x 4 pictures of what doesn't last. 0-1 flashes, 2-3 fire, 4-6 smoke, 7 dust, 8-9 sparks, 10 a
	hole in stone, 11 a hole in metal, 12 burnt ground, 13 a shock wave, 14 embers, 15 a bullet in flight.

	Red is how hot it is, or how much light falls on it. Alpha is how thick it is. world/effect.gdshader does the rest.
	"""
	size, g = 512, np.random.default_rng(17)
	line = (np.arange(size) + 0.5) / size * 2.0 - 1.0
	x, y = np.meshgrid(line, line)
	r, turn = np.hypot(x, y), np.arctan2(y, x)
	picked = lambda seed, low, high, beta=1.0: noise(seed, low, high, beta)[:size, :size]
	around = lambda n, phase=0.0: 0.5 + 0.5 * np.cos(turn * n + phase)
	edge = lambda far=0.98, soft=0.25: np.clip((far - r) / soft, 0.0, 1.0)

	def flash(points, long, seed):
		lobes = sum(np.exp(-np.abs((turn - a + np.pi) % math.tau - np.pi) * wide) * reach for a, wide, reach in points)
		body = np.clip(1.25 - r / np.maximum(lobes * long, 0.05), 0.0, 1.0) ** 1.6
		core = np.exp(-(r / 0.2) ** 2)
		heat = np.clip(body * (0.55 + 0.75 * picked(seed, 5, 40)) + core * 1.2, 0.0, 1.0) * edge()
		return heat, heat

	def burst(count, seed, thin):
		"""Sparks that fly off in all directions."""
		q = np.random.default_rng(seed)
		heat = np.zeros_like(x)
		for _ in range(count):
			a, far = q.uniform(0, math.tau), q.uniform(0.35, 0.96)
			start = far * q.uniform(0.3, 0.8)
			along, off = x * math.cos(a) + y * math.sin(a), np.abs(-x * math.sin(a) + y * math.cos(a) + 0.12 * (x * x + y * y) * q.uniform(-0.6, 0.6))
			t = np.clip((along - start) / (far - start), 0.0, 1.0)
			inside_ = (along > start) & (along < far)
			heat = np.maximum(heat, inside_ * np.clip(1.0 - off / (thin * (0.4 + t)), 0.0, 1.0) * (0.35 + 0.65 * t))
		return heat, heat

	def crater(metal):
		rough = picked(91 + metal, 3, 40) - 0.5
		far = r + rough * (0.05 if metal else 0.2)
		tone, thick = np.full_like(x, 0.5), np.zeros_like(x)
		if metal:
			rim = np.exp(-((far - 0.36) / 0.055) ** 2)
			tone = np.where(far < 0.32, 0.0, 0.25 + 0.75 * rim * (0.6 + 0.4 * around(1, 0.8)))
			thick = np.clip((0.52 - far) / 0.12, 0.0, 1.0)
		else:
			tone = np.clip((far - 0.12) / 0.42, 0.0, 1.0) * 0.75 + rough * 0.3
			thick = np.clip((0.62 - far) / 0.2, 0.0, 1.0)
			for _ in range(7):
				a, long = g.uniform(0, math.tau), g.uniform(0.5, 0.95)
				off = np.abs(-x * math.sin(a) + y * math.cos(a) + rough * 0.14)
				crack = (x * math.cos(a) + y * math.sin(a) > 0.1) * np.clip(1.0 - off / 0.016, 0.0, 1.0) * np.clip((long - r) / 0.2, 0.0, 1.0)
				tone, thick = np.where(crack > 0.2, 0.04, tone), np.maximum(thick, crack)
		return np.clip(tone, 0.0, 1.0), thick * edge()

	def scorch():
		streaks = picked(95, 3, 60, 0.9)
		rays = 0.5 + 0.5 * np.sin(turn * 23 + picked(96, 1, 6) * 14.0)
		thick = np.clip(1.08 - r * (1.15 + 0.45 * rays) + (streaks - 0.5) * 0.5, 0.0, 1.0)
		return np.clip(0.06 + 0.5 * r + (streaks - 0.5) * 0.3, 0.0, 1.0), np.clip(thick * 1.5, 0.0, 0.96) * edge()

	def wave():
		far = 0.82 + (picked(97, 1, 8) - 0.5) * 0.06
		body = np.exp(-((r - far) / 0.05) ** 2) + 0.35 * np.exp(-((r - far + 0.12) / 0.12) ** 2)
		return np.clip(body, 0.0, 1.0) * edge(1.0, 0.08), np.clip(body, 0.0, 1.0) * edge(1.0, 0.08)

	def embers():
		heat = np.zeros_like(x)
		for _ in range(70):
			a, far, big = g.uniform(0, math.tau), math.sqrt(g.uniform(0, 0.9)), g.uniform(0.006, 0.02)
			heat = np.maximum(heat, np.clip(1.3 - np.hypot(x - math.cos(a) * far, y - math.sin(a) * far) / big, 0.0, 1.0) * g.uniform(0.4, 1.0))
		return heat, heat

	def bullet():
		along = np.clip((x + 1.0) / 2.0, 0.0, 1.0)
		heat = np.exp(-(y / 0.2) ** 2) * along ** 1.6 * np.clip((1.0 - x) / 0.06, 0.0, 1.0)
		return heat, heat

	star = [(a, 5.0, 0.55 + 0.45 * (i % 2)) for i, a in enumerate(np.linspace(0, math.tau, 6, endpoint=False) + 0.3 - np.pi)]
	cross = [(-2.7, 4.0, 0.7), (-1.55, 7.0, 1.0), (-0.3, 4.5, 0.75), (0.9, 6.0, 0.6), (2.0, 4.2, 0.95)]
	made = [flash(star, 0.95, 71), flash(cross, 0.95, 72), cloud(1, True), cloud(2, True), cloud(3), cloud(4), cloud(5, lumps=2),
		cloud(6, dense=6.0, lumps=4, far=0.72), burst(46, 5, 0.014), burst(26, 6, 0.02), crater(0), crater(1), scorch(), wave(), embers(), bullet()]
	out = np.zeros((N, N, 4), dtype=np.float32)
	for i, (tone, thick) in enumerate(made):
		half = lambda a: a.reshape(size // 2, 2, size // 2, 2).mean(axis=(1, 3))
		row, column = i // 4 * 256, i % 4 * 256
		out[row:row + 256, column:column + 256, :3] = half(tone)[..., None]
		out[row:row + 256, column:column + 256, 3] = np.maximum(half(thick), 1.01 / 255)
	image = bpy.data.images.new("effects", N, N, alpha=True)
	image.alpha_mode, image.colorspace_settings.name = "CHANNEL_PACKED", "Non-Color"
	image.pixels.foreach_set(out[::-1].ravel())
	image.filepath_raw, image.file_format = str(ROOT / "look/effects.webp"), "WEBP"
	image.save(quality=92)
	bpy.data.images.remove(image)


for which in WHICH or ["kit", "land", "grain", "leaves", "effects"]:
	if which == "leaves":
		boughs()
	elif which == "effects":
		effects()
	elif which == "grain":
		fine_grain()
	else:
		make(which, KIT if which == "kit" else LAND)
	print("made", which)
