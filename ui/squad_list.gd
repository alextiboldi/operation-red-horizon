class_name SquadList
extends GridContainer
## Who else is in the squad, the number that picks them, whether they may shoot, what each of them is doing, and the
## battery of their drone while it's out.

const FINE: Texture2D = preload("res://ui/icons/user-check.svg")
const DOWN: Texture2D = preload("res://ui/icons/heart-pulse.svg")
const DEAD: Texture2D = preload("res://ui/icons/skull.svg")
const FIRES: Dictionary[Squad.Fire, Texture2D] = {
	Squad.Fire.HOLD: preload("res://ui/icons/hand.svg"),
	Squad.Fire.RETURN: null,
	Squad.Fire.OPEN: preload("res://ui/icons/flame.svg"),
}
const FONT_SIZE: int = 17
const ICON_SIZE: float = 20.0

var squad: Squad
## Whom the player steers. They know how that one is.
var own: Operator

var _others: Array[SquadMate] = []
var _numbers: Array[Label] = []
var _icons: Array[TextureRect] = []
var _fires: Array[TextureRect] = []
var _doings: Array[Label] = []
var _batteries: Array[Label] = []


func _ready() -> void:
	columns = 6
	add_theme_constant_override("h_separation", 10)
	if squad:
		_others = squad.others_than(own)
	for mate: SquadMate in _others:
		_icons.append(_add_icon())
		_numbers.append(_add_text(""))
		_numbers[-1].modulate.a = 0.75
		_add_text(mate.operator.call_sign).custom_minimum_size.x = 48.0
		_fires.append(_add_icon())
		_doings.append(_add_text(""))
		_doings[-1].modulate.a = 0.75
		_batteries.append(_add_text(""))


## What it shows for each of them, null for the usual.
func fires() -> Array[Texture2D]:
	return Array(_fires.map(func(icon: TextureRect) -> Texture2D: return icon.texture), TYPE_OBJECT, &"Texture2D", null)


func _process(_delta: float) -> void:
	for i: int in _icons.size():
		var state: HealthComponent.State = _others[i].operator.health.state
		_icons[i].texture = [FINE, DOWN, DEAD][state]
		_icons[i].modulate = Color.WHITE if state == HealthComponent.State.UP else Hud.WARNING
		_numbers[i].text = Settings.key_name(PlayerController.PICKS[i])
		_fires[i].texture = FIRES[_others[i].fire] if not _others[i].has_person else null
		_doings[i].text = _others[i].doing()
		var drone: Drone = _others[i].operator.drone
		_batteries[i].text = Hud.battery_of(drone) if drone.is_out() else ""
		_batteries[i].modulate = Hud.WARNING if drone.battery < Hud.LOW_BATTERY else Color.WHITE


func _add_icon() -> TextureRect:
	var icon: TextureRect = TextureRect.new()
	icon.custom_minimum_size = Vector2.ONE * ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	return icon


func _add_text(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(label)
	return label
