extends GutTest
## Debts, and rich and poor households (#349).

const Content := preload("res://content.gd")
const Debts := preload("res://debts.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Place := preload("res://place.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440
const EIGHT := 120

var _config: Dictionary
var _world: World
var _store: Place
var _tom: Villager
var _ana: Villager
var _hanne: Villager


func before_each() -> void:
	_config = Content.load_object("config", "world").duplicate(true)
	_make_world()


func _make_world() -> void:
	_world = NewWorld.create(_config)
	assert_eq(NewWorld.populate(_world), "")
	_store = _world.entities["food_store"]
	_tom = _world.entities["tom"]
	_ana = _world.entities["ana"]
	_hanne = _world.entities["hanne"]
	for villager: Villager in _world.entities_of("villager"):
		villager.set_need("hunger", 90)
	for id: String in ["tom", "ana", "oskar", "lise", "mira", "jory"]:
		_world.entities[id].trade = "woodcutter"
	_ana.trade = "gatherer"


func _give(item: String, count: int) -> void:
	for counts: Dictionary in [_store.stock, _world.stores.made]:
		counts[item] = counts.get(item, 0) + count


func _tool(villager: Villager, uses: float) -> void:
	_give("tool", 1)
	_world.stores.bring(villager, _store, "tool", 1, _world)
	_world.stores.start_using(villager, "tool")
	villager.tool_uses = uses
	_world.belongings.got_tool(villager)


func _workers() -> Array:
	return _world.entities_of("villager").filter(_world.routine.work.is_worker)


## The morning of so many days later.
func _morning(days: int) -> void:
	_world._tick = days * DAY + EIGHT
	_world.debts.start_day(_workers(), _world)


func _like(a: String, b: String, score: float) -> void:
	_world.relationships.load_rows([[a, b, score]])


func test_someone_without_a_tool_gets_one_from_who_does_not_work_with_it() -> void:
	_tool(_hanne, 22.0)
	_like("hanne", "tom", 0.4)
	_morning(0)
	assert_eq([_tom.tool_uses, _hanne.tool_uses], [22.0, 0.0])
	assert_eq(_world.debts.loans.size(), 1)
	assert_eq(_world.belongings.texts(_tom), ["a tool that was Hanne's"])
	assert_eq(_world.debts.texts(_tom, _world), ["owes Hanne 3 days of work for a tool"])
	assert_has(_world.chronicle.lines_since(-1, 9), "Tom borrowed a tool from Hanne")


func test_one_tool_is_lent_once_even_when_two_workers_need_one() -> void:
	_tool(_hanne, 22.0)
	var jory: Villager = _world.entities["jory"]
	_world.relationships.load_rows([["hanne", "tom", 0.4], ["hanne", "jory", 0.9]])
	_morning(0)
	assert_eq(_world.debts.loans.size(), 1, "the lender has nothing left for the second one")
	assert_eq([jory.tool_uses, _tom.tool_uses, _hanne.tool_uses], [22.0, 0.0, 0.0])


func test_nobody_lends_to_people_they_do_not_like_or_when_the_stores_have_one() -> void:
	_tool(_hanne, 22.0)
	_like("hanne", "tom", -0.3)
	for id: String in ["ana", "jory", "mira"]:
		_world.entities[id].trade = "healer"
	for id: String in ["oskar", "lise"]:
		_world.entities[id].trade = "scholar"
	_morning(0)
	assert_eq(_world.debts.loans, [])
	_like("hanne", "tom", 0.5)
	_give("tool", 1)
	_morning(1)
	assert_eq(_world.debts.loans, [])


func test_the_debtor_does_the_lenders_work_while_they_have_the_day_off() -> void:
	_world.debts._add(_tom, _ana, "tool", 3, _world)
	_morning(0)
	assert_eq(_world.debts.loans[0]["days"], 3, "not on the same day")
	_morning(1)
	assert_eq(_tom.job, "gatherer")
	assert_true(_world.debts.has_day_off(_ana, _world))
	assert_false(_world.routine.work.has_work(_ana, _world))
	assert_eq(_world.debts.loans[0]["days"], 2)
	_morning(2)
	_morning(3)
	assert_eq(_world.debts.loans, [])
	assert_gt(_world.relationships.score(_tom, _ana), 0.0)
	assert_false(_world.debts.has_day_off(_tom, _world))


func test_never_more_than_a_few_days_a_season_and_not_when_hungry() -> void:
	_world.debts._add(_tom, _ana, "tool", 9, _world)
	for day in range(1, 9):
		_morning(day)
	assert_eq(_world.debts.loans[0]["days"], 6, "three this season")
	_morning(11)
	assert_eq(_world.debts.loans[0]["days"], 5)
	_tom.set_need("hunger", 20)
	_morning(12)
	assert_eq(_world.debts.loans[0]["days"], 5)


func test_a_home_borrows_food_and_gives_it_back() -> void:
	_store.stock["food"] = 20
	var reed: Place = _world.entities["reed_house"]
	var holt: Place = _world.entities["holt_house"]
	holt.stock["food"] = 8
	_like("ana", "tom", 0.5)
	_world.debts._lend_food(_world)
	assert_eq([reed.stock.get("food"), holt.stock["food"]], [2, 6])
	assert_eq(_world.debts.loans.size(), 1)
	reed.stock["food"] = 7
	_world.debts._lend_food(_world)
	assert_eq([reed.stock["food"], holt.stock["food"]], [5, 8])
	assert_eq(_world.debts.loans, [])


func test_debts_end_with_a_death_and_after_two_seasons() -> void:
	_like("ana", "tom", 0.5)
	_world.debts._add(_tom, _ana, "tool", 3, _world)
	_world._tick = 21 * DAY
	_world.debts._settle_old_ones(_world)
	assert_eq(_world.debts.loans, [])
	assert_has(_world.chronicle.lines_since(-1, 9), "Ana let Tom off the rest of a debt")
	_like("ana", "tom", -0.5)
	_world.debts._add(_tom, _ana, "tool", 3, _world)
	_world._tick = 50 * DAY
	_world.debts._settle_old_ones(_world)
	assert_gt(_world.feuds.people.get("ana tom", 0.0), 0.0)
	_world.debts._add(_tom, _ana, "tool", 3, _world)
	_world.deaths.die(_tom, "hunger", _world)
	_world.debts._settle_old_ones(_world)
	assert_eq(_world.debts.loans, [])


func test_wealth_is_what_a_household_owns() -> void:
	_tool(_tom, 10.0)
	_world.belongings.add_keepsake(_tom, "luck", _world)
	_world.entities["mira"].treasures = ["a rusty key"]
	var wealth: RefCounted = _world.wealth
	assert_eq(wealth.of(_world.entities["holt_house"], _world), 3.0 + 2.0 + 1.0)
	assert_eq(wealth.of(_world.entities["reed_house"], _world), 0.0)
	assert_eq(wealth.word_for(_tom, _world), "rich")
	assert_eq(wealth.word_for(_ana, _world), "poor")
	assert_eq(Messages.villager_detail(_world, "m", "ana")["villager"]["wealth"], "poor")


func test_in_winter_the_rich_give_something_away() -> void:
	for i in 5:
		_world.belongings.add_keepsake(_tom, "luck", _world)
	_world._tick = 34 * DAY + 18 * 60  # midnight before day 35
	_world.wealth.step(_world)
	assert_eq(_world.wealth.of(_world.entities["holt_house"], _world), 8.0)
	assert_string_contains(_world.chronicle.lines_since(-1, 99)[-1], "Tom gave ")


func test_several_children_share_the_keepsakes() -> void:
	var elsie: Villager = _world.entities["elsie"]
	var jory: Villager = _world.entities["jory"]
	elsie.parents = ["ana"]
	for i in 3:
		_world.belongings.add_keepsake(_ana, "luck", _world)
	_world.deaths.die(_ana, "old_age", _world)
	var of_jory: Array = _world.belongings.texts(jory)
	assert_eq(of_jory.size(), 3, "the oldest first: two keepsakes, and her cloak")
	assert_has(of_jory, "a cloak that was Ana's, an heirloom")
	assert_eq(_world.belongings.texts(elsie).size(), 1)


func test_debts_are_saved_and_can_be_turned_off() -> void:
	_world.debts._add(_tom, _ana, "tool", 3, _world)
	_morning(1)
	var copy := Debts.new(_config)
	copy.load_state(JSON.parse_string(JSON.stringify(_world.debts.save_state())))
	assert_eq(copy.save_state(), _world.debts.save_state())
	copy.load_state({})
	assert_eq(copy.loans, [])
	_config["debts"]["on"] = false
	_config["wealth"]["on"] = false
	_make_world()
	_tool(_hanne, 22.0)
	_like("hanne", "tom", 0.4)
	_morning(0)
	assert_eq(_world.debts.loans, [])
	assert_does_not_have(Messages.villager_detail(_world, "m", "ana")["villager"], "wealth")
