class_name LoadoutScreen
extends Screen
## The four who go, side by side: what they carry, and how heavy that is. Next to them is what nobody carries, and what more
## of it costs. A click on two weapons makes them change places.

signal left
## Somebody wants to put parts on a weapon. `whose` is a place in Specialist.ALL.
signal gunsmith_chosen(whose: int, kind: StringName)

const STOCK_WIDTH: float = 312.0
const PRICE_WIDTH: float = 88.0
## The parts of the stock, each with its icon.
const SHELVES: Dictionary[String, String] = {"Weapons": "crosshair", "Pack": "backpack", "Drones": "drone", "Parts": "wrench"}
const HINT: String = "Click on two weapons, and they change places. Above 22 kg people get slower, Ash above 28 kg."

## The weapons and packs of the four, in the order of Specialist.ALL. Tests click on them.
var weapons: Array[Button] = []
var more: Array[Dictionary] = []
var less: Array[Dictionary] = []
## The weapons that nobody carries.
var rack: Dictionary[StringName, Button] = {}
## What buys one more. What comes with winning a place isn't for sale.
var prices: Dictionary[StringName, Button] = {}

var _four: Array[Loadout] = []
## The weapon that was clicked first: 0 to 3 for whoever has it, or 4 and up for those in the rack. -1 for none.
var _picked: int = -1
var _parts: Array[Label] = []
var _sidearms: Array[Label] = []
var _drones: Array[Label] = []
## What hangs below each drone.
var _modules: Array[TextureRect] = []
var _counts: Array[Dictionary] = []
var _kilos: Array[Label] = []
var _speeds: Array[Label] = []
var _bars: Array[ProgressBar] = []
var _left: Dictionary[StringName, Label] = {}
var _shelf: int = 0
var _on_the_shelf: VBoxContainer
var _money: Label
var _note: Label
## Says what a click would do, for whatever the mouse or the keyboard is on.
var _explains: Callable


func _build() -> void:
	_four = Gear.four()
	_picked = -1
	_explains = Callable()
	for list: Array in [weapons, more, less, _parts, _sidearms, _drones, _modules, _counts, _kilos, _speeds, _bars]:
		list.clear()
	var people: HBoxContainer = Kit.row(10, [])
	people.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i: int in Specialist.ALL.size():
		people.add_child(_column(i))
	people.add_child(_stock())
	_first = Kit.button("Done", "check", left.emit)
	_note = Kit.text(HINT, &"Small", true)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var usual: Button = Kit.button("Standard loadouts", "rotate-ccw", _use.bind(Gear.usual), &"Quiet")
	_explain(usual, func() -> void: _show_weights(Gear.usual()))
	_lay_out(Kit.column(12, [Kit.text("Loadouts", &"Heading"), people, Kit.row(18, [_first, usual, _note])]))
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		left.emit()


## One of the four.
func _column(i: int) -> Control:
	var who: Specialist = Specialist.ALL[i]
	var weapon: Button = _weapon_button(i)
	weapons.append(weapon)
	_parts.append(Kit.text("", &"Small"))
	_sidearms.append(Kit.text("", &"Small"))
	_drones.append(Kit.text("", &"Small"))
	_modules.append(Kit.icon("moon", 16.0))
	var flies: HBoxContainer = _line_with_parts(i, _drones[i], GunsmithScreen.DRONE)
	flies.add_child(_modules[i])
	flies.move_child(_modules[i], 1)
	var pack: GridContainer = GridContainer.new()
	pack.columns = 4
	pack.add_theme_constant_override(&"h_separation", 4)
	more.append({})
	less.append({})
	_counts.append({})
	for thing: StringName in _for_the_pack():
		var name_: Label = Kit.text(Stock.THINGS[thing].title, &"Small")
		name_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		less[i][thing] = _step("minus", i, thing, -1)
		more[i][thing] = _step("plus", i, thing, 1)
		_counts[i][thing] = Kit.text("")
		_counts[i][thing].custom_minimum_size.x = 14.0
		_counts[i][thing].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for cell: Control in [name_, less[i][thing], _counts[i][thing], more[i][thing]] as Array[Control]:
			pack.add_child(cell)
	var bar: ProgressBar = ProgressBar.new()
	bar.custom_minimum_size.y = 6.0
	bar.show_percentage = false
	bar.max_value = Loadout.MOST_KG
	bar.step = 0.0
	_bars.append(bar)
	_kilos.append(Kit.text("", &"Subheading"))
	_speeds.append(Kit.text("", &"Small"))
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(Kit.column(4, [
		Kit.text(who.call_sign, &"Subheading"),
		Kit.text(who.title, &"Small"),
		Kit.space(4.0),
		weapon,
		_line_with_parts(i, _parts[i]),
		_line_with_parts(i, _sidearms[i], Gear.SIDEARM),
		flies,
		Kit.space(6.0),
		pack,
		Kit.spring(),
		_kilos[i],
		bar,
		_speeds[i],
	]))
	return card


## What nobody carries, and what there is to buy.
func _stock() -> Control:
	var none: Array[String] = []
	none.resize(SHELVES.size())
	var icons: Array[String] = []
	icons.assign(SHELVES.values())
	var shelves: HBoxContainer = Kit.choices(none, icons, _shelf, func(which: int) -> void:
		_shelf = which
		_fill_shelf()
		_refresh())
	for i: int in SHELVES.size():
		(shelves.get_child(i) as Button).tooltip_text = SHELVES.keys()[i]
	_money = Kit.text("", &"Subheading")
	_on_the_shelf = Kit.column(4, [])
	_fill_shelf()
	var card: PanelContainer = PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.custom_minimum_size.x = STOCK_WIDTH
	card.add_child(Kit.column(4, [Kit.row(8, [Kit.icon("coins"), _money]), Kit.space(2.0), shelves, Kit.space(4.0), _on_the_shelf]))
	return card


func _fill_shelf() -> void:
	for old: Node in _on_the_shelf.get_children():
		old.queue_free()
	for list: Dictionary in [rack, prices, _left] as Array[Dictionary]:
		list.clear()
	var ids: Array[StringName] = []
	match _shelf:
		0:
			ids.assign(Gunsmith.WEAPONS.keys().filter(func(id: StringName) -> bool: return id != Gear.SIDEARM))
		1:
			ids = _for_the_pack()
		2:
			ids.assign(Stock.THINGS.keys().filter(Stock.is_for_flying))
		3:
			ids.assign(Stock.PRICES.keys().filter(func(id: StringName) -> bool: return id in Gunsmith.PARTS))
	_on_the_shelf.add_child(Kit.text(["Weapons that nobody carries", "What nobody carries", "Drones that nobody carries", "One is enough for all weapons"][_shelf], &"Small"))
	for id: StringName in ids:
		_left[id] = Kit.text("", &"Small")
		_left[id].custom_minimum_size.x = 16.0
		_left[id].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_left[id].visible = id not in Gunsmith.PARTS
		var title: Control = _weapon_button(_four.size() + Gunsmith.WEAPONS.keys().find(id)) if id in Gunsmith.WEAPONS else Kit.text(_title_of(id))
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if title is Button:
			rack[id] = title
		_on_the_shelf.add_child(Kit.row(8, [title, _left[id], _price_button(id) if id in Stock.PRICES else _from(Region.source_of(id))]))


## Drones and what hangs below them have a line of their own.
func _for_the_pack() -> Array[StringName]:
	var things: Array[StringName] = []
	things.assign(Stock.THINGS.keys().filter(func(id: StringName) -> bool: return not Stock.is_for_flying(id)))
	return things


func _from(place: Region.Place) -> Label:
	var words: Label = Kit.text(place.title, &"Small")
	words.custom_minimum_size.x = PRICE_WIDTH
	words.tooltip_text = "Comes with winning %s" % place.title
	words.mouse_filter = Control.MOUSE_FILTER_PASS
	return words


func _price_button(id: StringName) -> Button:
	var one: Button = Kit.button("+ " + Stock.credits(Stock.PRICES[id]), "", func() -> void:
		Stock.buy(id)
		_refresh(), &"Quiet")
	one.custom_minimum_size.x = PRICE_WIDTH
	one.add_theme_font_size_override(&"font_size", 18)
	prices[id] = one
	_explain(one, func() -> void:
		var short: int = Stock.PRICES[id] - Progress.money
		if id in Gunsmith.PARTS:
			_note.text = "%s for %s credits. %s" % [_title_of(id), Stock.credits(Stock.PRICES[id]), Gunsmith.PARTS[id].note] if Stock.owned(id) < 1 else "It's yours. Put it on with the wrench next to a weapon."
			short *= int(Stock.owned(id) < 1)
		else:
			_note.text = "Another %s for %s credits. %s" % [_title_of(id).to_lower() if id != &"smg" else "SMG", Stock.credits(Stock.PRICES[id]), Stock.THINGS[id].does if id in Stock.THINGS else "It's yours for good."]
		if short > 0:
			_note.text += " You need %s more." % Stock.credits(short))
	return one


func _title_of(id: StringName) -> String:
	return Stock.THINGS[id].title if id in Stock.THINGS else Gunsmith.PARTS[id].title if id in Gunsmith.PARTS else Gunsmith.WEAPONS[id].title


## `at` is what _picked can be.
func _weapon_button(at: int) -> Button:
	var one: Button = Kit.button(Gunsmith.WEAPONS[_kind_of(at)].title, "", _pick.bind(at), &"Choice")
	one.toggle_mode = true
	one.clip_text = true
	_explain(one, func() -> void: _preview(at))
	return one


## What's on a weapon or a drone, and the way to the gunsmith.
func _line_with_parts(i: int, what: Label, kind: StringName = &"") -> HBoxContainer:
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	what.clip_text = true
	what.mouse_filter = Control.MOUSE_FILTER_PASS
	var tools: Button = Kit.button("", "wrench", func() -> void: gunsmith_chosen.emit(i, kind if kind else StringName(_four[i].main[0])), &"Link")
	var for_whom: String = Specialist.ALL[i].call_sign
	tools.tooltip_text = "Drone for %s" % for_whom if kind == GunsmithScreen.DRONE else "Parts for %s's %s" % [for_whom, "pistol" if kind else "main weapon"]
	return Kit.row(4, [what, tools])


## One more or one less of something in a pack.
func _step(icon: String, i: int, thing: StringName, by: int) -> Button:
	var change: Callable = func() -> Array[Loadout]:
		var four: Array[Loadout] = _copy()
		four[i].pack[thing] = four[i].number_of(thing) + by
		return four
	var one: Button = Kit.button("", icon, _use.bind(change), &"Link")
	one.tooltip_text = "One %s %s for %s" % [Stock.THINGS[thing].title.to_lower(), "more" if by > 0 else "less", Specialist.ALL[i].call_sign]
	_explain(one, func() -> void:
		if by < 0 and _four[i].number_of(thing) == 0:
			return
		if by > 0 and Gear.left(thing, _four) < 1:
			_note.text = "Nobody has another %s to give away." % Stock.THINGS[thing].title.to_lower()
		elif by > 0 and _four[i].number_of(thing) >= Stock.THINGS[thing].most:
			_note.text = "One is enough."
		else:
			_note.text = Stock.THINGS[thing].does
			_show_weights(change.call()))
	return one


## `what` says what a click on it would do.
func _explain(one: Button, what: Callable) -> void:
	for comes: Signal in [one.mouse_entered, one.focus_entered] as Array[Signal]:
		comes.connect(func() -> void:
			_explains = what
			_tell())
	for goes: Signal in [one.mouse_exited, one.focus_exited] as Array[Signal]:
		goes.connect(func() -> void:
			_explains = Callable()
			_tell())


func _tell() -> void:
	_note.text = HINT
	_show_weights(_four)
	if _explains.is_valid():
		_explains.call()


func _kind_of(at: int) -> StringName:
	return _four[at].main[0] if at < _four.size() else Gunsmith.WEAPONS.keys()[at - _four.size()]


## The first click picks a weapon, and the second one what it changes places with.
func _pick(at: int) -> void:
	var is_first: bool = _picked < 0 or mini(_picked, at) >= _four.size()
	if _picked == at:
		_picked = -1
	elif is_first:
		_picked = at
	else:
		var next: Array[Loadout] = _exchanged(at)
		_picked = -1
		_use(func() -> Array[Loadout]: return next)
		return
	_refresh()


## What they'd carry if the picked weapon changed places with this one.
func _exchanged(at: int) -> Array[Loadout]:
	var four: Array[Loadout] = _copy()
	if maxi(_picked, at) < four.size():
		Gear.swap(four[_picked], four[at])
	else:
		Gear.give(four, mini(_picked, at), _kind_of(maxi(_picked, at)))
	return four


func _preview(at: int) -> void:
	if _picked >= 0 and _picked != at and mini(_picked, at) < _four.size():
		_show_weights(_exchanged(at))


## `what` returns what the four should carry from now on.
func _use(what: Callable) -> void:
	var next: Array[Loadout] = what.call()
	for i: int in next.size():
		if next[i].is_too_heavy():
			_refresh()
			_show_weights(next)
			return
	_four = next
	Gear.save(_four)
	_refresh()


func _copy() -> Array[Loadout]:
	var four: Array[Loadout] = []
	four.assign(_four.map(func(one: Loadout) -> Loadout: return Loadout.from_words(one.words())))
	return four


func _refresh() -> void:
	for i: int in _four.size():
		weapons[i].text = Gunsmith.WEAPONS[_four[i].main[0]].title
		weapons[i].set_pressed_no_signal(i == _picked)
		_parts[i].text = _titles_of(_four[i].main) if _four[i].main.size() > 1 else "No parts"
		_sidearms[i].text = ", ".join([Gunsmith.WEAPONS[Gear.SIDEARM].title] + ([_titles_of(_four[i].sidearm)] if _four[i].sidearm.size() > 1 else []))
		var drone: StringName = _four[i].drone()
		var module: StringName = _four[i].module()
		_drones[i].text = Stock.THINGS[drone].title if drone else "No drone"
		if module:
			# There's no room for the whole name next to the icon.
			_drones[i].text = _drones[i].text.trim_suffix(" drone")
		_modules[i].visible = module != &""
		if module:
			_modules[i].texture = load(Kit.ICON % Stock.THINGS[module].icon)
			_modules[i].tooltip_text = Stock.THINGS[module].title
		var weight: float = _four[i].weight_kg()
		for thing: StringName in _counts[i]:
			var count: int = _four[i].number_of(thing)
			_counts[i][thing].text = str(count) if count else ""
			less[i][thing].disabled = count == 0
			var would_be_too_much: bool = weight + _four[i].weight_of(thing) > Loadout.MOST_KG + 0.01
			more[i][thing].disabled = count >= Stock.THINGS[thing].most or Gear.left(thing, _four) < 1 or would_be_too_much
	_money.text = "%s credits" % Stock.credits(Progress.money)
	for id: StringName in _left:
		var count: int = Gear.left(id, _four)
		_left[id].text = str(count) if count else ""
		if id in prices:
			var has_enough: bool = id in Gunsmith.PARTS and count > 0
			prices[id].disabled = has_enough or Progress.money < Stock.PRICES[id]
			prices[id].text = "Yours" if has_enough else "+ " + Stock.credits(Stock.PRICES[id])
		if id in rack:
			rack[id].disabled = count < 1
			rack[id].set_pressed_no_signal(_picked >= _four.size() and _kind_of(_picked) == id)
	_tell()


## How heavy everything is, or would be if they carried this.
func _show_weights(next: Array[Loadout]) -> void:
	for i: int in _four.size():
		var before: float = _four[i].weight_kg()
		var after: float = next[i].weight_kg()
		_kilos[i].text = "%.1f kg" % after if absf(after - before) < 0.05 else "%.1f → %.1f kg" % [before, after]
		_bars[i].value = after
		var slower: int = roundi((1.0 - next[i].pace(Specialist.ALL[i])) * 100.0)
		_speeds[i].text = "Too heavy" if next[i].is_too_heavy() else ("%d%% slower" % slower if slower else "Full speed")
		var color: Color = Markers.color_of(&"enemy") if next[i].is_too_heavy() else (Markers.color_of(&"unsure") if slower else Color.WHITE)
		_bars[i].self_modulate = color
		if next[i].is_too_heavy():
			_note.text = "%s would carry %.1f kg. More than %d kg is too much for anybody." % [Specialist.ALL[i].call_sign, after, roundi(Loadout.MOST_KG)]


func _titles_of(line: PackedStringArray) -> String:
	return ", ".join(Array(line.slice(1)).map(func(id: String) -> String: return Gunsmith.PARTS[id].title))
