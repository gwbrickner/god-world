extends GutTest
## Weather (#344).

const Content := preload("res://content.gd")
const Farming := preload("res://farming.gd")
const Jobs := preload("res://jobs.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const Weather := preload("res://weather.gd")
const World := preload("res://world.gd")

const DAY := 1440
const YEAR := 40 * DAY

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")


## Only the weather, for so many days: minutes of each kind, and what was told.
func _let_pass(days: int) -> Dictionary:
	var minutes := {}
	for i in days * DAY:
		_world._tick += 1
		_world.weather.step(_world)
		var kind: String = _world.weather.kind()
		minutes[kind] = minutes.get(kind, 0) + 1
	return minutes


func _put(kind: String, hours: int) -> void:
	var spell := {"kind": kind, "until": _world.tick + hours * 60, "cause": "nature"}
	_world.weather._spells.assign([spell])


func test_a_year_has_all_of_it_and_the_same_world_the_same_weather() -> void:
	var minutes := _let_pass(40)
	for kind: String in ["clear", "cloudy", "rain", "snow"]:
		assert_gt(minutes.get(kind, 0), 10 * 60, kind)
	assert_lt(minutes.get("storm", 0), 6 * DAY)
	_make_world()
	assert_eq(_let_pass(40), minutes)


func test_snow_falls_only_in_winter() -> void:
	for i in 80 * DAY:
		_world._tick += 1
		_world.weather.step(_world)
		if _world.weather.kind() == "snow":
			# one that began on the last day of winter can go on for some hours
			assert_has([1, 4], _world.calendar.season(_world.tick))


func test_a_storm_is_seen_a_day_before() -> void:
	var told := {}
	_world.happened.connect(
		func(world: World, one: Dictionary, _m: String, _h: Dictionary) -> void:
			told.get_or_add(one["kind"], []).append(world.tick)
	)
	_let_pass(200)
	assert_gt(told["storm"].size(), 3)
	for i in told["storm"].size():
		var ahead: int = told["storm"][i] - told["storm_coming"][i]
		assert_between(ahead, 1, DAY)


func test_warm_in_summer_and_cold_in_winter() -> void:
	var by_season := {1: [], 2: [], 3: [], 4: []}
	for day in 40:
		_world._tick = day * DAY + 8 * 60  # 14:00
		by_season[_world.calendar.season(_world.tick)].append(_world.weather.temperature(_world))
	var usual := {}
	for season: int in by_season:
		usual[season] = by_season[season].reduce(func(a: int, b: int) -> int: return a + b) / 10
	assert_gt(usual[2], usual[1])
	assert_gt(usual[2], usual[3])
	assert_lt(usual[4], 10)
	_world._tick = 12 * DAY + 8 * 60
	var noon: int = _world.weather.temperature(_world)
	_world._tick = 12 * DAY + 20 * 60  # 02:00
	assert_lt(_world.weather.temperature(_world), noon + 4)


func test_no_rain_for_long_is_a_drought_until_it_rains() -> void:
	_config["weather"]["weights"]["spring"] = {"clear": 1, "rain": 0}
	_config["weather"]["weights"]["summer"] = {"clear": 1, "rain": 0}
	_make_world()
	_let_pass(8)
	assert_eq(_world.weather.kind(), "clear")
	assert_has(_world.chronicle.lines_since(-1, 9), "It hasn't rained for 7 days")
	_let_pass(3)
	assert_eq(_world.weather.kind(), "drought")
	assert_lt(_world.weather.field_effect(), 0.0)
	_put("rain", 5)
	_let_pass(1)
	assert_ne(_world.weather.kind(), "drought")
	assert_has(_world.chronicle.lines_since(-1, 9), "It rained again, and the drought is over")


func test_what_a_summer_does_to_a_field() -> void:
	var farming: Farming = _world.farming
	var most: float = _world.weather.field_most()
	var left := {}
	for weather: float in [-0.9, -0.1, 0.0, 0.1]:
		var crop := {"state": "growing", "minutes": 0.0, "tended": 10, "weather": weather}
		farming._grow(crop, 3, 1.0, most)
		left[weather] = crop["left"]
	assert_eq(left, {-0.9: 144, -0.1: 216, 0.0: 240, 0.1: 264})
	var old := {"state": "growing", "minutes": 0.0, "tended": 10}  # from before #344
	farming._grow(old, 3, 1.0, most)
	assert_eq(old["left"], 240)


func test_nobody_works_outside_in_a_storm_and_they_stay_home() -> void:
	while _world.calendar.minute_of_day(_world.tick) != 9 * 60:
		_world.step()
	_put("storm", 5)
	for i in 90:
		_world.step()
	for villager: Villager in _world.entities_of("villager"):
		if villager.activity in ["eat", "forage", "talk"] or villager.is_walking():
			continue
		if not Jobs.is_indoors(villager.job):
			assert_ne(villager.activity, "work", villager.name)
			assert_eq(villager.place, villager.house, villager.name)
	for i in 6 * 60:
		_world.step()
	assert_false(_world.weather.is_storming())


func test_clients_the_brain_and_a_save_have_it() -> void:
	_let_pass(3)
	_put("rain", 5)
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	assert_eq(snapshot["weather"]["kind"], "rain")
	assert_eq(typeof(snapshot["weather"]["temperature"]), TYPE_INT)
	assert_string_starts_with(_world.weather.text(_world), "rain, ")
	var copy := Weather.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_world.weather.save_state(), "", true, true)))
	assert_eq(copy.save_state(), _world.weather.save_state())
	var old := Weather.new(_config)
	old.load_state({})
	old.step(_world)
	assert_eq(old.kind(), "clear", "a world from before starts with calm days")


func test_storms_droughts_and_all_of_it_can_be_turned_off() -> void:
	_config["weather"]["storms"] = false
	_config["weather"]["droughts"] = false
	_make_world()
	var minutes := _let_pass(120)
	assert_does_not_have(minutes, "storm")
	assert_does_not_have(minutes, "drought")
	_config["weather"]["on"] = false
	_make_world()
	assert_eq(_let_pass(3), {"clear": 3 * DAY})
	var snapshot := Messages.snapshot(_world, Speed.new(_config["seconds_per_tick"]))
	assert_does_not_have(snapshot, "weather")
