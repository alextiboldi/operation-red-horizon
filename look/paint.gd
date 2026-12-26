@tool
extends EditorScenePostImport
## Gives every model the material it shares with the rest of the game, right when it's imported. Set as the import script
## of everything that tools/blender makes.

const KIT: Material = preload("res://look/kit.tres")
const GEAR: Material = preload("res://look/gear.tres")
const BARK: Material = preload("res://look/bark.tres")
const LAND: Material = preload("res://look/land.tres")
const SNOW: Material = preload("res://look/land_snow.tres")


func _post_import(scene: Node) -> Object:
	for thing: Node in [scene] + scene.find_children("*", "MeshInstance3D", true, false):
		if thing is MeshInstance3D:
			(thing as MeshInstance3D).mesh.surface_set_material(0, paint_for(get_source_file()))
	return scene


## What a file is painted with, by its name.
static func paint_for(path: String) -> Material:
	var name: String = path.get_file()
	if not path.begins_with("res://world/"):
		return GEAR
	if name.begins_with("rock"):
		return SNOW if "snow" in name else LAND
	for start: String in ["pine", "birch", "tree", "bush", "log", "stump", "grass"] as Array[String]:
		if name.begins_with(start):
			return BARK
	return KIT
