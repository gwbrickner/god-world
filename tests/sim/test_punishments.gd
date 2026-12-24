extends GutTest
## The punishment ladder (#330, decision 0058).

const Content := preload("res://content.gd")
const Construction := preload("res://construction.gd")
const Households := preload("res://households.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Punishments := preload("res://punishments.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _tom: Villager
var _told: Array = []


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	for villager: Villager in _world.entities_of("villager"):
		villager.position = Vector2(-50, 0)
		villager.set_trust(0.5)
		villager.set_fear(0.2)
	_tom.position = Vector2(50, 0)
	_told.clear()
	_world.happened.connect(
		func(_w: World, one: Dictionary, _m: String, heard: Dictionary) -> void:
			if one["kind"] == "punished":
				_told.append([one["text"], heard])
	)


func _use(power: String, who := "tom", more := {}) -> Dictionary:
	return _world.powers.use({"power": power, "target": who}.merged(more), _world)


func _refuse() -> void:
	_world.order_answered.emit(_world, _tom, {}, "refuse")


func test_trust_and_fear_when_it_is_fair_and_when_it_is_not() -> void:
	var ana: Villager = _world.entities["ana"]
	ana.position = _tom.position + Vector2(30, 0)
	_refuse()
	assert_true(_use("sign")["done"])
	assert_almost_eq(_tom.trust, 0.5 - 4 * 0.02, 0.001)
	assert_almost_eq(_tom.fear, 0.2 + 4 * 0.05, 0.001)
	assert_almost_eq(ana.trust, 0.5, 0.001, "he had it coming")
	assert_almost_eq(ana.fear, 0.2 + 4 * 0.02, 0.001)
	assert_eq((_world.entities["mira"] as Villager).fear, _world.entities["elsie"].fear)
	assert_eq(_told[0][0], "Lightning struck right next to Tom")
	_world._tick += 11 * DAY
	assert_true(_use("sign")["done"])
	assert_string_ends_with(_told[1][0], "nobody knows what for")
	assert_almost_eq(_tom.trust, 0.42 - 4 * 0.08, 0.001)
	assert_almost_eq(ana.trust, 0.5 - 4 * 0.04, 0.001)


func test_fear_wears_off_to_what_it_was() -> void:
	_use("sign")
	assert_almost_eq(_tom.fear, 0.4, 0.001)
	_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
	_world.punishments.step(_world)
	assert_almost_eq(_tom.fear, 0.39, 0.001)
	for i in 30:
		_world.punishments.step(_world)
	assert_almost_eq(_tom.fear, 0.2, 0.001)
	assert_eq(_tom.usual_fear, -1.0)


func test_a_warning_has_his_words() -> void:
	assert_false(_use("warn")["done"], "what should he hear?")
	var result := _use("warn", "tom", {"text": "Leave the geese\nalone."})
	assert_eq(result["text"], 'The god warned Tom: "Leave the geese alone."')
	assert_false(_use("warn", "tom", {"text": "a".repeat(121)})["done"])
	var long := _use("warn", "tom", {"text": "b".repeat(120)})
	assert_true(long["done"])
	assert_lte(long["text"].length(), _world.chronicle.MAX_LINE, "nothing is cut")


func test_turning_away_from_a_home() -> void:
	assert_true(_world.requests.post_idea(_tom, "a boat", "To fish.", _world))
	_world.requests.ask_for_help(_tom, _world.requests.FOOD, _world)
	_use("withhold")
	var left: Array = _world.requests.board.map(func(r: Dictionary) -> String: return r["kind"])
	assert_eq(left, ["help"], "a cry for help stays")
	assert_false(_world.requests.post_idea(_tom, "a bell", "To ring.", _world))
	assert_eq(_world.requests.offer(_tom, _world), {})
	var before := _tom.trust
	_world.powers.thank(_tom, "god_gift", _world)
	assert_eq(_tom.trust, before, "gifts aren't for them")
	_world._tick += 10 * DAY
	assert_true(_world.requests.post_idea(_tom, "a bell", "To ring.", _world))


func test_hardship_takes_the_first_thing_that_fits() -> void:
	_tom.job = "farmer"
	var site := Construction.begin("field", Vector2(20, 20), _world)
	site.finish(Construction.kind("field")["place"])
	site.crop.merge({"state": "ripe", "left": 40}, true)
	_tom.tool_uses = 10.0
	assert_string_starts_with(
		_use("hardship")["text"], "Hail beat down the field that Tom works at"
	)
	assert_eq(int(site.crop["left"]), 20)
	_tom.job = ""
	assert_string_starts_with(_use("hardship")["text"], "Tom's tool broke")
	assert_eq(_tom.tool_uses, 0.0)
	assert_string_contains(_use("hardship")["text"], "the roof of Tom's home")
	var house: Place = _world.entities[_tom.house]
	house.fire_until = _world.tick + DAY
	assert_false(_world.cold.has_fire(house, _world), "it's blown out")
	_world._tick += 3 * DAY
	house.fire_until = _world.tick + DAY
	assert_true(_world.cold.has_fire(house, _world))


func test_death_only_after_everything_else_and_it_is_in_the_history() -> void:
	assert_string_contains(_use("strike")["text"], "There hasn't been a warning for Tom yet")
	_use("warn", "tom", {"text": "Stop."})
	for power: String in ["withhold", "sign"]:
		_use(power)
	assert_string_contains(_use("strike")["text"], "hardship")
	_use("hardship")
	assert_string_contains(_use("strike")["text"], "a day after the sign")
	_world._tick += DAY
	var at_home: Villager = _world.entities["mira"]
	var trust := at_home.trust
	assert_true(_use("strike")["done"])
	assert_false("tom" in _world.entities)
	assert_eq(_world.deaths.find("tom")["cause"], "struck")
	assert_almost_eq(at_home.trust, trust - 5 * 0.08, 0.001, "it was unfair, and it was their Tom")
	var lines: Array = _world.chronicle.lines_since(-1, 99)
	assert_true(
		lines.any(func(l: String) -> bool: return "Tom Holt was struck by lightning at" in l)
	)


func _last_news() -> Dictionary:
	var count: int = _world.happenings.count
	return Messages.happenings(_world.happenings.since(count - 1), _world)["happenings"][0]


func test_a_sign_strikes_right_beside_them() -> void:
	_use("sign")
	var news := _last_news()
	assert_eq(news["look"], "lightning")
	var spot := Vector2(news["x"], news["z"])
	assert_almost_eq(spot.distance_to(_tom.position), 2.0, 0.01)
	var house: Place = _world.entities[_tom.house]
	_tom.position = house.position
	_use("sign")
	news = _last_news()
	spot = Vector2(news["x"], news["z"])
	assert_true(_world.can_stand_on(spot), "not in the house")
	assert_lt(spot.distance_to(house.position), 10.0)


func test_the_last_lightning_hits_them() -> void:
	_use("warn", "tom", {"text": "Stop."})
	for power: String in ["withhold", "hardship", "sign"]:
		_use(power)
	_world._tick += DAY
	assert_true(_use("strike")["done"])
	var news := _last_news()
	assert_eq([news["look"], news["x"], news["z"]], ["lightning", 50.0, 0.0], "where they stood")


func _seen() -> Array:
	var news := _last_news()
	return [news.get("look", ""), Vector2(news.get("x", INF), news.get("z", INF))]


func _home_of_tom() -> Dictionary:
	for home: Dictionary in Households.describe(_world):
		if home["place"] == _tom.house:
			return home
	return {}


func test_each_step_says_what_one_sees_and_where() -> void:
	_use("warn", "tom", {"text": "Stop."})
	assert_eq(_seen(), ["warning", _tom.position])
	_tom.job = "farmer"
	var field := Construction.begin("field", Vector2(20, 20), _world)
	field.finish(Construction.kind("field")["place"])
	field.crop.merge({"state": "ripe", "left": 40}, true)
	_tom.tool_uses = 10.0
	_use("hardship")
	assert_eq(_seen(), ["hail", field.position])
	_tom.job = ""
	_use("hardship")
	assert_eq(_seen(), ["broken_tool", _tom.position])
	assert_does_not_have(_home_of_tom(), "torn")
	_use("hardship")
	assert_eq(_seen(), ["torn_roof", _world.entities[_tom.house].position])
	assert_true(_home_of_tom()["torn"])
	_world._tick += 3 * DAY
	assert_does_not_have(_home_of_tom(), "torn", "mended")


func test_a_home_that_he_turned_away_from() -> void:
	assert_does_not_have(_home_of_tom(), "turned_away")
	_use("withhold")
	assert_does_not_have(_last_news(), "look", "nothing at that moment")
	assert_true(_home_of_tom()["turned_away"])
	_world._tick += 10 * DAY
	assert_does_not_have(_home_of_tom(), "turned_away")


func test_the_ladder_is_forgotten_after_a_year() -> void:
	_use("warn", "tom", {"text": "Stop."})
	var about: Dictionary = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_eq(about["punished"], {"step": 1, "until_tick": _world.tick + 40 * DAY})
	_use("sign")
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 1})
	for villager: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
		assert_eq(villager.get("punished", 0), 4 if villager["id"] == "tom" else 0, "for the menus")
	_world._tick += 40 * DAY
	about = Messages.villager_detail(_world, "x", "tom")["villager"]
	assert_does_not_have(about, "punished")


func test_nobody_punishes_children() -> void:
	for power: String in ["warn", "withhold", "hardship", "sign", "strike"]:
		var result := _use(power, "elsie", {"text": "Stop."} if power == "warn" else {})
		assert_string_contains(result["text"], "Nobody punishes children", power)
	assert_eq(_told, [])


func test_a_lot_of_fear_costs_ideas_and_good_talks() -> void:
	assert_eq(_world.punishments.idea_factor(_tom), 1.0)
	_tom.set_fear(0.7)
	assert_eq(_world.punishments.idea_factor(_tom), 0.5)
	assert_true(Punishments.is_afraid(_tom))


func test_it_is_saved() -> void:
	_refuse()
	_use("withhold")
	_use("sign")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_tom.save_state(), "", true, true))
	for field: String in ["punished_steps", "punished_until", "withheld_until", "refused_tick"]:
		assert_eq(str(saved[field]), str(JSON.parse_string(JSON.stringify(_tom.get(field)))), field)
	var copy := Villager.new()
	copy.load_state(saved)
	assert_eq(copy.save_state(), _tom.save_state())
