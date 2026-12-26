class_name Prop
extends Object
## Loads the models in world/props/, one mesh each, and knows how solid they are. Those that only one level uses are in a
## folder of that level's name, and get downloaded with it: "alpine/pine_snow_1".

const FOLDER: String = "res://world/props/%s.glb"
## A simple shape around each of them, made by `uv run tools/web.py bake`, because a browser takes too long for it.
const HULL: String = "res://world/props/%s_hull.res"
## Things on a thin post, by the radius of the post. A hull around all of it would be far too big.
const POSTS: Dictionary[String, float] = {
	"street_light": 0.12, "floodlight": 0.15, "antenna_1": 0.15, "antenna_2": 0.5, "siren_pole": 0.12, "radar_dish": 0.5, "satellite_dish": 0.4, "sign": 0.15}
## Nobody bumps into these.
const SOFT: Array[String] = ["grass_1", "grass_2", "bush_1", "bush_2", "bush_3", "bush_snow_1", "bush_snow_2", "radio", "computer", "intel_case", "gas_can", "backpack", "first_aid", "breaching_charge",
		"drone_micro", "drone_long", "night_camera", "thermal_camera", "speaker", "pulse", "sentinel"]
## What they're made of, by how their name begins. Everything else sounds like concrete.
const SURFACES: Dictionary[StringName, Array] = {
	&"metal": ["ac_unit", "alarm_box", "antenna", "barrel", "car_wreck", "cardboard", "container", "crate", "floodlight", "generator", "helicopter", "jammer", "mortar", "pallet", "pickup", "pipes",
			"propane_tank", "radar_dish", "sandbags", "satellite_dish", "sign", "siren_pole", "street_light", "table", "tank_wreck", "trash_container", "truck", "water_tank"],
	&"wood": ["birch", "log", "pine", "stump", "tree"],
	&"grass": ["tent"],
}
## Small things vanish sooner: at this many times their size.
const SEEN_AT_SIZES: float = 55.0

static var _meshes: Dictionary[String, Mesh] = {}
static var _shapes: Dictionary[String, Shape3D] = {}


static func mesh_of(name: String) -> Mesh:
	if name not in _meshes:
		var model: Node = (load(FOLDER % name) as PackedScene).instantiate()
		_meshes[name] = (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		model.free()
	return _meshes[name]


## One of them to place, solid if it should be.
static func create(name: String) -> Node3D:
	var view: MeshInstance3D = MeshInstance3D.new()
	view.mesh = mesh_of(name)
	view.visibility_range_end = clampf(view.mesh.get_aabb().get_longest_axis_size() * SEEN_AT_SIZES, 40.0, 260.0)
	if name.get_file() in SOFT:
		return view
	var body: StaticBody3D = StaticBody3D.new()
	body.set_meta(&"surface", surface_of(name))
	body.add_child(view)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape_of(name)
	if name in POSTS:
		collision.position.y = (collision.shape as CylinderShape3D).height / 2.0
	body.add_child(collision)
	return body


static func surface_of(name: String) -> StringName:
	for surface: StringName in SURFACES:
		if SURFACES[surface].any(func(start: String) -> bool: return name.get_file().begins_with(start)):
			return surface
	return &"concrete"


static func shape_of(name: String) -> Shape3D:
	if name not in _shapes:
		if name in POSTS:
			var post: CylinderShape3D = CylinderShape3D.new()
			post.radius = POSTS[name]
			post.height = mesh_of(name).get_aabb().end.y
			_shapes[name] = post
		else:
			_shapes[name] = load(HULL % name)
	return _shapes[name]
