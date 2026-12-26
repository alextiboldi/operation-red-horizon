extends Kept
## What the player has achieved. An autoload.

const CREDITS_PER_POINT: int = 10
## A line of a report pays in full once, and only this part of it after that.
const AGAIN: int = 4

## The most points in each level that was won.
var best: Dictionary[StringName, int] = {}
## The parts that were last on each kind of weapon, see Gear. Before there were four loadouts, it also said which weapon the
## player carries.
var gear: Dictionary[StringName, StringName] = {&"weapon": &"rifle", &"rifle:1": &"suppressor", &"smg:1": &"suppressor", &"sniper:1": &"suppressor"}
## What each of the four carries, by call sign and in the words of a Loadout. Empty until somebody changes it.
var loadouts: Dictionary[StringName, PackedStringArray] = {}
var money: int = 0
## How much each line of a report has brought so far, the first time it paid this much. As in "forest:unseen".
var paid: Dictionary[StringName, int] = {}
## What was bought, on top of what everyone has from the start.
var stock: Dictionary[StringName, int] = {}
## The lessons that the player doesn't need any more, see ui/lessons.gd.
var learned: Dictionary[StringName, bool] = {}


func _ready() -> void:
	if not file:
		file = "user://progress.cfg"
	restore()


func has_won(level: StringName) -> bool:
	return level in best


## Call it for won missions only.
func record(level: StringName, points: int) -> void:
	best[level] = maxi(best.get(level, 0), points)
	keep()


## Pays for a mission, however it ended, and says what each line of its report brought. What nobody brought home pays half,
## and the other half once somebody does.
func earn(level: StringName, report: Mission.Report) -> Array[int]:
	var brought: Array[int] = []
	for line: Array in report.lines:
		var name_: StringName = "%s:%s" % [level, line[0]]
		var before: int = paid.get(name_, 0)
		var worth: int = line[2] * CREDITS_PER_POINT
		if report.state == Mission.State.LOST:
			worth /= 2
		brought.append(worth - before if worth > before else worth / AGAIN)
		paid[name_] = maxi(worth, before)
		money += brought[-1]
	keep()
	return brought


func learn(lesson: StringName) -> void:
	learned[lesson] = true
	keep()


func start_over() -> void:
	best.clear()
	learned.clear()
	loadouts.clear()
	stock.clear()
	paid.clear()
	money = 0
	keep()


## Private windows and some privacy settings throw everything away.
func will_last() -> bool:
	return OS.is_userfs_persistent()


func _names() -> Array[StringName]:
	return [&"best", &"gear", &"loadouts", &"stock", &"money", &"paid", &"learned"]
