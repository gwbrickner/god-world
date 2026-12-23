extends GutTest
## Lightning in a storm (#529): soft, seldom, only when it storms, and it says when it was.

const Lightning := preload("res://client/look/lightning.gd")
const Mood := preload("res://client/look/mood.gd")

const STEP := 1.0 / 60.0

var _mood: Mood
var _lightning: Lightning


func before_each() -> void:
	_mood = add_child_autofree(Mood.new())
	_lightning = _mood.lightning
	_lightning.set_process(false)
	watch_signals(_lightning)


## How often it flashed within so many seconds.
func _flashes_in(seconds: float) -> int:
	var before: int = get_signal_emit_count(_lightning, "flashed")
	for i in ceili(seconds / STEP):
		_lightning._process(STEP)
	return get_signal_emit_count(_lightning, "flashed") - before


func test_it_flashes_in_a_storm_and_never_soon_again() -> void:
	_mood.show_only(Mood.look("summer", "storm", "night"))
	_lightning.let(true)
	var count := _flashes_in(300.0)
	assert_between(
		count, floori(300.0 / (Lightning.EVERY.y + 2.0)), floori(300.0 / Lightning.EVERY.x)
	)


func test_not_in_other_weather_nor_when_it_snows() -> void:
	_lightning.let(true)
	for season: String in Mood.SEASONS:
		for weather: String in Mood.WEATHERS:
			if weather != "storm" or season == "winter":
				_mood.show_only(Mood.look(season, weather, "noon"))
				assert_eq(_flashes_in(60.0), 0, "%s, %s" % [season, weather])


func test_it_waits_until_somebody_lets_it() -> void:
	_mood.show_only(Mood.look("summer", "storm", "noon"))
	assert_eq(_flashes_in(60.0), 0)


func test_one_swell_and_no_flicker() -> void:
	var before := 0.0
	var turns := 0
	var is_rising := true
	for i in 200:
		var now := Lightning.bright_at(i * 0.01)
		if (is_rising != (now > before)) and now != before:
			is_rising = not is_rising
			turns += 1
		before = now
	assert_eq(turns, 1, "up once, and down once")
	assert_eq(Lightning.bright_at(Lightning.RISES), 1.0)
	assert_eq(before, 0.0, "it's dark again")


func test_it_says_where_it_was_when_it_is_brightest() -> void:
	_lightning.strike(Vector3(3.0, 1.0, 4.0), 1700.0)
	_lightning._process(Lightning.RISES * 0.5)
	assert_signal_not_emitted(_lightning, "flashed")
	_flashes_in(3.0)
	assert_signal_emit_count(_lightning, "flashed", 1)
	assert_signal_emitted_with_parameters(_lightning, "flashed", [Vector3(0.6, 0.0, 0.8), 1700.0])
	assert_false(_lightning._light.visible, "nothing of it is left")


func test_farther_is_fainter() -> void:
	assert_eq(Lightning.strength(Lightning.FAR.x), 1.0)
	assert_lt(Lightning.strength(3000.0), Lightning.strength(1000.0))
	assert_gt(Lightning.strength(9999.0), 0.0)
