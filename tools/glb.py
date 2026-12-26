"""Reading and writing GLB files, for the tools that prepare models."""
import json
import struct

FORMATS = {5121: "B", 5123: "H", 5125: "I", 5126: "f"}
WIDTHS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def multiply(a, b):
	return [[sum(a[r][k] * b[k][c] for k in range(4)) for c in range(4)] for r in range(4)]


def inverse(m):
	def cofactor(i, j):
		a, b, c, d = (i + 1) % 3, (i + 2) % 3, (j + 1) % 3, (j + 2) % 3
		return m[a][c] * m[b][d] - m[a][d] * m[b][c]
	size = sum(m[0][j] * cofactor(0, j) for j in range(3))
	turn = [[cofactor(j, i) / size for j in range(3)] for i in range(3)]
	return [row + [-sum(row[k] * m[k][3] for k in range(3))] for row in turn] + [[0, 0, 0, 1]]


def to_matrix(node):
	x, y, z, w = node.get("rotation", (0, 0, 0, 1))
	scale, move = node.get("scale", (1, 1, 1)), node.get("translation", (0, 0, 0))
	turn = [
		[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
		[2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
		[2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
	return [[turn[i][j] * scale[j] for j in range(3)] + [move[i]] for i in range(3)] + [[0, 0, 0, 1]]


def from_matrix(m):
	scale = [sum(m[i][j] ** 2 for i in range(3)) ** 0.5 for j in range(3)]
	r = [[m[i][j] / scale[j] for j in range(3)] for i in range(3)]
	turn = [0.0, 0.0, 0.0, 0.0]
	if r[0][0] + r[1][1] + r[2][2] > 0:
		k = 2 * (1 + r[0][0] + r[1][1] + r[2][2]) ** 0.5
		turn = [(r[2][1] - r[1][2]) / k, (r[0][2] - r[2][0]) / k, (r[1][0] - r[0][1]) / k, k / 4]
	else:
		i = max(range(3), key=lambda n: r[n][n])
		j, l = (i + 1) % 3, (i + 2) % 3
		k = 2 * (1 + r[i][i] - r[j][j] - r[l][l]) ** 0.5
		turn[i], turn[j], turn[l], turn[3] = k / 4, (r[j][i] + r[i][j]) / k, (r[l][i] + r[i][l]) / k, (r[l][j] - r[j][l]) / k
	return {"translation": [m[i][3] for i in range(3)], "rotation": turn, "scale": scale}


def to_srgb(value):
	return value * 12.92 if value <= 0.0031308 else 1.055 * value ** (1 / 2.4) - 0.055


class Model:
	"""A GLB file, opened for reading."""

	def __init__(self, source: bytes):
		length = struct.unpack("<I", source[12:16])[0]
		self.data, self.blob = json.loads(source[20:20 + length]), source[28 + length:]
		self.nodes = self.data["nodes"]
		self.parent = {child: i for i, node in enumerate(self.nodes) for child in node.get("children", [])}

	def read(self, index):
		accessor = self.data["accessors"][index]
		view = self.data["bufferViews"][accessor["bufferView"]]
		one = struct.Struct(f"<{WIDTHS[accessor['type']]}{FORMATS[accessor['componentType']]}")
		start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
		step = view.get("byteStride", one.size)
		return [one.unpack_from(self.blob, start + i * step) for i in range(accessor["count"])]

	def world(self, i):
		here = to_matrix(self.nodes[i])
		return multiply(self.world(self.parent[i]), here) if i in self.parent else here

	def colour(self, piece):
		"""A piece's plain colour, for painting its vertices.

		glTF says vertex colours are linear, but Godot's Compatibility renderer reads them as sRGB.
		"""
		material = self.data["materials"][piece["material"]]["pbrMetallicRoughness"]
		assert "baseColorTexture" not in material, "this only handles plain colours"
		return tuple(to_srgb(value) for value in material["baseColorFactor"][:3]) + (1.0,)


class Writer:
	"""Collects the numbers of a new GLB file, then packs them with its description."""

	def __init__(self):
		self.blob, self.views, self.accessors = b"", [], []

	def write(self, rows, kind, component, **extra):
		one = struct.Struct(f"<{WIDTHS[kind]}{FORMATS[component]}")
		packed = b"".join(one.pack(*row) for row in rows)
		self.views.append({"buffer": 0, "byteOffset": len(self.blob), "byteLength": len(packed)})
		self.accessors.append({"bufferView": len(self.views) - 1, "componentType": component, "count": len(rows), "type": kind} | extra)
		self.blob += packed + b"\0" * (-len(packed) % 4)
		return len(self.accessors) - 1

	def positions(self, rows):
		limits = {"min": [min(p[i] for p in rows) for i in range(3)], "max": [max(p[i] for p in rows) for i in range(3)]}
		return self.write(rows, "VEC3", 5126, **limits)

	def indices(self, rows, corners):
		return self.write(rows, "SCALAR", 5123 if corners < 65536 else 5125)

	def pack(self, document) -> bytes:
		document |= {"accessors": self.accessors, "bufferViews": self.views, "buffers": [{"byteLength": len(self.blob)}]}
		text = json.dumps(document, separators=(",", ":")).encode()
		text += b" " * (-len(text) % 4)
		return (b"glTF" + struct.pack("<III", 2, 28 + len(text) + len(self.blob), len(text)) + b"JSON" + text
			+ struct.pack("<I", len(self.blob)) + b"BIN\0" + self.blob)
