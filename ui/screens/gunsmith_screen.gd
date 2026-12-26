class_name GunsmithScreen
extends Screen
## Where the player puts parts on a weapon, or a module below a drone, and sees what each does before relying on it.

signal left
signal range_chosen

## In the order they're on the page. The first one has a line of its own.
const SLOTS: Dictionary[WeaponPart.Slot, String] = {
	WeaponPart.Slot.OPTIC: "Optic", WeaponPart.Slot.BARREL: "Barrel", WeaponPart.Slot.MUZZLE: "Muzzle", WeaponPart.Slot.STOCK: "Stock",
	WeaponPart.Slot.UNDER: "Underbarrel", WeaponPart.Slot.MAGAZINE: "Magazine", WeaponPart.Slot.ROUNDS: "Rounds", WeaponPart.Slot.SIDE: "Side"}
## Stands for whichever drone they have, next to the names of weapons.
const DRONE: StringName = &"drone"
const HEADINGS: Dictionary[StringName, String] = {Gear.SIDEARM: "Sidearm", DRONE: "Drone"}
## What a slot is called with nothing on it.
const BARE: Dictionary[WeaponPart.Slot, String] = {
	WeaponPart.Slot.BARREL: "Standard", WeaponPart.Slot.MUZZLE: "None", WeaponPart.Slot.OPTIC: "Iron sights",
	WeaponPart.Slot.STOCK: "Standard", WeaponPart.Slot.UNDER: "None", WeaponPart.Slot.SIDE: "None", WeaponPart.Slot.MAGAZINE: "Standard",
	WeaponPart.Slot.ROUNDS: "Standard"}
const OWN_SCOPE: String = "Its own scope"
## Whoever reads these on a button knows them already from the name of the line.
const UNSAID: Array[String] = [" scope", " sight", "Grenade "]
const NAME_WIDTH: float = 72.0
const HINT: String = "Point at one of these to see what it does."
const TOO_HEAVY: String = "That would be too much. Nobody can carry more than %d kg."

## Whose weapons and drone these are, by their place in Specialist.ALL. -1 is for the firing range, where the player can try
## out every weapon that the squad owns, whoever carries it.
var whose: int = 0
## The weapon that's on the screen, or DRONE, and the last main weapon that was.
var kind: StringName
var main: StringName
## Whether to offer a visit to the firing range.
var offers_range: bool = true

var _view: WeaponView
var _slots: VBoxContainer
var _numbers: GridContainer
var _card_with_numbers: PanelContainer
var _own_drone: Button
var _note: Label
## Each brings one line of buttons up to date.
var _refreshers: Array[Callable] = []


func _build() -> void:
	_first = Kit.button("Done", "check", left.emit)
	main = StringName(Gear.loadout(Specialist.ALL[maxi(whose, 0)]).main[0]) if kind in HEADINGS else kind
	var kinds: Array[StringName] = [main, Gear.SIDEARM, DRONE]
	if whose < 0:
		kinds.assign(Gunsmith.WEAPONS.keys().filter(func(id: StringName) -> bool: return Stock.owned(id) > 0))
	var weapons: VBoxContainer = Kit.column(4, [])
	var group: ButtonGroup = ButtonGroup.new()
	for id: StringName in kinds:
		if id in HEADINGS:
			weapons.add_child(Kit.space(10.0))
			weapons.add_child(Kit.text(HEADINGS[id], &"Subheading"))
		var one: Button = Kit.button("" if id == DRONE else Gunsmith.WEAPONS[id].title, "", _pick_weapon.bind(id), &"Choice")
		if id == DRONE:
			_own_drone = one
		one.toggle_mode = true
		one.button_group = group
		one.button_pressed = id == kind
		weapons.add_child(one)
	var to_range: Button = Kit.button("Firing range", "target", range_chosen.emit, &"Quiet")
	to_range.visible = offers_range
	var left_side: PanelContainer = Kit.sheet(Kit.column(0, [
		Kit.text("Gunsmith", &"Heading"),
		Kit.space(16.0),
		Kit.text("Main weapon" if whose < 0 else "%s's main weapon" % Specialist.ALL[whose].call_sign, &"Subheading"),
		Kit.space(6.0),
		weapons,
		Kit.spring(),
		Kit.column(10, [_first, to_range]),
	]))
	left_side.custom_minimum_size.x = 250.0

	_view = WeaponView.new()
	_slots = Kit.column(6, [])
	_numbers = GridContainer.new()
	_numbers.columns = 4
	_numbers.add_theme_constant_override(&"h_separation", 9)
	_numbers.add_theme_constant_override(&"v_separation", 3)
	_note = Kit.text(HINT, &"Small", true)
	# The numbers lie on the picture, which leaves that much room for the weapon.
	_card_with_numbers = _card(_numbers)
	_card_with_numbers.size_flags_horizontal = Control.SIZE_SHRINK_END
	_card_with_numbers.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var picture: MarginContainer = MarginContainer.new()
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.add_child(_view)
	picture.add_child(_card_with_numbers)
	_card_with_numbers.resized.connect(func() -> void: _view.covered_px = _card_with_numbers.size.x)
	var right_side: VBoxContainer = Kit.column(12, [picture, _card(Kit.column(8, [_slots, _note]))])
	right_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lay_out(Kit.row(24, [left_side, right_side]))
	_show_weapon()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		left.emit()


## What the player carries on the range after this: the weapon that they looked at, and otherwise their own things.
func tries() -> Loadout:
	var made: Loadout = Gear.loadout()
	made.main = Gear.weapon_of(main, _who_has(main))
	return made


## On the range, a weapon that somebody carries is that very one, with their parts on it.
func _who_has(id: StringName) -> int:
	if whose >= 0:
		return whose
	return 0 if id == Gear.SIDEARM else Gear.four().find_custom(func(one: Loadout) -> bool: return one.main[0] == id)


func _pick_weapon(id: StringName) -> void:
	kind = id
	if id not in HEADINGS:
		main = id
	_show_weapon()


func _show_weapon() -> void:
	for old: Node in _slots.get_children():
		old.queue_free()
	_refreshers.clear()
	if kind == DRONE:
		_add_drones()
	else:
		_add_parts()
	_show_effects()
	_tell_where_buttons_are.call_deferred()


func _add_parts() -> void:
	var in_pairs: GridContainer = GridContainer.new()
	in_pairs.columns = 4
	in_pairs.add_theme_constant_override(&"h_separation", 10)
	in_pairs.add_theme_constant_override(&"v_separation", 6)
	for slot: WeaponPart.Slot in SLOTS:
		var ids: Array[StringName] = Gunsmith.parts_for(kind).filter(func(id: StringName) -> bool: return Gunsmith.PARTS[id].slot == slot)
		if ids.is_empty():
			continue
		var has_scope: bool = slot == WeaponPart.Slot.OPTIC and Gunsmith.WEAPONS[kind].magnification > 1.0
		var titles: Dictionary[StringName, String] = {&"": OWN_SCOPE if has_scope else BARE[slot]}
		for id: StringName in ids:
			# In the line for barrels, "Long barrel" is just "Long".
			var short: String = Gunsmith.PARTS[id].title.trim_suffix(" " + SLOTS[slot].to_lower())
			for words: String in UNSAID:
				short = short.replace(words, "")
			titles[id] = short.left(1).to_upper() + short.substr(1)
		var line: HBoxContainer = _line(titles,
				func() -> StringName: return Gear.part(Gear.weapon_of(kind, _who_has(kind)), slot),
				func(id: StringName) -> bool: return Gear.choose_part(kind, _who_has(kind), slot, id))
		if slot == WeaponPart.Slot.OPTIC:
			_slots.add_child(Kit.row(10, [_name_of_a_line(SLOTS[slot]), line]))
		else:
			in_pairs.add_child(_name_of_a_line(SLOTS[slot]))
			in_pairs.add_child(line)
	_slots.add_child(in_pairs)


func _add_drones() -> void:
	var drones: Dictionary[StringName, String] = {&"": "None"}
	for id: StringName in Drone.KINDS:
		drones[id] = Stock.THINGS[id].title.trim_suffix(" drone")
	var modules: Dictionary[StringName, String] = {&"": "None"}
	for id: StringName in Drone.MODULES:
		modules[id] = Stock.THINGS[id].title
	_slots.add_child(Kit.row(10, [_name_of_a_line("Drone"), _line(drones,
			func() -> StringName: return _own().drone(),
			func(id: StringName) -> bool: return Gear.choose_drone(whose, id, _own().module()))]))
	_slots.add_child(Kit.row(10, [_name_of_a_line("Module"), _line(modules,
			func() -> StringName: return _own().module(),
			func(id: StringName) -> bool: return Gear.choose_drone(whose, _own().drone(), id))]))


func _own() -> Loadout:
	return Gear.four()[whose]


func _name_of_a_line(title: String) -> Label:
	var name_: Label = Kit.text(title)
	name_.custom_minimum_size.x = NAME_WIDTH
	return name_


## Everything on the page that depends on what they have now.
func _show_effects() -> void:
	for refresh: Callable in _refreshers:
		refresh.call()
	if _own_drone:
		var drone: StringName = _own().drone()
		_own_drone.text = Stock.THINGS[drone].title if drone else "No drone"
	for old: Node in _numbers.get_children():
		old.queue_free()
	_card_with_numbers.visible = kind != DRONE or _own().drone() != &""
	if kind == DRONE:
		_show_drone()
	else:
		_show_numbers()


## Each number, how it compares with the other weapons, and what the parts did to it.
func _show_numbers() -> void:
	var data: WeaponData = Loadout.build(Gear.weapon_of(kind, _who_has(kind)))
	var bare: WeaponData = Gunsmith.WEAPONS[kind]
	_view.show_weapon(data)
	_add_number("Damage", "%d" % roundi(data.damage * data.pellets), data.damage * data.pellets, bare.damage * bare.pellets, 200.0, 1)
	_add_number("Heavy vest", "Gets through" if data.penetration >= Plate.VEST else "Stops it", float(data.penetration >= Plate.VEST), 1.0, 1.0, 0)
	_add_number("Magazine", "%d" % data.magazine_size, data.magazine_size, bare.magazine_size, 150.0, 1)
	_add_number("Velocity", "%d m/s" % roundi(data.muzzle_velocity), data.muzzle_velocity, bare.muzzle_velocity, 1035.0, 1)
	_add_number("Kick", "%.2f°" % data.kick(0, false), data.kick(0, false), bare.kick(0, false), 3.2, -1)
	_add_number("Kick lying down", "%.2f°" % data.kick(0, true), data.kick(0, true), bare.kick(0, true), 3.2, -1)
	_add_number("Heard up to", "%d m" % roundi(data.audible_radius), data.audible_radius, bare.audible_radius, 250.0, -1)
	_add_number("Magnifies", "%.1f×" % data.magnification, data.magnification, bare.magnification, 6.0, 1)
	_add_number("Up in", "%.2f s" % data.raise_seconds(), data.raise_seconds(), bare.raise_seconds(), 0.9, -1)
	_add_number("In night vision", "%.2f s" % data.raise_seconds(true), data.raise_seconds(true), bare.raise_seconds(true), 0.9, -1)
	_add_number("Weight", "%.1f kg" % data.weight_kg, data.weight_kg, bare.weight_kg, 18.0, -1)


## The same for a drone, next to a standard one without any module.
func _show_drone() -> void:
	var own: Loadout = _own()
	_view.show_drone(own.drone(), own.module())
	if not own.drone():
		return
	var now: Drone.Kind = Drone.KINDS[own.drone()]
	var usual: Drone.Kind = Drone.KINDS[&"drone"]
	_add_number("Battery", "%d s" % roundi(now.battery_seconds), now.battery_seconds, usual.battery_seconds, 250.0, 1)
	_add_number("Range", "%d m" % roundi(now.range_m), now.range_m, usual.range_m, 250.0, 1)
	_add_number("Speed", "%d m/s" % roundi(now.speed), now.speed, usual.speed, 12.0, 1)
	for line: Array in [["Sees up to", 1.0, 1.0], ["At night", 1.0, 0.0], ["In thick fog", Climate.SIGHT_IN_FOG, 1.0]]:
		var sees: float = Drone.reach_m(now, own.module(), line[1], line[2]) * Specialist.ALL[whose].drones_see
		_add_number(line[0], "%d m" % roundi(sees), sees, Drone.reach_m(usual, &"", line[1], line[2]), 75.0, 1)
	var looks_through: bool = own.module() == &"thermal_camera"
	_add_number("Behind leaves", "Sees them" if looks_through else "Sees nobody", float(looks_through), 1.0, 1.0, 0)
	_add_number("Heard up to", "%d m" % roundi(now.carries_m), now.carries_m, usual.carries_m, 60.0, -1)
	var weight: float = own.weight_of(own.drone()) + (own.weight_of(own.module()) if own.module() else 0.0)
	_add_number("Weight", "%.1f kg" % weight, weight, own.weight_of(&"drone"), 2.6, -1)


## `better` is 1 when more of it is better, -1 when less is, and 0 for what can't be counted.
func _add_number(title: String, value: String, now: float, before: float, most: float, better: int) -> void:
	var name_: Label = Kit.text(title)
	name_.custom_minimum_size.x = 104.0
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(44.0, 6.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.max_value = most
	bar.step = 0.0
	bar.value = now
	var number: Label = Kit.text(value)
	number.custom_minimum_size.x = 82.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var percent: int = roundi((now / before - 1.0) * 100.0) if better else 0
	var change: Label = Kit.text("%+d%%" % percent if percent else "", &"Small")
	change.custom_minimum_size.x = 42.0
	change.add_theme_color_override(&"font_color", Markers.color_of(&"locked" if signi(percent) == better else &"enemy"))
	for cell: Control in [name_, bar, number, change] as Array[Control]:
		_numbers.add_child(cell)


## Buttons for what they can pick from, with what each is called there. An empty name is for none. `on` returns what they have
## now, and `pick` returns whether they can have that.
func _line(titles: Dictionary[StringName, String], on: Callable, pick: Callable) -> HBoxContainer:
	var line: HBoxContainer = Kit.row(4, [])
	var group: ButtonGroup = ButtonGroup.new()
	for id: StringName in titles:
		var one: Button = Kit.button(titles[id], "" if not id or Stock.owned(id) > 0 else "lock", func() -> void:
			var is_possible: bool = pick.call(id)
			_show_effects()
			_note.text = _about(id) if is_possible else TOO_HEAVY % roundi(Loadout.MOST_KG), &"Part")
		one.toggle_mode = true
		one.button_group = group
		one.mouse_entered.connect(func() -> void: _note.text = _about(id))
		one.focus_entered.connect(func() -> void: _note.text = _about(id))
		line.add_child(one)
	_refreshers.append(func() -> void:
		for i: int in titles.size():
			var one: Button = line.get_child(i)
			one.disabled = _why_not(titles.keys()[i]) != ""
			if titles.keys()[i] == on.call():
				one.button_pressed = true)
	return line


## What it does, and why they can't have it, if that's so.
func _about(id: StringName) -> String:
	if not id:
		return HINT
	return (Gunsmith.PARTS[id].note if id in Gunsmith.PARTS else Stock.THINGS[id].does) + _why_not(id)


## An empty text if they can have it.
func _why_not(id: StringName) -> String:
	if not id:
		return ""
	if Stock.owned(id) < 1:
		return " For %s credits, on the page with the loadouts." % Stock.credits(Stock.PRICES[id]) if id in Stock.PRICES else " Comes with winning %s." % Region.source_of(id).title
	if kind == DRONE:
		var four: Array[Loadout] = Gear.four()
		if id in Drone.MODULES and not four[whose].drone():
			return " It hangs below a drone, and %s has none." % Specialist.ALL[whose].call_sign
		if four[whose].number_of(id) == 0 and Gear.left(id, four) < 1:
			return " Nobody has another one to give away."
	return ""


func _card(content: Control) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.add_child(content)
	return card
