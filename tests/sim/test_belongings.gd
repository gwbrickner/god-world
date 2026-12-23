extends GutTest
## What people own, and pass on (#348).

const Belongings := preload("res://belongings.gd")
const Construction := preload("res://construction.gd")
const Content := preload("res://content.gd")
const Households := preload("res://households.gd")
const Meals := preload("res://meals.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const EVENING_TICK := 14 * 60  # 20:00

var _config: Dictionary
var _world: World
var _store: Place
var _hanne: Villager
var _oskar: Villager
var _lise: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_config["belongings"]["keepsake_chance"] = 1.0
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_store = _world.entities["food_store"]
	_hanne = _world.entities["hanne"]
	_oskar = _world.entities["oskar"]
	_lise = _world.entities["lise"]


func _give(item: String, count: int) -> void:
	for counts: Dictionary in [_store.stock, _world.stores.made]:
		counts[item] = counts.get(item, 0) + count


func _tool(villager: Villager, uses: float) -> void:
	_give("tool", 1)
	_world.stores.bring(villager, _store, "tool", 1, _world)
	_world.stores.start_using(villager, "tool")
	villager.tool_uses = uses
	_world.belongings.got_tool(villager)


## Every item that was made is somewhere, or was used up.
func _check_the_books() -> void:
	for item: String in _world.stores.made:
		var found := 0
		for holder: RefCounted in _world.entities.values():
			if holder is Place:
				found += holder.stock.get(item, 0)
			elif holder is Villager:
				found += holder.carrying.get(item, 0)
				found += int(item == "tool" and holder.tool_uses > 0.0)
		assert_eq(_world.stores.made[item], found + _world.stores.used.get(item, 0), item)


func _evening() -> void:
	_world._tick = EVENING_TICK
	_world.belongings.step(_world)


func test_homes_get_food_while_there_is_plenty_and_give_it_back() -> void:
	_give("food", 1000)
	_evening()
	var homes := {}
	for house: Dictionary in Households.describe(_world):
		homes[house["place"]] = house["food"]
	assert_eq(homes, {"fenn_house": 6, "holt_house": 6, "reed_house": 4})
	_evening()
	assert_eq(_world.entities["fenn_house"].stock["food"], 6, "no more than that")
	_world.stores.use(_store, "food", _store.stock["food"] - 10)
	_evening()
	assert_eq(_world.entities["fenn_house"].stock, {})
	_check_the_books()


func test_what_is_left_in_an_empty_house_goes_back_to_the_village() -> void:
	var house: Place = _world.entities["fenn_house"]
	_give("food", 1000)
	_world.belongings._share_out(_world)
	var there: int = house.stock["food"]
	assert_gt(there, 0)
	var before: int = _store.stock["food"]
	for villager: Villager in _world.entities_of("villager"):
		if villager.house == house.id:
			villager.house = "holt_house"
	_world.belongings._share_out(_world)
	assert_eq(house.stock.get("food", 0), 0)
	assert_gte(_store.stock["food"] + _world.entities["holt_house"].stock["food"], before + there)


func test_an_heir_keeps_at_most_five_treasures() -> void:
	_oskar.treasures = ["a", "b", "c", "d"]
	_hanne.treasures = ["e", "f", "g"]
	_world.deaths.die(_hanne, "old_age", _world)
	var all: Array = _oskar.treasures + _lise.treasures
	assert_has(all, "g")
	for heir: Villager in [_oskar, _lise]:
		assert_lt(heir.treasures.size(), 6)
	assert_eq(_oskar.treasures, ["c", "d", "e", "f", "g"], "the oldest go first")
	var card := Messages.villager_detail(_world, "re", "oskar", {})
	assert_eq(card["villager"]["treasures"].size(), 5)


func test_they_eat_at_home_when_they_are_there() -> void:
	_give("food", 1000)
	_evening()
	var house: Place = _world.entities["fenn_house"]
	_oskar.place = "fenn_house"
	assert_true(Meals.set_off_to_eat(_oskar, 60.0, _world))
	assert_lt(house.stock["food"], 6)
	assert_gt(_oskar.carrying["food"], 0)
	_check_the_books()


func test_the_poor_eat_from_the_village_and_homes_do_not_hide_a_famine() -> void:
	_give("food", 1000)
	assert_true(Meals.can_eat(_oskar, _world), "nothing at home, but the store is open")
	_evening()
	_world.stores.use(_store, "food", _store.stock["food"])
	assert_true(Meals.is_famine(_world))
	assert_true(Meals.can_eat(_oskar, _world), "there's still something at home")


func test_a_tool_goes_to_the_family() -> void:
	_tool(_oskar, 30.0)
	_world.deaths.die(_oskar, "hunger", _world)
	assert_eq(_lise.tool_uses, 30.0, "his partner")
	assert_eq(_world.belongings.texts(_lise), ["a tool that was Oskar's"])
	assert_has(_world.chronicle.lines_since(-1, 9), "Lise has the tool from Oskar now")
	_check_the_books()


func test_an_heir_keeps_the_better_tool() -> void:
	_tool(_oskar, 10.0)
	_tool(_lise, 25.0)
	_world.deaths.die(_oskar, "hunger", _world)
	assert_eq(_lise.tool_uses, 25.0)
	assert_eq(_world.belongings.things.size(), 1)
	_check_the_books()


func test_who_inherits() -> void:
	assert_eq(Belongings.heir_of(_oskar, _world), _lise)
	assert_eq(Belongings.heir_of(_hanne, _world), _oskar, "her son")
	assert_eq(Belongings.heir_of(_world.entities["jory"], _world), _world.entities["ana"])


func test_keepsakes_are_made_and_passed_on() -> void:
	_world.belongings.may_make_keepsake(_hanne, "the wedding", _world)
	var what: String = _world.belongings.things[0]["what"]
	assert_has(_config["belongings"]["keepsakes"], what)
	_hanne.treasures = ["a blue bead"]
	_world.deaths.die(_hanne, "old_age", _world)
	# Her cloak is his too now, see test_cloaks.gd.
	var has := ["%s that was Hanne's" % what, "a cloak that was Hanne's, an heirloom"]
	assert_eq(_world.belongings.texts(_oskar), has)
	assert_eq(_oskar.treasures, ["a blue bead"])
	assert_eq(Messages.villager_detail(_world, "m", "oskar")["villager"]["belongings"], has)


func test_after_three_of_a_family_it_is_an_heirloom_that_gets_mended() -> void:
	_tool(_hanne, 20.0)
	_world.deaths.die(_hanne, "old_age", _world)
	assert_false(_world.belongings.things[0]["is_heirloom"])
	_world.deaths.die(_oskar, "hunger", _world)
	var tool: Dictionary = _world.belongings.things[0]
	assert_true(tool["is_heirloom"])
	assert_eq(_world.chronicle.history[-1]["kind"], "heirloom")
	var texts: Array = _world.belongings.texts(_lise)
	assert_eq(texts[0], "a tool that was Hanne's and Oskar's, an heirloom")
	assert_eq(texts[1], "a cloak that was Hanne's and Oskar's, an heirloom")
	_world.tools.wear(_lise, 99.0, _world)
	assert_true(tool["is_broken"])
	assert_eq(_lise.tool_uses, 0.0)
	_world._tick = 18 * 60  # midnight
	_world.belongings.step(_world)
	assert_true(tool["is_broken"], "no workshop yet")
	var shop: Place = Construction.begin("workshop", Vector2(-14, -22), _world)
	shop.finish(Construction.kind("workshop")["place"])
	_give("wood", 5)
	_give("ore", 5)
	_world.belongings.step(_world)
	assert_false(tool["is_broken"])
	assert_gt(_lise.tool_uses, 30.0)
	assert_eq([_world.stores.used["wood"], _world.stores.used["ore"]], [1, 1])
	_check_the_books()


func test_a_plain_tool_is_gone_when_it_is_worn_out() -> void:
	_tool(_oskar, 5.0)
	_world.tools.wear(_oskar, 9.0, _world)
	assert_eq(_world.belongings.things, [])
	_check_the_books()


func test_it_is_saved_and_in_an_older_world_people_own_what_they_hold() -> void:
	_tool(_oskar, 5.0)
	_world.belongings.may_make_keepsake(_hanne, "the wedding", _world)
	var copy := Belongings.new(_config)
	copy.load_rows(JSON.parse_string(JSON.stringify(_world.belongings.save_rows())), _world)
	assert_eq(copy.things, _world.belongings.things)
	copy.load_rows([], _world)
	assert_eq(copy.texts(_oskar), ["a tool"])
	_config["belongings"]["on"] = false
	_make_world()
	_give("food", 1000)
	_evening()
	assert_eq(_world.entities["fenn_house"].stock, {})
