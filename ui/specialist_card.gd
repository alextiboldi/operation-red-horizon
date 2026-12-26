class_name SpecialistCard
extends VBoxContainer
## One of the four who go, in a few lines: what they carry, and what they're good at.

## Wide enough for most titles, but next to a room's longer buttons there isn't more room.
const WIDTH: float = 106.0

## With friends, their call sign is a button that picks them.
var _head: Button


## `picked` gets called with a click on their call sign, if there's one.
func _init(who: Specialist, carried: Loadout, picked: Callable = Callable()) -> void:
	custom_minimum_size.x = WIDTH
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 2)
	# In as many lines as it takes.
	var pack: HFlowContainer = HFlowContainer.new()
	pack.add_theme_constant_override(&"h_separation", 7)
	pack.add_theme_constant_override(&"v_separation", 0)
	for thing: StringName in carried.pack:
		var line: HBoxContainer = Kit.row(3, [Kit.icon(Stock.THINGS[thing].icon, 16.0), Kit.text(str(carried.pack[thing]), &"Small")])
		line.tooltip_text = Stock.THINGS[thing].title
		pack.add_child(line)
	if picked:
		_head = Kit.button(who.call_sign, "user", picked, &"Choice")
		_head.toggle_mode = true
	for part: Control in [_head if picked else Kit.text(who.call_sign, &"Subheading"), Kit.text(who.title, &"Small", true), Kit.space(2.0), Kit.text(carried.weapons()[0].title, &"", true), pack,
			Kit.spring(), Kit.text(who.good_at, &"Small", true)] as Array[Control]:
		add_child(part)


## Whether the player has picked them, or somebody else, or nobody yet.
func show_whose(guest: Guest, number: int) -> void:
	_head.icon = load(Kit.ICON % ("user" if guest.is_taken(number) else "bot"))
	_head.set_pressed_no_signal(number == guest.number)
	_head.disabled = number != guest.number and not guest.is_free(number)
