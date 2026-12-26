class_name Kept
extends Node
## Something that stays between visits, in the browser's storage. Whatever is wrong with its file, the game goes on.

const SECTION: String = "kept"

var file: String


## The properties to keep. Each has to be a number, a truth value or a dictionary.
func _names() -> Array[StringName]:
	return []


## Puts right whatever can't be, such as a volume of 900.
func _tidy() -> void:
	pass


func keep() -> void:
	var config: ConfigFile = ConfigFile.new()
	for name_: StringName in _names():
		config.set_value(SECTION, name_, get(name_))
	if config.save(file) != OK:
		push_warning("couldn't save " + file)


func restore() -> void:
	if not FileAccess.file_exists(file):
		return
	var config: ConfigFile = ConfigFile.new()
	if config.load(file) != OK:
		# Someone may still want to look at it.
		DirAccess.rename_absolute(file, file + ".broken")
		return
	for name_: StringName in _names():
		# A file from before an update lacks what's new.
		var value: Variant = config.get_value(SECTION, name_) if config.has_section_key(SECTION, name_) else null
		if typeof(value) == typeof(get(name_)):
			if value is Dictionary:
				_take_over(get(name_), value)
			else:
				set(name_, value)
	_tidy()


## Only what fits, one by one, because a typed dictionary refuses a whole one that has anything wrong with it.
static func _take_over(into: Dictionary, from: Dictionary) -> void:
	for key: Variant in from:
		if (typeof(key) == TYPE_STRING_NAME or typeof(key) == TYPE_STRING) and typeof(from[key]) == into.get_typed_value_builtin():
			into[StringName(key)] = from[key]
