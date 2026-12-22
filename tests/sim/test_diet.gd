extends GutTest
## Where food comes from and what people ate (#317).

const Content := preload("res://content.gd")
const Diet := preload("res://diet.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _tom: Villager
var _store: Place


func before_each() -> void:
	_world = NewWorld.create(Content.load_object("config", "world"))
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_store = _world.entities["food_store"]


func test_baskets_come_from_the_source_there_is_most_of() -> void:
	var sources := {"fish": 5, "berries": 3}
	assert_eq(Diet.take(sources, 8, 4), {"fish": 3, "berries": 1})
	assert_eq(sources, {"fish": 2, "berries": 2})
	assert_eq(Diet.take(sources, 4, 4), {"fish": 2, "berries": 2})
	assert_eq(sources, {})
	sources = {"fish": 2}
	assert_eq(Diet.take(sources, 10, 7), {"fish": 1}, "8 of the 10 weren't known")


func test_sources_go_along_from_hand_to_store_to_hand() -> void:
	_store.stock.erase("food")
	_world.stores.made.clear()
	_tom.place = "food_store"
	_world.stores.make(_tom, "food", 3, "nuts")
	assert_eq(_tom.food_from, {"nuts": 3})
	_world.stores.put(_tom, "food", 2, _world)
	assert_eq([_tom.food_from, _store.food_from], [{"nuts": 1}, {"nuts": 2}])
	var mira: Villager = _world.entities["mira"]
	assert_eq(_world.stores.bring(mira, _store, "food", 1, _world), 1)
	assert_eq([mira.food_from, _store.food_from], [{"nuts": 1}, {"nuts": 1}])
	_world.stores.use(mira, "food", 1)
	assert_eq(mira.food_from, {})


func test_every_wild_food_spot_and_the_fields_have_a_source() -> void:
	for place: Place in _world.entities_of("place"):
		if place.resource.get("item") == "food":
			assert_false(place.resource.get("food_source", "").is_empty(), place.id)


func test_a_diet_is_the_last_ten_days() -> void:
	for day in 12:
		_world._tick = day * DAY + 800
		for i in 3:
			_world.diet.ate(_tom, "fish" if day < 11 else "nuts", _world)
	assert_eq(_world.diet.eaten(_tom, _world), {"fish": 27, "nuts": 3})
	assert_eq(_tom.diet.size(), 10, "older days are forgotten")
	assert_eq(_world.diet.kind_of(_tom, _world), Diet.POOR)


func test_poor_varied_in_between_and_unknown() -> void:
	var cases := [
		[{"fish": 9}, ""],
		[{"fish": 10}, Diet.POOR],
		[{"fish": 7, "nuts": 3}, Diet.POOR],
		[{"fish": 6, "nuts": 4}, ""],
		[{"fish": 6, "nuts": 2, "berries": 2}, Diet.VARIED],
		[{"fish": 13, "nuts": 6, "berries": 1}, ""],
	]
	for one: Array in cases:
		_tom.diet = one[0].keys().map(func(s: String) -> Array: return [0, s, one[0][s]])
		assert_eq(_world.diet.kind_of(_tom, _world), one[1], str(one[0]))


func test_after_some_days_people_eat_from_several_sources() -> void:
	for i in 12 * DAY:
		_world.step()
	var known := {}
	for villager: Villager in _world.entities_of("villager"):
		known.merge(_world.diet.eaten(villager, _world))
	assert_gt(known.size(), 1)
