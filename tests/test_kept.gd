extends TestCase
## Stories 5.8 and 5.10: settings and progress are still there after a refresh, whatever happened to their files.

const SETTINGS: GDScript = preload("res://autoload/settings.gd")
const PROGRESS: GDScript = preload("res://autoload/progress.gd")
const JUDGES_SECONDS: float = Pace.JUDGES_AFTER_SECONDS + Pace.SETTLES_SECONDS + 0.1

## Several runs may go on at the same time.
var _files: String = "user://test_%d_%%s.cfg" % OS.get_process_id()
var _now_usec: int = 0


func _exit_tree() -> void:
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(_files.get_file().get_slice("%", 0)):
			DirAccess.remove_absolute("user://" + file)


func test_settings_survive_a_refresh() -> void:
	var before: Node = _add(SETTINGS, "settings")
	before.look_speed = 1.7
	before.world_loudness = 0.25
	before.quality = before.Quality.LOW
	before.captions = true
	before.safe_colors = true
	before.bind(&"mortar", KEY_J)
	var after: Node = _again(SETTINGS, "settings")
	expect(is_equal_approx(after.look_speed, 1.7) and is_equal_approx(after.world_loudness, 0.25), "forgets numbers")
	expect(after.quality == after.Quality.LOW and after.captions and after.safe_colors, "forgets choices")
	expect(after.code_of(&"mortar") == KEY_J, "forgets a key")
	after.start_over()
	expect(after.code_of(&"mortar") == KEY_H and is_equal_approx(after.look_speed, 1.0), "can't go back to how it was")
	Settings.apply()


func test_a_key_that_is_taken_swaps() -> void:
	var settings: Node = _add(SETTINGS, "keys")
	var news: String = settings.bind(&"mortar", KEY_N)
	expect(news == "Night vision is on H now.", "says '%s'" % news)
	expect(settings.code_of(&"mortar") == KEY_N and settings.code_of(&"night_vision") == KEY_H, "two things on one key")
	expect(settings.bind(&"drone_up", KEY_H) == "", "takes a key from something that can't be meant at the same time")
	expect(settings.code_of(&"night_vision") == KEY_H, "night vision lost its key")
	expect(settings.key_name(&"mortar") == "N", "calls that key '%s'" % settings.key_name(&"mortar"))
	expect(settings.key_name(&"fire") == "Left button", "calls the mouse button '%s'" % settings.key_name(&"fire"))
	settings.start_over()
	Settings.apply()


## Whatever goes on whatever key, and however many times.
func test_no_two_things_ever_end_up_on_one_key() -> void:
	var settings: Node = _add(SETTINGS, "clashes")
	settings._is_busy = true
	var actions: Array[StringName] = Array(settings.ACTIONS.keys(), TYPE_STRING_NAME, &"", null)
	var codes: Array = actions.map(settings.code_of)
	var refused: int = 0
	for action: StringName in actions:
		for code: int in codes:
			settings.keys.clear()
			var before: Dictionary = settings.keys.duplicate()
			var news: String = settings.bind(action, code)
			for a: StringName in actions:
				for b: StringName in actions:
					if a < b and settings.code_of(a) == settings.code_of(b) and settings._are_both_meant(a, b):
						expect(false, "with %s on %s, %s and %s are on one key" % [action, settings.name_of(code), a, b])
			if settings.code_of(action) != code:
				refused += 1
				expect(settings.keys == before and settings.ACTIONS[action] not in news and news.contains("because"), "refuses %s on %s with '%s', and changes %s" % [action, settings.name_of(code), news, settings.keys])
			elif settings.keys.size() > 1:
				expect(news.contains(settings.name_of(settings._usual_code(action))), "doesn't say what else moved: '%s'" % news)
	expect(refused > 0 and refused < actions.size() * 3, "refuses %d keys" % refused)


func test_every_key_has_a_name_and_a_purpose() -> void:
	for action: StringName in InputMap.get_actions():
		if not action.begins_with("ui_"):
			expect(action in Settings.ACTIONS, "%s can't be changed in the settings" % action)
	for action: StringName in Settings.ACTIONS:
		expect(InputMap.has_action(action) and Settings.key_name(action) != "", "%s has no key" % action)


func test_settings_take_effect() -> void:
	var settings: Node = _add(SETTINGS, "effect")
	var bus: int = AudioServer.get_bus_index(&"Radio")
	settings.radio_loudness = 0.5
	expect(is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5)), "the radio is as loud as before")
	settings.radio_loudness = 0.0
	expect(AudioServer.is_bus_mute(bus), "silent isn't silent")
	settings.start_over()
	expect(not AudioServer.is_bus_mute(bus), "stays silent")
	var changes: Array[int] = [0]
	settings.changed.connect(func() -> void: changes[0] += 1)
	settings.quality = settings.Quality.LOW
	expect(changes[0] == 1, "says so %d times" % changes[0])
	Settings.apply()


func test_nonsense_in_the_files_does_no_harm() -> void:
	for nonsense: String in ["\u0000\u0001 [[[ not a file", "[kept]\nlook_speed=\"fast\"\nworld_loudness=900.0\nquality=77\nkeys={&\"fire\": \"x\", &\"nothing\": 4}\nbest=[1, 2]\n"] as Array[String]:
		for script: GDScript in [SETTINGS, PROGRESS] as Array[GDScript]:
			var file: FileAccess = FileAccess.open(_files % "nonsense", FileAccess.WRITE)
			file.store_string(nonsense)
			file.close()
			var kept: Node = _again(script, "nonsense")
			if script == SETTINGS:
				expect(is_equal_approx(kept.look_speed, 1.0) and kept.world_loudness <= 1.0 and kept.quality in kept.Quality.values(),
						"takes over nonsense: %s, %s, %s" % [kept.look_speed, kept.world_loudness, kept.quality])
				expect(kept.code_of(&"fire") == -MOUSE_BUTTON_LEFT, "nothing fires any more")
			else:
				expect(kept.best.is_empty(), "makes progress out of nonsense")
	Settings.apply()


func test_progress_survives_a_refresh() -> void:
	var before: Node = _add(PROGRESS, "progress")
	expect(not before.has_won(&"forest"), "starts with a mission won")
	before.record(&"forest", 180)
	before.record(&"forest", 120)
	var after: Node = _again(PROGRESS, "progress")
	expect(after.has_won(&"forest") and after.best[&"forest"] == 180, "keeps %s" % [after.best])
	after.start_over()
	expect(not _again(PROGRESS, "progress").has_won(&"forest"), "can't start over")


## With a file of its own, and nothing in it yet.
func _add(script: GDScript, name_: String) -> Node:
	DirAccess.remove_absolute(_files % name_)
	return _again(script, name_)


func _again(script: GDScript, name_: String) -> Node:
	var kept: Node = script.new()
	kept.file = _files % name_
	add_child(kept)
	return kept


## Players who leave it to the game get the best picture that still runs well.
func test_graphics_give_way_when_the_game_is_slow() -> void:
	var settings: Node = _add(SETTINGS, "pace")
	var pace: Pace = Pace.new(settings)
	_play_at(pace, 60.0, 20.0)
	_now_usec += 3600 * 1000000
	_play_at(pace, 60.0, 20.0)
	expect(settings.quality == settings.Quality.HIGH, "gives up looks without a reason")
	_play_at(pace, 31.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.MEDIUM, "stays slow")
	# Busy with the change, and then a hiccup.
	_play_at(pace, 3.0, 0.9)
	_play_at(pace, 40.0, JUDGES_SECONDS / 2.0)
	_play_at(pace, 4.0, 0.9)
	_play_at(pace, 40.0, JUDGES_SECONDS / 2.0)
	expect(settings.quality == settings.Quality.LOW, "one step isn't always enough")
	_play_at(pace, 55.0, 20.0)
	expect(settings.quality == settings.Quality.LOW and settings.is_quality_automatic, "doesn't stay there once it runs well")
	pace.try_better()
	expect(settings.quality == settings.Quality.LOW, "tries again in the next mission what was too slow in this one")
	# After a refresh. Maybe something else kept the computer busy the last time.
	settings = _again(SETTINGS, "pace")
	pace = Pace.new(settings)
	expect(settings.quality == settings.Quality.LOW, "starts slowly again after a refresh")
	pace.try_better()
	expect(settings.quality == settings.Quality.MEDIUM, "never finds out that the computer can do better again")
	_play_at(pace, 40.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.LOW, "stays slow on the next visit")
	settings.pick_quality(0)
	expect(settings.quality == settings.Quality.HIGH and settings.is_quality_automatic, "doesn't try again when asked to")
	settings.pick_quality(1)
	pace.try_better()
	expect(settings.quality == settings.Quality.LOW, "changes what the player chose")
	Settings.apply()


## Another program was busy, and now it isn't any more.
func test_graphics_come_back_on_later_visits() -> void:
	var settings: Node = _add(SETTINGS, "pace_later")
	settings.quality = settings.Quality.LOW
	var pace: Pace = Pace.new(settings)
	for mission: int in 3:
		pace.try_better()
		_play_at(pace, 60.0, 60.0)
	expect(settings.quality == settings.Quality.HIGH, "looks worse for good after one bad evening, at %d" % settings.quality)
	Settings.apply()


## Players rarely stand still while it judges: 35, 50 and 70 frames a second from high to low, and less in a fight.
func test_a_fight_doesnt_mislead_the_graphics() -> void:
	var settings: Node = _add(SETTINGS, "pace_fight")
	var pace: Pace = Pace.new(settings)
	_play_at(pace, 35.0, JUDGES_SECONDS + 0.2)
	expect(settings.quality == settings.Quality.MEDIUM, "never tries")
	var in_a_fight: Array[float] = [52.0, 36.0, 20.0]
	for second: int in 40:
		_play_at(pace, in_a_fight[settings.quality], 1.0)
	expect(settings.quality == settings.Quality.LOW, "a fight at %.0f frames a second, and it never looks again" % in_a_fight[settings.quality])
	Settings.apply()


## A processor that's too slow for fights. The graphics may not flicker with every one of them.
func test_graphics_dont_change_all_the_time() -> void:
	var settings: Node = _add(SETTINGS, "pace_flicker")
	var pace: Pace = Pace.new(settings)
	var changes: Array[int] = [0]
	settings.changed.connect(func() -> void: changes[0] += 1)
	for fight: int in 10:
		_play_at(pace, 42.0, 20.0)
		_play_at(pace, 25.0, 20.0)
	expect(settings.quality == settings.Quality.HIGH, "looks worse for nothing")
	expect(changes[0] <= 2 * 2 * Pace.TRIES, "changes %d times" % changes[0])
	settings.pick_quality(0)
	_play_at(pace, 25.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.MEDIUM, "picking \"Automatic\" again does nothing")
	Settings.apply()


## Such as a browser that saves energy, and draws 30 pictures a second whatever they look like.
func test_graphics_come_back_when_they_werent_the_reason() -> void:
	var settings: Node = _add(SETTINGS, "pace_in_vain")
	var pace: Pace = Pace.new(settings)
	_play_at(pace, 30.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.MEDIUM, "never tries")
	_play_at(pace, 30.0, 30.0)
	expect(settings.quality == settings.Quality.HIGH, "looks worse for nothing")
	# Plugged in again.
	_play_at(pace, 40.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.MEDIUM, "never tries again, though something has changed")
	# Someone who picks "Automatic" once more in the middle of that wants it to start over.
	settings.pick_quality(0)
	_play_at(pace, 30.0, JUDGES_SECONDS)
	expect(settings.quality == settings.Quality.MEDIUM, "ends up with quality %d after the player asked for a new try" % settings.quality)
	settings.pick_quality(3)
	expect(settings.quality == settings.Quality.HIGH and not settings.is_quality_automatic, "can't be told")
	pace = Pace.new(settings)
	_play_at(pace, 15.0, 30.0)
	expect(settings.quality == settings.Quality.HIGH, "changes what the player chose")
	Settings.apply()


func _play_at(pace: Pace, frames_per_second: float, seconds: float) -> void:
	pace.clock = func() -> int: return _now_usec
	for i: int in ceili(frames_per_second * seconds):
		_now_usec += roundi(1e6 / frames_per_second)
		pace.count()
