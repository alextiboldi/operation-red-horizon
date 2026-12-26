extends SceneTree
## Puts levels into packs of their own, so the game can fetch them when somebody picks them. A pack holds the level's
## files, and the models in world/props/<level>/ that no other level uses. `uv run tools/web.py build` runs it:
##
## --script tools/pack.gd -- <folder for the packs> <level>...

const LEVELS: String = "res://world/levels/"
const PROPS: String = "res://world/props/%s/"


func _init() -> void:
	var wanted: PackedStringArray = OS.get_cmdline_user_args()
	for level: String in wanted.slice(1):
		var packer: PCKPacker = PCKPacker.new()
		packer.pck_start(wanted[0].path_join(level + ".pck"))
		for file: String in [level + ".tscn", level + ".gd", level + "_ways.res"] as Array[String]:
			packer.add_file(LEVELS + file, LEVELS + file)
		if DirAccess.dir_exists_absolute(PROPS % level):
			for file: String in DirAccess.get_files_at(PROPS % level):
				if file.get_extension() == "import":
					_add_imported(packer, PROPS % level + file)
				elif file.get_extension() == "res":
					packer.add_file(PROPS % level + file, PROPS % level + file)
		packer.flush()
	quit()


## Godot never loads a model itself, only what it made of it, and finds that through the note next to it.
func _add_imported(packer: PCKPacker, note: String) -> void:
	packer.add_file(note, note)
	var what: ConfigFile = ConfigFile.new()
	what.load(note)
	var made: String = what.get_value("remap", "path")
	packer.add_file(made, made)
