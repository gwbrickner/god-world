extends GutTest
## Lamp oil, and hearths that are lit (#341).

const Content := preload("res://content.gd")
const Households := preload("res://households.gd")
const Light := preload("res://light.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _config: Dictionary
var _world: World


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")


func _give(item: String, count: int) -> void:
	_world.stores._change(_world.entities["food_store"].stock, item, count)


func _oil() -> int:
	return _world.stores.totals(_world).get(Light.OIL, 0)


func _until(hour: int, minute: int) -> void:
	while _world.calendar.minute_of_day(_world.tick) != hour * 60 + minute:
		_world.step()


func _in_house(id: String) -> Dictionary:
	for house: Dictionary in Households.describe(_world):
		if house["place"] == id:
			return house
	return {}


func _asleep() -> int:
	var count := 0
	for villager: Villager in _world.entities_of("villager"):
		count += int(villager.activity == "sleep")
	return count


func test_houses_with_oil_sit_up_and_the_others_go_to_bed() -> void:
	var homes := Light.homes(_world).size()
	assert_gt(homes, 1)
	_give(Light.OIL, 1)
	_until(21, 45)
	assert_eq(_oil(), 0)
	var lit: Array = Households.describe(_world).filter(
		func(house: Dictionary) -> bool: return house["lamp"]
	)
	assert_eq(lit.size(), 1)
	_until(22, 15)
	for villager: Villager in _world.entities_of("villager"):
		if villager.is_walking() or _world.ageing.stays_home(villager):
			continue
		if villager.house == lit[0]["place"]:
			assert_ne(villager.activity, "sleep", villager.name)
			assert_eq(villager.place, villager.house)
		else:
			assert_eq(villager.activity, "sleep", villager.name)
	_until(22, 45)
	assert_false(_in_house(lit[0]["place"])["lamp"])
	assert_eq(_asleep(), _world.entities_of("villager").size())


func test_neither_costs_them_sleep() -> void:
	for oil: int in [0, 100]:
		_make_world()
		_give(Light.OIL, oil)
		for i in 5 * DAY:
			_world.step()
		for villager: Villager in _world.entities_of("villager"):
			assert_eq(villager.tiredness, 0.0, "%s with %d oil" % [villager.name, oil])


func test_a_hearth_burns_when_someone_is_home_and_it_is_mealtime_or_cold() -> void:
	_config["cold"]["on"] = false  # with it on, it takes wood, see test_cold_and_wet.gd
	_make_world()
	var house: Place = _world.entities["fenn_house"]
	var lise: Villager = _world.entities["lise"]
	for villager: Villager in _world.entities_of("villager"):
		villager.place = "well"
	_world._tick = 0
	_until(6, 30)
	for villager: Villager in _world.entities_of("villager"):
		villager.place = "well"
	assert_false(_world.light.is_hearth_lit(house, _world), "nobody is home")
	lise.place = "fenn_house"
	assert_true(_world.light.is_hearth_lit(house, _world))
	_world._tick += 4 * 60
	assert_false(_world.light.is_hearth_lit(house, _world), "half past ten")
	_world._tick += 30 * DAY
	assert_true(_world.light.is_hearth_lit(house, _world), "in winter")


func test_oil_waits_for_tools_and_for_food() -> void:
	var jobs: RefCounted = _world.routine.work._jobs
	var half := {"tool": 0, Light.OIL: 0}
	assert_lt(jobs._share("tool", half, _world), jobs._share(Light.OIL, half, _world))
	half = {"tool": 3, Light.OIL: 0}
	assert_gt(jobs._share("tool", half, _world), jobs._share(Light.OIL, half, _world))


func test_turned_off_nobody_uses_any() -> void:
	_config["light"]["on"] = false
	_make_world()
	_give(Light.OIL, 9)
	for i in DAY:
		_world.step()
	assert_eq(_oil(), 9)
