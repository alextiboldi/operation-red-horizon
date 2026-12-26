class_name Kit
extends Object
## Makes the controls that the menus consist of. How they look is up to ui/theme.tres.

const ICON: String = "res://ui/icons/%s.svg"


static func text(words: String, style: StringName = &"", wraps: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = words
	label.theme_type_variation = style
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func icon(name: String, size: float = 24.0) -> TextureRect:
	var picture: TextureRect = TextureRect.new()
	picture.texture = load(ICON % name)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.custom_minimum_size = Vector2.ONE * size
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func button(words: String, icon_name: String, pressed: Callable, style: StringName = &"") -> Button:
	var one: Button = Button.new()
	one.text = words
	if icon_name:
		one.icon = load(ICON % icon_name)
		one.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	one.theme_type_variation = style
	one.alignment = HORIZONTAL_ALIGNMENT_LEFT
	one.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	one.pressed.connect(func() -> void: Beeper.play(one, &"ui_click"))
	one.pressed.connect(pressed)
	one.mouse_entered.connect(func() -> void: Beeper.play(one, &"ui_hover", -8.0))
	return one


static func column(gap: int, children: Array[Control]) -> VBoxContainer:
	return _fill(VBoxContainer.new(), gap, children) as VBoxContainer


static func row(gap: int, children: Array[Control]) -> HBoxContainer:
	return _fill(HBoxContainer.new(), gap, children) as HBoxContainer


## A row of buttons of which one is always picked. `picked` gets its number.
static func choices(titles: Array[String], icons: Array[String], current: int, picked: Callable) -> HBoxContainer:
	var line: HBoxContainer = row(4, [])
	var group: ButtonGroup = ButtonGroup.new()
	for i: int in titles.size():
		var one: Button = button(titles[i], icons[i] if icons else "", picked.bind(i), &"Choice")
		one.toggle_mode = true
		one.button_group = group
		one.button_pressed = i == current
		line.add_child(one)
	return line


static func slider(from: float, to: float, value: float, moved: Callable) -> HSlider:
	var one: HSlider = HSlider.new()
	one.min_value = from
	one.max_value = to
	one.step = (to - from) / 100.0
	one.value = value
	one.custom_minimum_size = Vector2(220.0, 28.0)
	one.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	one.value_changed.connect(moved)
	return one


static func sheet(content: Control) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = &"Sheet"
	panel.add_child(content)
	return panel


static func space(height: float) -> Control:
	var gap: Control = Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


## Everything before it goes to one end, and everything after it to the other.
static func spring() -> Control:
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap


static func _fill(container: BoxContainer, gap: int, children: Array[Control]) -> BoxContainer:
	container.add_theme_constant_override(&"separation", gap)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Control in children:
		container.add_child(child)
	return container
