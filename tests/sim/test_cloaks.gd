extends GutTest
## Cloaks that are handed down (#533).

const Cloaks := preload("res://cloaks.gd")
const Content := preload("res://content.gd")
const Messages := preload("res://client_messages.gd")
const NewWorld := preload("res://new_world.gd")
const Speed := preload("res://speed.gd")
const Villager := preload("res://villager.gd")
const World := preload("res://world.gd")

const DAY := 1440

var _world: World
var _tom: Villager
var _mira: Villager
var _elsie: Villager


func before_each() -> void:
	var config := Content.load_object("config", "world").duplicate(true)
	config["weather"]["on"] = false
	_world = NewWorld.create(config)
	assert_eq(NewWorld.populate(_world), "")
	_tom = _world.entities["tom"]
	_mira = _world.entities["mira"]
	_elsie = _world.entities["elsie"]  # their daughter
	_elsie.age = 20.0


func _cloaks() -> Array:
	return Cloaks._all(_world)


func _make_cold(is_cold: bool) -> void:
	_world.cold.is_on = is_cold
	_world.cold._rules = _world.cold._rules.duplicate()
	_world.cold._rules["below"] = 100.0


func _snapshot_of(id: String) -> Dictionary:
	var speed := Speed.new({"idle": 15, "normal": 5, "fast": 0.8})
	for one: Dictionary in Messages.snapshot(_world, speed)["villagers"]:
		if one["id"] == id:
			return one
	return {}


func _lines() -> String:
	return "\n".join(_world.chronicle.lines_since(-1, 200))


func _child_of(parents: Array, id: String, age: float) -> Villager:
	var child: Villager = _world.entities["jory"]
	assert_ne(child, null)
	child.parents.assign(parents)
	child.age = age
	assert_eq(child.id, id)
	return child


func test_the_eldest_grown_child_gets_it_with_a_patch() -> void:
	_world.deaths.die(_tom, "old_age", _world)
	assert_eq(_cloaks().size(), 1)
	assert_eq([_cloaks()[0]["owner"], _cloaks()[0]["patches"]], ["elsie", [_elsie.family]])
	assert_string_contains(_lines(), "Elsie has the cloak that was Tom's")


func test_it_is_worn_only_when_it_is_cold_and_remembered_once() -> void:
	_world.deaths.die(_tom, "old_age", _world)
	_make_cold(false)
	assert_false("cloak" in _snapshot_of("elsie"))
	_make_cold(true)
	assert_eq(_snapshot_of("elsie")["cloak"], {"patches": [_elsie.family]})
	assert_false("cloak" in _snapshot_of("mira"))
	for i in 3:
		_world._tick = (_world.tick / 60 + 1) * 60
		Cloaks.step(_world)
	assert_eq(_lines().count("Elsie wears the cloak that was Tom's"), 1)


func test_whoever_has_one_keeps_the_older_one() -> void:
	var jory := _child_of(["tom", "mira"], "jory", 18.0)
	_world.deaths.die(_tom, "old_age", _world)
	_world.deaths.die(_mira, "old_age", _world)
	var owners := _cloaks().map(func(one: Dictionary) -> String: return one["owner"])
	assert_eq(owners, ["elsie", jory.id], "the second one goes to the next child")


func test_the_partner_keeps_it_until_a_child_is_grown() -> void:
	_elsie.age = 10.0
	_world.deaths.die(_tom, "old_age", _world)
	assert_eq([_cloaks()[0]["owner"], _cloaks()[0]["is_kept"]], ["mira", true])
	_make_cold(true)
	assert_false("cloak" in _snapshot_of("mira"), "nobody wears it")
	_world._tick = DAY * 3 + 18 * 60  # a world begins at 6, so that's midnight
	Cloaks.step(_world)
	assert_eq(_cloaks()[0]["owner"], "mira")
	_elsie.age = 16.0
	Cloaks.step(_world)
	assert_eq([_cloaks()[0]["owner"], _cloaks()[0]["patches"]], ["elsie", [_elsie.family]])


func test_it_goes_on_with_one_more_patch_each_time() -> void:
	_world.deaths.die(_tom, "old_age", _world)
	var jory := _child_of(["elsie"], "jory", 30.0)
	jory.family = "reed"
	_world.deaths.die(_elsie, "old_age", _world)
	var cloak: Dictionary = _cloaks()[0]
	assert_eq(_cloaks().size(), 1, "the old one goes on, and no new one")
	assert_eq([cloak["owner"], cloak["patches"]], ["jory", ["holt", "reed"]])
	assert_string_contains(_lines(), "Jory has the cloak that was Tom's and Elsie's")
	cloak["patches"] = ["a", "b", "c", "d", "e"]
	_make_cold(true)
	assert_eq(_snapshot_of("jory")["cloak"]["patches"], ["b", "c", "d", "e"])


func test_with_nobody_left_they_are_buried_in_it() -> void:
	_world.deaths.die(_tom, "old_age", _world)
	_world.deaths.die(_elsie, "old_age", _world)
	assert_eq(_cloaks(), [])
	assert_eq(_world.chronicle.history[-1]["text"], "Elsie was buried in the cloak that was Tom's")


func test_somebody_without_children_leaves_none() -> void:
	_world.deaths.die(_world.entities["lise"], "old_age", _world)
	assert_eq(_cloaks(), [])
	assert_false("cloak" in _lines())


func test_it_makes_nobody_richer_and_survives_a_save() -> void:
	var house: RefCounted = _world.entities[_elsie.house]
	var before: float = _world.wealth.of(house, _world)
	_world.deaths.die(_tom, "old_age", _world)
	var kept: Array = JSON.parse_string(JSON.stringify(_world.belongings.save_rows()))
	_world.belongings.things = _world.belongings.things.filter(
		func(thing: Dictionary) -> bool: return thing["kind"] != Cloaks.CLOAK
	)
	var without: float = _world.wealth.of(house, _world)
	_world.belongings.load_rows(kept, _world)
	assert_eq(_cloaks()[0]["owner"], "elsie")
	assert_eq(_world.wealth.of(house, _world), without)
	assert_gte(before, 0.0)


func test_a_star_knows_the_trade_and_the_partner() -> void:
	_tom.trade = "farmer"
	_mira.trade = ""
	_world.deaths.die(_tom, "old_age", _world)
	_world.deaths.die(_mira, "old_age", _world)
	for i in 2 * DAY:
		_world.step()
	var graves := {}
	for grave: Dictionary in Messages.graves(_world)["graves"]:
		graves[grave["id"]] = grave
	assert_eq([graves["tom"]["trade"], graves["tom"]["partner"]], ["farmer", "mira"])
	assert_eq(graves["mira"]["partner"], "tom", "who died before her")
	assert_false("trade" in graves["mira"])
