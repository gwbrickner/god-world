extends GutTest
## Families rebuild their homes one by one (#535).

const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Households := preload("res://households.gd")
const Looks := preload("res://looks.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Rebuilding := preload("res://rebuilding.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const NEW := "renaissance"

var _world: World
var _store: Place
var _house: Place


## A village in the new era in which only the Holts could and would, with all that it takes.
func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	for hazard: String in ["weather", "rats", "geese", "sickness", "accidents"]:
		config[hazard]["on"] = false
	config["self_build"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_world.eras.current = NEW
	_store = _world.entities["food_store"]
	_house = _world.entities["holt_house"]
	for villager: Villager in _world.entities_of("villager"):
		villager.traits.merge({"driven": 0.1, "curious": 0.1}, true)
	var tom: Villager = _world.entities["tom"]
	tom.traits.merge({"driven": 0.9, "curious": 0.9}, true)
	for i in 5:
		_world.belongings.add_keepsake(tom, "their own home", _world)
	_give({"food": 900, "stone": 60, "clay": 60, "wood": 60})


func _give(goods: Dictionary) -> void:
	for item: String in goods:
		for counts: Dictionary in [_store.stock, _world.stores.made]:
			counts[item] = counts.get(item, 0) + goods[item]


func _morning() -> void:
	_world.step()
	while _world.calendar.minute_of_day(_world.tick) != _world.calendar.MORNING_MINUTE:
		_world.step()


func _rebuilding() -> Array:
	return _world.entities_of("place").filter(
		func(place: Place) -> bool: return not place.rebuild.is_empty()
	)


func test_nothing_changes_by_itself_and_one_family_begins() -> void:
	assert_gte(_world.wealth.of(_house, _world), 10.0)
	_morning()
	assert_eq(_rebuilding(), [_house])
	assert_eq(_house.era, "medieval", "not before it's done")
	assert_true(_house.is_built(), "they live in it meanwhile")
	for i in 3:
		_morning()
		assert_lte(_rebuilding().size(), 1, "one family at a time")
	assert_eq(_world.entities["fenn_house"].era, "medieval", "nobody there wants to")


func test_who_does_not_begin() -> void:
	var tom: Villager = _world.entities["tom"]
	for why: String in ["old era", "poor", "content", "old", "no clay", "a site needs it"]:
		before_each()
		tom = _world.entities["tom"]
		match why:
			"old era":
				_world.eras.current = "medieval"
			"poor":
				_world.belongings.things.clear()
			"content":
				tom.traits.merge({"driven": 0.3, "curious": 0.3}, true)
			"old":
				tom.age = 64.0
			"no clay":
				_store.stock["clay"] = 10
			"a site needs it":
				_store.stock["stone"] = 25
				Construction.begin("house", Construction.find_site("house", null, _world), _world)
		if why == "old era":
			_morning()
		else:
			_world.rebuilding._begin_one(_world)
		assert_eq(_rebuilding(), [], why)


func test_they_never_take_the_last_wood_before_winter() -> void:
	_world.cold.is_on = true
	_world._tick = 29 * DAY
	assert_gt(_world.cold.firewood_wanted(_world), 0.0)
	var there: int = _world.stores.totals(_world)["wood"]
	assert_lt(Construction.spare("wood", _world), there - Construction.KEPT["wood"])
	assert_eq(Construction.spare("clay", _world), _world.stores.totals(_world)["clay"])


func test_builders_do_it_and_then_it_has_the_new_look() -> void:
	_morning()
	var stone: int = _world.stores.totals(_world)["stone"]
	var was_shown := false
	for i in 12 * DAY:
		_world.step()
		for villager: Villager in Construction.builders_of(_house, _world):
			assert_false(Looks.is_inside(villager, _world), "one sees them work")
		if not _house.rebuild.is_empty() and _house.rebuild["minutes"] > 0.0:
			var speed := preload("res://speed.gd").new({"idle": 15, "normal": 5, "fast": 0.8})
			if not was_shown:
				var houses: Array = Messages.snapshot(_world, speed)["houses"].filter(
					func(one: Dictionary) -> bool: return one["place"] == "holt_house"
				)
				assert_eq(houses[0]["rebuilding"]["building"], "house")
				assert_between(houses[0]["rebuilding"]["progress"], 0.0, 1.0)
			was_shown = true
		if _house.era == NEW:
			break
	assert_true(was_shown)
	assert_eq([_house.era, _house.building, _house.rebuild], [NEW, "house", {}])
	assert_eq(_world.stores.used.get("clay", 0), 30)
	assert_lte(_world.stores.totals(_world)["stone"], stone + 60, "from the stores")
	assert_eq(_world.chronicle.history[-1]["kind"], "rebuilt")
	assert_eq(
		_world.chronicle.history[-1]["text"], "The Holts finished their home, with tiles and glass"
	)
	var shown: Array = Messages.world_static(_world)["places"].filter(
		func(one: Dictionary) -> bool: return one["id"] == "holt_house"
	)
	var place: Dictionary = shown[0]
	assert_eq([place["era"], place["building"], place["w"]], [NEW, "house", 6.0])
	assert_eq(_world.entities["fenn_house"].era, "medieval", "everybody else's stays as it is")


func test_an_empty_home_is_not_finished_and_a_save_keeps_it() -> void:
	_morning()
	_house.rebuild["delivered"] = {"clay": _world.stores.use(_store, "clay", 5)}
	var state: Dictionary = JSON.parse_string(JSON.stringify(_house.save_state()))
	var copy := Place.new()
	copy.id = _house.id
	copy.load_state(state)
	assert_eq(copy.rebuild, _house.rebuild)
	state.erase("rebuild")
	copy.load_state(state)
	assert_eq(copy.rebuild, {}, "an older save")
	var clay: int = _world.stores.totals(_world)["clay"]
	for villager: Villager in Households.residents(_house, _world):
		villager.house = "fenn_house"
	_world._tick += DAY
	_world.rebuilding.step(_world)
	assert_eq(_house.rebuild, {})
	assert_eq(_world.stores.totals(_world)["clay"], clay + 5, "it's back in the stores")


func test_the_young_want_it_more_than_the_old() -> void:
	var tom: Villager = _world.entities["tom"]
	var wishes := []
	for age: float in [22.0, 45.0, 70.0]:
		tom.age = age
		wishes.append(snappedf(Rebuilding.wish_of(_house, _world), 0.01))
	assert_eq(wishes[0], 0.9)
	assert_between(wishes[1], 0.3, 0.8)
	assert_eq(wishes[2], 0.1, "then it's the others who count")


func test_only_the_rich_build_a_grand_house_and_only_after_tiles() -> void:
	assert_eq(
		Construction.problem_with("grand_house", null, _world), "nobody knows how to build that"
	)
	assert_does_not_have(Construction.known(_world), "grand_house")
	_give({"wood": 60, "stone": 60, "clay": 60})
	var middle: float = _world.wealth.middle(_world.wealth.all(_world))
	assert_eq(_world.rebuilding._next_for(_house, middle, _world), "house", "tiles first")
	_house.era = NEW
	_house.building = "house"
	assert_eq(_world.rebuilding._next_for(_house, middle, _world), "grand_house")
	assert_eq(_world.rebuilding._next_for(_house, 100.0, _world), "", "no richer than the others")
	var tom: Villager = _world.entities["tom"]
	var hanne: Villager = _world.entities["hanne"]
	var before: float = _world.relationships.score(tom, hanne)
	_world.rebuilding._begin(_house, "grand_house", _world)
	_house.rebuild["minutes"] = 1.0
	_world.rebuilding.finish(_house, _world)
	assert_eq([_house.building, _house.d], ["grand_house", 6.0])
	assert_lt(_world.relationships.score(tom, hanne), before, "she envies him")
	assert_string_contains(_world.chronicle.history[-1]["text"], "a grand house")
	assert_eq(_world.rebuilding._next_for(_house, middle, _world), "", "nothing comes after that")


## Everybody leaves the Reed house, and nobody comes back.
func test_an_empty_house_falls_apart_slowly() -> void:
	var house: Place = _world.entities["reed_house"]
	var reeds := Households.residents(house, _world)
	for villager: Villager in reeds:
		villager.house = "fenn_house"
	var days := func(count: int) -> void:
		for i in count:
			_world._tick += DAY - _world.calendar.minute_of_day(_world.tick)
			_world.ruins.step(_world)
	days.call(60)
	assert_eq(house.empty_days, 60)
	assert_almost_eq(_decay("reed_house"), 0.5, 0.01)
	reeds[0].house = house.id
	days.call(2)
	assert_eq(house.empty_days, 40, "whoever moves in puts it in order")
	reeds[0].house = "fenn_house"
	days.call(80)
	assert_eq(_decay("reed_house"), 1.0)
	assert_does_not_have(house.provides, "sleep")
	assert_does_not_have(Households.houses(_world), house, "nobody can live there")
	assert_eq(
		_world.chronicle.history[-1]["text"], "The Reed house stood empty for years and fell in"
	)
	days.call(3)
	assert_eq(_world.chronicle.history[-1]["kind"], "ruin")
	assert_eq(house.empty_days, 120, "once is enough")
	var copy := Place.new()
	copy.id = house.id
	copy.load_state(JSON.parse_string(JSON.stringify(house.save_state())))
	assert_eq([copy.empty_days, copy.provides], [120, house.provides])


func _decay(id: String) -> float:
	for one: Dictionary in Households.describe(_world):
		if one["place"] == id:
			return one.get("decay", 0.0)
	return -1.0
