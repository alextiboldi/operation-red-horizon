"""Make a downloaded model ready for the game, as a prop.

python3 tools/prepare_prop.py downloaded.glb world/props/name.glb --height 2.5 [options]

The input is a .glb or a .gltf. The result is one mesh with one material and no textures, coloured per vertex,
standing on its origin, sized in metres, with toned-down colours.

--height, --long, --scale    the height or the longest side in metres, or a plain multiplier
--colour Material=r,g,b      paint a material this colour (sRGB), instead of toning its own colour down
--colour '#rrggbb=r,g,b'     the same for one colour of a model's palette picture
--drop Name                  leave out a material or a mesh node
--turn DEGREES               turn it around the y axis
--tris N                     simplify to about N triangles (needs npx, for gltf-transform)
--snow                       paint the faces that point up white
--list                       only list the materials
"""
import argparse
import base64
import json
import math
import pathlib
import struct
import subprocess
import sys
import tempfile
import urllib.parse
import zlib

from glb import Model, Writer, to_srgb

SNOW = (0.74, 0.77, 0.8)


class Source(Model):
	"""A .glb or .gltf file, with all its buffers joined into one."""

	def __init__(self, path: pathlib.Path):
		raw = path.read_bytes()
		if raw[:4] == b"glTF":
			super().__init__(raw)
			return
		self.data, self.blob = json.loads(raw), b""
		starts = []
		for buffer in self.data["buffers"]:
			uri = buffer["uri"]
			if uri.startswith("data:"):
				content = base64.b64decode(uri.split(",", 1)[1])
			else:
				other = (path.parent / urllib.parse.unquote(uri)).resolve()
				assert other.parent == path.parent.resolve(), f"the buffer {uri} is not beside the model"
				content = other.read_bytes()
			starts.append(len(self.blob))
			self.blob += content + b"\0" * (-len(content) % 4)
		for view in self.data["bufferViews"]:
			view["byteOffset"] = view.get("byteOffset", 0) + starts[view["buffer"]]
		self.nodes = self.data["nodes"]
		self.parent = {child: i for i, node in enumerate(self.nodes) for child in node.get("children", [])}


def read_png(data: bytes):
	"""The size and pixel rows of a plain 8-bit PNG, which is all a palette picture needs."""
	assert data[:8] == b"\x89PNG\r\n\x1a\n", "only PNG textures"
	width, height, depth, kind, _, _, interlace = struct.unpack(">IIBBBBB", data[16:29])
	assert depth == 8 and kind in (2, 6) and not interlace, "only plain 8-bit RGB or RGBA textures"
	step, chunks, at = 3 if kind == 2 else 4, b"", 8
	while at < len(data):
		length = struct.unpack(">I", data[at:at + 4])[0]
		if data[at + 4:at + 8] == b"IDAT":
			chunks += data[at + 8:at + 8 + length]
		at += length + 12
	raw, above, rows = zlib.decompress(chunks), bytes(width * step), []
	for y in range(height):
		start = y * (width * step + 1)
		filtering, row = raw[start], bytearray(raw[start + 1:start + 1 + width * step])
		for i in range(len(row)):
			left, up, corner = row[i - step] if i >= step else 0, above[i], above[i - step] if i >= step else 0
			guess = left + up - corner
			near = min((left, up, corner), key=lambda value: abs(guess - value))
			row[i] = (row[i] + (0, left, up, (left + up) // 2, near)[filtering]) & 255
		above = row
		rows.append(row)
	return width, height, step, rows


def picture_of(model: Model, surface: dict):
	image = model.data["images"][model.data["textures"][surface["baseColorTexture"]["index"]]["source"]]
	view = model.data["bufferViews"][image["bufferView"]]
	start = view.get("byteOffset", 0)
	return read_png(model.blob[start:start + view["byteLength"]])


def unit(v):
	length = math.hypot(*v) or 1.0
	return tuple(value / length for value in v)


def face_normal(a, b, c):
	u, v = [b[i] - a[i] for i in range(3)], [c[i] - a[i] for i in range(3)]
	return unit((u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]))


def flat(points, colour):
	"""One flat-shaded triangle."""
	normal = face_normal(*points)
	return tuple((tuple(point), normal, colour) for point in points)


def tone(colour):
	"""Less saturated and darker, so bright toy colours fit a grounded game."""
	grey = 0.3 * colour[0] + 0.6 * colour[1] + 0.1 * colour[2]
	return tuple((grey + (value - grey) * 0.75) * 0.82 for value in colour)


def triangles_of(model: Model, colours: dict, drop: list):
	"""Every triangle as three (position, normal, colour) corners, where the model's nodes put them."""
	triangles = []
	for i, node in enumerate(model.nodes):
		if "mesh" not in node or node.get("name") in drop:
			continue
		world = model.world(i)
		m = [row[:3] for row in world[:3]]
		cofactors = [[m[(r + 1) % 3][(c + 1) % 3] * m[(r + 2) % 3][(c + 2) % 3] - m[(r + 1) % 3][(c + 2) % 3] * m[(r + 2) % 3][(c + 1) % 3]
			for c in range(3)] for r in range(3)]
		mirrored = sum(m[0][c] * cofactors[0][c] for c in range(3)) < 0
		for piece in model.data["meshes"][node["mesh"]]["primitives"]:
			assert piece.get("mode", 4) == 4, "this only handles triangles"
			material = model.data["materials"][piece["material"]]
			name, surface = material.get("name"), material.get("pbrMetallicRoughness", {})
			if name in drop:
				continue
			positions = [tuple(sum(row[k] * p[k] for k in range(3)) + row[3] for row in world[:3])
				for p in model.read(piece["attributes"]["POSITION"])]
			normals = [unit([sum(row[k] * n[k] for k in range(3)) * (-1 if mirrored else 1) for row in cofactors])
				for n in model.read(piece["attributes"]["NORMAL"])]
			paint = colours.get(name)
			picture = uvs = None
			if paint is None and "baseColorTexture" in surface:
				picture, uvs = picture_of(model, surface), model.read(piece["attributes"]["TEXCOORD_0"])
			elif paint is None:
				paint = tone([to_srgb(value) for value in surface.get("baseColorFactor", (1, 1, 1))[:3]])
			order = [n for (n,) in model.read(piece["indices"])] if "indices" in piece else range(len(positions))
			for k in range(0, len(order), 3):
				three = order[k:k + 3]
				colour = paint
				if picture:
					# One colour per triangle, from the middle of it on the picture.
					width, height, step, rows = picture
					u, v = (sum(uvs[n][axis] for n in three) / 3 % 1.0 for axis in (0, 1))
					x, y = int(u * width), int(v * height)
					colour = tone([value / 255 for value in rows[y][x * step:x * step + 3]])
					colour = colours.get("#" + bytes(rows[y][x * step:x * step + 3]).hex(), colour)
				a, b, c = [(positions[n], normals[n], tuple(colour) + (1.0,)) for n in three]
				triangles.append((a, c, b) if mirrored else (a, b, c))
	return triangles


def pack(meshes: dict, pivots: dict | None = None, double_sided: bool = False) -> bytes:
	"""A GLB with a node for each mesh. A pivot moves a node's origin, for the parts that spin."""
	out, described, nodes = Writer(), [], []
	for name, triangles in meshes.items():
		pivot = (pivots or {}).get(name, (0, 0, 0))
		seen, indices = {}, []
		for position, normal, colour in (corner for triangle in triangles for corner in triangle):
			corner = (tuple(round(position[i] - pivot[i], 4) for i in range(3)), tuple(round(v, 3) for v in normal),
				tuple(round(v * 255) for v in colour))
			indices.append((seen.setdefault(corner, len(seen)),))
		positions, normals, colours = zip(*seen)
		nodes.append({"name": name, "mesh": len(described), "translation": list(pivot)})
		described.append({"name": name, "primitives": [{"material": 0, "indices": out.indices(indices, len(seen)), "attributes": {
			"POSITION": out.positions(positions),
			"NORMAL": out.write(normals, "VEC3", 5126),
			"COLOR_0": out.write(colours, "VEC4", 5121, normalized=True)}}]})
	return out.pack({
		"asset": {"version": "2.0", "generator": "tools/prepare_prop.py"},
		"scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": described,
		"materials": [{"name": "Prop", "doubleSided": double_sided,
			"pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.9}}]})


def simplify(triangles, target: int):
	"""Fewer triangles, by gltf-transform (meshoptimizer). Corners are welded first, or flat shading stops it."""
	welded = [tuple((tuple(round(v, 4) for v in p), (0.0, 1.0, 0.0), c) for p, _, c in t) for t in triangles]
	with tempfile.TemporaryDirectory() as folder:
		before, after = pathlib.Path(folder, "in.glb"), pathlib.Path(folder, "out.glb")
		before.write_bytes(pack({"Mesh": welded}))
		subprocess.run(["npx", "-y", "@gltf-transform/cli@4", "simplify", str(before), str(after),
			"--ratio", f"{target / len(triangles):.4f}", "--error", "0.1"], check=True, capture_output=True)
		model = Source(after)
		result = []
		for mesh in model.data["meshes"]:
			for piece in mesh["primitives"]:
				positions = model.read(piece["attributes"]["POSITION"])
				colours = [tuple(v / 255 for v in c) for c in model.read(piece["attributes"]["COLOR_0"])]
				indices = [n for (n,) in model.read(piece["indices"])]
				for k in range(0, len(indices), 3):
					three = indices[k:k + 3]
					result.append(flat([positions[n] for n in three], colours[three[0]]))
	return result


def fit(triangles, height=None, long=None, scale=None, turn=0.0):
	"""Turns, sizes, and stands the model on the middle of its base."""
	cos, sin = math.cos(math.radians(turn)), math.sin(math.radians(turn))
	spin = lambda v: (v[0] * cos + v[2] * sin, v[1], v[2] * cos - v[0] * sin)
	triangles = [tuple((spin(p), spin(n), c) for p, n, c in t) for t in triangles]
	points = [p for t in triangles for p, _, _ in t]
	low, high = [min(p[i] for p in points) for i in range(3)], [max(p[i] for p in points) for i in range(3)]
	size = [high[i] - low[i] for i in range(3)]
	factor = height / size[1] if height else long / max(size) if long else scale or 1.0
	base = ((low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2)
	return [tuple((tuple((p[i] - base[i]) * factor for i in range(3)), n, c) for p, n, c in t) for t in triangles]


def snow(triangles):
	return [tuple((p, n, SNOW + (1.0,)) for p, n, _ in t) if face_normal(*(p for p, _, _ in t))[1] > 0.45 else t
		for t in triangles]


def measure(triangles):
	points = [p for t in triangles for p, _, _ in t]
	return [max(p[i] for p in points) - min(p[i] for p in points) for i in range(3)]


def main() -> None:
	options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	options.add_argument("source", type=pathlib.Path)
	options.add_argument("target", type=pathlib.Path, nargs="?")
	for name in ("--height", "--long", "--scale"):
		options.add_argument(name, type=float)
	options.add_argument("--turn", type=float, default=0.0)
	options.add_argument("--tris", type=int)
	options.add_argument("--colour", action="append", default=[])
	options.add_argument("--drop", action="append", default=[])
	options.add_argument("--snow", action="store_true")
	options.add_argument("--list", action="store_true")
	args = options.parse_args()
	model = Source(args.source)
	if args.list:
		for material in model.data["materials"]:
			print(material.get("name"), [round(to_srgb(v), 2) for v in material.get("pbrMetallicRoughness", {}).get("baseColorFactor", (1, 1, 1))[:3]])
		return
	assert args.target, "where should it go?"
	colours = {name: tuple(float(v) for v in rgb.split(",")) for name, rgb in (item.split("=") for item in args.colour)}
	triangles = fit(triangles_of(model, colours, args.drop), args.height, args.long, args.scale, args.turn)
	if args.tris and len(triangles) > args.tris:
		triangles = fit(simplify(triangles, args.tris), args.height, args.long)
	if args.snow:
		triangles = snow(triangles)
	args.target.write_bytes(pack({args.target.stem: triangles}))
	print(f"{args.target}: " + " x ".join(f"{v:.2f}" for v in measure(triangles))
		+ f" m, {len(triangles)} triangles, {args.target.stat().st_size:,} bytes")


if __name__ == "__main__":
	sys.exit(main())
