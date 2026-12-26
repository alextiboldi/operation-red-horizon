class_name Hud
extends CanvasLayer
## What a player has to know at a glance: stance, health, rounds, and whether a shot would land where they look.

const STANCES: Dictionary[Operator.Stance, String] = {
	Operator.Stance.STAND: "Standing",
	Operator.Stance.CROUCH: "Crouched",
	Operator.Stance.PRONE: "Prone",
}
const STANCE_ICONS: Dictionary[Operator.Stance, Texture2D] = {
	Operator.Stance.STAND: preload("res://ui/icons/person.svg"),
	Operator.Stance.CROUCH: preload("res://ui/icons/person-sitting.svg"),
	Operator.Stance.PRONE: preload("res://ui/icons/person-lying.svg"),
}
const HAND: Texture2D = preload("res://ui/icons/hand.svg")
const DANGER: Texture2D = preload("res://ui/icons/bomb.svg")
const SEEN: Texture2D = preload("res://ui/icons/eye.svg")
const UNSEEN: Texture2D = preload("res://ui/icons/eye-off.svg")
const WARNING: Color = Color(1.0, 0.45, 0.3)
## What the display counts in the pack, apart from what has a row of its own.
const IN_THE_PACK: Array[StringName] = [&"first_aid", &"smoke", &"flash"]
## Below this share of the health or the magazine, the number turns red.
const LOW: float = 0.3
const LOW_BATTERY: float = 0.2
const BEATS_EVERY_SECONDS: float = 0.95
const HIT_FADES_PER_SECOND: float = 1.4
## Over the last seconds of being blind, everything comes back.
const COMES_BACK_SECONDS: float = 1.6
## Hints start here, or below whatever else is in their way.
const HINTS_FROM: float = 122.0
const GAP: float = 8.0

@export var player: PlayerController
## The mission to show goals, a map and radio messages of, if any.
var stage: Stage
var planner: Planner

var _until_beat: float = 0.0
## How red the edges still are from the last hit, and the health that was left.
var _hit: float = 0.0
var _health_before: float = 1.0
var _battery_was_low: bool = false
var _was_blind: bool = false
var _pack_texts: Dictionary[StringName, Label] = {}

@onready var awareness: Awareness = $Awareness
@onready var markers: Markers = $Markers
@onready var compass: Compass = $Compass
@onready var wheel_view: WheelView = $WheelView
@onready var radio: RadioLog = $RadioLog
@onready var _lessons: Lessons = $Lessons
@onready var night_vision: ColorRect = %NightVision
@onready var _film: ShaderMaterial = %Film.material
@onready var _strikes: Control = %Strikes
@onready var _strikes_text: Label = %StrikesText
@onready var _module: Control = %Module
@onready var _module_icon: TextureRect = %ModuleIcon
@onready var _module_text: Label = %ModuleText
@onready var _lens: ColorRect = %Lens
@onready var _lens_panel: Control = %LensPanel
@onready var _lens_text: Label = %LensText
@onready var _height: Label = %Height
@onready var _goals: Control = %GoalPanel
@onready var _battery: Control = %Battery
@onready var _battery_bar: Range = %BatteryBar
@onready var _drone_row: Control = %DroneRow
@onready var _drone_text: Label = %DroneText
@onready var _spare_batteries: Label = %SpareBatteries
@onready var _charge_row: Control = %ChargeRow
@onready var _charge_text: Label = %ChargeText
@onready var _laid: Label = %Laid
@onready var _pack: Control = %Pack
@onready var _heavy_vest: Control = %HeavyVest
@onready var exposure_bar: Range = %ExposureBar
@onready var _exposure_icon: TextureRect = %ExposureIcon
@onready var _hidden: Label = %Hidden
@onready var _stance_icon: TextureRect = %StanceIcon
@onready var _stance: Label = %Stance
@onready var _health_row: Control = %HealthRow
@onready var _health_bar: Range = %HealthBar
@onready var _health: Label = %Health
@onready var _weapon: Label = %Weapon
@onready var _rounds: Label = %Rounds
@onready var _spare: Label = %Spare
@onready var _slash: Label = %Slash
@onready var _reload_icon: Control = %ReloadIcon
@onready var _reload: Label = %Reload
@onready var _crosshair: Control = %Crosshair
@onready var _blocked: Control = %Blocked
@onready var _help_panel: Control = %HelpPanel
@onready var _help: Label = %Help
@onready var _help_icon: TextureRect = $HelpPanel/Rows/Line/Icon
@onready var _help_bar: Range = %HelpBar


## Children are ready before their parents, and these need to know whom they show.
func _enter_tree() -> void:
	(get_node("Awareness") as Awareness).player = player
	(get_node("Markers") as Markers).player = player
	(get_node("Compass") as Compass).player = player
	(get_node("WheelView") as WheelView).player = player
	(get_node("Captions") as Captions).player = player
	(get_node("Lessons") as Lessons).player = player
	(get_node("Lessons") as Lessons).known = Progress.learned.duplicate()
	(get_node("Left/Squad/SquadList") as SquadList).squad = player.squad
	(get_node("Left/Squad/SquadList") as SquadList).own = player.operator
	if stage:
		(get_node("Markers") as Markers).mission = stage.mission
		(get_node("Compass") as Compass).mission = stage.mission


func _ready() -> void:
	# Bars and pictures would catch the mouse, which a browser leaves wherever it was when the mission began.
	for part: Control in find_children("*", "Control", false):
		part.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	if stage:
		_add_planner()
	%Squad.visible = player.squad != null
	for thing: StringName in IN_THE_PACK:
		_pack_texts[thing] = Kit.text("")
		_pack_texts[thing].add_theme_font_size_override(&"font_size", 18)
		_pack.add_child(Kit.row(10, [Kit.icon(Stock.THINGS[thing].icon, 28.0), _pack_texts[thing]]))
	_lessons.set_physics_process(stage != null and stage.mission != null)
	_lessons.learned.connect(Progress.learn)
	player.refused.connect(_on_refused)
	player.drone.changed.connect(_on_drone_changed)
	if player.squad:
		player.squad.said.connect(func(who: Operator, line: String) -> void: radio.say(who.call_sign, line))
		player.squad.called.connect(func(who: Operator, what: String, at: Vector3) -> void:
			radio.say(who.call_sign, "%s, %s." % [what, Compass.way_to(player.operator.global_position, at)]))
		player.squad.ordered.connect(_on_ordered)
	if stage:
		%GoalPanel.show()
		stage.mortar.called.connect(func(_points: PackedVector3Array) -> void: radio.say("Mortar", "Fire mission. %d seconds, heads down." % roundi(Mortar.DELAY_SECONDS)))
	if stage and not stage.mission:
		var measured: RangePanel = RangePanel.new()
		measured.player = player
		%GoalPanel.add_child(measured)
	elif stage:
		var goals: GoalList = GoalList.new()
		goals.stage = stage
		goals.own = player.operator
		%GoalPanel.add_child(goals)
		for objective: Objective in stage.mission.objectives:
			objective.settled.connect(_on_settled.bind(objective))
		# After what's to say about the goal that brought it.
		stage.mission.extraction.opened.connect(_on_helicopter_called, CONNECT_DEFERRED)


## Next to the lists on the left, on top of everything else, and with everything out of the way that nobody can use meanwhile.
func _add_planner() -> void:
	planner = Planner.new()
	planner.stage = stage
	planner.player = player
	planner.link = player.link
	planner.own = player.operator
	planner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	planner.offset_left = -236.0
	planner.offset_right = 620.0
	planner.offset_top = -312.0
	planner.offset_bottom = 288.0
	add_child(planner)
	player.map_turned.connect(func() -> void:
		for part: Control in [markers, $Ammo] as Array[Control]:
			part.visible = not player.is_reading_map)


func _on_settled(objective: Objective) -> void:
	var is_done: bool = objective.state == Objective.State.DONE
	Beeper.play(self, &"objective_done" if is_done else &"objective_failed")
	radio.say("Command", objective.outcome)
	if is_done and stage.mission.is_goal_reached() and not objective.is_optional:
		radio.say("Command", "That's what you came for. Get to the helicopter.")


func _on_helicopter_called() -> void:
	if not stage.mission.is_goal_reached():
		radio.say("Command", "The helicopter is coming. Get everyone to it.")


## What somebody else wants from the player. Whether they do it is up to them.
func _on_ordered(order: Squad.Order, whom: SquadMate, by: Operator, at: Vector3) -> void:
	if by == player.operator or whom and whom.operator != player.operator:
		return
	var line: String = WheelView.title_of(order, Usable.task_at(player.squad.minds[0].path.nearest_to(at), get_tree()) if at.is_finite() else null, player.squad.mark_at(at) if at.is_finite() else null)
	if not whom:
		line = "Everyone, " + line.to_lower()
	if Squad.is_about(order, at):
		line += ", " + Compass.way_to(player.operator.global_position, at)
		compass.ask_for(at, WheelView.ICONS[order])
	radio.say(by.call_sign, line + ".")


func _on_refused(what: String, why: String) -> void:
	Beeper.play(self, &"ui_back")
	radio.say(what, why)


func _on_drone_changed() -> void:
	if player.drone.state == Drone.State.PACKED and player.drone.watches != Vector3.INF and player.drone.charge < Drone.LOWEST_BATTERY_TO_START and player.drone.spares > 0:
		radio.say("Drone", "Hold %s for a new battery, and it goes back up." % Settings.key_name(&"drone"))
	elif player.drone.state == Drone.State.RETURNS:
		radio.say("Drone", "Coming home.")
	elif player.drone.state == Drone.State.WAITS:
		radio.say("Drone", "Landed %s. It's on the map." % ("where the jammer ends" if Jammer.covers(player.operator.global_position) else "at the nearest way in"))


## As in "64%  96 s".
static func battery_of(drone: Drone) -> String:
	return "%d%%  %d s" % [ceili(drone.battery * 100.0), roundi(drone.battery * drone.kind.battery_seconds)]


func _process(delta: float) -> void:
	var sees_warmth: bool = player.sees_warmth()
	night_vision.visible = player.night_vision or sees_warmth
	(night_vision.material as ShaderMaterial).set_shader_parameter("is_thermal", sees_warmth)
	var operator: Operator = player.operator
	var is_up: bool = operator.health.state == HealthComponent.State.UP
	_stance.text = STANCES[operator.stance] if is_up else ("Down" if operator.health.state == HealthComponent.State.DOWN else "Dead")
	_stance_icon.texture = STANCE_ICONS[operator.stance if is_up else Operator.Stance.PRONE]
	var health: float = operator.health.health / operator.health.maximum
	_health.text = str(ceili(operator.health.health))
	_health_bar.value = health
	_health_row.modulate = WARNING if health < LOW else Color.WHITE
	_hit = maxf(_hit - delta * HIT_FADES_PER_SECOND, clampf((_health_before - health) * 3.0, 0.0, 0.9))
	_health_before = health
	_film.set_shader_parameter("hit", _hit)
	_film.set_shader_parameter("hurt", clampf(1.0 - health / (LOW * 1.5), 0.0, 1.0))
	_film.set_shader_parameter("smoke", 0.0 if sees_warmth else SmokeCloud.thickness_at(player.camera().global_position))
	var white: float = clampf(operator.blind_left / COMES_BACK_SECONDS, 0.0, 1.0)
	_film.set_shader_parameter("white", white)
	markers.modulate.a = 1.0 - white
	if operator.is_blind() and not _was_blind:
		Beeper.play(self, &"ringing")
	_was_blind = operator.is_blind()
	_until_beat -= delta
	if _until_beat <= 0.0 and (health < LOW and operator.health.state != HealthComponent.State.DEAD or player.is_flying() and player.drone.battery < LOW_BATTERY):
		_until_beat = BEATS_EVERY_SECONDS
		Beeper.play(self, &"battery_low" if player.is_flying() else &"heartbeat", -8.0)

	exposure_bar.value = operator.exposure.value
	_exposure_icon.texture = UNSEEN if operator.exposure.is_hidden else SEEN
	_hidden.visible = operator.exposure.is_hidden

	var weapon: WeaponComponent = operator.weapon
	var grenades: int = operator.pack.get(Grenade.LAUNCHED, 0)
	_weapon.text = Gunsmith.PARTS[&"launcher"].title if operator.uses_launcher else weapon.data.title
	_rounds.text = str(grenades if operator.uses_launcher else weapon.rounds)
	_rounds.modulate = WARNING if (grenades == 0 if operator.uses_launcher else weapon.rounds < weapon.data.magazine_size * LOW) else Color.WHITE
	_spare.text = str(weapon.spare_rounds)
	for part: Control in [_slash, _spare] as Array[Control]:
		part.visible = not operator.uses_launcher
	_reload_icon.visible = weapon.reload_left > 0.0
	_reload.text = "Reloading" if weapon.reload_left > 0.0 else (Settings.key_name(&"reload") + " to reload" if weapon.rounds == 0 and weapon.spare_rounds > 0 else "")

	_show_drone(player.drone)
	var laid: int = player.squad.charges_of(operator).size() if player.squad else 0
	_charge_row.visible = operator.charges > 0 or laid > 0
	_charge_text.text = str(operator.charges)
	_laid.text = "%s to set off %d" % [Settings.key_name(&"charge"), laid] if laid else ""
	for thing: StringName in _pack_texts:
		var count: int = operator.pack.get(thing, 0)
		_pack_texts[thing].text = str(count)
		(_pack_texts[thing].get_parent() as Control).visible = count > 0
	_pack.visible = _pack_texts.keys().any(func(thing: StringName) -> bool: return operator.pack.get(thing, 0) > 0)
	_heavy_vest.visible = operator.health.has_heavy_vest
	_show_lens(player.rig.zoom >= 1.0, player.is_away(), player.is_scoped())
	_lessons.position.y = maxf(HINTS_FROM, maxf(_end_of(_lens_panel), _end_of(_goals) if _lessons.position.x < _goals.get_rect().end.x + GAP else 0.0))

	# Down the sights, the sights show where it shoots.
	var over_the_shoulder: bool = is_up and player.rig.aim < 0.5 and not player.is_away()
	var blocked: bool = over_the_shoulder and not operator.uses_launcher and player.is_shot_blocked()
	_crosshair.visible = over_the_shoulder and not blocked and not player.is_reading_map and not player.wheel.is_open
	_blocked.visible = blocked

	# What it's busy with that only the player can ask for, and with which key.
	var asked: Dictionary[Usable, StringName] = {player.drone.hatch: &"drone", operator.bag: &"charge", operator.kit: &"first_aid"}
	var thing: Usable = null if not is_up else operator.using if operator.using in asked else operator.in_reach()
	var charge: Charge = Charge.threatening(operator.global_position, get_tree()) if is_up else null
	if is_up and not charge and not thing:
		charge = Charge.threatening(operator.global_position, get_tree(), true)
	_help_panel.visible = thing != null or charge != null or player.can_step_over()
	_help_panel.modulate = WARNING if charge else Color.WHITE
	_help_icon.texture = DANGER if charge else HAND
	if charge:
		_help.text = "Too close to a charge" if charge.waits else "Get clear! %d" % ceili(charge.left)
		_help_bar.value = 0.0 if charge.waits else charge.left / Charge.SECONDS
	elif player.can_step_over():
		_help.text = "%s to step into %s's boots" % [Settings.key_name(&"use"), player.watched.operator.call_sign]
		_help_bar.value = 0.0
	elif thing and not thing.is_for(operator):
		_help.text = thing.takes
		_help_bar.value = 0.0
	elif thing:
		_help.text = "Hold %s to %s" % [Settings.key_name(asked.get(thing, &"use")), thing.action]
		_help_bar.value = operator.used_seconds / thing.seconds


func _end_of(panel: Control) -> float:
	return panel.get_rect().end.y + GAP if panel.visible else 0.0


## How long the player's own drone can stay up, and a warning once that isn't long.
func _show_drone(drone: Drone) -> void:
	_drone_row.visible = drone.is_along
	var is_low: bool = drone.battery < LOW_BATTERY
	_drone_text.text = battery_of(drone)
	_drone_row.modulate = WARNING if is_low else Color.WHITE
	_spare_batteries.text = "+%d" % drone.spares if drone.spares else ""
	if is_low and not _battery_was_low and drone.is_in_the_air():
		Beeper.play(self, &"battery_low", -8.0)
		radio.say("Drone", "Battery at %d%%." % roundi(LOW_BATTERY * 100.0))
	_battery_was_low = is_low


## The frame around what binoculars, a scope or a camera somewhere else show, and what their display says.
func _show_lens(is_spotting: bool, is_away: bool, is_scoped: bool) -> void:
	var is_flying: bool = player.is_flying()
	_lens.visible = is_spotting or is_away or is_scoped
	_lens_panel.visible = is_spotting or is_away
	if is_scoped:
		(_lens.material as ShaderMaterial).set_shader_parameter("kind", 3.0 if player.operator.weapon.is_zoomed_out else 2.0)
	_battery.visible = is_flying
	_height.visible = is_flying
	_strikes.visible = player.mortar != null and player.mortar.strikes > 0
	if _strikes.visible:
		_strikes_text.text = "%s for mortar, %d left" % [Settings.key_name(&"mortar"), player.mortar.strikes]
	_module.visible = is_flying and player.drone.module in Drone.COSTS
	if _module.visible:
		var thing: Stock.Thing = Stock.THINGS[player.drone.module]
		_module_icon.texture = load(Kit.ICON % thing.icon)
		_module.modulate.a = 1.0 if player.drone.battery >= Drone.COSTS[player.drone.module] else 0.5
		_module_text.text = "%s in %d s" % [thing.title, ceili(player.drone.ready_in)] if player.drone.ready_in > 0.0 else "%s for %s" % [Settings.key_name(&"fire"), thing.title.to_lower()]
		if player.drone.module == &"pulse" and player.drone.ready_in == 0.0:
			_module_text.text += ", %d below" % Pulse.count_below(player.drone.global_position, get_tree())
	if is_away:
		(_lens.material as ShaderMaterial).set_shader_parameter("kind", 1.0)
	var noise: float = Jammer.noise_at(player.drone.global_position) if is_flying else 0.0
	(_lens.material as ShaderMaterial).set_shader_parameter("noise", noise)
	if player.watched:
		_lens_text.text = player.watched.operator.call_sign
		_lens_text.modulate = Color.WHITE
	elif is_flying:
		var strain: float = player.drone.strain()
		_lens_text.text = "Jammed" if noise > 0.0 else "Drone  %d m" % roundi(strain * player.drone.kind.range_m)
		_lens_text.modulate = WARNING if strain > 0.9 or noise > 0.0 else Color.WHITE
		_height.text = "%d m up" % roundi(player.drone.height_m())
		_height.modulate = WARNING if player.drone.is_in_earshot() else Color.WHITE
		_battery_bar.value = player.drone.battery
		_battery.modulate = WARNING if player.drone.battery < LOW_BATTERY else Color.WHITE
	elif is_spotting:
		(_lens.material as ShaderMaterial).set_shader_parameter("kind", 0.0)
		_lens_text.text = "%d m" % roundi(player.rig.global_position.distance_to(player.rig.looks_at))
		_lens_text.modulate = Color.WHITE
	(_lens.material as ShaderMaterial).set_shader_parameter("size", _lens.size)
