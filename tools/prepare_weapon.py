"""Make a Quaternius weapon ready for the game.

python3 tools/prepare_weapon.py downloaded.glb                      list its parts
python3 tools/prepare_weapon.py downloaded.glb weapons/name.glb     convert it
python3 tools/prepare_weapon.py downloaded.glb weapons/name.glb 5   convert it, with part 5 as the magazine

More can follow, with part numbers from the list and sizes in metres in the finished weapon:
  Stock=2 Barrel=1,8         these parts become a mesh of their own with this name ("5" is short for Magazine=5)
  Drop=0                     leave these parts out
  scale=1.08                 make it bigger or smaller than the pack has it
  box=Name:x,y,z,w,h,d,COLOUR       add a box around (x, y, z) to that mesh, in a colour of make_props.py
  tube=Name:z1,z2,y,radius,COLOUR   add a cylinder along the barrel
  fold=Name:other.glb,x,y,z  add another model there, such as the bipod, with its legs folded back
  clear=Name:height          see through that scope: take out its lenses, and keep its mounts below this height

The guns in the game were made like this, from the files of those names on poly.pizza:
  rifle    Assault_Rifle__Bgvuu4CUMV 3 Stock=2
  smg      Submachine_Gun__7ehatxr7FY scale=1.08 Magazine=5 Stock=2,23 Barrel=3
  sniper   Sniper_Rifle__XCIC2Ae4Rb scale=1.09 Barrel=2 Stock=3 Scope=0 clear=Scope:0.072
           box=Magazine:0,-0.03,-0.188,0.028,0.05,0.075,BLACK
  shotgun  Shotgun__ZmPTnh7njL scale=1.08 Barrel=0,10 Stock=2 tube=Magazine:-0.105,-0.16,-0.008,0.01,RED
           tube=Magazine:-0.092,-0.105,-0.008,0.0105,SAND
  heavy    Assault_Rifle__K2lXTYFSLC scale=1.15 Drop=0 Barrel=1,8 Stock=6 box=Magazine:0,-0.01,-0.2,0.09,0.12,0.11,DARK_OLIVE
           box=Magazine:0,0.058,-0.2,0.03,0.03,0.07,BLACK tube=Barrel:-0.5,-0.8,0.106,0.011,BLACK
           tube=Barrel:-0.8,-0.835,0.106,0.015,BLACK box=Barrel:0,0.163,-0.671,0.004,0.016,0.006,BLACK
           fold=Gun:Bipod__Ugy8tjR3Ju.glb,0,0.083,-0.68

- Merges its pieces into one mesh, coloured per vertex, because each piece costs its own draw calls.
- Scales it to metres and points it forward the way Godot does, along -Z. The pack points guns along +X.
- Keeps the magazine as a mesh of its own, so a reload can take it out, and any other part the gunsmith swaps.
"""
import sys

import make_props
from glb import Model, Writer

SCALE = 0.16


def corners_of(model: Model):
	"""Every triangle as three (position, normal, colour) corners, turned and scaled for the game."""
	triangles = []
	for i, node in enumerate(model.nodes):
		if "mesh" not in node:
			continue
		world = model.world(i)
		def turn(point, move):
			x, y, z = (sum(row[k] * point[k] for k in range(3)) + row[3] * move for row in world[:3])
			return z, y, -x
		for piece in model.data["meshes"][node["mesh"]]["primitives"]:
			colour = model.colour(piece)
			positions = [tuple(value * SCALE for value in turn(p, 1)) for p in model.read(piece["attributes"]["POSITION"])]
			normals = []
			for normal in model.read(piece["attributes"]["NORMAL"]):
				x, y, z = turn(normal, 0)
				length = (x * x + y * y + z * z) ** 0.5
				normals.append((x / length, y / length, z / length))
			corners = [(positions[i], normals[i], colour) for (i,) in model.read(piece["indices"])]
			triangles += [tuple(corners[k:k + 3]) for k in range(0, len(corners), 3)]
	return triangles


def parts_of(triangles):
	"""Groups triangles that touch, biggest group first."""
	leader = {}
	def find(point):
		while leader.setdefault(point, point) != point:
			leader[point] = leader[leader[point]]
			point = leader[point]
		return point
	key = lambda corner: tuple(round(value, 4) for value in corner[0])
	for a, b, c in triangles:
		leader[find(key(a))] = find(key(b))
		leader[find(key(b))] = find(key(c))
	parts = {}
	for triangle in triangles:
		parts.setdefault(find(key(triangle[0])), []).append(triangle)
	return sorted(parts.values(), key=len, reverse=True)


def pack(meshes: dict) -> bytes:
	out, described = Writer(), []
	for name, triangles in meshes.items():
		seen, indices = {}, []
		for corner in (corner for triangle in triangles for corner in triangle):
			indices.append((seen.setdefault(corner, len(seen)),))
		positions, normals, colours = zip(*seen)
		described.append({"name": name, "primitives": [{"material": 0, "indices": out.indices(indices, len(seen)), "attributes": {
			"POSITION": out.positions(positions),
			"NORMAL": out.write(normals, "VEC3", 5126),
			"COLOR_0": out.write(colours, "VEC4", 5126)}}]})
	return out.pack({
		"asset": {"version": "2.0", "generator": "tools/prepare_weapon.py"},
		"scene": 0, "scenes": [{"nodes": list(range(len(described)))}],
		"nodes": [{"name": mesh["name"], "mesh": i} for i, mesh in enumerate(described)], "meshes": described,
		"materials": [{"name": "Weapon", "pbrMetallicRoughness": {"metallicFactor": 0.3, "roughnessFactor": 0.6}}]})


def build(parts, args):
	"""The meshes of the finished weapon, by name."""
	scale, names, extra = 1.0, {}, []
	for arg in args:
		key, _, value = arg.rpartition("=")
		if key == "scale":
			scale = float(value)
		elif key in ("box", "tube", "fold", "clear"):
			extra.append((key, *value.split(":", 1)))
		else:
			for number in value.split(","):
				assert int(number) not in names, f"part {number} is named twice"
				names[int(number)] = key or "Magazine"

	def resize(triangles):
		return [tuple((tuple(v * scale for v in p), n, c) for p, n, c in t) for t in triangles]

	meshes = {"Gun": []}
	for i, part in enumerate(parts):
		if names.get(i) != "Drop":
			meshes.setdefault(names.get(i, "Gun"), []).extend(resize(part))
	for kind, name, value in extra:
		fields = value.split(",")
		if kind == "clear":
			# Lenses are the pack's only blue faces, and mounts are lighter than the scope they hold.
			top = float(value)
			meshes[name] = [tuple(((p[0], min(p[1], top), p[2]) if c[0] > 0.2 else p, n, c) for p, n, c in t)
				for t in meshes[name] if t[0][2][2] < 2 * t[0][2][0]]
			continue
		if kind == "fold":
			x, y, z = map(float, fields[1:])
			turn = lambda v: (v[0] * 0.35, v[2], -v[1])
			with open(fields[0], "rb") as file:
				made = [tuple(((turn(p)[0] + x, turn(p)[1] + y, turn(p)[2] + z), turn(n), c) for p, n, c in t)
					for t in corners_of(Model(file.read()))]
		else:
			numbers, colour = [float(v) for v in fields[:-1]], getattr(make_props, fields[-1])
			if kind == "box":
				made = make_props.box(*numbers, colour)
			else:
				z1, z2, y, radius = numbers
				made = make_props.tube((0, y, z1), (0, y, z2), radius, colour)
		meshes.setdefault(name, []).extend(made)
	return meshes


if __name__ == "__main__":
	if len(sys.argv) < 2:
		sys.exit(__doc__)
	with open(sys.argv[1], "rb") as file:
		parts = parts_of(corners_of(Model(file.read())))
	if len(sys.argv) == 2:
		for i, part in enumerate(parts):
			points = [corner[0] for triangle in part for corner in triangle]
			print(f"{i:3}: {len(part):4} triangles, " + ", ".join(
				f"{axis} {min(p[k] for p in points):6.3f} to {max(p[k] for p in points):6.3f}" for k, axis in enumerate("xyz")))
		sys.exit()
	meshes = build(parts, sys.argv[3:])
	ready = pack(meshes)
	with open(sys.argv[2], "wb") as file:
		file.write(ready)
	every = [corner[0] for triangles in meshes.values() for triangle in triangles for corner in triangle]
	print(f"{sys.argv[2]}: {len(ready):,} bytes, {max(p[2] for p in every) - min(p[2] for p in every):.3f} m long, "
		f"{len(every) // 3} triangles, " + " ".join(meshes))
