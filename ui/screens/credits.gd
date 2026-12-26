class_name Credits
extends Screen
## Who made what the game consists of, and the licences that have to come with every copy. LICENCES.md says it per file.

signal left

## What, who, and on which terms.
const THANKS: Array[Array] = [
	["Engine", "Godot Engine", "MIT licence"],
	["The skeleton in every suit", "Quaternius", "CC0"],
	["Movement", "Mesh2Motion", "CC0"],
	["Gunshots", "Still North Media", "CC0"],
	["Thunder, fire, birds", "U.S. National Park Service", "Public domain"],
	["Rain", "ezwa, Wikimedia Commons", "Public domain"],
	["Explosions", "Fg2, Wikimedia Commons", "Public domain"],
	["Crickets", "D. D. Teoli Jr.", "Public domain"],
	["Helicopter", "The Internet Archive", "Public domain"],
	["Icons", "Lucide and Feather", "ISC and MIT licences"],
	["Lettering", "Barlow Condensed, Chakra Petch", "SIL Open Font License"],
]
const FILES: Dictionary[String, String] = {"Lucide": "res://ui/icons/LICENSE", "Barlow Condensed": "res://ui/fonts/OFL.txt", "Chakra Petch": "res://ui/fonts/OFL-ChakraPetch.txt"}


func _build() -> void:
	_first = Kit.button("Done", "check", left.emit)
	var thanks: GridContainer = GridContainer.new()
	thanks.columns = 3
	thanks.add_theme_constant_override(&"h_separation", 24)
	thanks.add_theme_constant_override(&"v_separation", 10)
	for line: Array in THANKS:
		thanks.add_child(Kit.text(line[0], &"Small"))
		var who: Label = Kit.text(line[1])
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		thanks.add_child(who)
		thanks.add_child(Kit.text(line[2], &"Small"))
	var left_side: PanelContainer = Kit.sheet(Kit.column(0, [
		Kit.text("Credits", &"Heading"),
		Kit.text("Thank you to everyone who gave this away. The rest was made for this game.", &"Small", true),
		Kit.space(18.0),
		thanks,
		Kit.spring(),
		Kit.row(18, [_first]),
	]))
	left_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var texts: VBoxContainer = Kit.column(4, [])
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var list: ScrollContainer = ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.focus_mode = Control.FOCUS_ALL
	list.add_child(texts)
	var right_side: PanelContainer = Kit.sheet(Kit.column(12, [Kit.text("Licences", &"Subheading"), list]))
	right_side.custom_minimum_size.x = 440.0
	_lay_out(Kit.row(24, [left_side, right_side]))
	_quote_all(texts)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		left.emit()


## One after the other, because this much text at once stops the page for most of a second.
func _quote_all(into: VBoxContainer) -> void:
	var texts: Dictionary[String, String] = {"Godot Engine": Engine.get_license_text()}
	for name_: String in FILES:
		texts[name_] = FileAccess.get_file_as_string(FILES[name_])
	texts["What Godot Engine is made of"] = _parts_of_godot()
	texts.merge(Dictionary(Engine.get_license_info(), TYPE_STRING, &"", null, TYPE_STRING, &"", null))
	# These lines were broken to fit someone else's page.
	var broken: RegEx = RegEx.create_from_string("(?<=[^\\n]{45})\\n(?=[^\\n])")
	for name_: String in texts:
		if not texts[name_]:
			push_error("no licence for " + name_)
		into.add_child(Kit.text(name_))
		into.add_child(Kit.text(broken.sub(texts[name_].strip_edges(), " ", true), &"Small", true))
		into.add_child(Kit.space(18.0))
		await get_tree().process_frame
		if not is_inside_tree():
			return


func _parts_of_godot() -> String:
	var lines: PackedStringArray = []
	for part: Dictionary in Engine.get_copyright_info():
		for piece: Dictionary in part["parts"]:
			lines.append("%s: © %s. %s" % [part["name"], ", ".join(piece["copyright"]), piece["license"]])
	return "\n\n".join(lines)
