class_name Pause
extends Screen
## The game stands still, unless friends are in it. Shows what every key does.

signal resumed
signal restart_chosen
signal settings_chosen
signal gunsmith_chosen
signal helicopter_called
## The host wants to go somewhere else with everyone.
signal map_chosen
signal left

const KEYS_PER_COLUMN: int = 13

## Only where nobody shoots back.
var offers_gunsmith: bool = false
## Until somebody has called it.
var offers_helicopter: bool = false
## Whether the mission goes on without the player.
var is_shared: bool = false
## Whether they decide where everyone goes.
var is_host: bool = false


func _build() -> void:
	_first = Kit.button("Resume", "play", resumed.emit)
	var gunsmith: Button = Kit.button("Gunsmith", "wrench", gunsmith_chosen.emit, &"Quiet")
	gunsmith.visible = offers_gunsmith
	var helicopter: Button = Kit.button("Call the helicopter", "helicopter", helicopter_called.emit, &"Quiet")
	helicopter.visible = offers_helicopter
	var restart: Button = Kit.button("Start over", "rotate-ccw", restart_chosen.emit, &"Quiet")
	restart.visible = not is_shared
	var map: Button = Kit.button("Another mission", "map", map_chosen.emit, &"Quiet")
	map.visible = is_host
	var note: Label = Kit.text("The computer plays for you until you're back.", &"", true)
	note.visible = is_shared
	var buttons: VBoxContainer = Kit.column(10, [
		_first,
		gunsmith,
		helicopter,
		restart,
		map,
		Kit.button("Settings", "settings", settings_chosen.emit, &"Quiet"),
		Kit.button("Leave room" if is_shared else "Leave mission", "log-out", left.emit, &"Quiet"),
	])
	buttons.custom_minimum_size.x = 250.0
	var keys: HBoxContainer = Kit.row(32, [])
	var actions: Array[StringName] = Settings.ACTIONS.keys()
	for start: int in range(0, actions.size(), KEYS_PER_COLUMN):
		var grid: GridContainer = GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override(&"h_separation", 14)
		for action: StringName in actions.slice(start, start + KEYS_PER_COLUMN):
			var key: Label = Kit.text(Settings.key_name(action), &"Subheading")
			key.add_theme_font_size_override(&"font_size", 20)
			key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(key)
			grid.add_child(Kit.text(Settings.ACTIONS[action]))
		keys.add_child(grid)
	_lay_out(Kit.row(0, [
		Kit.column(0, [Kit.spring(), Kit.text("The others play on" if is_shared else "Paused", &"Heading"), note, Kit.space(18.0), buttons, Kit.spring()]),
		Kit.spring(),
		Kit.column(0, [Kit.spring(), Kit.sheet(keys), Kit.spring()]),
	]))
