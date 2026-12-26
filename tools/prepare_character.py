"""Make a Quaternius character ready for the game.

python3 tools/prepare_character.py downloaded.glb characters/name.glb
python3 tools/prepare_character.py --look characters/looks/name.glb downloaded.glb:Head,Body,Legs,Feet [more.glb:Head]
    [--colour Material=r,g,b] [--colour Body/Material=r,g,b] [--add beret=r,g,b] [--bulk metres]

- Attaches the feet to the lower legs. The pack hangs them off the root, so clips borrowed from another
  skeleton would leave them behind.
- Puts it in the T-pose that Godot needs to match its bones to another skeleton's.
- Merges its pieces into one mesh, coloured per vertex. There are 9 or more, and each costs its own draw calls.
- Drops its own clips, and the empty markers at its fingertips that Godot would update every frame.

--look makes a new skin for a character that is already in the game (--like, characters/swat.glb by default), to
swap in at runtime. It takes pieces from one or more downloads, moves their vertices to that character's bones,
and keeps its skeleton, rest pose and bind matrices exactly. It can recolour them and add simple kit: beret,
cap (a peaked one), boonie, armband, plates.
"""
import argparse
import pathlib
import sys

from glb import Model, Writer, from_matrix, inverse, multiply, to_srgb
from make_props import box, tube


def difference(a, b):
	return max(abs(x - y) for row_a, row_b in zip(a, b) for x, y in zip(row_a, row_b))


def prepare(source: bytes) -> bytes:
	model = Model(source)
	nodes, skins, parent, read, world = model.nodes, model.data["skins"], model.parent, model.read, model.world
	named = {node.get("name"): i for i, node in enumerate(nodes)}

	# The T-pose is the one the mesh was attached to its bones in. The pose in the nodes is a relaxed stance.
	armature = world(named["CharacterArmature"])
	pose = {}
	for skin in skins:
		assert skin["joints"] == skins[0]["joints"], "the pieces use different bones"
		for joint, m in zip(skin["joints"], read(skin["inverseBindMatrices"])):
			bound = multiply(armature, inverse([[m[column * 4 + row] for column in range(4)] for row in range(4)]))
			assert difference(bound, pose.setdefault(joint, bound)) < 0.01, "the pieces disagree about the T-pose"
	for side in "LR":
		foot, leg = named[f"Foot.{side}"], named[f"LowerLeg.{side}"]
		nodes[parent[foot]]["children"].remove(foot)
		nodes[leg].setdefault("children", []).append(foot)
		parent[foot] = leg
	for joint, bound in pose.items():
		above = pose.get(parent[joint]) or world(parent[joint])
		nodes[joint] = {"name": nodes[joint]["name"], "children": nodes[joint].get("children", [])} | from_matrix(multiply(inverse(above), bound))
	for joint, bound in pose.items():
		assert difference(world(joint), bound) < 0.01, f"{nodes[joint]['name']} moved"

	# One mesh out of all the pieces.
	indices, corners = [], {"POSITION": [], "NORMAL": [], "JOINTS_0": [], "WEIGHTS_0": [], "COLOR_0": []}
	for piece in (piece for mesh in model.data["meshes"] for piece in mesh["primitives"]):
		first = len(corners["POSITION"])
		indices += [(i + first,) for (i,) in read(piece["indices"])]
		for name in ("POSITION", "NORMAL", "JOINTS_0", "WEIGHTS_0"):
			corners[name] += read(piece["attributes"][name])
		corners["COLOR_0"] += [model.colour(piece)] * (len(corners["POSITION"]) - first)

	# Keep the armature and bones, and put the mesh beside them.
	kept = {}
	def keep(i):
		kept[i] = len(kept)
		for child in nodes[i].get("children", []):
			if child in pose or any(k in pose for k in nodes[child].get("children", [])):
				keep(child)
	root = model.data["scenes"][0]["nodes"][0]
	keep(root)
	tidy = [nodes[i] | {"children": [kept[c] for c in nodes[i].get("children", []) if c in kept]} for i in kept]
	tidy[0]["children"].append(len(tidy))
	tidy.append({"name": "Mesh", "mesh": 0, "skin": 0})
	tidy = [{k: v for k, v in node.items() if k != "children" or v} for node in tidy]

	out = Writer()
	corner_count = len(corners["POSITION"])
	mesh = {"material": 0, "indices": out.indices(indices, corner_count), "attributes": {
		"POSITION": out.positions(corners["POSITION"]),
		"NORMAL": out.write(corners["NORMAL"], "VEC3", 5126),
		"COLOR_0": out.write(corners["COLOR_0"], "VEC4", 5126),
		"JOINTS_0": out.write(corners["JOINTS_0"], "VEC4", 5123),
		"WEIGHTS_0": out.write(corners["WEIGHTS_0"], "VEC4", 5126)}}
	surface = model.data["materials"][0]["pbrMetallicRoughness"]
	return out.pack({
		"asset": {"version": "2.0", "generator": "tools/prepare_character.py"},
		"scene": 0, "scenes": [{"nodes": [0]}], "nodes": tidy, "meshes": [{"name": "Mesh", "primitives": [mesh]}],
		"materials": [{"name": "Body", "pbrMetallicRoughness": {k: surface[k] for k in ("metallicFactor", "roughnessFactor")}}],
		"skins": [{"joints": [kept[j] for j in skins[0]["joints"]], "inverseBindMatrices": out.write(read(skins[0]["inverseBindMatrices"]), "MAT4", 5126)}]})


# The same bones under the names another pack gives them.
RENAMED = {"Hand.L": "Wrist.L", "Hand.R": "Wrist.R"}


def apply(m, point, move=1.0):
	return [sum(m[r][k] * point[k] for k in range(3)) + m[r][3] * move for r in range(3)]


def length_one(v):
	length = sum(value * value for value in v) ** 0.5 or 1.0
	return [value / length for value in v]


def bound_pose(model: Model, skin: dict):
	"""Where each bone of a skin was when the mesh was attached to it."""
	armature = model.world(next(i for i, node in enumerate(model.nodes) if node.get("name") == "CharacterArmature"))
	return armature, [multiply(armature, inverse([[m[column * 4 + row] for column in range(4)] for row in range(4)]))
		for m in model.read(skin["inverseBindMatrices"])]


def pieces_of(model: Model, wanted: list, colours: dict, bones: dict, bulk: float):
	"""Each wanted piece's corners, in the game's T-pose, weighted to the game's bones (by name)."""
	for node in model.nodes:
		if "mesh" not in node or not (part := next((w for w in wanted if model.data["meshes"][node["mesh"]]["name"].endswith(w)), None)):
			continue
		skin = model.data["skins"][node["skin"]]
		armature, poses = bound_pose(model, skin)
		names = [RENAMED.get(model.nodes[j]["name"], model.nodes[j]["name"]) for j in skin["joints"]]
		for piece in model.data["meshes"][node["mesh"]]["primitives"]:
			material = model.data["materials"][piece["material"]]
			flat_colour = colours.get(f"{part}/{material['name']}") or colours.get(material["name"]) or tuple(
				to_srgb(v) for v in material["pbrMetallicRoughness"]["baseColorFactor"][:3])
			read = {name: model.read(piece["attributes"][name]) for name in ("POSITION", "NORMAL", "JOINTS_0", "WEIGHTS_0")}
			corners = []
			for position, normal, joints, weights in zip(*read.values()):
				position, normal = apply(armature, position), length_one(apply(armature, normal, 0))
				weighted = [(names[j], w) for j, w in zip(joints, weights) if w > 0]
				assert all(name in bones for name, _ in weighted), f"no such bone here: {[n for n, _ in weighted]}"
				# Slide the vertex along with its bones, from where they were to where the game's are.
				for j, w in zip(joints, weights):
					if w > 0:
						position = [position[i] + w * (bones[names[j]][1][i][3] - poses[j][i][3]) / sum(weights) for i in range(3)]
				slots = [bones[name][0] for name, _ in weighted][:4]
				share = [w / sum(weights) for _, w in weighted][:4]
				corners.append((position, normal, (*flat_colour, 1.0),
					tuple(slots + [0] * (4 - len(slots))), tuple(share + [0.0] * (4 - len(share)))))
			if bulk and part != "Head":
				corners = swell(corners, bulk)
			yield part, material["name"], corners, [i for (i,) in model.read(piece["indices"])]


def swell(corners: list, bulk: float):
	"""Makes the body thicker, not the hands or the soles. Corners in one place move together, or cracks open."""
	outward = {}
	for position, normal, *_ in corners:
		total = outward.setdefault(tuple(round(v, 4) for v in position), [0.0, 0.0, 0.0])
		total[:] = [total[i] + normal[i] for i in range(3)]
	result = []
	for position, *rest in corners:
		if abs(position[0]) < 0.55 and position[1] > 0.15:
			way = length_one(outward[tuple(round(v, 4) for v in position)])
			position = [position[i] + way[i] * bulk for i in range(3)]
		result.append((position, *rest))
	return result


def around(points, low, high, axis):
	"""The middle and the half sizes of the points whose coordinate on `axis` is between low and high."""
	near = [p for p in points if low <= p[axis] <= high]
	assert near, "nothing to fit the kit around"
	least, most = [min(p[i] for p in near) for i in range(3)], [max(p[i] for p in near) for i in range(3)]
	return [(a + b) / 2 for a, b in zip(least, most)], [(b - a) / 2 for a, b in zip(least, most)]


def kit(name: str, colour: tuple, head: list, body: list, at: dict):
	"""Simple shapes worn by the character, as (bone, triangles). It faces +Z."""
	top = max(p[1] for p in head)
	(x, _, z), (w, _, d) = around(head, top - 0.11, top - 0.05, 1)
	black = (0.09, 0.09, 0.09)
	if name == "beret":
		return [("Head", tube((x, top - 0.055, z), (x + 0.015, top + 0.005, z), w + 0.012, colour, 10, w + 0.03)
			+ tube((x + 0.015, top + 0.005, z), (x + 0.025, top + 0.035, z - 0.01), w + 0.03, colour, 10, 0.03))]
	if name == "cap":
		top -= 0.025
		return [("Head", tube((x, top - 0.06, z), (x, top - 0.02, z), w + 0.008, black, 12)
			+ tube((x, top - 0.02, z), (x, top + 0.06, z + 0.012), w + 0.01, colour, 12, w + 0.05)
			+ box(x, top - 0.055, z + d + 0.03, w * 1.6, 0.014, 0.09, black)
			+ box(x, top + 0.005, z + d + 0.035, 0.035, 0.035, 0.012, (0.75, 0.6, 0.22)))]
	if name == "boonie":
		return [("Head", tube((x, top - 0.065, z), (x, top - 0.05, z), w + 0.085, colour, 10, w + 0.07)
			+ tube((x, top - 0.05, z), (x, top + 0.035, z), w + 0.015, colour, 10, w - 0.02))]
	if name == "armband":
		out = []
		for side, sign in (("L", 1),):
			start, end = at[f"UpperArm.{side}"], at[f"LowerArm.{side}"]
			a, b = (start[0] + (end[0] - start[0]) * t for t in (0.35, 0.72))
			middle, half = around([p for p in body if p[0] * sign > 0], min(a, b) - 0.02, max(a, b) + 0.02, 0)
			radius = min(max(half[1], half[2]) + 0.008, 0.085)
			out.append((f"UpperArm.{side}", tube((a, middle[1], middle[2]), (b, middle[1], middle[2]), radius, colour, 10)))
		return out
	if name == "plates":
		chest = at["Chest"][1]
		(_, _, cz), (_, _, deep) = around([p for p in body if abs(p[0]) < 0.14], chest - 0.12, chest + 0.02, 1)
		dark = (0.15, 0.16, 0.16)
		out = [("Chest", box(0, chest - 0.04, cz + deep + 0.015, 0.33, 0.27, 0.07, dark)
			+ box(0, chest - 0.02, cz - deep - 0.015, 0.34, 0.32, 0.07, dark)
			+ box(0, chest + 0.06, cz + deep + 0.052, 0.13, 0.045, 0.01, colour)),
			("Abdomen", box(0, at["Abdomen"][1] - 0.02, cz + deep - 0.005, 0.27, 0.13, 0.07, dark)),
			("Head", tube((x, top - 0.035, z), (x, top + 0.028, z), w * 0.95, colour, 10, w * 0.45))]
		for side, sign in (("L", 1), ("R", -1)):
			shoulder, knee, hip = at[f"UpperArm.{side}"], at[f"LowerLeg.{side}"], at[f"UpperLeg.{side}"]
			out.append((f"UpperArm.{side}", box(shoulder[0] + sign * 0.045, shoulder[1] + 0.05, shoulder[2], 0.19, 0.09, 0.2, colour)))
			out.append((f"UpperLeg.{side}", box(hip[0] * 1.15, (hip[1] + knee[1]) / 2 + 0.05, hip[2] + 0.1, 0.13, 0.24, 0.05, dark)))
			out.append((f"LowerLeg.{side}", box(knee[0], knee[1] - 0.01, knee[2] + 0.055, 0.12, 0.13, 0.06, dark)))
		return out
	raise SystemExit(f"no kit called {name}")


def look(like: pathlib.Path, sources: list, colours: dict, extras: list, bulk: float = 0.0) -> bytes:
	"""A new mesh on the skeleton of `like`. The sources are (path, piece names)."""
	game = Model(like.read_bytes())
	skin = game.data["skins"][0]
	armature, poses = bound_pose(game, skin)
	bones = {game.nodes[j]["name"]: (slot, pose) for slot, (j, pose) in enumerate(zip(skin["joints"], poses))}
	indices, corners, head, body = [], [], [], []
	for path, wanted in sources:
		for part, material, piece, order in pieces_of(Model(path.read_bytes()), wanted, colours, bones, bulk):
			indices += [(i + len(corners),) for i in order]
			corners += piece
			points = [corner[0] for corner in piece]
			head += points if part == "Head" else []
			body += points if part == "Body" else []
	at = {name: [pose[i][3] for i in range(3)] for name, (_, pose) in bones.items()}
	for name, colour in extras:
		for bone, triangles in kit(name, colour, head, body, at):
			for position, normal, paint in (corner for triangle in triangles for corner in triangle):
				indices.append((len(corners),))
				corners.append((position, normal, paint, (bones[bone][0], 0, 0, 0), (1.0, 0.0, 0.0, 0.0)))

	back = inverse(armature)
	# Share equal corners, and keep colours and weights in bytes: a third of the file is saved.
	seen, order = {}, []
	for position, normal, colour, joints, weights in corners:
		share = [round(w * 255) for w in weights]
		share[share.index(max(share))] += 255 - sum(share)
		corner = (tuple(round(v, 6) for v in apply(back, position)), tuple(round(v, 3) for v in length_one(apply(back, normal, 0))),
			tuple(round(v * 255) for v in colour), joints, tuple(share))
		order.append(seen.setdefault(corner, len(seen)))
	positions, normals, paints, joints, weights = zip(*seen)
	out = Writer()
	mesh = {"material": 0, "indices": out.indices([(order[i],) for (i,) in indices], len(seen)), "attributes": {
		"POSITION": out.positions(positions),
		"NORMAL": out.write(normals, "VEC3", 5126),
		"COLOR_0": out.write(paints, "VEC4", 5121, normalized=True),
		"JOINTS_0": out.write(joints, "VEC4", 5121),
		"WEIGHTS_0": out.write(weights, "VEC4", 5121, normalized=True)}}
	document = {key: game.data[key] for key in ("scene", "scenes", "nodes", "materials")}
	return out.pack(document | {
		"asset": {"version": "2.0", "generator": "tools/prepare_character.py"},
		"meshes": [{"name": "Mesh", "primitives": [mesh]}],
		"skins": [{"joints": skin["joints"], "inverseBindMatrices": out.write(game.read(skin["inverseBindMatrices"]), "MAT4", 5126)}]})


def rgb(text: str) -> tuple:
	return tuple(float(v) for v in text.split(","))


def main_look(arguments: list) -> None:
	options = argparse.ArgumentParser(prog="prepare_character.py --look")
	options.add_argument("target", type=pathlib.Path)
	options.add_argument("sources", nargs="+", help="file.glb:Head,Body,Legs,Feet")
	options.add_argument("--like", type=pathlib.Path, default=pathlib.Path("characters/swat.glb"))
	options.add_argument("--colour", action="append", default=[])
	options.add_argument("--add", action="append", default=[], help="name=r,g,b")
	options.add_argument("--bulk", type=float, default=0.0)
	args = options.parse_args(arguments)
	sources = [(pathlib.Path(path), parts.split(",")) for path, parts in (item.rsplit(":", 1) for item in args.sources)]
	colours = {name: rgb(value) for name, value in (item.split("=") for item in args.colour)}
	extras = [(name, rgb(value)) for name, value in (item.split("=") for item in args.add)]
	ready = look(args.like, sources, colours, extras, args.bulk)
	args.target.parent.mkdir(parents=True, exist_ok=True)
	args.target.write_bytes(ready)
	print(f"{args.target}: {len(ready):,} bytes")


if __name__ == "__main__":
	if sys.argv[1:2] == ["--look"]:
		sys.exit(main_look(sys.argv[2:]))
	if len(sys.argv) != 3:
		sys.exit(__doc__)
	with open(sys.argv[1], "rb") as file:
		ready = prepare(file.read())
	with open(sys.argv[2], "wb") as file:
		file.write(ready)
	print(f"{sys.argv[2]}: {len(ready):,} bytes")
