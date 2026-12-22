extends GutTest
## Rain, a clear sky and the end of a storm from the god (#328).

const Content := preload("res://content.gd")
const NewWorld := preload("res://new_world.gd")
const Villager := preload("res://villager.gd")
const Weather := preload("res://weather.gd")
const World := preload("res://world.gd")

const HOUR := 60
const DAY := 1440

var _world: World
var _weather: Weather


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_weather = _world.weather
	_put([["clear", 100 * HOUR]])


func _put(spells: Array) -> void:
	var made := []
	var until: int = _world.tick
	for spell: Array in spells:
		until += spell[1]
		made.append({"kind": spell[0], "until": until, "cause": "nature"})
	_weather._spells.assign(made)


func _use(power: String) -> Dictionary:
	return _world.powers.use({"power": power}, _world)


## What it's like from now on, as [kind, hours].
func _coming() -> Array:
	var found := []
	var from: int = _world.tick
	for spell: Dictionary in _weather._spells:
		found.append([spell["kind"], (spell["until"] - from) / float(HOUR)])
		from = spell["until"]
	return found


func test_rain_comes_after_an_hour_and_then_nature_goes_on() -> void:
	assert_true(_use("bring_rain")["done"])
	assert_eq(_coming().slice(0, 3), [["clear", 1.0], ["rain", 8.0], ["clear", 91.0]])
	assert_eq(_weather._spells[1]["cause"], "god")
	for i in 2 * HOUR:
		_world.step()
	assert_true(_weather.is_raining())


func test_rain_on_rain_adds_up() -> void:
	_use("bring_rain")
	_use("bring_rain")
	assert_eq(_coming().slice(0, 2), [["clear", 1.0], ["rain", 16.0]])
	_world._tick += 2 * HOUR
	_weather._spells.pop_front()
	_use("bring_rain")
	var hours := 0.0
	for spell: Array in _coming():
		hours += spell[1] if spell[0] == "rain" else 0.0
	assert_eq(hours, 23.0, "what was left, and eight more")


func test_it_snows_in_winter() -> void:
	while _world.calendar.season(_world.tick) != Weather.WINTER:
		_world._tick += DAY
	_put([["clear", 100 * HOUR]])
	_use("bring_rain")
	assert_eq(_coming()[1], ["snow", 8.0])


func test_a_clear_sky_replaces_what_would_have_come() -> void:
	_put([["rain", 5 * HOUR], ["cloudy", 10 * HOUR], ["storm", 20 * HOUR]])
	assert_true(_use("clear_sky")["done"])
	assert_eq(_coming().slice(0, 3), [["rain", 1.0], ["clear", 24.0], ["storm", 10.0]])
	_put([["clear", 50 * HOUR]])
	var result := _use("clear_sky")
	assert_eq(
		[result["done"], result["text"]],
		[false, "The sky stays clear for longer than that already."]
	)


func test_calming_a_storm_that_is_here_or_near() -> void:
	_put([["storm", 9 * HOUR], ["clear", 90 * HOUR]])
	assert_true(_use("calm_storm")["done"])
	assert_eq(_coming().slice(0, 3), [["storm", 1.0], ["cloudy", 8.0], ["clear", 90.0]])
	_put([["clear", 9 * HOUR], ["storm", 9 * HOUR], ["clear", 90 * HOUR]])
	assert_true(_use("calm_storm")["done"])
	assert_eq(_coming()[1], ["cloudy", 9.0])
	_put([["clear", 50 * HOUR], ["storm", 9 * HOUR]])
	assert_false(_use("calm_storm")["done"], "that's too far off")


func test_who_asked_or_trusts_him_knows_it_was_the_god() -> void:
	var told := []
	_world.happened.connect(
		func(_w: World, one: Dictionary, _m: String, heard: Dictionary) -> void:
			if one["kind"] == "god_weather":
				told.append([one["text"], one["cause"], heard])
	)
	for villager: Villager in _world.entities_of("villager"):
		villager.set_trust(0.3)
	var tom: Villager = _world.entities["tom"]
	tom.set_trust(0.7)
	var ana: Villager = _world.entities["ana"]
	assert_true(_world.requests.post_idea(ana, "an end to the drought", "It's so dry.", _world))
	_use("bring_rain")
	assert_eq(told[0][0], "Rain came over the island, and some say it was the god")
	assert_eq(told[0][1], "god")
	var knows: Array = told[0][2].values()[0]
	assert_eq(knows.size(), 2)
	assert_true(tom in knows and ana in knows)
	assert_almost_eq(ana.trust, 0.32, 0.0001)
	assert_almost_eq((_world.entities["mira"] as Villager).trust, 0.3, 0.0001, "just luck")


func test_it_counts_as_help_but_not_in_a_drought() -> void:
	_use("bring_rain")
	assert_eq(_world.favor.help, 1.0)
	_weather._is_drought = true
	_use("bring_rain")
	assert_eq(_world.favor.help, 1.0)


func test_a_world_without_weather_says_so() -> void:
	_weather.is_on = false
	assert_false(_use("bring_rain")["done"])


func test_rain_again_and_again_is_thanked_once_a_day() -> void:
	var tom: Villager = _world.entities["tom"]
	tom.trust = 0.7
	for i in 10:
		_world.powers.use({"power": "bring_rain"}, _world)
	assert_almost_eq(tom.trust, 0.72, 0.001)
