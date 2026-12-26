class_name RangePanel
extends VBoxContainer
## On the firing range: what the weapon in hand really does, and how that differs from the one before it.

const UNKNOWN: String = "–"


## One measurement: which one of RangeMeter's, how to write it, and whether more of it is better, 1, or less, -1. What can only
## be true or not has two texts instead, and another measurement that says whether anybody knows yet.
class Row:
	var property: StringName
	var format: String
	var better: int
	var known_by: StringName
	var value: Label = Kit.text(UNKNOWN)
	var change: Label = Kit.text("", &"Small")
	var now: float = 0.0
	var before: float = 0.0

	func _init(property_: StringName, format_: String, better_: int, known_by_: StringName = property_) -> void:
		property = property_
		format = format_
		better = better_
		known_by = known_by_

	func words() -> String:
		return format % now if known_by == property else format.get_slice("|", 0 if now else 1)


var player: PlayerController

var _meter: RangeMeter = RangeMeter.new()
var _weapon: WeaponComponent
var _rows: Dictionary[String, Row] = {
	"Magazine": Row.new(&"rounds", "%.0f", 1),
	"Velocity": Row.new(&"velocity", "%.0f m/s", 1),
	"Kick": Row.new(&"kick", "%.2f°", -1),
	"Heard up to": Row.new(&"heard_m", "%.0f m", -1),
	"Up in": Row.new(&"raise_seconds", "%.2f s", -1),
	"Walking": Row.new(&"walk_speed", "%.1f m/s", 1),
	"Magnifies": Row.new(&"magnifies", "%.1f×", 1),
	"Behind leaves": Row.new(&"sees_through_leaves", "Sees people|Sees nothing", 0, &"magnifies"),
	"Last hit": Row.new(&"hit_m", "%.0f m", 0),
	"Damage": Row.new(&"damage", "%.0f", 1),
	"Heavy vest": Row.new(&"is_through", "Gets through|Stops it", 0, &"hit_m"),
}


func _ready() -> void:
	_meter.operator = player.operator
	player.operator.add_child(_meter)
	add_theme_constant_override(&"separation", 6)
	add_child(Kit.text("Measured here", &"Subheading"))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 14)
	for title: String in _rows:
		var row: Row = _rows[title]
		row.value.custom_minimum_size.x = 92.0
		row.value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.change.custom_minimum_size.x = 44.0
		for cell: Control in [Kit.text(title), row.value, row.change] as Array[Control]:
			grid.add_child(cell)
	add_child(grid)
	add_child(Kit.text("Esc, then Gunsmith, to change parts", &"Small"))


func _exit_tree() -> void:
	_meter.queue_free()


func shows(title: String) -> String:
	return _rows[title].value.text


## Compared with the weapon before, as in "-15%".
func change(title: String) -> String:
	return _rows[title].change.text


func _process(_delta: float) -> void:
	var is_other: bool = player.operator.weapon != _weapon
	_weapon = player.operator.weapon
	if player.operator.is_at_the_sights() and player.rig.aim >= 1.0 and not player.is_away():
		_meter.magnifies = tan(deg_to_rad(CameraRig.AIMING_FOV) / 2.0) / tan(deg_to_rad(player.rig.camera.fov) / 2.0)
		_meter.sees_through_leaves = player.sees_warmth()
	for row: Row in _rows.values() as Array[Row]:
		if is_other:
			row.before = row.now
		row.now = _meter.get(row.property)
		row.value.text = row.words() if float(_meter.get(row.known_by)) > 0.0 else UNKNOWN
		var percent: int = roundi((row.now / row.before - 1.0) * 100.0) if row.now > 0.0 and row.before > 0.0 else 0
		row.change.text = "%+d%%" % percent if percent and row.better else ""
		row.change.modulate = Markers.color_of(&"locked" if signi(percent) == row.better else &"enemy")
